// SPDX-License-Identifier: MIT
//! cbrtl: the cube root, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the cube root of `x`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn cbrtl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -844.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The root, with the sign of `x`.
///
/// BEHAVIOR:
/// A negative number has a negative root, which `pow(x, 1.0 / 3)` has not.
/// A zero and an infinity answer themselves. A NaN answers a NaN. There is
/// no error.
///
/// At the precision of a double the answer is within 1 unit in the last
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
/// `cbrt`, `sqrt`, `pow`
pub fn cbrtl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.cbrt(base, _math.fromLong(x));
}
