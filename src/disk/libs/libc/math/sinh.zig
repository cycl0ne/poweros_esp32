// SPDX-License-Identifier: MIT
//! sinh: the hyperbolic sine.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the hyperbolic sine of `x`: (e^x - e^-x) / 2.
///
/// SYNOPSIS:
/// ```zig
/// fn sinh(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -644.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The hyperbolic sine, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero and an infinity answer themselves. An answer too large for the
/// type is an infinity with the sign of `x`, with errno ERANGE. A NaN
/// answers a NaN.
///
/// A double overflows for an `x` beyond 710.47 either way.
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
/// `cosh`, `tanh`, `asinh`
pub fn sinh(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.sinh(base, x);
}
