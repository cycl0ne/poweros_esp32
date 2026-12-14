// SPDX-License-Identifier: MIT
//! `text-spacing-trim` (CSS Text 4's 4.2, css.library 1.37), as Blink's
//! `HanKerning` and its line breaker set it (since 1.66): the blank half
//! of a fullwidth opening bracket, closing bracket or ideographic comma
//! or full stop dropped - the character drawn in its font's `halt`
//! forms, half as wide - where it stands beside another that has one.
//!
//! **Beside each other** (every value but `space-all`): an opening
//! bracket after an opening or closing bracket, a dot, a character set
//! in the middle of its square - the ideographic space, the middle dots,
//! a colon so set - or a narrow opening bracket; a closing bracket or a
//! dot before a closing bracket, a dot, a middle one or a narrow closing
//! bracket. An inline box's edge is passed over; a forced break, an
//! inline block or a box out of the flow is no such character.
//!
//! **At a line's start**, an opening bracket: dropped for `trim-start`,
//! for `space-first` on a line a soft wrap began, kept whole for the
//! rest - for `normal` too where it would have been dropped beside the
//! character that ended the line before (Chrome 159, a 20px font of
//! `halt`: `国国国）（国国` in 4em, the second line's `（` 20 pixels
//! wide). **At a line's end**, a closing bracket - not a dot - that
//! would not fit else, for every value but `space-all`.
//!
//! The characters are sorted as Blink sorts them for the font they are
//! drawn in (`FontData`): a dot by where its glyph's ink stands - at the
//! left of its square in a Japanese or simplified Chinese font, a dot;
//! in the middle in a traditional Chinese one, a middle one -, a colon
//! and a semicolon so too, a curly quotation mark as an opening or
//! closing bracket where its glyph is fullwidth, else as a narrow one.
//! A character is dropped only where its font has it narrower in its
//! `halt` form (`trimmable`) - not where the block's font lacks it and
//! another draws it, as Chrome 159 on Linux draws such text in a font
//! with no `halt` (WenQuanYi Zen Hei) and drops nothing.

const std = @import("std");
const css = @import("sdk").css;
const seam = @import("seam.zig");

/// A character's class (Blink's `HanKerning::CharType`).
pub const Class = enum(u8) { other, open, close, dot, middle, open_narrow, close_narrow };

/// `text-spacing-trim` of `style`: what a css.library before 1.37 left
/// in its place - its struct's padding - or a value a later one adds
/// read as `normal`.
pub fn valueOf(style: *const css.Style) css.TextSpacingTrim {
    const raw: u8 = @as(*const u8, @ptrCast(&style.text.text_spacing_trim)).*;
    return if (raw > @intFromEnum(css.TextSpacingTrim.trim_start)) .normal else @enumFromInt(raw);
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
    for (candidates, 0..) |c, i| {
        if (c == char) return @intCast(i);
    }
    return null;
}

/// Whether a byte may begin the UTF-8 of a candidate (U+2018 to U+201D,
/// U+3001 to U+301F, U+FF08 to U+FF60).
pub fn mayBegin(byte: u8) bool {
    return byte == 0xE2 or byte == 0xE3 or byte == 0xEF;
}

/// How a font draws the characters whose class is its own
/// (`classOf`), found from its glyphs once (`find`); and which
/// candidates it draws narrower in their `halt` form, found as they are
/// met (`known`, `trimmable`).
pub const FontData = struct {
    dot: Class = .other,
    colon: Class = .other,
    semicolon: Class = .other,
    quotes_full: bool = false,
    known: u64 = 0,
    trimmable: u64 = 0,

    /// The classes from `font`'s glyphs, its em `em` in 64ths: a
    /// glyph of no ink, or none, is `other`.
    pub fn find(fonts: seam.Fonts, font: *anyopaque, em: i32) FontData {
        var d = FontData{};
        d.dot = inkClass(fonts, font, 0x3002);
        d.colon = inkClass(fonts, font, 0xFF1A);
        d.semicolon = inkClass(fonts, font, 0xFF1B);
        const quote = fonts.glyph(font, 0x201C);
        if (quote != 0) {
            if (fonts.glyphBox(font, quote)) |box| d.quotes_full = @as(i64, box.advance) * 10 > @as(i64, em) * 9;
        }
        return d;
    }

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

/// A dot's, colon's or semicolon's class by where its glyph's ink
/// stands in its advance: in its left half a dot (as a closing
/// bracket's), within its middle half a middle one, else neither.
fn inkClass(fonts: seam.Fonts, font: *anyopaque, char: u32) Class {
    const glyph = fonts.glyph(font, char);
    if (glyph == 0) return .other;
    const box = fonts.glyphBox(font, glyph) orelse return .other;
    if (box.advance <= 0 or box.x_max <= box.x_min) return .other;
    const quarter = @divTrunc(box.advance, 4);
    if (box.x_max <= @divTrunc(box.advance, 2)) return .dot;
    if (box.x_min >= quarter and box.x_max <= box.advance - quarter) return .middle;
    return .other;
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

/// Whether an opening bracket at the start of a line - one a soft wrap
/// began where `soft` - is drawn half as wide for `value`.
pub fn startTrimmed(value: css.TextSpacingTrim, soft: bool) bool {
    return switch (value) {
        .trim_start => true,
        .space_first => soft,
        .normal, .space_all => false,
    };
}

/// Whether a closing bracket that ends a line may be drawn half as wide
/// to fit for `value` (CSS Text 4's `allow-end`, which Chrome 159 takes
/// for each but `space-all`).
pub fn endTrimmed(value: css.TextSpacingTrim) bool {
    return value != .space_all;
}

const testing = std.testing;

test "text-spacing-trim: the classes and when a character drops its half, as Blink sorts them (1.66)" {
    const d = FontData{ .dot = .dot, .colon = .middle, .semicolon = .middle, .quotes_full = false };
    try testing.expectEqual(Class.open, d.classOf(0xFF08));
    try testing.expectEqual(Class.close, d.classOf(0x300D));
    try testing.expectEqual(Class.dot, d.classOf(0x3002));
    try testing.expectEqual(Class.middle, d.classOf(0xFF1A));
    try testing.expectEqual(Class.middle, d.classOf(0x3000));
    try testing.expectEqual(Class.open_narrow, d.classOf(0x201C));
    try testing.expectEqual(Class.close_narrow, d.classOf(')'));
    const full = FontData{ .quotes_full = true, .dot = .middle };
    try testing.expectEqual(Class.close, full.classOf(0x201D));
    try testing.expectEqual(Class.middle, full.classOf(0x3001));
    // `国（（国`, `国、（国`, `国(（国`, not `国)（国` or `国（・国`.
    try testing.expect(opensAfter(.open) and opensAfter(.dot) and opensAfter(.open_narrow));
    try testing.expect(!opensAfter(.close_narrow) and !opensAfter(.other));
    // `国））国`, `国）。国`, `国）)国`, not `国）(国`.
    try testing.expect(closesBefore(.close) and closesBefore(.dot) and closesBefore(.close_narrow) and closesBefore(.middle));
    try testing.expect(!closesBefore(.open_narrow) and !closesBefore(.open));
    try testing.expect(startTrimmed(.trim_start, false) and startTrimmed(.space_first, true));
    try testing.expect(!startTrimmed(.space_first, false) and !startTrimmed(.normal, true));
    try testing.expect(endTrimmed(.normal) and !endTrimmed(.space_all));
    try testing.expectEqual(@as(?u6, 0), candidateIndex(0x2018));
    try testing.expectEqual(@as(?u6, 38), candidateIndex(0xFF1B));
    try testing.expectEqual(@as(?u6, null), candidateIndex(0x3000));
    for (candidates) |c| {
        var bytes: [4]u8 = undefined;
        _ = std.unicode.utf8Encode(c, &bytes) catch unreachable;
        try testing.expect(mayBegin(bytes[0]));
    }
}
