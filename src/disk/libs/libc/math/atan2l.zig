// SPDX-License-Identifier: MIT
//! atan2l: the angle of a point, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle of the point (`x`, `y`) seen from the origin, for a
/// long double.
///
/// SYNOPSIS:
/// ```zig
/// fn atan2l(base: *LibCBase, y: c_longdouble, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -556.
///
/// INPUTS:
/// - `y`: the point's height.
/// - `x`: the point's distance along the axis the angle is counted from.
///
/// RESULT:
/// The angle in radians, from -pi to pi: positive for a `y` above 0,
/// negative for one below.
///
/// BEHAVIOR:
/// The signs of both arguments choose the quadrant, which `atan(y / x)`
/// cannot know. Where `x` is 0 the answer is pi/2 with the sign of `y`.
///
/// The origin itself is no error: atan2(+-0, +0) is +-0 and atan2(+-0, -0)
/// is +-pi. With infinities the answers are the limits: atan2(+-y, +inf)
/// is +-0, atan2(+-y, -inf) is +-pi, atan2(+-inf, x) is +-pi/2,
/// atan2(+-inf, +inf) is +-pi/4 and atan2(+-inf, -inf) is +-3pi/4. A NaN
/// in either argument answers a NaN. errno is never set.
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
/// Computed at the precision of a double: the arguments are rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `atan2`, `atan`, `hypot`
pub fn atan2l(base: *LibCBase, y: c_longdouble, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.atan2(base, _math.fromLong(y), _math.fromLong(x));
}
