// SPDX-License-Identifier: MIT
//! strcmp: two strings compared as unsigned bytes.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Compares two strings as unsigned bytes.
///
/// SYNOPSIS:
/// ```zig
/// fn strcmp(base: *LibCBase, a: [*:0]const u8, b: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.0. LVO -112.
///
/// INPUTS:
/// - `a`: the first string.
/// - `b`: the second string.
///
/// RESULT:
/// 0 when the strings are the same. Otherwise the first byte that
/// differs decides: below 0 when `a`'s is the lower, above 0 when it is
/// the higher. A string that is the start of the other is the lower: its
/// NUL stands against a byte. The number is the difference of the two
/// bytes, from -255 to 255.
///
/// BEHAVIOR:
/// The bytes are compared as numbers from 0 to 255, capitals and all, so
/// "Z" stands before "a" and every ASCII letter before a byte of a UTF-8
/// character. That is the order of UTF-8's code points, not a
/// dictionary's. Nothing is read past the first difference or the NUL.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strncmp`, `memcmp`
pub fn strcmp(_: *LibCBase, a: [*:0]const u8, b: [*:0]const u8) callconv(.c) c_int {
    var at: usize = 0;
    while (a[at] == b[at] and a[at] != 0) at += 1;
    return @as(c_int, a[at]) - @as(c_int, b[at]);
}
