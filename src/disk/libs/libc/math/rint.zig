// SPDX-License-Identifier: MIT
//! rint: a number rounded to the nearest, halves to even.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number to the nearest whole number, a half to the even one.
///
/// SYNOPSIS:
/// ```zig
/// fn rint(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -980.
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
/// `nearbyint` is this call under its other name: the two differ in the
/// "inexact" floating-point exception alone, which the library does not
/// promise.
///
/// SEE ALSO:
/// `lrint`, `round`, `floor`, `ceil`, `trunc`
pub fn rint(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.rint(base, x);
}
