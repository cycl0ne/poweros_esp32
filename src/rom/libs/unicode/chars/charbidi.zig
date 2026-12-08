// SPDX-License-Identifier: MPL-2.0
//! CharBidi: a character's class in the bidirectional algorithm.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const chars = @import("_chars.zig");

/// A character's class in the bidirectional algorithm.
///
/// SYNOPSIS:
/// ```zig
/// fn CharBidi(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.6. LVO -152.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// Its Bidi_Class, `UNICODE_BIDI_L` to `UNICODE_BIDI_PDI`: strong left
/// to right (`L`), right to left (`R`) and Arabic (`AL`); European
/// numbers (`EN`), their separators (`ES`) and terminators (`ET`);
/// Arabic numbers (`AN`); the separators numbers share (`CS`); marks
/// (`NSM`); what the algorithm passes over (`BN`); paragraph and segment
/// separators (`B`, `S`); white space (`WS`); the other neutrals
/// (`ON`); the embeddings, overrides and isolates and their ends.
///
/// BEHAVIOR:
/// DerivedBidiClass.txt, its defaults for the code points no line names
/// among them - `R` in the blocks of Hebrew and the other scripts read
/// from right to left, `AL` in Arabic's, `ET` in the currency symbols'
/// block, `L` everywhere else -, found by halves among the places the
/// class changes.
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
/// truetypeshaping.library's `BidiLevels` runs Unicode's bidirectional
/// algorithm (UAX #9) on these classes; a program that wants the levels
/// of a text asks it, not this. On the ESP32s, whose ROM has no
/// property tables, it is `UNICODE_BIDI_L`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `BracketPair`, `MirrorChar`, `CharScript`
///
/// EXAMPLES:
/// ```zig
/// const hebrew = ub.CharBidi(0x5D0) == sdk.unicode.UNICODE_BIDI_R; // alef
/// ```
pub fn CharBidi(_: *UnicodeBase, char: u32) u32 {
    if (!unicode_base.property_tables) return unicode.UNICODE_BIDI_L;
    return chars.bidiOf(char);
}
