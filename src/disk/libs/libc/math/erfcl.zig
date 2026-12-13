// SPDX-License-Identifier: MIT
//! erfcl: the complement of the error function, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers 1 - erf(`x`), for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn erfcl(base: *LibCBase, x: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -904.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// erfc(x), from 0 to 2.
///
/// BEHAVIOR:
/// For a large `x`, where erf(x) is 1 to every digit, the answer still has
/// its own digits. erfc(-inf) is 2 and erfc(+inf) is +0. An answer too
/// small to be anything but 0 is +0, with errno ERANGE. A NaN answers a
/// NaN.
///
/// For a double that is from 27.3 on; from 26.6 on the answer is
/// subnormal, and has fewer good bits the smaller it is.
///
/// At the precision of a double the answer is within 4 units in the last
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
/// `erfc`, `erf`, `exp`
pub fn erfcl(base: *LibCBase, x: c_longdouble) callconv(.c) c_longdouble {
    return _math.erfc(base, _math.fromLong(x));
}
