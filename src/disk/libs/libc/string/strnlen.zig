// SPDX-License-Identifier: MIT
//! strnlen: how many bytes a string has before its NUL, `most` at most.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Counts the bytes a string has before its NUL, up to `most`.
///
/// SYNOPSIS:
/// ```zig
/// fn strnlen(base: *LibCBase, text: [*]const u8, most: usize) usize
/// ```
///
/// SINCE: 1.0. LVO -60.
///
/// INPUTS:
/// - `text`: the bytes, with a NUL among the first `most` or without.
/// - `most`: how many bytes to look at.
///
/// RESULT:
/// How many bytes stand before the first NUL; `most` when none of the
/// first `most` bytes is one.
///
/// BEHAVIOR:
/// No more than `most` bytes are read, and none after a NUL: it is the
/// length to ask for of a buffer that may hold no NUL at all.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its input and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strlen`, `memchr`
pub fn strnlen(_: *LibCBase, text: [*]const u8, most: usize) callconv(.c) usize {
    var length: usize = 0;
    while (length < most and text[length] != 0) length += 1;
    return length;
}
