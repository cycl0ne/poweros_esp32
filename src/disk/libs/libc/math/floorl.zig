// SPDX-License-Identifier: MIT
//! floorl: a number rounded down, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number down to a whole number, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn floorl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -952.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The largest whole number not above `x`, in the type of `x`.
///
/// BEHAVIOR:
/// A whole number, a zero, an infinity and a NaN answer themselves. There
/// is no error.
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
/// `floor`, `ceil`, `trunc`, `round`, `rint`
pub fn floorl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.floor(base, _math.fromLong(x));
}
