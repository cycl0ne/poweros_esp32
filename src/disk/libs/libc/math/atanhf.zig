// SPDX-License-Identifier: MIT
//! atanhf: the inverse of the hyperbolic tangent, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number whose hyperbolic tangent is `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn atanhf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -624.
///
/// INPUTS:
/// - `x`: the hyperbolic tangent, between -1 and 1.
///
/// RESULT:
/// The number, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero answers itself. 1 and -1 are poles: an infinity of that sign,
/// and errno ERANGE. An `x` beyond them, an infinity among them, is a
/// domain error: a NaN, and errno EDOM. A NaN answers a NaN.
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
/// `atanh`, `tanh`, `asinh`, `acosh`
pub fn atanhf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.atanh(base, x));
}
