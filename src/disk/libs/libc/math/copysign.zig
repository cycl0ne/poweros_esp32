// SPDX-License-Identifier: MIT
//! copysign: a number with another's sign.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the magnitude of `x` with the sign of `y`.
///
/// SYNOPSIS:
/// ```zig
/// fn copysign(base: *LibCBase, x: f64, y: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -1052.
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
/// `fabs`, `signbit`
pub fn copysign(base: *LibCBase, x: f64, y: f64) callconv(.c) f64 {
    return _math.copysign(base, x, y);
}
