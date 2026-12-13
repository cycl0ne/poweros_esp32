// SPDX-License-Identifier: MIT
//! acoshl: the inverse of the hyperbolic cosine, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number, 0 or above, whose hyperbolic cosine is `x`, for a
/// long double.
///
/// SYNOPSIS:
/// ```zig
/// fn acoshl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -604.
///
/// INPUTS:
/// - `x`: the hyperbolic cosine, 1 or above.
///
/// RESULT:
/// The number, 0 or above.
///
/// BEHAVIOR:
/// acosh(1) is +0 and acosh(+inf) is +inf. An `x` below 1, minus infinity
/// among them, is a domain error: a NaN, and errno EDOM. A NaN answers a
/// NaN.
///
/// At the precision of a double the answer is within 2 units in the last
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
/// `acosh`, `cosh`, `asinh`, `atanh`
pub fn acoshl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.acosh(base, _math.fromLong(x));
}
