// SPDX-License-Identifier: MIT
//! `text-spacing-trim` in a `text` (since 1.24), as Chrome 159 sets it:
//! Blink's `HanKerning`, which lays an SVG text out as one line of
//! HTML's, the blank half of a fullwidth opening bracket, closing
//! bracket or ideographic comma or full stop dropped - the character
//! drawn in its font's `halt` forms, down a column standing upright in
//! its `vhal` forms, half as wide - where it stands beside another that
//! has one, as html.library 1.66 drops it (its `page/trim.zig`, whose
//! rules these are).
//!
//! **Beside each other** (every value but `space-all`, the dropped
//! character's span's): an opening bracket after an opening or closing
//! bracket, a dot, a character set in the middle of its square - the
//! ideographic space, the middle dots, a colon so set - or a narrow
//! opening bracket; a closing bracket or a dot before a closing bracket,
//! a dot, a middle one or a narrow closing bracket. The spans' edges are
//! passed over; a chunk's are not - a character at a place of its own
//! starts afresh, as Chrome 159 has it (`国）<tspan x="200">。</tspan>`
//! keeps its `）` whole).
//!
//! **At the text's start**, an opening bracket is dropped for
//! `trim-start` alone - the one line's start; one starting a chunk
//! later is not (Chrome 159).
//!
//! The characters are sorted as Blink sorts them for the font that
//! draws them (`FontData`): a dot by where its glyph's ink stands - at
//! the left of its square in a Japanese or simplified Chinese font, a
//! dot; in the middle in a traditional Chinese one, a middle one -, a
//! colon and a semicolon so too, a curly quotation mark as an opening or
//! closing bracket where its glyph is fullwidth, else as a narrow one;
//! each glyph as the text draws it, after an ideograph of its font in
//! the text's language, down a column in its forms for one (`vert`). A
//! character is dropped only where that font has it narrower in its
//! `halt` - down a column `vhal` - form.
//!
//! **The font's own spacing**: where `font-feature-settings` turn on
//! `halt`, `vhal`, `palt` or `vpal`, nothing is dropped, as Chrome 159
//! has it (`valueOf`).

const std = @import("std");
const css = @import("sdk").css;

/// A character's class (Blink's `HanKerning::CharType`).
pub const Class = enum(u8) { other, open, close, dot, middle, open_narrow, close_narrow };

/// `text-spacing-trim` of a text's style, its font's: what a css.library
/// before 1.37 left in its place - its struct's padding - or a value a
/// later one adds read as `normal`; `space-all` where the font's own
/// settings space the characters.
pub fn valueOf(text: *const css.Text, font: *const css.Font) css.TextSpacingTrim {
    if (spacedByFeatures(font)) return .space_all;
    const raw: u8 = @as(*const u8, @ptrCast(&text.text_spacing_trim)).*;
    return if (raw > @intFromEnum(css.TextSpacingTrim.trim_start)) .normal else @enumFromInt(raw);
}

/// Whether `font`'s `font-feature-settings` turn on `halt`, `vhal`,
/// `palt` or `vpal` - the last setting of a tag the one that holds.
pub fn spacedByFeatures(font: *const css.Font) bool {
    const list = font.features orelse return false;
    const tags = [_]*const [4]u8{ "halt", "vhal", "palt", "vpal" };
    var on: [tags.len]bool = @splat(false);
    for (list[0..font.feature_count]) |setting| {
        if (setting.alternate) continue;
        for (tags, 0..) |tag, i| {
            if (std.mem.eql(u8, &setting.tag, tag)) on[i] = setting.value != 0;
        }
    }
    return std.mem.indexOfScalar(bool, &on, true) != null;
}

/// The characters that may be dropped to half, in the order of their
/// bits in `FontData`: the opening brackets, the closing ones, the dots,
/// the colon and the semicolon.
const candidates = [_]u21{
    0x2018, 0x201C, 0x3008, 0x300A, 0x300C, 0x300E, 0x3010, 0x3014, 0x3016, 0x3018, 0x301A, 0x301D, 0xFF08, 0xFF3B, 0xFF5B, 0xFF5F,
    0x2019, 0x201D, 0x3009, 0x300B, 0x300D, 0x300F, 0x3011, 0x3015, 0x3017, 0x3019, 0x301B, 0x301E, 0x301F, 0xFF09, 0xFF3D, 0xFF5D,
    0xFF60, 0x3001, 0x3002, 0xFF0C, 0xFF0E, 0xFF1A, 0xFF1B,
};

/// `char`'s place in `candidates`; null for one never dropped.
pub fn candidateIndex(char: u32) ?u6 {
    if (char < 0x2018) return null;
    for (candidates, 0..) |c, i| {
        if (c == char) return @intCast(i);
    }
    return null;
}

/// Whether `char` may be of a class of its own: a candidate, or one of
/// the middle ones and the narrow brackets.
pub fn mayMatter(char: u32) bool {
    return switch (char) {
        '(', ')', '[', ']', '{', '}', 0xB7, 0x2027, 0x3000, 0x30FB, 0xFF62, 0xFF63 => true,
        else => candidateIndex(char) != null,
    };
}

/// How a font draws the characters whose class is its own, found from
/// its glyphs once; and which candidates it draws narrower in their
/// `halt` - or `vhal` - form, found as they are met (`known`,
/// `trimmable`). Of one language, the one they were found for.
pub const FontData = struct {
    found: bool = false,
    language: u32 = 0,
    dot: Class = .other,
    colon: Class = .other,
    semicolon: Class = .other,
    quotes_full: bool = false,
    known: u64 = 0,
    trimmable: u64 = 0,

    /// `char`'s class in this font.
    pub fn classOf(d: *const FontData, char: u32) Class {
        return switch (char) {
            0x3008, 0x300A, 0x300C, 0x300E, 0x3010, 0x3014, 0x3016, 0x3018, 0x301A, 0x301D, 0xFF08, 0xFF3B, 0xFF5B, 0xFF5F => .open,
            0x3009, 0x300B, 0x300D, 0x300F, 0x3011, 0x3015, 0x3017, 0x3019, 0x301B, 0x301E, 0x301F, 0xFF09, 0xFF3D, 0xFF5D, 0xFF60 => .close,
            0x2018, 0x201C => if (d.quotes_full) .open else .open_narrow,
            0x2019, 0x201D => if (d.quotes_full) .close else .close_narrow,
            0x3001, 0x3002, 0xFF0C, 0xFF0E => d.dot,
            0xFF1A => d.colon,
            0xFF1B => d.semicolon,
            0x3000, 0xB7, 0x2027, 0x30FB => .middle,
            '(', '[', '{', 0xFF62 => .open_narrow,
            ')', ']', '}', 0xFF63 => .close_narrow,
            else => .other,
        };
    }
};

/// Where a glyph's ink lies along the line, in the font's units: its
/// first and last ink - across from the left, down a column from the
/// top of its place - and its advance; its glyph, 0 for none.
pub const Along = struct { glyph: u32 = 0, advance: i32 = 0, start: i32 = 0, end: i32 = 0 };

/// The class the ink of a glyph `advance` long along the line gives it,
/// as Blink's `CharTypeFromBounds` sorts it: all of it in the first
/// half, a closing bracket's; all in the second, an opening one's; no
/// more than half as long and not in the first quarter, a middle one;
/// else none.
pub fn inkClass(advance: i32, start: i32, end: i32) Class {
    const half: i64 = advance;
    if (@as(i64, end) * 2 <= half) return .close;
    if (@as(i64, start) * 2 >= half) return .open;
    if (@as(i64, end - start) * 2 <= half and @as(i64, start) * 4 >= half) return .middle;
    return .other;
}

/// The class of a group of characters, their glyphs given in `along`
/// (Blink's `CharTypeFromBounds` of a span): that of the first, where
/// every other has its advance and its class - measured against the
/// first's half -, else none; none where the font has none of them.
pub fn groupClass(along: []const Along) Class {
    var first: ?Along = null;
    var class: Class = .other;
    for (along) |a| {
        if (a.glyph == 0) continue;
        if (first) |f| {
            if (a.advance != f.advance) return .other;
            if (inkClass(f.advance, a.start, a.end) != class) return .other;
        } else {
            first = a;
            class = inkClass(a.advance, a.start, a.end);
        }
    }
    return class;
}

/// A dot's, colon's or semicolon's class from the class its glyph's
/// ink gives it: where a closing bracket's is, a dot.
pub fn sorted(class: Class) Class {
    return if (class == .close) .dot else class;
}

/// Whether an opening bracket after a character of class `before`
/// drops its blank half (Blink's `ShouldKern`).
pub fn opensAfter(before: Class) bool {
    return switch (before) {
        .open, .close, .dot, .middle, .open_narrow => true,
        else => false,
    };
}

/// Whether a closing bracket or a dot before a character of class
/// `after` drops its blank half (Blink's `ShouldKernLast`).
pub fn closesBefore(after: Class) bool {
    return switch (after) {
        .close, .dot, .middle, .close_narrow => true,
        else => false,
    };
}

/// The ideographs a character is shaped after, so as Han in its
/// language's forms: the first the font has.
pub const han_before = [_]u21{ 0x4E00, 0x56FD, 0x4E2D, 0x65E5 };

const testing = std.testing;

test "text-spacing-trim in a text: the classes, and when a character drops its half, as html.library's (1.24)" {
    const d = FontData{ .dot = .dot, .colon = .middle, .semicolon = .middle };
    try testing.expectEqual(Class.open, d.classOf(0xFF08));
    try testing.expectEqual(Class.close, d.classOf(0xFF09));
    try testing.expectEqual(Class.dot, d.classOf(0x3002));
    try testing.expectEqual(Class.middle, d.classOf(0x30FB));
    try testing.expectEqual(Class.open_narrow, d.classOf(0x201C));
    try testing.expect(opensAfter(.open) and opensAfter(.dot) and !opensAfter(.other) and !opensAfter(.close_narrow));
    try testing.expect(closesBefore(.dot) and closesBefore(.close) and !closesBefore(.open) and !closesBefore(.other));
    try testing.expectEqual(Class.close, inkClass(1000, 80, 400));
    try testing.expectEqual(Class.middle, inkClass(1000, 330, 670));
    try testing.expectEqual(Class.open, inkClass(1000, 500, 900));
    try testing.expectEqual(Class.dot, sorted(groupClass(&.{ .{ .glyph = 5, .advance = 1000, .start = 80, .end = 300 }, .{ .glyph = 6, .advance = 1000, .start = 90, .end = 350 } })));
    try testing.expectEqual(Class.other, groupClass(&.{ .{ .glyph = 5, .advance = 1000, .start = 80, .end = 300 }, .{ .glyph = 6, .advance = 500, .start = 90, .end = 350 } }));
    try testing.expect(candidateIndex(0x3002) != null and candidateIndex(0x56FD) == null and candidateIndex('a') == null);
    try testing.expect(mayMatter(0x30FB) and mayMatter(')') and !mayMatter('a'));
}
