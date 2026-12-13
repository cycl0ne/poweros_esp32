// SPDX-License-Identifier: MIT
//! rintl: a number rounded to the nearest, halves to even, for a long
//! double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number to the nearest whole number, a half to the even one,
/// for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn rintl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -988.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The whole number nearest `x`, in the type of `x`.
///
/// BEHAVIOR:
/// 2.5 answers 2 and 3.5 answers 4: this is the rounding every operation
/// of the library has, and the only one, since there is no `fenv.h` to
/// choose another. A whole number, a zero, an infinity and a NaN answer
/// themselves; a number between -0.5 and 0 answers -0. There is no error.
///
/// For arguments a double holds the answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `nearbyintl` is this call under its other name: the two differ in the
/// "inexact" floating-point exception alone, which the library does not
/// promise.
///
/// BUGS:
/// Computed at the precision of a double: the argument is rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `rint`, `lrint`, `round`, `floor`, `ceil`, `trunc`
pub fn rintl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.rint(base, _math.fromLong(x));
}
