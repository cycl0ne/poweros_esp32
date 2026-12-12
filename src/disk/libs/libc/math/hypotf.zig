// SPDX-License-Identifier: MIT
//! hypotf: the length of a right triangle's long side, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the square root of x^2 + y^2, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn hypotf(base: *LibCBase, x: f32, y: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -864.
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
/// What is too large or too small is told by a float's range, though the
/// arithmetic is a double's: the double answer is rounded to a float, and
/// errno set to ERANGE when that makes an infinity of a finite number or a
/// 0 of one that is not.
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
/// `hypot`, `sqrt`, `atan2`
pub fn hypotf(base: *LibCBase, x: f32, y: f32) callconv(.c) f32 {
    return _math.narrow(base, _math.hypot(base, x, y));
}
