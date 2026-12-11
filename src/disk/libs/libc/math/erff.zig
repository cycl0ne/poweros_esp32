// SPDX-License-Identifier: MIT
//! erff: the error function, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the error function of `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn erff(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -888.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// erf(x), from -1 to 1, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero answers itself, and an infinity 1 with its sign. A NaN answers a
/// NaN. There is no error.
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
/// `erf`, `erfc`, `exp`
pub fn erff(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.erf(base, x));
}
