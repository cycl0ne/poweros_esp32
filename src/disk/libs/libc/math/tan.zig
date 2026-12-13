// SPDX-License-Identifier: MIT
//! tan: the tangent of an angle.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the tangent of an angle in radians.
///
/// SYNOPSIS:
/// ```zig
/// fn tan(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -584.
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
/// The answer is within 1 unit in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sin`, `cos`, `atan`
pub fn tan(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.tan(base, x);
}
