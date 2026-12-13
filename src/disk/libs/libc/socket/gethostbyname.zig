// SPDX-License-Identifier: MIT
//! gethostbyname: a host's IPv4 addresses, the old way.

const sdk = @import("sdk");
const libc = sdk.libc;
const bsd = sdk.bsdsocket;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Finds a host's IPv4 addresses by its name.
///
/// SYNOPSIS:
/// ```zig
/// fn gethostbyname(base: *LibCBase, name: [*:0]const u8) ?*libc.hostent
/// ```
///
/// SINCE: 1.3. LVO -1804.
///
/// INPUTS:
/// - `name`: the host's name, or an IPv4 address as dotted text.
///
/// RESULT:
/// A `hostent`: the name, and up to eight addresses of 4 bytes in
/// network order (`h_addr_list`, ended by null; `h_addr` is the
/// first). Null with `h_errno` saying why: HOST_NOT_FOUND, NO_DATA,
/// TRY_AGAIN, NO_RECOVERY - the last also when bsdsocket.library
/// cannot be opened.
///
/// BEHAVIOR:
/// The stack's `GetHostByName`: dotted text is its own answer; a name
/// is looked for in the hosts file, then asked of the name servers.
/// errno is not set: `h_errno` is.
///
/// CONTEXT:
/// - Waits: yes, for the name servers.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a process, for a name.
///
/// OWNERSHIP:
/// The `hostent` is the stack's, one for the opener: the next lookup
/// writes over it.
///
/// NOTES:
/// IPv4 alone. `getaddrinfo` finds both families and is the call for
/// a new program.
///
/// SEE ALSO:
/// `getaddrinfo`, `libc_h_errno`, bsdsocket.library's `GetHostByName`
pub fn gethostbyname(base: *LibCBase, name: [*:0]const u8) callconv(.c) ?*libc.hostent {
    const sockets = &base.posix.sockets;
    const kept = base.errno_value;
    const sb = _socket.stack(base) orelse {
        base.errno_value = kept;
        sockets.host_error = libc.NO_RECOVERY;
        return null;
    };
    if (sb.GetHostByName(name)) |found| return found;
    var why: usize = 0;
    const tags = [_]sdk.utility.TagItem{
        .{ .tag = bsd.SBTM_GETREF(bsd.SBTC_HERRNO), .data = @intFromPtr(&why) },
        .{},
    };
    sockets.host_error = if (sb.SocketBaseTagList(&tags) == 0 and why != 0) @intCast(why & 0xFF) else libc.HOST_NOT_FOUND;
    return null;
}
