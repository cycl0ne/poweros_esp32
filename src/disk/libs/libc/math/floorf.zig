// SPDX-License-Identifier: MIT
//! floorf: a number rounded down, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number down to a whole number, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn floorf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -948.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The largest whole number not above `x`, in the type of `x`.
///
/// BEHAVIOR:
/// A whole number, a zero, an infinity and a NaN answer themselves. There
/// is no error.
///
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `floor`, `ceil`, `trunc`, `round`, `rint`
pub fn floorf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.floor(base, x));
}
