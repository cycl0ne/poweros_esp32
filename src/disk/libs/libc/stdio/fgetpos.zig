// SPDX-License-Identifier: MIT
//! fgetpos: the place a stream is at noted in `place`, for fsetpos; 0, or
//! -1 with errno.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const ftell = @import("ftell.zig").ftell;

/// Notes the place a stream is at.
///
/// SYNOPSIS:
/// ```zig
/// fn fgetpos(base: *LibCBase, stream: *libc.FILE, place: *libc.fpos_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -484.
///
/// INPUTS:
/// - `stream`: the stream.
/// - `place`: told the place.
///
/// RESULT:
/// 0. -1 with errno as `ftell` sets it - ESPIPE for a console, EBADF for
/// a stream without a handle -, and `place` as it was.
///
/// BEHAVIOR:
/// The place is what `ftell` answers, in bytes from the file's start: a
/// multibyte character has no state between its bytes that a place would
/// have to carry, since the encoding is UTF-8.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `fsetpos`, `ftell`
pub fn fgetpos(base: *LibCBase, stream: *libc.FILE, place: *libc.fpos_t) callconv(.c) c_int {
    const at = ftell(base, stream);
    if (at < 0) return -1;
    place.* = .{ .place = at };
    return 0;
}
