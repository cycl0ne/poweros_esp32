// SPDX-License-Identifier: MIT
//! getsockname: the address a socket is bound to.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Answers a socket's own address and port.
///
/// SYNOPSIS:
/// ```zig
/// fn getsockname(base: *LibCBase, fd: c_int, address: *libc.sockaddr, length: *libc.socklen_t) c_int
/// ```
///
/// SINCE: 1.3. LVO -1756.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `address`: where the address goes: room for a
///   `sockaddr_storage` holds any.
/// - `length`: in, the room at `address`; out, the address's size.
///
/// RESULT:
/// 0. -1 with errno EBADF, ENOTSOCK, EINVAL.
///
/// BEHAVIOR:
/// The stack's `GetSockName`: the port `bind` with port 0, `connect`
/// or the first datagram sent chose, and the address once the socket
/// has one. An address that does not fit its room is cut.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the stack's, inside the call.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `getpeername`, `bind`, bsdsocket.library's `GetSockName`
pub fn getsockname(base: *LibCBase, fd: c_int, address: *libc.sockaddr, length: *libc.socklen_t) callconv(.c) c_int {
    const named = _socket.of(base, fd) orelse return -1;
    return _socket.answer(base, named.sb, named.sb.GetSockName(named.socket, address, length));
}
