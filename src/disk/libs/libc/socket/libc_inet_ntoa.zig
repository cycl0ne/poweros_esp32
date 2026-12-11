// SPDX-License-Identifier: MIT
//! libc_inet_ntoa: what `inet_ntoa` does, once the address is out of
//! its struct.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _socket = @import("_socket.zig");

/// Writes an IPv4 address as dotted text, in a buffer of the
/// library's.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_inet_ntoa(base: *LibCBase, address: libc.in_addr_t) [*:0]const u8
/// ```
///
/// SINCE: 1.3. LVO -1784.
///
/// INPUTS:
/// - `address`: the address, in network order: an `in_addr`'s
///   `s_addr`.
///
/// RESULT:
/// The text: four numbers from 0 to 255 with dots between. An empty
/// text when bsdsocket.library cannot be opened.
///
/// BEHAVIOR:
/// `inet_ntoa` in C takes a `struct in_addr` by value, and how a
/// struct travels in a call is the C compiler's to know: so
/// `sdk/libc/variadic.c` has `inet_ntoa`, which takes the number out
/// and makes this call. The text is the stack's `Inet_NtoA`'s.
///
/// CONTEXT:
/// - Waits: yes, the first time: bsdsocket.library is loaded.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do: the one the opener's socket calls belong
///   to.
///
/// OWNERSHIP:
/// The text is the stack's, one buffer for the opener: the next call
/// writes over it. `inet_ntop` writes into the caller's own.
///
/// SEE ALSO:
/// `inet_ntop`, `inet_addr`
pub fn libc_inet_ntoa(base: *LibCBase, address: libc.in_addr_t) callconv(.c) [*:0]const u8 {
    const sb = _socket.stack(base) orelse return "";
    return sb.Inet_NtoA(address);
}
