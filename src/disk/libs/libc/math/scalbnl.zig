// SPDX-License-Identifier: MIT
//! scalbnl: a number times a power of two, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Multiplies a number by 2 to the power `n`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn scalbnl(base: *LibCBase, x: c_longdouble, n: c_int) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -808.
///
/// INPUTS:
/// - `x`: the number.
/// - `n`: the power of two.
///
/// RESULT:
/// x * 2^n.
///
/// BEHAVIOR:
/// The exponent is changed and nothing computed, so the answer is exact
/// while it is a normal number; a subnormal answer is rounded once. A
/// zero, an infinity and a NaN answer themselves. An answer too large for
/// the type is an infinity with the sign of `x`, and one too small to be
/// anything but 0 is a 0 of that sign, each with errno ERANGE.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `ldexpl` is this call under its other name: the two differ only where a
/// floating-point number's base is not 2.
///
/// BUGS:
/// Computed at the precision of a double: the argument is rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `scalbn`, `scalbln`, `frexp`, `ilogb`, `exp2`
pub fn scalbnl(base: *LibCBase, x: c_longdouble, n: c_int) callconv(.c) c_longdouble {
    return _math.scalbn(base, _math.fromLong(x), n);
}
