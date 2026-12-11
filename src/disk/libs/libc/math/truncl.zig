// SPDX-License-Identifier: MIT
//! truncl: a number cut towards zero, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Cuts a number to a whole number, towards zero, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn truncl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -964.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// `x` without its fraction, in the type of `x`.
///
/// BEHAVIOR:
/// A whole number, a zero, an infinity and a NaN answer themselves. A
/// number between -1 and 0 answers -0. There is no error.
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
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `trunc`, `floor`, `ceil`, `round`, `modf`
pub fn truncl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.trunc(base, _math.fromLong(x));
}
