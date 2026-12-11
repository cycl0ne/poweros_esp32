// SPDX-License-Identifier: MIT
//! ungetc: a byte pushed back to be read next.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _errno = @import("../context/_errno.zig");

/// A byte pushed back to be read next; the byte, or EOF when it cannot
/// be.
///
/// SYNOPSIS:
/// ```zig
/// fn ungetc(base: *LibCBase, byte: c_int, stream: *libc.FILE) c_int
/// ```
///
/// SINCE: 1.0. LVO -192.
///
/// INPUTS:
/// - `byte`: the byte, of which the low 8 bits are kept; EOF pushes
///   nothing back.
/// - `stream`: a stream that may be read.
///
/// RESULT:
/// The byte pushed back, 0 to 255. EOF, the stream as it was, when
/// `byte` is EOF or eight bytes are waiting already; EOF with errno
/// EBADF for a stream that may not be read or has no handle.
///
/// BEHAVIOR:
/// The byte is kept in the stream, not in the file, and the next read
/// gives it before anything else; of several the one pushed last comes
/// first. It need not be a byte the stream gave. The stream's end mark
/// is cleared. Each byte waiting moves the place `ftell` answers one
/// back; `fseek` and a write drop them all.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, on a stream no other code is using.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// C promises one byte of pushing back; here there are eight.
///
/// SEE ALSO:
/// `fgetc`, `fseek`, `ftell`
pub fn ungetc(base: *LibCBase, byte: c_int, stream: *libc.FILE) callconv(.c) c_int {
    const one = _stream.of(stream);
    if (byte == libc.EOF) return libc.EOF;
    if (one.flags & _stream.F_READ == 0 or one.handle == null) {
        _errno.set(base, libc.EBADF);
        return libc.EOF;
    }
    if (one.pushed_count == _stream.push_max) return libc.EOF;
    const kept: u8 = @truncate(@as(c_uint, @bitCast(byte)));
    one.pushed[one.pushed_count] = kept;
    one.pushed_count += 1;
    one.flags &= ~_stream.F_EOF;
    return kept;
}
