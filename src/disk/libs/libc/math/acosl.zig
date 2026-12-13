// SPDX-License-Identifier: MIT
//! acosl: the angle of a cosine, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle whose cosine is `x`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn acosl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -520.
///
/// INPUTS:
/// - `x`: the cosine, from -1 to 1.
///
/// RESULT:
/// The angle in radians, from 0 to pi.
///
/// BEHAVIOR:
/// acos(1) is +0. An `x` beyond -1 to 1, an infinity among them, is a
/// domain error: a NaN, and errno EDOM. A NaN answers a NaN.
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
/// `acos`, `asin`, `atan`, `cos`
pub fn acosl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.acos(base, _math.fromLong(x));
}
