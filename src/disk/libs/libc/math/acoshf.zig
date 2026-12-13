// SPDX-License-Identifier: MIT
//! acoshf: the inverse of the hyperbolic cosine, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number, 0 or above, whose hyperbolic cosine is `x`, for a
/// float.
///
/// SYNOPSIS:
/// ```zig
/// fn acoshf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -600.
///
/// INPUTS:
/// - `x`: the hyperbolic cosine, 1 or above.
///
/// RESULT:
/// The number, 0 or above.
///
/// BEHAVIOR:
/// acosh(1) is +0 and acosh(+inf) is +inf. An `x` below 1, minus infinity
/// among them, is a domain error: a NaN, and errno EDOM. A NaN answers a
/// NaN.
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
/// `acosh`, `cosh`, `asinh`, `atanh`
pub fn acoshf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.acosh(base, x));
}
