// SPDX-License-Identifier: MPL-2.0
//! CompareFolded: two texts compared by their folded characters.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// Two texts compared by their folded characters.
///
/// SYNOPSIS:
/// ```zig
/// fn CompareFolded(ub: *UnicodeBase, one: [*]const u8, one_length: usize, other: [*]const u8, other_length: usize) i32
/// ```
///
/// SINCE: 1.0. LVO -92.
///
/// INPUTS:
/// - `one`: UTF-8, `one_length` bytes.
/// - `other`: UTF-8, `other_length` bytes.
///
/// RESULT:
/// 0 when both are the same characters once folded (`FoldChar`); else
/// the difference of the first two characters that differ once folded,
/// the end of a text counting as 0: below 0 when `one` comes first.
///
/// BEHAVIOR:
/// Character by character, each folded; a byte that is no UTF-8 is read
/// as U+FFFD.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads the texts and constant tables only.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// What every name is compared by - files, volumes, keymaps, a shortcut's
/// letter. An order for people to read is locale.library's `StrnCmp`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FoldChar`
///
/// EXAMPLES:
/// ```zig
/// if (ub.CompareFolded(name.ptr, name.len, wanted.ptr, wanted.len) == 0) return node;
/// ```
pub fn CompareFolded(_: *UnicodeBase, one: [*]const u8, one_length: usize, other: [*]const u8, other_length: usize) i32 {
    return tables.compareFolded(one[0..one_length], other[0..other_length]);
}
