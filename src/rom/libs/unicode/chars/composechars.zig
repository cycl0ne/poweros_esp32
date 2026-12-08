// SPDX-License-Identifier: MPL-2.0
//! ComposeChars: the character two characters compose to.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const normal = @import("../normal/_normal.zig");

/// The character two characters compose to.
///
/// SYNOPSIS:
/// ```zig
/// fn ComposeChars(ub: *UnicodeBase, first: u32, second: u32) u32
/// ```
///
/// SINCE: 1.0, every pair on the 64-bit machines since 1.6. LVO -76.
///
/// INPUTS:
/// - `first`: a character.
/// - `second`: the mark or the character after it.
///
/// RESULT:
/// The one character the two are put together as - `é` for `e` and
/// U+0301, `が` for `か` and U+3099 -, or 0 for two that make none.
///
/// BEHAVIOR:
/// Unicode's canonical pairs, without the exclusions and without a pair
/// whose character or first has a combining class, searched by halves:
/// on the 64-bit machines every pair - those past the BMP, and Hangul's
/// syllables of two and three jamo, counted out -, the pairs the normal
/// forms are made with; on the ESP32s the pairs of the BMP. A letter
/// with two marks is made a mark at a time: the answer asked again with
/// the next.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads constant tables and nothing else.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// A keymap's dead keys, a font that lacks the mark and the shaping of
/// a text in a font that has the one character are what ask.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DecomposeChar`, `BaseLetter`, `NormalizeText`
///
/// EXAMPLES:
/// ```zig
/// const one = ub.ComposeChars(letter, mark);
/// if (one != 0) letter = one;
/// ```
pub fn ComposeChars(_: *UnicodeBase, first: u32, second: u32) u32 {
    if (unicode_base.property_tables) return normal.composed(first, second) orelse 0;
    return tables.compose(first, second) orelse 0;
}
