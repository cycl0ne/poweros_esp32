// SPDX-License-Identifier: MIT
//! fputc: a byte written.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// A byte written; the byte, or EOF on an error.
///
/// SYNOPSIS:
/// ```zig
/// fn fputc(base: *LibCBase, byte: c_int, stream: *libc.FILE) c_int
/// ```
///
/// SINCE: 1.0. LVO -184.
///
/// INPUTS:
/// - `byte`: the byte, of which the low 8 bits are written.
/// - `stream`: a stream that may be written.
///
/// RESULT:
/// The byte written, 0 to 255. EOF on an error, the stream's error mark
/// set and errno saying why: EBADF for a stream that may not be written
/// or has no handle, otherwise what dos failed with.
///
/// BEHAVIOR:
/// The byte goes into dos's buffer for the handle, as `fwrite` puts its
/// bytes there, and to the file when the buffer is full, at a line's
/// end on a console, at `fflush` and at `fclose`. A stream opened by
/// "a" writes it at the end its file has then.
///
/// CONTEXT:
/// - Waits: yes, when the buffer goes out: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `fputs`, `fwrite`, `fgetc`, `fflush`
pub fn fputc(base: *LibCBase, byte: c_int, stream: *libc.FILE) callconv(.c) c_int {
    const one = [1]u8{@truncate(@as(c_uint, @bitCast(byte)))};
    if (_stream.write(base, _stream.of(stream), &one, 1) != 1) return libc.EOF;
    return one[0];
}
