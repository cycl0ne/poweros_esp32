// SPDX-License-Identifier: MPL-2.0
//! BaseLetter: the letter a letter with marks is written on.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// The letter a letter with marks is written on.
///
/// SYNOPSIS:
/// ```zig
/// fn BaseLetter(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -68.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// The letter `char` is with its marks taken off - `A` for `Ā`, `α` for
/// `ἀ`, `Å` for `Ǻ` -, or 0 for a character that is no Latin, Greek or
/// Cyrillic letter of the BMP with marks.
///
/// BEHAVIOR:
/// One step: the first code point of the canonical decomposition, or for
/// a letter with none, the letter its name is followed by " WITH ..."
/// (`Ħ`, `ł`, `Ґ`). Asked again of the answer, it goes on to the bare
/// letter.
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
/// What a font that lacks a letter draws instead.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ComposeChars`
///
/// EXAMPLES:
/// ```zig
/// var letter = char;
/// while (letter != 0 and !has(font, letter)) letter = ub.BaseLetter(letter);
/// ```
pub fn BaseLetter(_: *UnicodeBase, char: u32) u32 {
    return tables.base(char) orelse 0;
}
