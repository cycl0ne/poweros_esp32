// SPDX-License-Identifier: MIT
//! exp2f: 2 to a power, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers 2 to the power `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn exp2f(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -684.
///
/// INPUTS:
/// - `x`: the power.
///
/// RESULT:
/// 2^x, above 0.
///
/// BEHAVIOR:
/// exp2(+-0) is 1, exp2(+inf) is +inf and exp2(-inf) is +0. A whole `x`
/// answers the power of two exactly. An answer too large for the type is
/// +inf, and one too small to be anything but 0 is +0, each with errno
/// ERANGE; a subnormal answer sets nothing. A NaN answers a NaN.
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
/// `exp2`, `exp`, `log2`, `scalbn`, `pow`
pub fn exp2f(base: *LibCBase, x: f32) callconv(.c) f32 {
    return _math.narrow(base, _math.exp2(base, x));
}
