// SPDX-License-Identifier: MIT
//! sinhl: the hyperbolic sine, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the hyperbolic sine of `x`: (e^x - e^-x) / 2, for a long
/// double.
///
/// SYNOPSIS:
/// ```zig
/// fn sinhl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -652.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The hyperbolic sine, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero and an infinity answer themselves. An answer too large for the
/// type is an infinity with the sign of `x`, with errno ERANGE. A NaN
/// answers a NaN.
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
/// `sinh`, `cosh`, `tanh`, `asinh`
pub fn sinhl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.sinh(base, _math.fromLong(x));
}
