// SPDX-License-Identifier: MIT
//! modf: a number's whole part and fraction.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Splits a number into its whole part and its fraction.
///
/// SYNOPSIS:
/// ```zig
/// fn modf(base: *LibCBase, x: f64, whole: *f64) f64
/// ```
///
/// SINCE: 1.1. LVO -788.
///
/// INPUTS:
/// - `x`: the number.
/// - `whole`: told the whole part: `x` cut towards zero.
///
/// RESULT:
/// The fraction, with the sign of `x` and a magnitude below 1.
///
/// BEHAVIOR:
/// Both parts have the sign of `x` and add up to it exactly: -3.25 is -3
/// and -0.25, and the fraction of -3 is -0. An infinity is its own whole
/// part, with a fraction of 0 of its sign. A NaN is both parts. There is
/// no error.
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
/// `trunc`, `frexp`, `fmod`
pub fn modf(base: *LibCBase, x: f64, whole: *f64) callconv(.c) f64 {
    return _math.modf(base, x, whole);
}
