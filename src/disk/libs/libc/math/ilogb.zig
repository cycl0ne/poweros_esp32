// SPDX-License-Identifier: MIT
//! ilogb: a number's exponent, as an int.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a number's exponent of two, as an int.
///
/// SYNOPSIS:
/// ```zig
/// fn ilogb(base: *LibCBase, x: f64) c_int
/// ```
///
/// SINCE: 1.1. LVO -716.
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
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `logb`, `frexp`, `scalbn`
pub fn ilogb(base: *LibCBase, x: f64) callconv(.c) c_int {
    return _math.ilogb(base, x);
}
