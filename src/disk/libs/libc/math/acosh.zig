// SPDX-License-Identifier: MIT
//! acosh: the inverse of the hyperbolic cosine.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number, 0 or above, whose hyperbolic cosine is `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn acosh(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -596.
///
/// INPUTS:
/// - `x`: the hyperbolic cosine, 1 or above.
///
/// RESULT:
/// The number, 0 or above.
///
/// BEHAVIOR:
/// acosh(1) is +0 and acosh(+inf) is +inf. An `x` below 1, minus infinity
/// among them, is a domain error: a NaN, and errno EDOM. A NaN answers a
/// NaN.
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
/// `cosh`, `asinh`, `atanh`
pub fn acosh(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.acosh(base, x);
}
