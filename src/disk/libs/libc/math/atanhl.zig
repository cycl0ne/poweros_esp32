// SPDX-License-Identifier: MIT
//! atanhl: the inverse of the hyperbolic tangent, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number whose hyperbolic tangent is `x`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn atanhl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -628.
///
/// INPUTS:
/// - `x`: the hyperbolic tangent, between -1 and 1.
///
/// RESULT:
/// The number, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero answers itself. 1 and -1 are poles: an infinity of that sign,
/// and errno ERANGE. An `x` beyond them, an infinity among them, is a
/// domain error: a NaN, and errno EDOM. A NaN answers a NaN.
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
/// `atanh`, `tanh`, `asinh`, `acosh`
pub fn atanhl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.atanh(base, _math.fromLong(x));
}
