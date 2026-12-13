// SPDX-License-Identifier: MIT
//! htons, ntohs: 16 bits between the machine's order and the network's.

const std = @import("std");
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Turns a 16-bit number - a port - from the machine's byte order into
/// the network's, or back.
///
/// SYNOPSIS:
/// ```zig
/// fn htons(base: *LibCBase, value: u16) u16
/// ```
///
/// SINCE: 1.3. LVO -1768.
///
/// INPUTS:
/// - `value`: the number, in one order.
///
/// RESULT:
/// The number in the other order.
///
/// BEHAVIOR:
/// As `htonl`, for two bytes. `ntohs` is this call under its second
/// name.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `htonl`
pub fn htons(base: *LibCBase, value: u16) callconv(.c) u16 {
    _ = base;
    return std.mem.nativeToBig(u16, value);
}
