// SPDX-License-Identifier: MIT
//! sinhf: the hyperbolic sine, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the hyperbolic sine of `x`: (e^x - e^-x) / 2, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn sinhf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -648.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The hyperbolic sine, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero and an infinity answer themselves. An answer too large for the
/// type is an infinity with the sign of `x`, with errno ERANGE. A NaN
/// answers a NaN.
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
/// `sinh`, `cosh`, `tanh`, `asinh`
pub fn sinhf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return _math.narrow(base, _math.sinh(base, x));
}
