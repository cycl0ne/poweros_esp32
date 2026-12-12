// SPDX-License-Identifier: MIT
//! fmaxl: the larger of two numbers, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the larger of two numbers, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn fmaxl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1116.
///
/// INPUTS:
/// - `x`: one number.
/// - `y`: the other.
///
/// RESULT:
/// The larger; of +0 and -0, +0.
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
/// `fmax`, `fmin`, `fdim`
pub fn fmaxl(base: *LibCBase, x: c_longdouble, y: c_longdouble) callconv(.c) c_longdouble {
    return _math.fmax(base, _math.fromLong(x), _math.fromLong(y));
}
