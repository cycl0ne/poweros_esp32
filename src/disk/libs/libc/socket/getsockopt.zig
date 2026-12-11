// SPDX-License-Identifier: MIT
//! getsockopt: an option of a socket read.

const sdk = @import("sdk");
const libc = sdk.libc;
const bsd = sdk.bsdsocket;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _socket = @import("_socket.zig");
const _option = @import("_option.zig");

/// Reads one of a socket's options.
///
/// SYNOPSIS:
/// ```zig
/// fn getsockopt(base: *LibCBase, fd: c_int, level: c_int, option: c_int, value: ?*anyopaque, length: ?*libc.socklen_t) c_int
/// ```
///
/// SINCE: 1.3. LVO -1748.
///
/// INPUTS:
/// - `fd`: a socket's descriptor.
/// - `level`, `option`: as `setsockopt` takes them, and SO_ERROR and
///   SO_TYPE, which can only be read.
/// - `value`: where the value goes.
/// - `length`: in, the room at `value`; out, the value's size.
///
/// RESULT:
/// 0. -1 with errno EBADF, ENOTSOCK, ENOPROTOOPT, EINVAL for a null
/// pointer or too little room.
///
/// BEHAVIOR:
/// The stack's `GetSockOpt`. SO_ERROR answers the error that waits on
/// the socket - why a connection begun without waiting failed, say -
/// as errno counts it, and takes it off the socket. SO_SNDTIMEO and
/// SO_RCVTIMEO answer a `struct timeval`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the stack's, inside the call.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `setsockopt`, `connect`, bsdsocket.library's `GetSockOpt`
pub fn getsockopt(base: *LibCBase, fd: c_int, level: c_int, option: c_int, value: ?*anyopaque, length: ?*libc.socklen_t) callconv(.c) c_int {
    const named = _socket.of(base, fd) orelse return -1;
    const room = value orelse return invalid(base);
    const size = length orelse return invalid(base);
    if (_option.isTime(level, option)) {
        if (size.* < @sizeOf(libc.timeval)) return invalid(base);
        var its: bsd.timeval = .{};
        var its_size: u32 = @sizeOf(bsd.timeval);
        if (named.sb.GetSockOpt(named.socket, level, option, &its, &its_size) != 0) {
            _socket.fail(base, named.sb);
            return -1;
        }
        const time: *align(1) libc.timeval = @ptrCast(room);
        time.* = _option.fromStack(its);
        size.* = @sizeOf(libc.timeval);
        return 0;
    }
    if (named.sb.GetSockOpt(named.socket, level, option, room, size) != 0) {
        _socket.fail(base, named.sb);
        return -1;
    }
    if (level == bsd.SOL_SOCKET and option == bsd.SO_ERROR and size.* >= @sizeOf(c_int)) {
        const pending: *align(1) c_int = @ptrCast(room);
        pending.* = if (pending.* == 0) 0 else _socket.errnoOf(pending.*);
    }
    return 0;
}

fn invalid(base: *LibCBase) c_int {
    _errno.set(base, libc.EINVAL);
    return -1;
}
