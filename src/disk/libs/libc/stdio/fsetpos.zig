// SPDX-License-Identifier: MIT
//! fsetpos: a stream moved to a place fgetpos noted; 0, or -1 with errno.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const fseek = @import("fseek.zig").fseek;

/// Moves a stream to a place `fgetpos` noted.
///
/// SYNOPSIS:
/// ```zig
/// fn fsetpos(base: *LibCBase, stream: *libc.FILE, place: *const libc.fpos_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -488.
///
/// INPUTS:
/// - `stream`: the stream.
/// - `place`: a place `fgetpos` noted on this stream.
///
/// RESULT:
/// 0. -1 with errno as `fseek` sets it, the stream where it was.
///
/// BEHAVIOR:
/// `fseek(stream, place, SEEK_SET)`: the end mark is cleared and the
/// bytes pushed back are dropped.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `fgetpos`, `fseek`
pub fn fsetpos(base: *LibCBase, stream: *libc.FILE, place: *const libc.fpos_t) callconv(.c) c_int {
    return fseek(base, stream, place.place, libc.SEEK_SET);
}
