// SPDX-License-Identifier: MPL-2.0
//! NextLineBreak: the next place a line may break at.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;

/// The next place a line may break at.
///
/// SYNOPSIS:
/// ```zig
/// fn NextLineBreak(ub: *UnicodeBase, breaker: *unicode.LineBreaker, place: *unicode.LineBreak) bool
/// ```
///
/// SINCE: 1.0. LVO -96.
///
/// INPUTS:
/// - `breaker`: where the walk is: `text` and `tailoring` set by the
///   caller, every other field left as it starts.
/// - `place`: where the answer goes.
///
/// RESULT:
/// True with `place` set: the byte the next line would start at, and
/// whether it must start there - after a line feed, a carriage return, a
/// next line, a line or paragraph separator, a form feed or a vertical
/// tab, and at the end of the text. False after the end.
///
/// BEHAVIOR:
/// Unicode's line breaking algorithm (UAX #14), tailored as CSS asks -
/// `line-break`'s strictness, `word-break`, whether a soft hyphen breaks.
/// Each call reads on from where the last stopped. A byte that is no UTF-8
/// is read as U+FFFD.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads the text and constant tables and writes
///   `breaker` and `place`.
/// - Locks: none needed; one walk is one task's.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; `breaker` and `place` are the caller's.
///
/// NOTES:
/// The text is read where it is: it stays the caller's and unchanged
/// until the walk is done.
/// On the ESP32s, whose ROM has not the line break tables, it answers
/// false at once.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NextWordBreak`, `ClusterEnd`
///
/// EXAMPLES:
/// ```zig
/// var breaker: sdk.unicode.LineBreaker = .{ .text = text, .tailoring = .{} };
/// var place: sdk.unicode.LineBreak = undefined;
/// while (ub.NextLineBreak(&breaker, &place)) { ... } // 2, 8, 12 of "A dog's day."
/// ```
pub fn NextLineBreak(_: *UnicodeBase, breaker: *unicode.LineBreaker, place: *unicode.LineBreak) bool {
    if (!unicode_base.layout_tables) return false;
    if (tables.nextLineBreak(breaker)) |found| {
        place.* = found;
        return true;
    }
    return false;
}
