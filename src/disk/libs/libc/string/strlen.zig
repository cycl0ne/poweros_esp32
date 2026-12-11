// SPDX-License-Identifier: MIT
//! strlen: how many bytes a string has before its NUL.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Counts the bytes a string has before its NUL.
///
/// SYNOPSIS:
/// ```zig
/// fn strlen(base: *LibCBase, text: [*:0]const u8) usize
/// ```
///
/// SINCE: 1.0. LVO -56.
///
/// INPUTS:
/// - `text`: the string.
///
/// RESULT:
/// How many bytes stand before the NUL; 0 for an empty string.
///
/// BEHAVIOR:
/// Bytes are counted, not characters: a UTF-8 character of three bytes
/// counts three. Nothing is read past the NUL.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its input and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strnlen`
pub fn strlen(_: *LibCBase, text: [*:0]const u8) callconv(.c) usize {
    return _bytes.lengthOf(text);
}
