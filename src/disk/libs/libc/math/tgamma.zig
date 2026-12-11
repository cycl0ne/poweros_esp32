// SPDX-License-Identifier: MIT
//! tgamma: the gamma function.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the gamma function of `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn tgamma(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -920.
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
/// A double overflows for an `x` from 171.63 on, and is 0 from -184 down.
///
/// The answer is within 10 units in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `lgamma`, `exp`, `pow`
pub fn tgamma(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.tgamma(base, x);
}
