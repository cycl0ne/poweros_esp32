// SPDX-License-Identifier: MIT
//! scalbln: a number times a power of two, the power a long.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Multiplies a number by 2 to the power `n`, a long.
///
/// SYNOPSIS:
/// ```zig
/// fn scalbln(base: *LibCBase, x: f64, n: c_long) f64
/// ```
///
/// SINCE: 1.1. LVO -812.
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
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `scalbn`, `frexp`
pub fn scalbln(base: *LibCBase, x: f64, n: c_long) callconv(.c) f64 {
    return _math.scalbln(base, x, n);
}
