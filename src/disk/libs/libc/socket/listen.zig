// SPDX-License-Identifier: MIT
//! listen: a stream socket made to take connections.

const sdk = @import("sdk");
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Makes a bound stream socket a listener.
///
/// SYNOPSIS:
/// ```zig
/// fn listen(base: *LibCBase, fd: c_int, backlog: c_int) c_int
/// ```
///
/// SINCE: 1.3. LVO -1720.
///
/// INPUTS:
/// - `fd`: a stream socket's descriptor, bound.
/// - `backlog`: how many connections may wait to be accepted; the
///   stack keeps at most SOMAXCONN.
///
/// RESULT:
/// 0. -1 with errno EBADF, ENOTSOCK, EOPNOTSUPP for a socket that is
/// no stream socket, EINVAL, EADDRINUSE.
///
/// BEHAVIOR:
/// The stack's `Listen`. Connections that come are taken up to the
/// backlog and wait for `accept`; `select` and `poll` say the listener
/// is readable while one waits.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the stack's, inside the call.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `bind`, `accept`, bsdsocket.library's `Listen`
pub fn listen(base: *LibCBase, fd: c_int, backlog: c_int) callconv(.c) c_int {
    const named = _socket.of(base, fd) orelse return -1;
    return _socket.answer(base, named.sb, named.sb.Listen(named.socket, backlog));
}
