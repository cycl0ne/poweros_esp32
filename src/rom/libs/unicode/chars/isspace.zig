// SPDX-License-Identifier: MPL-2.0
//! IsSpace: whether a character is white space.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const sets = @import("../sets/_sets.zig");

/// Whether a character is white space.
///
/// SYNOPSIS:
/// ```zig
/// fn IsSpace(ub: *UnicodeBase, char: u32) bool
/// ```
///
/// SINCE: 1.3. LVO -124.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// True for a character Unicode's White_Space holds: TAB to CR, the
/// space, U+0085, the no-break space, the spaces of U+2000 to U+200A,
/// the line and paragraph separators and the ideographic space among
/// them.
///
/// BEHAVIOR:
/// PropList.txt's White_Space. The joiners and the zero-width space are
/// none: they are format characters.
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
/// On the ESP32s, whose ROM has no property tables, it is a space or a
/// separator of `CharClass`, or TAB to CR.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CharClass`, `GetCharSet`
///
/// EXAMPLES:
/// ```zig
/// while (at < length and ub.IsSpace(chars[at])) at += 1;
/// ```
pub fn IsSpace(_: *UnicodeBase, char: u32) bool {
    if (!unicode_base.property_tables) return (char >= 0x09 and char <= 0x0D) or switch (tables.class(char)) {
        unicode.Class.space, unicode.Class.separator => true,
        else => false,
    };
    return sets.holds(@intFromEnum(sets.Binary.white_space), char);
}
