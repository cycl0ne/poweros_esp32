// SPDX-License-Identifier: MIT
//! scalbnf: a number times a power of two, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Multiplies a number by 2 to the power `n`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn scalbnf(base: *LibCBase, x: f32, n: c_int) f32
/// ```
///
/// SINCE: 1.1. LVO -804.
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
/// What is too large or too small is told by a float's range, though the
/// arithmetic is a double's: the double answer is rounded to a float, and
/// errno set to ERANGE when that makes an infinity of a finite number or a
/// 0 of one that is not.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `ldexpf` is this call under its other name: the two differ only where a
/// floating-point number's base is not 2.
///
/// SEE ALSO:
/// `scalbn`, `scalbln`, `frexp`, `ilogb`, `exp2`
pub fn scalbnf(base: *LibCBase, x: f32, n: c_int) callconv(.c) f32 {
    return _math.narrow(base, _math.scalbn(base, x, n));
}
