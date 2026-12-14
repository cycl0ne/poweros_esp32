// SPDX-License-Identifier: MIT
//! captions.prefs: how the captions and subtitles over a film are shown -
//! one line, `SIZE=150 FONT="Liberation Mono" TEXT=#FFFF00
//! TEXTOPACITY=100 BACKGROUND=#000000 BACKGROUNDOPACITY=50 EDGE=UNIFORM`:
//! the user's own, over what a page's `::cue` rules give a cue, as
//! Chrome's caption settings are (its `CaptionStyle`):
//!
//! - SIZE: the text's size in percent of the size the page's video
//!   gives its cues: 25 to 400.
//! - FONT: a family's name - in double quotes when it has a space in
//!   it.
//! - TEXT: the text's colour, `#RRGGBB`; TEXTOPACITY its opacity in
//!   percent, 0 to 100 (100).
//! - BACKGROUND, BACKGROUNDOPACITY: the colour behind the text's lines,
//!   and its opacity.
//! - WINDOW, WINDOWOPACITY: the colour behind the whole of the cue - the
//!   box its lines are laid out in -, and its opacity.
//! - EDGE: the text's edge - NONE, RAISED, DEPRESSED, UNIFORM or
//!   DROPSHADOW -, each the shadows Chrome 159's settings give it:
//!   `-2px -2px 4px rgba(0, 0, 0, 0.5)` raised, `2px 2px 4px rgba(0, 0,
//!   0, 0.5)` depressed, a pixel of black to each side uniform, `0px 0px
//!   2px rgba(0, 0, 0, 0.5), 2px 2px 2px black` a drop shadow.
//!
//! One left out leaves what the page gives - SIZE=100 and EDGE=NONE
//! too, as Chrome's Medium and None leave the page's size and shadow -,
//! an opacity alone nothing. A file that is not there leaves all of it.
//! `parse` reads the line into `Settings`, `write` writes them as the
//! line, and `header` is the explanation a program that writes the file
//! puts before it. html.library reads ENV:Sys's as it makes a page that
//! plays films (1.66).

const style = @import("style.zig");
const prefs = @import("prefs.zig");
const UtilityBase = @import("../../interface/utility.zig").UtilityBase;

pub const ENV_FILE = "ENV:Sys/captions.prefs";
pub const ENVARC_FILE = "ENVARC:Sys/captions.prefs";

/// The longest FONT, its NUL not counted.
pub const font_len = 63;

/// SIZE's bounds, in percent.
pub const size_min = 25;
pub const size_max = 400;

/// The text's edge: the shadows it is drawn with.
pub const Edge = enum(u8) { none, raised, depressed, uniform, drop_shadow };

/// EDGE's words, by `Edge`.
pub const edge_names = [_][]const u8{ "NONE", "RAISED", "DEPRESSED", "UNIFORM", "DROPSHADOW" };

/// The line's settings; each left out as the page has it.
pub const Settings = struct {
    /// Percent; 0 for the page's own, which SIZE=100 is read as.
    size: u32 = 0,
    /// The family, NUL-terminated; empty for the page's.
    font: [font_len:0]u8 = @splat(0),
    /// `0xRRGGBB`, null for the page's own; and opacity in percent.
    text: ?u32 = null,
    text_opacity: u32 = 100,
    background: ?u32 = null,
    background_opacity: u32 = 100,
    window: ?u32 = null,
    window_opacity: u32 = 100,
    edge: Edge = .none,

    /// The family's name; empty for none.
    pub fn fontName(s: *const Settings) []const u8 {
        var n: usize = 0;
        while (n < font_len and s.font[n] != 0) n += 1;
        return s.font[0..n];
    }
};

/// The line read into `settings`: null when it is taken, else what is
/// wrong with it.
pub fn parse(ub: *UtilityBase, text: []const u8, settings: *Settings) ?[*:0]const u8 {
    var pairs = prefs.Pairs.init(ub, text);
    while (pairs.next() catch return prefs.Pairs.quote_not_closed) |pair| {
        const word = pair.key;
        const value = pair.value;
        if (style.same(word, "SIZE")) {
            const size = within(value, size_min, size_max) orelse return "SIZE is 25 to 400 percent";
            settings.size = if (size == 100) 0 else size;
        } else if (style.same(word, "FONT")) {
            if (value.len > font_len) return "FONT's name is longer than 63 characters";
            settings.font = @splat(0);
            @memcpy(settings.font[0..value.len], value);
        } else if (style.same(word, "TEXT")) {
            settings.text = colour(value) orelse return "TEXT is #RRGGBB";
        } else if (style.same(word, "TEXTOPACITY")) {
            settings.text_opacity = within(value, 0, 100) orelse return "TEXTOPACITY is 0 to 100 percent";
        } else if (style.same(word, "BACKGROUND")) {
            settings.background = colour(value) orelse return "BACKGROUND is #RRGGBB";
        } else if (style.same(word, "BACKGROUNDOPACITY")) {
            settings.background_opacity = within(value, 0, 100) orelse return "BACKGROUNDOPACITY is 0 to 100 percent";
        } else if (style.same(word, "WINDOW")) {
            settings.window = colour(value) orelse return "WINDOW is #RRGGBB";
        } else if (style.same(word, "WINDOWOPACITY")) {
            settings.window_opacity = within(value, 0, 100) orelse return "WINDOWOPACITY is 0 to 100 percent";
        } else if (style.same(word, "EDGE")) {
            settings.edge = for (edge_names, 0..) |name, k| {
                if (style.same(value, name)) break @enumFromInt(k);
            } else return "EDGE is NONE, RAISED, DEPRESSED, UNIFORM or DROPSHADOW";
        } else return "not in the form SIZE=percent FONT=family TEXT=#RRGGBB TEXTOPACITY=percent BACKGROUND=#RRGGBB ... EDGE=NONE";
    }
    return null;
}

/// A number from `low` to `high`, or null.
fn within(value: []const u8, low: u32, high: u32) ?u32 {
    const got = style.decimal(value) orelse return null;
    return if (got < low or got > high) null else got;
}

/// `#RRGGBB` as `0xRRGGBB`, or null.
fn colour(value: []const u8) ?u32 {
    if (value.len != 7) return null;
    const got = style.rgb(value) orelse return null;
    return got & 0xFF_FFFF;
}

/// The longest line `write` writes.
pub const max_line: usize = 256;

/// `settings` written as the line - only what they give -, into `into`
/// (`max_line` bytes will do); how many bytes, no newline.
pub fn write(settings: *const Settings, into: []u8) usize {
    var n: usize = 0;
    if (settings.size != 0) {
        n += put(into[n..], n, "SIZE=");
        n += prefs.number(settings.size, into[n..]);
    }
    const font = settings.fontName();
    if (font.len != 0) {
        n += put(into[n..], n, "FONT=\"");
        // A double quote in the name would end it: left out.
        for (font) |c| {
            if (c == '"') continue;
            into[n] = c;
            n += 1;
        }
        into[n] = '"';
        n += 1;
    }
    const colours = [_]struct { key: []const u8, opacity_key: []const u8, value: ?u32, opacity: u32 }{
        .{ .key = "TEXT=", .opacity_key = "TEXTOPACITY=", .value = settings.text, .opacity = settings.text_opacity },
        .{ .key = "BACKGROUND=", .opacity_key = "BACKGROUNDOPACITY=", .value = settings.background, .opacity = settings.background_opacity },
        .{ .key = "WINDOW=", .opacity_key = "WINDOWOPACITY=", .value = settings.window, .opacity = settings.window_opacity },
    };
    for (colours) |c| {
        const value = c.value orelse continue;
        n += put(into[n..], n, c.key);
        const digits = "0123456789ABCDEF";
        into[n] = '#';
        for (0..6) |k| into[n + 1 + k] = digits[value >> @intCast(20 - 4 * k) & 0xF];
        n += 7;
        n += put(into[n..], n, c.opacity_key);
        n += prefs.number(@min(c.opacity, 100), into[n..]);
    }
    if (settings.edge != .none) {
        n += put(into[n..], n, "EDGE=");
        const name = edge_names[@intFromEnum(settings.edge)];
        @memcpy(into[n..][0..name.len], name);
        n += name.len;
    }
    return n;
}

/// `key` into `into`, after a blank where the line has something; how
/// many bytes.
fn put(into: []u8, at: usize, key: []const u8) usize {
    var n: usize = 0;
    if (at != 0) {
        into[0] = ' ';
        n = 1;
    }
    @memcpy(into[n..][0..key.len], key);
    return n + key.len;
}

pub const header =
    \\# ENVARC:Sys/captions.prefs - how the captions and subtitles over a
    \\# film are shown: the user's own, over what a page gives them, as a
    \\# browser's caption settings are. One line; what it leaves out is as
    \\# the page has it:
    \\#
    \\# SIZE               the text's size in percent of what the page
    \\#                    gives it: 25 to 400.
    \\# FONT               a family's name, in double quotes.
    \\# TEXT               the text's colour, #RRGGBB.
    \\# TEXTOPACITY        its opacity in percent: 0 to 100.
    \\# BACKGROUND         the colour behind the text's lines, #RRGGBB.
    \\# BACKGROUNDOPACITY  its opacity in percent: 0 to 100.
    \\# WINDOW             the colour behind the whole caption, #RRGGBB.
    \\# WINDOWOPACITY      its opacity in percent: 0 to 100.
    \\# EDGE               the text's edge: NONE, RAISED, DEPRESSED,
    \\#                    UNIFORM or DROPSHADOW.
    \\#
    \\
;
