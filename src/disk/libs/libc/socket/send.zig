// SPDX-License-Identifier: MIT
//! send: bytes sent on a connected socket.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Sends bytes to a socket's peer.
///
/// SYNOPSIS:
/// ```zig
/// fn send(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, length: usize, flags: c_int) libc.ssize_t
/// ```
///
/// SINCE: 1.3. LVO -1728.
///
/// INPUTS:
/// - `fd`: a connected socket's descriptor.
/// - `buffer`: the bytes. Null will do when `length` is 0; with bytes
///   to send it is -1 and EFAULT.
/// - `length`: how many. 0 sends nothing on a stream socket and an
///   empty datagram on a datagram socket.
/// - `flags`: 0, or MSG_DONTWAIT (this call does not wait) and
///   MSG_OOB (urgent data on a stream socket) or'ed.
///
/// RESULT:
/// How many bytes were taken. -1 with errno EBADF, ENOTSOCK,
/// EDESTADDRREQ or ENOTCONN for a socket without a peer, EMSGSIZE for
/// a datagram too long, EAGAIN when it would wait and may not, EPIPE
/// after the sending was shut down, ECONNRESET, ETIMEDOUT, ENOBUFS,
/// EINTR for a break.
///
/// BEHAVIOR:
/// The stack's `Send`. A stream socket takes the bytes into its send
/// buffer and waits while that is full; a datagram socket sends one
/// datagram. `write` on the descriptor is this call without flags.
/// Nothing ends the program when the peer is gone: there is no
/// SIGPIPE, the call fails.
///
/// CONTEXT:
/// - Waits: yes, for room in a stream socket's buffer, unless
///   O_NONBLOCK or MSG_DONTWAIT say otherwise, and at most SO_SNDTIMEO.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `sendto`, `recv`, `write`, bsdsocket.library's `Send`
pub fn send(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, length: usize, flags: c_int) callconv(.c) libc.ssize_t {
    const named = _socket.of(base, fd) orelse return -1;
    // A null buffer stands for no bytes, and for no others.
    if (buffer == null and length != 0) return _socket.noBuffer(base);
    const bytes: *const anyopaque = buffer orelse @ptrCast(&nothing);
    return _socket.answer(base, named.sb, named.sb.Send(named.socket, bytes, _socket.length(length), @bitCast(flags)));
}

/// What a null buffer of no bytes stands on.
const nothing: u8 = 0;
