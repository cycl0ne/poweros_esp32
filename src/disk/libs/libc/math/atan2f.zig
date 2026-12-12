// SPDX-License-Identifier: MIT
//! atan2f: the angle of a point, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle of the point (`x`, `y`) seen from the origin, for a
/// float.
///
/// SYNOPSIS:
/// ```zig
/// fn atan2f(base: *LibCBase, y: f32, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -552.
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
/// The arithmetic is done in double precision and the answer rounded to a
/// float once: it is within 1 unit in the last place of the true one, and
/// the float nearest it but for the rare tie.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `atan2`, `atan`, `hypot`
pub fn atan2f(base: *LibCBase, y: f32, x: f32) callconv(.c) f32 {
    return @floatCast(_math.atan2(base, y, x));
}
