// SPDX-License-Identifier: MPL-2.0
//! CharJoining: how a character joins its neighbours.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const chars = @import("_chars.zig");

/// How a character joins its neighbours.
///
/// SYNOPSIS:
/// ```zig
/// fn CharJoining(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.6. LVO -148.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// `UNICODE_JOIN_NONE`; `_RIGHT`, joining the character before it (on
/// the right, in a script read from right to left); `_LEFT`, the one
/// after it; `_DUAL`, both; `_CAUSING`, making the ones round it join,
/// without forms of its own (the zero width joiner, tatweel);
/// `_TRANSPARENT`, passed over as a mark on a letter is. And Syriac's
/// letters that join on the right and take forms of their own by what
/// comes before them: `_ALAPH`, `_DALATH_RISH`.
///
/// BEHAVIOR:
/// ArabicShaping.txt's Joining_Type, its Joining_Group for Alaph,
/// Dalath and Rish, found by halves among the places it changes. A
/// character the file leaves out is transparent where it is a mark
/// (Mn, Me) or a format character (Cf), and joins none otherwise.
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
/// The letters of Arabic, Syriac, N'Ko, Mongolian and the other scripts
/// that join take an initial, medial, final or isolated form by how they
/// and their neighbours join: truetypeshaping.library gives each letter
/// its form by it. On the ESP32s, whose ROM has no property tables, it
/// is `UNICODE_JOIN_NONE`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CharScript`, `CharClass`
///
/// EXAMPLES:
/// ```zig
/// const both = ub.CharJoining(0x628) == sdk.unicode.UNICODE_JOIN_DUAL; // beh
/// ```
pub fn CharJoining(_: *UnicodeBase, char: u32) u32 {
    if (!unicode_base.property_tables) return unicode.UNICODE_JOIN_NONE;
    return chars.joiningOf(char);
}
