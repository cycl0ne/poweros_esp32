// SPDX-License-Identifier: MIT
//! atan2: the angle of a point.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle of the point (`x`, `y`) seen from the origin.
///
/// SYNOPSIS:
/// ```zig
/// fn atan2(base: *LibCBase, y: f64, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -548.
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
/// The answer is within 2 units in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `atan`, `hypot`
pub fn atan2(base: *LibCBase, y: f64, x: f64) callconv(.c) f64 {
    return _math.atan2(base, y, x);
}
