// SPDX-License-Identifier: MIT
//! cbrtf: the cube root, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the cube root of `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn cbrtf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -840.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The root, with the sign of `x`.
///
/// BEHAVIOR:
/// A negative number has a negative root, which `pow(x, 1.0 / 3)` has not.
/// A zero and an infinity answer themselves. A NaN answers a NaN. There is
/// no error.
///
/// The arithmetic is done in double precision and the answer rounded to a
/// float once: it is within 1 unit in the last place of the true one, and
/// the float nearest it but for the rare tie.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `cbrt`, `sqrt`, `pow`
pub fn cbrtf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.cbrt(base, x));
}
