// SPDX-License-Identifier: MIT
//! A recording's sound: what the machine plays - audio.device's unit 2,
//! the mix as the output is handed it - and the microphone - unit 1 -
//! each read on its own clock, kept in step with the pictures' clock
//! (`keeper.zig`), and mixed into one stream of 48 kHz stereo, 16 bits,
//! which the recording hands to the film's writer.
//!
//! **A task of its own.** The reads are answered every few milliseconds,
//! each the moment its last frame came, and that moment is what keeps a
//! source in step: the sound task, a step above the program's priority,
//! takes them as they come and sends them again, so no read waits long
//! for its answer to be seen while the recording encodes a picture -
//! which takes tens of milliseconds - and no buffer of the mix is lost
//! for want of a read. Twelve reads of 256 frames go round for each
//! source.
//!
//! **The film's sound** is made `lag_us` behind the clock, from the first
//! picture's time on (`start_us`): film frame `p` is each source's frame
//! the keeper says, the system's at full level and the microphone at its
//! own, added and clipped; a source switched off is silence, and so is
//! one not yet heard, one that went - a microphone pulled out answers its
//! reads `AUDIOERR_NOINPUT`, and the recording goes on with silence for
//! it - and a frame that had not come by the time it was due. It goes
//! into a ring of a second, which the recording empties between pictures
//! (`pending`, `consumed`): the task writes, the recording reads, each
//! its own end. At the end (`finish`) the sound is made up to the film's
//! end exactly, waiting for the frames up to it at most a quarter of a
//! second.
//!
//! A source switched on while the film records is opened then, and heard
//! once its first reads settled its place. A machine without unit 2 - or
//! without a way in - records the rest; `system_state` and `mic_state`
//! say what each did.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const audio = sdk.devices.audio;
const timer = sdk.devices.timer;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const keeper_file = @import("keeper.zig");
const Keeper = keeper_file.Keeper;

/// The film's sound: frames a second and channels.
pub const rate: u32 = @intCast(keeper_file.rate);
pub const channels: u32 = 2;

/// How far behind the clock the film's sound is made: room for the reads
/// to come in.
const lag_us: u64 = 200_000;
/// Each source's frames kept, and the ring the film's sound goes into.
const fifo_frames: u64 = 2 * rate;
const out_frames: u64 = rate;
/// The reads that go round, and the frames each holds.
const read_count = 12;
const read_frames = 256;
/// A source's frames kept behind the one last used, for a frame repeated.
const history_frames: i64 = 64;
/// How often the task makes sound when no read wakes it.
const tick_us: u32 = 10_000;
/// How long the film's sound waits for a source still settling as the
/// film starts, and for the last frames at its end.
const settle_wait_us: u64 = 600_000;
const end_wait_us: u64 = 250_000;

const process_name = "Recorder sound";
/// A step above the program, which encodes.
const process_priority: i8 = 10;

/// What a source did.
pub const State = enum(u32) {
    /// Not asked for.
    off,
    /// Read.
    reading,
    /// Not there: no unit 2, no way in.
    missing,
    /// Was read, and went: a microphone pulled out.
    gone,
};

const Source = struct {
    unit: u32,
    state: State = .off,
    requests: [read_count]?*audio.IOAudio = @splat(null),
    /// The reads' buffers, read_count of read_frames.
    buffers: ?[*]i16 = null,
    /// fifo_frames frames: frame `i` at `i % fifo_frames`.
    fifo: ?[*]i16 = null,
    keeper: Keeper = .{},
    /// The oldest frame still kept.
    base: u64 = 0,
    /// How long after its reads come its frames are heard: the output's
    /// latency, for the mix.
    offset_us: u64 = 0,
    /// The reads out.
    outstanding: u32 = 0,
};

pub const Sound = struct {
    sys: *ExecBase,
    dl: *DosBase,

    // --- set before the task starts ------------------------------------------

    /// The task the news go to, and its bit.
    owner: *exec.Task,
    news_bit: i8,
    end_port: *exec.MsgPort,
    ended: exec.Message = .{},
    gone: bool = false,
    worker: *exec.Task = undefined,
    /// The mix as it is mixed, before the output's volume and equalizer,
    /// rather than as played: fixed for the recording.
    flat: bool = false,

    // --- between the two: each written by one, read by the other -------------

    /// What to record: the system's sound, the microphone and its level
    /// in percent. The window changes them as the film records.
    system_on: u32 = 0,
    mic_on: u32 = 0,
    mic_percent: u32 = 100,
    /// When the film's first picture was taken (UptimeUs); 0 before.
    start_us: u64 = 0,
    /// The film's last frame of sound, past the last picture; 0 while it
    /// records.
    end_frame: u64 = 0,
    /// Set by the task: up and reading, and the sound made to its end.
    ready: u32 = 0,
    finished: u32 = 0,
    /// The ring of the film's sound: frames written by the task, taken by
    /// the recording.
    written: u64 = 0,
    taken: u64 = 0,
    /// What each source did, and the frames of the film's sound that a
    /// source had not delivered in time.
    system_state: State = .off,
    mic_state: State = .off,
    late: u64 = 0,
    /// Frames put right in all: dropped, repeated.
    dropped: u64 = 0,
    repeated: u64 = 0,
    /// The task told to end.
    halted: u32 = 0,

    // --- the task's ---------------------------------------------------------

    out: [*]i16,
    sources: [2]Source = .{ .{ .unit = audio.AUDIO_UNIT_MIX }, .{ .unit = audio.AUDIO_UNIT_RECORD } },
    /// The film frames made so far, and when the end was asked for.
    made: u64 = 0,
    end_asked_us: u64 = 0,

    /// The task started, recording the system's sound - as it is mixed,
    /// before the output's volume and equalizer, with `flat` - and the
    /// microphone as `system_on` and `mic_on` say, and waited for until
    /// it reads: null without the memory, a signal or the process.
    /// `system_state` and `mic_state` then say what it opened.
    pub fn start(sys: *ExecBase, dl: *DosBase, system_on: bool, flat: bool, mic_on: bool, mic_percent: u32) ?*Sound {
        const memory = sys.AllocVec(@sizeOf(Sound), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
        const out = sys.AllocVec(out_frames * channels * 2, exec.MEMF_ANY | exec.MEMF_CLEAR);
        const end_port = sys.CreateMsgPort();
        const news_bit = sys.AllocSignal(-1);
        if (out == null or end_port == null or news_bit < 0) {
            if (news_bit >= 0) sys.FreeSignal(news_bit);
            sys.DeleteMsgPort(end_port);
            if (out) |made| sys.FreeVec(made);
            sys.FreeVec(memory);
            return null;
        }
        const sound: *Sound = @ptrCast(@alignCast(memory));
        sound.* = .{
            .sys = sys,
            .dl = dl,
            .owner = sys.FindTask(null).?,
            .news_bit = news_bit,
            .end_port = end_port.?,
            .out = @ptrCast(@alignCast(out.?)),
            .system_on = @intFromBool(system_on),
            .flat = flat,
            .mic_on = @intFromBool(mic_on),
            .mic_percent = mic_percent,
        };
        sound.ended = .{ .reply_port = sound.end_port, .length = @sizeOf(exec.Message) };
        const tags = [_]TagItem{
            .{ .tag = dos.NP_Entry, .data = @intFromPtr(&soundEntry) },
            .{ .tag = dos.NP_Name, .data = @intFromPtr(process_name) },
            .{ .tag = dos.NP_UserData, .data = @intFromPtr(sound) },
            .{ .tag = dos.NP_Priority, .data = @bitCast(@as(isize, process_priority)) },
            .{ .tag = dos.NP_EndMsg, .data = @intFromPtr(&sound.ended) },
            .{},
        };
        const process = dl.CreateNewProc(&tags) orelse {
            sound.freeParts();
            return null;
        };
        sound.worker = &process.task;
        // Up, its sources opened and their reads out - or gone already.
        while (@atomicLoad(u32, &sound.ready, .acquire) == 0) {
            if (sound.endSeen()) break;
            _ = sys.Wait(sound.signal() | sound.end_port.sigMask());
        }
        return sound;
    }

    /// The task told to end and waited for; then the rest given back.
    pub fn free(sound: *Sound) void {
        const sys = sound.sys;
        @atomicStore(u32, &sound.halted, 1, .release);
        sys.Signal(sound.worker, exec.SIGBREAKF_CTRL_C);
        while (!sound.endSeen()) _ = sys.WaitPort(sound.end_port);
        sound.freeParts();
    }

    fn endSeen(sound: *Sound) bool {
        while (sound.sys.GetMsg(sound.end_port)) |message| {
            if (message == &sound.ended) sound.gone = true;
        }
        return sound.gone;
    }

    fn freeParts(sound: *Sound) void {
        const sys = sound.sys;
        sys.FreeSignal(sound.news_bit);
        sys.DeleteMsgPort(sound.end_port);
        sys.FreeVec(sound.out);
        sys.FreeVec(sound);
    }

    /// The owner's signal for the task's news: up, finished.
    pub fn signal(sound: *const Sound) u32 {
        return @as(u32, 1) << @intCast(sound.news_bit);
    }

    /// Whether any source is read.
    pub fn heard(sound: *const Sound) bool {
        return @atomicLoad(State, &sound.system_state, .acquire) == .reading or @atomicLoad(State, &sound.mic_state, .acquire) == .reading;
    }

    /// The film started: its first picture was taken at `start_us`.
    pub fn begin(sound: *Sound, start_us: u64) void {
        @atomicStore(u64, &sound.start_us, start_us, .release);
    }

    /// The system's sound and the microphone switched, and the
    /// microphone's level, as the film records.
    pub fn set(sound: *Sound, system_on: bool, mic_on: bool, mic_percent: u32) void {
        @atomicStore(u32, &sound.system_on, @intFromBool(system_on), .release);
        @atomicStore(u32, &sound.mic_on, @intFromBool(mic_on), .release);
        @atomicStore(u32, &sound.mic_percent, mic_percent, .release);
        sound.sys.Signal(sound.worker, wake_signal);
    }

    /// The film's sound up to `end_frame` asked for, and waited for until
    /// it is made; the ring is emptied meanwhile through `drain`, which
    /// takes what `pending` has and answers false to give up.
    pub fn finish(sound: *Sound, end_frame: u64, context: anytype, comptime drain: fn (@TypeOf(context), *Sound) bool) void {
        @atomicStore(u64, &sound.end_frame, @max(end_frame, 1), .release);
        sound.sys.Signal(sound.worker, wake_signal);
        while (@atomicLoad(u32, &sound.finished, .acquire) == 0) {
            if (!drain(context, sound)) return;
            if (sound.endSeen()) return;
            _ = sound.sys.Wait(sound.signal() | sound.end_port.sigMask());
        }
        _ = drain(context, sound);
    }

    /// The film's sound made and not yet taken, as far as it runs on in
    /// the ring and, once the end is set, no further than the end:
    /// interleaved, `channels` a frame. Empty for none.
    pub fn pending(sound: *Sound) []const i16 {
        const taken = sound.taken;
        var written = @atomicLoad(u64, &sound.written, .acquire);
        const end_frame = @atomicLoad(u64, &sound.end_frame, .acquire);
        if (end_frame != 0) written = @max(@min(written, end_frame), taken);
        if (written == taken) return &.{};
        const at = taken % out_frames;
        const count = @min(written - taken, out_frames - at);
        return sound.out[@intCast(at * channels)..][0..@intCast(count * channels)];
    }

    /// `frames` of what `pending` gave taken.
    pub fn consumed(sound: *Sound, frames: u64) void {
        @atomicStore(u64, &sound.taken, sound.taken + frames, .release);
        sound.sys.Signal(sound.worker, wake_signal);
    }

    // --- the task --------------------------------------------------------------

    /// What wakes the task besides its reads: the owner's news.
    const wake_signal = exec.SIGBREAKF_CTRL_F;

    fn now(sound: *const Sound) u64 {
        return sound.sys.UptimeUs();
    }

    fn tell(sound: *Sound) void {
        sound.sys.Signal(sound.owner, sound.signal());
    }

    fn run(sound: *Sound) void {
        const sys = sound.sys;
        const port = sys.CreateMsgPort() orelse {
            sound.setState(0, .missing);
            sound.setState(1, .missing);
            @atomicStore(u32, &sound.ready, 1, .release);
            sound.tell();
            return;
        };
        defer sys.DeleteMsgPort(port);
        var tick: timer.TimeRequest = .{};
        tick.node.message.reply_port = port;
        tick.node.message.length = @sizeOf(timer.TimeRequest);
        const have_timer = sys.OpenDevice(timer.TIMERNAME, timer.UNIT_MICROHZ, &tick.node, 0) == 0;
        defer if (have_timer) sys.CloseDevice(&tick.node);
        var ticking = false;

        for (0..2) |which| {
            const wanted = if (which == 0) sound.system_on else sound.mic_on;
            if (@atomicLoad(u32, &wanted, .acquire) != 0) sound.openSource(which, port);
        }
        @atomicStore(u32, &sound.ready, 1, .release);
        sound.tell();

        defer for (0..2) |which| sound.closeSource(which);
        while (@atomicLoad(u32, &sound.halted, .acquire) == 0) {
            if (have_timer and !ticking) {
                tick.node.command = timer.TR_ADDREQUEST;
                tick.time = .{ .secs = 0, .micro = tick_us };
                sys.SendIO(&tick.node);
                ticking = true;
            }
            const got = sys.Wait(port.sigMask() | wake_signal | exec.SIGBREAKF_CTRL_C);
            if (got & exec.SIGBREAKF_CTRL_C != 0) break;
            while (sys.GetMsg(port)) |message| {
                if (message == &tick.node.message) {
                    ticking = false;
                    continue;
                }
                sound.answered(@ptrCast(@alignCast(message)));
            }
            // A source switched on that is not read yet.
            for (0..2) |which| {
                const wanted = if (which == 0) &sound.system_on else &sound.mic_on;
                if (@atomicLoad(u32, wanted, .acquire) != 0 and sound.sources[which].state == .off) sound.openSource(which, port);
            }
            if (@atomicLoad(u32, &sound.finished, .acquire) == 0) sound.make();
        }
        if (ticking) {
            _ = sys.AbortIO(&tick.node);
            _ = sys.WaitIO(&tick.node);
        }
    }

    fn setState(sound: *Sound, which: usize, state: State) void {
        sound.sources[which].state = state;
        @atomicStore(State, if (which == 0) &sound.system_state else &sound.mic_state, state, .release);
    }

    /// Source `which` opened on `port` and its reads sent; missing where
    /// the device will not read it.
    fn openSource(sound: *Sound, which: usize, port: *exec.MsgPort) void {
        const sys = sound.sys;
        const source = &sound.sources[which];
        const buffers = sys.AllocVec(read_count * read_frames * channels * 2, exec.MEMF_ANY);
        const fifo = sys.AllocVec(fifo_frames * channels * 2, exec.MEMF_ANY | exec.MEMF_CLEAR);
        if (buffers == null or fifo == null) {
            if (buffers) |made| sys.FreeVec(made);
            if (fifo) |made| sys.FreeVec(made);
            sound.setState(which, .missing);
            return;
        }
        for (&source.requests) |*slot| {
            slot.* = @ptrCast(@alignCast(sys.CreateIORequest(port, @sizeOf(audio.IOAudio)) orelse {
                sound.dropRequests(source);
                sys.FreeVec(buffers);
                sys.FreeVec(fifo);
                sound.setState(which, .missing);
                return;
            }));
        }
        const first = source.requests[0].?;
        first.format = audio.AUDIO_S16;
        first.channels = channels;
        first.rate = rate;
        first.volume = audio.AUDIO_VOLUME_UNITY;
        // The mix flat - before the master, the equalizer and the
        // output's own volume - or as played; fixed for as long as it is
        // open.
        const flags: u32 = if (source.unit == audio.AUDIO_UNIT_MIX and sound.flat) audio.AUDIOF_FLAT else 0;
        if (sys.OpenDevice(audio.AUDIONAME, source.unit, &first.std.req, flags) != 0) {
            sound.dropRequests(source);
            sys.FreeVec(buffers);
            sys.FreeVec(fifo);
            sound.setState(which, .missing);
            return;
        }
        // The mix is handed over before the output plays it: heard that
        // much later.
        var info: audio.AudioInfo = .{};
        var ask = first.*;
        ask.std.req.command = audio.AUDIOCMD_QUERY;
        ask.std.req.flags = 0;
        ask.std.data = &info;
        ask.std.length = @sizeOf(audio.AudioInfo);
        _ = sys.DoIO(&ask.std.req);
        source.offset_us = if (source.unit == audio.AUDIO_UNIT_MIX and info.rate != 0) @as(u64, info.latency) * 1_000_000 / info.rate else 0;
        for (source.requests[1..]) |maybe| {
            const io = maybe.?;
            io.* = first.*;
            io.std.req.message.reply_port = port;
        }
        source.buffers = @ptrCast(@alignCast(buffers.?));
        source.fifo = @ptrCast(@alignCast(fifo.?));
        source.keeper = .{};
        source.base = 0;
        source.outstanding = 0;
        sound.setState(which, .reading);
        for (source.requests, 0..) |maybe, slot| sound.sendRead(source, maybe.?, slot);
    }

    fn dropRequests(sound: *Sound, source: *Source) void {
        for (&source.requests) |*slot| {
            if (slot.*) |io| sound.sys.DeleteIORequest(&io.std.req);
            slot.* = null;
        }
    }

    fn sendRead(sound: *Sound, source: *Source, io: *audio.IOAudio, slot: usize) void {
        io.std.req.command = exec.CMD_READ;
        io.std.req.flags = 0;
        io.std.data = source.buffers.? + slot * read_frames * channels;
        io.std.length = read_frames * channels * 2;
        io.std.actual = 0;
        sound.sys.SendIO(&io.std.req);
        source.outstanding += 1;
    }

    /// Source `which`'s reads taken back and the device closed.
    fn closeSource(sound: *Sound, which: usize) void {
        const sys = sound.sys;
        const source = &sound.sources[which];
        if (source.requests[0] == null) return;
        if (source.state == .reading or source.state == .gone) {
            for (source.requests) |maybe| {
                const io = maybe orelse continue;
                if (sys.CheckIO(&io.std.req) == null) {
                    _ = sys.AbortIO(&io.std.req);
                    _ = sys.WaitIO(&io.std.req);
                }
            }
            sys.CloseDevice(&source.requests[0].?.std.req);
        }
        sound.dropRequests(source);
        if (source.buffers) |made| sys.FreeVec(made);
        if (source.fifo) |made| sys.FreeVec(made);
        source.buffers = null;
        source.fifo = null;
    }

    /// A read come back: its frames kept, the keeper told when they were
    /// heard, and the read sent again - unless the source went.
    fn answered(sound: *Sound, io: *audio.IOAudio) void {
        const heard_at = sound.now();
        for (&sound.sources, 0..) |*source, which| {
            const slot = for (source.requests, 0..) |maybe, at| {
                if (maybe == io) break at;
            } else continue;
            source.outstanding -= 1;
            const frames: u64 = io.std.actual / (channels * 2);
            const film_start = @atomicLoad(u64, &sound.start_us, .acquire);
            sound.keep(source, io.std.data.?, frames);
            source.keeper.came(frames, heard_at + source.offset_us, if (film_start != 0) film_start else null);
            if (io.std.req.err != 0) {
                // The way in went, or the device would not read: silence
                // from here on.
                if (source.state == .reading) sound.setState(which, .gone);
                return;
            }
            if (source.state == .reading) sound.sendRead(source, io, slot);
            return;
        }
    }

    /// `frames` of `data` added to the source's frames; the oldest go when
    /// there are more than it keeps.
    fn keep(sound: *Sound, source: *Source, data: *anyopaque, frames: u64) void {
        _ = sound;
        const from: [*]const i16 = @ptrCast(@alignCast(data));
        const fifo = source.fifo.?;
        var at = source.keeper.delivered;
        for (0..@intCast(frames)) |frame| {
            const slot: usize = @intCast((at % fifo_frames) * channels);
            fifo[slot] = from[frame * channels];
            fifo[slot + 1] = from[frame * channels + 1];
            at += 1;
        }
        if (at > fifo_frames and source.base < at - fifo_frames) source.base = at - fifo_frames;
    }

    /// The film's sound made up to where the clock says, or to its end.
    fn make(sound: *Sound) void {
        const film_start = @atomicLoad(u64, &sound.start_us, .acquire);
        if (film_start == 0) return;
        const clock = sound.now();
        const end_frame = @atomicLoad(u64, &sound.end_frame, .acquire);
        var target_signed = Keeper.filmFrame(clock -| lag_us, film_start);
        var ending = false;
        if (end_frame != 0) {
            if (sound.end_asked_us == 0) sound.end_asked_us = clock;
            // At the end: up to the last frame, once every source has it
            // or has had long enough.
            if (sound.allDelivered(end_frame) or clock - sound.end_asked_us > end_wait_us) {
                target_signed = @intCast(end_frame);
                ending = true;
            } else {
                target_signed = @min(target_signed, @as(i64, @intCast(end_frame)));
            }
        } else if (!sound.allSettled() and clock - film_start < settle_wait_us) {
            // A source still finding its place, as the film starts.
            return;
        }
        if (target_signed <= 0) return;
        const target: u64 = @intCast(target_signed);
        const taken = @atomicLoad(u64, &sound.taken, .acquire);
        const room_end = taken + out_frames;
        const upto = @min(target, room_end);
        const system_gain: i32 = if (@atomicLoad(u32, &sound.system_on, .acquire) != 0) 256 else 0;
        const mic_gain: i32 = if (@atomicLoad(u32, &sound.mic_on, .acquire) != 0) @intCast(@min(@atomicLoad(u32, &sound.mic_percent, .acquire), 400) * 256 / 100) else 0;
        var late: u64 = 0;
        while (sound.made < upto) : (sound.made += 1) {
            var left: i32 = 0;
            var right: i32 = 0;
            var missed = false;
            if (system_gain != 0 and !sound.add(&sound.sources[0], sound.made, system_gain, &left, &right)) missed = true;
            if (mic_gain != 0 and !sound.add(&sound.sources[1], sound.made, mic_gain, &left, &right)) missed = true;
            if (missed) late += 1;
            const slot: usize = @intCast((sound.made % out_frames) * channels);
            sound.out[slot] = clip(left);
            sound.out[slot + 1] = clip(right);
        }
        @atomicStore(u64, &sound.written, sound.made, .release);
        if (late != 0) @atomicStore(u64, &sound.late, sound.late + late, .release);
        // What will not be wanted again goes.
        for (&sound.sources) |*source| {
            if (source.fifo == null) continue;
            const next = source.keeper.frameOf(sound.made) orelse continue;
            const keep_from = next - history_frames;
            if (keep_from > 0 and @as(u64, @intCast(keep_from)) > source.base) source.base = @min(@as(u64, @intCast(keep_from)), source.keeper.delivered);
        }
        var dropped: u64 = 0;
        var repeated: u64 = 0;
        for (sound.sources) |source| {
            dropped += source.keeper.dropped;
            repeated += source.keeper.repeated;
        }
        @atomicStore(u64, &sound.dropped, dropped, .release);
        @atomicStore(u64, &sound.repeated, repeated, .release);
        // The recording told of new sound, and of the end - which can come
        // with no new frame, all of them taken already, or past frames
        // made while the last picture was encoded, which are not handed
        // over (`pending`).
        const done = ending and sound.made >= end_frame;
        if (done) @atomicStore(u32, &sound.finished, 1, .release);
        if (sound.made != taken or done) sound.tell();
    }

    /// Film frame `film` of a source added in at `gain` (256 as heard);
    /// false where a source read had not handed it over in time.
    fn add(_: *Sound, source: *const Source, film: u64, gain: i32, left: *i32, right: *i32) bool {
        if (source.state != .reading and source.state != .gone) return true;
        const fifo = source.fifo orelse return true;
        const index = source.keeper.frameOf(film) orelse return true;
        if (index < 0) return true;
        const at: u64 = @intCast(index);
        if (at < source.base) return true;
        if (at >= source.keeper.delivered) return source.state != .reading;
        const slot: usize = @intCast((at % fifo_frames) * channels);
        left.* += @divTrunc(@as(i32, fifo[slot]) * gain, 256);
        right.* += @divTrunc(@as(i32, fifo[slot + 1]) * gain, 256);
        return true;
    }

    /// Whether every source read has found its place.
    fn allSettled(sound: *const Sound) bool {
        for (sound.sources) |source| {
            if (source.state == .reading and !source.keeper.settled) return false;
        }
        return true;
    }

    /// Whether every source read has handed over its frames up to film
    /// frame `film`.
    fn allDelivered(sound: *const Sound, film: u64) bool {
        for (sound.sources) |source| {
            if (source.state != .reading) continue;
            const index = source.keeper.frameOf(film) orelse continue;
            if (index > 0 and @as(u64, @intCast(index)) > source.keeper.delivered) return false;
        }
        return true;
    }
};

fn clip(value: i32) i16 {
    return @intCast(@max(-32768, @min(32767, value)));
}

fn soundEntry(sys: *ExecBase) callconv(.c) void {
    const sound: *Sound = @ptrCast(@alignCast(sys.FindTask(null).?.user_data.?));
    sound.run();
    // Whoever waits on news hears that it ended too.
    sound.tell();
}

comptime {
    if (read_frames * read_count >= fifo_frames) @compileError("the reads out must fit in a source's frames");
}
