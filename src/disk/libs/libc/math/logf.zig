// SPDX-License-Identifier: MIT
//! logf: the natural logarithm, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the natural logarithm of `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn logf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -732.
///
/// INPUTS:
/// - `x`: a number above 0.
///
/// RESULT:
/// The power e is raised to for `x`.
///
/// BEHAVIOR:
/// log(1) is +0 and log(+inf) is +inf. 0 of either sign is a pole: minus
/// infinity, and errno ERANGE. An `x` below 0, minus infinity among them,
/// is a domain error: a NaN, and errno EDOM. A NaN answers a NaN.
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
/// `log`, `log10`, `log2`, `log1p`, `exp`
pub fn logf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.log(base, x));
}
