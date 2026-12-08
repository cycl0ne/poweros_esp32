// SPDX-License-Identifier: MPL-2.0
//! CombiningClass: the order a mark is sorted in among the marks of a
//! letter.

const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const normal = @import("../normal/_normal.zig");

/// The order a mark is sorted in among the marks of a letter.
///
/// SYNOPSIS:
/// ```zig
/// fn CombiningClass(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.3. LVO -132.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// Unicode's Canonical_Combining_Class, 0 to 254: 0 for a character
/// that starts a cluster of its own and for most marks written beside a
/// letter; 220 for a mark below, 230 for one above, 1 for one drawn
/// through, 9 for a virama, and the numbers of their own of Hebrew's and
/// Arabic's points.
///
/// BEHAVIOR:
/// UnicodeData.txt's fourth field, the classes found by halves among
/// the places they change.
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
/// Two marks whose classes are not 0 and differ are put in the order of
/// their classes when a text is brought to a normal form; marks of one
/// class keep theirs, so a mark above that comes first stays nearest
/// the letter. On the ESP32s, whose ROM has no property tables, it is 0.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ComposeChars`, `CharClass`
///
/// EXAMPLES:
/// ```zig
/// const above = ub.CombiningClass(0x301) == 230; // the acute accent
/// ```
pub fn CombiningClass(_: *UnicodeBase, char: u32) u32 {
    if (!unicode_base.property_tables) return 0;
    return normal.combiningClass(char);
}
