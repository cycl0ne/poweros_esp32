// SPDX-License-Identifier: MIT
//! accept: a connection taken from a listener, under a descriptor.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Takes the next connection that waits at a listener.
///
/// SYNOPSIS:
/// ```zig
/// fn accept(base: *LibCBase, fd: c_int, address: ?*libc.sockaddr, length: ?*libc.socklen_t) c_int
/// ```
///
/// SINCE: 1.3. LVO -1724.
///
/// INPUTS:
/// - `fd`: a listener's descriptor.
/// - `address`: where the peer's address goes, or null.
/// - `length`: in, the room at `address`; out, the address's size.
///   Null with a null `address`.
///
/// RESULT:
/// The connection's descriptor: the lowest number free in the table.
/// -1 with errno EBADF, ENOTSOCK, EINVAL for a socket that does not
/// listen, EAGAIN when none waits and the listener has O_NONBLOCK,
/// EMFILE (the connection keeps waiting when it is the stack's table
/// that is full, and is closed when it is the descriptors'), EINTR
/// for a break.
///
/// BEHAVIOR:
/// The stack's `Accept`: with no connection waiting, the call waits
/// for one. The new socket is connected, and waits in its calls as the
/// listener does: it has the listener's O_NONBLOCK. The listener goes
/// on listening.
///
/// CONTEXT:
/// - Waits: yes, without O_NONBLOCK.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// OWNERSHIP:
/// The new socket is the opener's until `close`.
///
/// SEE ALSO:
/// `listen`, `select`, `getpeername`, bsdsocket.library's `Accept`
pub fn accept(base: *LibCBase, fd: c_int, address: ?*libc.sockaddr, length: ?*libc.socklen_t) callconv(.c) c_int {
    const named = _socket.of(base, fd) orelse return -1;
    const taken = named.sb.Accept(named.socket, address, length);
    if (taken < 0) {
        _socket.fail(base, named.sb);
        return -1;
    }
    return _socket.open(base, named.sb, taken, named.description.status & libc.O_NONBLOCK, 0);
}
