// SPDX-License-Identifier: MIT
//! atanh: the inverse of the hyperbolic tangent.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number whose hyperbolic tangent is `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn atanh(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -620.
///
/// INPUTS:
/// - `x`: the hyperbolic tangent, between -1 and 1.
///
/// RESULT:
/// The number, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero answers itself. 1 and -1 are poles: an infinity of that sign,
/// and errno ERANGE. An `x` beyond them, an infinity among them, is a
/// domain error: a NaN, and errno EDOM. A NaN answers a NaN.
///
/// The answer is within 2 units in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `tanh`, `asinh`, `acosh`
pub fn atanh(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.atanh(base, x);
}
