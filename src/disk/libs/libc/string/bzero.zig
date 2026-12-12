// SPDX-License-Identifier: MIT
//! bzero: `length` bytes set to 0.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Sets `length` bytes to 0.
///
/// SYNOPSIS:
/// ```zig
/// fn bzero(base: *LibCBase, block: ?*anyopaque, length: usize) void
/// ```
///
/// SINCE: 1.1. LVO -212.
///
/// INPUTS:
/// - `block`: the bytes; it may be null when `length` is 0.
/// - `length`: how many.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// `memset(block, 0, length)`, under the name BSD gave it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `bcopy`, `bcmp`
pub fn bzero(_: *LibCBase, block: ?*anyopaque, length: usize) callconv(.c) void {
    if (length == 0) return;
    const bytes: [*]u8 = @ptrCast(block.?);
    @memset(bytes[0..length], 0);
}
