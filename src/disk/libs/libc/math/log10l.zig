// SPDX-License-Identifier: MIT
//! log10l: the logarithm to base 10, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the logarithm of `x` to base 10, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn log10l(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -748.
///
/// INPUTS:
/// - `x`: a number above 0.
///
/// RESULT:
/// The power 10 is raised to for `x`.
///
/// BEHAVIOR:
/// log10(1) is +0 and log10(+inf) is +inf. 0 of either sign is a pole:
/// minus infinity, and errno ERANGE. An `x` below 0, minus infinity among
/// them, is a domain error: a NaN, and errno EDOM. A NaN answers a NaN.
///
/// At the precision of a double the answer is within 1 unit in the last
/// place of the true one, as measured against a reference of 113 bits;
/// that is not proven.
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
/// `log10`, `log`, `log2`, `pow`
pub fn log10l(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.log10(base, _math.fromLong(x));
}
