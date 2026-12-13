// SPDX-License-Identifier: MIT
//! round: a number rounded to the nearest, halves away from zero.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number to the nearest whole number, a half away from zero.
///
/// SYNOPSIS:
/// ```zig
/// fn round(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -968.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The whole number nearest `x`, in the type of `x`.
///
/// BEHAVIOR:
/// 2.5 answers 3 and -2.5 answers -3. A whole number, a zero, an infinity
/// and a NaN answer themselves; a number between -0.5 and 0 answers -0.
/// There is no error.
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
/// `rint`, `lround`, `floor`, `ceil`, `trunc`
pub fn round(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.round(base, x);
}
