// SPDX-License-Identifier: MIT
//! sin: the sine of an angle.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the sine of an angle in radians.
///
/// SYNOPSIS:
/// ```zig
/// fn sin(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -572.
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
/// `cos`, `tan`, `asin`
pub fn sin(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.sin(base, x);
}
