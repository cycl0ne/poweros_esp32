// SPDX-License-Identifier: MIT
//! AVSync: a flash and a click each second, the two at the same moment -
//! what a recording of the display and its sound is measured by. Built
//! against the SDK only.
//!
//!   AVSync SECONDS/N,SIZE/N
//!
//! It opens a window SIZE pixels square inside (160 if not given), black,
//! titled "AVSync", and a stream on audio.device that plays a second over
//! and over: a click - 10 ms of a 2 kHz tone - and then silence. The
//! window turns white for 100 ms the moment each click is heard: the
//! stream's place (`AUDIOCMD_QUERY`'s `position`, the frames mixed) less
//! the frames between mixing and hearing (`AudioInfo.latency`) says when
//! that is, and a timer waits for it. A film of the display with its
//! sound then has each flash and its click together, as far off as the
//! recording puts them. It ends after SECONDS (30 if not given), at
//! Ctrl-C, or when the window is closed, and says how many it flashed,
//! how many clicks went by before it could, and how long it took: a
//! second a flash while the output plays on time.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const audio = sdk.devices.audio;
const timer = sdk.devices.timer;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const wn = intuition.windows;
const TagItem = sdk.utility.TagItem;
const Printf = dos.stdio.Printf;
const rdargs = dos.rdargs;

pub const COMMAND_NAME = "AVSync";
const VERSION_STRING = "\x00$VER: AVSync 1.0 (13.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "SECONDS/N,SIZE/N";
const arg_seconds = 0;
const arg_size = 1;

const MSG_NOLIBRARY = "AVSync: no %s\n";
const MSG_NOWINDOW = "AVSync: no window\n";
const MSG_NOMEMORY = "AVSync: no memory\n";
const MSG_STARTED = "AVSync: the output runs at %lu Hz, %lu frames from mixing to hearing\n";
const MSG_DONE = "AVSync: %lu flashes, %lu clicks gone by unseen, in %lu.%03lu s\n";

/// The stream's rate, and the click: 10 ms of a 2 kHz tone, a square
/// wave at half the full scale.
const rate: u32 = 48_000;
const click_frames: u32 = rate / 100;
const click_period: u32 = rate / 2000;
/// How long a flash stays.
const flash_us: u64 = 100_000;
/// Waits longer than this are taken in steps, the stream's place read
/// again after each.
const step_us: u64 = 20_000;

fn wait(sys: *ExecBase, request: *timer.TimeRequest, micros: u64) void {
    if (micros == 0) return;
    request.node.command = timer.TR_ADDREQUEST;
    request.time = timer.TimeVal.fromMicros(micros);
    _ = sys.DoIO(&request.node);
}

/// The stream's place: frames mixed so far, and the moment it was read.
fn place(sys: *ExecBase, query: *audio.IOAudio) struct { frames: u64, at_us: u64 } {
    query.std.req.command = audio.AUDIOCMD_QUERY;
    query.std.data = null;
    query.std.length = 0;
    _ = sys.DoIO(&query.std.req);
    return .{ .frames = query.position, .at_us = sys.UptimeUs() };
}

fn paint(gb: *GraphicsBase, rp: *graphics.RastPort, box: graphics.Rect, colour: u32) void {
    gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = colour }, .{} });
    gb.RectFill(rp, &box);
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [2]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    const seconds: u64 = if (rdargs.number(argv[arg_seconds])) |given| @intCast(@max(given, 1)) else 30;
    const size: i32 = if (rdargs.number(argv[arg_size])) |given| @intCast(@min(@max(given, 16), 1000)) else 160;

    const int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{intuition.INTUITIONNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(int_lib);
    const ib: *IntuitionBase = @ptrCast(int_lib);
    const gfx_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{graphics.GRAPHICSNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(gfx_lib);
    const gb: *GraphicsBase = @ptrCast(gfx_lib);

    const port = sys.CreateMsgPort() orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    };
    defer sys.DeleteMsgPort(port);
    var tick: timer.TimeRequest = .{};
    tick.node.message.reply_port = port;
    tick.node.message.length = @sizeOf(timer.TimeRequest);
    if (sys.OpenDevice(timer.TIMERNAME, timer.UNIT_MICROHZ, &tick.node, 0) != 0) {
        _ = Printf(dl, MSG_NOLIBRARY, .{timer.TIMERNAME});
        return dos.RETURN_FAIL;
    }
    defer sys.CloseDevice(&tick.node);

    // A second of sound: the click, then silence; played over and over.
    const memory = sys.AllocVec(rate * 4, exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const samples: [*]i16 = @ptrCast(@alignCast(memory));
    for (0..click_frames) |frame| {
        const level: i16 = if (frame / (click_period / 2) % 2 == 0) 16384 else -16384;
        samples[frame * 2] = level;
        samples[frame * 2 + 1] = level;
    }
    const play: *audio.IOAudio = @ptrCast(@alignCast(sys.CreateIORequest(port, @sizeOf(audio.IOAudio)) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    }));
    defer sys.DeleteIORequest(&play.std.req);
    play.format = audio.AUDIO_S16;
    play.channels = 2;
    play.rate = rate;
    play.volume = audio.AUDIO_VOLUME_UNITY;
    if (sys.OpenDevice(audio.AUDIONAME, audio.AUDIO_UNIT_PLAY, &play.std.req, 0) != 0) {
        _ = Printf(dl, MSG_NOLIBRARY, .{audio.AUDIONAME});
        return dos.RETURN_FAIL;
    }
    defer sys.CloseDevice(&play.std.req);
    // The query goes on a copy of the request, so the write is left alone.
    var query: audio.IOAudio = play.*;
    var info: audio.AudioInfo = .{};
    query.std.req.command = audio.AUDIOCMD_QUERY;
    query.std.data = &info;
    query.std.length = @sizeOf(audio.AudioInfo);
    _ = sys.DoIO(&query.std.req);
    const out_rate: u64 = if (info.rate != 0) info.rate else rate;
    // The latency counts the output's frames; the stream's place, its own.
    const latency: u64 = @as(u64, info.latency) * rate / out_rate;

    const window = ib.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr("AVSync") },
        .{ .tag = wn.WA_InnerWidth, .data = @intCast(size) },
        .{ .tag = wn.WA_InnerHeight, .data = @intCast(size) },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_CLOSEWINDOW },
        .{},
    }) orelse {
        _ = Printf(dl, MSG_NOWINDOW, .{});
        return dos.RETURN_FAIL;
    };
    defer ib.CloseWindow(window);
    var border_left: usize = 0;
    var border_top: usize = 0;
    var rp_at: usize = 0;
    ib.GetWindowAttrs(window, &[_]TagItem{
        .{ .tag = wn.WA_BorderLeft, .data = @intFromPtr(&border_left) },
        .{ .tag = wn.WA_BorderTop, .data = @intFromPtr(&border_top) },
        .{ .tag = wn.WA_RastPort, .data = @intFromPtr(&rp_at) },
        .{},
    });
    const rp: *graphics.RastPort = @ptrFromInt(rp_at);
    const left: i32 = @intCast(border_left);
    const top: i32 = @intCast(border_top);
    const box = graphics.Rect{ .min_x = left, .min_y = top, .max_x = left + size, .max_y = top + size };
    const black: u32 = 0xFF00_0000;
    const white: u32 = 0xFFFF_FFFF;
    paint(gb, rp, box, black);

    _ = Printf(dl, MSG_STARTED, .{ out_rate, @as(u64, info.latency) });
    play.std.req.command = exec.CMD_WRITE;
    play.std.data = memory;
    play.std.length = rate * 4;
    play.loops = 0;
    sys.SendIO(&play.std.req);
    defer {
        _ = sys.AbortIO(&play.std.req);
        _ = sys.WaitIO(&play.std.req);
    }

    var flashes: u64 = 0;
    var missed: u64 = 0;
    const started_us = sys.UptimeUs();
    var next_click: u64 = 0;
    outer: while (flashes < seconds) {
        // When the next click is heard, read again as it comes nearer.
        while (true) {
            if (sys.SetSignal(0, exec.SIGBREAKF_CTRL_C) & exec.SIGBREAKF_CTRL_C != 0) break :outer;
            while (ib.GetIMsg(window)) |message| {
                const class = message.class;
                ib.ReplyIMsg(message);
                if (class == wn.IDCMP_CLOSEWINDOW) break :outer;
            }
            const now = place(sys, &query);
            // Below 0 while the first frames are still on their way.
            const heard: i64 = @as(i64, @intCast(now.frames)) - @as(i64, @intCast(latency));
            const ahead_frames: i64 = @as(i64, @intCast(next_click * rate)) - heard;
            if (ahead_frames < -@as(i64, rate / 2)) {
                // Late: that click went by unseen.
                next_click += 1;
                missed += 1;
                continue;
            }
            const ahead_us: u64 = @as(u64, @intCast(@max(ahead_frames, 0))) * 1_000_000 / rate;
            if (ahead_us > step_us) {
                wait(sys, &tick, ahead_us - step_us / 2);
                continue;
            }
            const due = now.at_us + ahead_us;
            const at = sys.UptimeUs();
            if (due > at) wait(sys, &tick, due - at);
            break;
        }
        paint(gb, rp, box, white);
        wait(sys, &tick, flash_us);
        paint(gb, rp, box, black);
        flashes += 1;
        next_click += 1;
    }
    const took_ms = (sys.UptimeUs() - started_us) / 1000;
    _ = Printf(dl, MSG_DONE, .{ flashes, missed, took_ms / 1000, took_ms % 1000 });
    return dos.RETURN_OK;
}
