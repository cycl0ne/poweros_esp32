// SPDX-License-Identifier: MIT
//! htonl, ntohl: 32 bits between the machine's order and the network's.

const std = @import("std");
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Turns a 32-bit number from the machine's byte order into the
/// network's, or back.
///
/// SYNOPSIS:
/// ```zig
/// fn htonl(base: *LibCBase, value: u32) u32
/// ```
///
/// SINCE: 1.3. LVO -1764.
///
/// INPUTS:
/// - `value`: the number, in one order.
///
/// RESULT:
/// The number in the other order.
///
/// BEHAVIOR:
/// The network's order is the most significant byte first. On the
/// machines this library runs on that is the bytes reversed, and going
/// back is the same turn: `ntohl` is this call under its second name.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `htons`, `inet_pton`
pub fn htonl(base: *LibCBase, value: u32) callconv(.c) u32 {
    _ = base;
    return std.mem.nativeToBig(u32, value);
}
