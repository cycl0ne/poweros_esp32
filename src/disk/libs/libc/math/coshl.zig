// SPDX-License-Identifier: MIT
//! coshl: the hyperbolic cosine, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the hyperbolic cosine of `x`: (e^x + e^-x) / 2, for a long
/// double.
///
/// SYNOPSIS:
/// ```zig
/// fn coshl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -640.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The hyperbolic cosine, 1 or above.
///
/// BEHAVIOR:
/// cosh(+-0) is 1 and cosh(+-inf) is +inf. An answer too large for the
/// type is +inf, with errno ERANGE. A NaN answers a NaN.
///
/// A double overflows for an `x` beyond 710.47 either way.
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
/// `cosh`, `sinh`, `tanh`, `acosh`
pub fn coshl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.cosh(base, _math.fromLong(x));
}
