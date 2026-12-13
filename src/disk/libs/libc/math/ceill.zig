// SPDX-License-Identifier: MIT
//! ceill: a number rounded up, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number up to a whole number, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn ceill(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -940.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The smallest whole number not below `x`, in the type of `x`.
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
/// `ceil`, `floor`, `trunc`, `round`, `rint`
pub fn ceill(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.ceil(base, _math.fromLong(x));
}
