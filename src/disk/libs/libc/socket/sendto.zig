// SPDX-License-Identifier: MIT
//! sendto: bytes sent to an address.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Sends a datagram to an address, or bytes to a socket's peer.
///
/// SYNOPSIS:
/// ```zig
/// fn sendto(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, length: usize, flags: c_int,
///     to: ?*const libc.sockaddr, to_length: libc.socklen_t) libc.ssize_t
/// ```
///
/// SINCE: 1.3. LVO -1736.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `buffer`, `length`: the bytes. A null `buffer` will do when
///   `length` is 0; with bytes to send it is -1 and EFAULT.
/// - `flags`: as `send` takes them.
/// - `to`: whom the datagram is for, or null for the peer of a
///   connected socket.
/// - `to_length`: the address's size; 0 with a null `to`.
///
/// RESULT:
/// How many bytes were taken. -1 with errno as `send`, and EISCONN for
/// an address given to a connected socket, EAFNOSUPPORT, ENETUNREACH
/// and EHOSTUNREACH when there is no way to the address.
///
/// BEHAVIOR:
/// The stack's `SendTo`. A datagram socket that is not bound yet is
/// bound to a port of its own by the first datagram it sends.
///
/// CONTEXT:
/// - Waits: as `send`.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `send`, `recvfrom`, bsdsocket.library's `SendTo`
pub fn sendto(base: *LibCBase, fd: c_int, buffer: ?*const anyopaque, length: usize, flags: c_int, to: ?*const libc.sockaddr, to_length: libc.socklen_t) callconv(.c) libc.ssize_t {
    const named = _socket.of(base, fd) orelse return -1;
    // A null buffer stands for no bytes, and for no others.
    if (buffer == null and length != 0) return _socket.noBuffer(base);
    const bytes: *const anyopaque = buffer orelse @ptrCast(&nothing);
    return _socket.answer(base, named.sb, named.sb.SendTo(named.socket, bytes, _socket.length(length), @bitCast(flags), to, to_length));
}

/// What a null buffer of no bytes stands on.
const nothing: u8 = 0;
