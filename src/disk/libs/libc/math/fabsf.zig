// SPDX-License-Identifier: MIT
//! fabsf: a number without its sign, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a number without its sign, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn fabsf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -852.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The magnitude of `x`.
///
/// BEHAVIOR:
/// The sign bit is cleared and nothing else done: -0 answers +0, minus
/// infinity +inf, and a NaN a NaN. There is no error.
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
/// `fabs`, `copysign`, `abs`
pub fn fabsf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.fabs(base, x));
}
