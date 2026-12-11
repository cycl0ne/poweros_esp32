// SPDX-License-Identifier: MIT
//! memchr: the first byte equal to `byte` among `length` bytes.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Finds the first byte equal to `byte` among `length` bytes.
///
/// SYNOPSIS:
/// ```zig
/// fn memchr(base: *LibCBase, block: ?*const anyopaque, byte: c_int, length: usize) ?*anyopaque
/// ```
///
/// SINCE: 1.0. LVO -80.
///
/// INPUTS:
/// - `block`: the bytes to look through; null finds nothing.
/// - `byte`: the byte looked for: the value made an `unsigned char`, so
///   -1 looks for 0xFF and 0x141 for 0x41.
/// - `length`: how many bytes to look through at most.
///
/// RESULT:
/// The address of the first such byte; null when none of the `length`
/// bytes is equal to it, and for a `length` of 0.
///
/// BEHAVIOR:
/// The bytes are read one after the other from the first, and none after
/// the one found: `length` may say more than the block holds when the
/// byte is known to be in it. A NUL is a byte as any other.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The result is not `const` though the block is, as C has it: writing
/// through it is the caller's business.
///
/// SEE ALSO:
/// `strchr`, `memcmp`
pub fn memchr(_: *LibCBase, block: ?*const anyopaque, byte: c_int, length: usize) callconv(.c) ?*anyopaque {
    const bytes: [*]const u8 = @ptrCast(block orelse return null);
    const wanted = _bytes.byteOf(byte);
    var at: usize = 0;
    while (at < length) : (at += 1) {
        if (bytes[at] == wanted) return @constCast(bytes + at);
    }
    return null;
}
