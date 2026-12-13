// SPDX-License-Identifier: MIT
//! cosh: the hyperbolic cosine.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the hyperbolic cosine of `x`: (e^x + e^-x) / 2.
///
/// SYNOPSIS:
/// ```zig
/// fn cosh(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -632.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The hyperbolic cosine, 1 or above.
///
/// BEHAVIOR:
/// cosh(+-0) is 1 and cosh(+-inf) is +inf. An answer too large for the
/// type is +inf, with errno ERANGE. A NaN answers a NaN.
///
/// A double overflows for an `x` beyond 710.47 either way.
///
/// The answer is within 2 units in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sinh`, `tanh`, `acosh`
pub fn cosh(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.cosh(base, x);
}
