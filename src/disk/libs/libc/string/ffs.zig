// SPDX-License-Identifier: MIT
//! ffs: the place of the lowest bit set in a number, counted from 1; 0
//! for 0.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Finds the lowest bit set in a number.
///
/// SYNOPSIS:
/// ```zig
/// fn ffs(base: *LibCBase, number: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -224.
///
/// INPUTS:
/// - `number`: the number.
///
/// RESULT:
/// 1 for a number whose lowest bit is set, 32 for one that has the
/// highest alone. 0 for 0.
///
/// BEHAVIOR:
/// The bits are counted from the lowest, which is bit 1.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `abs`
pub fn ffs(_: *LibCBase, number: c_int) callconv(.c) c_int {
    if (number == 0) return 0;
    return @as(c_int, @ctz(@as(c_uint, @bitCast(number)))) + 1;
}
