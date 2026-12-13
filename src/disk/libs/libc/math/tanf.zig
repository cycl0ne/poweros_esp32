// SPDX-License-Identifier: MIT
//! tanf: the tangent of an angle, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the tangent of an angle in radians, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn tanf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -588.
///
/// INPUTS:
/// - `x`: the angle, in radians.
///
/// RESULT:
/// The tangent: any number.
///
/// BEHAVIOR:
/// A zero answers itself, its sign kept. An infinity is a domain error: a
/// NaN, and errno EDOM. A NaN answers a NaN.
///
/// No number of the type is an odd multiple of pi/2 exactly, so the
/// tangent is large near one and never infinite.
///
/// The arithmetic is done in double precision and the answer rounded to a
/// float once: it is within 1 unit in the last place of the true one, and
/// the float nearest it but for the rare tie.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `tan`, `sin`, `cos`, `atan`
pub fn tanf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.tan(base, x));
}
