// SPDX-License-Identifier: MIT
//! strxfrm: a string made into one `strcmp` orders as `strcoll` orders
//! it.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Makes a string into one that `strcmp` orders as `strcoll` orders the original.
///
/// SYNOPSIS:
/// ```zig
/// fn strxfrm(base: *LibCBase, to: ?[*]u8, from: [*:0]const u8, count: usize) usize
/// ```
///
/// SINCE: 1.0. LVO -160.
///
/// INPUTS:
/// - `to`: where the new string goes; may be null when `count` is 0.
/// - `from`: the string.
/// - `count`: how many bytes `to` holds.
///
/// RESULT:
/// How long the new string is without its NUL. With an answer of `count`
/// or more it did not fit: `to` holds its first `count` bytes and no
/// NUL.
///
/// BEHAVIOR:
/// In the "C" locale, the only one there is, `strcoll` orders by the
/// bytes: it is `strcmp` under its name, and the new string is a copy.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads its input and writes `to` alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strcmp`, `strncpy`
pub fn strxfrm(_: *LibCBase, to: ?[*]u8, from: [*:0]const u8, count: usize) callconv(.c) usize {
    const length = _bytes.lengthOf(from);
    const bytes = @min(length + 1, count);
    if (bytes != 0) @memcpy(to.?[0..bytes], from[0..bytes]);
    return length;
}
