// SPDX-License-Identifier: MIT
//! pow: a number to a power.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers `x` to the power `y`.
///
/// SYNOPSIS:
/// ```zig
/// fn pow(base: *LibCBase, x: f64, y: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -872.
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
/// The answer is within 1 unit in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `exp`, `exp2`, `sqrt`, `cbrt`
pub fn pow(base: *LibCBase, x: f64, y: f64) callconv(.c) f64 {
    return _math.pow(base, x, y);
}
