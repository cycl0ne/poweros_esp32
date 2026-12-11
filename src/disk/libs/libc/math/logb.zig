// SPDX-License-Identifier: MIT
//! logb: a number's exponent, as a floating-point number.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a number's exponent of two, as a floating-point number.
///
/// SYNOPSIS:
/// ```zig
/// fn logb(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -776.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The exponent e for which |x| is from 2^e up to, not reaching, 2^(e+1),
/// a whole number.
///
/// BEHAVIOR:
/// A subnormal number answers the exponent it would have with a whole
/// mantissa. 0 of either sign is a pole: minus infinity, and errno ERANGE.
/// An infinity of either sign answers +inf. A NaN answers a NaN.
///
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `ilogb`, `frexp`, `log2`
pub fn logb(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.logb(base, x);
}
