// SPDX-License-Identifier: MIT
//! frexpl: a number's mantissa and exponent, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Splits a number into a mantissa and a power of two, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn frexpl(base: *LibCBase, x: c_longdouble, exponent: *c_int) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -712.
///
/// INPUTS:
/// - `x`: the number.
/// - `exponent`: told the power of two.
///
/// RESULT:
/// The mantissa, with the sign of `x` and a magnitude from 0.5 up to, not
/// reaching, 1.
///
/// BEHAVIOR:
/// `x` is the mantissa times 2 to the power told, exactly. A subnormal
/// number is split as any other. A zero, an infinity and a NaN answer
/// themselves, with 0 for the exponent. There is no error.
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
/// `frexp`, `scalbn`, `ilogb`, `modf`
pub fn frexpl(base: *LibCBase, x: c_longdouble, exponent: *c_int) callconv(.c) c_longdouble {
    return _math.frexp(base, _math.fromLong(x), exponent);
}
