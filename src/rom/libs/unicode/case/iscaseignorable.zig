// SPDX-License-Identifier: MPL-2.0
//! IsCaseIgnorable: whether a character is passed over in finding a word's end.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const unicode = sdk.unicode;

/// Whether a character is passed over in finding a word's end.
///
/// SYNOPSIS:
/// ```zig
/// fn IsCaseIgnorable(ub: *UnicodeBase, char: u32) bool
/// ```
///
/// SINCE: 1.0. LVO -44.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// True for a character passed over between cased ones in finding the end
/// of a word: a mark, a format character, a modifier, the apostrophe, the
/// full stop, the colon; false for the rest.
///
/// BEHAVIOR:
/// Unicode's Case_Ignorable property (DerivedCoreProperties.txt), as
/// sorted ranges searched by halves.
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
/// On the ESP32s, whose ROM has not the property, it is the marks and the
/// format characters (`CharClass`).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `IsCased`, `IsFinalSigma`
///
/// EXAMPLES:
/// ```zig
/// while (at > 0 and ub.IsCaseIgnorable(before[at - 1])) at -= 1;
/// ```
pub fn IsCaseIgnorable(_: *UnicodeBase, char: u32) bool {
    if (!unicode_base.layout_tables) return switch (tables.class(char)) {
        unicode.Class.mark, unicode.Class.format => true,
        else => false,
    };
    return tables.caseIgnorable(char);
}
