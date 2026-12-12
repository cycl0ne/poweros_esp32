// SPDX-License-Identifier: MIT
//! rintf: a number rounded to the nearest, halves to even, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number to the nearest whole number, a half to the even one,
/// for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn rintf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -984.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The whole number nearest `x`, in the type of `x`.
///
/// BEHAVIOR:
/// 2.5 answers 2 and 3.5 answers 4: this is the rounding every operation
/// of the library has, and the only one, since there is no `fenv.h` to
/// choose another. A whole number, a zero, an infinity and a NaN answer
/// themselves; a number between -0.5 and 0 answers -0. There is no error.
///
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `nearbyintf` is this call under its other name: the two differ in the
/// "inexact" floating-point exception alone, which the library does not
/// promise.
///
/// SEE ALSO:
/// `rint`, `lrint`, `round`, `floor`, `ceil`, `trunc`
pub fn rintf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.rint(base, x));
}
