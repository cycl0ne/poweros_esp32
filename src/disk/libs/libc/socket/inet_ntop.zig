// SPDX-License-Identifier: MIT
//! inet_ntop: an address written as text.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Writes an IPv4 or IPv6 address as text.
///
/// SYNOPSIS:
/// ```zig
/// fn inet_ntop(base: *LibCBase, family: c_int, address: *const anyopaque, text: [*]u8, size: libc.socklen_t) ?[*:0]const u8
/// ```
///
/// SINCE: 1.3. LVO -1776.
///
/// INPUTS:
/// - `family`: AF_INET or AF_INET6.
/// - `address`: an `in_addr` or an `in6_addr`, in network order.
/// - `text`: where the text goes.
/// - `size`: the room there: INET_ADDRSTRLEN (16) holds any IPv4
///   address, INET6_ADDRSTRLEN (46) any IPv6 one.
///
/// RESULT:
/// `text`. Null with errno EAFNOSUPPORT for another family, ENOSPC
/// when the text and its NUL do not fit, ENETDOWN when
/// bsdsocket.library cannot be opened.
///
/// BEHAVIOR:
/// The stack's `Inet_NtoP`: IPv4 as four decimal numbers with dots
/// between; IPv6 in lower case, the longest run of zero groups as
/// `::`, an IPv4 address mapped into IPv6 with its last 32 bits
/// dotted.
///
/// CONTEXT:
/// - Waits: yes, the first time: bsdsocket.library is loaded.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// SEE ALSO:
/// `inet_pton`, `libc_inet_ntoa`, `getnameinfo`
pub fn inet_ntop(base: *LibCBase, family: c_int, address: *const anyopaque, text: [*]u8, size: libc.socklen_t) callconv(.c) ?[*:0]const u8 {
    const sb = _socket.stack(base) orelse return null;
    return sb.Inet_NtoP(family, address, text, size) orelse {
        _socket.fail(base, sb);
        return null;
    };
}
