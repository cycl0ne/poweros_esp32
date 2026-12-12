// SPDX-License-Identifier: MIT
//! expl: e to a power, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers e to the power `x`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn expl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -676.
///
/// INPUTS:
/// - `x`: the power.
///
/// RESULT:
/// e^x, above 0.
///
/// BEHAVIOR:
/// exp(+-0) is 1, exp(+inf) is +inf and exp(-inf) is +0. An answer too
/// large for the type is +inf, and one too small to be anything but 0 is
/// +0, each with errno ERANGE; a subnormal answer sets nothing. A NaN
/// answers a NaN.
///
/// A double overflows for an `x` above 709.78 and is 0 below -745.13.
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
/// `exp`, `exp2`, `expm1`, `log`, `pow`
pub fn expl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.exp(base, _math.fromLong(x));
}
