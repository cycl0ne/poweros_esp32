// SPDX-License-Identifier: MIT
//! lgamma: the logarithm of the gamma function.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the natural logarithm of |gamma(`x`)|.
///
/// SYNOPSIS:
/// ```zig
/// fn lgamma(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -908.
///
/// INPUTS:
/// - `x`: any number that is not 0 or a negative whole number.
///
/// RESULT:
/// log(|gamma(x)|).
///
/// BEHAVIOR:
/// lgamma(1) and lgamma(2) are +0. 0 and the negative whole numbers are
/// poles: +inf, and errno ERANGE. An infinity of either sign answers +inf.
/// An answer too large for the type is +inf, with errno ERANGE. A NaN
/// answers a NaN.
///
/// The sign of gamma(x) is not told: there is no `signgam` and no
/// `lgamma_r`.
///
/// The answer is within 3 units in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// Between the negative whole numbers gamma crosses 1 and -1, and its
/// logarithm 0: near those places the answer is good to about 1e-16 of 1,
/// not of itself, so few of its digits are right.
///
/// SEE ALSO:
/// `tgamma`, `log`
pub fn lgamma(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.lgamma(base, x);
}
