// SPDX-License-Identifier: MIT
//! FilmDT: a film played in a window through datatypes.library, and what
//! it says about itself while it plays. Built against the SDK only.
//!
//!   FilmDT FILE/A,SECONDS/K/N,PUBSCREEN/K,MEMORY/S,VOLUME/K/N
//!
//! The file is opened as a `videocodec.datatype` object - whatever kind
//! of film it is, MP4, MOV, MKV or WebM - put in a window of its own and
//! played, and this prints what the object answers as it goes: what the
//! film is, where it is every second, that a pause holds it where it is,
//! that a move lands where it was asked for - the time itself
//! (videocodec.datatype 1.3), not the key frame before it - and that
//! playing on from there goes on from there. `SECONDS` is how long it
//! plays before the pause (5). At its end it says how many buffers the
//! output played again meanwhile because the mix was late (audio.device's
//! `AudioInfo.underruns`): each is a jump in what is heard, and none
//! belong to the film.
//!
//! **The program does nothing while the film plays.** The object decodes
//! on a process of its own and asks intuition to draw it, so this one
//! only waits and asks it questions - which is the point of the test: a
//! film in a window costs the program that opened it nothing.
//!
//! **MEMORY** (videocodec.datatype 1.3) plays it as a page plays a film
//! it fetched: the file is read whole into memory, the object is made
//! from those bytes (`DTST_MEMORY`) and the bytes given back at once - the
//! object keeps a copy of its own - and the object is no gadget of any
//! window: this program draws it into a window of its own with
//! `DrawDTObjectA` and `VDTA_Fill`, each time `VDTA_Picture` says a new
//! picture is up. The first drawing, with nothing up yet, starts the
//! player and draws nothing; the sound plays as the film's always does.
//! After the move half way it is moved to its end, as a page's End key
//! moves it: there it says its length, with its last picture up.
//! `VOLUME` is the sound's in percent (100), for a test that is heard.
//!
//! Ctrl-C ends it at once. What it prints is meant to be read beside
//! `C:test/film`, which plays the same file through videocodec.library
//! without a window.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const utility = sdk.utility;
const intuition = sdk.intuition;
const datatypes = sdk.datatypes;
const vc = sdk.videocodec;
const audio = sdk.devices.audio;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const DataTypesBase = sdk.interface.datatypes.DataTypesBase;
const RastPort = sdk.graphics.RastPort;
const dtc = datatypes.datatypesclass;
const vdt = datatypes.movieclass;
const wn = intuition.windows;
const wc = intuition.windowclass;
const lg = intuition.layoutgclass;
const gc = intuition.gadgetclass;
const classusr = intuition.classusr;
const Object = intuition.Object;
const TagItem = utility.TagItem;
const rdargs = dos.rdargs;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "FilmDT";
const VERSION_STRING = "\x00$VER: FilmDT 1.2 (11.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FILE/A,SECONDS/K/N,PUBSCREEN/K,MEMORY/S,VOLUME/K/N";
const arg_file = 0;
const arg_seconds = 1;
const arg_pubscreen = 2;
const arg_memory = 3;
const arg_volume = 4;

const MSG_NOLIBRARY = "%s: no %s\n";
const MSG_CANNOT = "%s: %s\n";
const MSG_NOSCREEN = "%s: no screen\n";
const MSG_NOWINDOW = "%s: no window\n";
const MSG_WHAT = "%s: %u x %u, %u pictures a second, %u ms, %s\n";
const MSG_SOUND = "  sound: codec %u, %u Hz, %u channels, volume %u%%\n";
const MSG_NOSOUND = "  no sound this machine decodes\n";
const MSG_AT = "  %s: %u ms%s\n";
const MSG_HELD = "  paused at %u ms, and %u ms a second later%s\n";
const MSG_MOVED = "  moved to %u ms, landed at %u ms%s\n";
const MSG_WENT_ON = "  played on from there to %u ms%s\n";
const MSG_STOPPED = "  stopped: %u ms after %u ms of waiting, playing %u%s\n";
const MSG_GONE = "%s: the window closed and the object disposed of\n";
const MSG_UNDERRUNS = "  the output played %u buffers again meanwhile, its mix late%s\n";
const MSG_READ = "%s: %lu bytes read into memory, the object made from them and they given back\n";
const MSG_NOTHING_YET = "  drawn before a picture is up: %s, picture %u%s\n";
const MSG_FIRST = "  the first picture up after %u ms, drawn: %s%s\n";
const MSG_DRAWN = "  playing: %u ms, picture %u, %u drawn this second%s\n";
const MSG_PAUSED = "  paused: picture %u, and %u a second later%s\n";
const MSG_MOVED_PICTURE = "  moved to %u ms: landed at %u ms, picture %u after it%s\n";
const MSG_AT_END = "  moved to its end, %u ms: at %u ms, picture %u after it%s\n";

/// A second of the system's clock.
const a_second = 50;

fn ask(dt: *DataTypesBase, object: *Object, attr: utility.Tag) u32 {
    var value: usize = 0;
    _ = dt.GetDTAttrsA(object, &[_]TagItem{ .{ .tag = attr, .data = @intFromPtr(&value) }, .{} });
    return @truncate(value);
}

fn wattr(ib: *IntuitionBase, w: *intuition.Window, tag: utility.Tag) usize {
    var value: usize = 0;
    ib.GetWindowAttrs(w, &[_]TagItem{ .{ .tag = tag, .data = @intFromPtr(&value) }, .{} });
    return value;
}

fn tell(dt: *DataTypesBase, object: *Object, what: u32) void {
    var trigger = dtc.DtTrigger{ .function = what };
    _ = dt.DoDTMethodA(object, null, null, @ptrCast(&trigger));
}

/// The output's count of buffers it played again because the mix was
/// late (`AudioInfo.underruns`): each is a jump in what is heard. Null
/// without audio.device. Asked on an open for triggers, which is no
/// stream of the mix.
fn underruns(sys: *ExecBase) ?u32 {
    const port = sys.CreateMsgPort() orelse return null;
    defer sys.DeleteMsgPort(port);
    const io: *audio.IOAudio = @ptrCast(@alignCast(sys.CreateIORequest(port, @sizeOf(audio.IOAudio)) orelse return null));
    defer sys.DeleteIORequest(&io.std.req);
    if (sys.OpenDevice(audio.AUDIONAME, audio.AUDIO_UNIT_PLAY, &io.std.req, audio.AUDIOF_TRIGGER) != 0) return null;
    defer sys.CloseDevice(&io.std.req);
    var info: audio.AudioInfo = .{};
    io.std.req.command = audio.AUDIOCMD_QUERY;
    io.std.data = &info;
    io.std.length = @sizeOf(audio.AudioInfo);
    return if (sys.DoIO(&io.std.req) == 0) info.underruns else null;
}

/// The buffers played again since `before`, said.
fn sayUnderruns(sys: *ExecBase, dl: *DosBase, before: ?u32) void {
    const was = before orelse return;
    const now = underruns(sys) orelse return;
    _ = Printf(dl, MSG_UNDERRUNS, .{ now -% was, verdict(now == was) });
}

/// "yes" where a number is as it should be, and "NO" where it is not, so
/// that a run can be read without the numbers being worked out.
fn verdict(right: bool) [*:0]const u8 {
    return if (right) "" else "  <- not as it should be";
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [5]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    const file: [*:0]const u8 = @ptrFromInt(argv[arg_file]);
    const seconds: u32 = @intCast(@min(@max(rdargs.number(argv[arg_seconds]) orelse 5, 1), 600));

    const int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, intuition.INTUITIONNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(int_lib);
    const ib: *IntuitionBase = @ptrCast(int_lib);

    const dt_lib = sys.OpenLibrary(datatypes.DATATYPESNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, datatypes.DATATYPESNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(dt_lib);
    const dt: *DataTypesBase = @ptrCast(dt_lib);

    const screen_name: ?[*:0]const u8 = @ptrFromInt(argv[arg_pubscreen]);
    const screen = ib.LockPubScreen(screen_name) orelse {
        _ = Printf(dl, MSG_NOSCREEN, .{COMMAND_NAME});
        return dos.RETURN_FAIL;
    };
    defer ib.UnlockPubScreen(null, screen);

    const volume: ?u32 = if (rdargs.number(argv[arg_volume])) |given| @intCast(@min(given, 100)) else null;
    if (argv[arg_memory] != 0) return fromMemory(sys, dl, ib, dt, screen, file, seconds, volume);

    // The group refuses anything that is not a film, so a sound file
    // named by mistake is said to be the wrong kind rather than played.
    const object = dt.NewDTObjectA(file, &[_]TagItem{
        .{ .tag = dtc.DTA_GroupID, .data = datatypes.GID_MOVIE },
        .{ .tag = dtc.DTA_Title, .data = @intFromPtr(dl.FilePart(file)) },
        .{},
    }) orelse {
        const failure = dl.IoErr();
        if (failure >= datatypes.DTERROR_UNKNOWN_DATATYPE) {
            _ = Printf(dl, MSG_CANNOT, .{ file, dt.GetDTString(@intCast(failure)) });
        } else {
            _ = dl.PrintFault(failure, file);
        }
        return dos.RETURN_ERROR;
    };

    if (volume) |percent| _ = dt.SetDTAttrsA(object, null, null, &[_]TagItem{ .{ .tag = vdt.VDTA_Volume, .data = percent }, .{} });

    // What the film is, before it is in a window: the object knew it as
    // it was made.
    const width = ask(dt, object, vdt.VDTA_Width);
    const height = ask(dt, object, vdt.VDTA_Height);
    const duration = ask(dt, object, vdt.VDTA_Duration);
    const seekable = ask(dt, object, vdt.VDTA_Seekable);
    _ = Printf(dl, MSG_WHAT, .{
        dl.FilePart(file),
        width,
        height,
        ask(dt, object, vdt.VDTA_FramesPerSecond),
        duration,
        @as([*:0]const u8, if (seekable != 0) "can be moved" else "cannot be moved"),
    });
    if (ask(dt, object, vdt.VDTA_SoundCodec) != 0) {
        _ = Printf(dl, MSG_SOUND, .{
            ask(dt, object, vdt.VDTA_SoundCodec),
            ask(dt, object, vdt.VDTA_SoundRate),
            ask(dt, object, vdt.VDTA_SoundChannels),
            ask(dt, object, vdt.VDTA_Volume),
        });
    } else _ = Printf(dl, MSG_NOSOUND, .{});

    // From here on the object is the layout's child, and the layout the
    // window's: the window disposes of both.
    const layout = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(object) },
        .{},
    }) orelse {
        dt.DisposeDTObject(object);
        _ = Printf(dl, MSG_NOWINDOW, .{COMMAND_NAME});
        return dos.RETURN_FAIL;
    };
    const window_object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr(dl.FilePart(file)) },
        .{ .tag = wn.WA_PubScreen, .data = @intFromPtr(screen) },
        .{ .tag = wn.WA_AutoAdjust, .data = 1 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_CLOSEWINDOW },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) },
        .{},
    }) orelse {
        ib.DisposeObject(layout); // and the object in it
        _ = Printf(dl, MSG_NOWINDOW, .{COMMAND_NAME});
        return dos.RETURN_FAIL;
    };
    var open = wc.WmOpen{};
    if (ib.SendMessage(window_object, @ptrCast(&open)) == 0) {
        ib.DisposeObject(window_object);
        _ = Printf(dl, MSG_NOWINDOW, .{COMMAND_NAME});
        return dos.RETURN_FAIL;
    }

    // The film is laid out by now - the window object did that as it
    // opened - so the player's process is there and the first picture is
    // up. Playing, pausing and moving are all the object's own work.
    _ = Printf(dl, MSG_AT, .{ @as([*:0]const u8, "the first picture"), ask(dt, object, vdt.VDTA_Position), verdict(true) });
    const late_before = underruns(sys);
    tell(dt, object, dtc.STM_PLAY);
    // A second of the clock, a second of film - as far as the machine
    // keeps up with it: an AV1 film in software is slower than it is
    // long, and then the pictures, which is what the position counts,
    // come a few a second. What is asked of the numbers here is only
    // that they move.
    for (0..seconds) |_| {
        _ = dl.Delay(a_second);
        _ = Printf(dl, MSG_AT, .{ @as([*:0]const u8, "playing"), ask(dt, object, vdt.VDTA_Position), verdict(true) });
    }
    const playing = ask(dt, object, vdt.VDTA_Playing);
    const went_on = ask(dt, object, vdt.VDTA_Position) > 0;

    // A pause holds it where it is.
    tell(dt, object, dtc.STM_PAUSE);
    const held = ask(dt, object, vdt.VDTA_Position);
    _ = dl.Delay(a_second);
    const still = ask(dt, object, vdt.VDTA_Position);
    _ = Printf(dl, MSG_HELD, .{ held, still, verdict(still == held) });

    // A move lands at the time asked for itself, standing (1.3; at the
    // key frame at or before it until then).
    if (seekable != 0 and duration > 4000) {
        const asked = duration / 2 + 130;
        var locate = dtc.DtTrigger{ .function = dtc.STM_LOCATE, .data = @ptrFromInt(asked) };
        _ = dt.DoDTMethodA(object, null, null, @ptrCast(&locate));
        _ = dl.Delay(a_second);
        const landed = ask(dt, object, vdt.VDTA_Position);
        _ = Printf(dl, MSG_MOVED, .{ asked, landed, verdict(landed == asked) });
        tell(dt, object, dtc.STM_PLAY);
        _ = dl.Delay(2 * a_second);
        const after = ask(dt, object, vdt.VDTA_Position);
        _ = Printf(dl, MSG_WENT_ON, .{ after, verdict(after > landed) });
    }

    // Stopped: back to the start, standing. The order is done between
    // one picture and the next, and halting the sound and moving the
    // film take what they take, so this waits for it rather than looking
    // once: how long it took is worth seeing.
    tell(dt, object, dtc.STM_STOP);
    var waited: u32 = 0;
    var at_stop = ask(dt, object, vdt.VDTA_Position);
    while (at_stop != 0 and waited < 5000) {
        _ = dl.Delay(a_second / 10);
        waited += 100;
        at_stop = ask(dt, object, vdt.VDTA_Position);
    }
    _ = Printf(dl, MSG_STOPPED, .{ at_stop, waited, ask(dt, object, vdt.VDTA_Playing), verdict(at_stop == 0) });
    sayUnderruns(sys, dl, late_before);

    // The window, the layout and the object together - while the film is
    // still open, which is the way a program ends with one.
    tell(dt, object, dtc.STM_PLAY);
    _ = dl.Delay(a_second / 2);
    ib.DisposeObject(window_object);
    _ = Printf(dl, MSG_GONE, .{COMMAND_NAME});
    return if (playing != 0 and went_on) dos.RETURN_OK else dos.RETURN_WARN;
}

/// What the film is, as the object says it.
fn describe(dl: *DosBase, dt: *DataTypesBase, object: *Object, name: [*:0]const u8) void {
    _ = Printf(dl, MSG_WHAT, .{
        name,
        ask(dt, object, vdt.VDTA_Width),
        ask(dt, object, vdt.VDTA_Height),
        ask(dt, object, vdt.VDTA_FramesPerSecond),
        ask(dt, object, vdt.VDTA_Duration),
        @as([*:0]const u8, if (ask(dt, object, vdt.VDTA_Seekable) != 0) "can be moved" else "cannot be moved"),
    });
    if (ask(dt, object, vdt.VDTA_SoundCodec) != 0) {
        _ = Printf(dl, MSG_SOUND, .{
            ask(dt, object, vdt.VDTA_SoundCodec),
            ask(dt, object, vdt.VDTA_SoundRate),
            ask(dt, object, vdt.VDTA_SoundChannels),
            ask(dt, object, vdt.VDTA_Volume),
        });
    } else _ = Printf(dl, MSG_NOSOUND, .{});
}

/// The film as a page has it (MEMORY): made from bytes in memory, given
/// back at once, and drawn by this program into a window of its own -
/// stretched over the window's inside with `VDTA_Fill` - whenever
/// `VDTA_Picture` moves on.
fn fromMemory(sys: *ExecBase, dl: *DosBase, ib: *IntuitionBase, dt: *DataTypesBase, screen: *intuition.Screen, file: [*:0]const u8, seconds: u32, volume: ?u32) i32 {
    const fh = dl.Open(file, dos.MODE_OLDFILE) orelse {
        _ = dl.PrintFault(dl.IoErr(), file);
        return dos.RETURN_ERROR;
    };
    var fib: dos.FileInfoBlock = .{};
    if (!dl.ExamineFH(fh, &fib) or fib.size == 0) {
        _ = dl.Close(fh);
        _ = Printf(dl, MSG_CANNOT, .{ file, @as([*:0]const u8, "empty") });
        return dos.RETURN_ERROR;
    }
    const size: usize = @intCast(fib.size);
    const bytes: [*]u8 = @ptrCast(sys.AllocVec(size, exec.MEMF_ANY) orelse {
        _ = dl.Close(fh);
        _ = dl.PrintFault(dos.ERROR_NO_FREE_STORE, file);
        return dos.RETURN_FAIL;
    });
    const got = dl.Read(fh, bytes, @intCast(size));
    _ = dl.Close(fh);
    if (got != @as(isize, @intCast(size))) {
        sys.FreeVec(bytes);
        _ = dl.PrintFault(dl.IoErr(), file);
        return dos.RETURN_ERROR;
    }

    // Made from the bytes, which are the program's again at once: the
    // object copied them. The name is the one they would have as a file,
    // for the descriptor's pattern.
    const object = dt.NewDTObjectA(dl.FilePart(file), &[_]TagItem{
        .{ .tag = dtc.DTA_SourceType, .data = dtc.DTST_MEMORY },
        .{ .tag = dtc.DTA_Handle, .data = @intFromPtr(bytes) },
        .{ .tag = dtc.DTA_SourceSize, .data = size },
        .{ .tag = dtc.DTA_GroupID, .data = datatypes.GID_MOVIE },
        .{},
    });
    @memset(bytes[0..size], 0);
    sys.FreeVec(bytes);
    const film = object orelse {
        const failure = dl.IoErr();
        if (failure >= datatypes.DTERROR_UNKNOWN_DATATYPE) {
            _ = Printf(dl, MSG_CANNOT, .{ file, dt.GetDTString(@intCast(failure)) });
        } else {
            _ = dl.PrintFault(failure, file);
        }
        return dos.RETURN_ERROR;
    };
    defer dt.DisposeDTObject(film);
    _ = Printf(dl, MSG_READ, .{ dl.FilePart(file), @as(u64, size) });
    if (volume) |percent| _ = dt.SetDTAttrsA(film, null, null, &[_]TagItem{ .{ .tag = vdt.VDTA_Volume, .data = percent }, .{} });
    describe(dl, dt, film, dl.FilePart(file));

    // A window of its own, its inside half as large again as the film:
    // the object is no gadget of it.
    const width = ask(dt, film, vdt.VDTA_Width);
    const height = ask(dt, film, vdt.VDTA_Height);
    const inside_w: u32 = @min(width * 3 / 2, 960);
    const inside_h: u32 = @max(@min(height * inside_w / @max(width, 1), 720), 1);
    const window = ib.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_PubScreen, .data = @intFromPtr(screen) },
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 40 },
        .{ .tag = wn.WA_InnerWidth, .data = inside_w },
        .{ .tag = wn.WA_InnerHeight, .data = inside_h },
        .{ .tag = wn.WA_Title, .data = @intFromPtr(dl.FilePart(file)) },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{},
    }) orelse {
        _ = Printf(dl, MSG_NOWINDOW, .{COMMAND_NAME});
        return dos.RETURN_FAIL;
    };
    defer ib.CloseWindow(window);
    const rp: *RastPort = @ptrFromInt(wattr(ib, window, wn.WA_RastPort));
    const left: i32 = @intCast(wattr(ib, window, wn.WA_BorderLeft));
    const top: i32 = @intCast(wattr(ib, window, wn.WA_BorderTop));
    const fill = [_]TagItem{ .{ .tag = vdt.VDTA_Fill, .data = 1 }, .{} };
    const handle = dt.ObtainDTDrawInfoA(film, null);
    defer dt.ReleaseDTDrawInfo(film, handle);
    const Draw = struct {
        fn picture(d: *DataTypesBase, o: *Object, r: *RastPort, x: i32, y: i32, w: u32, h: u32, tags: []const TagItem) bool {
            return d.DrawDTObjectA(r, o, x, y, @intCast(w), @intCast(h), 0, 0, tags.ptr);
        }
    };

    // Nothing is up yet: drawn, it starts the player and draws nothing.
    const early = Draw.picture(dt, film, rp, left, top, inside_w, inside_h, &fill);
    _ = Printf(dl, MSG_NOTHING_YET, .{ @as([*:0]const u8, if (early) "drawn" else "nothing drawn"), ask(dt, film, vdt.VDTA_Picture), verdict(!early) });
    var waited: u32 = 0;
    while (ask(dt, film, vdt.VDTA_Picture) == 0 and waited < 5000) {
        _ = dl.Delay(1);
        waited += 1000 / a_second;
    }
    const first = Draw.picture(dt, film, rp, left, top, inside_w, inside_h, &fill);
    _ = Printf(dl, MSG_FIRST, .{ waited, @as([*:0]const u8, if (first) "yes" else "no"), verdict(first) });

    // Played, and drawn again whenever another picture is up.
    const late_before = underruns(sys);
    tell(dt, film, dtc.STM_PLAY);
    var shown = ask(dt, film, vdt.VDTA_Picture);
    var drawn_total: u32 = 0;
    for (0..seconds) |_| {
        var drawn: u32 = 0;
        for (0..a_second) |_| {
            _ = dl.Delay(1);
            const now = ask(dt, film, vdt.VDTA_Picture);
            if (now != shown) {
                shown = now;
                if (Draw.picture(dt, film, rp, left, top, inside_w, inside_h, &fill)) drawn += 1;
            }
        }
        drawn_total += drawn;
        _ = Printf(dl, MSG_DRAWN, .{ ask(dt, film, vdt.VDTA_Position), shown, drawn, verdict(drawn > 0) });
    }

    // A pause: no more pictures go up.
    tell(dt, film, dtc.STM_PAUSE);
    _ = dl.Delay(a_second / 5);
    const held = ask(dt, film, vdt.VDTA_Picture);
    _ = dl.Delay(a_second);
    const still = ask(dt, film, vdt.VDTA_Picture);
    _ = Printf(dl, MSG_PAUSED, .{ held, still, verdict(held == still) });

    // A move: the count starts again, and the picture of the place goes
    // up standing.
    const duration = ask(dt, film, vdt.VDTA_Duration);
    var moved_ok = true;
    if (ask(dt, film, vdt.VDTA_Seekable) != 0 and duration > 2000) {
        // Where it was asked for itself, a little past a picture's time,
        // the picture due then up: the move's first.
        const asked = duration / 2 + 130;
        var locate = dtc.DtTrigger{ .function = dtc.STM_LOCATE, .data = @ptrFromInt(asked) };
        _ = dt.DoDTMethodA(film, null, null, @ptrCast(&locate));
        const at_once = ask(dt, film, vdt.VDTA_Position);
        _ = dl.Delay(a_second);
        const after = ask(dt, film, vdt.VDTA_Picture);
        const landed = ask(dt, film, vdt.VDTA_Position);
        _ = Draw.picture(dt, film, rp, left, top, inside_w, inside_h, &fill);
        moved_ok = after == 1 and landed == asked and at_once == asked;
        _ = Printf(dl, MSG_MOVED_PICTURE, .{ asked, landed, after, verdict(moved_ok) });
        tell(dt, film, dtc.STM_PLAY);
        shown = after;
        for (0..2 * a_second) |_| {
            _ = dl.Delay(1);
            const now = ask(dt, film, vdt.VDTA_Picture);
            if (now != shown) {
                shown = now;
                _ = Draw.picture(dt, film, rp, left, top, inside_w, inside_h, &fill);
            }
        }
        tell(dt, film, dtc.STM_PAUSE);

        // To its end, as a page's End key moves it: its length, and its
        // last picture up.
        var end = dtc.DtTrigger{ .function = dtc.STM_LOCATE, .data = @ptrFromInt(duration) };
        _ = dt.DoDTMethodA(film, null, null, @ptrCast(&end));
        _ = dl.Delay(a_second);
        const at_end = ask(dt, film, vdt.VDTA_Position);
        const end_picture = ask(dt, film, vdt.VDTA_Picture);
        _ = Draw.picture(dt, film, rp, left, top, inside_w, inside_h, &fill);
        const end_ok = at_end == duration and end_picture == 1;
        _ = Printf(dl, MSG_AT_END, .{ duration, at_end, end_picture, verdict(end_ok) });
        moved_ok = moved_ok and end_ok;
    }
    sayUnderruns(sys, dl, late_before);
    _ = Printf(dl, MSG_GONE, .{COMMAND_NAME});
    return if (!early and first and drawn_total > 0 and held == still and moved_ok) dos.RETURN_OK else dos.RETURN_WARN;
}
