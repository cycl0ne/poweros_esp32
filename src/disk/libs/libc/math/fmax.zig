// SPDX-License-Identifier: MIT
//! fmax: the larger of two numbers.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the larger of two numbers.
///
/// SYNOPSIS:
/// ```zig
/// fn fmax(base: *LibCBase, x: f64, y: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -1108.
///
/// INPUTS:
/// - `x`: one number.
/// - `y`: the other.
///
/// RESULT:
/// The larger; of +0 and -0, +0.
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
/// `fmin`, `fdim`
pub fn fmax(base: *LibCBase, x: f64, y: f64) callconv(.c) f64 {
    return _math.fmax(base, x, y);
}
