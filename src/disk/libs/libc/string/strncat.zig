// SPDX-License-Identifier: MIT
//! strncat: at most `count` bytes of a string added to the end of
//! another, and a NUL.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Adds at most `count` bytes of a string to the end of another, and a
/// NUL.
///
/// SYNOPSIS:
/// ```zig
/// fn strncat(base: *LibCBase, to: [*:0]u8, from: [*]const u8, count: usize) [*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -108.
///
/// INPUTS:
/// - `to`: the string added to, in a buffer with room for its own bytes,
///   `count` more and one NUL.
/// - `from`: the bytes added: a string, or `count` bytes with no NUL.
/// - `count`: how many bytes of `from` are added at most.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// `from`'s bytes up to its NUL or `count`, whichever comes first, are
/// written from `to`'s NUL on, and a NUL after them always: up to
/// `count` + 1 bytes are written, and `to` is a string afterwards.
/// `count` counts what is added, not what `to` has room for. A `count`
/// of 0 leaves `to` as it was. The two may not overlap.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads `from` and writes `to`.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strcat`, `strncpy`
pub fn strncat(_: *LibCBase, to: [*:0]u8, from: [*]const u8, count: usize) callconv(.c) [*:0]u8 {
    const end: [*]u8 = @as([*]u8, to) + _bytes.lengthOf(to);
    var at: usize = 0;
    while (at < count and from[at] != 0) : (at += 1) end[at] = from[at];
    end[at] = 0;
    return to;
}
