// SPDX-License-Identifier: MIT
//! frexp: a number's mantissa and exponent.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Splits a number into a mantissa and a power of two.
///
/// SYNOPSIS:
/// ```zig
/// fn frexp(base: *LibCBase, x: f64, exponent: *c_int) f64
/// ```
///
/// SINCE: 1.1. LVO -704.
///
/// INPUTS:
/// - `x`: the number.
/// - `exponent`: told the power of two.
///
/// RESULT:
/// The mantissa, with the sign of `x` and a magnitude from 0.5 up to, not
/// reaching, 1.
///
/// BEHAVIOR:
/// `x` is the mantissa times 2 to the power told, exactly. A subnormal
/// number is split as any other. A zero, an infinity and a NaN answer
/// themselves, with 0 for the exponent. There is no error.
///
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `scalbn`, `ilogb`, `modf`
pub fn frexp(base: *LibCBase, x: f64, exponent: *c_int) callconv(.c) f64 {
    return _math.frexp(base, x, exponent);
}
