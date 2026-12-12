// SPDX-License-Identifier: MIT
//! strncpy: at most `count` bytes of a string copied, the rest of
//! `count` filled with NULs.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Copies at most `count` bytes of a string and fills the rest of
/// `count` with NULs.
///
/// SYNOPSIS:
/// ```zig
/// fn strncpy(base: *LibCBase, to: [*]u8, from: [*:0]const u8, count: usize) [*]u8
/// ```
///
/// SINCE: 1.0. LVO -100.
///
/// INPUTS:
/// - `to`: where the copy goes: room for `count` bytes.
/// - `from`: the string.
/// - `count`: how many bytes are written, neither more nor fewer.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// Exactly `count` bytes of `to` are written: the string's bytes, and
/// after a string shorter than `count` NULs up to `count`. A string of
/// `count` bytes or more is cut at `count`, and `to` then holds no NUL:
/// it is not a string until the caller puts one there. Nothing of `from`
/// is read past its NUL or its first `count` bytes. A `count` of 0
/// writes nothing. The two may not overlap.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads `from` and writes `to`.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// It is the call for a field of a fixed size, which it fills; for a
/// string cut to a buffer, `libc_print_buffer` with "%s" ends in a NUL
/// always.
///
/// SEE ALSO:
/// `strcpy`, `strncat`
pub fn strncpy(_: *LibCBase, to: [*]u8, from: [*:0]const u8, count: usize) callconv(.c) [*]u8 {
    var at: usize = 0;
    while (at < count and from[at] != 0) : (at += 1) to[at] = from[at];
    @memset(to[at..count], 0);
    return to;
}
