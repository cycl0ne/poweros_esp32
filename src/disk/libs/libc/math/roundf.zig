// SPDX-License-Identifier: MIT
//! roundf: a number rounded to the nearest, halves away from zero, for a
//! float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number to the nearest whole number, a half away from zero, for
/// a float.
///
/// SYNOPSIS:
/// ```zig
/// fn roundf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -972.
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
/// `round`, `rint`, `lround`, `floor`, `ceil`, `trunc`
pub fn roundf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.round(base, x));
}
