// SPDX-License-Identifier: MIT
//! ilogbl: a number's exponent, as an int, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a number's exponent of two, as an int, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn ilogbl(base: *LibCBase, x: c_longdouble) c_int
/// ```
///
/// SINCE: 1.1. LVO -724.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The exponent e for which |x| is from 2^e up to, not reaching, 2^(e+1).
///
/// BEHAVIOR:
/// A subnormal number answers the exponent it would have with a whole
/// mantissa, below the smallest normal one. What has no exponent is a
/// domain error, errno EDOM: 0 answers FP_ILOGB0 (INT_MIN), an infinity
/// INT_MAX, and a NaN FP_ILOGBNAN (INT_MAX).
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
/// this call - and the answer is found from that. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `ilogb`, `logb`, `frexp`, `scalbn`
pub fn ilogbl(base: *LibCBase, x: c_longdouble) callconv(.c) c_int {
    return _math.ilogb(base, _math.fromLong(x));
}
