// SPDX-License-Identifier: MIT
//! log10f: the logarithm to base 10, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the logarithm of `x` to base 10, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn log10f(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -744.
///
/// INPUTS:
/// - `x`: a number above 0.
///
/// RESULT:
/// The power 10 is raised to for `x`.
///
/// BEHAVIOR:
/// log10(1) is +0 and log10(+inf) is +inf. 0 of either sign is a pole:
/// minus infinity, and errno ERANGE. An `x` below 0, minus infinity among
/// them, is a domain error: a NaN, and errno EDOM. A NaN answers a NaN.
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
/// `log10`, `log`, `log2`, `pow`
pub fn log10f(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.log10(base, x));
}
