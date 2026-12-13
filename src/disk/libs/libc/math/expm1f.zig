// SPDX-License-Identifier: MIT
//! expm1f: e to a power, less 1, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers e to the power `x`, less 1, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn expm1f(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -696.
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
/// What is too large or too small is told by a float's range, though the
/// arithmetic is a double's: the double answer is rounded to a float, and
/// errno set to ERANGE when that makes an infinity of a finite number or a
/// 0 of one that is not.
///
/// The arithmetic is done in double precision and the answer rounded to a
/// float once: it is within 1 unit in the last place of the true one, and
/// the float nearest it but for the rare tie.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `expm1`, `exp`, `log1p`
pub fn expm1f(base: *LibCBase, x: f32) callconv(.c) f32 {
    return _math.narrow(base, _math.expm1(base, x));
}
