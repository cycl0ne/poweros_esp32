// SPDX-License-Identifier: MPL-2.0
//! CharClass: what a character is.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// What a character is.
///
/// SYNOPSIS:
/// ```zig
/// fn CharClass(ub: *UnicodeBase, char: u32) unicode.Class
/// ```
///
/// SINCE: 1.0. LVO -52.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// Its class by its general category: a letter of a case or of none, a
/// mark, a digit, another number, punctuation - opening, a dash, other -,
/// a symbol, a space, a line or paragraph separator, a control, a format
/// character, one for private use; `.unassigned` for a code point Unicode
/// gives no character, for half of a UTF-16 pair and past U+10FFFF.
///
/// BEHAVIOR:
/// The code points where the class changes, sorted, searched for the last
/// at or before `char`; the capitals and small letters that alternate
/// (`Ā ā Ă ă ...`) are one entry.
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
/// locale.library's `IsAlpha`, `IsUpper` and the rest are made from it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CharWidth`, `CharEmoji`
///
/// EXAMPLES:
/// ```zig
/// if (ub.CharClass(char) == .mark) continue;
/// ```
pub fn CharClass(_: *UnicodeBase, char: u32) unicode.Class {
    return tables.class(char);
}
