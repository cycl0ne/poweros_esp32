// SPDX-License-Identifier: MIT
//! scalblnl: a number times a power of two, the power a long, for a long
//! double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Multiplies a number by 2 to the power `n`, a long, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn scalblnl(base: *LibCBase, x: c_longdouble, n: c_long) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -820.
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
/// BUGS:
/// Computed at the precision of a double: the argument is rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `scalbln`, `scalbn`, `frexp`
pub fn scalblnl(base: *LibCBase, x: c_longdouble, n: c_long) callconv(.c) c_longdouble {
    return _math.scalbln(base, _math.fromLong(x), n);
}
