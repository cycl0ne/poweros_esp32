// SPDX-License-Identifier: MIT
//! strchr: the first `byte` in a string, its NUL counted.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Finds the first `byte` in a string, its NUL counted.
///
/// SYNOPSIS:
/// ```zig
/// fn strchr(base: *LibCBase, text: [*:0]const u8, byte: c_int) ?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -120.
///
/// INPUTS:
/// - `text`: the string.
/// - `byte`: the byte looked for: the value made a `char`, its higher
///   bits dropped.
///
/// RESULT:
/// The place of the first such byte in the string: a string itself, the
/// rest of `text` from there. Null when the string has none. For a
/// `byte` of 0 the place of the string's NUL, which is always there.
///
/// BEHAVIOR:
/// One byte is looked for, not a character: of a UTF-8 character of
/// several bytes it finds a single one of them, and `strstr` finds the
/// whole. Nothing is read past the NUL.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The result is not `const` though the string is, as C has it: writing
/// through it is the caller's business.
///
/// SEE ALSO:
/// `strrchr`, `strstr`, `strpbrk`, `memchr`
pub fn strchr(_: *LibCBase, text: [*:0]const u8, byte: c_int) callconv(.c) ?[*:0]u8 {
    const wanted = _bytes.byteOf(byte);
    var at = text;
    while (true) : (at += 1) {
        if (at[0] == wanted) return @constCast(at);
        if (at[0] == 0) return null;
    }
}
