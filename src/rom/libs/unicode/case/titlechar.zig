// SPDX-License-Identifier: MPL-2.0
//! TitleChar: a character's simple title case.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// A character's simple title case.
///
/// SYNOPSIS:
/// ```zig
/// fn TitleChar(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -32.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// Its title case, one character: `ǅ` for `ǆ` and `Ǆ`, the upper case for
/// the letters that are one letter; `char` itself where it has none.
///
/// BEHAVIOR:
/// UnicodeData.txt's simple title case mapping, from the same runs as
/// `FoldChar`.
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
/// What the first letter of a word is written as when only that one is
/// capital.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FullCase`, `UpperChar`
///
/// EXAMPLES:
/// ```zig
/// into[0] = ub.TitleChar(first);
/// ```
pub fn TitleChar(_: *UnicodeBase, char: u32) u32 {
    return tables.title(char);
}
