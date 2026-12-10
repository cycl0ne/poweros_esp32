// SPDX-License-Identifier: MPL-2.0
//! IsCased: whether a character is cased.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const unicode = sdk.unicode;

/// Whether a character is cased.
///
/// SYNOPSIS:
/// ```zig
/// fn IsCased(ub: *UnicodeBase, char: u32) bool
/// ```
///
/// SINCE: 1.0. LVO -40.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// True for a letter of upper, lower or title case, and for one written
/// as one - `ª`, `ⓐ`, the modifier letter `ʰ`; false for the rest.
///
/// BEHAVIOR:
/// Unicode's Cased property (DerivedCoreProperties.txt), as sorted
/// ranges searched by halves.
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
/// With `IsCaseIgnorable`, what tells where a word's last letter is - the
/// end of a word a capital sigma is lowered at. On the ESP32s, whose ROM
/// has not the property, it is the letters of upper, lower and title
/// case (`CharClass`).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `IsCaseIgnorable`, `IsFinalSigma`
///
/// EXAMPLES:
/// ```zig
/// if (!ub.IsCased(char)) return false;
/// ```
pub fn IsCased(_: *UnicodeBase, char: u32) bool {
    if (!unicode_base.layout_tables) return switch (tables.class(char)) {
        unicode.Class.upper, unicode.Class.lower, unicode.Class.title => true,
        else => false,
    };
    return tables.cased(char);
}
