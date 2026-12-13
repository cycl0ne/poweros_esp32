// SPDX-License-Identifier: MIT
//! stpcpy: a string copied with its NUL; where the NUL stands in `to`.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Copies a string with its NUL and answers where the copy ends.
///
/// SYNOPSIS:
/// ```zig
/// fn stpcpy(base: *LibCBase, to: [*]u8, from: [*:0]const u8) [*:0]u8
/// ```
///
/// SINCE: 1.1. LVO -176.
///
/// INPUTS:
/// - `to`: where the copy goes: room for the string and its NUL.
/// - `from`: the string.
///
/// RESULT:
/// The address of the NUL written into `to`: where a string added next
/// would begin.
///
/// BEHAVIOR:
/// `strcpy`, with another answer: strings are put one after the other
/// without their lengths being counted again. The two must not overlap.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strcpy`, `stpncpy`
pub fn stpcpy(_: *LibCBase, to: [*]u8, from: [*:0]const u8) callconv(.c) [*:0]u8 {
    var at: usize = 0;
    while (from[at] != 0) : (at += 1) to[at] = from[at];
    to[at] = 0;
    return @ptrCast(to + at);
}
