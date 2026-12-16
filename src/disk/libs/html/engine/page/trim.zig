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
//! Since 1.67 the glyphs are those the text is drawn in (the seam's
//! `glyphAlong`): shaped as Han in the element's language - the font's
//! `locl` forms, which put the colon on the left of its square in
//! simplified Chinese and the dots in the middle in traditional Chinese
//! - and, down a column, its forms for a column (`vert`), their ink
//! measured down it; the four dots one class only where all have one
//! advance and one class, a quotation mark fullwidth only where both
//! opening ones open and both closing ones close, as Blink's `FontData`
//! has them. The character set apart is shaped with the ideograph beside
//! it (`line.zig`'s `shapedAlike`), so drawn in those forms.
//!
//! A character is dropped only where the font that draws it has it
//! narrower in its `halt` form (`trimmable`), and sorted by that font's
//! glyphs: the block's font, or since 1.70 the fallback that draws a
//! character it lacks - shaped with the face's features -, as Blink's
//! `HanKerning` takes the font of the run the character is in (Chrome
//! 159 drops a `）` that a fallback of `halt` draws after an Arial `1`;
//! it drops none a fallback of no `halt` draws, as WenQuanYi Zen Hei on
//! Linux). 1.66 to 1.69 looked at the block's own font alone.
//!
//! **Down a column** (since 1.67) a character standing upright is
//! dropped to half in the font's `vhal` forms, sorted by its glyphs set
//! for the column, as Blink's `HanKerning` does in vertical flow; one
//! set sideways as across. Since 1.69 a column's text is shaped with the
//! text beside it, as across, and whether a character is narrower in
//! its `halt` or `vhal` form is measured after an ideograph of its font
//! (`Layout.trimmable`) - a simplified Chinese colon halved, as Chrome
//! halves it. 1.67 and 1.68 shaped a column's text alone and set one
//! apart only where its glyph alone is the one beside an ideograph
//! (`seam.Fonts.sameAlone`), as still where the seam shapes no column
//! with the text around it.
//!
//! **The font's own spacing** (since 1.69): where `font-feature-settings`
//! turn on `halt`, `vhal`, `palt` or `vpal`, nothing is dropped
//! (`spacedByFeatures`), as Chrome 159 has it.

const std = @import("std");
const css = @import("sdk").css;
const seam = @import("seam.zig");

/// A character's class (Blink's `HanKerning::CharType`).
pub const Class = enum(u8) { other, open, close, dot, middle, open_narrow, close_narrow };

/// `text-spacing-trim` of `style`: what a css.library before 1.37 left
/// in its place - its struct's padding - or a value a later one adds
/// read as `normal`. Since 1.69 `space-all` where the font's own
/// settings space the characters (`spacedByFeatures`).
pub fn valueOf(style: *const css.Style) css.TextSpacingTrim {
    if (spacedByFeatures(style.font)) return .space_all;
    const raw: u8 = @as(*const u8, @ptrCast(&style.text.text_spacing_trim)).*;
    return if (raw > @intFromEnum(css.TextSpacingTrim.trim_start)) .normal else @enumFromInt(raw);
}

/// Whether `font`'s `font-feature-settings` turn on `halt`, `vhal`,
/// `palt` or `vpal` - the last setting of a tag the one that holds -,
/// which space its punctuation themselves: then nothing is dropped,
/// across or down, as Chrome 159 has it (`国：「国」、国` of a 20px font
/// of `halt`, `"halt"` 120px down a column, `"vhal"` 120px across;
/// `"halt" 0`, `chws` and `vchw` trimmed as without). Since 1.69.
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

    /// The classes from `font`'s glyphs, as its text is drawn - down a
    /// column where `down` -, as Blink's `FontData` finds them: the
    /// four dots one class where each the font has has the advance and
    /// the class of the first, the colon and the semicolon each its
    /// own; the quotation marks fullwidth where the two opening ones
    /// open and the two closing ones close. A glyph the font has not is
    /// passed over in a group, `other` alone.
    pub fn find(fonts: seam.Fonts, font: *anyopaque, down: bool) FontData {
        var d = FontData{};
        d.dot = sorted(groupClass(fonts, font, &.{ 0x3001, 0x3002, 0xFF0C, 0xFF0E }, down));
        d.colon = sorted(groupClass(fonts, font, &.{0xFF1A}, down));
        d.semicolon = sorted(groupClass(fonts, font, &.{0xFF1B}, down));
        d.quotes_full = groupClass(fonts, font, &.{ 0x201C, 0x2018 }, down) == .open and
            groupClass(fonts, font, &.{ 0x201D, 0x2019 }, down) == .close;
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

/// A dot's, colon's or semicolon's class from the class its glyph's
/// ink gives it (`inkClass`): where a closing bracket's is, a dot.
fn sorted(class: Class) Class {
    return if (class == .close) .dot else class;
}

/// The glyph `char` is drawn as in `font` and where its ink lies along
/// the line: as the seam shapes it (`glyphAlong`), else across its
/// character map's glyph; null where the font has none.
fn probe(fonts: seam.Fonts, font: *anyopaque, char: u32, down: bool) ?seam.Fonts.Along {
    if (fonts.tellsAlong()) return fonts.glyphAlong(font, char, down);
    if (down) return null;
    const glyph = fonts.glyph(font, char);
    if (glyph == 0) return null;
    const box = fonts.glyphBox(font, glyph) orelse return null;
    return .{ .glyph = glyph, .advance = box.advance, .start = box.x_min, .end = box.x_max };
}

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

/// The class of a group of characters whose glyphs `font` has (Blink's
/// `CharTypeFromBounds` of a span): that of the first, where every
/// other has its advance and its class - measured against the first's
/// half -, else none; none where it has none of them.
fn groupClass(fonts: seam.Fonts, font: *anyopaque, chars: []const u32, down: bool) Class {
    var first: ?seam.Fonts.Along = null;
    var class: Class = .other;
    for (chars) |char| {
        const a = probe(fonts, font, char, down) orelse continue;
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
    // The classes from where a glyph's ink lies along its advance of an
    // em (64 * 20), as Blink sorts them: a Japanese full stop at the
    // left, a traditional Chinese one in the middle, a bracket's ink at
    // the right, a wide one none.
    try testing.expectEqual(Class.close, inkClass(1280, 100, 500));
    try testing.expectEqual(Class.close, inkClass(1280, 100, 640));
    try testing.expectEqual(Class.middle, inkClass(1280, 420, 860));
    try testing.expectEqual(Class.middle, inkClass(1280, 320, 960));
    try testing.expectEqual(Class.other, inkClass(1280, 300, 860));
    try testing.expectEqual(Class.open, inkClass(1280, 640, 1100));
    try testing.expectEqual(Class.other, inkClass(1280, 100, 1100));
    try testing.expectEqual(Class.dot, sorted(.close));
    try testing.expectEqual(Class.middle, sorted(.middle));
    for (candidates) |c| {
        var bytes: [4]u8 = undefined;
        _ = std.unicode.utf8Encode(c, &bytes) catch unreachable;
        try testing.expect(mayBegin(bytes[0]));
    }
}
