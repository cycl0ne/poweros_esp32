// SPDX-License-Identifier: MIT
//! Sockets: a descriptor of the opener's table whose description is a
//! socket of bsdsocket.library's. This file has what every socket call
//! starts with - the stack opened, the descriptor looked up, an error
//! number turned into errno's - and what the calls on descriptors
//! (`read`, `write`, `close`, `fcntl`) ask of a socket.
//!
//! **The stack is opened late.** libc.library opens and works on a
//! machine without a network: bsdsocket.library is opened for an opener
//! by the first of its calls that needs it (`stack`), and closed with
//! the opener's base. A call that needs it and cannot have it fails
//! with errno ENETDOWN.
//!
//! **Whose task.** A base of bsdsocket.library's belongs to the task
//! that opened it: its calls wait on a signal of that task. So the
//! socket calls are the task's that made the first of them - for a C
//! program, the one `main` runs on.
//!
//! **Two numbers.** A socket has the stack's number, which only this
//! library sees (`Description.socket`), and the descriptor's, which the
//! program has: the lowest free number of the table, among its files.
//! `dup` and `dup2` give a socket a second number of the table; the
//! stack's socket is closed when the last of them is.
//!
//! **Error numbers.** The stack counts its errors as BSD does and errno
//! as most systems do (`sdk/libs/libc/libc.zig`): `errnoOf` turns the
//! first into the second, so that a program reads `ECONNREFUSED` and
//! finds what its `errno.h` calls so. EWOULDBLOCK is EAGAIN.
//!
//! **A break.** The stack ends a wait when the task is sent a break
//! (Ctrl-C) and takes the signal: the call fails with errno EINTR, and
//! a program that calls again waits again.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const bsd = sdk.bsdsocket;
const SocketBase = sdk.interface.bsdsocket.SocketBase;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("../posix/_fd.zig");

/// What the socket calls keep for an opener.
pub const Sockets = extern struct {
    /// bsdsocket.library, opened by the first call that needed it.
    stack: ?*SocketBase = null,
    /// `h_errno`: why `gethostbyname` found nothing.
    host_error: c_int = 0,
};

/// The opener's base of bsdsocket.library's, opened now if it was not.
/// Null with errno ENETDOWN when there is none to open.
pub fn stack(base: *LibCBase) ?*SocketBase {
    const sockets = &base.posix.sockets;
    if (sockets.stack) |sb| return sb;
    const lib = base.sys_base.OpenLibrary(bsd.SOCKETNAME, 1) orelse {
        _errno.set(base, libc.ENETDOWN);
        return null;
    };
    sockets.stack = @ptrCast(lib);
    return sockets.stack;
}

/// The stack closed, after every socket of the table was: the library
/// is being closed.
pub fn closeAll(base: *LibCBase) void {
    const sockets = &base.posix.sockets;
    if (sockets.stack) |sb| base.sys_base.CloseLibrary(sb.lib());
    sockets.stack = null;
}

/// errno's number for one of the stack's.
pub fn errnoOf(code: i32) c_int {
    return switch (code) {
        // Up to here the two count alike.
        1...34 => code,
        bsd.EWOULDBLOCK => libc.EAGAIN,
        bsd.EINPROGRESS => libc.EINPROGRESS,
        bsd.EALREADY => libc.EALREADY,
        bsd.ENOTSOCK => libc.ENOTSOCK,
        bsd.EDESTADDRREQ => libc.EDESTADDRREQ,
        bsd.EMSGSIZE => libc.EMSGSIZE,
        bsd.EPROTOTYPE => libc.EPROTOTYPE,
        bsd.ENOPROTOOPT => libc.ENOPROTOOPT,
        bsd.EPROTONOSUPPORT => libc.EPROTONOSUPPORT,
        bsd.ESOCKTNOSUPPORT => libc.ESOCKTNOSUPPORT,
        bsd.EOPNOTSUPP => libc.EOPNOTSUPP,
        bsd.EPFNOSUPPORT => libc.EPFNOSUPPORT,
        bsd.EAFNOSUPPORT => libc.EAFNOSUPPORT,
        bsd.EADDRINUSE => libc.EADDRINUSE,
        bsd.EADDRNOTAVAIL => libc.EADDRNOTAVAIL,
        bsd.ENETDOWN => libc.ENETDOWN,
        bsd.ENETUNREACH => libc.ENETUNREACH,
        bsd.ENETRESET => libc.ENETRESET,
        bsd.ECONNABORTED => libc.ECONNABORTED,
        bsd.ECONNRESET => libc.ECONNRESET,
        bsd.ENOBUFS => libc.ENOBUFS,
        bsd.EISCONN => libc.EISCONN,
        bsd.ENOTCONN => libc.ENOTCONN,
        bsd.ESHUTDOWN => libc.ESHUTDOWN,
        bsd.ETOOMANYREFS => libc.ENOBUFS,
        bsd.ETIMEDOUT => libc.ETIMEDOUT,
        bsd.ECONNREFUSED => libc.ECONNREFUSED,
        bsd.EHOSTDOWN => libc.EHOSTDOWN,
        bsd.EHOSTUNREACH => libc.EHOSTUNREACH,
        else => libc.EIO,
    };
}

/// errno set from what the stack's call that failed just now said.
pub fn fail(base: *LibCBase, sb: *SocketBase) void {
    _errno.set(base, errnoOf(sb.Errno()));
}

/// What a call of the stack's answered, as the C call answers it: the
/// number, or -1 with errno.
pub fn answer(base: *LibCBase, sb: *SocketBase, result: i32) c_int {
    if (result >= 0) return result;
    fail(base, sb);
    return -1;
}

/// A descriptor that is a socket: the stack and its number there.
pub const Named = struct {
    sb: *SocketBase,
    socket: i32,
    description: *_fd.Description,
};

/// The socket a descriptor names. Null with errno EBADF for a number
/// that names nothing and ENOTSOCK for a file or a directory.
pub fn of(base: *LibCBase, fd: c_int) ?Named {
    const description = _fd.get(base, fd) orelse return null;
    const sb = base.posix.sockets.stack;
    if (description.kind != .socket or sb == null) {
        _errno.set(base, libc.ENOTSOCK);
        return null;
    }
    return .{ .sb = sb.?, .socket = description.socket, .description = description };
}

/// A socket the stack just made given the lowest free descriptor, its
/// status flags `status` and its descriptor's flags `flags`. -1 with
/// errno, the socket closed, when the table has no number or no memory
/// for it.
pub fn open(base: *LibCBase, sb: *SocketBase, socket: i32, status: c_int, flags: c_int) c_int {
    const fd = _fd.open(base, .{ .kind = .socket, .owned = true, .socket = socket, .status = libc.O_RDWR | status }, flags);
    if (fd < 0) _ = sb.CloseSocket(socket);
    return fd;
}

/// A length of C's as the stack takes one: it counts in 32 bits, and
/// answers how much it took in 31.
pub fn length(count: usize) u32 {
    return @intCast(@min(count, std.math.maxInt(i32)));
}

/// A socket of the stack's closed. False with errno.
pub fn closeSocket(base: *LibCBase, socket: i32) bool {
    const sb = base.posix.sockets.stack orelse return true;
    if (sb.CloseSocket(socket) == 0) return true;
    fail(base, sb);
    return false;
}

/// Bytes asked of a null buffer, or to be sent from one: -1 with errno
/// EFAULT. A null buffer goes with a length of 0 alone.
pub fn noBuffer(base: *LibCBase) isize {
    _errno.set(base, libc.EFAULT);
    return -1;
}

/// `read` on a socket: `recv` without flags.
pub fn read(base: *LibCBase, description: *_fd.Description, buffer: ?*anyopaque, count: usize) isize {
    const sb = base.posix.sockets.stack.?;
    if (count == 0) return 0;
    const room = buffer orelse return noBuffer(base);
    return answer(base, sb, sb.Recv(description.socket, room, length(count), 0));
}

/// `write` on a socket: `send` without flags.
pub fn write(base: *LibCBase, description: *_fd.Description, buffer: ?*const anyopaque, count: usize) isize {
    const sb = base.posix.sockets.stack.?;
    if (count == 0) return 0;
    const bytes = buffer orelse return noBuffer(base);
    return answer(base, sb, sb.Send(description.socket, bytes, length(count), 0));
}

/// O_NONBLOCK set or cleared on a socket: the stack is told (FIONBIO),
/// and the description's status flags say so. False with errno.
pub fn setNonBlocking(base: *LibCBase, description: *_fd.Description, on: bool) bool {
    const sb = base.posix.sockets.stack.?;
    var value: i32 = @intFromBool(on);
    if (sb.IoctlSocket(description.socket, bsd.FIONBIO, &value) != 0) {
        fail(base, sb);
        return false;
    }
    description.status = (description.status & ~libc.O_NONBLOCK) | (if (on) libc.O_NONBLOCK else 0);
    return true;
}
