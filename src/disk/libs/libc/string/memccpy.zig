// SPDX-License-Identifier: MIT
//! memccpy: bytes copied up to and with the first `byte`, `length` at
//! most; the place behind that byte in `to`, or null when it was not
//! among them.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Copies bytes up to and with the first one equal to `byte`.
///
/// SYNOPSIS:
/// ```zig
/// fn memccpy(base: *LibCBase, to: ?*anyopaque, from: ?*const anyopaque, byte: c_int, length: usize) ?*anyopaque
/// ```
///
/// SINCE: 1.1. LVO -184.
///
/// INPUTS:
/// - `to`: where the copy goes; it may be null when `length` is 0.
/// - `from`: the bytes; likewise.
/// - `byte`: the byte the copy stops behind, as an `unsigned char`: its
///   higher bits are dropped.
/// - `length`: the most bytes copied.
///
/// RESULT:
/// The address in `to` behind the copy of `byte`. Null when none of the
/// `length` bytes is `byte`: all `length` were then copied.
///
/// BEHAVIOR:
/// The bytes are copied from the first on. The two blocks must not
/// overlap.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `memchr`, `stpcpy`
pub fn memccpy(_: *LibCBase, to: ?*anyopaque, from: ?*const anyopaque, byte: c_int, length: usize) callconv(.c) ?*anyopaque {
    if (length == 0) return null;
    const out: [*]u8 = @ptrCast(to.?);
    const in: [*]const u8 = @ptrCast(from.?);
    const stop = _bytes.byteOf(byte);
    var at: usize = 0;
    while (at < length) : (at += 1) {
        out[at] = in[at];
        if (in[at] == stop) return out + at + 1;
    }
    return null;
}
