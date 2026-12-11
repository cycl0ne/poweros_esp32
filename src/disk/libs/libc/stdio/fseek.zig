// SPDX-License-Identifier: MIT
//! fseek: the place in a stream set, from its start (SEEK_SET), the
//! place it is at (SEEK_CUR) or its end (SEEK_END).

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _errno = @import("../context/_errno.zig");

/// The place in a stream set, from its start (SEEK_SET), the place it
/// is at (SEEK_CUR) or its end (SEEK_END); 0, or -1 with errno.
///
/// SYNOPSIS:
/// ```zig
/// fn fseek(base: *LibCBase, stream: *libc.FILE, offset: c_long, whence: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -196.
///
/// INPUTS:
/// - `stream`: the stream.
/// - `offset`: how many bytes from the place `whence` names; it may be
///   negative.
/// - `whence`: SEEK_SET for the file's start, SEEK_CUR for the place
///   the stream is at, SEEK_END for the file's end.
///
/// RESULT:
/// 0. -1, the stream where it was, with errno:
/// - EINVAL for another `whence`, and for a place before the file's
///   start or past its end;
/// - EBADF for a stream without a handle;
/// - ESPIPE for a console, and for a handler that knows no seeking;
/// - what dos failed with, the stream's error mark set, when the bytes
///   waiting to be written could not be.
///
/// BEHAVIOR:
/// What the stream holds to be written is written out first, and what
/// was read ahead is handed back; then dos's `Seek` moves the handle.
/// The end mark is cleared and the bytes pushed back are dropped.
/// SEEK_CUR counts from where `ftell` says the stream is, the bytes
/// pushed back taken off.
///
/// After it a stream opened for both ways may be read or written,
/// whichever was done last. A stream opened by "a" still writes at its
/// file's end, wherever it was moved to: the move is for reading.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// BUGS:
/// A place past the file's end is refused (EINVAL), where C lets a
/// stream be moved there and a write fill the gap: dos's `Seek` does
/// not go past the end.
///
/// SEE ALSO:
/// `ftell`, `ungetc`, `fflush`
pub fn fseek(base: *LibCBase, stream: *libc.FILE, offset: c_long, whence: c_int) callconv(.c) c_int {
    const one = _stream.of(stream);
    const mode: i32 = switch (whence) {
        libc.SEEK_SET => dos.OFFSET_BEGINNING,
        libc.SEEK_CUR => dos.OFFSET_CURRENT,
        libc.SEEK_END => dos.OFFSET_END,
        else => {
            _errno.set(base, libc.EINVAL);
            return -1;
        },
    };
    const handle = _stream.settledHandle(base, one) orelse return -1;
    // The handle stands past the bytes pushed back; the stream does not.
    const to: i64 = if (whence == libc.SEEK_CUR) offset -| one.pushed_count else offset;
    if (base.dos.Seek(handle, to, mode) < 0) {
        _errno.set(base, _stream.seekError(base));
        return -1;
    }
    one.pushed_count = 0;
    one.flags &= ~(_stream.F_EOF | _stream.F_AT_END);
    return 0;
}
