// SPDX-License-Identifier: MIT
//! read: bytes read from a descriptor.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("_fd.zig");
const _io = @import("_io.zig");
const _socket = @import("../socket/_socket.zig");

/// Reads up to `count` bytes from a descriptor.
///
/// SYNOPSIS:
/// ```zig
/// fn read(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, count: usize) libc.ssize_t
/// ```
///
/// SINCE: 1.2. LVO -1520.
///
/// INPUTS:
/// - `fd`: the descriptor.
/// - `buffer`: where the bytes go; `count` bytes of room. Null will do
///   when `count` is 0; with bytes wanted it is -1 and EFAULT.
/// - `count`: how many are wanted. 0 reads nothing and answers 0.
///
/// RESULT:
/// How many bytes were read: 0 at a file's end, and when a socket's
/// peer has closed. -1 with errno EBADF for no descriptor or one
/// opened for writing alone, EISDIR for a directory, EAGAIN for a
/// console or socket with O_NONBLOCK that has nothing, or what dos or
/// bsdsocket.library failed with.
///
/// BEHAVIOR:
/// A file is read where the descriptor stands, and the descriptor
/// moves on (dos's `Read`). Fewer bytes than asked come at the file's
/// end and from a console, which answers the line typed; before a
/// console is read, what the standard output and error streams hold
/// is written out. A socket is read as `recv` reads it, without flags.
///
/// A stream on the same handle shares the place: bytes it read ahead
/// are read here first (`posix/_fd.zig`). What `ungetc` pushed back is
/// the stream's alone.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler, a line at a console, a
///   socket's bytes.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `write`, `pread`, `lseek`, `libc_open`
pub fn read(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, count: usize) callconv(.c) libc.ssize_t {
    const description = _fd.get(base, fd) orelse return -1;
    switch (description.kind) {
        .file => return _io.readFile(base, description, @ptrCast(buffer), count),
        .socket => return _socket.read(base, description, buffer, count),
        .directory => _errno.set(base, libc.EISDIR),
        .gone => _errno.set(base, libc.EBADF),
    }
    return -1;
}
