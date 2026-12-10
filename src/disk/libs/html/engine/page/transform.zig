// SPDX-License-Identifier: MIT
//! `text-transform` (CSS Text 3's 2.1): a text's characters in the case,
//! the width and the size of kana its style asks for, before its lines
//! are broken - the lines break, and are measured and drawn, as the
//! characters are written then.
//!
//! The case is Unicode's full one, utility's `upperFull`, `lowerFull` and
//! `titleFull`: `ß` is `SS` in capitals, `İ` an `i` with a dot above in
//! small letters, a capital sigma at the end of a word `ς` - the word
//! read on into the next box's text, as for `capitalize`.
//! `capitalize` puts in title case the first letter or number of each
//! word - a cluster whose first character is one - where it is no
//! capital: `don't` is `Don't`, `ǆ` `ǅ`, `ⅰ` `Ⅰ`; `3rd`, `Ǆ` and a
//! circled `ⓐ`, no letter, stay as they are. The words are
//! Unicode's (UAX #29, utility's `wordBreaks`), across the edges of
//! inline boxes, which make none: `<b>hel</b>lo` is one word, and a
//! forced break ends one. `full-width` writes a character in its full
//! width (utility's `fullWidth`), a space only where white space is
//! kept; `full-size-kana` a small kana as the large one, by CSS's own
//! table (its Appendix G). In that order: the case, the width, the kana.
//!
//! `math-auto`, MathML's (since 1.53), writes a text that is one
//! character - a text node's whole text, its white space too, of one
//! UTF-16 unit, as Blink counts it - in its mathematical italic: Latin
//! and Greek letters, `ı` and `ȷ`, `∇` and `∂` and the Greek symbols
//! (`mathAuto`); any other text as it is.
//!
//! Not yet: the rules of a language - Turkish's dotted and dotless `i`,
//! Lithuanian's dot kept above - CSS asks where a page names its
//! language.

const std = @import("std");
const css = @import("sdk").css;
const unicode = @import("sdk").unicode;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const utf8 = @import("sdk").utility.utf8;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Error = memory_mod.Error;

/// Whether `t` changes any character - `math-auto` asked of the whole
/// text (`mathAuto`), not character by character.
pub fn active(t: css.TextTransform) bool {
    const cased = switch (t.kind) {
        .none, .math_auto => false,
        .capitalize, .uppercase, .lowercase => true,
    };
    return cased or t.full_width or t.full_size_kana;
}

/// The characters `char` comes to under `t`: as many as three by its case,
/// each then in full width and full size; under `math-auto` its italic. `title` says the character
/// begins a word `capitalize` puts in title case (`capitals`), `final`
/// that it is a capital sigma at the end of a word (unicode.library's
/// `IsFinalSigma`). Written to `into`; the answer is the part written.
pub fn apply(unicode_base: *UnicodeBase, t: css.TextTransform, char: u32, title: bool, final: bool, into: *[3]u32) []const u32 {
    var out: []const u32 = switch (t.kind) {
        .uppercase => into[0..unicode_base.FullCase(char, unicode.UNICODE_UPPER, into)],
        .lowercase => into[0..unicode_base.FullCase(char, if (final) unicode.UNICODE_LOWER_FINAL else unicode.UNICODE_LOWER, into)],
        .capitalize => if (title) into[0..unicode_base.FullCase(char, unicode.UNICODE_TITLE, into)] else one(char, into),
        .none => one(char, into),
        // Asked of a text of one character only (`mathAuto`).
        .math_auto => one(italicOf(char), into),
    };
    if (t.full_width or t.full_size_kana) {
        for (into[0..out.len]) |*c| {
            if (t.full_width) c.* = unicode_base.FullWidthChar(c.*);
            if (t.full_size_kana) c.* = fullSize(c.*);
        }
        out = into[0..out.len];
    }
    return out;
}

fn one(char: u32, into: *[3]u32) []const u32 {
    into[0] = char;
    return into[0..1];
}

/// The character `math-auto` writes `text` as - a text node's whole
/// text, where it is one character below U+10000 (Blink's
/// `ApplyMathAutoTransform`) -, its mathematical italic letter; null
/// where it writes it as it is.
pub fn mathAuto(text: []const u8) ?u32 {
    if (text.len == 0) return null;
    const read = utf8.read(text);
    if (read.length != text.len or read.char > 0xFFFF) return null;
    const italic = italicOf(read.char);
    return if (italic == read.char) null else italic;
}

/// A character's mathematical italic one (Blink's `ItalicMathVariant`,
/// Unicode's Mathematical Alphanumeric Symbols): the character as it is
/// where it has none.
pub fn italicOf(char: u32) u32 {
    return switch (char) {
        'h' => 0x210E, // the Planck constant, the block's hole
        'A'...'Z' => 0x1D434 + (char - 'A'),
        'a'...'g', 'i'...'z' => 0x1D44E + (char - 'a'),
        0x0131 => 0x1D6A4, // dotless i
        0x0237 => 0x1D6A5, // dotless j
        0x03A2 => char, // no Greek capital, the block's hole
        0x0391...0x03A1, 0x03A3...0x03A9 => 0x1D6E2 + (char - 0x0391),
        0x03F4 => 0x1D6F3, // capital theta symbol
        0x2207 => 0x1D6FB, // nabla
        0x03B1...0x03C9 => 0x1D6FC + (char - 0x03B1),
        0x2202 => 0x1D715, // partial differential
        0x03F5 => 0x1D716, // lunate epsilon
        0x03D1 => 0x1D717, // theta symbol
        0x03F0 => 0x1D718, // kappa symbol
        0x03D5 => 0x1D719, // phi symbol
        0x03F1 => 0x1D71A, // rho symbol
        0x03D6 => 0x1D71B, // pi symbol
        else => char,
    };
}

test "math-auto: one character in mathematical italic" {
    const t = std.testing;
    try t.expectEqual(@as(?u32, 0x1D465), mathAuto("x"));
    try t.expectEqual(@as(?u32, 0x1D434), mathAuto("A"));
    try t.expectEqual(@as(?u32, 0x210E), mathAuto("h"));
    try t.expectEqual(@as(?u32, 0x1D6A4), mathAuto("ı"));
    try t.expectEqual(@as(?u32, 0x1D6FC), mathAuto("α"));
    try t.expectEqual(@as(?u32, 0x1D70D), mathAuto("ς"));
    try t.expectEqual(@as(?u32, 0x1D6F4), mathAuto("Σ"));
    try t.expectEqual(@as(?u32, 0x1D6F3), mathAuto("ϴ"));
    try t.expectEqual(@as(?u32, 0x1D6FB), mathAuto("∇"));
    try t.expectEqual(@as(?u32, 0x1D715), mathAuto("∂"));
    try t.expectEqual(@as(?u32, 0x1D71B), mathAuto("ϖ"));
    // More than one character, white space too; none to map.
    try t.expect(mathAuto("sin") == null);
    try t.expect(mathAuto(" x") == null);
    try t.expect(mathAuto("2") == null);
    try t.expect(mathAuto("\u{3A2}") == null);
    try t.expect(mathAuto("\u{1D465}") == null);
}

/// How far back the text before a box's is read for the word it is in.
const reach_back = 256;

/// The places in `text` - a box's text, put in the block after
/// `before`, what the block holds so far - of the characters
/// `capitalize` puts in title case: the first letter or number of each
/// word, where it is no capital. Appended to `marks`, in order.
pub fn capitals(m: Memory, unicode_base: *UnicodeBase, before: []const u8, text: []const u8, marks: *List(u32)) Error!void {
    // The word the text begins in, from the last space before it.
    var from = before.len;
    while (from > 0 and before.len - from < reach_back and before[from - 1] != ' ' and before[from - 1] != '\t') from -= 1;
    while (from < before.len and before[from] & 0xC0 == 0x80) from += 1;
    const tail = before[from..];
    const joined = m.alloc(u8, tail.len + text.len) orelse return error.OutOfMemory;
    defer m.free(u8, joined);
    @memcpy(joined[0..tail.len], tail);
    @memcpy(joined[tail.len..], text);

    var bounds: unicode.WordBreaker = .{ .text = joined };
    var start: usize = 0;
    var end: usize = undefined;
    while (unicode_base.NextWordBreak(&bounds, &end)) : (start = end) {
        if (end <= tail.len) continue;
        // The word's first letter or number.
        var at = start;
        while (at < end) {
            const char = utf8.read(joined[at..end]).char;
            if (isLetterUnit(unicode_base, char)) {
                if (at >= tail.len and unicode_base.CharClass(char) != .upper) try marks.append(m, @intCast(at - tail.len));
                break;
            }
            at = unicode_base.ClusterEnd(joined.ptr, end, at);
        }
    }
}

/// Whether a cluster that begins with `char` is a typographic letter
/// unit: a letter or a number (general categories L and N).
fn isLetterUnit(unicode_base: *UnicodeBase, char: u32) bool {
    return switch (unicode_base.CharClass(char)) {
        .upper, .lower, .title, .letter, .digit, .number => true,
        else => false,
    };
}

/// A small kana's full-size one, by CSS Text 3's Appendix G; any other
/// character as it is.
pub fn fullSize(char: u32) u32 {
    if (char < small_kana[0][0] or char > small_kana[small_kana.len - 1][0]) return char;
    var low: usize = 0;
    var high: usize = small_kana.len;
    while (low < high) {
        const middle = low + (high - low) / 2;
        if (small_kana[middle][0] < char) {
            low = middle + 1;
        } else if (small_kana[middle][0] > char) {
            high = middle;
        } else {
            return small_kana[middle][1];
        }
    }
    return char;
}

/// CSS Text 3's Appendix G: each small kana and its full-size one, by
/// the small one.
const small_kana = [_][2]u32{
    .{ 0x3041, 0x3042 },  .{ 0x3043, 0x3044 },  .{ 0x3045, 0x3046 },  .{ 0x3047, 0x3048 },
    .{ 0x3049, 0x304A },  .{ 0x3063, 0x3064 },  .{ 0x3083, 0x3084 },  .{ 0x3085, 0x3086 },
    .{ 0x3087, 0x3088 },  .{ 0x308E, 0x308F },  .{ 0x3095, 0x304B },  .{ 0x3096, 0x3051 },
    .{ 0x30A1, 0x30A2 },  .{ 0x30A3, 0x30A4 },  .{ 0x30A5, 0x30A6 },  .{ 0x30A7, 0x30A8 },
    .{ 0x30A9, 0x30AA },  .{ 0x30C3, 0x30C4 },  .{ 0x30E3, 0x30E4 },  .{ 0x30E5, 0x30E6 },
    .{ 0x30E7, 0x30E8 },  .{ 0x30EE, 0x30EF },  .{ 0x30F5, 0x30AB },  .{ 0x30F6, 0x30B1 },
    .{ 0x31F0, 0x30AF },  .{ 0x31F1, 0x30B7 },  .{ 0x31F2, 0x30B9 },  .{ 0x31F3, 0x30C8 },
    .{ 0x31F4, 0x30CC },  .{ 0x31F5, 0x30CF },  .{ 0x31F6, 0x30D2 },  .{ 0x31F7, 0x30D5 },
    .{ 0x31F8, 0x30D8 },  .{ 0x31F9, 0x30DB },  .{ 0x31FA, 0x30E0 },  .{ 0x31FB, 0x30E9 },
    .{ 0x31FC, 0x30EA },  .{ 0x31FD, 0x30EB },  .{ 0x31FE, 0x30EC },  .{ 0x31FF, 0x30ED },
    .{ 0xFF67, 0xFF71 },  .{ 0xFF68, 0xFF72 },  .{ 0xFF69, 0xFF73 },  .{ 0xFF6A, 0xFF74 },
    .{ 0xFF6B, 0xFF75 },  .{ 0xFF6C, 0xFF94 },  .{ 0xFF6D, 0xFF95 },  .{ 0xFF6E, 0xFF96 },
    .{ 0xFF6F, 0xFF82 },  .{ 0x1B132, 0x3053 }, .{ 0x1B150, 0x3090 }, .{ 0x1B151, 0x3091 },
    .{ 0x1B152, 0x3092 }, .{ 0x1B155, 0x30B3 }, .{ 0x1B164, 0x30F0 }, .{ 0x1B165, 0x30F1 },
    .{ 0x1B166, 0x30F2 }, .{ 0x1B167, 0x30F3 },
};

comptime {
    // The table is sorted, as the search needs.
    for (small_kana[1..], 0..) |pair, i| {
        if (pair[0] <= small_kana[i][0]) @compileError("CSS's small kana are not sorted");
    }
}
