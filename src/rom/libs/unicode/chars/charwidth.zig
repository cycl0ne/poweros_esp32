// SPDX-License-Identifier: MPL-2.0
//! CharWidth: the cells of a console a character takes.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// The cells of a console a character takes.
///
/// SYNOPSIS:
/// ```zig
/// fn CharWidth(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -56.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// 0 for a mark written on the character before (Mn, Me), a format
/// character but the soft hyphen, and the Hangul vowels and finals that
/// join the syllable before them; 2 for what EastAsianWidth.txt calls wide
/// or full width, emoji among them; 1 for the rest.
///
/// BEHAVIOR:
/// Two lists of sorted ranges, those of no width and the wide ones,
/// searched by halves; below the first range of no width nothing is
/// searched.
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
/// An emoji drawn as a picture takes two cells whatever its first
/// character's width (`IsPictured`).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `IsPictured`, `ClusterEnd`
///
/// EXAMPLES:
/// ```zig
/// column += ub.CharWidth(char);
/// ```
pub fn CharWidth(_: *UnicodeBase, char: u32) u32 {
    return tables.width(char);
}
