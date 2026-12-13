// SPDX-License-Identifier: MIT
//! bind: a socket given its own address.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Gives a socket the address and port it is reached at.
///
/// SYNOPSIS:
/// ```zig
/// fn bind(base: *LibCBase, fd: c_int, address: *const libc.sockaddr, length: libc.socklen_t) c_int
/// ```
///
/// SINCE: 1.3. LVO -1716.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `address`: a `sockaddr_in` or `sockaddr_in6`: INADDR_ANY for
///   every address of the machine, port 0 for one the stack chooses.
/// - `length`: the address's size.
///
/// RESULT:
/// 0. -1 with errno EBADF, ENOTSOCK, EINVAL (bound already, or an
/// address that is none), EAFNOSUPPORT, EADDRINUSE, EADDRNOTAVAIL.
///
/// BEHAVIOR:
/// The stack's `Bind`. A port another socket has is refused unless
/// both set SO_REUSEADDR as the stack has it. Any port may be bound:
/// there is no user the low ones are kept for.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the stack's, inside the call.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `listen`, `getsockname`, `setsockopt`, bsdsocket.library's `Bind`
pub fn bind(base: *LibCBase, fd: c_int, address: *const libc.sockaddr, length: libc.socklen_t) callconv(.c) c_int {
    const named = _socket.of(base, fd) orelse return -1;
    return _socket.answer(base, named.sb, named.sb.Bind(named.socket, address, length));
}
