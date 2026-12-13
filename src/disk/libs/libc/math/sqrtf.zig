// SPDX-License-Identifier: MIT
//! sqrtf: the square root, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the square root of `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn sqrtf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -828.
///
/// INPUTS:
/// - `x`: a number that is 0 or above.
///
/// RESULT:
/// The root, 0 or above.
///
/// BEHAVIOR:
/// A zero answers itself, its sign kept, and +inf answers +inf. An `x`
/// below 0, minus infinity among them, is a domain error: a NaN, and errno
/// EDOM. A NaN answers a NaN.
///
/// The answer is the number of the type nearest the true root.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqrt`, `cbrt`, `hypot`, `pow`
pub fn sqrtf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.sqrt(base, x));
}
