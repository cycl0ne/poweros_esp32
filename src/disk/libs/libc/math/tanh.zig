// SPDX-License-Identifier: MIT
//! tanh: the hyperbolic tangent.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the hyperbolic tangent of `x`: sinh(x) / cosh(x).
///
/// SYNOPSIS:
/// ```zig
/// fn tanh(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -656.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The hyperbolic tangent, from -1 to 1, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero answers itself, and an infinity 1 with its sign. A NaN answers a
/// NaN. There is no error.
///
/// The answer is within 3 units in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sinh`, `cosh`, `atanh`
pub fn tanh(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.tanh(base, x);
}
