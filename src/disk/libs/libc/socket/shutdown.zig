// SPDX-License-Identifier: MIT
//! shutdown: one or both directions of a connection ended.

const sdk = @import("sdk");
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Ends the receiving, the sending, or both, of a socket that stays
/// open.
///
/// SYNOPSIS:
/// ```zig
/// fn shutdown(base: *LibCBase, fd: c_int, how: c_int) c_int
/// ```
///
/// SINCE: 1.3. LVO -1744.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `how`: SHUT_RD, SHUT_WR or SHUT_RDWR.
///
/// RESULT:
/// 0. -1 with errno EBADF, ENOTSOCK, EINVAL for another `how`,
/// ENOTCONN for a socket without a connection, EOPNOTSUPP for one
/// that is no stream socket.
///
/// BEHAVIOR:
/// The stack's `Shutdown`, for stream sockets alone. SHUT_WR sends
/// what is still to be sent and then the end of the stream, which the
/// peer reads as 0 bytes; the socket still receives. SHUT_RD drops
/// what waits to be read and what comes later. The descriptor stays
/// until `close`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the stack's, inside the call.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `close`, `send`, bsdsocket.library's `Shutdown`
pub fn shutdown(base: *LibCBase, fd: c_int, how: c_int) callconv(.c) c_int {
    const named = _socket.of(base, fd) orelse return -1;
    return _socket.answer(base, named.sb, named.sb.Shutdown(named.socket, how));
}
