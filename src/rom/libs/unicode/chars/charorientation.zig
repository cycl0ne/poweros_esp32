// SPDX-License-Identifier: MPL-2.0
//! CharOrientation: how a character stands in a column of vertical
//! text. Its table (`_orientation_table.zig`) is in every ROM: graphics
//! sets a text in a column on every machine.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const utf8 = sdk.utility.utf8;
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;
const orientation_table = @import("_orientation_table.zig");

/// How a character stands in a column of vertical text.
///
/// SYNOPSIS:
/// ```zig
/// fn CharOrientation(ub: *UnicodeBase, char: u32) unicode.VerticalOrientation
/// ```
///
/// SINCE: 1.8. LVO -164.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// `.rotated`, turned a quarter with the line, as Latin letters are;
/// `.upright`, standing as it does in a line, as ideographs, kana and
/// Hangul do; `.transformed_rotated`, in the font's form for a column
/// where it has one, else turned (brackets, the long vowel mark);
/// `.transformed_upright`, in that form where the font has it, else
/// upright (the ideographic comma and full stop, the small kana).
///
/// BEHAVIOR:
/// VerticalOrientation.txt's Vertical_Orientation (UAX #50), found by
/// halves among the places it changes. A code point the file names no
/// value for, and one past U+10FFFF, is `.rotated`, as the file's
/// @missing line has it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads a constant table and nothing else.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// graphics.library cuts a text set in a column of CSS's `mixed`
/// orientation (`RPTAG_TextOrientation`, `TEXTORIENT_MIXED`) into its
/// upright and turned stretches by the first character of each cluster;
/// whether a font has a form for a column (its `vert` feature) is the
/// font's to say.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CharWidth`, `CharScript`, `ClusterEnd`
///
/// EXAMPLES:
/// ```zig
/// const upright = ub.CharOrientation(0x65E5) == .upright; // 日
/// ```
pub fn CharOrientation(_: *UnicodeBase, char: u32) unicode.VerticalOrientation {
    if (char > utf8.last) return .rotated;
    const starts = &orientation_table.starts;
    // The last entry that starts at or before the character; the first
    // starts at 0.
    var low: usize = 0;
    var high: usize = starts.len;
    while (low < high) {
        const middle = low + (high - low) / 2;
        if (starts[middle] >> 8 <= char) low = middle + 1 else high = middle;
    }
    return @enumFromInt(@as(u8, @truncate(starts[low - 1])));
}
