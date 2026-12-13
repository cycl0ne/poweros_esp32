// SPDX-License-Identifier: MIT
//! sinl: the sine of an angle, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the sine of an angle in radians, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn sinl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -580.
///
/// INPUTS:
/// - `x`: the angle, in radians.
///
/// RESULT:
/// The sine, from -1 to 1.
///
/// BEHAVIOR:
/// A zero answers itself, its sign kept. An infinity is a domain error: a
/// NaN, and errno EDOM. A NaN answers a NaN.
///
/// An angle of any size is reduced by a pi of as many bits as it takes:
/// sin(1e300) is as good as sin(1).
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
/// `sin`, `cos`, `tan`, `asin`
pub fn sinl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.sin(base, _math.fromLong(x));
}
