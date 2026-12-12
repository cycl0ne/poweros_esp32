// SPDX-License-Identifier: MIT
//! expm1l: e to a power, less 1, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers e to the power `x`, less 1, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn expm1l(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -700.
///
/// INPUTS:
/// - `x`: the power.
///
/// RESULT:
/// e^x - 1, above -1.
///
/// BEHAVIOR:
/// For an `x` near 0, where `exp(x) - 1` loses most of its digits, every
/// digit of the answer is good. A zero answers itself, expm1(-inf) is -1
/// and expm1(+inf) is +inf. An answer too large for the type is +inf, with
/// errno ERANGE. A NaN answers a NaN.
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
/// `expm1`, `exp`, `log1p`
pub fn expm1l(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.expm1(base, _math.fromLong(x));
}
