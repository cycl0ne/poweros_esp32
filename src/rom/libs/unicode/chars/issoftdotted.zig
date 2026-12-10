// SPDX-License-Identifier: MPL-2.0
//! IsSoftDotted: whether a character's dot goes when a mark is put above it.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const sets = @import("../sets/_sets.zig");

/// Whether a character's dot goes when a mark is put above it.
///
/// SYNOPSIS:
/// ```zig
/// fn IsSoftDotted(ub: *UnicodeBase, char: u32) bool
/// ```
///
/// SINCE: 1.3. LVO -128.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// True for a character Unicode's Soft_Dotted holds: `i`, `j`, and the
/// letters written with their dot (`į`, `ɨ`, `ⅈ`).
///
/// BEHAVIOR:
/// PropList.txt's Soft_Dotted.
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
/// An `i` with an accent above is drawn without its dot. On the ESP32s,
/// whose ROM has no property tables, it is `i` and `j`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CombiningClass`, `GetCharSet`
///
/// EXAMPLES:
/// ```zig
/// const dotless = ub.IsSoftDotted(letter) and ub.CombiningClass(mark) == 230;
/// ```
pub fn IsSoftDotted(_: *UnicodeBase, char: u32) bool {
    if (!unicode_base.property_tables) return char == 'i' or char == 'j';
    return sets.holds(@intFromEnum(sets.Binary.soft_dotted), char);
}
