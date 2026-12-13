// SPDX-License-Identifier: MIT
//! logbl: a number's exponent, as a floating-point number, for a long
//! double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a number's exponent of two, as a floating-point number, for a
/// long double.
///
/// SYNOPSIS:
/// ```zig
/// fn logbl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -784.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The exponent e for which |x| is from 2^e up to, not reaching, 2^(e+1),
/// a whole number.
///
/// BEHAVIOR:
/// A subnormal number answers the exponent it would have with a whole
/// mantissa. 0 of either sign is a pole: minus infinity, and errno ERANGE.
/// An infinity of either sign answers +inf. A NaN answers a NaN.
///
/// For arguments a double holds the answer is exact.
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
/// `logb`, `ilogb`, `frexp`, `log2`
pub fn logbl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.logb(base, _math.fromLong(x));
}
