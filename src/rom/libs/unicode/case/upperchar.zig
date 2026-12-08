// SPDX-License-Identifier: MPL-2.0
//! UpperChar: a character's simple upper case.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// A character's simple upper case.
///
/// SYNOPSIS:
/// ```zig
/// fn UpperChar(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -24.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// Its upper case, one character - `Ä` for `ä`, `Σ` for `ς`; `char`
/// itself where it has none, `ß` among them, whose upper case is two
/// characters.
///
/// BEHAVIOR:
/// UnicodeData.txt's simple upper case mapping, from the same runs as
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
/// A text written in capitals takes the full case (`FullCase`), which
/// makes `SS` of `ß`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FullCase`, `LowerChar`, `TitleChar`, `FoldChar`
///
/// EXAMPLES:
/// ```zig
/// const capital = ub.UpperChar(letter);
/// ```
pub fn UpperChar(_: *UnicodeBase, char: u32) u32 {
    return tables.upper(char);
}
