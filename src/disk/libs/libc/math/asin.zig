// SPDX-License-Identifier: MIT
//! asin: the angle of a sine.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle whose sine is `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn asin(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -524.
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
/// `acos`, `atan`, `sin`
pub fn asin(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.asin(base, x);
}
