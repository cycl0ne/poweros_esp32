// SPDX-License-Identifier: MIT
//! bcopy: `length` bytes copied from `from` to `to`, which may overlap.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Copies `length` bytes, which may overlap.
///
/// SYNOPSIS:
/// ```zig
/// fn bcopy(base: *LibCBase, from: ?*const anyopaque, to: ?*anyopaque, length: usize) void
/// ```
///
/// SINCE: 1.1. LVO -216.
///
/// INPUTS:
/// - `from`: the bytes; it may be null when `length` is 0.
/// - `to`: where they go; likewise.
/// - `length`: how many.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// `memmove(to, from, length)`, under the name BSD gave it and with the
/// first two arguments the other way round: the source comes first.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `bzero`, `bcmp`
pub fn bcopy(_: *LibCBase, from: ?*const anyopaque, to: ?*anyopaque, length: usize) callconv(.c) void {
    if (length == 0) return;
    const in: [*]const u8 = @ptrCast(from.?);
    const out: [*]u8 = @ptrCast(to.?);
    if (@intFromPtr(out) <= @intFromPtr(in)) {
        var at: usize = 0;
        while (at < length) : (at += 1) out[at] = in[at];
    } else {
        var at: usize = length;
        while (at > 0) {
            at -= 1;
            out[at] = in[at];
        }
    }
}
