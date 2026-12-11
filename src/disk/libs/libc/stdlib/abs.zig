// SPDX-License-Identifier: MIT
//! abs: a number without its sign.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Answers a number without its sign.
///
/// SYNOPSIS:
/// ```zig
/// fn abs(base: *LibCBase, number: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -292.
///
/// INPUTS:
/// - `number`: the number.
///
/// RESULT:
/// `number` when it is 0 or above, and its negative when it is below.
///
/// BEHAVIOR:
/// The lowest number of the type has no counterpart above 0. C leaves
/// its answer undefined; here it comes back as it went in, and nothing
/// traps.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It looks at its arguments alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `labs`, `div`
pub fn abs(_: *LibCBase, number: c_int) callconv(.c) c_int {
    return if (number < 0) -%number else number;
}
