// SPDX-License-Identifier: MIT
//! A film's sound: decoded by videocodec.library into one stream of
//! audio.device, on a process of its own - and the clock the pictures are
//! shown by. It is compiled into whatever plays a film, as the module
//! `filmsound`: SYS:Programs/Movie and videocodec.datatype play one with
//! this same process.
//!
//! **On a process of its own.** The decoding and the writes run on a
//! process of the player's, above every program, so that nothing the
//! player does - decoding a picture, putting it down, a requester - holds
//! the sound up. videocodec lets the pictures and the sound of one film
//! be decoded by two tasks at once. The player gives the process orders
//! (`Order`: start, pause, halt, a volume) and waits for each to be done;
//! what the process says unasked is that the sound has played out, by a
//! signal (`signal`), after which the player reads `state`. The process
//! is started by `create` and told to end by `destroy`, which waits for
//! exec's word that it is gone (`NP_EndMsg`): the code it runs is the
//! player's.
//!
//! **The ports belong to the task that made them**, so `create` is called
//! on the one task that gives the orders and asks where the sound is -
//! Movie's window, videocodec.datatype's own decoder process - and
//! `destroy` by that same task. That task is also the one signalled when
//! the sound has played out.
//!
//! **Three buffers go round** on the stream - one playing, one queued,
//! one being filled - each written again as it comes back (`refill`).
//!
//! **Where the sound is** is the stream's position: the frames the
//! device has played since it was opened (AUDIOCMD_QUERY), less what is
//! still on its way out (the output's latency). A start notes the
//! position it was given at and the film's time it starts from, so the
//! time being heard (`heard`) is that time and the frames played since,
//! in microseconds. The player asks with a request of its own, a copy of
//! the opened one, so the two never share one. The device says its
//! position in steps - 512 frames on an HD Audio output, 10.67 ms at
//! 48 kHz, longer than a picture of a 60-frame film lasts - so between
//! two steps the time is carried on by the machine's clock (`Clock`), and
//! the pictures come at even times.
//!
//! **Moving** is the player's: it halts the sound - what is queued taken
//! back (CMD_FLUSH) - moves the film (SeekVideo, which moves the sound
//! with the pictures) and starts the sound again from where it landed.
//! A pause holds the stream (CMD_STOP), and its position with it.
//!
//! **At a rate** (`setRate`, 16.16, as `VDTA_PlaybackRate` says) the sound
//! is time-stretched at its own pitch, as Chrome plays a film at a
//! `playbackRate` (the module `timestretch`, Chrome's WSOLA), and each
//! buffer goes out marked with the place in the film it begins at and
//! the rate it was made at (`Mark`): the time heard is the mark's place
//! and the frames played since at its rate, as Chrome's `AudioClock`
//! counts it, so the pictures keep with the sound through a change of
//! rate - which is heard from the next buffer filled. The stretcher's
//! memory is had the first time the rate is not 1.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const audio = sdk.devices.audio;
const audiocontrol = sdk.devices.audiocontrol;
const vc = sdk.videocodec;
const utility = sdk.utility;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const VideoCodecBase = sdk.interface.videocodec.VideoCodecBase;
const TagItem = utility.TagItem;
const ts = @import("timestretch.zig");

/// A rate of 1, 16.16; and the rates the sound is played at, as
/// movieclass's `VDTA_PlaybackRate` takes them.
pub const unity = ts.unity;
pub const least_rate = ts.least_rate;
pub const most_rate = ts.most_rate;

/// Frames a buffer holds, and how many buffers go round: a third of a
/// second at 48 kHz.
const buffer_frames = 4096;
const buffer_count = 3;

/// The sound's process: above every program, so the player's work never
/// holds it up.
const process_priority = 5;
const process_stack = 4096 * @sizeOf(usize);

pub const State = enum { idle, playing, paused, ended };

/// The longest step of the device's position the clock carries on over:
/// a position that stops for longer - the sound played out, or starved -
/// stops the time with it.
const most_step_us = 50_000;

/// The time heard between the device's steps: the machine's clock
/// (UptimeUs) and how far the film's time is from it, `offset`. Each time
/// the position is read it says where the time is to within a step: at
/// or after the time the position says, and before the next step - the
/// length of a step being the shortest seen between two. A clock that has
/// run out of that is moved to its nearer end, so over a few steps the
/// offset settles where the steps fall, and the time moves on as evenly
/// as the machine's clock while it follows the sound. A stream that stops
/// - played out, or starved - stops the clock a step later at most. It
/// never goes back: what was said is held until the clock passes it.
pub const Clock = struct {
    /// The film's time at the machine's clock `anchor_us`, from which it
    /// goes on at `rate` (16.16): as fast as the machine's clock at 1.
    anchor_time: i64 = 0,
    anchor_us: i64 = 0,
    rate: u32 = unity,
    /// The time the position said last, and the length of a step: 0
    /// until two steps have been seen.
    step_time: i64 = 0,
    step_us: u64 = 0,
    /// The time last said.
    said: i64 = 0,
    known: bool = false,

    fn carried(clock: *const Clock, now: i64) i64 {
        return clock.anchor_time + @divFloor((now - clock.anchor_us) * clock.rate, unity);
    }

    /// The time to say for `time`, what the position says, read at
    /// `now_us` (UptimeUs).
    pub fn at(clock: *Clock, time: i64, now_us: u64) i64 {
        const now: i64 = @intCast(now_us);
        if (!clock.known) {
            clock.* = .{ .anchor_time = time, .anchor_us = now, .rate = clock.rate, .step_time = time, .said = time, .known = true };
            return time;
        }
        if (time > clock.step_time) {
            const length = @min(@as(u64, @intCast(time - clock.step_time)), most_step_us);
            if (clock.step_us == 0 or length < clock.step_us) clock.step_us = length;
        }
        clock.step_time = time;
        const now_carried = clock.carried(now);
        const latest = time + @as(i64, @intCast(clock.step_us));
        if (now_carried < time) {
            clock.anchor_time += time - now_carried;
        } else if (now_carried > latest) {
            clock.anchor_time -= now_carried - latest;
        }
        clock.said = @max(clock.carried(now), clock.said);
        return clock.said;
    }

    /// The time goes on at `rate` (16.16) from `now_us`: from where it
    /// has come to, its step as long in the film's time as the device's
    /// steps are at that rate.
    pub fn setRate(clock: *Clock, rate: u32, now_us: u64) void {
        if (rate == clock.rate or rate == 0) return;
        if (clock.known) {
            const now: i64 = @intCast(now_us);
            clock.anchor_time = clock.carried(now);
            clock.anchor_us = now;
            clock.step_us = clock.step_us * rate / clock.rate;
        }
        clock.rate = rate;
    }

    /// Started afresh by the next time read: after a start, a pause, a
    /// halt.
    pub fn forget(clock: *Clock) void {
        clock.known = false;
    }
};

const Mark = ts.Mark;
const marks_kept = ts.marks_kept;

/// The time heard, and the rate it goes on at.
const Heard = struct { time: i64, rate: u32 };

/// What the decoder gives, as timestretch reads it.
const FilmSource = struct {
    vcb: *VideoCodecBase,
    film: *vc.VideoStream,

    pub fn read(src: FilmSource, into: [*]i16, frames: u32) u32 {
        const got = src.vcb.DecodeVideoSound(src.film, into, frames);
        return if (got <= 0) 0 else @intCast(got);
    }
};

/// What the player tells the process to do.
const What = enum(u32) { start, pause, halt, volume, rate, quit };

/// One order, on the player's stack until it is answered.
const Order = struct {
    message: exec.Message = .{},
    what: What,
    /// `start`'s time, `pause`'s and `start`'s hold, `volume`'s percent,
    /// `rate`'s rate.
    time: i64 = 0,
    number: u32 = 0,
    answer: i32 = 0,
};

pub const Sound = struct {
    sys: *ExecBase,
    vcb: *VideoCodecBase,
    film: *vc.VideoStream,
    /// The sound's rate and channels, as the film's info says.
    rate: u32,
    channels: u32,

    // --- the player's ---------------------------------------------------------
    /// The task that made the ports: it gives the orders, reads the clock
    /// and is signalled with `news_bit` when the sound has played out.
    owner: *exec.Task,
    news_bit: i8,
    /// Where orders are answered, and exec's word that the process ended.
    reply_port: *exec.MsgPort,
    ended: exec.Message = .{},
    gone: bool = false,
    /// The player's own request for the position, and its port.
    query: *audio.IOAudio,
    query_port: *exec.MsgPort,
    /// The first order: answered once the process has set itself up.
    hello: ?*Order = null,

    // --- the process's --------------------------------------------------------
    orders: *exec.MsgPort = undefined,
    /// Where the writes come back.
    port: *exec.MsgPort = undefined,
    writes: [buffer_count]*audio.IOAudio = undefined,
    /// For the commands - flush, stop, start, the form - and their port.
    control: *audio.IOAudio = undefined,
    control_port: *exec.MsgPort = undefined,
    samples: [*]i16,
    /// Whether the device stream is open; the error when it is not.
    opened: bool = false,
    open_error: i32 = 0,
    state: State = .idle,
    volume: u32 = 100,
    /// The position at the start, and the film's time there.
    base_position: u32 = 0,
    base_time: i64 = 0,
    /// The output's latency, in frames at its rate.
    latency: u32 = 0,
    out_rate: u32 = 0,
    sent: [buffer_count]bool = @splat(false),
    outstanding: u32 = 0,
    next: usize = 0,
    /// The decoding has reached the end of the sound.
    ending: bool = false,
    /// The time heard between the device's steps; the player's.
    clock: Clock = .{},
    /// The rate the next buffer is made at (`setRate`), and the
    /// stretcher it is made by, once one is wanted; the process's.
    rate_now: u32 = unity,
    stretch: ?ts.Stretch = null,
    stretch_memory: ?*anyopaque = null,
    /// The frames sent since the start, and the place in the film the
    /// next buffer begins at (16.16 frames of the sound); the process's.
    out_written: u32 = 0,
    media_next: u64 = 0,
    /// The buffers sent last, oldest first: written by the process, read
    /// by the player, under `marks_lock`.
    marks_lock: exec.Lock = .{},
    marks: [marks_kept]Mark = @splat(.{}),
    marks_count: u32 = 0,

    /// The process started on the film's sound and set up - the device
    /// stream opened in the film's form at `percent`, the process called
    /// `name` - or null when it cannot be. A machine with no sound has a
    /// process all the same: `opened` is false, and every start is silent.
    pub fn create(sys: *ExecBase, dl: *DosBase, vcb: *VideoCodecBase, film: *vc.VideoStream, info: *const vc.VideoStreamInfo, percent: u32, name: [*:0]const u8) ?*Sound {
        const channels: u32 = @max(info.sound_channels, 1);
        const memory = sys.AllocVec(@sizeOf(Sound), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
        const buffers = sys.AllocVec(buffer_count * buffer_frames * channels * @sizeOf(i16), exec.MEMF_ANY);
        const reply_port = sys.CreateMsgPort();
        const query_port = sys.CreateMsgPort();
        const query: ?*audio.IOAudio = @ptrCast(@alignCast(sys.CreateIORequest(query_port, @sizeOf(audio.IOAudio))));
        const news_bit = sys.AllocSignal(-1);
        if (buffers == null or reply_port == null or query == null or news_bit < 0) {
            if (news_bit >= 0) sys.FreeSignal(news_bit);
            if (query) |made| sys.DeleteIORequest(&made.std.req);
            sys.DeleteMsgPort(query_port);
            sys.DeleteMsgPort(reply_port);
            if (buffers) |made| sys.FreeVec(made);
            sys.FreeVec(memory);
            return null;
        }
        const sound: *Sound = @ptrCast(@alignCast(memory));
        sound.* = .{
            .sys = sys,
            .vcb = vcb,
            .film = film,
            .rate = @max(info.sound_rate, 1),
            .channels = channels,
            .owner = sys.FindTask(null).?,
            .news_bit = news_bit,
            .reply_port = reply_port.?,
            .query = query.?,
            .query_port = query_port.?,
            .samples = @ptrCast(@alignCast(buffers.?)),
            .volume = percent,
        };
        sound.ended = .{ .reply_port = sound.reply_port, .length = @sizeOf(exec.Message) };
        sys.InitLock(&sound.marks_lock, "film sound", exec.LOCKORDER_DRIVER, 0);

        var hello = Order{ .message = .{ .reply_port = sound.reply_port, .length = @sizeOf(Order) }, .what = .start };
        sound.hello = &hello;
        const tags = [_]TagItem{
            .{ .tag = dos.NP_Entry, .data = @intFromPtr(&soundEntry) },
            .{ .tag = dos.NP_Name, .data = @intFromPtr(name) },
            .{ .tag = dos.NP_UserData, .data = @intFromPtr(sound) },
            .{ .tag = dos.NP_StackSize, .data = process_stack },
            .{ .tag = dos.NP_Priority, .data = @bitCast(@as(isize, process_priority)) },
            .{ .tag = dos.NP_EndMsg, .data = @intFromPtr(&sound.ended) },
            .{},
        };
        if (dl.CreateNewProc(&tags) == null) {
            sound.freeWindowParts();
            return null;
        }
        sound.waitFor(&hello.message);
        sound.hello = null;
        if (hello.answer != 0) {
            // The process could not set itself up, and has ended.
            sound.waitFor(&sound.ended);
            sound.freeWindowParts();
            return null;
        }
        if (sound.opened) {
            sound.query.* = sound.control.*;
            sound.query.std.req.message.reply_port = sound.query_port;
            sound.readOutput();
        }
        return sound;
    }

    /// The process told to end - the device given back - and waited for
    /// until it is gone; then the rest.
    pub fn destroy(sound: *Sound) void {
        _ = sound.order(.quit, 0, 0);
        sound.waitFor(&sound.ended);
        sound.freeWindowParts();
    }

    fn freeWindowParts(sound: *Sound) void {
        const sys = sound.sys;
        sys.FreeSignal(sound.news_bit);
        sys.DeleteIORequest(&sound.query.std.req);
        sys.DeleteMsgPort(sound.query_port);
        sys.DeleteMsgPort(sound.reply_port);
        sys.FreeVec(sound.samples);
        sys.FreeVec(sound);
    }

    /// The player's signal for a sound that has played out: `state` is
    /// to be read when it comes.
    pub fn signal(sound: *const Sound) u32 {
        return @as(u32, 1) << @intCast(sound.news_bit);
    }

    /// The sound played from where the film's sound is, counted as the
    /// film's `time`; held at once when `held`. What was playing is halted
    /// first.
    pub fn start(sound: *Sound, time: i64, held: bool) void {
        _ = sound.order(.start, time, @intFromBool(held));
        sound.clock.forget();
    }

    pub fn pause(sound: *Sound, held: bool) void {
        _ = sound.order(.pause, 0, @intFromBool(held));
        sound.clock.forget();
    }

    /// Silent, what was queued taken back, and nothing more decoded: what
    /// the player does before it moves the film.
    pub fn halt(sound: *Sound) void {
        _ = sound.order(.halt, 0, 0);
        sound.clock.forget();
    }

    /// The volume in percent of as recorded, 100 as it is.
    pub fn setVolume(sound: *Sound, percent: u32) void {
        _ = sound.order(.volume, 0, percent);
    }

    /// The sound played at `rate` (16.16, `least_rate` to `most_rate`)
    /// at its own pitch, from the next buffer filled.
    pub fn setRate(sound: *Sound, rate: u32) void {
        _ = sound.order(.rate, 0, @min(@max(rate, least_rate), most_rate));
    }

    /// The film's time being heard, in microseconds - carried on between
    /// the device's steps while it plays, at the rate it was made at;
    /// null while nothing plays - halted, or on a machine with no sound.
    pub fn heard(sound: *Sound) ?i64 {
        const h = sound.positionTime() orelse return null;
        if (sound.state != .playing) {
            sound.clock.forget();
            return h.time;
        }
        const now = sound.sys.UptimeUs();
        sound.clock.setRate(h.rate, now);
        return sound.clock.at(h.time, now);
    }

    /// The time the device's position says, by the marks of the buffers
    /// sent, and the rate it was made at there.
    fn positionTime(sound: *Sound) ?Heard {
        if (!sound.opened or sound.state == .idle) return null;
        const io = sound.query;
        io.std.req.command = audio.AUDIOCMD_QUERY;
        io.std.data = null;
        _ = sound.sys.DoIO(&io.std.req);
        const behind: u32 = if (sound.out_rate != 0)
            @intCast(@min(@as(u64, sound.latency) * sound.rate / sound.out_rate, 0xFFFF_FFFF))
        else
            0;
        const since = io.position -% sound.base_position;
        // A position from before the start - a write still on its way in
        // - is the start.
        const played: u32 = if (@as(i32, @bitCast(since)) < 0) 0 else since - @min(behind, since);
        const sys = sound.sys;
        sys.AcquireLock(&sound.marks_lock);
        const place = ts.placeOf(sound.marks[0..sound.marks_count], played, sound.rate_now);
        sys.ReleaseLock(&sound.marks_lock);
        const whole = place.media >> 16;
        const part = place.media & 0xFFFF;
        const us = whole * 1_000_000 / sound.rate + part * 1_000_000 / (@as(u64, sound.rate) << 16);
        return .{ .time = sound.base_time + @as(i64, @intCast(@min(us, @as(u64, 1) << 62))), .rate = place.rate };
    }

    /// How far behind the device's position the sound is heard, and the
    /// rate the output runs at.
    fn readOutput(sound: *Sound) void {
        var device_info: audio.AudioInfo = .{};
        sound.query.std.req.command = audio.AUDIOCMD_QUERY;
        sound.query.std.data = &device_info;
        sound.query.std.length = @sizeOf(audio.AudioInfo);
        if (sound.sys.DoIO(&sound.query.std.req) == 0 and device_info.rate != 0) {
            sound.latency = device_info.latency;
            sound.out_rate = device_info.rate;
        }
    }

    /// An order given to the process and waited for: its answer.
    fn order(sound: *Sound, what: What, time: i64, number: u32) i32 {
        var given = Order{ .what = what, .time = time, .number = number };
        given.message = .{ .reply_port = sound.reply_port, .length = @sizeOf(Order) };
        sound.sys.PutMsg(sound.orders, &given.message);
        sound.waitFor(&given.message);
        return given.answer;
    }

    /// Messages taken from the player's port until `wanted` is among them;
    /// exec's word that the process is gone is noted on the way.
    fn waitFor(sound: *Sound, wanted: *exec.Message) void {
        const sys = sound.sys;
        if (wanted == &sound.ended and sound.gone) return;
        while (true) {
            while (sys.GetMsg(sound.reply_port)) |message| {
                if (message == &sound.ended) sound.gone = true;
                if (message == wanted) return;
            }
            _ = sys.WaitPort(sound.reply_port);
        }
    }

    // --- the process ------------------------------------------------------------

    /// The device stream opened and the requests made, on the process:
    /// false with nothing left over when that cannot be.
    fn setUp(sound: *Sound) bool {
        const sys = sound.sys;
        const orders = sys.CreateMsgPort() orelse return false;
        const port = sys.CreateMsgPort() orelse {
            sys.DeleteMsgPort(orders);
            return false;
        };
        const control_port = sys.CreateMsgPort() orelse {
            sys.DeleteMsgPort(port);
            sys.DeleteMsgPort(orders);
            return false;
        };
        var requests: [buffer_count + 1]?*audio.IOAudio = @splat(null);
        for (&requests) |*slot| {
            slot.* = @ptrCast(@alignCast(sys.CreateIORequest(port, @sizeOf(audio.IOAudio))));
        }
        const all_made = for (requests) |made| {
            if (made == null) break false;
        } else true;
        if (!all_made) {
            for (requests) |made| {
                if (made) |io| sys.DeleteIORequest(&io.std.req);
            }
            sys.DeleteMsgPort(control_port);
            sys.DeleteMsgPort(port);
            sys.DeleteMsgPort(orders);
            return false;
        }
        // The stream opened in the film's form; without the device every
        // start is silent, and the player keeps time by the timer.
        const opening = requests[0].?;
        opening.format = audio.AUDIO_S16;
        opening.channels = @intCast(sound.channels);
        opening.rate = sound.rate;
        opening.volume = audiocontrol.volumeOf(sound.volume);
        opening.pan = 0;
        const open_error = sys.OpenDevice(audio.AUDIONAME, audio.AUDIO_UNIT_PLAY, &opening.std.req, 0);
        // The others on the same stream: copies of the opened request.
        for (requests[1..]) |made| made.?.* = opening.*;
        requests[buffer_count].?.std.req.message.reply_port = control_port;
        sound.orders = orders;
        sound.port = port;
        for (&sound.writes, requests[0..buffer_count]) |*write, made| write.* = made.?;
        sound.control = requests[buffer_count].?;
        sound.control_port = control_port;
        sound.opened = open_error == 0;
        sound.open_error = open_error;
        return true;
    }

    /// Orders obeyed and writes refilled, until the order to end: then
    /// everything given back.
    fn serve(sound: *Sound) void {
        const sys = sound.sys;
        const wanted = sound.orders.sigMask() | sound.port.sigMask();
        while (true) {
            _ = sys.Wait(wanted);
            while (sys.GetMsg(sound.orders)) |message| {
                const given: *Order = @alignCast(@fieldParentPtr("message", message));
                if (given.what == .quit) {
                    sound.tearDown();
                    sys.ReplyMsg(message);
                    return;
                }
                sound.obey(given);
                sys.ReplyMsg(message);
            }
            sound.refill();
        }
    }

    fn obey(sound: *Sound, given: *Order) void {
        switch (given.what) {
            .start => sound.startAt(given.time, given.number != 0),
            .pause => sound.hold(given.number != 0),
            .halt => sound.stopSound(),
            .volume => {
                sound.volume = @min(given.number, 200);
                sound.setForm();
            },
            .rate => sound.rate_now = @min(@max(given.number, least_rate), most_rate),
            .quit => {},
        }
    }

    fn tearDown(sound: *Sound) void {
        const sys = sound.sys;
        sound.stopSound();
        if (sound.stretch_memory) |memory| sys.FreeVec(memory);
        sound.stretch_memory = null;
        sound.stretch = null;
        if (sound.opened) sys.CloseDevice(&sound.writes[0].std.req);
        for (sound.writes) |io| sys.DeleteIORequest(&io.std.req);
        sys.DeleteIORequest(&sound.control.std.req);
        sys.DeleteMsgPort(sound.control_port);
        sys.DeleteMsgPort(sound.port);
        sys.DeleteMsgPort(sound.orders);
    }

    fn command(sound: *Sound, which: u16) void {
        if (!sound.opened) return;
        sound.control.std.req.command = which;
        _ = sound.sys.DoIO(&sound.control.std.req);
    }

    /// The film's form and the volume set on the stream.
    fn setForm(sound: *Sound) void {
        if (!sound.opened) return;
        const io = sound.control;
        io.std.req.command = audio.AUDIOCMD_SETPARAMS;
        io.format = audio.AUDIO_S16;
        io.channels = @intCast(sound.channels);
        io.rate = sound.rate;
        io.volume = audiocontrol.volumeOf(sound.volume);
        io.pan = 0;
        _ = sound.sys.DoIO(&io.std.req);
    }

    /// The device's position: frames played since the stream was opened.
    fn position(sound: *Sound) u32 {
        const io = sound.control;
        io.std.req.command = audio.AUDIOCMD_QUERY;
        io.std.data = null;
        _ = sound.sys.DoIO(&io.std.req);
        return io.position;
    }

    /// The sound played from here, counted as `time`: the buffers filled
    /// and sent - after a hold, when `held`.
    fn startAt(sound: *Sound, time: i64, held: bool) void {
        sound.stopSound();
        if (!sound.opened) return;
        sound.base_position = sound.position();
        sound.base_time = time;
        sound.out_written = 0;
        sound.media_next = 0;
        sound.sys.AcquireLock(&sound.marks_lock);
        sound.marks_count = 0;
        sound.sys.ReleaseLock(&sound.marks_lock);
        sound.ending = false;
        sound.next = 0;
        if (held) sound.command(exec.CMD_STOP);
        sound.state = if (held) .paused else .playing;
        for (0..buffer_count) |n| {
            if (!sound.fillAndSend(n)) break;
        }
        if (sound.outstanding == 0) sound.playedOut();
    }

    /// Buffer `n` decoded - stretched at the rate - marked and written:
    /// false when the sound has ended.
    fn fillAndSend(sound: *Sound, n: usize) bool {
        const buffer = sound.samples + n * buffer_frames * sound.channels;
        var rate = sound.rate_now;
        if (rate != unity and sound.stretch == null) sound.makeStretch();
        const source = FilmSource{ .vcb = sound.vcb, .film = sound.film };
        var got: u32 = 0;
        if (sound.stretch) |*s| {
            got = s.render(buffer, buffer_frames, @as(f64, @floatFromInt(rate)) / unity, source);
        } else {
            // Without the stretcher's memory, as it is.
            rate = unity;
            got = source.read(buffer, buffer_frames);
        }
        if (got == 0) {
            sound.ending = true;
            return false;
        }
        sound.mark(got, rate);
        const io = sound.writes[n];
        io.std.req.command = exec.CMD_WRITE;
        io.std.req.flags = 0;
        io.std.data = buffer;
        io.std.length = @as(u64, @intCast(got)) * sound.channels * @sizeOf(i16);
        io.loops = 1;
        sound.sys.SendIO(&io.std.req);
        sound.sent[n] = true;
        sound.outstanding += 1;
        return true;
    }

    /// The stretcher made, the first time the rate is not 1; none where
    /// there is no memory for it, and the sound is played as it is.
    fn makeStretch(sound: *Sound) void {
        const memory = sound.sys.AllocVec(ts.bytesFor(sound.rate, sound.channels), exec.MEMF_ANY) orelse return;
        sound.stretch_memory = memory;
        sound.stretch = ts.Stretch.init(@ptrCast(@alignCast(memory)), sound.rate, sound.channels);
    }

    /// The buffer of `frames` just made at `rate` marked, as the time heard
    /// is told from.
    fn mark(sound: *Sound, frames: u32, rate: u32) void {
        const m = Mark{ .out_start = sound.out_written, .frames = frames, .media = sound.media_next, .rate = rate };
        sound.out_written +%= frames;
        sound.media_next += @as(u64, frames) * rate;
        const sys = sound.sys;
        sys.AcquireLock(&sound.marks_lock);
        ts.addMark(&sound.marks, &sound.marks_count, m);
        sys.ReleaseLock(&sound.marks_lock);
    }

    /// The writes that came back refilled and sent again, in the order
    /// they went; the player told once the last has played.
    fn refill(sound: *Sound) void {
        const sys = sound.sys;
        while (sound.outstanding > 0) {
            const io = sound.writes[sound.next];
            if (sys.CheckIO(&io.std.req) == null) break;
            _ = sys.WaitIO(&io.std.req);
            sound.sent[sound.next] = false;
            sound.outstanding -= 1;
            if (!sound.ending) _ = sound.fillAndSend(sound.next);
            sound.next = (sound.next + 1) % buffer_count;
        }
        if (sound.outstanding == 0 and sound.ending and (sound.state == .playing or sound.state == .paused)) sound.playedOut();
    }

    fn playedOut(sound: *Sound) void {
        sound.state = .ended;
        sound.sys.Signal(sound.owner, sound.signal());
    }

    fn hold(sound: *Sound, held: bool) void {
        if (sound.state != .playing and sound.state != .paused) return;
        sound.command(if (held) exec.CMD_STOP else exec.CMD_START);
        sound.state = if (held) .paused else .playing;
    }

    /// What is queued taken back and waited for; the stream let go of a
    /// hold, for the next start.
    fn stopSound(sound: *Sound) void {
        const sys = sound.sys;
        if (sound.outstanding != 0) {
            sound.command(exec.CMD_FLUSH);
            for (sound.writes, &sound.sent) |io, *busy| {
                if (!busy.*) continue;
                _ = sys.WaitIO(&io.std.req);
                busy.* = false;
            }
            sound.outstanding = 0;
        }
        if (sound.stretch) |*s| s.flush();
        sound.command(exec.CMD_START);
        sound.state = .idle;
    }
};

/// The sound's process: set up, the player told, orders served until the
/// last.
fn soundEntry(sys: *ExecBase) callconv(.c) void {
    const sound: *Sound = @ptrCast(@alignCast(sys.FindTask(null).?.user_data.?));
    const hello = sound.hello.?;
    if (!sound.setUp()) {
        hello.answer = -1;
        sys.ReplyMsg(&hello.message);
        return;
    }
    // The player goes on from here: `hello` is its, and not touched again.
    sys.ReplyMsg(&hello.message);
    sound.serve();
}
