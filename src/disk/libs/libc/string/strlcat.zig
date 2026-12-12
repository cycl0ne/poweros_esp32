// SPDX-License-Identifier: MIT
//! strlcat: a string added to the one in a buffer of `size` bytes, cut to
//! fit and with a NUL; the length the whole would have.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Adds a string to the one in a buffer of `size` bytes, cut to fit.
///
/// SYNOPSIS:
/// ```zig
/// fn strlcat(base: *LibCBase, to: [*]u8, from: [*:0]const u8, size: usize) usize
/// ```
///
/// SINCE: 1.1. LVO -204.
///
/// INPUTS:
/// - `to`: the buffer, holding a string.
/// - `from`: the string to add.
/// - `size`: how many bytes the buffer has in all, the NUL counted.
///
/// RESULT:
/// The length the two strings have together, whether they fitted or not:
/// the second was cut when the answer is `size` or more. When the buffer
/// holds no NUL in its `size` bytes, `size` and the length of `from`, and
/// nothing is written.
///
/// BEHAVIOR:
/// As much of `from` as fits is put behind the string in `to`, and a NUL
/// after it: the buffer holds at most `size` - 1 bytes of text.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strlcpy`, `strncat`
pub fn strlcat(_: *LibCBase, to: [*]u8, from: [*:0]const u8, size: usize) callconv(.c) usize {
    const length = _bytes.lengthOf(from);
    var had: usize = 0;
    while (had < size and to[had] != 0) had += 1;
    if (had == size) return size + length;
    const count = @min(length, size - had - 1);
    @memcpy(to[had..][0..count], from[0..count]);
    to[had + count] = 0;
    return had + length;
}
