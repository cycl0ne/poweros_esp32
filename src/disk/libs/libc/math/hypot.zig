// SPDX-License-Identifier: MIT
//! hypot: the length of a right triangle's long side.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the square root of x^2 + y^2.
///
/// SYNOPSIS:
/// ```zig
/// fn hypot(base: *LibCBase, x: f64, y: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -860.
///
/// INPUTS:
/// - `x`: one side.
/// - `y`: the other side.
///
/// RESULT:
/// The length, 0 or above.
///
/// BEHAVIOR:
/// The squares are never formed, so the answer is good where `sqrt(x*x +
/// y*y)` would overflow or lose everything. An infinity in either argument
/// answers +inf, a NaN in the other too; otherwise a NaN answers a NaN. A
/// root too large for the type is +inf, with errno ERANGE.
///
/// The answer is within 2 units in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sqrt`, `atan2`
pub fn hypot(base: *LibCBase, x: f64, y: f64) callconv(.c) f64 {
    return _math.hypot(base, x, y);
}
