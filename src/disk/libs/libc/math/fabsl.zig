// SPDX-License-Identifier: MIT
//! fabsl: a number without its sign, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a number without its sign, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn fabsl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -856.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The magnitude of `x`.
///
/// BEHAVIOR:
/// The sign bit is cleared and nothing else done: -0 answers +0, minus
/// infinity +inf, and a NaN a NaN. There is no error.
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
/// `fabs`, `copysign`, `abs`
pub fn fabsl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.fabs(base, _math.fromLong(x));
}
