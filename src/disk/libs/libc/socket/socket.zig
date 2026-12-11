// SPDX-License-Identifier: MIT
//! socket: a socket made, under a descriptor.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("../posix/_fd.zig");
const _socket = @import("_socket.zig");

/// Makes a socket and answers its descriptor.
///
/// SYNOPSIS:
/// ```zig
/// fn socket(base: *LibCBase, domain: c_int, kind: c_int, protocol: c_int) c_int
/// ```
///
/// SINCE: 1.3. LVO -1708.
///
/// INPUTS:
/// - `domain`: AF_INET or AF_INET6.
/// - `kind`: SOCK_STREAM, SOCK_DGRAM or SOCK_RAW, with SOCK_NONBLOCK
///   and SOCK_CLOEXEC or'ed in at will.
/// - `protocol`: 0 for the kind's own, or IPPROTO_TCP, IPPROTO_UDP,
///   and for SOCK_RAW the protocol the socket speaks.
///
/// RESULT:
/// The descriptor: the lowest number free in the opener's table. -1
/// with errno ENETDOWN when bsdsocket.library cannot be opened,
/// EAFNOSUPPORT, ESOCKTNOSUPPORT or EPROTONOSUPPORT for what the stack
/// does not have, EMFILE when the table or the stack's own is full,
/// ENOMEM.
///
/// BEHAVIOR:
/// The first socket call of an opener opens bsdsocket.library for it;
/// closing libc.library closes it. The stack's `Socket` makes the
/// socket, and the descriptor table takes it as it takes a file:
/// `read`, `write`, `close`, `dup`, `dup2`, `fcntl` and `fstat` work on
/// the number, `select` and `poll` take it among files. SOCK_NONBLOCK
/// is O_NONBLOCK set from the start, SOCK_CLOEXEC is FD_CLOEXEC.
///
/// CONTEXT:
/// - Waits: yes, the first time: bsdsocket.library is loaded.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do, where the library is in memory. The
///   task that makes the opener's first socket call is the one all its
///   socket calls belong to (`socket/_socket.zig`).
///
/// OWNERSHIP:
/// The socket is the opener's until `close`; closing the library
/// closes what is left.
///
/// NOTES:
/// There is no AF_UNIX, and no `socketpair`.
///
/// SEE ALSO:
/// `connect`, `bind`, `close`, bsdsocket.library's `Socket`
pub fn socket(base: *LibCBase, domain: c_int, kind: c_int, protocol: c_int) callconv(.c) c_int {
    const sb = _socket.stack(base) orelse return -1;
    const extra = libc.SOCK_NONBLOCK | libc.SOCK_CLOEXEC;
    const made = sb.Socket(domain, kind & ~extra, protocol);
    if (made < 0) {
        _socket.fail(base, sb);
        return -1;
    }
    const fd = _socket.open(base, sb, made, 0, if (kind & libc.SOCK_CLOEXEC != 0) libc.FD_CLOEXEC else 0);
    if (fd < 0) return -1;
    if (kind & libc.SOCK_NONBLOCK != 0) {
        const named = _socket.of(base, fd).?;
        if (!_socket.setNonBlocking(base, named.description, true)) {
            const kept = base.errno_value;
            _ = _fd.close(base, fd);
            _errno.set(base, kept);
            return -1;
        }
    }
    return fd;
}
