// SPDX-License-Identifier: MIT
//! cosf: the cosine of an angle, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the cosine of an angle in radians, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn cosf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -564.
///
/// INPUTS:
/// - `x`: the angle, in radians.
///
/// RESULT:
/// The cosine, from -1 to 1.
///
/// BEHAVIOR:
/// cos(+-0) is 1. An infinity is a domain error: a NaN, and errno EDOM. A
/// NaN answers a NaN.
///
/// An angle of any size is reduced by a pi of as many bits as it takes:
/// cos(1e300) is as good as cos(1).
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
/// `cos`, `sin`, `tan`, `acos`
pub fn cosf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.cos(base, x));
}
