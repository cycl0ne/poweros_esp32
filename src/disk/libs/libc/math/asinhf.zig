// SPDX-License-Identifier: MIT
//! asinhf: the inverse of the hyperbolic sine, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number whose hyperbolic sine is `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn asinhf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -612.
///
/// INPUTS:
/// - `x`: the hyperbolic sine: any number.
///
/// RESULT:
/// The number, with the sign of `x`.
///
/// BEHAVIOR:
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
/// `asinh`, `sinh`, `acosh`, `atanh`
pub fn asinhf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.asinh(base, x));
}
