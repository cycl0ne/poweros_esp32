// SPDX-License-Identifier: MIT
//! SVG's text, as far as it is read out of the file (since 1.3): what a
//! family's name stands for, the white space of the characters, and the
//! characters themselves out of UTF-8. The font's properties -
//! `font-family`, `font-size`, `font-weight`, `font-style`,
//! `font-stretch`, `font-variation-settings`, CSS's `font` - are
//! css.library's (since 1.9).
//!
//! **Fonts** (since 1.7). A `font-family` is a list, and the first name
//! in it the disk has a family for is the one (`draw.zig`): CSS's
//! generic families - `serif`, `sans-serif`, `monospace`, `cursive`,
//! `fantasy`, and `system-ui` and the `ui-` ones as the nearest of them,
//! unquoted - as font.prefs names them (diskfont.library's
//! `GenericFamily`), and any family by the name its fonts give
//! themselves or its contents file's (`FindFamily`). Arial, Helvetica,
//! Times New Roman and Courier New, and their stand-ins' names, are the
//! generic family they are where the disk has no family of the name: the
//! disk's sans, serif and mono are drawn to their widths. A name of none
//! of these - a drawing program's own font - is passed over; when the
//! list has nothing the disk has, the text is drawn in the generic
//! family the first such name's words say it looks like - a monospaced
//! font's, a sans-serif's, a serif's - and failing that in a serif, as
//! a text without a `font-family` is.

const std = @import("std");
const sdk = @import("sdk");
const utf8 = sdk.utility.utf8;
const unicode = sdk.utility.unicode;
const values = @import("values.zig");

/// CSS's generic families, by the number diskfont.library's
/// `GenericFamily` takes for each.
pub const Generic = enum(u32) {
    serif = 0,
    sans = 1,
    mono = 2,
    cursive = 3,
    fantasy = 4,
};

const Alias = struct { name: []const u8, generic: Generic };

/// The fonts the disk's generic families are drawn to the widths of,
/// and theirs, lower case: what a family of those names is drawn in
/// where the disk has none of its own by the name.
const stand_ins = [_]Alias{
    .{ .name = "arial", .generic = .sans },
    .{ .name = "arialmt", .generic = .sans },
    .{ .name = "helvetica", .generic = .sans },
    .{ .name = "helvetica neue", .generic = .sans },
    .{ .name = "arimo", .generic = .sans },
    .{ .name = "times", .generic = .serif },
    .{ .name = "times new roman", .generic = .serif },
    .{ .name = "timesnewromanpsmt", .generic = .serif },
    .{ .name = "tinos", .generic = .serif },
    .{ .name = "courier", .generic = .mono },
    .{ .name = "courier new", .generic = .mono },
    .{ .name = "couriernewpsmt", .generic = .mono },
    .{ .name = "cousine", .generic = .mono },
};

/// The generic family a name stands in for where the disk has no family
/// of it: Arial a sans-serif, Times New Roman a serif, Courier New a
/// fixed-width font; null for another name.
pub fn standInOf(name: []const u8) ?Generic {
    return aliasOf(&stand_ins, name);
}

fn aliasOf(list: []const Alias, name_in: []const u8) ?Generic {
    const name = unquote(name_in);
    var lower: [48]u8 = undefined;
    if (name.len > lower.len) return null;
    for (name, 0..) |c, i| lower[i] = std.ascii.toLower(c);
    for (list) |alias| if (std.mem.eql(u8, alias.name, lower[0..name.len])) return alias.generic;
    return null;
}

/// The generic family a font of `name` is, by the words in it; null
/// when none of them says.
pub fn lookOf(name: []const u8) ?Generic {
    for ([_][]const u8{ "mono", "courier", "code", "consol", "menlo", "monaco", "typewriter", "hack", "inconsolata" }) |word| {
        if (std.ascii.indexOfIgnoreCase(name, word) != null) return .mono;
    }
    for ([_][]const u8{ "sans", "grotesk", "gothic" }) |word| {
        if (std.ascii.indexOfIgnoreCase(name, word) != null) return .sans;
    }
    for ([_][]const u8{ "serif", "times", "roman", "georgia", "garamond", "minion", "cambria", "book", "baskerville", "palatino" }) |word| {
        if (std.ascii.indexOfIgnoreCase(name, word) != null) return .serif;
    }
    return null;
}

fn unquote(text: []const u8) []const u8 {
    var t = values.trim(text);
    if (t.len >= 2 and (t[0] == '"' or t[0] == '\'') and t[t.len - 1] == t[0]) t = values.trim(t[1 .. t.len - 1]);
    return t;
}

/// Whether a font's name says it is bold, or italic: Illustrator names a
/// face by its PostScript name, "Arial-BoldMT", and says no weight.
pub fn nameSaysBold(name: []const u8) bool {
    return std.ascii.indexOfIgnoreCase(name, "bold") != null or std.ascii.indexOfIgnoreCase(name, "black") != null or
        std.ascii.indexOfIgnoreCase(name, "heavy") != null;
}

pub fn nameSaysItalic(name: []const u8) bool {
    return std.ascii.indexOfIgnoreCase(name, "italic") != null or std.ascii.indexOfIgnoreCase(name, "oblique") != null;
}

/// The weight from which a font is drawn bold.
pub const bold_weight = 600;

/// The most values of `font-variation-settings` a span sets.
pub const max_variations = 8;

/// A character out of UTF-8 at `at`, `at` moved past it; U+FFFD for
/// bytes that are no UTF-8. Kept in 32 bits, here and where it is kept:
/// the S3's compiler cannot store a 21-bit value made from a byte.
pub fn nextCode(text: []const u8, at: *usize) u32 {
    return utf8.next(text, at);
}

/// A piece of a `text`'s characters - one of its text nodes, or what a
/// `tref` names - in a buffer of them all: its bytes there, how many
/// spans deep in the text it is, whether its white space is kept, and
/// the span it is in, for the caller.
pub const Piece = struct {
    start: u32,
    end: u32,
    depth: u32,
    preserve: bool,
    run: u8 = 0,
};

/// `text` put at `into[at.*..]` with its white space as SVG lays it out:
/// a tab and a line end are spaces, and - its white space not kept -
/// spaces in a row are one. `last` is the byte put before, carried from
/// one call to the next of a piece. False when the buffer is full: what
/// fitted is put, cut where a character starts.
pub fn collapse(into: []u8, at: *u32, text: []const u8, preserve: bool, last: *u8) bool {
    for (text) |byte| {
        const c: u8 = if (byte == '\t' or byte == '\n' or byte == '\r') ' ' else byte;
        if (!preserve and c == ' ' and last.* == ' ') continue;
        if (at.* == into.len) {
            // A character cut short is left out.
            if (c & 0xC0 == 0x80) {
                while (at.* > 0 and into[at.* - 1] & 0xC0 == 0x80) at.* -= 1;
                if (at.* > 0) at.* -= 1;
            }
            return false;
        }
        last.* = c;
        into[at.*] = c;
        at.* += 1;
    }
    return true;
}

/// The spaces where a `text`'s pieces meet, as the browsers take them:
/// none at the start of the first nor at the end of the last, and of
/// two that meet one - the next's when it is a span deeper in, else the
/// first's - a piece whose white space is kept keeping its own. An empty
/// piece passes the one before it on.
pub fn trimPieces(pieces: []Piece, bytes: []const u8) void {
    if (pieces.len == 0) return;
    if (pieces.len == 1) {
        const one = &pieces[0];
        if (one.preserve or one.end == one.start) return;
        const leading = bytes[one.start] == ' ';
        const trailing = bytes[one.end - 1] == ' ';
        if (leading) one.start += 1;
        if (trailing and one.end > one.start) one.end -= 1;
        return;
    }
    var last_full: ?usize = null;
    var index: usize = 0;
    while (index + 1 < pieces.len) : (index += 1) {
        const first = if (pieces[index].start == pieces[index].end) (last_full orelse index) else index;
        const one = &pieces[first];
        const two = &pieces[index + 1];
        const one_starts = firstByte(one, bytes);
        const one_ends = lastByte(one, bytes);
        const two_starts = firstByte(two, bytes);
        const two_ends = lastByte(two, bytes);
        if (pieces[index].depth < two.depth) {
            if (two_starts == ' ' and !two.preserve) two.start += 1;
        } else if (one_ends == ' ' and two_starts == ' ') {
            if (!one.preserve and !two.preserve) {
                one.end -= 1;
            } else if (one.preserve and !two.preserve) {
                two.start += 1;
            }
        }
        const is_first = index == 0;
        const is_last = index + 2 == pieces.len;
        if (is_first and one_starts == ' ' and !one.preserve and one.end > one.start) {
            one.start += 1;
        } else if (is_last and two_ends == ' ' and two.end > two.start and !two.preserve) {
            two.end -= 1;
        }
        if (is_last and one_ends == ' ' and one.end > one.start and two.end == two.start and bytes[one.end - 1] == ' ') one.end -= 1;
        for (bytes[one.start..one.end]) |byte| {
            if (byte != ' ') {
                last_full = first;
                break;
            }
        }
    }
}

fn firstByte(piece: *const Piece, bytes: []const u8) u8 {
    return if (piece.end > piece.start) bytes[piece.start] else 0;
}

fn lastByte(piece: *const Piece, bytes: []const u8) u8 {
    return if (piece.end > piece.start) bytes[piece.end - 1] else 0;
}

/// Whether a character stands upright in a column of vertical text:
/// since 1.14 as Unicode's Vertical_Orientation has it (UAX #50, the
/// SDK's `unicode.verticalOrientation`) - the ideographs, kana, Hangul,
/// the symbols and pictographs it sets upright (U), and those it sets in
/// the font's form for columns else upright (Tu), which stand as they
/// are, the form not asked for. The others, Latin and the brackets and
/// dashes among the ideographs, turn with the line.
pub fn upright(code: u32) bool {
    return switch (unicode.verticalOrientation(@intCast(@min(code, utf8.last + 1)))) {
        .upright, .transformed_upright => true,
        .rotated, .transformed_rotated => false,
    };
}

/// Whether `letter-spacing` sets a character apart: not one of a script
/// whose letters join, or that hang from a line.
pub fn spaceable(code: u32) bool {
    return switch (code) {
        // Arabic, Syriac, N'Ko, Mandaic and Arabic's extensions.
        0x0600...0x08FF => false,
        // Devanagari, Bengali, Gurmukhi.
        0x0900...0x0A7F => false,
        0x1680...0x169F, 0x1800...0x18AF => false,
        0xA800...0xA82F, 0xA840...0xA87F => false,
        0xFB50...0xFDFF, 0xFE70...0xFEFF => false,
        0x10AC0...0x10AFF, 0x10B80...0x10BAF => false,
        0x11180...0x111DF, 0x11480...0x114DF, 0x11600...0x1165F => false,
        else => true,
    };
}

/// Whether `word-spacing` goes after a character: one that separates
/// words.
pub fn separatesWords(code: u32) bool {
    return switch (code) {
        0x20, 0xA0, 0x1361, 0x10100, 0x10101, 0x1039F, 0x1091F => true,
        else => false,
    };
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;

test "family names: the stand-ins, what a name looks like, quotes and case" {
    try testing.expectEqual(@as(?Generic, .sans), standInOf("'Helvetica Neue'"));
    try testing.expectEqual(@as(?Generic, .serif), standInOf("TIMES NEW ROMAN"));
    try testing.expectEqual(@as(?Generic, .mono), standInOf("\"Courier New\""));
    try testing.expectEqual(@as(?Generic, null), standInOf("Noto Sans"));
    try testing.expectEqual(@as(?Generic, null), lookOf("MyriadPro-Regular"));
    try testing.expectEqual(@as(?Generic, .sans), lookOf("Source Sans Pro"));
    try testing.expectEqual(@as(?Generic, .mono), lookOf("Source Code Pro"));
    try testing.expectEqual(@as(?Generic, .mono), lookOf("Hack"));
    try testing.expectEqual(@as(?Generic, .serif), lookOf("Georgia"));
    try testing.expectEqual(@as(?Generic, .sans), lookOf("Noto Sans Serif-ish"));
    try testing.expect(nameSaysBold("Arial-BoldMT"));
    try testing.expect(nameSaysItalic("Helvetica-Oblique"));
}

test "white space: one between words, none at the start or the end, kept when asked, across spans" {
    var bytes: [64]u8 = undefined;
    var at: u32 = 0;
    var last: u8 = 0;
    // <text> Text <tspan> text </tspan> text </text>
    const parts = [_]struct { text: []const u8, depth: u32 }{ .{ .text = " Text\n ", .depth = 0 }, .{ .text = " text\t", .depth = 1 }, .{ .text = "  text ", .depth = 0 } };
    var pieces: [3]Piece = undefined;
    for (parts, &pieces) |part, *piece| {
        const start = at;
        last = 0;
        try testing.expect(collapse(&bytes, &at, part.text, false, &last));
        piece.* = .{ .start = start, .end = at, .depth = part.depth, .preserve = false };
    }
    trimPieces(&pieces, bytes[0..at]);
    try testing.expectEqualStrings("Text ", bytes[pieces[0].start..pieces[0].end]);
    try testing.expectEqualStrings("text", bytes[pieces[1].start..pieces[1].end]);
    try testing.expectEqualStrings(" text", bytes[pieces[2].start..pieces[2].end]);
    // Kept, a tab is a space and nothing is taken off.
    at = 0;
    last = 0;
    try testing.expect(collapse(&bytes, &at, "\ta  b ", true, &last));
    var kept = [_]Piece{.{ .start = 0, .end = at, .depth = 0, .preserve = true }};
    trimPieces(&kept, bytes[0..at]);
    try testing.expectEqualStrings(" a  b ", bytes[kept[0].start..kept[0].end]);
    // A full buffer cuts before a character it cannot hold whole.
    var small: [3]u8 = undefined;
    at = 0;
    last = 0;
    try testing.expect(!collapse(&small, &at, "a\u{e4}\u{e4}", false, &last));
    try testing.expectEqual(@as(u32, 3), at);
    at = 0;
    try testing.expect(!collapse(&small, &at, "ab\u{e4}", false, &last));
    try testing.expectEqual(@as(u32, 2), at);
    // Upright as Unicode's Vertical_Orientation has it (since 1.14): the
    // ideographs and the small kana, not Latin or the brackets; nor the
    // full-width colon or the half-width katakana, and the per mille
    // sign upright, which 1.13's list of blocks had the other way round.
    try testing.expect(upright(0x65E5) and upright(0x3041) and !upright('A') and !upright(0x3008));
    try testing.expect(!upright(0xFF1A) and !upright(0xFF76) and upright(0x2030));
    try testing.expect(!upright(0x110000));
    try testing.expect(!spaceable(0x0628) and spaceable('A'));
    try testing.expect(separatesWords(' ') and !separatesWords('a'));
    var code_at: usize = 0;
    try testing.expectEqual(@as(u32, 'ä'), nextCode("äx", &code_at));
    try testing.expectEqual(@as(u32, 'x'), nextCode("äx", &code_at));
    code_at = 0;
    try testing.expectEqual(@as(u32, 0xFFFD), nextCode("\xC3", &code_at));
}
