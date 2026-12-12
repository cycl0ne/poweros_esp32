// SPDX-License-Identifier: MIT
//! fseek: the place in a stream set, from its start (SEEK_SET), the
//! place it is at (SEEK_CUR) or its end (SEEK_END).

const std = @import("std");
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
/// SINCE: 1.0. LVO -408.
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
/// - EINVAL for another `whence`, for a place before the file's start,
///   and for one past its end on a stream that may not be written;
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
/// A place past the file's end, on a stream that may be written: the
/// file is made that long first, the new bytes zeros (dos's
/// `SetFileSize`), and the stream stands at its new end. What is written
/// there next leaves the gap behind it reading as zeros, as C has it.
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
/// - The file grows at the seek, where C grows it with the write that
///   follows: a stream moved past the end and then closed, or moved
///   back, leaves the file longer. dos's `Seek` does not go past the
///   end.
/// - A stream that may only be read is not moved past the end (EINVAL),
///   where C lets it stand there and read nothing.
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
        const code = _stream.seekError(base);
        if (code == libc.ESPIPE or one.flags & _stream.F_WRITE == 0 or !grown(base, handle, to, mode)) {
            _errno.set(base, code);
            return -1;
        }
    }
    one.pushed_count = 0;
    one.flags &= ~(_stream.F_EOF | _stream.F_AT_END);
    return 0;
}

/// A seek that dos refused, made by growing the file: when the place
/// asked for lies past the file's end, the file is made that long and
/// the handle left at its new end. False, the handle where it was, for
/// any other place and when the file cannot be grown.
fn grown(base: *LibCBase, handle: *dos.FileHandle, to: i64, mode: i32) bool {
    const at = base.dos.Seek(handle, 0, dos.OFFSET_END);
    if (at < 0) return false;
    const end = base.dos.Seek(handle, at, dos.OFFSET_BEGINNING);
    if (end < 0) return false;
    const from: i64 = switch (mode) {
        dos.OFFSET_BEGINNING => 0,
        dos.OFFSET_CURRENT => at,
        else => end,
    };
    const target = std.math.add(i64, from, to) catch return false;
    if (target <= end) return false;
    if (base.dos.SetFileSize(handle, target, dos.OFFSET_BEGINNING) < 0) return false;
    if (base.dos.Seek(handle, target, dos.OFFSET_BEGINNING) < 0) {
        _ = base.dos.Seek(handle, at, dos.OFFSET_BEGINNING);
        return false;
    }
    return true;
}
