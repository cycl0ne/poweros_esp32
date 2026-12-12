// SPDX-License-Identifier: MIT
//! copysignf: a number with another's sign, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the magnitude of `x` with the sign of `y`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn copysignf(base: *LibCBase, x: f32, y: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -1056.
///
/// INPUTS:
/// - `x`: the number whose magnitude is kept.
/// - `y`: the number whose sign is taken.
///
/// RESULT:
/// `x` with the sign bit of `y`.
///
/// BEHAVIOR:
/// Only the sign bit is touched: a zero, an infinity and a NaN take and
/// give their sign as any number does. There is no error.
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
/// `copysign`, `fabs`, `signbit`
pub fn copysignf(base: *LibCBase, x: f32, y: f32) callconv(.c) f32 {
    return @floatCast(_math.copysign(base, x, y));
}
