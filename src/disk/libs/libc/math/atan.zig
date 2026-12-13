// SPDX-License-Identifier: MIT
//! atan: the angle of a tangent.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the angle whose tangent is `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn atan(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -536.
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
/// The answer is within 1 unit in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `atan2`, `asin`, `tan`
pub fn atan(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.atan(base, x);
}
