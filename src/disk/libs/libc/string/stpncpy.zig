// SPDX-License-Identifier: MIT
//! stpncpy: at most `count` bytes of a string copied, the rest of `count`
//! filled with NULs; where the first NUL stands in `to`, or `to` +
//! `count`.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Copies at most `count` bytes of a string, fills up with NULs, and
/// answers where the copy ends.
///
/// SYNOPSIS:
/// ```zig
/// fn stpncpy(base: *LibCBase, to: [*]u8, from: [*:0]const u8, count: usize) [*]u8
/// ```
///
/// SINCE: 1.1. LVO -180.
///
/// INPUTS:
/// - `to`: where the copy goes: `count` bytes.
/// - `from`: the string.
/// - `count`: how many bytes are written, no more and no fewer.
///
/// RESULT:
/// The address of the first NUL written into `to`; `to` + `count` when
/// the string has `count` bytes or more, and `to` then holds no NUL.
///
/// BEHAVIOR:
/// `strncpy`, with another answer. Exactly `count` bytes are written: the
/// string's, and NULs after them when it is shorter. The two must not
/// overlap.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strncpy`, `stpcpy`
pub fn stpncpy(_: *LibCBase, to: [*]u8, from: [*:0]const u8, count: usize) callconv(.c) [*]u8 {
    var at: usize = 0;
    while (at < count and from[at] != 0) : (at += 1) to[at] = from[at];
    const end = at;
    while (at < count) : (at += 1) to[at] = 0;
    return to + end;
}
