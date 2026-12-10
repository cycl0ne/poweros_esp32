// SPDX-License-Identifier: MPL-2.0
//! CharScript: the script a character is written in.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const chars = @import("_chars.zig");

/// The script a character is written in.
///
/// SYNOPSIS:
/// ```zig
/// fn CharScript(ub: *UnicodeBase, char: u32, how: u32) u32
/// ```
///
/// SINCE: 1.6. LVO -144.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
/// - `how`: `UNICODE_SCRIPT`, or `UNICODE_SCRIPT_NEIGHBOURS` for a code
///   point of no script known read as its neighbours are.
///
/// RESULT:
/// The script's four letters of ISO 15924 in a u32, the first in the
/// top byte: 0x4C61746E (`Latn`) for `a`, `Arab`, `Deva`. Three are no
/// writing system's: `SCRIPT_COMMON` (`Zyyy`) for what every script uses
/// - digits, punctuation, spaces -, `SCRIPT_INHERITED` (`Zinh`) for the
/// marks that take the script of the letter they sit on, and
/// `SCRIPT_UNKNOWN` (`Zzzz`) for a code point Unicode gives no script.
///
/// BEHAVIOR:
/// Scripts.txt's Script property, found by halves among the places it
/// changes. With `UNICODE_SCRIPT_NEIGHBOURS` a code point of no script -
/// the private use areas, what is not assigned yet - has the script of
/// the characters on both sides of its stretch where that is one
/// script, and `Zyyy` where it is not: a character a later version of
/// Unicode adds to a block is read as its neighbours are. Any other
/// `how` is `UNICODE_SCRIPT`.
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
/// What splits a text into the stretches a font's lookups of one script
/// are applied to: truetypeshaping.library asks with
/// `UNICODE_SCRIPT_NEIGHBOURS`, a mark (`Zinh`) and what every script
/// uses (`Zyyy`) going with the stretch they are in. A font lists a
/// script under the letters in small type (`latn`), some under tags of
/// their own. The characters a script uses besides its own (Script_
/// Extensions) are `GetCharSet("scx", ...)`'s. On the ESP32s, whose ROM
/// has no property tables, it is `Zzzz`, or `Zyyy` with
/// `UNICODE_SCRIPT_NEIGHBOURS`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CharJoining`, `CharBidi`, `GetCharSet`
///
/// EXAMPLES:
/// ```zig
/// const arabic = ub.CharScript(0x627, sdk.unicode.UNICODE_SCRIPT) == 0x41726162; // "Arab"
/// ```
pub fn CharScript(_: *UnicodeBase, char: u32, how: u32) u32 {
    const neighbours = how == unicode.UNICODE_SCRIPT_NEIGHBOURS;
    if (!unicode_base.property_tables) return if (neighbours) unicode.SCRIPT_COMMON else unicode.SCRIPT_UNKNOWN;
    return chars.scriptOf(char, neighbours);
}
