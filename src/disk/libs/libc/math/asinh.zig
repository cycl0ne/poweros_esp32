// SPDX-License-Identifier: MIT
//! asinh: the inverse of the hyperbolic sine.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number whose hyperbolic sine is `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn asinh(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -608.
///
/// INPUTS:
/// - `x`: the hyperbolic sine: any number.
///
/// RESULT:
/// The number, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero and an infinity answer themselves. A NaN answers a NaN. There is
/// no error.
///
/// The answer is within 2 units in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sinh`, `acosh`, `atanh`
pub fn asinh(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.asinh(base, x);
}
