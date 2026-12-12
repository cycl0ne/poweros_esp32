// SPDX-License-Identifier: MIT
//! strlcpy: a string copied into `size` bytes, cut to fit and always with
//! a NUL; the length of the string.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Copies a string into a buffer of `size` bytes, cut to fit.
///
/// SYNOPSIS:
/// ```zig
/// fn strlcpy(base: *LibCBase, to: ?[*]u8, from: [*:0]const u8, size: usize) usize
/// ```
///
/// SINCE: 1.1. LVO -200.
///
/// INPUTS:
/// - `to`: the buffer; it may be null when `size` is 0.
/// - `from`: the string.
/// - `size`: how many bytes the buffer has, the NUL counted.
///
/// RESULT:
/// The length of `from`, whether it fitted or not: the copy was cut when
/// the answer is `size` or more.
///
/// BEHAVIOR:
/// At most `size` - 1 bytes are copied and a NUL after them, so the
/// buffer holds a string whenever `size` is not 0; with a `size` of 0
/// nothing is written. The rest of the buffer is left as it was, where
/// `strncpy` would fill it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strlcat`, `strncpy`
pub fn strlcpy(_: *LibCBase, to: ?[*]u8, from: [*:0]const u8, size: usize) callconv(.c) usize {
    const length = _bytes.lengthOf(from);
    if (size != 0) {
        const out = to.?;
        const count = @min(length, size - 1);
        @memcpy(out[0..count], from[0..count]);
        out[count] = 0;
    }
    return length;
}
