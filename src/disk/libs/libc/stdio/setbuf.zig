// SPDX-License-Identifier: MIT
//! setbuf: a stream buffered in `buffer` (BUFSIZ bytes), or not at all
//! for null.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const setvbuf = @import("setvbuf.zig").setvbuf;

/// Gives a stream a buffer of `BUFSIZ` bytes, or none.
///
/// SYNOPSIS:
/// ```zig
/// fn setbuf(base: *LibCBase, stream: *libc.FILE, buffer: ?[*]u8) void
/// ```
///
/// SINCE: 1.1. LVO -480.
///
/// INPUTS:
/// - `stream`: the stream, before anything was read from it or written to
///   it.
/// - `buffer`: `BUFSIZ` (4096) bytes for the stream to buffer in; null to
///   have nothing held back.
///
/// RESULT:
/// Nothing; what `setvbuf` would have answered is dropped.
///
/// BEHAVIOR:
/// `setvbuf(stream, buffer, _IOFBF, BUFSIZ)` with a buffer, and
/// `setvbuf(stream, null, _IONBF, 0)` without one.
///
/// CONTEXT:
/// - Waits: yes, when the old buffer held something: for the file's
///   handler.
/// - Interrupts: no; it may allocate.
/// - Locks: none taken; none may be held around it.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// A `buffer` handed in is the stream's until `fclose`, and must live as
/// long; then it is the caller's again.
///
/// SEE ALSO:
/// `setvbuf`, `fflush`
pub fn setbuf(base: *LibCBase, stream: *libc.FILE, buffer: ?[*]u8) callconv(.c) void {
    if (buffer) |given| {
        _ = setvbuf(base, stream, given, libc._IOFBF, libc.BUFSIZ);
    } else {
        _ = setvbuf(base, stream, null, libc._IONBF, 0);
    }
}
