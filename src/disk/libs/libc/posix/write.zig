// SPDX-License-Identifier: MIT
//! write: bytes written to a descriptor.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("_fd.zig");
const _io = @import("_io.zig");
const _socket = @import("../socket/_socket.zig");

/// Writes `count` bytes to a descriptor.
///
/// SYNOPSIS:
/// ```zig
/// fn write(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, count: usize) libc.ssize_t
/// ```
///
/// SINCE: 1.2. LVO -1524.
///
/// INPUTS:
/// - `fd`: the descriptor.
/// - `buffer`: the bytes. Null will do when `count` is 0; with bytes to
///   write it is -1 and EFAULT.
/// - `count`: how many. 0 writes nothing and answers 0.
///
/// RESULT:
/// How many bytes were written: `count`, or fewer when the disk
/// filled after some, or a socket took a part. -1 with errno EBADF for
/// no descriptor or one opened for reading alone, EISDIR for a
/// directory, ENOSPC for a disk with no room, EACCES for a file
/// protected from writing, EPIPE for a pipe nobody reads, or what dos
/// or bsdsocket.library failed with.
///
/// BEHAVIOR:
/// A file is written where the descriptor stands, and the descriptor
/// moves on (dos's `Write`): at the file's end when it was opened with
/// O_APPEND, and after the file was grown with zeros when `lseek` put
/// the descriptor past the end. The bytes are with the file's handler
/// when the call is back: a descriptor holds nothing back. A socket is
/// written as `send` writes it, without flags.
///
/// A stream on the same handle shares the place: what it holds to be
/// written is written out first, so `printf` and then `write(1, ...)`
/// come out in that order.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler, or a socket's room.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// BUGS:
/// O_APPEND looks for the file's end and then writes: what another
/// program adds between the two is written over.
///
/// SEE ALSO:
/// `read`, `pwrite`, `lseek`, `fsync`
pub fn write(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, count: usize) callconv(.c) libc.ssize_t {
    const description = _fd.get(base, fd) orelse return -1;
    switch (description.kind) {
        .file => return _io.writeFile(base, description, @ptrCast(buffer), count),
        .socket => return _socket.write(base, description, buffer, count),
        .directory => _errno.set(base, libc.EISDIR),
        .gone => _errno.set(base, libc.EBADF),
    }
    return -1;
}
