// SPDX-License-Identifier: MIT
//! inet_addr: an IPv4 address read from its text, the old way.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Reads an IPv4 address from dotted text.
///
/// SYNOPSIS:
/// ```zig
/// fn inet_addr(base: *LibCBase, text: [*:0]const u8) libc.in_addr_t
/// ```
///
/// SINCE: 1.3. LVO -1780.
///
/// INPUTS:
/// - `text`: four decimal numbers with dots between.
///
/// RESULT:
/// The address in network order, as `in_addr.s_addr` holds it.
/// INADDR_NONE (all bits set) when the text is no address, and when
/// bsdsocket.library cannot be opened.
///
/// BEHAVIOR:
/// The stack's `Inet_Addr`. The answer for 255.255.255.255 is the
/// same as the one for no address: `inet_pton` tells them apart.
///
/// CONTEXT:
/// - Waits: yes, the first time: bsdsocket.library is loaded.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// NOTES:
/// Only the four-part decimal form is read: not the shorter, octal
/// and hex forms other systems' `inet_addr` also takes.
///
/// SEE ALSO:
/// `inet_pton`, `libc_inet_ntoa`
pub fn inet_addr(base: *LibCBase, text: [*:0]const u8) callconv(.c) libc.in_addr_t {
    const sb = _socket.stack(base) orelse return libc.INADDR_NONE;
    return sb.Inet_Addr(text);
}
