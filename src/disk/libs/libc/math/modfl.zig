// SPDX-License-Identifier: MIT
//! modfl: a number's whole part and fraction, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Splits a number into its whole part and its fraction, for a long
/// double.
///
/// SYNOPSIS:
/// ```zig
/// fn modfl(base: *LibCBase, x: c_longdouble, whole: *c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -796.
///
/// INPUTS:
/// - `x`: the number.
/// - `whole`: told the whole part: `x` cut towards zero.
///
/// RESULT:
/// The fraction, with the sign of `x` and a magnitude below 1.
///
/// BEHAVIOR:
/// Both parts have the sign of `x` and add up to it exactly: -3.25 is -3
/// and -0.25, and the fraction of -3 is -0. An infinity is its own whole
/// part, with a fraction of 0 of its sign. A NaN is both parts. There is
/// no error.
///
/// For arguments a double holds the answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// Computed at the precision of a double: the argument is rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and both parts are doubles widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `modf`, `trunc`, `frexp`, `fmod`
pub fn modfl(base: *LibCBase, x: c_longdouble, whole: *c_longdouble) callconv(.c) c_longdouble {
    var cut: f64 = undefined;
    const fraction: c_longdouble = _math.modf(base, _math.fromLong(x), &cut);
    whole.* = cut;
    return fraction;
}
