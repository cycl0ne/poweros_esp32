// SPDX-License-Identifier: MIT
//! lgammal: the logarithm of the gamma function, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the natural logarithm of |gamma(`x`)|, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn lgammal(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -916.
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
/// At the precision of a double the answer is within 3 units in the last
/// place of the true one, as measured against a reference of 113 bits;
/// that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// Computed at the precision of a double: the argument is rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `lgamma`, `tgamma`, `log`
pub fn lgammal(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.lgamma(base, _math.fromLong(x));
}
