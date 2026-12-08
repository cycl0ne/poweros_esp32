// SPDX-License-Identifier: MPL-2.0
//! CharEmoji: how a character stands to the emoji.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// How a character stands to the emoji.
///
/// SYNOPSIS:
/// ```zig
/// fn CharEmoji(ub: *UnicodeBase, char: u32) unicode.Emoji
/// ```
///
/// SINCE: 1.0. LVO -60.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// `.none` for no emoji; `.text` for one drawn as text until U+FE0F asks
/// for its picture (a heart, a digit); `.picture` for one drawn as a
/// picture until U+FE0E asks for its text (a face); `.toned_text` and
/// `.toned_picture` for the same that a skin tone may follow.
///
/// BEHAVIOR:
/// The code points where that changes, from emoji-data.txt's
/// Emoji_Presentation and Emoji_Modifier_Base, searched by halves.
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
/// What a cluster is drawn as is `IsPictured`'s answer, which reads the
/// selectors and the tones behind the first character.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `IsPictured`
///
/// EXAMPLES:
/// ```zig
/// if (ub.CharEmoji(char) != .none) return emojiFont(gb);
/// ```
pub fn CharEmoji(_: *UnicodeBase, char: u32) unicode.Emoji {
    return tables.emoji(char);
}
