// SPDX-License-Identifier: MIT
//! strcat: a string added to the end of another.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Adds a string to the end of another.
///
/// SYNOPSIS:
/// ```zig
/// fn strcat(base: *LibCBase, to: [*:0]u8, from: [*:0]const u8) [*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -104.
///
/// INPUTS:
/// - `to`: the string added to, in a buffer with room for both strings
///   and one NUL.
/// - `from`: the string added.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// `from`'s bytes are written from `to`'s NUL on, its own NUL last. How
/// much room `to` has is not known here: what does not fit is written
/// past its end. The two may not overlap. `to`'s end is looked for anew
/// on every call, so adding many strings one by one costs the square of
/// what they come to.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads `from` and writes `to`.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strncat`, `strcpy`
pub fn strcat(_: *LibCBase, to: [*:0]u8, from: [*:0]const u8) callconv(.c) [*:0]u8 {
    const end: [*]u8 = @as([*]u8, to) + _bytes.lengthOf(to);
    var at: usize = 0;
    while (true) : (at += 1) {
        end[at] = from[at];
        if (from[at] == 0) break;
    }
    return to;
}
