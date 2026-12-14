// SPDX-License-Identifier: MIT
//! A sound played faster or slower at its own pitch: time-stretched by
//! waveform-similarity overlap-and-add (WSOLA), as Chrome plays a media
//! element at a `playbackRate` with `preservesPitch` - its default - in
//! its `AudioRendererAlgorithm`. Written for PowerOS from Chromium's
//! description of the method and its numbers; compiled into whatever
//! plays at a rate - filmsound (videocodec.datatype's film sound) and
//! sound.datatype - as the module `timestretch`.
//!
//! **The method.** The sound read in waits in a queue (`push`, as
//! `tail` and `commit`). Each step takes a block of 20 ms of it - a
//! window - and adds it, faded in, onto the end of what was made before,
//! faded out, half a window at a time: so each half window out is half a
//! window of the sound. Where the next block comes from is the rate's: the
//! place in the sound that the sound made so far has come to at that rate,
//! and within 15 ms either side of it the block most like the one that
//! would carry on from the last - found by the correlation of the two,
//! each by its energy, every fifth place first and then the five each side
//! of the best - so that the two join where their waves agree, and the
//! pitch is the sound's own. A block that joins elsewhere than where the
//! last left off is blended from the one that would have carried on, over
//! a fade twice its length, and the 160 frames round where the last came
//! from are not taken again, as Chrome does, which keeps the sound from
//! buzzing.
//!
//! **Where it is skipped.** At a rate within a frame of a window of 1
//! (`chooseMode`) the sound is copied through as it is, as Chrome copies
//! it; outside 1/16 to 16 it is not heard at all - silence, the sound
//! passed over at the rate - as Chromium's algorithm says of rates it
//! does not stretch. Leaving the stretching, what it had made and not
//! given out is let go of, as Chrome's is.
//!
//! **Its end.** Where the sound ends, the stretching stops where it can
//! no longer find a block - the last 25 ms or so of the sound -, as
//! Chrome's does.
//!
//! **The numbers** are integers where they are many: the correlations and
//! energies are sums of 16-bit products, exact, which is what a machine
//! without a fast FPU - and QEMU's emulation of one - can afford a hundred
//! times a second; the fades are in floating point.
//!
//! The caller gives it its memory (`bytesFor`, `init`) - nothing is
//! allocated here - and it is one task's at a time.

const std = @import("std");

/// A rate as a sound class takes it: 16.16, `unity` as recorded; and
/// the rates the classes play at (`VDTA_PlaybackRate`,
/// `SDTA_PlaybackRate`): a quarter to twice, as Chrome's speeds go.
pub const unity: u32 = 0x10000;
pub const least_rate: u32 = 0x4000;
pub const most_rate: u32 = 0x20000;

/// The rates it stretches at; outside them it is silent (Chromium's
/// `kMinPlaybackRate`, `kMaxPlaybackRate`, which `HTMLMediaElement`
/// allows a `playbackRate` within).
pub const min_rate: f64 = 0.0625;
pub const max_rate: f64 = 16.0;

/// The window added on each step, and how far either side of the place
/// the rate says a block is looked for, in milliseconds (Chrome's
/// `kOlaWindowSize`, `kWsolaSearchInterval`).
pub const window_ms = 20;
pub const search_ms = 30;
/// The frames round the last block's place not taken again
/// (`kExcludeIntervalLengthFrames`).
pub const exclude_frames = 160;
/// Every fifth place first (`kSearchDecimation`).
pub const decimation = 5;
/// The most frames read in at once.
pub const chunk = 1024;

/// How a call makes its frames: copied through, stretched, or silent.
pub const Mode = enum(u8) { passthrough, wsola, muted };

/// The sizes of everything, for a sound of `sample_rate` frames a second
/// and `channels` channels.
pub const Sizes = struct {
    window: u32,
    hop: u32,
    candidates: u32,
    search: u32,
    /// The most frames the queue holds: enough for a step at the highest
    /// rate stretched, and a read.
    capacity: u32,
    channels: u32,

    pub fn of(sample_rate: u32, channels: u32) Sizes {
        // Chrome's `TimeToFrames`: rounded.
        var window: u32 = @intCast((@as(u64, sample_rate) * window_ms + 500) / 1000);
        window += window & 1;
        window = @max(window, 2);
        const candidates: u32 = @max(@as(u32, @intCast((@as(u64, sample_rate) * search_ms + 500) / 1000)), 1);
        const hop = window / 2;
        return .{
            .window = window,
            .hop = hop,
            .candidates = candidates,
            .search = candidates + window - 1,
            .capacity = candidates + 2 * window + 16 * hop + chunk,
            .channels = @max(channels, 1),
        };
    }

    const Offsets = struct { queue: usize, ola: usize, transition: usize, output: usize, optimal: usize, target: usize, search: usize, energy: usize, total: usize };

    fn offsets(z: Sizes) Offsets {
        var at: usize = 0;
        var o: Offsets = undefined;
        // The 64-bit energies first, aligned as the memory is.
        o.energy = at;
        at += @as(usize, z.candidates) * z.channels * @sizeOf(i64);
        o.ola = at;
        at += @as(usize, z.window) * @sizeOf(f32);
        o.transition = at;
        at += @as(usize, z.window) * 2 * @sizeOf(f32);
        o.output = at;
        at += @as(usize, z.window + z.hop) * z.channels * @sizeOf(f32);
        o.optimal = at;
        at += @as(usize, z.window) * z.channels * @sizeOf(f32);
        o.queue = at;
        at += @as(usize, z.capacity) * z.channels * @sizeOf(i16);
        o.target = at;
        at += @as(usize, z.window) * z.channels * @sizeOf(i16);
        o.search = at;
        at += @as(usize, z.search) * z.channels * @sizeOf(i16);
        o.total = at;
        return o;
    }
};

/// The memory a stretcher needs, aligned to 8 bytes: about 120 KB for
/// stereo at 48 kHz.
pub fn bytesFor(sample_rate: u32, channels: u32) usize {
    return Sizes.of(sample_rate, channels).offsets().total;
}

pub const Stretch = struct {
    z: Sizes,
    center_offset: i32,
    /// The sound read in and not yet used: `held` frames from `first`,
    /// the channels interleaved.
    queue: [*]i16,
    first: u32 = 0,
    held: u32 = 0,
    /// A periodic Hann window a window long, and one twice as long that
    /// a block is blended from the one that would carry on with.
    ola: [*]f32,
    transition: [*]f32,
    /// What the steps made, a channel after the other, a window and a
    /// half of each: `complete` frames of it done, the rest still to be
    /// added onto.
    output: [*]f32,
    optimal: [*]f32,
    target: [*]i16,
    search: [*]i16,
    energy: [*]i64,
    complete: u32 = 0,
    /// The frames made since the queue's start, and where the block to
    /// carry on with and the room to look in begin in it.
    output_time: f64 = 0,
    search_index: i32 = 0,
    target_index: i32 = 0,
    mode: Mode = .passthrough,
    /// What part of a frame a silent call passed over and did not take.
    muted_partial: f64 = 0,
    /// The source said it has nothing more (`render`).
    ended: bool = false,

    /// Ready on `memory`, `bytesFor` bytes of it, aligned to 8.
    pub fn init(memory: [*]align(8) u8, sample_rate: u32, channels: u32) Stretch {
        const z = Sizes.of(sample_rate, channels);
        const o = z.offsets();
        var s = Stretch{
            .z = z,
            .center_offset = @intCast(z.candidates / 2 + (z.window / 2 - 1)),
            .queue = @ptrCast(@alignCast(memory + o.queue)),
            .ola = @ptrCast(@alignCast(memory + o.ola)),
            .transition = @ptrCast(@alignCast(memory + o.transition)),
            .output = @ptrCast(@alignCast(memory + o.output)),
            .optimal = @ptrCast(@alignCast(memory + o.optimal)),
            .target = @ptrCast(@alignCast(memory + o.target)),
            .search = @ptrCast(@alignCast(memory + o.search)),
            .energy = @ptrCast(@alignCast(memory + o.energy)),
        };
        periodicHann(s.ola[0..z.window]);
        periodicHann(s.transition[0 .. 2 * z.window]);
        s.flush();
        return s;
    }

    /// Everything read in and made let go of: after a move, a stop.
    pub fn flush(s: *Stretch) void {
        s.first = 0;
        s.held = 0;
        s.resetSteps();
        s.ended = false;
    }

    fn resetSteps(s: *Stretch) void {
        s.output_time = 0;
        s.search_index = 0;
        s.target_index = 0;
        @memset(s.output[0 .. (s.z.window + s.z.hop) * s.z.channels], 0);
        s.complete = 0;
    }

    /// How many frames more the queue takes.
    pub fn room(s: *const Stretch) u32 {
        return s.z.capacity - s.held;
    }

    /// Where the next frames read in go, `room` of them: the queue moved
    /// to its start first.
    pub fn tail(s: *Stretch) [*]i16 {
        const ch = s.z.channels;
        if (s.first != 0) {
            if (s.held != 0) std.mem.copyForwards(i16, s.queue[0 .. s.held * ch], s.queue[s.first * ch .. (s.first + s.held) * ch]);
            s.first = 0;
        }
        return s.queue + s.held * ch;
    }

    /// `frames` written at `tail` taken into the queue.
    pub fn commit(s: *Stretch, frames: u32) void {
        s.held = @min(s.held + frames, s.z.capacity);
    }

    fn seek(s: *Stretch, frames: u32) void {
        const n = @min(frames, s.held);
        s.first += n;
        s.held -= n;
        if (s.held == 0) s.first = 0;
    }

    /// How a call at `rate` makes its frames (Chrome's
    /// `ChooseBufferMode`): silent outside 1/16 to 16; copied where a
    /// window at the rate is within a frame of a window either way;
    /// stretched otherwise.
    pub fn chooseMode(s: *const Stretch, rate: f64) Mode {
        if (!(rate >= min_rate and rate <= max_rate)) return .muted;
        const w: f64 = @floatFromInt(s.z.window);
        const slower = @ceil(w * rate);
        const faster = @ceil(w / rate);
        if (w <= faster and slower >= w) return .passthrough;
        return .wsola;
    }

    /// Leaving the stretching, what it was in the middle of let go of
    /// (Chrome's `SetFillBufferMode`).
    fn setMode(s: *Stretch, mode: Mode) void {
        if (s.mode == mode) return;
        if (s.mode == .wsola) s.resetSteps();
        s.mode = mode;
    }

    /// Up to `frames` frames made at `rate` into `out`, the channels
    /// interleaved, from what the queue holds: how many. Fewer where the
    /// queue runs short - more is to be read in (`render`).
    pub fn fill(s: *Stretch, out: [*]i16, frames: u32, rate: f64) u32 {
        if (frames == 0 or !(rate > 0)) return 0;
        const ch = s.z.channels;
        const mode = s.chooseMode(rate);
        s.setMode(mode);
        switch (mode) {
            .muted => {
                const could: f64 = @as(f64, @floatFromInt(s.held)) / rate;
                const made: u32 = @min(@as(u32, @intFromFloat(@min(could, 4e9))), frames);
                s.muted_partial += @as(f64, @floatFromInt(made)) * rate;
                const skip: u32 = @min(@as(u32, @intFromFloat(@min(s.muted_partial, 4e9))), s.held);
                s.seek(skip);
                @memset(out[0 .. made * ch], 0);
                s.muted_partial -= @floatFromInt(skip);
                return made;
            },
            .passthrough => {
                const n = @min(s.held, frames);
                @memcpy(out[0 .. n * ch], s.queue[s.first * ch .. (s.first + n) * ch]);
                s.seek(n);
                return n;
            },
            .wsola => {
                var rendered: u32 = 0;
                while (true) {
                    rendered += s.writeCompleted(out + rendered * ch, frames - rendered);
                    if (rendered >= frames or !s.step(rate)) break;
                }
                return rendered;
            },
        }
    }

    /// `frames` frames made at `rate` into `out`, read in from `source`
    /// as they are needed - its `read(into: [*]i16, frames: u32) u32`,
    /// which answers 0 at its end: how many, fewer only at the end. At
    /// the rate of 1 with nothing queued, the source is read straight
    /// into `out`.
    pub fn render(s: *Stretch, out: [*]i16, frames: u32, rate: f64, source: anytype) u32 {
        const ch = s.z.channels;
        var made: u32 = 0;
        while (made < frames) {
            if (s.held == 0 and !s.ended and s.chooseMode(rate) == .passthrough) {
                s.setMode(.passthrough);
                const got = @min(source.read(out + made * ch, frames - made), frames - made);
                if (got == 0) {
                    s.ended = true;
                    break;
                }
                made += got;
                continue;
            }
            made += s.fill(out + made * ch, frames - made, rate);
            if (made >= frames or s.ended) break;
            const want = @min(s.room(), chunk);
            if (want == 0) break;
            const into = s.tail();
            const got = @min(source.read(into, want), want);
            if (got == 0) s.ended = true else s.commit(got);
        }
        return made;
    }

    // --- the steps -----------------------------------------------------------

    fn searchSize(s: *const Stretch) i32 {
        return @intCast(s.z.search);
    }

    /// Whether the queue holds the block to carry on with and the room
    /// to look in (`CanPerformWsola`).
    fn canStep(s: *const Stretch) bool {
        const held: i32 = @intCast(s.held);
        const w: i32 = @intCast(s.z.window);
        return s.target_index + w <= held and s.search_index + s.searchSize() <= held;
    }

    /// One step: the block found, added on, the places moved on
    /// (`RunOneWsolaIteration`). False where the queue is too short.
    fn step(s: *Stretch, rate: f64) bool {
        if (!s.canStep()) return false;
        s.optimalBlock();
        const hop = s.z.hop;
        const span = s.z.window + hop;
        for (0..s.z.channels) |k| {
            const opt = s.optimal + k * s.z.window;
            const out = s.output + k * span + s.complete;
            for (0..hop) |n| out[n] = out[n] * s.ola[hop + n] + opt[n] * s.ola[n];
            @memcpy(out[hop .. 2 * hop], opt[hop .. 2 * hop]);
        }
        s.complete += hop;
        s.moveOutput(rate, @floatFromInt(hop));
        s.dropUsed(rate);
        return true;
    }

    /// The frames made moved on by `change`, and the room to look in with
    /// them, round where they have come to at the rate
    /// (`UpdateOutputTime`).
    fn moveOutput(s: *Stretch, rate: f64, change: f64) void {
        s.output_time += change;
        const center: i32 = @intFromFloat(@trunc(@min(s.output_time * rate + 0.5, 2e9)));
        s.search_index = center - s.center_offset;
    }

    /// What is before both the block to carry on with and the room to
    /// look in taken off the queue (`RemoveOldInputFrames`).
    fn dropUsed(s: *Stretch, rate: f64) void {
        const earliest = @min(s.target_index, s.search_index);
        if (earliest <= 0) return;
        s.seek(@intCast(earliest));
        s.target_index -= earliest;
        s.moveOutput(rate, -@as(f64, @floatFromInt(earliest)) / rate);
    }

    /// Up to `frames` of what is done given out, converted, and taken off
    /// the front of what was made (`WriteCompletedFramesTo`).
    fn writeCompleted(s: *Stretch, out: [*]i16, frames: u32) u32 {
        const n = @min(s.complete, frames);
        if (n == 0) return 0;
        const ch = s.z.channels;
        const span = s.z.window + s.z.hop;
        for (0..ch) |k| {
            const from = s.output + k * span;
            for (0..n) |i| out[i * ch + k] = toSample(from[i]);
            std.mem.copyForwards(f32, from[0 .. span - n], from[n..span]);
            @memset(from[span - n .. span], 0);
        }
        s.complete -= n;
        return n;
    }

    fn withinSearch(s: *const Stretch) bool {
        const w: i32 = @intCast(s.z.window);
        return s.target_index >= s.search_index and s.target_index + w <= s.search_index + s.searchSize();
    }

    /// The block added on this step into `optimal`, and the next block
    /// to carry on with after it (`GetOptimalBlock`).
    fn optimalBlock(s: *Stretch) void {
        const w = s.z.window;
        var optimal_index: i32 = 0;
        if (s.withinSearch()) {
            optimal_index = s.target_index;
            s.peekFloat(optimal_index, s.optimal);
        } else {
            s.peek(s.target_index, s.target, w);
            s.peek(s.search_index, s.search, s.z.search);
            const last = s.target_index - @as(i32, @intCast(s.z.hop)) - s.search_index;
            // Chromium keeps the interval in unsigned numbers: one that
            // would begin before the room's start excludes nothing.
            const exclude: ?Interval = if (last - exclude_frames / 2 >= 0)
                .{ .low = @intCast(last - exclude_frames / 2), .high = @intCast(last + exclude_frames / 2) }
            else
                null;
            const found = optimalIndex(s.search, s.z.search, s.target, w, s.z.channels, exclude, s.energy);
            optimal_index = @as(i32, @intCast(found)) + s.search_index;
            s.peekFloat(optimal_index, s.optimal);
            for (0..s.z.channels) |k| {
                const opt = s.optimal + k * w;
                const tgt = s.target + k * w;
                for (0..w) |n| opt[n] = opt[n] * s.transition[n] + @as(f32, @floatFromInt(tgt[n])) * s.transition[w + n];
            }
        }
        s.target_index = optimal_index + @as(i32, @intCast(s.z.hop));
    }

    /// `frames` frames of the queue from `index` into `into`, a channel
    /// after the other; silence for those before its start
    /// (`PeekAudioWithZeroPrepend`).
    fn peek(s: *const Stretch, index: i32, into: [*]i16, frames: u32) void {
        const ch = s.z.channels;
        var read = index;
        var write: u32 = 0;
        if (read < 0) {
            write = @min(@as(u32, @intCast(-read)), frames);
            for (0..ch) |k| @memset(into[k * frames .. k * frames + write], 0);
            read = 0;
        }
        const base = s.first + @as(u32, @intCast(read));
        for (0..ch) |k| {
            for (write..frames) |n| into[k * frames + n] = s.queue[(base + n - write) * ch + k];
        }
    }

    fn peekFloat(s: *const Stretch, index: i32, into: [*]f32) void {
        const ch = s.z.channels;
        const frames = s.z.window;
        var read = index;
        var write: u32 = 0;
        if (read < 0) {
            write = @min(@as(u32, @intCast(-read)), frames);
            for (0..ch) |k| @memset(into[k * frames .. k * frames + write], 0);
            read = 0;
        }
        const base = s.first + @as(u32, @intCast(read));
        for (0..ch) |k| {
            for (write..frames) |n| into[k * frames + n] = @floatFromInt(s.queue[(base + n - write) * ch + k]);
        }
    }
};

fn toSample(v: f32) i16 {
    const r = @round(v);
    if (!(r > -32768)) return -32768;
    if (r > 32767) return 32767;
    return @intFromFloat(r);
}

/// A periodic Hann window: the first L of an L+1 Hann window, which adds
/// up to 1 overlapped by half (`GetPeriodicHanningWindow`).
pub fn periodicHann(window: []f32) void {
    const scale = 2.0 * std.math.pi / @as(f32, @floatFromInt(window.len));
    for (window, 0..) |*w, n| w.* = 0.5 * (1.0 - @cos(@as(f32, @floatFromInt(n)) * scale));
}

// --- the time heard (Chrome's AudioClock) -----------------------------------------

/// A buffer sent to the device, as the time heard is told from: where it
/// begins among the frames played since a start, how many it holds, the
/// place in the sound it begins at - frames since the start, 16.16 - and
/// the rate it was made at. A frame played is that place and the frames
/// before it in the buffer at its rate, as Chrome's `AudioClock` counts a
/// stretched sound's time.
pub const Mark = struct {
    out_start: u32 = 0,
    frames: u32 = 0,
    media: u64 = 0,
    rate: u32 = unity,
};

/// The marks a player keeps: more than its buffers going round, so the
/// one being heard is always among them.
pub const marks_kept = 8;

/// `m` kept as the newest of `marks` (`count` of them, oldest first), the
/// oldest let go of where they are all taken.
pub fn addMark(marks: *[marks_kept]Mark, count: *u32, m: Mark) void {
    if (count.* == marks_kept) {
        std.mem.copyForwards(Mark, marks[0 .. marks_kept - 1], marks[1..marks_kept]);
        count.* -= 1;
    }
    marks[count.*] = m;
    count.* += 1;
}

/// Where the frame `played` - counted from the start - is in the sound,
/// by `marks` (oldest first): the place, 16.16 frames since the start,
/// and the rate there. Past the last mark, its end; before the first, its
/// start; with none, the start at `rate_now`.
pub fn placeOf(marks: []const Mark, played: u32, rate_now: u32) struct { media: u64, rate: u32 } {
    if (marks.len == 0) return .{ .media = 0, .rate = rate_now };
    var i = marks.len;
    while (i > 0) {
        i -= 1;
        const m = marks[i];
        if (played < m.out_start) continue;
        const into = @min(played - m.out_start, m.frames);
        return .{ .media = m.media + @as(u64, into) * m.rate, .rate = m.rate };
    }
    return .{ .media = marks[0].media, .rate = marks[0].rate };
}

// --- the search (Chromium's wsola_internals) ------------------------------------

pub const Interval = struct { low: u32, high: u32 };

fn inInterval(n: u32, q: ?Interval) bool {
    const i = q orelse return false;
    return n >= i.low and n <= i.high;
}

/// The correlation of `n` samples of `a` with as many of `b`: a sum of
/// 16-bit products, exact.
fn dot(a: [*]const i16, b: [*]const i16, n: u32) i64 {
    var sum: i64 = 0;
    for (0..n) |i| sum += @as(i32, a[i]) * @as(i32, b[i]);
    return sum;
}

/// Chrome's `kEpsilon`, 1e-12 of its samples' range squared twice, in
/// ours (32768 to its 1).
const epsilon: f64 = 1e-12 * 1152921504606846976.0;

/// Each channel's correlation by the two blocks' energies, added up
/// (`MultiChannelSimilarityMeasure`).
fn similarity(dots: []const i64, energy_a: []const i64, energy_b: []const i64) f32 {
    var sum: f32 = 0;
    for (dots, energy_a, energy_b) |d, ea, eb| {
        const fa: f64 = @floatFromInt(ea);
        const fb: f64 = @floatFromInt(eb);
        sum += @floatCast(@as(f64, @floatFromInt(d)) / @sqrt(fa * fb + epsilon));
    }
    return sum;
}

const most_channels = 8;

const Search = struct {
    search: [*]const i16,
    search_len: u32,
    target: [*]const i16,
    window: u32,
    channels: u32,
    target_energy: [most_channels]i64,
    energy: [*]const i64,

    fn at(q: *const Search, n: u32) f32 {
        var dots: [most_channels]i64 = undefined;
        const ch = @min(q.channels, most_channels);
        for (0..ch) |k| dots[k] = dot(q.target + k * q.window, q.search + k * q.search_len + n, q.window);
        return similarity(dots[0..ch], q.target_energy[0..ch], q.energy[n * q.channels ..][0..ch]);
    }
};

/// The vertex of the parabola through (-1, y0), (0, y1), (1, y2):
/// where, and how high (`QuadraticInterpolation`).
pub fn quadratic(y: [3]f32) struct { at: f32, value: f32 } {
    const a = 0.5 * (y[2] + y[0]) - y[1];
    const b = 0.5 * (y[2] - y[0]);
    const c = y[1];
    if (a == 0) return .{ .at = 0, .value = y[1] };
    const ext = -b / (2 * a);
    return .{ .at = ext, .value = a * ext * ext + b * ext + c };
}

fn decimatedSearch(q: *const Search, candidates: u32, exclude: ?Interval) u32 {
    var sim: [3]f32 = undefined;
    var n: u32 = 0;
    sim[0] = q.at(n);
    var best = sim[0];
    var optimal: u32 = 0;
    n += decimation;
    if (n >= candidates) return 0;
    sim[1] = q.at(n);
    n += decimation;
    if (n >= candidates) return if (sim[1] > sim[0]) decimation else 0;
    while (n < candidates) : (n += decimation) {
        sim[2] = q.at(n);
        if ((sim[1] > sim[0] and sim[1] >= sim[2]) or (sim[1] >= sim[0] and sim[1] > sim[2])) {
            const v = quadratic(sim);
            const offset: i64 = @intFromFloat(@trunc(v.at * decimation + 0.5));
            const candidate: i64 = @as(i64, n) - decimation + offset;
            if (candidate >= 0 and v.value > best and !inInterval(@intCast(candidate), exclude)) {
                optimal = @intCast(candidate);
                best = v.value;
            }
        } else if (n + decimation >= candidates and sim[2] > best and !inInterval(n, exclude)) {
            optimal = n;
            best = sim[2];
        }
        sim[0] = sim[1];
        sim[1] = sim[2];
    }
    return optimal;
}

fn fullSearch(q: *const Search, low: u32, high: u32, exclude: ?Interval) u32 {
    // Chromium starts from the least positive float, not the lowest: a
    // room where nothing correlates positively answers its start.
    var best: f32 = std.math.floatMin(f32);
    var optimal: u32 = 0;
    var n = low;
    while (n <= high) : (n += 1) {
        if (inInterval(n, exclude)) continue;
        const v = q.at(n);
        if (v > best) {
            best = v;
            optimal = n;
        }
    }
    return optimal;
}

/// Where in `search` (`search_len` frames a channel) the block most like
/// `target` (`window` frames a channel) begins, `exclude` passed over;
/// `energy` room for each place's energy, a channel after the other
/// (`OptimalIndex`).
pub fn optimalIndex(search: [*]const i16, search_len: u32, target: [*]const i16, window: u32, channels: u32, exclude: ?Interval, energy: [*]i64) u32 {
    const candidates = search_len - (window - 1);
    // Each place's energy, sliding.
    for (0..channels) |k| {
        const x = search + k * search_len;
        var e: i64 = dot(x, x, window);
        energy[k] = e;
        var n: u32 = 1;
        while (n < candidates) : (n += 1) {
            const out: i64 = x[n - 1];
            const in: i64 = x[n + window - 1];
            e = e - out * out + in * in;
            energy[n * channels + k] = e;
        }
    }
    var q = Search{ .search = search, .search_len = search_len, .target = target, .window = window, .channels = channels, .target_energy = @splat(0), .energy = energy };
    for (0..@min(channels, most_channels)) |k| q.target_energy[k] = dot(target + k * window, target + k * window, window);
    const optimal = decimatedSearch(&q, candidates, exclude);
    const low = if (optimal < decimation) 0 else optimal - decimation;
    const high = @min(candidates - 1, optimal + decimation);
    return fullSearch(&q, low, high, exclude);
}
