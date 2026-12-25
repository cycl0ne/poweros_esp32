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
//! **A language's rules** (since 1.73; `Tailoring`, `applyIn`), where
//! the text's language - its `lang` - asks for them, as Blink takes its
//! case mapping's locale (ICU's): Turkish and Azeri's dotted and dotless
//! `i`; Lithuanian's dot kept above an `i` or `j` that has an accent
//! over it in small letters, and dropped in capitals; Greek capitals
//! without their accents and breathings, a dialytika where a dropped
//! accent kept two vowels apart, a disjunctive `ή` keeping its tonos and
//! an ypogegrammeni a capital iota after its letter (ICU's
//! `GreekUpper`); and Dutch's `ij` capitalized as one letter, `IJ`.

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

/// Which language's rules of case a text's characters are written by.
pub const Tailoring = enum { none, turkic, lithuanian, greek, dutch };

/// The rules of case of language `lang` - its primary subtag -, as Blink
/// picks its case mapping's locale; none where its script subtag names
/// another script than the rules are of (`tr-Cyrl`).
pub fn tailoringOf(lang: ?[]const u8) Tailoring {
    const tag = lang orelse return .none;
    const end = std.mem.indexOfAny(u8, tag, "-_") orelse tag.len;
    const primary = tag[0..end];
    const names = [_]struct { []const u8, Tailoring, []const u8 }{
        .{ "tr", .turkic, "latn" }, .{ "az", .turkic, "latn" }, .{ "lt", .lithuanian, "latn" }, .{ "el", .greek, "grek" }, .{ "nl", .dutch, "latn" },
    };
    for (names) |n| {
        if (!std.ascii.eqlIgnoreCase(primary, n[0])) continue;
        if (end < tag.len) {
            const rest = tag[end + 1 ..];
            const second = rest[0 .. std.mem.indexOfAny(u8, rest, "-_") orelse rest.len];
            if (second.len == 4 and !std.ascii.eqlIgnoreCase(second, n[2])) return .none;
        }
        return n[1];
    }
    return .none;
}

/// What `applyIn` wrote: the characters, and how many bytes of the text
/// they are of - the character's, or more where the marks after it went
/// into them.
pub const Tailored = struct { chars: []const u32, length: usize };

/// `apply` by the rules of `tailoring`: the character at byte `at` of
/// `text`, `char`, read with those around it. `after_title_i`: it
/// follows an `i` or `I` `capitalize` put in title case.
pub fn applyIn(unicode_base: *UnicodeBase, t: css.TextTransform, tailoring: Tailoring, text: []const u8, at: usize, char: u32, title: bool, final: bool, after_title_i: bool, into: *[3]u32) Tailored {
    const own = @max(1, utf8.read(text[at..]).length);
    var length = own;
    const cased: ?[]const u32 = switch (tailoring) {
        .none => null,
        .turkic => turkic(unicode_base, t, text, at, char, title, &length, into),
        .lithuanian => lithuanian(unicode_base, t, text, at, char, title, &length, into),
        .greek => if (t.kind == .uppercase) greekUpper(unicode_base, text, at, char, &length, into) else null,
        .dutch => if (t.kind == .capitalize and !title and after_title_i and (char == 'j' or char == 'J')) one('J', into) else null,
    };
    const out = cased orelse return .{ .chars = apply(unicode_base, t, char, title, final, into), .length = own };
    if (t.full_width or t.full_size_kana) {
        for (into[0..out.len]) |*c| {
            if (t.full_width) c.* = unicode_base.FullWidthChar(c.*);
            if (t.full_size_kana) c.* = fullSize(c.*);
        }
    }
    return .{ .chars = out, .length = length };
}

/// Whether a dot above follows byte `from` of `text` at once.
fn dotAt(text: []const u8, from: usize) bool {
    return from < text.len and utf8.read(text[from..]).char == dot_above;
}

const dot_above: u32 = 0x307;

/// Whether a dot above follows the character that ends before byte
/// `from` of `text`, past marks of classes other than 0 and 230
/// (`Before_Dot`).
fn beforeDot(unicode_base: *UnicodeBase, text: []const u8, from: usize) bool {
    var i = from;
    while (i < text.len) {
        const r = utf8.read(text[i..]);
        if (r.char == dot_above) return true;
        const class = unicode_base.CombiningClass(r.char);
        if (class == 0 or class == 230) return false;
        i += @max(1, r.length);
    }
    return false;
}

/// Whether a mark of class 230 follows before one of class 0
/// (`More_Above`).
fn moreAbove(unicode_base: *UnicodeBase, text: []const u8, from: usize) bool {
    var i = from;
    while (i < text.len) {
        const r = utf8.read(text[i..]);
        const class = unicode_base.CombiningClass(r.char);
        if (class == 230) return true;
        if (class == 0) return false;
        i += @max(1, r.length);
    }
    return false;
}

fn many(into: *[3]u32, chars: []const u32) []const u32 {
    @memcpy(into[0..chars.len], chars);
    return into[0..chars.len];
}

/// Turkish and Azeri (Unicode's SpecialCasing.txt for `tr` and `az`):
/// an `I` with a dot above after it a small `i`, the dot taken in
/// (`length`).
fn turkic(unicode_base: *UnicodeBase, t: css.TextTransform, text: []const u8, at: usize, char: u32, title: bool, length: *usize, into: *[3]u32) ?[]const u32 {
    switch (t.kind) {
        .uppercase => if (char == 'i') return one(0x130, into),
        .capitalize => if (title and char == 'i') return one(0x130, into),
        .lowercase => switch (char) {
            0x130 => return one('i', into),
            'I' => {
                if (dotAt(text, at + length.*)) {
                    length.* += 2;
                    return one('i', into);
                }
                return one(if (beforeDot(unicode_base, text, at + length.*)) 'i' else 0x131, into);
            },
            else => {},
        },
        else => {},
    }
    return null;
}

/// Lithuanian (Unicode's SpecialCasing.txt for `lt`): in capitals the
/// dot above a soft-dotted letter goes, taken in (`length`).
fn lithuanian(unicode_base: *UnicodeBase, t: css.TextTransform, text: []const u8, at: usize, char: u32, title: bool, length: *usize, into: *[3]u32) ?[]const u32 {
    switch (t.kind) {
        .uppercase, .capitalize => if ((t.kind == .uppercase or title) and unicode_base.IsSoftDotted(char) and dotAt(text, at + length.*)) {
            length.* += 2;
            const how: u32 = if (t.kind == .uppercase) unicode.UNICODE_UPPER else unicode.UNICODE_TITLE;
            return into[0..unicode_base.FullCase(char, how, into)];
        },
        .lowercase => switch (char) {
            0xCC => return many(into, &.{ 'i', dot_above, 0x300 }),
            0xCD => return many(into, &.{ 'i', dot_above, 0x301 }),
            0x128 => return many(into, &.{ 'i', dot_above, 0x303 }),
            'I', 'J', 0x12E => if (moreAbove(unicode_base, text, at + length.*)) {
                return many(into, &.{ unicode_base.LowerChar(char), dot_above });
            },
            else => {},
        },
        else => {},
    }
    return null;
}

// ICU's `GreekUpper` letter data.
const greek_vowel: u32 = 1 << 0;
const greek_accent: u32 = 1 << 1;
const greek_dialytika: u32 = 1 << 2;
const greek_ypogegrammeni: u32 = 1 << 3;
const greek_other: u32 = 1 << 4;
const greek_combining_dialytika: u32 = 1 << 5;

/// What a combining mark after a Greek letter adds to it (ICU's
/// `getDiacriticData`); 0 for any other character.
fn greekDiacritic(char: u32) u32 {
    return switch (char) {
        0x300, 0x301, 0x342, 0x302, 0x303, 0x311 => greek_accent,
        0x308 => greek_combining_dialytika,
        0x344 => greek_combining_dialytika | greek_accent,
        0x345 => greek_ypogegrammeni,
        0x304, 0x306, 0x313, 0x314, 0x343 => greek_other,
        else => 0,
    };
}

/// A Greek letter's capital without its marks and what its marks were
/// (`greek_*`), from its canonical decomposition; null for a character
/// that is no Greek letter.
fn greekLetter(unicode_base: *UnicodeBase, char: u32) ?struct { upper: u32, data: u32 } {
    if (!(char >= 0x370 and char <= 0x3FF) and !(char >= 0x1F00 and char <= 0x1FFF)) return null;
    var base = char;
    var data: u32 = 0;
    var steps: u32 = 0;
    while (steps < 4) : (steps += 1) {
        var parts: [2]u32 = undefined;
        const n = unicode_base.DecomposeChar(base, &parts);
        if (n == 0) break;
        if (n == 2) {
            const d = greekDiacritic(parts[1]);
            data |= if (d == greek_combining_dialytika) greek_dialytika else d;
        }
        base = parts[0];
    }
    // ΐ and ΰ: a dialytika with the tonos.
    const upper = unicode_base.UpperChar(base);
    if (upper < 0x391 or upper > 0x3A9) return if (base == char) null else .{ .upper = upper, .data = data };
    switch (upper) {
        0x391, 0x395, 0x397, 0x399, 0x39F, 0x3A5, 0x3A9 => data |= greek_vowel,
        else => {},
    }
    // A capital's ypogegrammeni written as a prosgegrammeni.
    if (char >= 0x1F88 and char <= 0x1FAF and (char & 0xF) >= 8) data |= greek_ypogegrammeni;
    if (char == 0x1FBC or char == 0x1FCC or char == 0x1FFC) data |= greek_ypogegrammeni;
    return .{ .upper = upper, .data = data };
}

/// The letter's data with the combining marks after it, from byte
/// `from` of `text`; `end` where they end, `iotas` how many
/// ypogegrammeni they hold.
fn greekMarksAfter(text: []const u8, from: usize, end: *usize, iotas: *usize) u32 {
    var data: u32 = 0;
    var i = from;
    while (i < text.len) {
        const r = utf8.read(text[i..]);
        const d = greekDiacritic(r.char);
        if (d == 0) break;
        data |= d;
        if (d == greek_ypogegrammeni) iotas.* += 1;
        i += @max(1, r.length);
    }
    end.* = i;
    return data;
}

/// Greek in capitals (ICU's `GreekUpper::toUpper`): character `char` at
/// byte `at` of `text`, the combining marks after it taken in
/// (`length`).
fn greekUpper(unicode_base: *UnicodeBase, text: []const u8, at: usize, char: u32, length: *usize, into: *[3]u32) ?[]const u32 {
    const letter = greekLetter(unicode_base, char) orelse return null;
    var upper = letter.upper;
    const precomposed_accent = letter.data & greek_accent != 0;
    var end: usize = 0;
    var iotas: usize = @intFromBool(letter.data & greek_ypogegrammeni != 0);
    var data = letter.data | greekMarksAfter(text, at + length.*, &end, &iotas);
    length.* = end - at;
    // A dialytika where the vowel before lost an accent of its own.
    if (data & greek_vowel != 0 and (upper == 0x399 or upper == 0x3A5)) {
        if (accentedVowelBefore(unicode_base, text, at)) data |= greek_dialytika;
    }
    var n: usize = 0;
    var add_tonos = false;
    const ypogegrammeni = data & greek_ypogegrammeni != 0;
    if (upper == 0x397 and data & greek_accent != 0 and !ypogegrammeni and !casedBefore(unicode_base, text, at) and !casedAfter(unicode_base, text, at + length.*)) {
        // A disjunctive `ή` keeps its tonos.
        if (precomposed_accent) upper = 0x389 else add_tonos = true;
    } else if (data & greek_dialytika != 0) {
        if (upper == 0x399) {
            upper = 0x3AA;
            data &= ~(greek_dialytika | greek_combining_dialytika);
        } else if (upper == 0x3A5) {
            upper = 0x3AB;
            data &= ~(greek_dialytika | greek_combining_dialytika);
        }
    }
    into[n] = upper;
    n += 1;
    if (data & (greek_dialytika | greek_combining_dialytika) != 0) {
        into[n] = 0x308;
        n += 1;
    }
    if (add_tonos) {
        into[n] = 0x301;
        n += 1;
    }
    // Each ypogegrammeni a capital iota after the letter.
    while (iotas > 0 and n < 3) : (iotas -= 1) {
        into[n] = 0x399;
        n += 1;
    }
    return into[0..n];
}

/// Whether the letter before byte `at` of `text` is a Greek vowel that
/// had an accent and no dialytika.
fn accentedVowelBefore(unicode_base: *UnicodeBase, text: []const u8, at: usize) bool {
    var end = at;
    var marks: u32 = 0;
    while (end > 0) {
        const last = utf8.readLast(text[0..end]);
        end -= last.length;
        const d = greekDiacritic(last.char);
        if (d != 0) {
            marks |= d;
            continue;
        }
        const letter = greekLetter(unicode_base, last.char) orelse return false;
        const data = letter.data | marks;
        return data & greek_vowel != 0 and data & greek_accent != 0 and data & (greek_dialytika | greek_combining_dialytika) == 0;
    }
    return false;
}

fn casedBefore(unicode_base: *UnicodeBase, text: []const u8, at: usize) bool {
    var end = at;
    while (end > 0) {
        const last = utf8.readLast(text[0..end]);
        end -= last.length;
        if (unicode_base.IsCaseIgnorable(last.char)) continue;
        return unicode_base.IsCased(last.char);
    }
    return false;
}

fn casedAfter(unicode_base: *UnicodeBase, text: []const u8, from: usize) bool {
    var i = from;
    while (i < text.len) {
        const r = utf8.read(text[i..]);
        i += @max(1, r.length);
        if (unicode_base.IsCaseIgnorable(r.char)) continue;
        return unicode_base.IsCased(r.char);
    }
    return false;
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
/// word, where it is not in title case already (`titled`). Appended to
/// `marks`, in order.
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
                if (at >= tail.len and !titled(unicode_base, char)) try marks.append(m, @intCast(at - tail.len));
                break;
            }
            at = unicode_base.ClusterEnd(joined.ptr, end, at);
        }
    }
}

/// Whether `char` is in title case already: a capital or title case
/// letter that is its own title case - not `Ǆ`, whose is `ǅ`, as Chrome
/// 159 capitalizes it (since 1.76).
fn titled(unicode_base: *UnicodeBase, char: u32) bool {
    switch (unicode_base.CharClass(char)) {
        .upper, .title => {},
        else => return false,
    }
    var into: [3]u32 = undefined;
    return unicode_base.FullCase(char, unicode.UNICODE_TITLE, &into) == 1 and into[0] == char;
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
