// SPDX-License-Identifier: MIT
//! sqrtl: the square root, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the square root of `x`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn sqrtl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -832.
///
/// INPUTS:
/// - `x`: a number that is 0 or above.
///
/// RESULT:
/// The root, 0 or above.
///
/// BEHAVIOR:
/// A zero answers itself, its sign kept, and +inf answers +inf. An `x`
/// below 0, minus infinity among them, is a domain error: a NaN, and errno
/// EDOM. A NaN answers a NaN.
///
/// The answer is the number of the type nearest the true root.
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
/// `sqrt`, `cbrt`, `hypot`, `pow`
pub fn sqrtl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.sqrt(base, _math.fromLong(x));
}
