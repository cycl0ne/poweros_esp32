// SPDX-License-Identifier: MIT
//! pread: bytes read at a place of a file, the descriptor left where
//! it stands.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("_fd.zig");
const _io = @import("_io.zig");

/// Reads up to `count` bytes at `offset` of a file.
///
/// SYNOPSIS:
/// ```zig
/// fn pread(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, count: usize, offset: libc.off_t) libc.ssize_t
/// ```
///
/// SINCE: 1.2. LVO -1532.
///
/// INPUTS:
/// - `fd`: a file's descriptor.
/// - `buffer`: where the bytes go. Null will do when `count` is 0; with
///   bytes wanted it is -1 and EFAULT.
/// - `count`: how many are wanted.
/// - `offset`: where to read, in bytes from the file's start.
///
/// RESULT:
/// How many bytes were read, 0 at the file's end and past it. -1 with
/// errno EBADF, ESPIPE for a console or a socket, EISDIR, EINVAL for a
/// negative `offset`, or what dos failed with.
///
/// BEHAVIOR:
/// The descriptor is moved to `offset`, read as `read` reads it and
/// moved back: three calls of dos's where POSIX has one. The opener is
/// one task at a time, so nothing of its own comes between them.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `read`, `pwrite`, `lseek`
pub fn pread(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, count: usize, offset: libc.off_t) callconv(.c) libc.ssize_t {
    const description = _fd.fileOf(base, fd, libc.ESPIPE) orelse return -1;
    if (offset < 0) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    const was = _fd.position(base, description);
    if (was < 0 or !_fd.moveTo(base, description, offset)) return -1;
    const got = _io.readFile(base, description, @ptrCast(buffer), count);
    const code = base.errno_value;
    _ = _fd.moveTo(base, description, was);
    base.errno_value = code;
    return got;
}
