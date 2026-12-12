// SPDX-License-Identifier: MIT
//! log1p: the natural logarithm of 1 + x.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the natural logarithm of 1 + `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn log1p(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -764.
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
/// `log`, `expm1`
pub fn log1p(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.log1p(base, x);
}
