// SPDX-License-Identifier: MIT
//! powl: a number to a power, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers `x` to the power `y`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn powl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -880.
///
/// INPUTS:
/// - `x`: the base.
/// - `y`: the power.
///
/// RESULT:
/// x^y.
///
/// BEHAVIOR:
/// A whole number to a whole power is exact while the type holds it. A
/// negative `x` has a power for a whole `y` alone - positive for an even
/// one, negative for an odd one -; with any other finite `y` it is a
/// domain error: a NaN, and errno EDOM.
///
/// Anything to the power 0 is 1, and 1 to any power is 1, a NaN among
/// them. Any other NaN answers a NaN. 0 to a negative power is a pole: an
/// infinity, negative for -0 and an odd whole `y`, and errno ERANGE; 0 to
/// a positive power is 0. -1 to an infinite power is 1. With an infinite
/// `y`, an `x` beyond -1 to 1 answers +inf for +inf and +0 for -inf, and
/// one between them the other way round. An infinite `x` answers an
/// infinity for a positive `y` and a 0 for a negative one, of a negative
/// sign for minus infinity and an odd whole `y` alone.
///
/// An answer too large for the type is an infinity, and one too small to
/// be anything but 0 is a 0, each with the sign the answer has and errno
/// ERANGE; a subnormal answer sets nothing.
///
/// At the precision of a double the answer is within 1 unit in the last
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
/// Computed at the precision of a double: the arguments are rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `pow`, `exp`, `exp2`, `sqrt`, `cbrt`
pub fn powl(base: *LibCBase, x: c_longdouble, y: c_longdouble) callconv(.c) c_longdouble {
    return _math.pow(base, _math.fromLong(x), _math.fromLong(y));
}
