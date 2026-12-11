// SPDX-License-Identifier: MIT
//! strcpy: a string copied with its NUL.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Copies a string with its NUL.
///
/// SYNOPSIS:
/// ```zig
/// fn strcpy(base: *LibCBase, to: [*]u8, from: [*:0]const u8) [*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -96.
///
/// INPUTS:
/// - `to`: where the copy goes: room for the string's bytes and its NUL.
/// - `from`: the string.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// The bytes are copied from the first up to and with the NUL. How much
/// room `to` has is not known here: a string longer than it is written
/// past its end. The two may not overlap; what a copy within one buffer
/// leaves is not defined.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads `from` and writes `to`.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strncpy`, `strcat`, `strdup`
pub fn strcpy(_: *LibCBase, to: [*]u8, from: [*:0]const u8) callconv(.c) [*:0]u8 {
    var at: usize = 0;
    while (true) : (at += 1) {
        to[at] = from[at];
        if (from[at] == 0) break;
    }
    return @ptrCast(to);
}
