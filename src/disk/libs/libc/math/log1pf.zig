// SPDX-License-Identifier: MIT
//! log1pf: the natural logarithm of 1 + x, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the natural logarithm of 1 + `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn log1pf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -768.
///
/// INPUTS:
/// - `x`: a number above -1.
///
/// RESULT:
/// log(1 + x).
///
/// BEHAVIOR:
/// For an `x` near 0, where `1 + x` loses most of its digits, every digit
/// of the answer is good. A zero answers itself and log1p(+inf) is +inf.
/// -1 is a pole: minus infinity, and errno ERANGE. An `x` below -1, minus
/// infinity among them, is a domain error: a NaN, and errno EDOM. A NaN
/// answers a NaN.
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
/// `log1p`, `log`, `expm1`
pub fn log1pf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.log1p(base, x));
}
