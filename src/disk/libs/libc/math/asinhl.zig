// SPDX-License-Identifier: MIT
//! asinhl: the inverse of the hyperbolic sine, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number whose hyperbolic sine is `x`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn asinhl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -616.
///
/// INPUTS:
/// - `x`: the hyperbolic sine: any number.
///
/// RESULT:
/// The number, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero and an infinity answer themselves. A NaN answers a NaN. There is
/// no error.
///
/// At the precision of a double the answer is within 2 units in the last
/// place of the true one, as measured against a reference of 113 bits;
/// that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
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
/// `asinh`, `sinh`, `acosh`, `atanh`
pub fn asinhl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.asinh(base, _math.fromLong(x));
}
