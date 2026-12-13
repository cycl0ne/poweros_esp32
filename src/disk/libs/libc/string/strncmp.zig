// SPDX-License-Identifier: MIT
//! strncmp: at most `count` bytes of two strings compared as unsigned
//! bytes.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Compares at most `count` bytes of two strings as unsigned bytes.
///
/// SYNOPSIS:
/// ```zig
/// fn strncmp(base: *LibCBase, a: [*]const u8, b: [*]const u8, count: usize) c_int
/// ```
///
/// SINCE: 1.0. LVO -116.
///
/// INPUTS:
/// - `a`: the first string, or `count` bytes with no NUL.
/// - `b`: the second, as `a`.
/// - `count`: how many bytes of each to compare at most.
///
/// RESULT:
/// 0 when the two are the same up to their NUL or up to `count` bytes,
/// and for a `count` of 0. Otherwise the first byte that differs
/// decides, as in `strcmp`: below 0 when `a`'s is the lower, above 0
/// when it is the higher, the number being the difference of the two
/// bytes.
///
/// BEHAVIOR:
/// The bytes are compared as numbers from 0 to 255. The comparison ends
/// at the first difference, at a NUL in both, or after `count` bytes:
/// what follows a NUL is not looked at, which is where it differs from
/// `memcmp`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strcmp`, `memcmp`
pub fn strncmp(_: *LibCBase, a: [*]const u8, b: [*]const u8, count: usize) callconv(.c) c_int {
    var at: usize = 0;
    while (at < count) : (at += 1) {
        if (a[at] != b[at]) return @as(c_int, a[at]) - @as(c_int, b[at]);
        if (a[at] == 0) break;
    }
    return 0;
}
