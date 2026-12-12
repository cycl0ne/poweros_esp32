// SPDX-License-Identifier: MIT
//! fmaxf: the larger of two numbers, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the larger of two numbers, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn fmaxf(base: *LibCBase, x: f32, y: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -1112.
///
/// INPUTS:
/// - `x`: one number.
/// - `y`: the other.
///
/// RESULT:
/// The larger; of +0 and -0, +0.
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
/// `fmax`, `fmin`, `fdim`
pub fn fmaxf(base: *LibCBase, x: f32, y: f32) callconv(.c) f32 {
    return @floatCast(_math.fmax(base, x, y));
}
