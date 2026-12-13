// SPDX-License-Identifier: MIT
//! log2: the logarithm to base 2.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the logarithm of `x` to base 2.
///
/// SYNOPSIS:
/// ```zig
/// fn log2(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -752.
///
/// INPUTS:
/// - `x`: a number above 0.
///
/// RESULT:
/// The power 2 is raised to for `x`.
///
/// BEHAVIOR:
/// log2(1) is +0 and log2(+inf) is +inf; a power of two answers its
/// exponent exactly. 0 of either sign is a pole: minus infinity, and errno
/// ERANGE. An `x` below 0, minus infinity among them, is a domain error: a
/// NaN, and errno EDOM. A NaN answers a NaN.
///
/// The answer is within 1 unit in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `log`, `log10`, `exp2`, `logb`
pub fn log2(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.log2(base, x);
}
