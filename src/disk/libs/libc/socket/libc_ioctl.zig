// SPDX-License-Identifier: MIT
//! libc_ioctl: what `ioctl` does, once its argument is read.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("../posix/_fd.zig");
const _socket = @import("_socket.zig");

/// Asks or tells a descriptor one of the few things `ioctl` knows.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_ioctl(base: *LibCBase, fd: c_int, request: c_ulong, argument: ?*anyopaque) c_int
/// ```
///
/// SINCE: 1.3. LVO -1824.
///
/// INPUTS:
/// - `fd`: the descriptor.
/// - `request`: FIONBIO or FIONREAD; for a socket also what the
///   stack's `IoctlSocket` knows (SIOCATMARK).
/// - `argument`: an `int`'s address: in for FIONBIO (not 0: the
///   descriptor does not wait), out for the others.
///
/// RESULT:
/// 0. -1 with errno EBADF for a number that names nothing, EINVAL for
/// a null argument or a request a socket does not know, ENOTTY for a
/// request a file does not know.
///
/// BEHAVIOR:
/// `ioctl` in C: `sdk/libc/variadic.c` reads the one argument after
/// the request, a pointer, and makes this call.
/// - FIONBIO sets or clears O_NONBLOCK, as `fcntl` with F_SETFL does:
///   on a socket the stack is told, on a console reads look first
///   whether a line waits.
/// - FIONREAD answers how many bytes a read would get without
///   waiting: a socket's as the stack counts them, a file's from
///   where the descriptor stands to its end, 0 for what has no
///   places (NIL:). For a console it is 1 when a line waits and 0 when
///   none does: whether, not how many.
///
/// CONTEXT:
/// - Waits: for the file's handler, where it asks one.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it.
/// - Process: a Task will do for a socket: the one the opener's socket
///   calls belong to.
///
/// NOTES:
/// There are no terminal requests (TIOCGWINSZ and the like): a
/// console's size is asked of the console.
///
/// SEE ALSO:
/// `libc_fcntl`, `select`, bsdsocket.library's `IoctlSocket`
pub fn libc_ioctl(base: *LibCBase, fd: c_int, request: c_ulong, argument: ?*anyopaque) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return -1;
    const value: *align(1) c_int = @ptrCast(argument orelse {
        _errno.set(base, libc.EINVAL);
        return -1;
    });
    if (description.kind == .socket) {
        if (request == libc.FIONBIO) return if (_socket.setNonBlocking(base, description, value.* != 0)) 0 else -1;
        const sb = base.posix.sockets.stack.?;
        return _socket.answer(base, sb, sb.IoctlSocket(description.socket, @truncate(request), argument.?));
    }
    switch (request) {
        libc.FIONBIO => {
            description.status = (description.status & ~libc.O_NONBLOCK) | (if (value.* != 0) libc.O_NONBLOCK else 0);
            return 0;
        },
        libc.FIONREAD => {
            if (description.kind != .file) {
                _errno.set(base, libc.ENOTTY);
                return -1;
            }
            if (description.console) {
                value.* = @intFromBool(base.dos.WaitForChar(description.handle, 0));
                return 0;
            }
            // Asking for the length leaves the descriptor at the end:
            // it is put back. What has no places has nothing waiting.
            const kept = base.errno_value;
            const place = _fd.position(base, description);
            const size = if (place < 0) -1 else _fd.length(base, description);
            if (size >= 0) _ = _fd.moveTo(base, description, place);
            base.errno_value = kept;
            const left: i64 = if (size < 0 or place > size) 0 else size - place;
            value.* = @intCast(@min(left, 0x7FFF_FFFF));
            return 0;
        },
        else => {
            _errno.set(base, libc.ENOTTY);
            return -1;
        },
    }
}
