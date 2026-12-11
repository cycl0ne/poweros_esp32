// SPDX-License-Identifier: MIT
//! copysignl: a number with another's sign, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the magnitude of `x` with the sign of `y`, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn copysignl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1060.
///
/// INPUTS:
/// - `x`: the number whose magnitude is kept.
/// - `y`: the number whose sign is taken.
///
/// RESULT:
/// `x` with the sign bit of `y`.
///
/// BEHAVIOR:
/// Only the sign bit is touched: a zero, an infinity and a NaN take and
/// give their sign as any number does. There is no error.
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
/// `copysign`, `fabs`, `signbit`
pub fn copysignl(base: *LibCBase, x: c_longdouble, y: c_longdouble) callconv(.c) c_longdouble {
    return _math.copysign(base, _math.fromLong(x), _math.fromLong(y));
}
