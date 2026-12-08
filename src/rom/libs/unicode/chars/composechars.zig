// SPDX-License-Identifier: MPL-2.0
//! ComposeChars: the character two characters compose to.

const sdk = @import("sdk");
const tables = sdk.utility.unicode;
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// The character two characters compose to.
///
/// SYNOPSIS:
/// ```zig
/// fn ComposeChars(ub: *UnicodeBase, first: u32, second: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -76.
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
/// Unicode's canonical pairs of the BMP, without the exclusions,
/// searched by halves. A letter with two marks is made a mark at a time:
/// the answer asked again with the next.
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
/// A keymap's dead keys and a font that lacks the mark are what ask.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `BaseLetter`
///
/// EXAMPLES:
/// ```zig
/// const one = ub.ComposeChars(letter, mark);
/// if (one != 0) letter = one;
/// ```
pub fn ComposeChars(_: *UnicodeBase, first: u32, second: u32) u32 {
    return tables.compose(first, second) orelse 0;
}
