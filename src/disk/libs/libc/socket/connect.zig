// SPDX-License-Identifier: MIT
//! connect: a socket given its peer.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Connects a socket to an address.
///
/// SYNOPSIS:
/// ```zig
/// fn connect(base: *LibCBase, fd: c_int, address: *const libc.sockaddr, length: libc.socklen_t) c_int
/// ```
///
/// SINCE: 1.3. LVO -1712.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `address`: the peer: a `sockaddr_in` or a `sockaddr_in6`, its
///   port and address in network order.
/// - `length`: the address's size.
///
/// RESULT:
/// 0. -1 with errno EBADF, ENOTSOCK, EINVAL, EAFNOSUPPORT,
/// EADDRNOTAVAIL; for a stream socket also ECONNREFUSED, ETIMEDOUT,
/// ENETUNREACH, EISCONN, EALREADY, EINTR for a break, and EINPROGRESS
/// when the socket has O_NONBLOCK and the connection is on its way.
///
/// BEHAVIOR:
/// The stack's `Connect`. A stream socket waits until the connection
/// stands or failed. With O_NONBLOCK it answers EINPROGRESS at once:
/// `select` or `poll` then say the socket is writable when the
/// connection stands, and `getsockopt` with SO_ERROR says why it
/// failed if it did. A datagram socket sends nothing and only
/// remembers the peer, for `send`, `write` and `recv`.
///
/// CONTEXT:
/// - Waits: yes, for a stream socket without O_NONBLOCK.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// NOTES:
/// The address's first byte is its length and its second its family,
/// as BSD has it (`sin_len`, `sin_family`): a program sets the family
/// by name and may leave the length 0.
///
/// SEE ALSO:
/// `socket`, `getaddrinfo`, `select`, bsdsocket.library's `Connect`
pub fn connect(base: *LibCBase, fd: c_int, address: *const libc.sockaddr, length: libc.socklen_t) callconv(.c) c_int {
    const named = _socket.of(base, fd) orelse return -1;
    return _socket.answer(base, named.sb, named.sb.Connect(named.socket, address, length));
}
