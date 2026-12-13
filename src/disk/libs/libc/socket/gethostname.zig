// SPDX-License-Identifier: MIT
//! gethostname: the machine's name on the network.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _socket = @import("_socket.zig");

/// Writes the machine's host name.
///
/// SYNOPSIS:
/// ```zig
/// fn gethostname(base: *LibCBase, name: [*]u8, size: usize) c_int
/// ```
///
/// SINCE: 1.3. LVO -1812.
///
/// INPUTS:
/// - `name`: where the name and its NUL go.
/// - `size`: the room there: HOST_NAME_MAX + 1 holds any.
///
/// RESULT:
/// 0. -1 with errno ENAMETOOLONG when the name and its NUL do not
/// fit; `name` is then untouched.
///
/// BEHAVIOR:
/// The stack's `GetHostName`: the name in `ENVARC:Sys/net/hostname`,
/// or "poweros" without one. On a machine whose bsdsocket.library
/// cannot be opened the name is "localhost".
///
/// CONTEXT:
/// - Waits: yes: bsdsocket.library is loaded the first time, and the
///   name's file read.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a process.
///
/// SEE ALSO:
/// `getaddrinfo`, bsdsocket.library's `GetHostName`
pub fn gethostname(base: *LibCBase, name: [*]u8, size: usize) callconv(.c) c_int {
    const kept = base.errno_value;
    if (_socket.stack(base)) |sb| {
        if (sb.GetHostName(name, _socket.length(size)) == 0) return 0;
    } else {
        base.errno_value = kept;
        const alone = "localhost";
        if (size > alone.len) {
            @memcpy(name[0..alone.len], alone);
            name[alone.len] = 0;
            return 0;
        }
    }
    _errno.set(base, libc.ENAMETOOLONG);
    return -1;
}
