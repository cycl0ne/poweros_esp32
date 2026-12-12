// SPDX-License-Identifier: MIT
//! roundl: a number rounded to the nearest, halves away from zero, for a
//! long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number to the nearest whole number, a half away from zero, for
/// a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn roundl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -976.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The whole number nearest `x`, in the type of `x`.
///
/// BEHAVIOR:
/// 2.5 answers 3 and -2.5 answers -3. A whole number, a zero, an infinity
/// and a NaN answer themselves; a number between -0.5 and 0 answers -0.
/// There is no error.
///
/// For arguments a double holds the answer is exact.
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
/// `round`, `rint`, `lround`, `floor`, `ceil`, `trunc`
pub fn roundl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.round(base, _math.fromLong(x));
}
