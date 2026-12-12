// SPDX-License-Identifier: MIT
//! memcmp: `length` bytes of two blocks compared as unsigned bytes.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Compares `length` bytes of two blocks as unsigned bytes.
///
/// SYNOPSIS:
/// ```zig
/// fn memcmp(base: *LibCBase, a: ?*const anyopaque, b: ?*const anyopaque, length: usize) c_int
/// ```
///
/// SINCE: 1.0. LVO -84.
///
/// INPUTS:
/// - `a`: the first block; null is allowed with a `length` of 0 alone.
/// - `b`: the second block; null as for `a`.
/// - `length`: how many bytes of each to compare.
///
/// RESULT:
/// 0 when the `length` bytes are the same, and for a `length` of 0.
/// Otherwise the first byte that differs decides: below 0 when `a`'s is
/// the lower, above 0 when it is the higher. The number is the
/// difference of the two bytes, from -255 to 255.
///
/// BEHAVIOR:
/// The bytes are compared as numbers from 0 to 255, so 0x80 stands above
/// 0x7F. Nothing ends the comparison but a difference or `length`: a NUL
/// is a byte as any other.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// How long it takes says where the blocks differ: it is not the
/// comparison for a password or a key.
///
/// SEE ALSO:
/// `strcmp`, `strncmp`, `memchr`
pub fn memcmp(_: *LibCBase, a: ?*const anyopaque, b: ?*const anyopaque, length: usize) callconv(.c) c_int {
    if (length == 0) return 0;
    const first: [*]const u8 = @ptrCast(a orelse return 0);
    const second: [*]const u8 = @ptrCast(b orelse return 0);
    var at: usize = 0;
    while (at < length) : (at += 1) {
        if (first[at] != second[at]) return @as(c_int, first[at]) - @as(c_int, second[at]);
    }
    return 0;
}
