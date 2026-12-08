// SPDX-License-Identifier: MPL-2.0
//! IsIdContinue: whether a character may go on in an identifier.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const sets = @import("../sets/_sets.zig");

/// Whether a character may go on in an identifier.
///
/// SYNOPSIS:
/// ```zig
/// fn IsIdContinue(ub: *UnicodeBase, char: u32) bool
/// ```
///
/// SINCE: 1.3. LVO -120.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// True for a character Unicode's ID_Continue holds: ID_Start's, and
/// the marks, the decimal digits and the connecting punctuation (`_`).
///
/// BEHAVIOR:
/// DerivedCoreProperties.txt's ID_Continue, which keeps every character
/// it holds in every later version.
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
/// On the ESP32s, whose ROM has no property tables, it is a letter, a
/// mark or a digit of `CharClass`, or `_`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `IsIdStart`, `CharClass`, `GetCharSet`
///
/// EXAMPLES:
/// ```zig
/// while (at < length and ub.IsIdContinue(chars[at])) at += 1;
/// ```
pub fn IsIdContinue(_: *UnicodeBase, char: u32) bool {
    if (!unicode_base.property_tables) return char == '_' or switch (tables.class(char)) {
        unicode.Class.upper, unicode.Class.lower, unicode.Class.title, unicode.Class.letter, unicode.Class.mark, unicode.Class.digit => true,
        else => false,
    };
    return sets.holds(@intFromEnum(sets.Binary.id_continue), char);
}
