// SPDX-License-Identifier: MIT
//! ftruncate: an open file cut or grown to a length.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");

/// Makes an open file `length` bytes long.
///
/// SYNOPSIS:
/// ```zig
/// fn ftruncate(base: *LibCBase, fd: c_int, length: libc.off_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1560.
///
/// INPUTS:
/// - `fd`: a file's descriptor, opened to be written.
/// - `length`: the bytes the file is to have.
///
/// RESULT:
/// 0. -1 with errno EBADF for no descriptor, EINVAL for one opened for
/// reading alone, a negative length, a socket, or a handler that sets
/// no sizes (a console, NIL:), EISDIR for a directory, ENOSPC when the
/// disk has no room to grow it.
///
/// BEHAVIOR:
/// dos's `SetFileSize`. A file made longer gains zeros. The descriptor
/// stands where it stood, which may be past the new end.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `truncate`, `lseek`, `libc_open`
pub fn ftruncate(base: *LibCBase, fd: c_int, length: libc.off_t) callconv(.c) c_int {
    const description = _fd.fileOf(base, fd, libc.EINVAL) orelse return -1;
    if (length < 0 or !_fd.writable(description) or description.console) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    const was = _fd.position(base, description);
    if (was < 0) return -1;
    if (base.dos.SetFileSize(description.handle, length, dos.OFFSET_BEGINNING) < 0) {
        const code = base.dos.IoErr();
        _errno.set(base, if (code == dos.ERROR_ACTION_NOT_KNOWN or code == dos.ERROR_NOT_IMPLEMENTED) libc.EINVAL else _stream.dosError(base));
        return -1;
    }
    const kept = base.errno_value;
    _ = _fd.moveTo(base, description, was);
    base.errno_value = kept;
    return 0;
}
