// SPDX-License-Identifier: MPL-2.0
//! BracketPair: whether a character opens or closes a pair of brackets,
//! and the one it pairs with.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const chars = @import("_chars.zig");

/// Whether a character opens or closes a pair of brackets, and the one
/// it pairs with.
///
/// SYNOPSIS:
/// ```zig
/// fn BracketPair(ub: *UnicodeBase, char: u32, other: *u32) u32
/// ```
///
/// SINCE: 1.6. LVO -156.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
/// - `other`: where the bracket it pairs with goes.
///
/// RESULT:
/// `UNICODE_BRACKET_OPEN` for one that opens a pair, `other` the one
/// that closes it (`)` for `(`); `UNICODE_BRACKET_CLOSE` for one that
/// closes, `other` the one that opens it; `UNICODE_BRACKET_NONE`, and
/// `other` 0, for any other character.
///
/// BEHAVIOR:
/// BidiBrackets.txt's Bidi_Paired_Bracket and Bidi_Paired_Bracket_Type:
/// the opening ones found by halves, a closing one among them in turn.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads constant tables and nothing else.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; `other` is the caller's.
///
/// NOTES:
/// The bidirectional algorithm gives the brackets of a pair one
/// direction (its rule N0). `U+2329` and `U+232A` pair as `U+3008` and
/// `U+3009` do, which they are canonically: the algorithm compares a
/// pair's two in that form. On the ESP32s, whose ROM has no property
/// tables, it is `UNICODE_BRACKET_NONE`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CharBidi`, `MirrorChar`
///
/// EXAMPLES:
/// ```zig
/// var closing: u32 = undefined;
/// if (ub.BracketPair('[', &closing) == sdk.unicode.UNICODE_BRACKET_OPEN) { ... } // closing is ']'
/// ```
pub fn BracketPair(_: *UnicodeBase, char: u32, other: *u32) u32 {
    if (!unicode_base.property_tables) {
        other.* = 0;
        return unicode.UNICODE_BRACKET_NONE;
    }
    return chars.bracketOf(char, other);
}
