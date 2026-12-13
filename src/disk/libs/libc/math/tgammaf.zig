// SPDX-License-Identifier: MIT
//! tgammaf: the gamma function, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the gamma function of `x`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn tgammaf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -924.
///
/// INPUTS:
/// - `x`: any number that is not 0 or a negative whole number.
///
/// RESULT:
/// gamma(x): (x - 1)! for a whole `x` above 0.
///
/// BEHAVIOR:
/// The whole numbers from 1 to 23 answer their factorial exactly. A
/// negative whole number, and minus infinity, is a domain error: a NaN,
/// and errno EDOM. 0 is a pole: an infinity with its sign, and errno
/// ERANGE. tgamma(+inf) is +inf. An answer too large for the type is +inf,
/// and one too small to be anything but 0 - far below 0, between the poles
/// - is a 0 with the answer's sign, each with errno ERANGE. A NaN answers
/// a NaN.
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
/// `tgamma`, `lgamma`, `exp`, `pow`
pub fn tgammaf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return _math.narrow(base, _math.tgamma(base, x));
}
