// SPDX-License-Identifier: MPL-2.0
//! MirrorChar: the character a character is mirrored to.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// The character a character is mirrored to.
///
/// SYNOPSIS:
/// ```zig
/// fn MirrorChar(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -72.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// The character `char` is drawn as in a text read from right to left -
/// `)` for `(`, `»` for `«` -, or 0 for one Unicode does not mirror to
/// another.
///
/// BEHAVIOR:
/// BidiMirroring.txt's pairs, sorted, searched by halves.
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
/// A character Unicode mirrors without a pair is drawn as itself turned
/// round by whoever draws it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CharClass`
///
/// EXAMPLES:
/// ```zig
/// const mirrored = ub.MirrorChar(char);
/// const drawn = if (right_to_left and mirrored != 0) mirrored else char;
/// ```
pub fn MirrorChar(_: *UnicodeBase, char: u32) u32 {
    return tables.mirrorOf(char) orelse 0;
}
