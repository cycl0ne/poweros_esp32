// SPDX-License-Identifier: MIT
//! Hyphenate: where a word may be broken with a hyphen, in a language.

const std = @import("std");
const sdk = @import("sdk");
const hyphenation = sdk.locale.hyphenation;
const _base = @import("../locale_base.zig");
const _hyphenate = @import("_hyphenate.zig");
const LocaleBase = _base.LocaleBase;

/// Where a word may be broken with a hyphen, in a language.
///
/// SYNOPSIS:
/// ```zig
/// fn Hyphenate(lb: *LocaleBase, language: [*:0]const u8, word: [*]const u8, length: u32, points: [*]u8, before: u32, after: u32) u32
/// ```
///
/// SINCE: 1.10. LVO -124.
///
/// INPUTS:
/// - `language` - the word's language as a page or a document names it,
///   a BCP 47 tag (`de`, `de-CH`, `en-GB`); case does not count.
/// - `word` - the word, UTF-8, its letters alone: no space, no
///   punctuation around it.
/// - `length` - its bytes.
/// - `points` - `length` bytes to set.
/// - `before`, `after` - the fewest letters a hyphen leaves before it and
///   after it; 0 for the language's own (two before, two after in German,
///   three after in English).
///
/// RESULT:
/// The number of places it may break at: `points[i]` is 1 where it may
/// before byte `i`, and every other of the `length` is 0. 0 where the
/// language has no patterns, the word has a character they have no
/// letter for or more than 62 letters (Chrome's most), or the patterns
/// cannot be read now (below).
///
/// BEHAVIOR:
/// The patterns are Liang's, as TeX hyphenates by them: hyph-utf8's sets
/// for German - the spelling of 1996, the traditional one and the Swiss
/// one - and English - British and American -, in
/// `LOCALE:Hyphenation/`, which the 64-bit disks have. A language takes
/// the set Chrome takes for it: the tag's last subtag dropped until a
/// set is named or given for it - German the 1996 spelling, `de-1901`
/// the traditional one, `de-CH-1901` and `de-LI-1901` the Swiss one;
/// `en` alone, and English where the United States' spelling is used
/// (`en-US`, `en-PR`, ...), the American one, any other English the
/// British one (`locale.hyphenation.setOf`). So `de-CH` breaks as `de`.
///
/// A capital is the same letter as a small one. A set's exceptions -
/// words its patterns break wrongly - break as they are written.
///
/// A set is read the first time a language asks for it, and kept; only
/// a process reads files, and a task that is none gets 0 for a set not
/// read yet. A set that is not there, or no set, is not looked for again
/// until memory has run short.
///
/// CONTEXT:
/// - Waits: yes, on the library's lock, and on the disk the first time
///   a set is asked for.
/// - Interrupts: no.
/// - Locks: the library's, not held over the file read.
/// - Process: a Task will do for a set read already.
///
/// OWNERSHIP:
/// `points` is the caller's; the library keeps nothing of the call.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `LanguageCode`, `sdk.locale.hyphenation`
///
/// EXAMPLES:
/// ```zig
/// var points: [64]u8 = undefined;
/// const word = "Silbentrennung";
/// if (lb.Hyphenate("de", word, word.len, &points, 0, 0) > 0) {
///     // points[3], points[6] and points[10]: Sil-ben-tren-nung
/// }
/// ```
pub fn Hyphenate(lb: *LocaleBase, language: [*:0]const u8, word: [*]const u8, length: u32, points: [*]u8, before: u32, after: u32) u32 {
    @memset(points[0..length], 0);
    const set = hyphenation.setOf(std.mem.span(language)) orelse return 0;
    const index = hyphenation.find(set) orelse return 0;
    const patterns = _hyphenate.take(lb, index) orelse return 0;
    defer _hyphenate.release(lb);
    return patterns.hyphenate(word[0..length], points[0..length], before, after);
}
