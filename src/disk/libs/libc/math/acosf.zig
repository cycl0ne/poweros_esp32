// SPDX-License-Identifier: MIT
//! acosf: the angle of a cosine, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle whose cosine is `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn acosf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -516.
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
/// `acos`, `asin`, `atan`, `cos`
pub fn acosf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.acos(base, x));
}
