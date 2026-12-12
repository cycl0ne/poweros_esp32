// SPDX-License-Identifier: MIT
//! inet_pton: an address read from its text.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Reads an IPv4 or IPv6 address from text.
///
/// SYNOPSIS:
/// ```zig
/// fn inet_pton(base: *LibCBase, family: c_int, text: [*:0]const u8, address: *anyopaque) c_int
/// ```
///
/// SINCE: 1.3. LVO -1772.
///
/// INPUTS:
/// - `family`: AF_INET or AF_INET6.
/// - `text`: the address as text.
/// - `address`: where it goes: an `in_addr` (4 bytes) or an
///   `in6_addr` (16), in network order.
///
/// RESULT:
/// 1 with the address written; 0 when the text is no address of the
/// family, `address` untouched; -1 with errno EAFNOSUPPORT for another
/// family, ENETDOWN when bsdsocket.library cannot be opened.
///
/// BEHAVIOR:
/// The stack's `Inet_PtoN`: AF_INET takes four decimal numbers from 0
/// to 255 with dots between; AF_INET6 eight groups of hex digits, one
/// run of them written `::`, the last two as a dotted IPv4 address if
/// the text likes.
///
/// CONTEXT:
/// - Waits: yes, the first time: bsdsocket.library is loaded.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// NOTES:
/// The text is read by bsdsocket.library, so the call needs the
/// library on the disk, though not a network.
///
/// SEE ALSO:
/// `inet_ntop`, `inet_addr`, `getaddrinfo`
pub fn inet_pton(base: *LibCBase, family: c_int, text: [*:0]const u8, address: *anyopaque) callconv(.c) c_int {
    const sb = _socket.stack(base) orelse return -1;
    const result = sb.Inet_PtoN(family, text, address);
    if (result < 0) _socket.fail(base, sb);
    return result;
}
