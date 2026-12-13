// SPDX-License-Identifier: MIT
//! log1pl: the natural logarithm of 1 + x, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the natural logarithm of 1 + `x`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn log1pl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -772.
///
/// INPUTS:
/// - `x`: a number above -1.
///
/// RESULT:
/// log(1 + x).
///
/// BEHAVIOR:
/// For an `x` near 0, where `1 + x` loses most of its digits, every digit
/// of the answer is good. A zero answers itself and log1p(+inf) is +inf.
/// -1 is a pole: minus infinity, and errno ERANGE. An `x` below -1, minus
/// infinity among them, is a domain error: a NaN, and errno EDOM. A NaN
/// answers a NaN.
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
/// Computed at the precision of a double: the argument is rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `log1p`, `log`, `expm1`
pub fn log1pl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.log1p(base, _math.fromLong(x));
}
