// SPDX-License-Identifier: MIT
//! powf: a number to a power, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers `x` to the power `y`, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn powf(base: *LibCBase, x: f32, y: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -876.
///
/// INPUTS:
/// - `x`: the base.
/// - `y`: the power.
///
/// RESULT:
/// x^y.
///
/// BEHAVIOR:
/// A whole number to a whole power is exact while the type holds it. A
/// negative `x` has a power for a whole `y` alone - positive for an even
/// one, negative for an odd one -; with any other finite `y` it is a
/// domain error: a NaN, and errno EDOM.
///
/// Anything to the power 0 is 1, and 1 to any power is 1, a NaN among
/// them. Any other NaN answers a NaN. 0 to a negative power is a pole: an
/// infinity, negative for -0 and an odd whole `y`, and errno ERANGE; 0 to
/// a positive power is 0. -1 to an infinite power is 1. With an infinite
/// `y`, an `x` beyond -1 to 1 answers +inf for +inf and +0 for -inf, and
/// one between them the other way round. An infinite `x` answers an
/// infinity for a positive `y` and a 0 for a negative one, of a negative
/// sign for minus infinity and an odd whole `y` alone.
///
/// An answer too large for the type is an infinity, and one too small to
/// be anything but 0 is a 0, each with the sign the answer has and errno
/// ERANGE; a subnormal answer sets nothing.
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
/// `pow`, `exp`, `exp2`, `sqrt`, `cbrt`
pub fn powf(base: *LibCBase, x: f32, y: f32) callconv(.c) f32 {
    return _math.narrow(base, _math.pow(base, x, y));
}
