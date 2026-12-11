// SPDX-License-Identifier: MIT
//! strrchr: the last `byte` in a string, its NUL counted.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Finds the last `byte` in a string, its NUL counted.
///
/// SYNOPSIS:
/// ```zig
/// fn strrchr(base: *LibCBase, text: [*:0]const u8, byte: c_int) ?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -124.
///
/// INPUTS:
/// - `text`: the string.
/// - `byte`: the byte looked for: the value made a `char`, its higher
///   bits dropped.
///
/// RESULT:
/// The place of the last such byte in the string: a string itself, the
/// rest of `text` from there. Null when the string has none. For a
/// `byte` of 0 the place of the string's NUL.
///
/// BEHAVIOR:
/// The string is gone through once from its start, the last place found
/// kept. One byte is looked for, not a character. Nothing is read past
/// the NUL.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The result is not `const` though the string is, as C has it.
///
/// SEE ALSO:
/// `strchr`, `strstr`
pub fn strrchr(_: *LibCBase, text: [*:0]const u8, byte: c_int) callconv(.c) ?[*:0]u8 {
    const wanted = _bytes.byteOf(byte);
    var last: ?[*:0]const u8 = null;
    var at = text;
    while (true) : (at += 1) {
        if (at[0] == wanted) last = at;
        if (at[0] == 0) break;
    }
    return @constCast(last);
}
