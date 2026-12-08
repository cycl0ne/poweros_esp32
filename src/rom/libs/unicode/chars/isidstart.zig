// SPDX-License-Identifier: MPL-2.0
//! IsIdStart: whether a character may start an identifier.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const sets = @import("../sets/_sets.zig");

/// Whether a character may start an identifier.
///
/// SYNOPSIS:
/// ```zig
/// fn IsIdStart(ub: *UnicodeBase, char: u32) bool
/// ```
///
/// SINCE: 1.3. LVO -116.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// True for a character Unicode's ID_Start holds: the letters, the
/// letter numbers (`Ⅻ`), and the few kept for what they were before.
///
/// BEHAVIOR:
/// DerivedCoreProperties.txt's ID_Start, which keeps every character it
/// holds in every later version.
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
/// A pattern's group names and a script's names are made of them. On
/// the ESP32s, whose ROM has no property tables, it is a letter of
/// `CharClass` (of a case or of none).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `IsIdContinue`, `CharClass`, `GetCharSet`
///
/// EXAMPLES:
/// ```zig
/// if (!ub.IsIdStart(first)) return error.NoName;
/// ```
pub fn IsIdStart(_: *UnicodeBase, char: u32) bool {
    if (!unicode_base.property_tables) return switch (tables.class(char)) {
        unicode.Class.upper, unicode.Class.lower, unicode.Class.title, unicode.Class.letter => true,
        else => false,
    };
    return sets.holds(@intFromEnum(sets.Binary.id_start), char);
}
