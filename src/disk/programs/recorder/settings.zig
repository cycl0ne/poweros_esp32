// SPDX-License-Identifier: MIT
//! What the Recorder keeps from one run to the next, the file it is kept
//! in - `ENV:Recorder.prefs` and `ENVARC:Recorder.prefs`, read from ENV:
//! as it starts and written to both as a recording starts and as it
//! ends - and the name a recording's file is given.
//!
//! Recorder.prefs, one line:
//!
//!     WINDOW=40,30,420,380 WHAT=DISPLAY KIND=MP4 CODEC=H264 QUALITY=70 FPS=30 POINTER=YES SOUND=YES FLAT=NO MIC=NO MICLEVEL=100 HOTKEY="ctrl alt r" DRAWER="Work:Recordings"
//!
//! - WINDOW: the window's left, top, width and height.
//! - WHAT: DISPLAY, WINDOW or PART - the whole display, a window picked
//!   by a click, or a part of the display dragged out.
//! - KIND: MP4, MKV (Matroska) or WEBM. CODEC: H264, H265 or AV1.
//! - QUALITY: 1 to 100. FPS: the most pictures a second, 1 to 60.
//! - POINTER: YES to lay the pointer into the pictures.
//! - SOUND: YES to record what the machine plays. FLAT: YES for it as it
//!   is mixed, before the output's volume and equalizer; NO for it as
//!   played, as the listener hears it. MIC: YES to record the
//!   microphone, MICLEVEL loud in percent of as heard, 0 to 400.
//! - HOTKEY: the keys that start and stop a recording, as a commodity
//!   reads them.
//! - DRAWER: where recordings are saved.
//!
//! A word left out keeps the value it has. Nothing here opens or draws:
//! the host tests hold all of it.

const sdk = @import("sdk");
const prefs = sdk.prefs;
const style = prefs.style;
const media = sdk.media;
const vc = sdk.videocodec;
const ac = sdk.audiocodec;
const utility = sdk.utility;
const UtilityBase = sdk.interface.utility.UtilityBase;

pub const ENV_FILE = "ENV:Recorder.prefs";
pub const ENVARC_FILE = "ENVARC:Recorder.prefs";

/// What is recorded.
pub const What = enum(u8) {
    /// The whole display the front screen is on.
    display,
    /// A window, from its own buffer: whole where others cover it.
    window,
    /// A part of the display, a box dragged out on it.
    part,
};
pub const what_names = [3][]const u8{ "DISPLAY", "WINDOW", "PART" };

/// The kind of file a recording is written as.
pub const Kind = enum(u8) {
    mp4,
    mkv,
    webm,

    /// media.library's name for it.
    pub fn media_kind(kind: Kind) u32 {
        return switch (kind) {
            .mp4 => media.MEDIA_MP4,
            .mkv => media.MEDIA_MKV,
            .webm => media.MEDIA_WEBM,
        };
    }

    /// The end of a file's name of the kind, its dot included.
    pub fn extension(kind: Kind) [:0]const u8 {
        return switch (kind) {
            .mp4 => ".mp4",
            .mkv => ".mkv",
            .webm => ".webm",
        };
    }

    /// The sound's codec in such a file: AAC, or Opus in a WebM, which
    /// takes no other.
    pub fn soundCodec(kind: Kind) u32 {
        return if (kind == .webm) ac.ACODEC_OPUS else ac.ACODEC_AAC;
    }
};
pub const kind_names = [3][]const u8{ "MP4", "MKV", "WEBM" };

/// The pictures' codec.
pub const Codec = enum(u8) {
    h264,
    h265,
    av1,

    /// videocodec.library's number for it.
    pub fn number(codec: Codec) u32 {
        return switch (codec) {
            .h264 => vc.VCODEC_H264,
            .h265 => vc.VCODEC_H265,
            .av1 => vc.VCODEC_AV1,
        };
    }

    /// As it is shown.
    pub fn label(codec: Codec) [*:0]const u8 {
        return switch (codec) {
            .h264 => "H.264",
            .h265 => "H.265",
            .av1 => "AV1",
        };
    }
};
pub const codec_names = [3][]const u8{ "H264", "H265", "AV1" };

/// The film's kind a file's name says by its end - `.mkv`, `.webm`,
/// `.mp4` - or null for any other.
pub fn kindOfName(name: []const u8) ?Kind {
    for ([_]Kind{ .mp4, .mkv, .webm }) |kind| {
        const ending = kind.extension();
        if (name.len > ending.len and sameLetters(name[name.len - ending.len ..], ending)) return kind;
    }
    return null;
}

/// Whether two texts are the same, whatever the case of their letters.
fn sameLetters(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |one, other| {
        if (style.upper(one) != style.upper(other)) return false;
    }
    return true;
}

/// The least and most of the numbers.
pub const quality_least = 1;
pub const quality_most = 100;
pub const fps_least = 1;
pub const fps_most = 60;
pub const mic_level_most = 400;
/// The longest DRAWER and HOTKEY kept, their NUL aside.
pub const drawer_max = sdk.dos.path_max;
pub const hotkey_max = 63;
/// What `write` needs at most.
pub const line_max = 256 + drawer_max + hotkey_max;

/// A window's place and size.
pub const Box = struct {
    left: i32,
    top: i32,
    width: i32,
    height: i32,
};

pub const Settings = struct {
    /// The window as it was left; null before one was kept.
    box: ?Box = null,
    what: What = .display,
    kind: Kind = .mp4,
    codec: Codec = .h264,
    quality: u32 = 70,
    fps: u32 = 30,
    pointer: bool = true,
    sound: bool = true,
    /// What the machine plays as it is mixed, before the output's volume
    /// and equalizer, rather than as played.
    flat: bool = false,
    mic: bool = false,
    mic_level: u32 = 100,
    /// NUL-terminated; empty for the default.
    hotkey: [hotkey_max + 1]u8 = defaultHotkey(),
    /// NUL-terminated; empty for none chosen yet.
    drawer: [drawer_max + 1]u8 = @splat(0),

    /// The drawer recordings go into, or null for none chosen.
    pub fn drawerName(settings: *const Settings) ?[:0]const u8 {
        return named(&settings.drawer);
    }

    /// The hot key, or null for none.
    pub fn hotkeyText(settings: *const Settings) ?[:0]const u8 {
        return named(&settings.hotkey);
    }

    /// The drawer kept; false when the name is too long to keep, which
    /// leaves the one kept before.
    pub fn setDrawer(settings: *Settings, name: []const u8) bool {
        return setText(&settings.drawer, name);
    }

    /// The hot key kept; false when it is too long.
    pub fn setHotkey(settings: *Settings, keys: []const u8) bool {
        return setText(&settings.hotkey, keys);
    }
};

pub const default_hotkey = "ctrl alt r";

fn defaultHotkey() [hotkey_max + 1]u8 {
    var made: [hotkey_max + 1]u8 = @splat(0);
    @memcpy(made[0..default_hotkey.len], default_hotkey);
    return made;
}

fn named(text: []const u8) ?[:0]const u8 {
    var len: usize = 0;
    while (text[len] != 0) len += 1;
    if (len == 0) return null;
    return text[0..len :0];
}

fn setText(into: []u8, text: []const u8) bool {
    if (text.len + 1 > into.len) return false;
    @memset(into, 0);
    @memcpy(into[0..text.len], text);
    return true;
}

fn indexOf(names: []const []const u8, text: []const u8) ?usize {
    for (names, 0..) |name, i| if (style.same(text, name)) return i;
    return null;
}

/// The line read into `settings`, which keeps what it leaves out: null
/// when it is taken, else what is wrong with the first word that is not,
/// which leaves the words after it unread.
pub fn parse(ub: *UtilityBase, text: []const u8, settings: *Settings) ?[*:0]const u8 {
    var pairs = prefs.Pairs.init(ub, text);
    while (pairs.next() catch return prefs.Pairs.quote_not_closed) |pair| {
        const word = pair.key;
        const value = pair.value;
        if (style.same(word, "WINDOW")) {
            const box = sdk.icon.file.numbers(4, value) orelse return "WINDOW is left,top,width,height";
            if (box[0] < 0 or box[1] < 0 or box[2] <= 0 or box[3] <= 0) return "WINDOW is left,top,width,height";
            settings.box = .{ .left = box[0], .top = box[1], .width = box[2], .height = box[3] };
        } else if (style.same(word, "WHAT")) {
            settings.what = @enumFromInt(indexOf(&what_names, value) orelse return "WHAT is DISPLAY, WINDOW or PART");
        } else if (style.same(word, "KIND")) {
            settings.kind = @enumFromInt(indexOf(&kind_names, value) orelse return "KIND is MP4, MKV or WEBM");
        } else if (style.same(word, "CODEC")) {
            settings.codec = @enumFromInt(indexOf(&codec_names, value) orelse return "CODEC is H264, H265 or AV1");
        } else if (style.same(word, "QUALITY")) {
            const quality = style.decimal(value) orelse return "QUALITY is 1 to 100";
            if (quality < quality_least or quality > quality_most) return "QUALITY is 1 to 100";
            settings.quality = quality;
        } else if (style.same(word, "FPS")) {
            const fps = style.decimal(value) orelse return "FPS is 1 to 60";
            if (fps < fps_least or fps > fps_most) return "FPS is 1 to 60";
            settings.fps = fps;
        } else if (style.same(word, "POINTER")) {
            settings.pointer = prefs.yesOrNo(value) orelse return "POINTER is YES or NO";
        } else if (style.same(word, "SOUND")) {
            settings.sound = prefs.yesOrNo(value) orelse return "SOUND is YES or NO";
        } else if (style.same(word, "FLAT")) {
            settings.flat = prefs.yesOrNo(value) orelse return "FLAT is YES or NO";
        } else if (style.same(word, "MIC")) {
            settings.mic = prefs.yesOrNo(value) orelse return "MIC is YES or NO";
        } else if (style.same(word, "MICLEVEL")) {
            const level = style.decimal(value) orelse return "MICLEVEL is a percentage, 0 to 400";
            if (level > mic_level_most) return "MICLEVEL is a percentage, 0 to 400";
            settings.mic_level = level;
        } else if (style.same(word, "HOTKEY")) {
            if (!settings.setHotkey(value)) return "HOTKEY is too long";
        } else if (style.same(word, "DRAWER")) {
            if (!settings.setDrawer(value)) return "DRAWER's name is too long";
        } else {
            return "a word that is not WINDOW, WHAT, KIND, CODEC, QUALITY, FPS, POINTER, SOUND, FLAT, MIC, MICLEVEL, HOTKEY or DRAWER";
        }
    }
    return null;
}

/// Text put into `into` from `at`; where it ends.
fn put(into: []u8, at: usize, text: []const u8) usize {
    @memcpy(into[at..][0..text.len], text);
    return at + text.len;
}

fn putNumber(into: []u8, at: usize, value: i32) usize {
    return at + prefs.number(@intCast(@max(value, 0)), into[at..]);
}

fn hasQuote(text: []const u8) bool {
    for (text) |letter| if (letter == '"') return true;
    return false;
}

/// `settings` written as the line into `into` (`line_max` bytes will do):
/// how many bytes, no newline. A drawer or a hot key with a double quote
/// in it is left out, since the form has no way to write it.
pub fn write(settings: *const Settings, into: []u8) usize {
    var at: usize = 0;
    if (settings.box) |box| {
        at = put(into, at, "WINDOW=");
        at = putNumber(into, at, box.left);
        at = put(into, at, ",");
        at = putNumber(into, at, box.top);
        at = put(into, at, ",");
        at = putNumber(into, at, box.width);
        at = put(into, at, ",");
        at = putNumber(into, at, box.height);
        at = put(into, at, " ");
    }
    at = put(into, at, "WHAT=");
    at = put(into, at, what_names[@intFromEnum(settings.what)]);
    at = put(into, at, " KIND=");
    at = put(into, at, kind_names[@intFromEnum(settings.kind)]);
    at = put(into, at, " CODEC=");
    at = put(into, at, codec_names[@intFromEnum(settings.codec)]);
    at = put(into, at, " QUALITY=");
    at = putNumber(into, at, @intCast(@min(@max(settings.quality, quality_least), quality_most)));
    at = put(into, at, " FPS=");
    at = putNumber(into, at, @intCast(@min(@max(settings.fps, fps_least), fps_most)));
    at = put(into, at, " POINTER=");
    at = put(into, at, prefs.yes_no[@intFromBool(settings.pointer)]);
    at = put(into, at, " SOUND=");
    at = put(into, at, prefs.yes_no[@intFromBool(settings.sound)]);
    at = put(into, at, " FLAT=");
    at = put(into, at, prefs.yes_no[@intFromBool(settings.flat)]);
    at = put(into, at, " MIC=");
    at = put(into, at, prefs.yes_no[@intFromBool(settings.mic)]);
    at = put(into, at, " MICLEVEL=");
    at = putNumber(into, at, @intCast(@min(settings.mic_level, mic_level_most)));
    if (settings.hotkeyText()) |keys| {
        if (!hasQuote(keys)) {
            at = put(into, at, " HOTKEY=\"");
            at = put(into, at, keys);
            at = put(into, at, "\"");
        }
    }
    if (settings.drawerName()) |drawer| {
        if (!hasQuote(drawer)) {
            at = put(into, at, " DRAWER=\"");
            at = put(into, at, drawer);
            at = put(into, at, "\"");
        }
    }
    return at;
}

/// Recorder.prefs' explanation, every line a comment.
pub const header =
    \\# ENVARC:Recorder.prefs - how the Recorder was left, which it opens
    \\# with: written as a recording starts and as the Recorder ends. One
    \\# line:
    \\#
    \\# WINDOW    its window's left, top, width and height.
    \\# WHAT      DISPLAY, WINDOW or PART: the whole display, a window
    \\#           picked with a click, or a part of the display dragged out.
    \\# KIND      MP4, MKV or WEBM. CODEC  H264, H265 or AV1.
    \\# QUALITY   1 to 100. FPS  the most pictures a second, 1 to 60.
    \\# POINTER   YES or NO: the pointer in the pictures.
    \\# SOUND     YES or NO: what the machine plays. FLAT  YES: as it is
    \\#           mixed, before the volume and the equalizer; NO: as played.
    \\# MIC       YES or NO: the microphone; MICLEVEL how loud, in percent.
    \\# HOTKEY    the keys that start and stop a recording.
    \\# DRAWER    where recordings are saved.
    \\
;

// --- a recording's name -------------------------------------------------------------

/// The longest name `fileName` makes, its NUL aside: the word, the date
/// and time, the kind's end.
pub const file_name_max = 96;

/// `word` - "Recording", as the language says it - then the date and the
/// time `clock` says, then the kind's end: "Recording 2026-12-12
/// 14.03.25.mp4". The time's parts are parted by dots, which every file
/// system takes in a name. Into `into`; the name, cut to fit with its
/// end kept.
pub fn fileName(into: *[file_name_max + 1]u8, word: []const u8, clock: utility.ClockData, kind: Kind) [:0]const u8 {
    var stamp: [20]u8 = undefined;
    var at: usize = 0;
    at = digits(&stamp, at, clock.year, 4);
    stamp[at] = '-';
    at = digits(&stamp, at + 1, clock.month, 2);
    stamp[at] = '-';
    at = digits(&stamp, at + 1, clock.mday, 2);
    stamp[at] = ' ';
    at = digits(&stamp, at + 1, clock.hour, 2);
    stamp[at] = '.';
    at = digits(&stamp, at + 1, clock.min, 2);
    stamp[at] = '.';
    at = digits(&stamp, at + 1, clock.sec, 2);
    const ending = kind.extension();
    const room = file_name_max - at - ending.len - 1;
    const kept = @min(word.len, room);
    var length: usize = 0;
    @memcpy(into[0..kept], word[0..kept]);
    length = kept;
    into[length] = ' ';
    length += 1;
    @memcpy(into[length..][0..at], stamp[0..at]);
    length += at;
    @memcpy(into[length..][0..ending.len], ending);
    length += ending.len;
    into[length] = 0;
    return into[0..length :0];
}

/// `value` as `count` decimal digits, leading zeros, into `into` at `at`;
/// where it ends.
fn digits(into: []u8, at: usize, value: u32, count: usize) usize {
    var left = value;
    var place = count;
    while (place > 0) {
        place -= 1;
        into[at + place] = '0' + @as(u8, @intCast(left % 10));
        left /= 10;
    }
    return at + count;
}
