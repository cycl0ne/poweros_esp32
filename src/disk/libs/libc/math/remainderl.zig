// SPDX-License-Identifier: MIT
//! remainderl: the remainder of a division rounded to the nearest, for a
//! long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the remainder of `x` / `y`, the quotient rounded to the nearest
/// whole number, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn remainderl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1036.
///
/// INPUTS:
/// - `x`: the number divided.
/// - `y`: the number divided by.
///
/// RESULT:
/// x - n * y for the whole n nearest x / y, the even one of two as near.
///
/// BEHAVIOR:
/// The remainder is exact, and at most half of `y` in magnitude; its sign
/// is whatever the rounding leaves, and a remainder of 0 has the sign of
/// `x`. Any finite `x` answers itself for an infinite `y`. A `y` of 0 and
/// an infinite `x` are domain errors: a NaN, and errno EDOM. A NaN in
/// either argument answers a NaN.
///
/// For arguments a double holds the answer is exact.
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
/// `remainder`, `remquo`, `fmod`
pub fn remainderl(base: *LibCBase, x: c_longdouble, y: c_longdouble) callconv(.c) c_longdouble {
    return _math.remainder(base, _math.fromLong(x), _math.fromLong(y));
}
