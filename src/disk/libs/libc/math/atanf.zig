// SPDX-License-Identifier: MIT
//! atanf: the angle of a tangent, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle whose tangent is `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn atanf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -540.
///
/// INPUTS:
/// - `x`: the tangent: any number.
///
/// RESULT:
/// The angle in radians, from -pi/2 to pi/2.
///
/// BEHAVIOR:
/// A zero answers itself, its sign kept. An infinity answers pi/2 with its
/// sign. A NaN answers a NaN. There is no error.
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
/// `atan`, `atan2`, `asin`, `tan`
pub fn atanf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.atan(base, x));
}
