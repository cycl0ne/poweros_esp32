// SPDX-License-Identifier: MIT
//! recv: bytes received from a socket.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Receives bytes from a socket.
///
/// SYNOPSIS:
/// ```zig
/// fn recv(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, length: usize, flags: c_int) libc.ssize_t
/// ```
///
/// SINCE: 1.3. LVO -1732.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `buffer`: where the bytes go; `length` bytes of room.
/// - `length`: the room.
/// - `flags`: 0, or MSG_PEEK (the bytes stay to be read again),
///   MSG_DONTWAIT (this call does not wait) and MSG_OOB (the urgent
///   byte of a stream socket) or'ed.
///
/// RESULT:
/// How many bytes were put in `buffer`: 0 when a stream's peer has
/// closed its side. -1 with errno EBADF, ENOTSOCK, ENOTCONN for a
/// stream socket that never had a connection, EAGAIN when nothing is
/// there and the call may not wait or SO_RCVTIMEO passed, ECONNRESET,
/// ETIMEDOUT, EINTR for a break.
///
/// BEHAVIOR:
/// The stack's `Recv`. A stream socket answers what has come, up to
/// `length`, and waits only while there is nothing. A datagram socket
/// answers one datagram; what does not fit `buffer` is lost. `read`
/// on the descriptor is this call without flags.
///
/// CONTEXT:
/// - Waits: yes, until something came, unless O_NONBLOCK or
///   MSG_DONTWAIT say otherwise, and at most SO_RCVTIMEO.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `recvfrom`, `send`, `read`, `select`, bsdsocket.library's `Recv`
pub fn recv(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, length: usize, flags: c_int) callconv(.c) libc.ssize_t {
    const named = _socket.of(base, fd) orelse return -1;
    var none: u8 = 0;
    const room: *anyopaque = buffer orelse @ptrCast(&none);
    return _socket.answer(base, named.sb, named.sb.Recv(named.socket, room, if (buffer == null) 0 else _socket.length(length), @bitCast(flags)));
}
