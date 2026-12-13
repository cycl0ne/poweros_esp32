// SPDX-License-Identifier: MIT
//! A recording: what is seen of the display, a window or a part of the
//! display, read back by rtg.library's capture as often as the pictures
//! a second asked for allow, written into a film by videocodec.library
//! with what the machine plays and the microphone (`sound.zig`).
//!
//! **The pictures.** At each tick of the rate the capture is read
//! (`ReadDisplayCapture`): a still screen answers that nothing changed,
//! and nothing is written - the film shows the picture before for as long
//! as it stays (`VCA_FrameTimes`); otherwise the picture is written at
//! the time it was read, counted from the first. A picture that takes
//! longer than a tick to encode lets the ticks it took go by. The
//! pictures are handed to the writer as the display has them, BGRA, so
//! an encoder that converts them itself - a chip's - is given them as
//! they are (`VCA_PictureFormat`).
//!
//! **What is read.** The display: the board the front screen is on, all
//! of it as the monitor shows it - a mode changed ends the recording. A
//! part: a box of that display. A window: its own buffer on a composed
//! screen - whole where others lie over it, with nothing of them - looked
//! at before each read: moved, the capture is told where it is seen, so
//! the pointer lands right; sized, the capture is made again for the new
//! size, the film keeping its own (a window grown past it is cut, one
//! shrunk shown on black) - also when the buffer is made smaller between
//! the look and the read, which the read answers with `RTGERR_BOUNDS`
//! and nothing read; closed, the recording ends. A window whose
//! screen is not composed has no buffer of its own, and the display's box
//! under it is read instead.
//!
//! **The sound** is one stream from the first picture on, made by the
//! sound's task on the same clock as the pictures' times; between
//! pictures what it made is handed to the writer. At the end a last
//! picture is written at the moment the recording stopped - unless that
//! comes less than a picture's time after the one before, which then
//! stands for the rest, so no two pictures lie closer than the film's
//! rate - and the sound made for as long as the last picture lasts, so
//! the film's two tracks are as long.
//!
//! The recording runs on the task that calls `run`: the shell's, or a
//! process of the window's own. `halt`, from any task, ends it; the
//! window reads how far it is (`Progress`) while it runs.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const rtg = sdk.rtg;
const layers = sdk.layers;
const intuition = sdk.intuition;
const media = sdk.media;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const timer = sdk.devices.timer;
const utility = sdk.utility;
const TagItem = utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const RtgBase = sdk.interface.rtg.RtgBase;
const VideoCodecBase = sdk.interface.videocodec.VideoCodecBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const LayersBase = sdk.interface.layers.LayersBase;
const wn = intuition.windows;
const sc = intuition.screens;
const settings_file = @import("settings.zig");
const sound_file = @import("sound.zig");
const Sound = sound_file.Sound;
const What = settings_file.What;
const Kind = settings_file.Kind;
const Codec = settings_file.Codec;

/// What to record and how.
pub const Plan = struct {
    what: What = .display,
    /// The board whose display is read: the front screen's.
    board: *rtg.RtgBoard,
    /// The window, by its number (`WA_Number`), for `.window`.
    window: u32 = 0,
    /// The part of the display, for `.part`.
    box: rtg.RtgRect = .{},
    /// The film's file.
    path: [*:0]const u8,
    kind: Kind = .mp4,
    codec: Codec = .h264,
    quality: u32 = 70,
    fps: u32 = 30,
    pointer: bool = true,
    /// What the machine plays - as it is mixed, before the output's
    /// volume and equalizer, with `flat` - and the microphone at its
    /// level in percent.
    sound: bool = true,
    flat: bool = false,
    mic: bool = false,
    mic_level: u32 = 100,
    /// How long, at most; 0 until it is stopped.
    seconds: u32 = 0,
};

/// Why a recording did not start, or ended before it was stopped.
pub const Failure = enum(u32) {
    none,
    no_memory,
    /// The display, the part or the window could not be read: `code` is
    /// rtg.library's error, 0 where it gave none.
    no_capture,
    /// The film could not be made: `code` is videocodec.library's error.
    no_writer,
    /// A picture or the sound could not be written: `code` says why.
    writing,
    /// The display's mode changed, or it went.
    display_changed,
    /// The window recorded was closed.
    window_closed,
    /// No timer, or no process for the sound.
    no_timer,
};

/// Where a recording is: read by the window while it runs.
pub const State = enum(u32) { starting, recording, finishing, done };

/// What the window shows of a recording that runs, kept up to date each
/// picture: each field written by the recording alone.
pub const Progress = struct {
    state: State = .starting,
    /// How long the film is so far, and its bytes: the pictures' and the
    /// sound's.
    film_us: u64 = 0,
    bytes: u64 = 0,
    /// The pictures written, and those of the last whole second.
    pictures: u32 = 0,
    last_second: u32 = 0,
};

/// The core times of every core, read at the start and at the end: how
/// busy the machine was.
const max_cores = 64;

pub const Recording = struct {
    sys: *ExecBase,
    dl: *DosBase,
    rb: *RtgBase,
    vcb: *VideoCodecBase,
    ib: *IntuitionBase,
    lb: *LayersBase,
    plan: Plan,

    /// Set by `halt`, read by the recording.
    stop: u32 = 0,
    /// The task that records, once it does.
    task: ?*exec.Task = null,
    progress: Progress = .{},

    // --- what came of it, once `progress.state` is `.done` ------------------

    failure: Failure = .none,
    code: i32 = 0,
    info: vc.VideoWriterInfo = .{},
    /// The film's size and length.
    width: u32 = 0,
    height: u32 = 0,
    film_us: u64 = 0,
    /// The cores' busy share over the recording, in tenths of a percent,
    /// and how many cores.
    busy_tenths: u32 = 0,
    cores: u32 = 0,
    /// The sound: whether the film has a track of it, what each source
    /// did, and what was put right or came late.
    has_sound: bool = false,
    system_state: sound_file.State = .off,
    mic_state: sound_file.State = .off,
    dropped: u64 = 0,
    repeated: u64 = 0,
    late: u64 = 0,

    // --- the recording's own -------------------------------------------------

    sound: ?*Sound = null,
    writer: ?*vc.VideoWriter = null,
    capture: ?*rtg.RtgCapture = null,
    /// The pictures' memory: `buffer_width` by `buffer_height` BGRA.
    buffer: ?[*]u8 = null,
    buffer_width: u32 = 0,
    buffer_height: u32 = 0,
    /// The window followed: where it was last seen on the display, its
    /// size, and whether it is read from its own buffer.
    seen: Spot = .{},
    own_buffer: bool = false,
    /// A read that must have all of the picture: the first, and the first
    /// after the capture was made again.
    whole: bool = true,
    /// The time of the last picture written; -1 for none.
    last_time: i64 = -1,

    /// The recording asked to end, from any task: the picture being
    /// encoded is finished, and the film closed.
    pub fn halt(rec: *Recording) void {
        @atomicStore(u32, &rec.stop, 1, .release);
        if (@atomicLoad(?*exec.Task, &rec.task, .acquire)) |task| rec.sys.Signal(task, exec.SIGBREAKF_CTRL_C);
    }

    /// The sound switched as the film records: what the machine plays,
    /// the microphone, its level. Nothing for a film without sound.
    pub fn setSound(rec: *Recording, system_on: bool, mic_on: bool, mic_level: u32) void {
        if (@atomicLoad(State, &rec.progress.state, .acquire) != .recording) return;
        const sound = rec.sound orelse return;
        sound.set(system_on, mic_on, mic_level);
    }

    fn stopped(rec: *const Recording) bool {
        return @atomicLoad(u32, &rec.stop, .acquire) != 0;
    }

    fn fail(rec: *Recording, failure: Failure, code: i32) void {
        if (rec.failure == .none) {
            rec.failure = failure;
            rec.code = code;
        }
    }

    /// The recording, from the first picture until it is halted, the time
    /// is up or something goes wrong; `failure` then says what.
    pub fn run(rec: *Recording) void {
        const sys = rec.sys;
        @atomicStore(?*exec.Task, &rec.task, sys.FindTask(null).?, .release);
        defer @atomicStore(State, &rec.progress.state, .done, .release);
        // A Ctrl-C from before the start is not this recording's.
        _ = sys.SetSignal(0, exec.SIGBREAKF_CTRL_C);
        if (rec.stopped()) return;

        const port = sys.CreateMsgPort() orelse return rec.fail(.no_memory, 0);
        defer sys.DeleteMsgPort(port);
        var tick: timer.TimeRequest = .{};
        tick.node.message.reply_port = port;
        tick.node.message.length = @sizeOf(timer.TimeRequest);
        if (sys.OpenDevice(timer.TIMERNAME, timer.UNIT_MICROHZ, &tick.node, 0) != 0) return rec.fail(.no_timer, 0);
        defer sys.CloseDevice(&tick.node);

        if (!rec.openCapture()) return;
        defer rec.rb.CloseDisplayCapture(rec.capture);
        defer if (rec.buffer) |memory| sys.FreeVec(memory);
        // The film the size of what is read, made even.
        rec.width = (rec.capture.?.width + 1) & ~@as(u32, 1);
        rec.height = (rec.capture.?.height + 1) & ~@as(u32, 1);
        if (!rec.makeBuffer(rec.width, rec.height)) return rec.fail(.no_memory, 0);

        if (rec.plan.sound or rec.plan.mic) {
            rec.sound = Sound.start(sys, rec.dl, rec.plan.sound, rec.plan.flat, rec.plan.mic, rec.plan.mic_level);
            if (rec.sound == null) return rec.fail(.no_timer, 0);
        }
        defer if (rec.sound) |sound| {
            rec.system_state = @atomicLoad(sound_file.State, &sound.system_state, .acquire);
            rec.mic_state = @atomicLoad(sound_file.State, &sound.mic_state, .acquire);
            rec.dropped = @atomicLoad(u64, &sound.dropped, .acquire);
            rec.repeated = @atomicLoad(u64, &sound.repeated, .acquire);
            rec.late = @atomicLoad(u64, &sound.late, .acquire);
            sound.free();
            rec.sound = null;
        };
        rec.has_sound = if (rec.sound) |sound| sound.heard() else false;

        if (!rec.openWriter()) return;
        var closed = false;
        defer if (!closed) {
            _ = rec.vcb.CloseVideoWriter(rec.writer);
        };

        var before: [max_cores]exec.CoreTimes = undefined;
        rec.cores = @min(sys.CoreCount(), max_cores);
        for (before[0..rec.cores], 0..) |*times, core| _ = sys.ReadCoreTimes(@intCast(core), times);

        @atomicStore(State, &rec.progress.state, .recording, .release);
        rec.pictures(port, &tick);
        @atomicStore(State, &rec.progress.state, .finishing, .release);
        rec.finish();

        rec.vcb.GetVideoWriterInfo(rec.writer.?, &rec.info);
        const result = rec.vcb.CloseVideoWriter(rec.writer);
        closed = true;
        rec.writer = null;
        if (result != vc.VCERR_OK) rec.fail(.writing, result);

        var spent: u64 = 0;
        var idle: u64 = 0;
        for (before[0..rec.cores], 0..) |times, core| {
            var after: exec.CoreTimes = .{};
            if (!sys.ReadCoreTimes(@intCast(core), &after)) continue;
            const tasks = after.tasks -% times.tasks;
            const quiet = after.idle -% times.idle;
            const interrupts = after.interrupts -% times.interrupts;
            spent += tasks + quiet + interrupts;
            idle += quiet;
        }
        if (spent != 0) rec.busy_tenths = @intCast((spent - @min(idle, spent)) * 1000 / spent);
    }

    // --- what is read --------------------------------------------------------------

    /// The capture opened for the plan; false, and `failure` set, where it
    /// cannot be.
    fn openCapture(rec: *Recording) bool {
        const rb = rec.rb;
        const pointer: usize = @intFromBool(rec.plan.pointer);
        switch (rec.plan.what) {
            .display => {
                const tags = [_]TagItem{ .{ .tag = rtg.RTGCA_Pointer, .data = pointer }, .{} };
                rec.capture = rb.OpenDisplayCapture(rec.plan.board, &tags);
            },
            .part => {
                const tags = [_]TagItem{
                    .{ .tag = rtg.RTGCA_Pointer, .data = pointer },
                    .{ .tag = rtg.RTGCA_Box, .data = @intFromPtr(&rec.plan.box) },
                    .{},
                };
                rec.capture = rb.OpenDisplayCapture(rec.plan.board, &tags);
            },
            .window => {
                const spot = rec.lookAtWindow(true) orelse {
                    rec.fail(.window_closed, 0);
                    return false;
                };
                rec.seen = spot;
            },
        }
        if (rec.capture == null) {
            rec.fail(.no_capture, 0);
            return false;
        }
        return true;
    }

    /// Where the window is, and what it is read from.
    const Spot = struct {
        left: i32 = 0,
        top: i32 = 0,
        width: u32 = 0,
        height: u32 = 0,
        bitmap: usize = 0,
    };

    /// The window recorded looked at: where it is on the display, its size
    /// and its buffer - and with `open`, the capture made for it, while
    /// the window is held open. Null once it closed.
    fn lookAtWindow(rec: *Recording, open: bool) ?Spot {
        const ib = rec.ib;
        const lock = ib.LockIBase(0);
        defer ib.UnlockIBase(lock);
        const window = ib.FindWindowNumber(rec.plan.window) orelse return null;
        var left: usize = 0;
        var top: usize = 0;
        var width: usize = 0;
        var height: usize = 0;
        var screen_at: usize = 0;
        var layer_at: usize = 0;
        const asked = [_]TagItem{
            .{ .tag = wn.WA_Left, .data = @intFromPtr(&left) },
            .{ .tag = wn.WA_Top, .data = @intFromPtr(&top) },
            .{ .tag = wn.WA_Width, .data = @intFromPtr(&width) },
            .{ .tag = wn.WA_Height, .data = @intFromPtr(&height) },
            .{ .tag = wn.WA_Screen, .data = @intFromPtr(&screen_at) },
            .{ .tag = wn.WA_Layer, .data = @intFromPtr(&layer_at) },
            .{},
        };
        ib.GetWindowAttrs(window, &asked);
        var screen_left: usize = 0;
        var screen_top: usize = 0;
        if (screen_at != 0) {
            const screen_asked = [_]TagItem{
                .{ .tag = sc.SA_Left, .data = @intFromPtr(&screen_left) },
                .{ .tag = sc.SA_Top, .data = @intFromPtr(&screen_top) },
                .{},
            };
            ib.GetScreenAttrs(@ptrFromInt(screen_at), &screen_asked);
        }
        // The buffer a composed window draws into, all of it; 0 where the
        // window draws straight into the screen's.
        var bitmap: usize = 0;
        if (layer_at != 0) {
            const layer_asked = [_]TagItem{ .{ .tag = layers.LATAG_GetBitMap, .data = @intFromPtr(&bitmap) }, .{} };
            rec.lb.GetLayerAttrs(@ptrFromInt(layer_at), &layer_asked);
        }
        const spot = Spot{
            .left = @as(i32, @truncate(@as(isize, @bitCast(screen_left)))) + @as(i32, @truncate(@as(isize, @bitCast(left)))),
            .top = @as(i32, @truncate(@as(isize, @bitCast(screen_top)))) + @as(i32, @truncate(@as(isize, @bitCast(top)))),
            .width = @intCast(width),
            .height = @intCast(height),
            .bitmap = bitmap,
        };
        if (open) {
            const pointer: usize = @intFromBool(rec.plan.pointer);
            // Its own buffer where it has one; else the display under it.
            rec.own_buffer = bitmap != 0;
            if (rec.own_buffer) {
                const tags = [_]TagItem{
                    .{ .tag = rtg.RTGCA_BitMap, .data = bitmap },
                    .{ .tag = rtg.RTGCA_Pointer, .data = pointer },
                    .{},
                };
                rec.capture = rec.rb.OpenDisplayCapture(rec.plan.board, &tags);
                if (rec.capture) |capture| _ = rec.rb.MoveDisplayCapture(capture, spot.left, spot.top);
            } else {
                const box = rec.displayBox(spot);
                const tags = [_]TagItem{
                    .{ .tag = rtg.RTGCA_Pointer, .data = pointer },
                    .{ .tag = rtg.RTGCA_Box, .data = @intFromPtr(&box) },
                    .{},
                };
                rec.capture = rec.rb.OpenDisplayCapture(rec.plan.board, &tags);
            }
        }
        return spot;
    }

    /// The box of the display a window's spot covers, kept inside the
    /// display.
    fn displayBox(rec: *Recording, spot: Spot) rtg.RtgRect {
        var info: rtg.RtgBoardInfo = .{};
        _ = rec.rb.GetBoardInfo(rec.plan.board, &info, @sizeOf(rtg.RtgBoardInfo));
        const display_width: i32 = @intCast(@max(info.width, 1));
        const display_height: i32 = @intCast(@max(info.height, 1));
        const width = @min(@as(i32, @intCast(spot.width)), display_width);
        const height = @min(@as(i32, @intCast(spot.height)), display_height);
        return .{
            .x = @max(0, @min(spot.left, display_width - width)),
            .y = @max(0, @min(spot.top, display_height - height)),
            .width = width,
            .height = height,
        };
    }

    /// The window followed before a read: moved, the capture told; sized
    /// or given another buffer, the capture made again. False once the
    /// window closed, or no capture could be made for it.
    fn followWindow(rec: *Recording) bool {
        const spot = rec.lookAtWindow(false) orelse {
            rec.fail(.window_closed, 0);
            return false;
        };
        const before = rec.seen;
        if (spot.width != before.width or spot.height != before.height or spot.bitmap != before.bitmap) {
            rec.rb.CloseDisplayCapture(rec.capture);
            rec.capture = null;
            const again = rec.lookAtWindow(true) orelse {
                rec.fail(.window_closed, 0);
                return false;
            };
            const capture = rec.capture orelse {
                rec.fail(.no_capture, 0);
                return false;
            };
            rec.seen = again;
            // What the last read left where the window no longer is goes.
            if (capture.width > rec.buffer_width or capture.height > rec.buffer_height) {
                if (!rec.makeBuffer(capture.width, capture.height)) {
                    rec.fail(.no_memory, 0);
                    return false;
                }
            } else {
                @memset(rec.buffer.?[0 .. @as(usize, rec.buffer_width) * rec.buffer_height * 4], 0);
            }
            rec.whole = true;
            return true;
        }
        if (spot.left != before.left or spot.top != before.top) {
            const capture = rec.capture.?;
            if (rec.own_buffer) {
                _ = rec.rb.MoveDisplayCapture(capture, spot.left, spot.top);
            } else {
                const box = rec.displayBox(spot);
                _ = rec.rb.MoveDisplayCapture(capture, box.x, box.y);
            }
            rec.seen = spot;
        }
        return true;
    }

    /// The pictures' memory, at least `width` by `height` and at least
    /// the film's size, black; what was there before given back.
    fn makeBuffer(rec: *Recording, width: u32, height: u32) bool {
        const new_width = @max(width, rec.width);
        const new_height = @max(height, rec.height);
        const bytes = @as(usize, new_width) * new_height * 4;
        const memory = rec.sys.AllocVec(bytes, exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return false;
        if (rec.buffer) |old| rec.sys.FreeVec(old);
        rec.buffer = @ptrCast(memory);
        rec.buffer_width = new_width;
        rec.buffer_height = new_height;
        return true;
    }

    fn surfaceOf(rec: *const Recording, width: u32, height: u32) rtg.Surface {
        return .{
            .pixels = rec.buffer,
            .width = width,
            .height = height,
            .pitch = rec.buffer_width * 4,
            .size_bytes = @as(usize, rec.buffer_width) * rec.buffer_height * 4,
            .format = .bgra32,
        };
    }

    // --- the film ------------------------------------------------------------------

    fn openWriter(rec: *Recording) bool {
        var tags: [20]TagItem = @splat(.{});
        var count: usize = 0;
        const add = struct {
            fn add(list: []TagItem, at: *usize, tag: u32, data: usize) void {
                list[at.*] = .{ .tag = tag, .data = data };
                at.* += 1;
            }
        }.add;
        const plan = &rec.plan;
        add(&tags, &count, vc.VCA_Name, @intFromPtr(plan.path));
        add(&tags, &count, media.MDA_Kind, plan.kind.media_kind());
        add(&tags, &count, vc.VCA_Width, rec.width);
        add(&tags, &count, vc.VCA_Height, rec.height);
        add(&tags, &count, vc.VCA_Codec, plan.codec.number());
        add(&tags, &count, vc.VCA_RateNum, plan.fps);
        add(&tags, &count, vc.VCA_FrameTimes, 1);
        add(&tags, &count, vc.VCA_Quality, plan.quality);
        // What is recorded is encoded as it happens: the fastest way.
        add(&tags, &count, vc.VCA_Preset, vcodec.VENC_PRESET_FASTEST);
        add(&tags, &count, vc.VCA_PictureFormat, @intFromEnum(rtg.PixelFormat.bgra32));
        if (rec.has_sound) {
            add(&tags, &count, vc.VCA_SoundRate, sound_file.rate);
            add(&tags, &count, vc.VCA_SoundChannels, sound_file.channels);
            add(&tags, &count, vc.VCA_SoundCodec, plan.kind.soundCodec());
        }
        var err: i32 = 0;
        rec.writer = rec.vcb.OpenVideoWriter(&tags, &err);
        if (rec.writer == null) {
            rec.fail(.no_writer, err);
            return false;
        }
        return true;
    }

    /// The pictures, until the recording is halted, the time is up or a
    /// read or a write fails.
    fn pictures(rec: *Recording, port: *exec.MsgPort, tick: *timer.TimeRequest) void {
        const sys = rec.sys;
        const period: u64 = 1_000_000 / @max(rec.plan.fps, 1);
        const limit_us: u64 = @as(u64, rec.plan.seconds) * 1_000_000;
        var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
        var start_us: u64 = 0;
        var last_time: i64 = -1;
        var next_us: u64 = sys.UptimeUs();
        var second_end: u64 = 0;
        var in_second: u32 = 0;
        const sound_signal: u32 = if (rec.sound) |sound| sound.signal() else 0;
        while (!rec.stopped()) {
            // Until the next tick, handing the sound over as it comes.
            var now = sys.UptimeUs();
            if (now < next_us) {
                tick.node.command = timer.TR_ADDREQUEST;
                tick.time = timer.TimeVal.fromMicros(next_us - now);
                _ = sys.SetSignal(0, port.sigMask());
                sys.SendIO(&tick.node);
                while (true) {
                    const got = sys.Wait(port.sigMask() | exec.SIGBREAKF_CTRL_C | sound_signal);
                    if (got & sound_signal != 0 and !rec.handSound()) break;
                    if (got & exec.SIGBREAKF_CTRL_C != 0) @atomicStore(u32, &rec.stop, 1, .release);
                    if (sys.CheckIO(&tick.node) != null or rec.stopped()) break;
                }
                if (sys.CheckIO(&tick.node) == null) _ = sys.AbortIO(&tick.node);
                _ = sys.WaitIO(&tick.node);
                if (rec.stopped() or rec.failure != .none) break;
                now = sys.UptimeUs();
            }
            next_us += period;
            // Ticks an encoding took are let go by.
            if (next_us < now) next_us = now + period / 2;

            if (rec.plan.what == .window and !rec.followWindow()) break;
            const capture = rec.capture.?;
            const read_us = sys.UptimeUs();
            const changed = rec.rb.ReadDisplayCapture(capture, &rec.surfaceOf(capture.width, capture.height), &boxes, if (rec.whole) rtg.RTGCRF_WHOLE else 0);
            if (changed < 0) {
                switch (changed) {
                    rtg.errors.RTGERR_BOUNDS => if (rec.plan.what == .window and rec.own_buffer) {
                        // The window's buffer was made smaller between the
                        // look at the window and the read: the capture is
                        // made again, at its size, on the next tick.
                        rec.seen.bitmap = 0;
                        continue;
                    } else rec.fail(.display_changed, changed),
                    rtg.errors.RTGERR_NO_MODE => rec.fail(.display_changed, changed),
                    rtg.errors.RTGERR_NO_DISPLAY => if (rec.plan.what == .window) {
                        // The buffer went with a sizing: the window is
                        // looked at again on the next tick.
                        rec.seen.bitmap = 0;
                        continue;
                    } else rec.fail(.display_changed, changed),
                    else => rec.fail(.no_capture, changed),
                }
                break;
            }
            rec.whole = false;
            if (start_us == 0) {
                start_us = read_us;
                second_end = start_us + 1_000_000;
                if (rec.sound) |sound| sound.begin(start_us);
            } else if (changed == 0) {
                if (limit_us != 0 and read_us - start_us >= limit_us) break;
                rec.update(read_us - start_us, &second_end, &in_second, read_us);
                continue;
            }
            var time: i64 = @intCast(read_us - start_us);
            if (time <= last_time) time = last_time + 1;
            const wrote = rec.vcb.WriteVideoPicture(rec.writer.?, &rec.surfaceOf(rec.width, rec.height), time);
            if (wrote != vc.VCERR_OK) {
                rec.fail(.writing, wrote);
                break;
            }
            last_time = time;
            in_second += 1;
            rec.progress.pictures += 1;
            if (!rec.handSound()) break;
            rec.update(@intCast(time), &second_end, &in_second, read_us);
            if (limit_us != 0 and read_us - start_us >= limit_us) break;
        }
        rec.film_us = if (start_us == 0) 0 else sys.UptimeUs() - start_us;
        rec.last_time = last_time;
    }

    /// The progress the window reads, as of `film_us`.
    fn update(rec: *Recording, film_us: u64, second_end: *u64, in_second: *u32, now: u64) void {
        if (now >= second_end.*) {
            @atomicStore(u32, &rec.progress.last_second, in_second.*, .release);
            in_second.* = 0;
            second_end.* += 1_000_000;
            if (second_end.* <= now) second_end.* = now + 1_000_000;
            var info: vc.VideoWriterInfo = .{};
            rec.vcb.GetVideoWriterInfo(rec.writer.?, &info);
            @atomicStore(u64, &rec.progress.bytes, info.bytes + info.sound_bytes, .release);
        }
        @atomicStore(u64, &rec.progress.film_us, film_us, .release);
    }

    /// The sound the sound's task made so far handed to the writer; false
    /// when it could not be written.
    fn handSound(rec: *Recording) bool {
        const sound = rec.sound orelse return true;
        if (!rec.has_sound) return true;
        while (true) {
            const ready = sound.pending();
            if (ready.len == 0) return true;
            const frames: u32 = @intCast(ready.len / sound_file.channels);
            const wrote = rec.vcb.WriteVideoSound(rec.writer.?, ready.ptr, frames);
            if (wrote != vc.VCERR_OK) {
                rec.fail(.writing, wrote);
                return false;
            }
            sound.consumed(frames);
        }
    }

    fn drain(rec: *Recording, sound: *Sound) bool {
        _ = sound;
        return rec.handSound();
    }

    /// The film's end: a last picture at the moment it stopped - where
    /// that is a picture's time after the one before (`ending`) -, the
    /// sound made for as long as the last picture lasts and its end told.
    fn finish(rec: *Recording) void {
        if (rec.last_time < 0 or rec.writer == null) return;
        const period: i64 = 1_000_000 / @max(rec.plan.fps, 1);
        const stop: i64 = @intCast(rec.film_us);
        const end = ending(rec.last_time, stop, period);
        if (end.picture and rec.failure == .none and rec.capture != null) {
            const capture = rec.capture.?;
            var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
            _ = rec.rb.ReadDisplayCapture(capture, &rec.surfaceOf(capture.width, capture.height), &boxes, 0);
            const wrote = rec.vcb.WriteVideoPicture(rec.writer.?, &rec.surfaceOf(rec.width, rec.height), end.time);
            if (wrote != vc.VCERR_OK) rec.fail(.writing, wrote) else rec.progress.pictures += 1;
        }
        rec.film_us = @intCast(@max(stop, end.time));
        if (rec.sound) |sound| {
            if (rec.has_sound) {
                // The sound as long as the last picture lasts: a tick.
                const end_frame = @as(u64, @intCast(end.time + period)) * sound_file.rate / 1_000_000;
                sound.finish(end_frame, rec, drain);
                if (rec.failure == .none) {
                    const wrote = rec.vcb.WriteVideoSound(rec.writer.?, null, 0);
                    if (wrote != vc.VCERR_OK) rec.fail(.writing, wrote);
                }
            }
        }
    }
};

/// How a film ends: the time of its last picture, and whether that is
/// one more picture, made as the recording stopped.
pub const Ending = struct {
    picture: bool,
    time: i64,
};

/// How a film that stopped at `stop` ends, its last picture written at
/// `last_time` (microseconds into the film) and a picture's time being
/// `period`: a picture at the stop where the stop is at least a
/// picture's time after the last; else none, the last standing for the
/// rest - the writer gives a film's last picture a picture's time. So no
/// two pictures lie closer than the film's rate, and a player or a
/// converter that puts each picture on a tick of the rate never puts two
/// on one.
///
/// INPUTS:
/// - `last_time` - when the last picture written is shown.
/// - `stop` - when the recording stopped, on the same clock.
/// - `period` - a picture's time at the film's rate.
pub fn ending(last_time: i64, stop: i64, period: i64) Ending {
    if (stop - last_time >= period) return .{ .picture = true, .time = stop };
    return .{ .picture = false, .time = last_time };
}

/// A recording made and filled in: its memory the caller's to give back
/// with `sys.FreeVec`. Null without memory.
pub fn make(sys: *ExecBase, dl: *DosBase, rb: *RtgBase, vcb: *VideoCodecBase, ib: *IntuitionBase, lb: *LayersBase, plan: Plan) ?*Recording {
    const memory = sys.AllocVec(@sizeOf(Recording), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return null;
    const rec: *Recording = @ptrCast(@alignCast(memory));
    rec.* = .{ .sys = sys, .dl = dl, .rb = rb, .vcb = vcb, .ib = ib, .lb = lb, .plan = plan };
    return rec;
}
