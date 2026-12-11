// SPDX-License-Identifier: MIT
//! setsockopt: an option of a socket set.

const sdk = @import("sdk");
const libc = sdk.libc;
const bsd = sdk.bsdsocket;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _socket = @import("_socket.zig");
const _option = @import("_option.zig");

/// Sets one of a socket's options.
///
/// SYNOPSIS:
/// ```zig
/// fn setsockopt(base: *LibCBase, fd: c_int, level: c_int, option: c_int, value: ?*const anyopaque, length: libc.socklen_t) c_int
/// ```
///
/// SINCE: 1.3. LVO -1752.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `level`: whose option: SOL_SOCKET, IPPROTO_TCP, IPPROTO_IP or
///   IPPROTO_IPV6.
/// - `option`: SO_REUSEADDR, SO_KEEPALIVE, SO_BROADCAST, SO_LINGER,
///   SO_SNDBUF, SO_RCVBUF, SO_SNDTIMEO, SO_RCVTIMEO; TCP_NODELAY; the
///   multicast options of IP and IPv6; IPV6_V6ONLY.
/// - `value`: the value: an `int` for most, a `struct linger` for
///   SO_LINGER, a `struct timeval` for the two times, an `ip_mreq` or
///   `ipv6_mreq` for a group.
/// - `length`: the value's size.
///
/// RESULT:
/// 0. -1 with errno EBADF, ENOTSOCK, ENOPROTOOPT for an option the
/// stack does not have, EINVAL for a value of the wrong size or a time
/// that is none, EDOM for a time longer than the stack counts.
///
/// BEHAVIOR:
/// The stack's `SetSockOpt`, with the value as it is - but for
/// SO_SNDTIMEO and SO_RCVTIMEO, whose `struct timeval` is turned into
/// the stack's. A time of zero waits for ever. A receive that ran out
/// of its time fails with EAGAIN.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the stack's, inside the call.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `getsockopt`, bsdsocket.library's `SetSockOpt`
pub fn setsockopt(base: *LibCBase, fd: c_int, level: c_int, option: c_int, value: ?*const anyopaque, length: libc.socklen_t) callconv(.c) c_int {
    const named = _socket.of(base, fd) orelse return -1;
    const given = value orelse {
        _errno.set(base, libc.EINVAL);
        return -1;
    };
    if (_option.isTime(level, option)) {
        if (length != @sizeOf(libc.timeval)) {
            _errno.set(base, libc.EINVAL);
            return -1;
        }
        const time: *align(1) const libc.timeval = @ptrCast(given);
        const its = _option.toStack(time.*) orelse {
            _errno.set(base, if (time.tv_sec > 0xFFFF_FFFF) libc.EDOM else libc.EINVAL);
            return -1;
        };
        return _socket.answer(base, named.sb, named.sb.SetSockOpt(named.socket, level, option, &its, @sizeOf(bsd.timeval)));
    }
    return _socket.answer(base, named.sb, named.sb.SetSockOpt(named.socket, level, option, given, length));
}
