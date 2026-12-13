// SPDX-License-Identifier: MIT
//! pwrite: bytes written at a place of a file, the descriptor left
//! where it stands.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("_fd.zig");
const _io = @import("_io.zig");

/// Writes `count` bytes at `offset` of a file.
///
/// SYNOPSIS:
/// ```zig
/// fn pwrite(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, count: usize, offset: libc.off_t) libc.ssize_t
/// ```
///
/// SINCE: 1.2. LVO -1536.
///
/// INPUTS:
/// - `fd`: a file's descriptor.
/// - `buffer`: the bytes. Null will do when `count` is 0; with bytes to
///   write it is -1 and EFAULT.
/// - `count`: how many.
/// - `offset`: where to write, in bytes from the file's start; past
///   the file's end the gap is filled with zeros.
///
/// RESULT:
/// How many bytes were written. -1 with errno EBADF, ESPIPE for a
/// console or a socket, EISDIR, EINVAL for a negative `offset`, ENOSPC,
/// or what dos failed with.
///
/// BEHAVIOR:
/// The descriptor is moved to `offset`, written as `write` writes it
/// and moved back.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// BUGS:
/// A descriptor opened with O_APPEND writes at the file's end,
/// whatever `offset` says - as Linux does, and not as POSIX wants it.
///
/// SEE ALSO:
/// `write`, `pread`, `lseek`
pub fn pwrite(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, count: usize, offset: libc.off_t) callconv(.c) libc.ssize_t {
    const description = _fd.fileOf(base, fd, libc.ESPIPE) orelse return -1;
    if (offset < 0) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    const was = _fd.position(base, description);
    if (was < 0 or !_fd.moveTo(base, description, offset)) return -1;
    const wrote = _io.writeFile(base, description, @ptrCast(buffer), count);
    const code = base.errno_value;
    _ = _fd.moveTo(base, description, was);
    base.errno_value = code;
    return wrote;
}
