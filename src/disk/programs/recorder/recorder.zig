// SPDX-License-Identifier: MIT
//! Recorder: the display, a window or a part of the display recorded as
//! a film, with the sound the machine plays and the microphone.
//!
//!   Recorder
//!   Recorder TO/A,WINDOW/K,BOX/K,PICK/K,SECONDS/N,FPS/N,QUALITY/N,KIND/K,CODEC/K,NOSOUND/S,FLAT/S,MIC/S,MICLEVEL/N,POINTER/S,QUIET/S
//!
//! **The window** (started without arguments, from its icon or a shell)
//! says what is recorded - the whole display, a window picked with a
//! click, a part of the display dragged out (`pick.zig`) - the kind of
//! file and the codec, from those the machine encodes, the chip's first;
//! the quality, the most pictures a second, the pointer, the sound the
//! machine plays - as played or flat -, the microphone and its level, the drawer recordings go
//! into and the hot key. Record, or the hot key - a commodity's, `ctrl
//! alt r` until another is typed - starts a recording, and Stop or the
//! hot key again ends it; meanwhile the window says how long the film is,
//! how large and how many pictures the last second had. Each film is
//! named by the moment it started - "Recording 2026-12-12 14.03.25.mp4"
//! - in the drawer chosen. The window stays in a recording of the
//! display; Project/Hide, or Exchange, puts it away and the hot key still
//! works. What the window was left with is kept (`settings.zig`).
//!
//! **From a shell** TO is the film, or a drawer the film is named in;
//! the kind is the name's (`.mp4`, `.mkv`, `.webm`) where KIND is not
//! given. Without WINDOW, BOX or PICK the whole display is recorded;
//! WINDOW names a window of the front screen by its title, BOX a part of
//! the display as left,top,width,height, and PICK WINDOW or PICK BOX has
//! it picked as the window does. SECONDS ends it, as Ctrl-C does any
//! time; FPS is the most pictures a second (30), QUALITY 1 to 100 (70),
//! CODEC H264, H265 or AV1. The sound the machine plays is recorded
//! unless NOSOUND - as played, the listener's volume and equalizer in
//! it, or with FLAT as it is mixed, before them -; MIC adds the
//! microphone, at MICLEVEL percent. POINTER
//! lays the pointer in. At the end it says what was written, unless
//! QUIET.
//!
//! The recording itself is `recording.zig`, its sound `sound.zig`.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const graphics = sdk.graphics;
const layers = sdk.layers;
const intuition = sdk.intuition;
const rtg = sdk.rtg;
const utility = sdk.utility;
const vc = sdk.videocodec;
const video = sdk.resources.video;
const cx = sdk.commodities;
const timer = sdk.devices.timer;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const LayersBase = sdk.interface.layers.LayersBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const RtgBase = sdk.interface.rtg.RtgBase;
const VideoCodecBase = sdk.interface.videocodec.VideoCodecBase;
const VideoBase = sdk.interface.video.VideoBase;
const CxBase = sdk.interface.commodities.CxBase;
const TagItem = utility.TagItem;
const Object = intuition.Object;
const rdargs = dos.rdargs;
const gc = intuition.gadgetclass;
const lg = intuition.layoutgclass;
const wn = intuition.windows;
const wc = intuition.windowclass;
const sc = intuition.screens;
const mn = intuition.menus;
const icc = intuition.icclass;
const classusr = intuition.classusr;
const ch = sdk.gadgets.chooser;
const cbox = sdk.gadgets.checkbox;
const sl = sdk.gadgets.slider;
const gf = sdk.gadgets.getfile;
const st = sdk.gadgets.string;
const tx = sdk.gadgets.text;
const prefs = sdk.prefs;
const frame = @import("commodity");
const strings = @import("strings");
const Id = strings.Id;
const Text = sdk.locale.Strings(strings);
const settings_file = @import("settings.zig");
const recording = @import("recording.zig");
const pick = @import("pick.zig");
const sound_file = @import("sound.zig");
const Settings = settings_file.Settings;
const Recording = recording.Recording;
const Kind = settings_file.Kind;
const Codec = settings_file.Codec;
const What = settings_file.What;

pub const COMMAND_NAME = "Recorder";
const VERSION = "1.0";
const DATE = "13.12.2026";
const VERSION_STRING = "\x00$VER: " ++ COMMAND_NAME ++ " " ++ VERSION ++ " (" ++ DATE ++ ")\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
const SCREEN_TITLE = COMMAND_NAME ++ " " ++ VERSION;
const ABOUT_VERSION = COMMAND_NAME ++ " " ++ VERSION ++ " (" ++ DATE ++ ")";

const template = "TO/A,WINDOW/K,BOX/K,PICK/K,SECONDS/N,FPS/N,QUALITY/N,KIND/K,CODEC/K,NOSOUND/S,FLAT/S,MIC/S,MICLEVEL/N,POINTER/S,QUIET/S";
const arg_to = 0;
const arg_window = 1;
const arg_box = 2;
const arg_pick = 3;
const arg_seconds = 4;
const arg_fps = 5;
const arg_quality = 6;
const arg_kind = 7;
const arg_codec = 8;
const arg_nosound = 9;
const arg_flat = 10;
const arg_mic = 11;
const arg_mic_level = 12;
const arg_pointer = 13;
const arg_quiet = 14;
const arg_count = 15;

/// The revisions that record: rtg.library's capture, videocodec.library's
/// writer for a live source.
const rtg_revision = 55;
const videocodec_revision = 21;

/// The drawer recordings go into before one is chosen, where it is
/// there, else RAM:.
const first_drawer = "Work:";
const fallback_drawer = "RAM:";

/// The libraries both forms use.
const Libraries = struct {
    ib: *IntuitionBase,
    gb: *GraphicsBase,
    lb: *LayersBase,
    ub: *UtilityBase,
    rb: *RtgBase,
    vcb: *VideoCodecBase,
};

// --- words for the shell -------------------------------------------------------------

fn wordIs(text: [*:0]const u8, comptime word: []const u8) bool {
    var at: usize = 0;
    while (at < word.len) : (at += 1) {
        if (text[at] == 0) return false;
        if (prefs.style.upper(text[at]) != word[at]) return false;
    }
    return text[at] == 0;
}

fn kindOf(word: [*:0]const u8) ?Kind {
    if (wordIs(word, "MP4")) return .mp4;
    if (wordIs(word, "MKV") or wordIs(word, "MATROSKA")) return .mkv;
    if (wordIs(word, "WEBM")) return .webm;
    return null;
}

fn codecOf(word: [*:0]const u8) ?Codec {
    if (wordIs(word, "H264") or wordIs(word, "H.264")) return .h264;
    if (wordIs(word, "H265") or wordIs(word, "H.265") or wordIs(word, "HEVC")) return .h265;
    if (wordIs(word, "AV1")) return .av1;
    return null;
}

fn spanOf(text: [*:0]const u8) []const u8 {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return text[0..length];
}

/// `left,top,width,height`, the width and height above 0.
fn boxOf(text: [*:0]const u8) ?rtg.RtgRect {
    const numbers = sdk.icon.file.numbers(4, spanOf(text)) orelse return null;
    if (numbers[0] < 0 or numbers[1] < 0 or numbers[2] <= 0 or numbers[3] <= 0) return null;
    return .{ .x = numbers[0], .y = numbers[1], .width = numbers[2], .height = numbers[3] };
}

/// The window of the front screen whose title is `title`: its number.
fn windowNamed(ib: *IntuitionBase, title: [*:0]const u8) ?u32 {
    const lock = ib.LockIBase(0);
    defer ib.UnlockIBase(lock);
    var at = ib.NextWindow(null);
    while (at) |window| : (at = ib.NextWindow(window)) {
        var shown: usize = 0;
        var number: usize = 0;
        ib.GetWindowAttrs(window, &[_]TagItem{
            .{ .tag = wn.WA_Title, .data = @intFromPtr(&shown) },
            .{ .tag = wn.WA_Number, .data = @intFromPtr(&number) },
            .{},
        });
        if (shown == 0) continue;
        const name: [*:0]const u8 = @ptrFromInt(shown);
        if (sameText(name, title)) return @intCast(number);
    }
    return null;
}

fn sameText(left: [*:0]const u8, right: [*:0]const u8) bool {
    var at: usize = 0;
    while (left[at] == right[at]) : (at += 1) {
        if (left[at] == 0) return true;
    }
    return false;
}

/// Whether `path` is a drawer.
fn isDrawer(sys: *ExecBase, dl: *DosBase, path: [*:0]const u8) bool {
    const lock = dl.Lock(path, dos.SHARED_LOCK) orelse return false;
    defer dl.UnLock(lock);
    const memory = sys.AllocVec(@sizeOf(dos.FileInfoBlock), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return false;
    defer sys.FreeVec(memory);
    const fib: *dos.FileInfoBlock = @ptrCast(@alignCast(memory));
    if (!dl.Examine(lock, fib)) return false;
    return fib.dir_entry_type > 0;
}

/// The time now, as the clock's parts.
fn clockNow(dl: *DosBase, ub: *UtilityBase) utility.ClockData {
    var stamp: dos.DateStamp = .{};
    _ = dl.DateStamp(&stamp);
    const seconds: u32 = @intCast(@as(i64, stamp.days) * 86400 + @as(i64, stamp.minute) * 60 + @divTrunc(stamp.tick, 50));
    var clock: utility.ClockData = .{};
    ub.Amiga2Date(seconds, &clock);
    return clock;
}

/// A film's path: `drawer` and a name of the word, the date and the
/// time, into `into`; false when it does not fit.
fn filmPath(dl: *DosBase, ub: *UtilityBase, text: *const Text, drawer: [*:0]const u8, kind: Kind, into: []u8) bool {
    var name: [settings_file.file_name_max + 1]u8 = undefined;
    const made = settings_file.fileName(&name, spanOf(text.get(.MSG_FILE_WORD)), clockNow(dl, ub), kind);
    const drawer_text = spanOf(drawer);
    if (drawer_text.len + 1 >= into.len) return false;
    @memcpy(into[0..drawer_text.len], drawer_text);
    into[drawer_text.len] = 0;
    return dl.AddPart(@ptrCast(into.ptr), made.ptr, @intCast(into.len));
}

/// The film's length as minutes and seconds - hours and minutes and
/// seconds from an hour - into `into`.
fn clockText(into: []u8, film_us: u64) [:0]const u8 {
    const seconds = film_us / 1_000_000;
    var made: [24]u8 = undefined;
    var at: usize = 0;
    if (seconds >= 3600) {
        at = putNumber(&made, at, seconds / 3600, 1);
        made[at] = ':';
        at += 1;
        at = putNumber(&made, at, seconds / 60 % 60, 2);
    } else {
        at = putNumber(&made, at, seconds / 60, 1);
    }
    made[at] = ':';
    at += 1;
    at = putNumber(&made, at, seconds % 60, 2);
    const kept = @min(at, into.len - 1);
    @memcpy(into[0..kept], made[0..kept]);
    into[kept] = 0;
    return into[0..kept :0];
}

/// A size in bytes as kilobytes, megabytes or gigabytes, a tenth shown
/// below a hundred: "850 KB", "12.4 MB".
fn sizeText(into: []u8, bytes: u64) [:0]const u8 {
    const units = [_][]const u8{ " KB", " MB", " GB" };
    var value = bytes * 10 / 1000;
    var unit: usize = 0;
    while (value >= 10_000 and unit + 1 < units.len) : (unit += 1) value /= 1000;
    var made: [32]u8 = undefined;
    var at: usize = 0;
    if (value >= 1000) {
        at = putNumber(&made, at, value / 10, 1);
    } else {
        at = putNumber(&made, at, value / 10, 1);
        made[at] = '.';
        at += 1;
        at = putNumber(&made, at, value % 10, 1);
    }
    @memcpy(made[at..][0..units[unit].len], units[unit]);
    at += units[unit].len;
    const kept = @min(at, into.len - 1);
    @memcpy(into[0..kept], made[0..kept]);
    into[kept] = 0;
    return into[0..kept :0];
}

fn putNumber(into: []u8, at: usize, value: u64, least_digits: usize) usize {
    var digits: [20]u8 = undefined;
    var count: usize = 0;
    var left = value;
    while (true) {
        digits[count] = '0' + @as(u8, @intCast(left % 10));
        count += 1;
        left /= 10;
        if (left == 0 and count >= least_digits) break;
    }
    var place = at;
    while (count > 0) {
        count -= 1;
        into[place] = digits[count];
        place += 1;
    }
    return place;
}

/// What went wrong, in words, into `into`.
fn failureText(text: *const Text, libs: Libraries, rec: *const Recording, into: []u8) [:0]const u8 {
    return switch (rec.failure) {
        .none => blk: {
            into[0] = 0;
            break :blk into[0..0 :0];
        },
        .no_memory => copied(into, text.get(.MSG_FAIL_MEMORY)),
        .no_capture => text.format(into, .MSG_FAIL_CAPTURE, .{if (rec.code != 0) libs.rb.RtgErrorText(rec.code) else @as([*:0]const u8, "")}),
        .no_writer => text.format(into, .MSG_FAIL_WRITER, .{libs.vcb.VideoErrorText(rec.code)}),
        .writing => text.format(into, .MSG_FAIL_WRITING, .{libs.vcb.VideoErrorText(rec.code)}),
        .display_changed => copied(into, text.get(.MSG_FAIL_DISPLAY)),
        .window_closed => copied(into, text.get(.MSG_FAIL_WINDOW)),
        .no_timer => copied(into, text.get(.MSG_FAIL_TIMER)),
    };
}

fn copied(into: []u8, from: [*:0]const u8) [:0]const u8 {
    var at: usize = 0;
    while (at + 1 < into.len and from[at] != 0) : (at += 1) into[at] = from[at];
    into[at] = 0;
    return into[0..at :0];
}

// --- the shell's form ----------------------------------------------------------------

fn shellForm(sys: *ExecBase, dl: *DosBase, text: *const Text, libs: Libraries) i32 {
    var argv: [arg_count]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const name: [*:0]const u8 = COMMAND_NAME;
    const to = rdargs.string(argv[arg_to]).?;
    const quiet = argv[arg_quiet] != 0;

    var kind: Kind = settings_file.kindOfName(spanOf(to)) orelse .mp4;
    if (rdargs.string(argv[arg_kind])) |word| kind = kindOf(word) orelse {
        _ = text.printf(dl, .MSG_BAD_KIND, .{name});
        return dos.RETURN_ERROR;
    };
    var codec: Codec = if (kind == .webm) .av1 else .h264;
    if (rdargs.string(argv[arg_codec])) |word| codec = codecOf(word) orelse {
        _ = text.printf(dl, .MSG_BAD_CODEC, .{name});
        return dos.RETURN_ERROR;
    };
    const numbers = [_]struct { slot: usize, word: [*:0]const u8, least: u32, most: u32, default: u32 }{
        .{ .slot = arg_seconds, .word = "SECONDS", .least = 1, .most = 24 * 3600, .default = 0 },
        .{ .slot = arg_fps, .word = "FPS", .least = settings_file.fps_least, .most = settings_file.fps_most, .default = 30 },
        .{ .slot = arg_quality, .word = "QUALITY", .least = settings_file.quality_least, .most = settings_file.quality_most, .default = 70 },
        .{ .slot = arg_mic_level, .word = "MICLEVEL", .least = 0, .most = settings_file.mic_level_most, .default = 100 },
    };
    var values: [numbers.len]u32 = undefined;
    for (numbers, 0..) |number, at| {
        values[at] = number.default;
        const given = rdargs.number(argv[number.slot]) orelse continue;
        if (given < number.least or given > number.most) {
            _ = text.printf(dl, .MSG_BAD_NUMBER, .{ name, number.word, @as(u64, number.least), @as(u64, number.most) });
            return dos.RETURN_ERROR;
        }
        values[at] = @intCast(given);
    }

    const front = pick.frontScreen(libs.ib) orelse {
        _ = dl.PutStr(text.get(.MSG_FAIL_NO_SCREEN));
        _ = dl.PutStr("\n");
        return dos.RETURN_FAIL;
    };
    var plan = recording.Plan{
        .board = front.board,
        .path = to,
        .kind = kind,
        .codec = codec,
        .seconds = values[0],
        .fps = values[1],
        .quality = values[2],
        .mic_level = values[3],
        .pointer = argv[arg_pointer] != 0,
        .sound = argv[arg_nosound] == 0,
        .flat = argv[arg_flat] != 0,
        .mic = argv[arg_mic] != 0,
    };
    if (rdargs.string(argv[arg_window])) |title| {
        plan.what = .window;
        plan.window = windowNamed(libs.ib, title) orelse {
            _ = text.printf(dl, .MSG_NO_SUCH_WINDOW, .{ name, title });
            return dos.RETURN_ERROR;
        };
    } else if (rdargs.string(argv[arg_box])) |words| {
        plan.what = .part;
        plan.box = boxOf(words) orelse {
            _ = text.printf(dl, .MSG_BAD_BOX, .{name});
            return dos.RETURN_ERROR;
        };
    } else if (rdargs.string(argv[arg_pick])) |word| {
        const window = wordIs(word, "WINDOW");
        if (!window and !wordIs(word, "BOX")) {
            _ = text.printf(dl, .MSG_BAD_PICK, .{name});
            return dos.RETURN_ERROR;
        }
        const hint = text.get(if (window) .MSG_PICK_WINDOW else .MSG_PICK_PART);
        switch (pick.pick(sys, libs.ib, libs.gb, libs.rb, window, hint)) {
            .window => |number| {
                plan.what = .window;
                plan.window = number;
            },
            .part => |box| {
                plan.what = .part;
                plan.box = box;
            },
            .none => return dos.RETURN_WARN,
        }
    }

    // TO a drawer: the film named in it by the time.
    var path: [dos.path_max + 1]u8 = @splat(0);
    if (isDrawer(sys, dl, to)) {
        if (!filmPath(dl, libs.ub, text, to, kind, &path)) {
            _ = text.printf(dl, .MSG_NOMEMORY, .{name});
            return dos.RETURN_FAIL;
        }
        plan.path = @ptrCast(&path);
    }

    const rec = recording.make(sys, dl, libs.rb, libs.vcb, libs.ib, libs.lb, plan) orelse {
        _ = text.printf(dl, .MSG_NOMEMORY, .{name});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(rec);
    if (!quiet) {
        const said = text.get(switch (plan.what) {
            .display => .MSG_SAID_DISPLAY,
            .window => .MSG_SAID_WINDOW,
            .part => .MSG_SAID_PART,
        });
        var info: rtg.RtgBoardInfo = .{};
        _ = libs.rb.GetBoardInfo(front.board, &info, @sizeOf(rtg.RtgBoardInfo));
        const width: u64 = if (plan.what == .part) @intCast(plan.box.width) else info.width;
        const height: u64 = if (plan.what == .part) @intCast(plan.box.height) else info.height;
        if (plan.what == .window) {
            _ = text.printf(dl, .MSG_STARTED_WINDOW, .{plan.path});
        } else {
            _ = text.printf(dl, .MSG_STARTED, .{ said, width, height, plan.path });
        }
    }
    rec.run();

    var why: [200]u8 = undefined;
    if (rec.failure != .none) {
        _ = text.printf(dl, .MSG_FAILED, .{ plan.path, failureText(text, libs, rec, &why).ptr });
    }
    if (!quiet and rec.progress.pictures != 0) summary(dl, text, rec);
    return if (rec.failure == .none) dos.RETURN_OK else if (rec.progress.pictures != 0) dos.RETURN_WARN else dos.RETURN_ERROR;
}

/// What a recording wrote, said in the shell.
fn summary(dl: *DosBase, text: *const Text, rec: *const Recording) void {
    const info = &rec.info;
    _ = text.printf(dl, .MSG_SUMMARY, .{ rec.plan.path, rec.film_us / 1_000_000, rec.film_us / 1000 % 1000, @as(u64, info.frames), @as(u64, info.keys), info.bytes });
    if (rec.has_sound) {
        _ = text.printf(dl, .MSG_SUMMARY_SOUND, .{ info.sound_frames, info.sound_bytes, rec.dropped, rec.repeated });
        if (rec.late != 0) _ = text.printf(dl, .MSG_SUMMARY_LATE, .{ rec.late / 48_000, rec.late * 1000 / 48_000 % 1000 });
    } else {
        _ = text.printf(dl, .MSG_SUMMARY_SILENT, .{});
    }
    const module: [*:0]const u8 = @ptrCast(&info.name);
    _ = text.printf(dl, .MSG_SUMMARY_ENCODER, .{ module, @as(u64, info.version), @as(u64, info.revision), @as(u64, rec.cores), @as(u64, rec.busy_tenths / 10), @as(u64, rec.busy_tenths % 10) });
}

// --- the window -----------------------------------------------------------------------

const ID_WHAT = 1;
const ID_KIND = 2;
const ID_CODEC = 3;
const ID_QUALITY = 4;
const ID_FPS = 5;
const ID_POINTER = 6;
const ID_SOUND = 7;
const ID_MIC = 8;
const ID_MIC_LEVEL = 9;
const ID_DRAWER = 10;
const ID_HOTKEY = 11;
const ID_RECORD = 12;
const ID_STATUS = 13;
const ID_FLAT = 14;
const id_count = 15;

/// The hot key's id among the commodity's messages.
const hotkey_id = 1;

const MENU_PROJECT = 0;
const ITEM_HIDE = 0;
const ITEM_ABOUT = 1;
const ITEM_QUIT = 3;

const MenuEntry = struct { menu: mn.NewMenu, text: ?Id = null };

fn menuTitle(id: Id) MenuEntry {
    return .{ .menu = .{ .type = mn.NM_TITLE, .label = strings.builtin(id) }, .text = id };
}

fn menuItem(id: Id, key: ?[*:0]const u8) MenuEntry {
    return .{ .menu = .{ .type = mn.NM_ITEM, .label = strings.builtin(id), .comm_key = key }, .text = id };
}

const menu_table = [_]MenuEntry{
    menuTitle(.MSG_MENU_PROJECT),
    menuItem(.MSG_MENU_HIDE, "H"),
    menuItem(.MSG_MENU_ABOUT, null),
    .{ .menu = .{ .type = mn.NM_ITEM, .label = mn.NM_BARLABEL } },
    menuItem(.MSG_MENU_QUIT, "Q"),
};

const kind_labels = [_]?[*:0]const u8{ "MP4", "Matroska", "WebM", null };

/// The codecs offered: those the chip encodes first, then the others,
/// which a codec module does in software.
const Offered = struct {
    codecs: [3]Codec = undefined,
    count: usize = 0,
    labels: [4]?[*:0]const u8 = @splat(null),
    words: [3][48]u8 = undefined,

    fn make(offered: *Offered, sys: *ExecBase, text: *const Text) void {
        var chip: u32 = 0;
        if (sys.OpenResource(video.VIDEONAME)) |found| {
            const vb: *VideoBase = @ptrCast(found);
            chip = vb.VideoEncCodecs(0, null);
        }
        const bits = [_]struct { codec: Codec, bit: u32 }{
            .{ .codec = .h264, .bit = video.VDCODEC_H264 },
            .{ .codec = .h265, .bit = video.VDCODEC_H265 },
            .{ .codec = .av1, .bit = video.VDCODEC_AV1 },
        };
        for (bits) |entry| {
            if (chip & entry.bit == 0) continue;
            offered.add(entry.codec, text.format(&offered.words[offered.count], .MSG_CODEC_CHIP, .{entry.codec.label()}).ptr);
        }
        for (bits) |entry| {
            if (chip & entry.bit != 0) continue;
            offered.add(entry.codec, entry.codec.label());
        }
    }

    fn add(offered: *Offered, codec: Codec, label: [*:0]const u8) void {
        offered.codecs[offered.count] = codec;
        offered.labels[offered.count] = label;
        offered.count += 1;
    }

    fn indexOf(offered: *const Offered, codec: Codec) u32 {
        for (offered.codecs[0..offered.count], 0..) |one, at| {
            if (one == codec) return @intCast(at);
        }
        return 0;
    }
};

const App = struct {
    sys: *ExecBase,
    dl: *DosBase,
    libs: Libraries,
    text: *const Text,
    object: *Object,
    window: *intuition.Window,
    menu: ?*intuition.Menu = null,
    gadgets: [id_count]?*Object = @splat(null),
    offered: *Offered,
    settings: Settings = .{},

    /// The commodity, when commodities.library is there, and its hot key.
    commodity: ?frame.Commodity = null,
    hotkey: ?*cx.CxObj = null,
    hidden: bool = false,

    /// The recording running, its process's end message, and the timer
    /// that has the window say how far it is.
    rec: ?*Recording = null,
    end_port: *exec.MsgPort,
    ended: exec.Message = .{},
    tick: timer.TimeRequest = .{},
    ticking: bool = false,
    path: [dos.path_max + 1]u8 = @splat(0),
    status: [256]u8 = @splat(0),

    fn set(app: *App, id: usize, tags: []const TagItem) void {
        const object = app.gadgets[id] orelse return;
        _ = app.libs.ib.SetGadgetAttrsTagList(object, app.window, tags.ptr);
    }

    fn get(app: *App, id: usize, tag: u32) usize {
        var value: usize = 0;
        _ = app.libs.ib.GetAttr(tag, app.gadgets[id], &value);
        return value;
    }

    fn say(app: *App, words: [*:0]const u8) void {
        _ = copied(&app.status, words);
        app.set(ID_STATUS, &.{ .{ .tag = tx.TEXT_Text, .data = @intFromPtr(&app.status) }, .{} });
    }

    fn sayReady(app: *App) void {
        if (app.hotkey != null) {
            var made: [256]u8 = undefined;
            app.say(app.text.format(&made, .MSG_READY, .{@as([*:0]const u8, app.settings.hotkeyText().?.ptr)}).ptr);
        } else {
            app.say(app.text.get(.MSG_READY_NO_KEY));
        }
    }

    // --- the settings --------------------------------------------------------

    /// What the gadgets say, read into the settings.
    fn read(app: *App) void {
        const settings = &app.settings;
        settings.what = @enumFromInt(@min(app.get(ID_WHAT, ch.CHOOSER_Active), 2));
        settings.kind = @enumFromInt(@min(app.get(ID_KIND, ch.CHOOSER_Active), 2));
        settings.codec = app.offered.codecs[@min(app.get(ID_CODEC, ch.CHOOSER_Active), app.offered.count - 1)];
        settings.quality = @intCast(@max(app.get(ID_QUALITY, sl.SLIDER_Level), 1));
        settings.fps = @intCast(@max(app.get(ID_FPS, sl.SLIDER_Level), 1));
        settings.pointer = app.get(ID_POINTER, cbox.CHECKBOX_Checked) != 0;
        settings.sound = app.get(ID_SOUND, cbox.CHECKBOX_Checked) != 0;
        settings.flat = app.get(ID_FLAT, ch.CHOOSER_Active) != 0;
        settings.mic = app.get(ID_MIC, cbox.CHECKBOX_Checked) != 0;
        settings.mic_level = @intCast(app.get(ID_MIC_LEVEL, sl.SLIDER_Level));
        const drawer = app.get(ID_DRAWER, gf.GETFILE_Drawer);
        if (drawer != 0) _ = settings.setDrawer(spanOf(@ptrFromInt(drawer)));
    }

    /// The settings kept in ENV: and ENVARC:, with the window's place.
    fn save(app: *App) void {
        var left: usize = 0;
        var top: usize = 0;
        var width: usize = 0;
        var height: usize = 0;
        app.libs.ib.GetWindowAttrs(app.window, &[_]TagItem{
            .{ .tag = wn.WA_Left, .data = @intFromPtr(&left) },
            .{ .tag = wn.WA_Top, .data = @intFromPtr(&top) },
            .{ .tag = wn.WA_Width, .data = @intFromPtr(&width) },
            .{ .tag = wn.WA_Height, .data = @intFromPtr(&height) },
            .{},
        });
        app.settings.box = .{ .left = @intCast(@as(isize, @bitCast(left))), .top = @intCast(@as(isize, @bitCast(top))), .width = @intCast(width), .height = @intCast(height) };
        var line: [settings_file.header.len + settings_file.line_max + 2]u8 = undefined;
        @memcpy(line[0..settings_file.header.len], settings_file.header);
        var at = settings_file.header.len;
        at += settings_file.write(&app.settings, line[at..]);
        line[at] = '\n';
        at += 1;
        _ = prefs.save(app.dl, settings_file.ENV_FILE, line[0..at]);
        _ = prefs.save(app.dl, settings_file.ENVARC_FILE, line[0..at]);
    }

    /// Kind and codec kept together: a WebM holds AV1 alone.
    fn kindPicked(app: *App) void {
        app.read();
        if (app.settings.kind == .webm and app.settings.codec != .av1) {
            app.settings.codec = .av1;
            app.set(ID_CODEC, &.{ .{ .tag = ch.CHOOSER_Active, .data = app.offered.indexOf(.av1) }, .{} });
        }
    }

    fn codecPicked(app: *App) void {
        app.read();
        if (app.settings.kind == .webm and app.settings.codec != .av1) {
            app.settings.kind = .mp4;
            app.set(ID_KIND, &.{ .{ .tag = ch.CHOOSER_Active, .data = 0 }, .{} });
        }
    }

    // --- the hot key ---------------------------------------------------------

    /// The hot key the settings name put under the commodity, the one
    /// before taken away; false when it is no hot key.
    fn makeHotkey(app: *App) bool {
        const commodity = app.commodity orelse return false;
        const keys = app.settings.hotkeyText() orelse return false;
        var check: cx.InputXpression = .{};
        if (commodity.cb.ParseIX(keys.ptr, &check) != 0) return false;
        const made = cx.HotKey(commodity.cb, keys.ptr, commodity.port, hotkey_id) orelse return false;
        if (app.hotkey) |old| commodity.cb.DeleteCxObjAll(old);
        app.hotkey = made;
        return commodity.attach(made);
    }

    fn hotkeyTyped(app: *App) void {
        const typed_at = app.get(ID_HOTKEY, gc.STRINGA_TextVal);
        const typed: [*:0]const u8 = if (typed_at != 0) @ptrFromInt(typed_at) else "";
        var before: [settings_file.hotkey_max + 1]u8 = app.settings.hotkey;
        const before_text: [*:0]const u8 = @ptrCast(&before);
        if (sameText(typed, before_text)) return;
        if (app.settings.setHotkey(spanOf(typed)) and app.makeHotkey()) {
            app.sayReady();
            return;
        }
        // Not a hot key: the one before stays.
        app.settings.hotkey = before;
        _ = app.makeHotkey();
        var made: [256]u8 = undefined;
        app.say(app.text.format(&made, .MSG_BAD_HOTKEY, .{ typed, before_text }).ptr);
        app.set(ID_HOTKEY, &.{ .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr(before_text) }, .{} });
    }

    // --- recording -------------------------------------------------------------

    fn recording_now(app: *const App) bool {
        return app.rec != null;
    }

    /// Record pressed, or the hot key: a recording started, or the one
    /// running stopped.
    fn toggle(app: *App) void {
        if (app.rec) |rec| {
            rec.halt();
            app.say(app.text.get(.MSG_FINISHING));
            return;
        }
        app.start();
    }

    fn start(app: *App) void {
        app.read();
        const settings = &app.settings;
        const front = pick.frontScreen(app.libs.ib) orelse return app.say(app.text.get(.MSG_FAIL_NO_SCREEN));
        var plan = recording.Plan{
            .what = settings.what,
            .board = front.board,
            .path = @ptrCast(&app.path),
            .kind = settings.kind,
            .codec = settings.codec,
            .quality = settings.quality,
            .fps = settings.fps,
            .pointer = settings.pointer,
            .sound = settings.sound,
            .flat = settings.flat,
            .mic = settings.mic,
            .mic_level = settings.mic_level,
        };
        if (settings.what != .display) {
            // The window out of the way while the screen is picked from.
            const was_hidden = app.hidden;
            if (!was_hidden) app.libs.ib.HideWindow(app.window);
            const hint = app.text.get(if (settings.what == .window) .MSG_PICK_WINDOW else .MSG_PICK_PART);
            const picked = pick.pick(app.sys, app.libs.ib, app.libs.gb, app.libs.rb, settings.what == .window, hint);
            if (!was_hidden) {
                app.libs.ib.ShowWindow(app.window);
                app.libs.ib.WindowToFront(app.window);
            }
            switch (picked) {
                .window => |number| plan.window = number,
                .part => |box| plan.box = box,
                .none => return,
            }
        }
        if (!filmPath(app.dl, app.libs.ub, app.text, app.saveInto(), settings.kind, &app.path)) return app.say(app.text.get(.MSG_FAIL_MEMORY));
        const rec = recording.make(app.sys, app.dl, app.libs.rb, app.libs.vcb, app.libs.ib, app.libs.lb, plan) orelse return app.say(app.text.get(.MSG_FAIL_MEMORY));
        const tags = [_]TagItem{
            .{ .tag = dos.NP_Entry, .data = @intFromPtr(&recordEntry) },
            .{ .tag = dos.NP_Name, .data = @intFromPtr("Recorder recording") },
            .{ .tag = dos.NP_UserData, .data = @intFromPtr(rec) },
            .{ .tag = dos.NP_StackSize, .data = 16 * 4096 },
            .{ .tag = dos.NP_EndMsg, .data = @intFromPtr(&app.ended) },
            .{},
        };
        app.ended = .{ .reply_port = app.end_port, .length = @sizeOf(exec.Message) };
        if (app.dl.CreateNewProc(&tags) == null) {
            app.sys.FreeVec(rec);
            return app.say(app.text.get(.MSG_FAIL_TIMER));
        }
        app.rec = rec;
        app.save();
        app.set(ID_RECORD, &.{ .{ .tag = gc.GA_Text, .data = @intFromPtr(app.text.get(.MSG_STOP)) }, .{} });
        app.lock(true);
        app.startTick();
        app.progress();
    }

    /// The drawer recordings go into: the one chosen, else Work: where
    /// it is there, else RAM:.
    fn saveInto(app: *App) [*:0]const u8 {
        if (app.settings.drawerName()) |name| return name.ptr;
        if (isDrawer(app.sys, app.dl, first_drawer)) return first_drawer;
        return fallback_drawer;
    }

    /// The gadgets that say how to record held while it records - the
    /// sound's stay, which change the film as it records.
    fn lock(app: *App, held: bool) void {
        for ([_]usize{ ID_WHAT, ID_KIND, ID_CODEC, ID_QUALITY, ID_FPS, ID_POINTER, ID_FLAT, ID_DRAWER }) |id| {
            app.set(id, &.{ .{ .tag = gc.GA_Disabled, .data = @intFromBool(held) }, .{} });
        }
    }

    fn startTick(app: *App) void {
        if (app.ticking) return;
        app.tick.node.command = timer.TR_ADDREQUEST;
        app.tick.time = .{ .secs = 0, .micro = 500_000 };
        app.sys.SendIO(&app.tick.node);
        app.ticking = true;
    }

    /// How far the recording is, said.
    fn progress(app: *App) void {
        const rec = app.rec orelse return;
        const state = @atomicLoad(recording.State, &rec.progress.state, .acquire);
        if (state == .finishing) return app.say(app.text.get(.MSG_FINISHING));
        if (state != .recording) return;
        var length: [24]u8 = undefined;
        var size: [24]u8 = undefined;
        var made: [256]u8 = undefined;
        const film_us = @atomicLoad(u64, &rec.progress.film_us, .acquire);
        const bytes = @atomicLoad(u64, &rec.progress.bytes, .acquire);
        const rate = @atomicLoad(u32, &rec.progress.last_second, .acquire);
        app.say(app.text.format(&made, .MSG_RECORDING, .{ clockText(&length, film_us).ptr, sizeText(&size, bytes).ptr, @as(u64, rate) }).ptr);
    }

    /// The recording's process ended: what came of it said, and the
    /// window ready for the next.
    fn finished(app: *App) void {
        const rec = app.rec orelse return;
        app.rec = null;
        defer app.sys.FreeVec(rec);
        app.set(ID_RECORD, &.{ .{ .tag = gc.GA_Text, .data = @intFromPtr(app.text.get(.MSG_RECORD)) }, .{} });
        app.lock(false);
        if (rec.failure != .none) {
            var why: [200]u8 = undefined;
            return app.say(failureText(app.text, app.libs, rec, &why).ptr);
        }
        var made: [320]u8 = undefined;
        var length: [24]u8 = undefined;
        var size: [24]u8 = undefined;
        const name = app.dl.FilePart(@ptrCast(&app.path));
        const silent = (rec.plan.sound or rec.plan.mic) and !rec.has_sound;
        const values = .{ name, clockText(&length, rec.film_us).ptr, sizeText(&size, rec.info.bytes + rec.info.sound_bytes).ptr };
        app.say((if (silent) app.text.format(&made, .MSG_SAVED_SILENT, values) else app.text.format(&made, .MSG_SAVED, values)).ptr);
    }

    /// The sound switched while it records.
    fn soundChanged(app: *App) void {
        app.read();
        const rec = app.rec orelse return;
        rec.setSound(app.settings.sound, app.settings.mic, app.settings.mic_level);
    }

    /// The recording stopped and waited for: the window closes.
    fn stopAndWait(app: *App) void {
        const rec = app.rec orelse return;
        rec.halt();
        _ = app.sys.WaitPort(app.end_port);
        _ = app.sys.GetMsg(app.end_port);
        app.finished();
    }

    // --- showing and hiding ------------------------------------------------------

    fn show(app: *App) void {
        if (app.hidden) app.libs.ib.ShowWindow(app.window);
        app.hidden = false;
        app.libs.ib.WindowToFront(app.window);
        app.libs.ib.ActivateWindow(app.window);
    }

    fn hide(app: *App) void {
        if (app.commodity == null) return;
        if (!app.hidden) app.libs.ib.HideWindow(app.window);
        app.hidden = true;
    }

    // --- the menus ----------------------------------------------------------

    fn makeMenus(app: *App, screen: *intuition.Screen) void {
        var table: [menu_table.len + 1]mn.NewMenu = undefined;
        for (menu_table, 0..) |entry, at| {
            table[at] = entry.menu;
            if (entry.text) |id| table[at].label = app.text.get(id);
        }
        table[menu_table.len] = .{};
        const ib = app.libs.ib;
        const made = ib.CreateMenusA(&table, null) orelse return;
        if (!ib.LayoutMenusA(made, screen, null) or !ib.SetMenuStrip(app.window, made)) {
            ib.FreeMenus(made);
            return;
        }
        app.menu = made;
    }

    fn dropMenus(app: *App) void {
        const made = app.menu orelse return;
        app.libs.ib.ClearMenuStrip(app.window);
        app.libs.ib.FreeMenus(made);
        app.menu = null;
    }

    /// The items picked; false for Quit.
    fn chosen(app: *App, first: u32) bool {
        var number = first;
        while (number != mn.MENUNULL) {
            const item = app.libs.ib.ItemAddress(app.menu, number) orelse break;
            if (mn.MENUNUM(number) == MENU_PROJECT) switch (mn.ITEMNUM(number)) {
                ITEM_HIDE => app.hide(),
                ITEM_ABOUT => app.about(),
                ITEM_QUIT => return false,
                else => {},
            };
            number = item.next_select;
        }
        return true;
    }

    fn about(app: *App) void {
        const easy = intuition.EasyStruct{
            .title = app.text.get(.MSG_ABOUT_TITLE),
            .text_format = app.text.get(.MSG_ABOUT),
            .gadget_format = app.text.get(.MSG_OK),
        };
        comptime exec.checkFormat(strings.builtin(.MSG_ABOUT), @TypeOf(.{@as([*:0]const u8, ABOUT_VERSION)}));
        const stream = exec.fmtStream(.{@as([*:0]const u8, ABOUT_VERSION)});
        _ = app.libs.ib.EasyRequestArgs(app.window, &easy, null, &stream);
    }
};

fn recordEntry(sys: *ExecBase) callconv(.c) void {
    const rec: *Recording = @ptrCast(@alignCast(sys.FindTask(null).?.user_data.?));
    rec.run();
}

fn button(ib: *IntuitionBase, label: [*:0]const u8, id: usize) ?*Object {
    return ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Text, .data = @intFromPtr(label) },
        .{ .tag = gc.GA_ID, .data = id },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{},
    });
}

fn chooser(ib: *IntuitionBase, id: usize, labels: [*]const ?[*:0]const u8, active: u32) ?*Object {
    return ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = id },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = ch.CHOOSER_Labels, .data = @intFromPtr(labels) },
        .{ .tag = ch.CHOOSER_Active, .data = active },
        .{},
    });
}

fn checkbox(ib: *IntuitionBase, id: usize, checked: bool) ?*Object {
    return ib.NewObjectTagList(null, cbox.CHECKBOX_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = id },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = cbox.CHECKBOX_Checked, .data = @intFromBool(checked) },
        .{},
    });
}

fn slider(ib: *IntuitionBase, id: usize, least: u32, most: u32, level: u32) ?*Object {
    return ib.NewObjectTagList(null, sl.SLIDER_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = id },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = sl.SLIDER_Min, .data = least },
        .{ .tag = sl.SLIDER_Max, .data = most },
        .{ .tag = sl.SLIDER_Level, .data = level },
        .{ .tag = sl.SLIDER_LevelFormat, .data = @intFromPtr("%ld") },
        .{ .tag = sl.SLIDER_MaxLevelLen, .data = 3 },
        .{ .tag = sl.SLIDER_LevelPlace, .data = sl.SLIDER_PLACE_RIGHT },
        .{},
    });
}

fn row(ib: *IntuitionBase, children: []const TagItem) ?*Object {
    var tags: [16]TagItem = @splat(.{});
    tags[0] = .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ };
    tags[1] = .{ .tag = lg.LAYOUTA_Spacing, .data = 8 };
    @memcpy(tags[2..][0..children.len], children);
    return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &tags);
}

fn windowForm(sys: *ExecBase, dl: *DosBase, text: *const Text, libs: Libraries) i32 {
    const name: [*:0]const u8 = COMMAND_NAME;
    const ib = libs.ib;
    var gadget_libraries: [6]?*exec.Library = @splat(null);
    defer for (gadget_libraries) |lib| sys.CloseLibrary(lib);
    const wanted = [_][*:0]const u8{ ch.CHOOSER_LIBRARY, cbox.CHECKBOX_LIBRARY, sl.SLIDER_LIBRARY, gf.GETFILE_LIBRARY, st.STRING_LIBRARY, tx.TEXT_LIBRARY };
    for (wanted, 0..) |library, at| {
        gadget_libraries[at] = sys.OpenLibrary(library, 0) orelse {
            _ = text.printf(dl, .MSG_NOLIBRARY, .{ name, library });
            return dos.RETURN_FAIL;
        };
    }

    // What the window was left with.
    var settings: Settings = .{};
    var kept_line: [settings_file.header.len + settings_file.line_max + 64]u8 = undefined;
    if (prefs.load(dl, settings_file.ENV_FILE, &kept_line)) |whole| {
        if (prefs.firstLine(whole)) |line| _ = settings_file.parse(libs.ub, line, &settings);
    }

    const memory = sys.AllocVec(@sizeOf(App) + @sizeOf(Offered), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        _ = text.printf(dl, .MSG_NOMEMORY, .{name});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const bytes: [*]u8 = @ptrCast(memory);
    const offered: *Offered = @ptrCast(@alignCast(bytes + @sizeOf(App)));
    offered.* = .{};
    offered.make(sys, text);

    const screen = ib.LockPubScreen(null) orelse {
        _ = text.printf(dl, .MSG_NOWINDOW, .{name});
        return dos.RETURN_FAIL;
    };
    defer ib.UnlockPubScreen(null, screen);

    var what_labels = [_]?[*:0]const u8{ text.get(.MSG_WHAT_DISPLAY), text.get(.MSG_WHAT_WINDOW), text.get(.MSG_WHAT_PART), null };
    var flat_labels = [_]?[*:0]const u8{ text.get(.MSG_SOUND_AS_PLAYED), text.get(.MSG_SOUND_FLAT), null };
    var parts: [id_count]?*Object = @splat(null);
    parts[ID_WHAT] = chooser(ib, ID_WHAT, &what_labels, @intFromEnum(settings.what));
    parts[ID_KIND] = chooser(ib, ID_KIND, &kind_labels, @intFromEnum(settings.kind));
    parts[ID_CODEC] = chooser(ib, ID_CODEC, &offered.labels, offered.indexOf(settings.codec));
    parts[ID_QUALITY] = slider(ib, ID_QUALITY, settings_file.quality_least, settings_file.quality_most, settings.quality);
    parts[ID_FPS] = slider(ib, ID_FPS, settings_file.fps_least, settings_file.fps_most, settings.fps);
    parts[ID_POINTER] = checkbox(ib, ID_POINTER, settings.pointer);
    parts[ID_SOUND] = checkbox(ib, ID_SOUND, settings.sound);
    parts[ID_FLAT] = chooser(ib, ID_FLAT, &flat_labels, @intFromBool(settings.flat));
    parts[ID_MIC] = checkbox(ib, ID_MIC, settings.mic);
    parts[ID_MIC_LEVEL] = slider(ib, ID_MIC_LEVEL, 0, settings_file.mic_level_most, settings.mic_level);
    const drawer_now: [*:0]const u8 = if (settings.drawerName()) |drawer| drawer.ptr else if (isDrawer(sys, dl, first_drawer)) first_drawer else fallback_drawer;
    parts[ID_DRAWER] = ib.NewObjectTagList(null, gf.GETFILE_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = ID_DRAWER },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = icc.ICA_TARGET, .data = icc.ICTARGET_IDCMP },
        .{ .tag = gf.GETFILE_TitleText, .data = @intFromPtr(text.get(.MSG_DRAWER_TITLE)) },
        .{ .tag = gf.GETFILE_DrawersOnly, .data = 1 },
        .{ .tag = gf.GETFILE_Drawer, .data = @intFromPtr(drawer_now) },
        .{},
    });
    parts[ID_HOTKEY] = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = ID_HOTKEY },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = gc.GA_TabCycle, .data = 1 },
        .{ .tag = gc.STRINGA_MaxChars, .data = settings_file.hotkey_max },
        .{ .tag = gc.STRINGA_TextVal, .data = if (settings.hotkeyText()) |keys| @intFromPtr(keys.ptr) else @intFromPtr("") },
        .{},
    });
    parts[ID_STATUS] = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = ID_STATUS },
        .{ .tag = tx.TEXT_CopyText, .data = 1 },
        .{ .tag = tx.TEXT_Clipped, .data = 1 },
        .{ .tag = tx.TEXT_Text, .data = @intFromPtr("") },
        .{},
    });
    parts[ID_RECORD] = button(ib, text.get(.MSG_RECORD), ID_RECORD);
    for (parts[1..]) |part| {
        if (part == null) {
            for (parts) |made| if (made) |object| ib.DisposeObject(object);
            _ = text.printf(dl, .MSG_NOMEMORY, .{name});
            return dos.RETURN_FAIL;
        }
    }
    const film_row = row(ib, &.{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_KIND].?) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_CODEC].?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_CODEC)) },
    });
    const sound_row = row(ib, &.{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_SOUND].?) },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_FLAT].?) },
    });
    const mic_row = row(ib, &.{
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_MIC].?) },
        .{ .tag = lg.CHILDA_WeightWidth, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_MIC_LEVEL].?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_MIC_LEVEL)) },
    });
    if (film_row == null or sound_row == null or mic_row == null) {
        if (film_row) |made| ib.DisposeObject(made) else {
            ib.DisposeObject(parts[ID_KIND]);
            ib.DisposeObject(parts[ID_CODEC]);
        }
        if (sound_row) |made| ib.DisposeObject(made) else {
            ib.DisposeObject(parts[ID_SOUND]);
            ib.DisposeObject(parts[ID_FLAT]);
        }
        if (mic_row) |made| ib.DisposeObject(made) else {
            ib.DisposeObject(parts[ID_MIC]);
            ib.DisposeObject(parts[ID_MIC_LEVEL]);
        }
        for ([_]usize{ ID_WHAT, ID_QUALITY, ID_FPS, ID_POINTER, ID_DRAWER, ID_HOTKEY, ID_STATUS, ID_RECORD }) |id| ib.DisposeObject(parts[id]);
        _ = text.printf(dl, .MSG_NOMEMORY, .{name});
        return dos.RETURN_FAIL;
    }
    const layout = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_VERT },
        .{ .tag = lg.LAYOUTA_Margin, .data = 8 },
        .{ .tag = lg.LAYOUTA_Spacing, .data = 6 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_WHAT].?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_WHAT)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(film_row.?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_KIND)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_QUALITY].?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_QUALITY)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_FPS].?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_FPS)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_POINTER].?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_POINTER)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(sound_row.?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_SOUND)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(mic_row.?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_MIC)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_DRAWER].?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_DRAWER)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_HOTKEY].?) },
        .{ .tag = lg.CHILDA_Label, .data = @intFromPtr(text.get(.MSG_HOTKEY)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_STATUS].?) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(parts[ID_RECORD].?) },
        .{},
    }) orelse {
        ib.DisposeObject(film_row);
        ib.DisposeObject(sound_row);
        ib.DisposeObject(mic_row);
        for ([_]usize{ ID_WHAT, ID_QUALITY, ID_FPS, ID_POINTER, ID_DRAWER, ID_HOTKEY, ID_STATUS, ID_RECORD }) |id| ib.DisposeObject(parts[id]);
        _ = text.printf(dl, .MSG_NOMEMORY, .{name});
        return dos.RETURN_FAIL;
    };
    const box = settings.box;
    const object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr(text.get(.MSG_WINDOW_TITLE)) },
        .{ .tag = wn.WA_ScreenTitle, .data = @intFromPtr(SCREEN_TITLE) },
        .{ .tag = wn.WA_PubScreen, .data = @intFromPtr(screen) },
        if (box) |kept| .{ .tag = wn.WA_Left, .data = @intCast(kept.left) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        if (box) |kept| .{ .tag = wn.WA_Top, .data = @intCast(kept.top) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        .{ .tag = wn.WA_AutoAdjust, .data = 1 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_MENUPICK | wn.IDCMP_IDCMPUPDATE },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) },
        .{},
    }) orelse {
        ib.DisposeObject(layout);
        _ = text.printf(dl, .MSG_NOMEMORY, .{name});
        return dos.RETURN_FAIL;
    };
    defer ib.DisposeObject(object);

    const end_port = sys.CreateMsgPort() orelse {
        _ = text.printf(dl, .MSG_NOMEMORY, .{name});
        return dos.RETURN_FAIL;
    };
    defer sys.DeleteMsgPort(end_port);
    const tick_port = sys.CreateMsgPort() orelse {
        _ = text.printf(dl, .MSG_NOMEMORY, .{name});
        return dos.RETURN_FAIL;
    };
    defer sys.DeleteMsgPort(tick_port);

    var open = wc.WmOpen{};
    if (ib.SendMessage(object, @ptrCast(&open)) == 0) {
        _ = text.printf(dl, .MSG_NOWINDOW, .{name});
        return dos.RETURN_FAIL;
    }
    var window_pointer: usize = 0;
    _ = ib.GetAttr(wc.WINDOWA_Window, object, &window_pointer);
    const window: *intuition.Window = @ptrFromInt(window_pointer);

    const app: *App = @ptrCast(@alignCast(memory));
    app.* = .{
        .sys = sys,
        .dl = dl,
        .libs = libs,
        .text = text,
        .object = object,
        .window = window,
        .gadgets = parts,
        .offered = offered,
        .settings = settings,
        .end_port = end_port,
    };
    app.tick.node.message.reply_port = tick_port;
    app.tick.node.message.length = @sizeOf(timer.TimeRequest);
    if (sys.OpenDevice(timer.TIMERNAME, timer.UNIT_MICROHZ, &app.tick.node, 0) != 0) {
        _ = text.printf(dl, .MSG_NOMEMORY, .{name});
        return dos.RETURN_FAIL;
    }
    defer sys.CloseDevice(&app.tick.node);
    defer if (app.ticking) {
        _ = sys.AbortIO(&app.tick.node);
        _ = sys.WaitIO(&app.tick.node);
    };
    app.makeMenus(screen);
    defer app.dropMenus();

    // The hot key, where commodities.library is there.
    const cx_lib = sys.OpenLibrary(cx.COMMODITIESNAME, 0);
    defer if (cx_lib) |lib| sys.CloseLibrary(lib);
    if (cx_lib) |lib| {
        const cb: *CxBase = @ptrCast(lib);
        if (frame.Commodity.open(sys, cb, .{
            .name = COMMAND_NAME,
            .title = COMMAND_NAME,
            .descr = text.get(.MSG_CX_DESCR),
            .unique = cx.NBU_UNIQUE | cx.NBU_NOTIFY,
            .flags = cx.COF_SHOW_HIDE,
        })) |commodity| {
            app.commodity = commodity;
        } else |err| {
            // A Recorder runs already: it was told, and shows its window.
            if (err == error.Duplicate) return dos.RETURN_OK;
        }
    }
    defer if (app.commodity) |commodity| commodity.close();
    if (app.commodity) |commodity| {
        if (!app.makeHotkey()) {
            // The one kept is no hot key: the default.
            _ = app.settings.setHotkey(settings_file.default_hotkey);
            _ = app.makeHotkey();
            app.set(ID_HOTKEY, &.{ .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr(settings_file.default_hotkey) }, .{} });
        }
        commodity.activate(true);
    }
    app.sayReady();
    defer app.save();
    defer app.stopAndWait();

    const commodity_signals: u32 = if (app.commodity) |commodity| commodity.signals() else exec.SIGBREAKF_CTRL_C;
    var code_word: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code_word };
    while (true) {
        var window_mask: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_SigMask, object, &window_mask);
        const got = sys.Wait(@as(u32, @intCast(window_mask)) | commodity_signals | end_port.sigMask() | tick_port.sigMask() | exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) return dos.RETURN_OK;
        if (app.commodity) |commodity| {
            if (frame.Commodity.stopped(got)) return dos.RETURN_OK;
            while (commodity.next()) |event| switch (event) {
                .end => return dos.RETURN_OK,
                .input => |in| if (in.id == hotkey_id) app.toggle(),
                .show => app.show(),
                .hide => app.hide(),
                .disabled, .enabled, .list_changed => {},
            };
        }
        if (got & tick_port.sigMask() != 0) {
            if (sys.GetMsg(tick_port) != null) {
                app.ticking = false;
                if (app.rec != null) {
                    app.progress();
                    app.startTick();
                }
            }
        }
        if (got & end_port.sigMask() != 0) {
            while (sys.GetMsg(end_port)) |message| {
                if (message == &app.ended) app.finished();
            }
        }
        while (true) {
            const word = ib.SendMessage(object, @ptrCast(&handle));
            if (word == wc.WMHI_LASTMSG) break;
            switch (word & wc.WMHI_CLASSMASK) {
                wc.WMHI_CLOSEWINDOW => return dos.RETURN_OK,
                wc.WMHI_MENUPICK => {
                    const number: u32 = @truncate(word & wc.WMHI_MENUMASK);
                    if (number != mn.MENUNULL and !app.chosen(number)) return dos.RETURN_OK;
                },
                // A drawer picked in the field's requester.
                wc.WMHI_IDCMPUPDATE => {
                    var updated: usize = 0;
                    _ = ib.GetAttr(wc.WINDOWA_GadgetID, object, &updated);
                    if (updated == ID_DRAWER) app.read();
                },
                wc.WMHI_GADGETUP => switch (word & wc.WMHI_GADGETMASK) {
                    ID_RECORD => app.toggle(),
                    ID_KIND => app.kindPicked(),
                    ID_CODEC => app.codecPicked(),
                    ID_SOUND, ID_MIC, ID_MIC_LEVEL => app.soundChanged(),
                    ID_HOTKEY => app.hotkeyTyped(),
                    else => app.read(),
                },
                else => {},
            }
        }
    }
}

/// Whether the program was started with nothing after its name.
fn noArguments(args: [*]const u8, len: usize) bool {
    for (args[0..len]) |letter| {
        if (letter != ' ' and letter != '\t' and letter != '\n' and letter != '\r' and letter != 0) return false;
    }
    return true;
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);
    var text = Text.open(sys);
    defer text.close();
    const name: [*:0]const u8 = COMMAND_NAME;

    var libraries: [6]?*exec.Library = @splat(null);
    defer for (libraries) |lib| sys.CloseLibrary(lib);
    const wanted = [_][*:0]const u8{ intuition.INTUITIONNAME, graphics.GRAPHICSNAME, utility.UTILITYNAME, rtg.RTGNAME, vc.VIDEOCODECNAME, layers.LAYERSNAME };
    for (wanted, 0..) |library, at| {
        libraries[at] = sys.OpenLibrary(library, 0) orelse {
            _ = text.printf(dl, .MSG_NOLIBRARY, .{ name, library });
            return dos.RETURN_FAIL;
        };
    }
    const checks = [_]struct { at: usize, version: u16, revision: u16 }{
        .{ .at = 3, .version = 1, .revision = rtg_revision },
        .{ .at = 4, .version = 1, .revision = videocodec_revision },
    };
    for (checks) |check| {
        const lib = libraries[check.at].?;
        if (lib.version < check.version or (lib.version == check.version and lib.revision < check.revision)) {
            _ = text.printf(dl, .MSG_OLDLIBRARY, .{ name, wanted[check.at], @as(u64, lib.version), @as(u64, lib.revision), @as(u64, check.version), @as(u64, check.revision) });
            return dos.RETURN_FAIL;
        }
    }
    const libs = Libraries{
        .ib = @ptrCast(libraries[0].?),
        .gb = @ptrCast(libraries[1].?),
        .ub = @ptrCast(libraries[2].?),
        .rb = @ptrCast(libraries[3].?),
        .vcb = @ptrCast(libraries[4].?),
        .lb = @ptrCast(libraries[5].?),
    };
    if (noArguments(args, len)) return windowForm(sys, dl, &text, libs);
    return shellForm(sys, dl, &text, libs);
}
