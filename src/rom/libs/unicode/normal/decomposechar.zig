// SPDX-License-Identifier: MPL-2.0
//! DecomposeChar: the one or two characters a character is canonically,
//! a step.

const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const normal = @import("_normal.zig");

/// The one or two characters a character is canonically, a step of its
/// decomposition.
///
/// SYNOPSIS:
/// ```zig
/// fn DecomposeChar(ub: *UnicodeBase, char: u32, into: *[2]u32) u32
/// ```
///
/// SINCE: 1.6. LVO -160.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
/// - `into`: where the characters go.
///
/// RESULT:
/// How many characters `char` is: 2 - `e` and U+0301 for `é`, `ç` and
/// U+0301 for `ḉ` -; 1 for one that is another alone (`K` for the
/// Kelvin sign, U+212A), `into[1]` 0; 0 for a character that is no
/// others, `into` as it was.
///
/// BEHAVIOR:
/// UnicodeData.txt's canonical decomposition, one step: a part may be
/// taken apart again, asked in turn. A syllable of Hangul is counted
/// out: one of three jamo is the syllable of the first two and the
/// last, one of two its two jamo. Searched by halves.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads constant tables and nothing else.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; `into` is the caller's.
///
/// NOTES:
/// A step at a time is what a font asks for: the shaping draws `ḉ` as
/// `ç` and the acute where the font has those, and takes `ç` apart too
/// only where it has not. A text brought to a normal form whole is
/// `NormalizeText`'s. On the ESP32s, whose ROM has no property tables,
/// it is 0.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ComposeChars`, `NormalizeText`, `CombiningClass`, `BaseLetter`
///
/// EXAMPLES:
/// ```zig
/// var parts: [2]u32 = undefined;
/// const count = ub.DecomposeChar(0xE9, &parts); // 2: 'e', 0x301
/// ```
pub fn DecomposeChar(_: *UnicodeBase, char: u32, into: *[2]u32) u32 {
    if (!unicode_base.property_tables) return 0;
    return normal.partsOf(char, into);
}
