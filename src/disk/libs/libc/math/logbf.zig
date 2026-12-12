// SPDX-License-Identifier: MIT
//! logbf: a number's exponent, as a floating-point number, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a number's exponent of two, as a floating-point number, for a
/// float.
///
/// SYNOPSIS:
/// ```zig
/// fn logbf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -780.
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
/// `logb`, `ilogb`, `frexp`, `log2`
pub fn logbf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.logb(base, x));
}
