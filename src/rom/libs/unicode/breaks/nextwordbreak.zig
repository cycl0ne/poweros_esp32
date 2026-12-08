// SPDX-License-Identifier: MPL-2.0
//! NextWordBreak: the next place a word begins or ends at.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;

/// The next place a word begins or ends at.
///
/// SYNOPSIS:
/// ```zig
/// fn NextWordBreak(ub: *UnicodeBase, breaker: *unicode.WordBreaker, at: *usize) bool
/// ```
///
/// SINCE: 1.0. LVO -100.
///
/// INPUTS:
/// - `breaker`: where the walk is: `text` set by the caller, every other
///   field left as it starts.
/// - `at`: where the answer goes.
///
/// RESULT:
/// True with `at` set to the next place a word begins or ends at, the
/// end of the text the last; false after the end.
///
/// BEHAVIOR:
/// Unicode's word boundaries (UAX #29): a word of letters with the
/// apostrophes and points inside it, a number with its separators, a run
/// of katakana, pictographs a joiner makes one, each space and each
/// punctuation mark a piece of its own. Each call reads on from where the
/// last stopped. A byte that is no UTF-8 is read as U+FFFD.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads the text and constant tables and writes
///   `breaker` and `at`.
/// - Locks: none needed; one walk is one task's.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; `breaker` and `at` are the caller's.
///
/// NOTES:
/// What a double click selects, and where a word for capitalizing
/// begins.
/// On the ESP32s, whose ROM has not the word break tables, it answers
/// false at once.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NextLineBreak`
///
/// EXAMPLES:
/// ```zig
/// var breaker: sdk.unicode.WordBreaker = .{ .text = text };
/// var at: usize = undefined;
/// while (ub.NextWordBreak(&breaker, &at)) { ... } // 5, 6, 10, 11 of "Don't stop."
/// ```
pub fn NextWordBreak(_: *UnicodeBase, breaker: *unicode.WordBreaker, at: *usize) bool {
    if (!unicode_base.layout_tables) return false;
    if (tables.nextWordBreak(breaker)) |found| {
        at.* = found;
        return true;
    }
    return false;
}
