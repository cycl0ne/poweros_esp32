// SPDX-License-Identifier: MIT
//! setvbuf: how a stream is buffered (_IOFBF, _IOLBF, _IONBF) and with
//! what buffer.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _errno = @import("../context/_errno.zig");

/// How a stream is buffered (_IOFBF, _IOLBF, _IONBF) and with what
/// buffer; 0, or not 0 when it cannot be.
///
/// SYNOPSIS:
/// ```zig
/// fn setvbuf(base: *LibCBase, stream: *libc.FILE, buffer: ?[*]u8, mode: c_int, size: usize) c_int
/// ```
///
/// SINCE: 1.0. LVO -216.
///
/// INPUTS:
/// - `stream`: the stream, before anything was read from it or written
///   to it.
/// - `buffer`: `size` bytes for the stream to buffer in; null to have
///   dos allocate them.
/// - `mode`: _IOFBF to write when the buffer is full, _IOLBF to write
///   at each line's end as well, _IONBF to hold nothing back.
/// - `size`: the buffer's bytes; 0 keeps the size the stream has.
///
/// RESULT:
/// 0. -1 with errno EINVAL for another `mode` and for a `size` past 32
/// bits, EBADF for a stream without a handle, ENOMEM when dos has no
/// memory for the buffer, and what dos failed with when the bytes the
/// old buffer held could not be written.
///
/// BEHAVIOR:
/// dos's `SetVBuf` on the stream's handle, with BUF_FULL, BUF_LINE or
/// BUF_NONE. What the handle's buffer held is written out, or handed
/// back when it was read ahead; a buffer dos had allocated is freed.
/// With _IONBF, and with a `size` of 0, `buffer` is not used and the
/// size stays.
///
/// A standard stream's handle is the process's, and outlives the
/// program: its buffer is always dos's own, of `size` bytes, whatever
/// `buffer` was handed in, and when the stream or the library is closed
/// the handle buffers in the mode it had before. The standard error
/// stream, which until then has every write handed on at once, buffers
/// as the call says after it.
///
/// CONTEXT:
/// - Waits: yes, when the old buffer held something: for the file's
///   handler.
/// - Interrupts: no; it may allocate.
/// - Locks: none taken; none may be held around it, since it may wait.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// A `buffer` handed in for a stream of `fopen` is the stream's until
/// `fclose`, and must live as long: then it is the caller's again, and
/// never freed by the library.
///
/// NOTES:
/// - A handle starts line-buffered, which dos has write at a line's end
///   on a console alone: to a file _IOLBF buffers as _IOFBF does.
/// - Called on a stream in use it loses nothing, where C leaves that
///   undefined.
///
/// SEE ALSO:
/// `fflush`, `fopen`
pub fn setvbuf(base: *LibCBase, stream: *libc.FILE, buffer: ?[*]u8, mode: c_int, size: usize) callconv(.c) c_int {
    const one = _stream.of(stream);
    const handle = one.handle orelse {
        _errno.set(base, libc.EBADF);
        return -1;
    };
    const way: i32 = switch (mode) {
        libc._IOFBF => dos.stdio.BUF_FULL,
        libc._IOLBF => dos.stdio.BUF_LINE,
        libc._IONBF => dos.stdio.BUF_NONE,
        else => {
            _errno.set(base, libc.EINVAL);
            return -1;
        },
    };
    if (size > std.math.maxInt(u32)) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    var given = buffer;
    var length: isize = @intCast(size);
    if (mode == libc._IONBF or size == 0) {
        given = null;
        length = -1;
    }
    if (one.flags & _stream.F_OWNED == 0) {
        // The process's handle lives on when the program and its buffer
        // are gone.
        given = null;
        _stream.keepMode(base, one, handle);
    }
    if (base.dos.SetVBuf(handle, given, way, length) != 0) {
        _errno.set(base, _stream.dosError(base));
        return -1;
    }
    // The standard error stream buffers as it was told to from now on.
    one.flags &= ~_stream.F_UNBUFFERED;
    return 0;
}
