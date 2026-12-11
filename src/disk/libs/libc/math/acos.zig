// SPDX-License-Identifier: MIT
//! acos: the angle of a cosine.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle whose cosine is `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn acos(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -512.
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
/// `asin`, `atan`, `cos`
pub fn acos(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.acos(base, x);
}
