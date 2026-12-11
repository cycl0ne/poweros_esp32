// SPDX-License-Identifier: MIT
//! fminl: the smaller of two numbers, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the smaller of two numbers, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn fminl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1128.
///
/// INPUTS:
/// - `x`: one number.
/// - `y`: the other.
///
/// RESULT:
/// The smaller; of +0 and -0, -0.
///
/// BEHAVIOR:
/// A NaN is taken for missing: when one argument is a NaN the other is
/// answered, and a NaN only when both are. There is no error.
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
/// Computed at the precision of a double: the arguments are rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `fmin`, `fmax`, `fdim`
pub fn fminl(base: *LibCBase, x: c_longdouble, y: c_longdouble) callconv(.c) c_longdouble {
    return _math.fmin(base, _math.fromLong(x), _math.fromLong(y));
}
