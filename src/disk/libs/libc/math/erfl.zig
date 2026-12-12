// SPDX-License-Identifier: MIT
//! erfl: the error function, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the error function of `x`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn erfl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -892.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// erf(x), from -1 to 1, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero answers itself, and an infinity 1 with its sign. A NaN answers a
/// NaN. There is no error.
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
/// `erf`, `erfc`, `exp`
pub fn erfl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.erf(base, _math.fromLong(x));
}
