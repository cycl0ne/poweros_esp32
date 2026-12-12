// SPDX-License-Identifier: MIT
//! expm1: e to a power, less 1.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers e to the power `x`, less 1.
///
/// SYNOPSIS:
/// ```zig
/// fn expm1(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -692.
///
/// INPUTS:
/// - `x`: the power.
///
/// RESULT:
/// e^x - 1, above -1.
///
/// BEHAVIOR:
/// For an `x` near 0, where `exp(x) - 1` loses most of its digits, every
/// digit of the answer is good. A zero answers itself, expm1(-inf) is -1
/// and expm1(+inf) is +inf. An answer too large for the type is +inf, with
/// errno ERANGE. A NaN answers a NaN.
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
/// `exp`, `log1p`
pub fn expm1(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.expm1(base, x);
}
