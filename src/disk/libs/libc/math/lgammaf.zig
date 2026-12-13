// SPDX-License-Identifier: MIT
//! lgammaf: the logarithm of the gamma function, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the natural logarithm of |gamma(`x`)|, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn lgammaf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -912.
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
/// What is too large or too small is told by a float's range, though the
/// arithmetic is a double's: the double answer is rounded to a float, and
/// errno set to ERANGE when that makes an infinity of a finite number or a
/// 0 of one that is not.
///
/// The arithmetic is done in double precision and the answer rounded to a
/// float once: it is within 1 unit in the last place of the true one, and
/// the float nearest it but for the rare tie.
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
/// `lgamma`, `tgamma`, `log`
pub fn lgammaf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return _math.narrow(base, _math.lgamma(base, x));
}
