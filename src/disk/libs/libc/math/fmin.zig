// SPDX-License-Identifier: MIT
//! fmin: the smaller of two numbers.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the smaller of two numbers.
///
/// SYNOPSIS:
/// ```zig
/// fn fmin(base: *LibCBase, x: f64, y: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -1120.
///
/// INPUTS:
/// - `x`: one number.
/// - `y`: the other.
///
/// RESULT:
/// The smaller; of +0 and -0, -0.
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
/// `fmax`, `fdim`
pub fn fmin(base: *LibCBase, x: f64, y: f64) callconv(.c) f64 {
    return _math.fmin(base, x, y);
}
