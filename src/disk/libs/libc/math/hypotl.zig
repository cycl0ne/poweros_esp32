// SPDX-License-Identifier: MIT
//! hypotl: the length of a right triangle's long side, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the square root of x^2 + y^2, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn hypotl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -868.
///
/// INPUTS:
/// - `x`: one side.
/// - `y`: the other side.
///
/// RESULT:
/// The length, 0 or above.
///
/// BEHAVIOR:
/// The squares are never formed, so the answer is good where `sqrt(x*x +
/// y*y)` would overflow or lose everything. An infinity in either argument
/// answers +inf, a NaN in the other too; otherwise a NaN answers a NaN. A
/// root too large for the type is +inf, with errno ERANGE.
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
/// Computed at the precision of a double: the arguments are rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `hypot`, `sqrt`, `atan2`
pub fn hypotl(base: *LibCBase, x: c_longdouble, y: c_longdouble) callconv(.c) c_longdouble {
    return _math.hypot(base, _math.fromLong(x), _math.fromLong(y));
}
