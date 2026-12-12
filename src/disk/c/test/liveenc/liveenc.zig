// SPDX-License-Identifier: MIT
//! LiveEnc: a desktop drawn by the program, recorded as a screen recorder
//! records one - a picture only when something changed, each at its own
//! time - into a film by videocodec.library's writer, which says what it
//! made and how long each picture took. Built against the SDK only.
//!
//!   LiveEnc TO/A,WIDTH/K/N,HEIGHT/K/N,SECONDS/K/N,FPS/K/N,RATE/K/N,QUALITY/K/N,KEY/K/N,CODEC/K,CONVERT/S
//!
//! The desktop is WIDTH x HEIGHT (1280 x 720 without), of four bytes a
//! pixel as a screen's (`bgra32`), and lasts SECONDS (20 without): a
//! window dragged across it for the first quarter, a picture each of FPS
//! a second (30 without); nothing for a tenth - no picture at all; a
//! line typed into the window for a quarter, a letter every half second;
//! then a page scrolled, a picture each FPS again, to the end. Each
//! picture is handed to the writer with the time it was "taken" at, as
//! `VCA_FrameTimes` asks, so the film shows the still stretches as long
//! as they were.
//!
//! RATE is the average bit rate in kbit/s, QUALITY a quality from 1 to
//! 100 instead; 1000 kbit/s without either. KEY is the most pictures'
//! time between key pictures, the encoder's choice without. CODEC is
//! H264 (the default), H265 or AV1; TO's name says the file's kind:
//! .mkv a Matroska file, any other an MP4. The writer is told the
//! pictures' format (`VCA_PictureFormat`), so an encoder that converts
//! them itself - the AMD chip's - takes them as they are; CONVERT leaves
//! that out, and the processor converts every picture.
//!
//! As it goes it says each second of the film's bits; at the end the
//! pictures, the key pictures, the bytes and the bit rate, the pictures
//! the encoder took as they were, the milliseconds a picture took in the
//! writer - the conversion and the encoding, the drawing not - and which
//! module encoded them. Ctrl-C stops it, and the film written so far is
//! finished.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const media = sdk.media;
const rtg = sdk.rtg;
const vc = sdk.videocodec;
const timer = sdk.devices.timer;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const VideoCodecBase = sdk.interface.videocodec.VideoCodecBase;
const TimerBase = timer.TimerBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "LiveEnc";
const VERSION_STRING = "\x00$VER: LiveEnc 1.0 (12.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "TO/A,WIDTH/K/N,HEIGHT/K/N,SECONDS/K/N,FPS/K/N,RATE/K/N,QUALITY/K/N,KEY/K/N,CODEC/K,CONVERT/S";
const arg_to = 0;
const arg_width = 1;
const arg_height = 2;
const arg_seconds = 3;
const arg_fps = 4;
const arg_rate = 5;
const arg_quality = 6;
const arg_key = 7;
const arg_codec = 8;
const arg_convert = 9;
const arg_count = 10;

/// videocodec.library's revision that takes pictures at times of their
/// own and their format.
const live_revision = 21;

/// The window dragged and typed into, and the letters typed.
const window_width = 320;
const window_height = 200;
const letter_width = 8;
const letter_height = 14;
/// The rows a page scrolls by at each picture.
const scroll_step = 4;

fn now(tb: *TimerBase) u64 {
    var ev: timer.EClockVal = .{};
    const rate = tb.ReadEClock(&ev);
    return ev.toTicks() * 1_000_000 / rate;
}

fn stopped(sys: *ExecBase) bool {
    return sys.SetSignal(0, exec.SIGBREAKF_CTRL_C) & exec.SIGBREAKF_CTRL_C != 0;
}

fn lower(letter: u8) u8 {
    return if (letter >= 'A' and letter <= 'Z') letter + 32 else letter;
}

/// Whether `text` is `word`, big or small letters alike.
fn sameWord(text: []const u8, word: []const u8) bool {
    if (text.len != word.len) return false;
    for (text, word) |mine, theirs| {
        if (lower(mine) != lower(theirs)) return false;
    }
    return true;
}

fn span(text: [*:0]const u8) []const u8 {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return text[0..length];
}

/// The codec CODEC names - H.264 without it; VCODEC_UNKNOWN for one that
/// is none.
fn codecOf(codec: ?[*:0]const u8) u32 {
    const word = span(codec orelse return vc.VCODEC_H264);
    if (sameWord(word, "h264") or sameWord(word, "avc")) return vc.VCODEC_H264;
    if (sameWord(word, "h265") or sameWord(word, "hevc")) return vc.VCODEC_H265;
    if (sameWord(word, "av1")) return vc.VCODEC_AV1;
    return vc.VCODEC_UNKNOWN;
}

/// A number ReadArgs read, or `otherwise`.
fn number(argv: []const usize, at: usize, otherwise: u32) u32 {
    if (argv[at] == 0) return otherwise;
    return @bitCast(@as(*const i32, @ptrFromInt(argv[at])).*);
}

/// The desktop: the picture recorded, and the background it is drawn on,
/// four bytes a pixel each.
const Desktop = struct {
    pixels: [*]u8,
    background: [*]u8,
    width: u32,
    height: u32,
    /// Where the window stands, and the letters typed into it.
    window_x: u32 = 0,
    window_y: u32 = 0,
    typed: u32 = 0,
    /// The page's rows scrolled so far.
    scrolled: u32 = 0,

    fn pitch(desktop: *const Desktop) usize {
        return @as(usize, desktop.width) * 4;
    }

    fn put(into: [*]u8, at: usize, blue: u8, green: u8, red: u8) void {
        into[at] = blue;
        into[at + 1] = green;
        into[at + 2] = red;
        into[at + 3] = 255;
    }

    /// The background painted: a soft slope with a faint pattern, a bar
    /// along the bottom; the picture made of it.
    fn paint(desktop: *Desktop) void {
        const bar = desktop.height -| 32;
        for (0..desktop.height) |row| {
            for (0..desktop.width) |column| {
                const at = row * desktop.pitch() + column * 4;
                if (row >= bar) {
                    put(desktop.background, at, 60, 50, 45);
                    continue;
                }
                const slope: u32 = @intCast((row * 96) / desktop.height + (column * 32) / desktop.width);
                const pattern: u32 = if ((row / 16 + column / 16) % 2 == 0) 6 else 0;
                put(desktop.background, at, @intCast(120 + slope / 2), @intCast(70 + slope / 3 + pattern), @intCast(40 + pattern));
            }
        }
        @memcpy(desktop.pixels[0 .. desktop.pitch() * desktop.height], desktop.background[0 .. desktop.pitch() * desktop.height]);
    }

    /// The window's box, cut to the desktop.
    fn windowRows(desktop: *const Desktop) u32 {
        return @min(window_height, desktop.height - desktop.window_y);
    }
    fn windowColumns(desktop: *const Desktop) u32 {
        return @min(window_width, desktop.width - desktop.window_x);
    }

    /// The background put back where the window stood.
    fn hideWindow(desktop: *Desktop) void {
        for (0..desktop.windowRows()) |row| {
            const at = (desktop.window_y + row) * desktop.pitch() + @as(usize, desktop.window_x) * 4;
            const bytes = @as(usize, desktop.windowColumns()) * 4;
            @memcpy(desktop.pixels[at..][0..bytes], desktop.background[at..][0..bytes]);
        }
    }

    /// The window drawn where it stands: a title bar, a white page, the
    /// letters typed and, past `scrolled`, lines of a page.
    fn showWindow(desktop: *Desktop) void {
        for (0..desktop.windowRows()) |row| {
            for (0..desktop.windowColumns()) |column| {
                const at = (desktop.window_y + row) * desktop.pitch() + (desktop.window_x + column) * 4;
                if (row < 20) {
                    put(desktop.pixels, at, 160, 90, 40);
                } else if (row == 20 or column == 0 or column + 1 == window_width or row + 1 == window_height) {
                    put(desktop.pixels, at, 80, 80, 80);
                } else {
                    put(desktop.pixels, at, 250, 250, 250);
                }
            }
        }
        var letter: u32 = 0;
        while (letter < desktop.typed) : (letter += 1) desktop.drawLetter(letter);
    }

    /// Letter `index` typed, a block of strokes in its place on the
    /// window's lines.
    fn drawLetter(desktop: *Desktop, index: u32) void {
        const per_line = (window_width - 16) / letter_width;
        const line = index / per_line;
        const left = desktop.window_x + 8 + (index % per_line) * letter_width;
        const top = desktop.window_y + 28 + line * (letter_height + 2);
        if (top + letter_height >= desktop.window_y + desktop.windowRows() or left + letter_width >= desktop.width) return;
        for (0..letter_height) |row| {
            for (0..letter_width - 2) |column| {
                // Strokes that differ from letter to letter.
                const lit = ((index * 7 + row * 3 + column * 5) % 7) < 3;
                if (!lit) continue;
                const at = (top + row) * desktop.pitch() + (left + column) * 4;
                put(desktop.pixels, at, 30, 30, 30);
            }
        }
    }

    /// The window moved to its place at `step` of `steps`: across and
    /// down the desktop.
    fn drag(desktop: *Desktop, step: u32, steps: u32) void {
        desktop.hideWindow();
        const room_x = desktop.width -| window_width;
        const room_y = (desktop.height -| 32) -| window_height;
        desktop.window_x = @intCast(@as(u64, room_x) * step / @max(steps, 1));
        desktop.window_y = @intCast(@as(u64, room_y) * step / @max(steps, 1) / 2 + room_y / 4);
        desktop.showWindow();
    }

    /// One more letter typed.
    fn type1(desktop: *Desktop) void {
        desktop.drawLetter(desktop.typed);
        desktop.typed += 1;
    }

    /// The page below the window - the desktop's lower half, left of the
    /// bar - scrolled up by a step, a new line of text at its bottom.
    fn scroll(desktop: *Desktop) void {
        const top = desktop.height / 2;
        const bottom = desktop.height -| 32;
        if (bottom <= top + scroll_step) return;
        const pitch_bytes = desktop.pitch();
        var row = top;
        while (row + scroll_step < bottom) : (row += 1) {
            const into = row * pitch_bytes;
            const from = (row + scroll_step) * pitch_bytes;
            @memcpy(desktop.pixels[into..][0..pitch_bytes], desktop.pixels[from..][0..pitch_bytes]);
        }
        // The new rows: a page's paper, with text on most lines.
        while (row < bottom) : (row += 1) {
            const line = desktop.scrolled + row;
            for (0..desktop.width) |column| {
                const at = row * pitch_bytes + column * 4;
                const in_text = line % 18 < 12 and column % 640 > 40 and column % 640 < 600 - (line / 18 % 5) * 60;
                const stroke = in_text and ((column * 5 + line * 3) % 9) < 4;
                const shade: u8 = if (stroke) 40 else 235;
                put(desktop.pixels, at, shade, shade, shade);
            }
        }
        desktop.scrolled += scroll_step;
    }
};

/// What the arguments ask for.
const Settings = struct {
    width: u32,
    height: u32,
    seconds: u32,
    fps: u32,
    rate: ?u32,
    quality: ?u32,
    key: ?u32,
    codec: u32,
    kind: u32,
    convert: bool,
};

/// The bits a second of the film took so far, said once it is over.
const Seconds = struct {
    second: u32 = 0,
    bytes_before: u64 = 0,

    /// Every second before `second` that is over said.
    fn upTo(seconds: *Seconds, dl: *DosBase, vcb: *VideoCodecBase, writer: *vc.VideoWriter, second: u32) void {
        if (second <= seconds.second) return;
        var info: vc.VideoWriterInfo = .{};
        vcb.GetVideoWriterInfo(writer, &info);
        const bits = (info.bytes - seconds.bytes_before) * 8;
        _ = Printf(dl, "second %u: %lu kbit\n", .{ seconds.second, bits / 1000 });
        seconds.bytes_before = info.bytes;
        seconds.second += 1;
        // The seconds without a picture: nothing written in them.
        while (seconds.second < second) : (seconds.second += 1) _ = Printf(dl, "second %u: 0 kbit\n", .{seconds.second});
    }
};

fn record(sys: *ExecBase, dl: *DosBase, vcb: *VideoCodecBase, tb: *TimerBase, to: [*:0]const u8, settings: Settings) i32 {
    const pitch = @as(usize, settings.width) * 4;
    const bytes = pitch * settings.height;
    const pixels: [*]u8 = @ptrCast(sys.AllocVec(bytes, exec.MEMF_ANY) orelse {
        _ = Printf(dl, "No memory for a desktop of %u x %u\n", .{ settings.width, settings.height });
        return dos.RETURN_FAIL;
    });
    defer sys.FreeVec(pixels);
    const background: [*]u8 = @ptrCast(sys.AllocVec(bytes, exec.MEMF_ANY) orelse {
        _ = Printf(dl, "No memory for a desktop of %u x %u\n", .{ settings.width, settings.height });
        return dos.RETURN_FAIL;
    });
    defer sys.FreeVec(background);
    var desktop: Desktop = .{ .pixels = pixels, .background = background, .width = settings.width, .height = settings.height };
    desktop.paint();
    const surface: rtg.Surface = .{ .pixels = pixels, .width = settings.width, .height = settings.height, .pitch = @intCast(pitch), .size_bytes = bytes, .format = .bgra32 };

    // A film of the desktop's size made even.
    const film_width = (settings.width + 1) & ~@as(u32, 1);
    const film_height = (settings.height + 1) & ~@as(u32, 1);
    var tags: [14]TagItem = @splat(.{});
    var count: usize = 0;
    const add = struct {
        fn add(list: []TagItem, at: *usize, tag: u32, data: usize) void {
            list[at.*] = .{ .tag = tag, .data = data };
            at.* += 1;
        }
    }.add;
    add(&tags, &count, vc.VCA_Name, @intFromPtr(to));
    add(&tags, &count, media.MDA_Kind, settings.kind);
    add(&tags, &count, vc.VCA_Width, film_width);
    add(&tags, &count, vc.VCA_Height, film_height);
    add(&tags, &count, vc.VCA_Codec, settings.codec);
    add(&tags, &count, vc.VCA_RateNum, settings.fps);
    add(&tags, &count, vc.VCA_FrameTimes, 1);
    if (settings.quality) |quality| {
        add(&tags, &count, vc.VCA_Quality, quality);
    } else {
        add(&tags, &count, vc.VCA_BitRate, @as(usize, settings.rate orelse 1000) * 1000);
    }
    if (settings.key) |interval| add(&tags, &count, vc.VCA_KeyInterval, interval);
    if (!settings.convert) add(&tags, &count, vc.VCA_PictureFormat, @intFromEnum(rtg.PixelFormat.bgra32));
    var err: i32 = 0;
    const writer = vcb.OpenVideoWriter(&tags, &err) orelse {
        _ = Printf(dl, "%s: %s\n", .{ to, vcb.VideoErrorText(err) });
        return dos.RETURN_ERROR;
    };
    _ = Printf(dl, "%u x %u, %u seconds, at most %u pictures a second\n", .{ film_width, film_height, settings.seconds, settings.fps });

    // The scenes, in ticks of the rate: dragged, still, typed, scrolled.
    const ticks = settings.seconds * settings.fps;
    const drag_end = ticks / 4;
    const still_end = drag_end + ticks / 10;
    const typed_end = still_end + ticks / 4;
    const half_second = @max(settings.fps / 2, 1);
    var result: i32 = dos.RETURN_OK;
    var pictures: u32 = 0;
    var writing: u64 = 0;
    var slowest: u64 = 0;
    var seconds: Seconds = .{};
    var tick: u32 = 0;
    while (tick < ticks) : (tick += 1) {
        if (stopped(sys)) {
            _ = Printf(dl, "***Break\n", .{});
            result = dos.RETURN_WARN;
            break;
        }
        // What changed at this tick, if anything.
        if (tick < drag_end) {
            desktop.drag(tick, drag_end);
        } else if (tick < still_end) {
            continue;
        } else if (tick < typed_end) {
            if ((tick - still_end) % half_second != 0) continue;
            desktop.type1();
        } else {
            desktop.scroll();
        }
        const time: i64 = @intCast(@as(u64, tick) * 1_000_000 / settings.fps);
        seconds.upTo(dl, vcb, writer, tick / settings.fps);
        const asked = now(tb);
        const wrote = vcb.WriteVideoPicture(writer, &surface, time);
        const took = now(tb) - asked;
        if (wrote != vc.VCERR_OK) {
            _ = Printf(dl, "%s: picture %u: %s\n", .{ to, pictures, vcb.VideoErrorText(wrote) });
            result = dos.RETURN_ERROR;
            break;
        }
        writing += took;
        slowest = @max(slowest, took);
        pictures += 1;
    }
    var done: vc.VideoWriterInfo = .{};
    vcb.GetVideoWriterInfo(writer, &done);
    const closed = vcb.CloseVideoWriter(writer);
    if (closed != vc.VCERR_OK) {
        _ = Printf(dl, "%s: %s\n", .{ to, vcb.VideoErrorText(closed) });
        return dos.RETURN_ERROR;
    }
    // The last second's bits, with what the close wrote.
    const last_bits = (done.bytes - seconds.bytes_before) * 8;
    _ = Printf(dl, "second %u: %lu kbit (and what the end wrote)\n", .{ seconds.second, last_bits / 1000 });
    const film_ms = @max(@as(u64, tick) * 1000 / settings.fps, 1);
    const each = writing / 100 / @max(pictures, 1);
    _ = Printf(dl, "%u pictures, %u key; %lu bytes, %lu kbit/s over %lu ms\n", .{ pictures, done.keys, done.bytes, done.bytes * 8 / film_ms, film_ms });
    _ = Printf(dl, "%u taken by the encoder as they were, %u converted\n", .{ done.unconverted, pictures - done.unconverted });
    _ = Printf(dl, "%lu.%lu ms a picture in the writer, the slowest %lu ms\n", .{ each / 10, each % 10, slowest / 1000 });
    const module: [*:0]const u8 = @ptrCast(&done.name);
    _ = Printf(dl, "by %s %u.%u, profile %u, level %s\n", .{ module, done.version, done.revision, done.profile, vcb.VideoLevelName(done.codec, done.level) });
    return result;
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [arg_count]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const to: [*:0]const u8 = @ptrFromInt(argv[arg_to]);
    const named = span(to);
    const mkv = named.len > 4 and sameWord(named[named.len - 4 ..], ".mkv");
    const codec_named: ?[*:0]const u8 = if (argv[arg_codec] != 0) @ptrFromInt(argv[arg_codec]) else null;
    const settings: Settings = .{
        .width = number(&argv, arg_width, 1280),
        .height = number(&argv, arg_height, 720),
        .seconds = number(&argv, arg_seconds, 20),
        .fps = number(&argv, arg_fps, 30),
        .rate = if (argv[arg_rate] != 0) number(&argv, arg_rate, 0) else null,
        .quality = if (argv[arg_quality] != 0) number(&argv, arg_quality, 0) else null,
        .key = if (argv[arg_key] != 0) number(&argv, arg_key, 0) else null,
        .codec = codecOf(codec_named),
        .kind = if (mkv) media.MEDIA_MKV else media.MEDIA_MP4,
        .convert = argv[arg_convert] != 0,
    };
    if (settings.width < window_width or settings.height < window_height + 64 or settings.width > 8192 or settings.height > 8192) {
        _ = Printf(dl, "WIDTH is %u to 8192, HEIGHT %u to 8192\n", .{ @as(u32, window_width), @as(u32, window_height + 64) });
        return dos.RETURN_ERROR;
    }
    if (settings.seconds == 0 or settings.fps == 0 or settings.fps > 240) {
        _ = Printf(dl, "SECONDS is at least 1, FPS 1 to 240\n", .{});
        return dos.RETURN_ERROR;
    }
    if (settings.codec == vc.VCODEC_UNKNOWN) {
        _ = Printf(dl, "CODEC is H264, H265 or AV1\n", .{});
        return dos.RETURN_ERROR;
    }

    const codec_lib = sys.OpenLibrary(vc.VIDEOCODECNAME, 1) orelse {
        _ = Printf(dl, "No %s\n", .{vc.VIDEOCODECNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(codec_lib);
    if (codec_lib.revision < live_revision) {
        _ = Printf(dl, "%s 1.%u does not record; 1.%u does\n", .{ vc.VIDEOCODECNAME, @as(u32, codec_lib.revision), @as(u32, live_revision) });
        return dos.RETURN_FAIL;
    }

    var timer_req: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &timer_req.node, 0) != 0) return dos.RETURN_FAIL;
    defer sys.CloseDevice(&timer_req.node);
    const tb: *TimerBase = @ptrCast(timer_req.node.device.?);
    return record(sys, dl, @ptrCast(codec_lib), tb, to, settings);
}
