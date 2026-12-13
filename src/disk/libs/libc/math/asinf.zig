// SPDX-License-Identifier: MIT
//! asinf: the angle of a sine, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle whose sine is `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn asinf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -528.
///
/// INPUTS:
/// - `x`: the sine, from -1 to 1.
///
/// RESULT:
/// The angle in radians, from -pi/2 to pi/2.
///
/// BEHAVIOR:
/// A zero answers itself, its sign kept. An `x` beyond -1 to 1, an
/// infinity among them, is a domain error: a NaN, and errno EDOM. A NaN
/// answers a NaN.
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
/// `asin`, `acos`, `atan`, `sin`
pub fn asinf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.asin(base, x));
}
