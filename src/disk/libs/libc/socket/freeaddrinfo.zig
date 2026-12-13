// SPDX-License-Identifier: MIT
//! freeaddrinfo: a list of getaddrinfo's given back.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Gives back a list `getaddrinfo` answered.
///
/// SYNOPSIS:
/// ```zig
/// fn freeaddrinfo(base: *LibCBase, list: ?*libc.addrinfo) void
/// ```
///
/// SINCE: 1.3. LVO -1792.
///
/// INPUTS:
/// - `list`: the first entry of a list of `getaddrinfo`'s, or null,
///   which does nothing.
///
/// BEHAVIOR:
/// The stack's `FreeAddrInfo`: every entry, its address and its name
/// are freed.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The list is gone: nothing of it may be used after.
///
/// SEE ALSO:
/// `getaddrinfo`
pub fn freeaddrinfo(base: *LibCBase, list: ?*libc.addrinfo) callconv(.c) void {
    const sb = base.posix.sockets.stack orelse return;
    if (list) |first| sb.FreeAddrInfo(first);
}
