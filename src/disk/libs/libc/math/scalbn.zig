// SPDX-License-Identifier: MIT
//! scalbn: a number times a power of two.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Multiplies a number by 2 to the power `n`.
///
/// SYNOPSIS:
/// ```zig
/// fn scalbn(base: *LibCBase, x: f64, n: c_int) f64
/// ```
///
/// SINCE: 1.1. LVO -800.
///
/// INPUTS:
/// - `x`: the number.
/// - `n`: the power of two.
///
/// RESULT:
/// x * 2^n.
///
/// BEHAVIOR:
/// The exponent is changed and nothing computed, so the answer is exact
/// while it is a normal number; a subnormal answer is rounded once. A
/// zero, an infinity and a NaN answer themselves. An answer too large for
/// the type is an infinity with the sign of `x`, and one too small to be
/// anything but 0 is a 0 of that sign, each with errno ERANGE.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `ldexp` is this call under its other name: the two differ only where a
/// floating-point number's base is not 2.
///
/// SEE ALSO:
/// `scalbln`, `frexp`, `ilogb`, `exp2`
pub fn scalbn(base: *LibCBase, x: f64, n: c_int) callconv(.c) f64 {
    return _math.scalbn(base, x, n);
}
