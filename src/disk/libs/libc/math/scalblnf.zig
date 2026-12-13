// SPDX-License-Identifier: MIT
//! scalblnf: a number times a power of two, the power a long, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Multiplies a number by 2 to the power `n`, a long, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn scalblnf(base: *LibCBase, x: f32, n: c_long) f32
/// ```
///
/// SINCE: 1.1. LVO -816.
///
/// INPUTS:
/// - `x`: the number.
/// - `n`: the power of two.
///
/// RESULT:
/// x * 2^n.
///
/// BEHAVIOR:
/// As `scalbn`, with a power of any size: one beyond an int's range is
/// beyond every exponent, and answers what the largest or the smallest int
/// would. A zero, an infinity and a NaN answer themselves. An answer too
/// large for the type is an infinity with the sign of `x`, and one too
/// small to be anything but 0 is a 0 of that sign, each with errno ERANGE.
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
/// SEE ALSO:
/// `scalbln`, `scalbn`, `frexp`
pub fn scalblnf(base: *LibCBase, x: f32, n: c_long) callconv(.c) f32 {
    return _math.narrow(base, _math.scalbln(base, x, n));
}
