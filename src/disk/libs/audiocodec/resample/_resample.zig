// SPDX-License-Identifier: MIT
//! Sound from one rate to another: the filter, its table and the
//! conversion a block at a time, which `OpenResampler`, `Resample`,
//! `GetResamplerInfo` and `CloseResampler` work through.
//!
//! **What a frame out is.** Frame n out is the sound at the moment
//! n * rate / to_rate frames into what came in - frame 0 out is frame 0
//! in - worked out by a low-pass filter laid over the frames in around
//! that moment: a sinc cut off half-way through the band between the
//! passband's edge and the lower rate's half, under a Kaiser window. The
//! filter is as long before the moment as after it, so it shifts nothing
//! in time: what is made adds no delay to the sound, and an encoder adds
//! nothing to its priming for it. What it does hold back is its
//! `latency` - the frames in that a frame out weighs after its moment -
//! and the end (`Resample` without samples) lets those last frames out,
//! weighed against silence after the sound: `rate` frames in make
//! `to_rate` out, rounded up.
//!
//! **The grades** (`grades`): the passband's edge as a share of the lower
//! rate's half and the stopband's attenuation. The stopband begins at the
//! lower rate's half, so nothing above what the slower side can hold
//! comes through louder than the attenuation - in going down, nothing
//! folds back into the sound; in going up, no image of it is left above.
//! The window's length is Kaiser's estimate for the attenuation and the
//! band between, at the lower rate, and as many frames in as that
//! covers: more of them in going down, where they come faster.
//!
//! **The table.** The ratio is reduced to `up` frames out for every
//! `down` in, so the moments a frame out falls on come back after `up`
//! frames out at the same fractions of a frame in: `up` phases, each a
//! row of `taps` weights, computed once at the open - in double precision,
//! each row scaled to sum to 1 so that a steady level comes out as it
//! went in at every phase - and kept as floats. A ratio of more phases
//! than the grade keeps (`Grade.phases`: 44.1 to 48 kHz is 160) has a
//! row for each of `phases` fractions and one more, and a frame between
//! two rows is the line between what the two make: the error is the
//! square of the step between rows, below the grade's stopband.
//!
//! **The frames held** (`history`) are each channel's own row of floats -
//! `capacity` frames, the weights' row long and a block more - so a
//! frame out is a run of products along two rows in memory. It begins
//! with `half - 1` frames of silence before the sound; frames in are
//! added at the end of what is held, and when the rows are full what
//! the next frame out no longer weighs is let go and the rest moved to
//! the front. Every frame out is computed from the same frames with the
//! same weights in the same order however the sound was handed in, so
//! the output does not depend on the size of the blocks.
//!
//! **Equal rates** are a copy from one form to the other: no filter, no
//! latency.
//!
//! **The forms**: 16-bit and 32-bit signed, full scale at 32768 and 2^31,
//! and 32-bit float, full scale at 1.0. Every one is worked in floats of
//! that scale; a frame out in a signed form is rounded to the nearest and
//! held to what the form holds, a float is handed out as it is.

const sdk = @import("sdk");
const ac = sdk.audiocodec;

/// The lowest and highest rate, in frames a second.
pub const least_rate: u32 = 1000;
pub const most_rate: u32 = 768_000;
/// The most channels a frame has.
pub const most_channels: u32 = 8;

/// A grade's filter: the passband's edge, a share of the lower rate's
/// half; the stopband's attenuation in dB, as stated and as designed
/// for; and the most phases a table has rows for, past which a frame
/// between two rows is interpolated.
pub const Grade = struct {
    pass: f64,
    attenuation: u32,
    design: f64,
    phases: u32,
};

/// ACRS_FAST, ACRS_GOOD, ACRS_BEST, in that order.
pub const grades = [_]Grade{
    .{ .pass = 0.80, .attenuation = 70, .design = 74, .phases = 64 },
    .{ .pass = 0.90, .attenuation = 100, .design = 104, .phases = 256 },
    .{ .pass = 0.95, .attenuation = 120, .design = 124, .phases = 1024 },
};

/// Weights are worked on 16 at a time: a row's length is a multiple.
const lanes = 16;

/// What a resampler is made of, worked out from what it converts before
/// any memory is taken.
pub const Plan = struct {
    rate: u32,
    to_rate: u32,
    channels: u32,
    quality: u32,
    /// `up` frames out for every `down` in, the ratio reduced.
    up: u32,
    down: u32,
    /// The frames in a frame out weighs on each side of its moment, and
    /// all of them: `taps` = 2 * `half`, a multiple of `lanes`. 0 for
    /// equal rates.
    half: u32,
    taps: u32,
    /// The rows of weights: `up` of them, or `phases` + 1 to interpolate
    /// between.
    phases: u32,
    interpolate: bool,
    /// The cut-off, in cycles a frame in; and the window's Kaiser beta.
    cutoff: f64,
    beta: f64,
    /// Frames each channel's history holds.
    capacity: u32,
    /// Floats of the table and of the histories.
    table_floats: usize,
    history_floats: usize,
};

/// A resampler: what it converts, its table and histories, and where it
/// is in the sound. The library's own, behind `ac.Resampler`.
pub const State = struct {
    plan: Plan,
    form: u32,
    to_form: u32,
    /// `plan.phases` rows of `plan.taps` weights.
    table: [*]f32,
    /// Each channel's frames, `plan.capacity` a channel, one after the
    /// other.
    history: [*]f32,
    /// The bytes of the whole block, the state with them.
    bytes: usize,
    /// The frame in the history begins with, counted from the sound's
    /// first: below 0 for the silence before it. And how many it holds.
    base: i64 = 0,
    fill: u32 = 0,
    /// The next frame out's moment: a frame in, and `phase` `up`ths of a
    /// frame past it.
    index: i64 = 0,
    phase: u32 = 0,
    /// Frames taken in and made since the open, or the last end.
    taken: u64 = 0,
    made: u64 = 0,
    /// The end was handed in: the frames of silence still to be weighed
    /// after the sound, and the frames out the sound makes in all.
    ending: bool = false,
    pad: u32 = 0,
    target: u64 = 0,
};

fn greatestDivisor(first: u32, second: u32) u32 {
    var larger = first;
    var smaller = second;
    while (smaller != 0) {
        const rest = larger % smaller;
        larger = smaller;
        smaller = rest;
    }
    return larger;
}

/// What converting `rate` to `to_rate` for `channels` at `quality`
/// (ACRS_*) takes; null for what is not converted.
pub fn planFor(rate: u32, to_rate: u32, channels: u32, quality: u32) ?Plan {
    if (rate < least_rate or rate > most_rate or to_rate < least_rate or to_rate > most_rate) return null;
    if (channels == 0 or channels > most_channels or quality >= grades.len) return null;
    const common = greatestDivisor(rate, to_rate);
    var plan: Plan = .{
        .rate = rate,
        .to_rate = to_rate,
        .channels = channels,
        .quality = quality,
        .up = to_rate / common,
        .down = rate / common,
        .half = 0,
        .taps = 0,
        .phases = 0,
        .interpolate = false,
        .cutoff = 0,
        .beta = 0,
        .capacity = 0,
        .table_floats = 0,
        .history_floats = 0,
    };
    if (rate == to_rate) return plan;
    const grade = grades[quality];
    const low: f64 = @floatFromInt(@min(rate, to_rate));
    const in: f64 = @floatFromInt(rate);
    // Kaiser's estimate of the window's length for the attenuation and
    // the band between the passband's edge and the lower rate's half, in
    // frames of the lower rate; then in frames in.
    const width = (1.0 - grade.pass) * 0.5;
    const length = (grade.design - 7.95) / (14.36 * width);
    const half_in = @ceil(length * 0.5 * in / low);
    const half: u32 = @intFromFloat(half_in);
    plan.half = (half + lanes / 2 - 1) / (lanes / 2) * (lanes / 2);
    plan.taps = 2 * plan.half;
    plan.cutoff = (grade.pass + 1.0) * 0.25 * low / in;
    plan.beta = 0.1102 * (grade.design - 8.7);
    if (plan.up <= grade.phases) {
        plan.phases = plan.up;
    } else {
        plan.phases = grade.phases + 1;
        plan.interpolate = true;
    }
    plan.capacity = plan.taps + @max(plan.taps, 1024);
    plan.table_floats = @as(usize, plan.phases) * plan.taps;
    plan.history_floats = @as(usize, plan.capacity) * channels;
    return plan;
}

/// The bytes a resampler of `plan` takes: the state, the table and the
/// histories, each on a 64-byte boundary.
pub fn bytesFor(plan: *const Plan) usize {
    return stateBytes() + 64 + (plan.table_floats + plan.history_floats) * @sizeOf(f32);
}

fn stateBytes() usize {
    return (@sizeOf(State) + 63) / 64 * 64;
}

/// The resampler made in `memory`, `bytesFor(plan)` of them: its table
/// computed, the sound begun.
pub fn make(memory: [*]u8, bytes: usize, plan: *const Plan, form: u32, to_form: u32) *State {
    const state: *State = @ptrCast(@alignCast(memory));
    const after = (@intFromPtr(memory) + stateBytes() + 63) / 64 * 64;
    const table: [*]f32 = @ptrFromInt(after);
    state.* = .{
        .plan = plan.*,
        .form = form,
        .to_form = to_form,
        .table = table,
        .history = table + plan.table_floats,
        .bytes = bytes,
    };
    if (plan.taps != 0) fillTable(plan, table);
    reset(state);
    return state;
}

/// The sound begun again: silence before it, nothing taken or made.
pub fn reset(state: *State) void {
    const plan = &state.plan;
    const lead: u32 = if (plan.half == 0) 0 else plan.half - 1;
    state.base = -@as(i64, lead);
    state.fill = lead;
    state.index = 0;
    state.phase = 0;
    state.taken = 0;
    state.made = 0;
    state.ending = false;
    state.pad = 0;
    state.target = 0;
    for (0..plan.channels) |channel| {
        @memset(state.history[channel * plan.capacity ..][0..lead], 0);
    }
}

/// The table's rows: row r is the weights of the frames around a moment
/// r / rows of a frame past a frame in - rows = `up`, or `phases` - 1 to
/// interpolate, the last row a whole frame past - from the earliest
/// frame to the latest.
fn fillTable(plan: *const Plan, table: [*]f32) void {
    const rows: f64 = @floatFromInt(if (plan.interpolate) plan.phases - 1 else plan.phases);
    const half: f64 = @floatFromInt(plan.half);
    const scale = 1.0 / besselI0(plan.beta);
    var row: [*]f32 = table;
    for (0..plan.phases) |row_index| {
        const fraction = @as(f64, @floatFromInt(row_index)) / rows;
        var sum: f64 = 0;
        for (0..plan.taps) |tap| {
            const offset = fraction + half - 1.0 - @as(f64, @floatFromInt(tap));
            const weight = impulse(offset, plan.cutoff, half, plan.beta) * scale;
            sum += weight;
            row[tap] = @floatCast(weight);
        }
        // Scaled to sum to 1: a float off its double by a step at most
        // is scaled once more and rounded again, a step at most.
        const gain = 1.0 / sum;
        for (0..plan.taps) |tap| row[tap] = @floatCast(@as(f64, row[tap]) * gain);
        row += plan.taps;
    }
}

/// The filter at `offset` frames in from a moment: a sinc cut off at
/// `cutoff` cycles a frame under a Kaiser window `half` frames each way,
/// the window's division by I0(beta) left to the caller.
fn impulse(offset: f64, cutoff: f64, half: f64, beta: f64) f64 {
    const along = offset / half;
    if (along <= -1.0 or along >= 1.0) return 0;
    const pi = 3.14159265358979323846;
    const cycles = 2.0 * cutoff * offset;
    const sinc = if (cycles == 0) 1.0 else @sin(pi * cycles) / (pi * cycles);
    return 2.0 * cutoff * sinc * besselI0(beta * @sqrt(1.0 - along * along));
}

/// The modified Bessel function of the first kind, order 0, by its
/// series: the terms ((x/2)^k / k!)^2 until they no longer count.
fn besselI0(value: f64) f64 {
    const quarter = value * value * 0.25;
    var term: f64 = 1;
    var sum: f64 = 1;
    var order: f64 = 1;
    while (term > sum * 1e-21) : (order += 1) {
        term *= quarter / (order * order);
        sum += term;
    }
    return sum;
}

/// What a sample of `form` is in floats of full scale 1.0, and back.
fn scaleIn(form: u32) f32 {
    return switch (form) {
        ac.ACFORM_S16 => 1.0 / 32768.0,
        ac.ACFORM_S32 => 1.0 / 2147483648.0,
        else => 1.0,
    };
}

/// The bytes a sample of `form` takes.
pub fn sampleBytes(form: u32) u32 {
    return if (form == ac.ACFORM_S16) 2 else 4;
}

/// Whether `form` is one the resampler takes.
pub fn knownForm(form: u32) bool {
    return form == ac.ACFORM_S16 or form == ac.ACFORM_S32 or form == ac.ACFORM_F32;
}

/// Up to `frames` frames from `samples` into what `state` converts -
/// none while the end is being made, and none at all with `samples`
/// null, which is the end - and as many frames out as `room` holds and
/// the frames in allow. Frames are taken until a frame out is ready that
/// `room` has no space for. Answers the frames made; `taken` the frames
/// taken.
pub fn run(state: *State, samples: ?[*]const u8, frames: u32, out: [*]u8, room: u32, taken: *u32) u32 {
    const plan = &state.plan;
    if (samples == null and !state.ending) {
        state.ending = true;
        state.pad = plan.half;
        // Every moment before the sound's end: rate frames in make
        // to_rate out, rounded up.
        state.target = (state.taken * plan.up + plan.down - 1) / plan.down;
    }
    if (plan.taps == 0) return copy(state, samples, frames, out, room, taken);
    const given: u32 = if (state.ending) 0 else frames;
    const stride = plan.channels * sampleBytes(state.form);
    var took: u32 = 0;
    var made: u32 = 0;
    while (true) {
        // Every frame out whose frames in are held, while there is room.
        var waiting = false;
        while (true) {
            if (state.ending and state.made >= state.target) break;
            if (state.index + plan.half >= state.base + state.fill) break;
            if (made == room) {
                waiting = true;
                break;
            }
            frameOut(state, out, made);
            made += 1;
            state.made += 1;
            state.phase += plan.down;
            if (state.phase >= plan.up) {
                const whole = state.phase / plan.up;
                state.index += whole;
                state.phase -= whole * plan.up;
            }
        }
        if (state.ending and state.made >= state.target) {
            // The last frame of the sound is out: the next begins afresh.
            reset(state);
            break;
        }
        // A frame out is ready and there is no room for it: no more frames
        // are taken until it is out.
        if (waiting) break;
        // More frames in: the caller's, or after the end, silence.
        const want: u32 = if (state.ending) state.pad else given - took;
        if (want == 0) break;
        const count = @min(want, makeRoom(state));
        if (count == 0) break;
        if (state.ending) {
            for (0..plan.channels) |channel| {
                @memset(state.history[channel * plan.capacity + state.fill ..][0..count], 0);
            }
            state.pad -= count;
        } else {
            load(state, samples.? + @as(usize, took) * stride, count);
            took += count;
            state.taken += count;
        }
        state.fill += count;
    }
    taken.* = took;
    return made;
}

/// Room in the histories for more frames: when they are full, the frames
/// before the first the next frame out weighs are let go and the rest
/// moved to the front.
fn makeRoom(state: *State) u32 {
    const plan = &state.plan;
    if (state.fill < plan.capacity) return plan.capacity - state.fill;
    const first = state.index - plan.half + 1;
    const gone: u32 = @intCast(@min(first - state.base, state.fill));
    const kept = state.fill - gone;
    // The frames kept are fewer than a row of weights and the capacity is
    // two rows at least: they and where they go do not overlap.
    for (0..plan.channels) |channel| {
        const row = state.history + channel * plan.capacity;
        @memcpy(row[0..kept], row[gone..][0..kept]);
    }
    state.base += gone;
    state.fill = kept;
    return plan.capacity - kept;
}

/// `count` frames of the caller's at `bytes`, the channels interleaved,
/// onto the end of each channel's history, in floats of full scale 1.0.
fn load(state: *State, bytes: [*]const u8, count: u32) void {
    const plan = &state.plan;
    const channels = plan.channels;
    const scale = scaleIn(state.form);
    for (0..channels) |channel| {
        const row = state.history + channel * plan.capacity + state.fill;
        switch (state.form) {
            ac.ACFORM_S16 => {
                const from: [*]const i16 = @ptrCast(@alignCast(bytes));
                for (0..count) |frame| row[frame] = @as(f32, @floatFromInt(from[frame * channels + channel])) * scale;
            },
            ac.ACFORM_S32 => {
                const from: [*]const i32 = @ptrCast(@alignCast(bytes));
                for (0..count) |frame| row[frame] = @as(f32, @floatFromInt(from[frame * channels + channel])) * scale;
            },
            else => {
                const from: [*]const f32 = @ptrCast(@alignCast(bytes));
                for (0..count) |frame| row[frame] = from[frame * channels + channel];
            },
        }
    }
}

/// The next frame out into `out` as frame `at`: each channel the run of
/// its frames around the moment weighed by the moment's row, or by the
/// line between the two rows it falls between.
fn frameOut(state: *State, out: [*]u8, at: u32) void {
    const plan = &state.plan;
    const start: usize = @intCast(state.index - plan.half + 1 - state.base);
    var row: usize = state.phase;
    var between: f32 = 0;
    if (plan.interpolate) {
        const rows: u64 = plan.phases - 1;
        const position = @as(u64, state.phase) * rows;
        row = @intCast(position / plan.up);
        between = @as(f32, @floatFromInt(position % plan.up)) / @as(f32, @floatFromInt(plan.up));
    }
    const weights = state.table + row * plan.taps;
    for (0..plan.channels) |channel| {
        const frames = state.history + channel * plan.capacity + start;
        var value = dot(weights, frames, plan.taps);
        if (between != 0) {
            const next = dot(weights + plan.taps, frames, plan.taps);
            value += between * (next - value);
        }
        store(state.to_form, out, @as(usize, at) * plan.channels + channel, value);
    }
}

/// The sum of `taps` products, a multiple of `lanes`, in four running
/// sums of four.
fn dot(weights: [*]const f32, frames: [*]const f32, taps: u32) f32 {
    // `weights` is a row of the table and `frames` a run of `taps` held
    // frames (`frameOut`): both in bounds.
    @setRuntimeSafety(false);
    const Four = @Vector(4, f32);
    var sum0: Four = @splat(0);
    var sum1: Four = @splat(0);
    var sum2: Four = @splat(0);
    var sum3: Four = @splat(0);
    var tap: usize = 0;
    while (tap < taps) : (tap += lanes) {
        sum0 += @as(Four, weights[tap..][0..4].*) * @as(Four, frames[tap..][0..4].*);
        sum1 += @as(Four, weights[tap + 4 ..][0..4].*) * @as(Four, frames[tap + 4 ..][0..4].*);
        sum2 += @as(Four, weights[tap + 8 ..][0..4].*) * @as(Four, frames[tap + 8 ..][0..4].*);
        sum3 += @as(Four, weights[tap + 12 ..][0..4].*) * @as(Four, frames[tap + 12 ..][0..4].*);
    }
    const sum = (sum0 + sum1) + (sum2 + sum3);
    return (sum[0] + sum[1]) + (sum[2] + sum[3]);
}

/// A sample of full scale 1.0 into `out` at `slot`, in `form`: a signed
/// one rounded to the nearest and held to its range.
fn store(form: u32, out: [*]u8, slot: usize, value: f32) void {
    switch (form) {
        ac.ACFORM_S16 => {
            const to: [*]i16 = @ptrCast(@alignCast(out));
            const scaled = @max(@min(value * 32768.0, 32767.0), -32768.0);
            to[slot] = @intFromFloat(@round(scaled));
        },
        ac.ACFORM_S32 => {
            const to: [*]i32 = @ptrCast(@alignCast(out));
            // The largest float below 2^31: 2147483520.
            const scaled = @max(@min(value * 2147483648.0, 2147483520.0), -2147483648.0);
            to[slot] = @intFromFloat(@round(scaled));
        },
        else => {
            const to: [*]f32 = @ptrCast(@alignCast(out));
            to[slot] = value;
        },
    }
}

/// Equal rates: up to `frames` frames copied into `out`, as many as
/// `room` holds, from one form into the other.
fn copy(state: *State, samples: ?[*]const u8, frames: u32, out: [*]u8, room: u32, taken: *u32) u32 {
    const plan = &state.plan;
    if (state.ending) {
        reset(state);
        taken.* = 0;
        return 0;
    }
    const count = @min(frames, room);
    const bytes = samples.?;
    const scale = scaleIn(state.form);
    const slots = @as(usize, count) * plan.channels;
    if (state.form == state.to_form) {
        // The same form: the bytes as they are.
        const size = slots * sampleBytes(state.form);
        @memcpy(out[0..size], bytes[0..size]);
        state.taken += count;
        state.made += count;
        taken.* = count;
        return count;
    }
    for (0..slots) |slot| {
        const value: f32 = switch (state.form) {
            ac.ACFORM_S16 => blk: {
                const from: [*]const i16 = @ptrCast(@alignCast(bytes));
                break :blk @as(f32, @floatFromInt(from[slot])) * scale;
            },
            ac.ACFORM_S32 => blk: {
                const from: [*]const i32 = @ptrCast(@alignCast(bytes));
                break :blk @as(f32, @floatFromInt(from[slot])) * scale;
            },
            else => blk: {
                const from: [*]const f32 = @ptrCast(@alignCast(bytes));
                break :blk from[slot];
            },
        };
        store(state.to_form, out, slot, value);
    }
    state.taken += count;
    state.made += count;
    taken.* = count;
    return count;
}
