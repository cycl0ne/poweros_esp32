// SPDX-License-Identifier: MIT
//! recvfrom: bytes received, and who sent them.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Receives a datagram and its sender's address, or bytes from a
/// socket's peer.
///
/// SYNOPSIS:
/// ```zig
/// fn recvfrom(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, length: usize, flags: c_int,
///     from: ?*libc.sockaddr, from_length: ?*libc.socklen_t) libc.ssize_t
/// ```
///
/// SINCE: 1.3. LVO -1740.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `buffer`, `length`: the room for the bytes.
/// - `flags`: as `recv` takes them.
/// - `from`: where the sender's address goes, or null.
/// - `from_length`: in, the room at `from`; out, the address's size.
///   Null with a null `from`.
///
/// RESULT:
/// How many bytes were put in `buffer`, as `recv` answers; -1 with
/// errno as `recv`.
///
/// BEHAVIOR:
/// The stack's `RecvFrom`. A stream socket's sender is its peer, and
/// `from` is left as it was.
///
/// CONTEXT:
/// - Waits: as `recv`.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `recv`, `sendto`, bsdsocket.library's `RecvFrom`
pub fn recvfrom(base: *LibCBase, fd: c_int, buffer: ?*anyopaque, length: usize, flags: c_int, from: ?*libc.sockaddr, from_length: ?*libc.socklen_t) callconv(.c) libc.ssize_t {
    const named = _socket.of(base, fd) orelse return -1;
    var none: u8 = 0;
    const room: *anyopaque = buffer orelse @ptrCast(&none);
    const size = if (buffer == null) 0 else _socket.length(length);
    return _socket.answer(base, named.sb, named.sb.RecvFrom(named.socket, room, size, @bitCast(flags), from, from_length));
}
