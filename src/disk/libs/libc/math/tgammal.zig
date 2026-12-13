// SPDX-License-Identifier: MIT
//! tgammal: the gamma function, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the gamma function of `x`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn tgammal(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -928.
///
/// INPUTS:
/// - `x`: any number that is not 0 or a negative whole number.
///
/// RESULT:
/// gamma(x): (x - 1)! for a whole `x` above 0.
///
/// BEHAVIOR:
/// The whole numbers from 1 to 23 answer their factorial exactly. A
/// negative whole number, and minus infinity, is a domain error: a NaN,
/// and errno EDOM. 0 is a pole: an infinity with its sign, and errno
/// ERANGE. tgamma(+inf) is +inf. An answer too large for the type is +inf,
/// and one too small to be anything but 0 - far below 0, between the poles
/// - is a 0 with the answer's sign, each with errno ERANGE. A NaN answers
/// a NaN.
///
/// A double overflows for an `x` from 171.63 on, and is 0 from -184 down.
///
/// At the precision of a double the answer is within 10 units in the last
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
/// `tgamma`, `lgamma`, `exp`, `pow`
pub fn tgammal(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.tgamma(base, _math.fromLong(x));
}
