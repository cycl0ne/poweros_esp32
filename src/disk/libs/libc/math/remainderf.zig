// SPDX-License-Identifier: MIT
//! remainderf: the remainder of a division rounded to the nearest, for a
//! float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the remainder of `x` / `y`, the quotient rounded to the nearest
/// whole number, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn remainderf(base: *LibCBase, x: f32, y: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -1032.
///
/// INPUTS:
/// - `x`: the number divided.
/// - `y`: the number divided by.
///
/// RESULT:
/// x - n * y for the whole n nearest x / y, the even one of two as near.
///
/// BEHAVIOR:
/// The remainder is exact, and at most half of `y` in magnitude; its sign
/// is whatever the rounding leaves, and a remainder of 0 has the sign of
/// `x`. Any finite `x` answers itself for an infinite `y`. A `y` of 0 and
/// an infinite `x` are domain errors: a NaN, and errno EDOM. A NaN in
/// either argument answers a NaN.
///
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `remainder`, `remquo`, `fmod`
pub fn remainderf(base: *LibCBase, x: f32, y: f32) callconv(.c) f32 {
    return @floatCast(_math.remainder(base, x, y));
}
