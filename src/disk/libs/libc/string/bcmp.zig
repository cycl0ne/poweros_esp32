// SPDX-License-Identifier: MIT
//! bcmp: whether `length` bytes of two blocks differ: 0 when they are the
//! same.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Says whether `length` bytes of two blocks differ.
///
/// SYNOPSIS:
/// ```zig
/// fn bcmp(base: *LibCBase, a: ?*const anyopaque, b: ?*const anyopaque, length: usize) c_int
/// ```
///
/// SINCE: 1.1. LVO -220.
///
/// INPUTS:
/// - `a`: the first block; it may be null when `length` is 0.
/// - `b`: the second; likewise.
/// - `length`: how many bytes are compared.
///
/// RESULT:
/// 0 when the bytes are the same, and for a `length` of 0. Not 0 when
/// they differ; the number says nothing of which stands first.
///
/// BEHAVIOR:
/// `memcmp` asked only whether, under the name BSD gave it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `memcmp`, `bzero`, `bcopy`
pub fn bcmp(_: *LibCBase, a: ?*const anyopaque, b: ?*const anyopaque, length: usize) callconv(.c) c_int {
    if (length == 0) return 0;
    const x: [*]const u8 = @ptrCast(a.?);
    const y: [*]const u8 = @ptrCast(b.?);
    for (x[0..length], y[0..length]) |one, other| {
        if (one != other) return 1;
    }
    return 0;
}
