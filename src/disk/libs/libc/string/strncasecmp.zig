// SPDX-License-Identifier: MIT
//! strncasecmp: at most `count` bytes of two strings compared with
//! ASCII's capitals taken as small letters.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Compares at most `count` bytes of two strings with ASCII's capitals
/// taken as small letters.
///
/// SYNOPSIS:
/// ```zig
/// fn strncasecmp(base: *LibCBase, a: [*]const u8, b: [*]const u8, count: usize) c_int
/// ```
///
/// SINCE: 1.1. LVO -168.
///
/// INPUTS:
/// - `a`: the first string; it need not end in a NUL when it has `count`
///   bytes.
/// - `b`: the second, likewise.
/// - `count`: the most bytes compared.
///
/// RESULT:
/// 0 when the first `count` bytes are the same but for the case of
/// ASCII's letters, or both strings end before a difference. Otherwise
/// the difference of the first two bytes that differ, as `strcasecmp`
/// answers it. 0 for a `count` of 0.
///
/// BEHAVIOR:
/// As `strcasecmp`, and no byte past `count` or past a NUL is read.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strcasecmp`, `strncmp`
pub fn strncasecmp(_: *LibCBase, a: [*]const u8, b: [*]const u8, count: usize) callconv(.c) c_int {
    var at: usize = 0;
    while (at < count) : (at += 1) {
        const x = _bytes.lowerOf(a[at]);
        const y = _bytes.lowerOf(b[at]);
        if (x != y or x == 0) return @as(c_int, x) - @as(c_int, y);
    }
    return 0;
}
