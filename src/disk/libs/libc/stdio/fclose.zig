// SPDX-License-Identifier: MIT
//! fclose: a stream written out and closed.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _errno = @import("../context/_errno.zig");
const _fd = @import("../posix/_fd.zig");
const _temporary = @import("_temporary.zig");

/// A stream written out and closed; 0, or EOF when the last write
/// failed.
///
/// SYNOPSIS:
/// ```zig
/// fn fclose(base: *LibCBase, stream: ?*libc.FILE) c_int
/// ```
///
/// SINCE: 1.0. LVO -372.
///
/// INPUTS:
/// - `stream`: a stream of `fopen`, or one of the opener's standard
///   three.
///
/// RESULT:
/// 0. EOF with errno EBADF for null, for a standard stream closed
/// before, and for a stream that is not on the opener's list; EOF with
/// what dos failed with (ENOSPC for a full disk) when the bytes the
/// stream held could not be written. The stream is closed all the same.
///
/// BEHAVIOR:
/// A stream of `fopen` is taken off the opener's list, its file closed
/// by dos's `Close`, which writes the waiting bytes out first, and its
/// memory freed. Bytes pushed back and read ahead are dropped. The file
/// of a stream `tmpfile` made is deleted once it is closed.
///
/// A standard stream is written out and has no handle from then on, so
/// that every later call on it fails with EBADF. Its handle is the
/// process's and stays open; if `setvbuf` changed how it buffers, it
/// buffers as before again. A file `freopen` put under a standard
/// stream is the library's own, and is closed.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The stream is not the caller's any more, whatever the answer: a
/// stream of `fopen` is freed, and its pointer must not be used again.
/// A buffer the caller gave `setvbuf` is the caller's again.
///
/// NOTES:
/// A stream closed twice is refused while its memory has not been
/// handed out again: it is no longer on the list. After that nothing
/// tells it from a new stream.
///
/// SEE ALSO:
/// `fopen`, `fflush`
pub fn fclose(base: *LibCBase, stream: ?*libc.FILE) callconv(.c) c_int {
    const file = stream orelse {
        _errno.set(base, libc.EBADF);
        return libc.EOF;
    };
    const one = _stream.of(file);
    const temporary = _temporary.take(base, one);
    if (_fd.streamCloses(base, one)) |done| {
        if (temporary) |entry| _temporary.remove(base, entry);
        return if (done) 0 else libc.EOF;
    }
    const closed = if (_stream.isStandard(base, one)) _stream.closeStandard(base, one) else _stream.closeOpened(base, one);
    if (temporary) |entry| _temporary.remove(base, entry);
    return if (closed) 0 else libc.EOF;
}
