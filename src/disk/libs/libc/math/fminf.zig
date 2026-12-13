// SPDX-License-Identifier: MIT
//! fminf: the smaller of two numbers, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the smaller of two numbers, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn fminf(base: *LibCBase, x: f32, y: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -1124.
///
/// INPUTS:
/// - `x`: one number.
/// - `y`: the other.
///
/// RESULT:
/// The smaller; of +0 and -0, -0.
///
/// BEHAVIOR:
/// A NaN is taken for missing: when one argument is a NaN the other is
/// answered, and a NaN only when both are. There is no error.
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
/// `fmin`, `fmax`, `fdim`
pub fn fminf(base: *LibCBase, x: f32, y: f32) callconv(.c) f32 {
    return @floatCast(_math.fmin(base, x, y));
}
