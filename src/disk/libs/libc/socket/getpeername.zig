// SPDX-License-Identifier: MIT
//! getpeername: the address a socket is connected to.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Answers the address and port of a connected socket's peer.
///
/// SYNOPSIS:
/// ```zig
/// fn getpeername(base: *LibCBase, fd: c_int, address: *libc.sockaddr, length: *libc.socklen_t) c_int
/// ```
///
/// SINCE: 1.3. LVO -1760.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `address`: where the address goes.
/// - `length`: in, the room at `address`; out, the address's size.
///
/// RESULT:
/// 0. -1 with errno EBADF, ENOTSOCK, EINVAL, ENOTCONN for a socket
/// without a peer.
///
/// BEHAVIOR:
/// The stack's `GetPeerName`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the stack's, inside the call.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `getsockname`, `connect`, `accept`, bsdsocket.library's
/// `GetPeerName`
pub fn getpeername(base: *LibCBase, fd: c_int, address: *libc.sockaddr, length: *libc.socklen_t) callconv(.c) c_int {
    const named = _socket.of(base, fd) orelse return -1;
    return _socket.answer(base, named.sb, named.sb.GetPeerName(named.socket, address, length));
}
