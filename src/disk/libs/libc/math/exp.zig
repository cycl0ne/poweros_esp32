// SPDX-License-Identifier: MIT
//! exp: e to a power.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers e to the power `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn exp(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -668.
///
/// INPUTS:
/// - `x`: the power.
///
/// RESULT:
/// e^x, above 0.
///
/// BEHAVIOR:
/// exp(+-0) is 1, exp(+inf) is +inf and exp(-inf) is +0. An answer too
/// large for the type is +inf, and one too small to be anything but 0 is
/// +0, each with errno ERANGE; a subnormal answer sets nothing. A NaN
/// answers a NaN.
///
/// A double overflows for an `x` above 709.78 and is 0 below -745.13.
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
/// `exp2`, `expm1`, `log`, `pow`
pub fn exp(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.exp(base, x);
}
