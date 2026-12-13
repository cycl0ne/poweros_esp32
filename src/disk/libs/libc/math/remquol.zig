// SPDX-License-Identifier: MIT
//! remquol: the remainder and the low bits of the quotient, for a long
//! double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the remainder of `x` / `y` as `remainder` does, and tells the
/// quotient's low bits, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn remquol(base: *LibCBase, x: c_longdouble, y: c_longdouble, quotient: *c_int) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1048.
///
/// INPUTS:
/// - `x`: the number divided.
/// - `y`: the number divided by.
/// - `quotient`: told the whole quotient's sign and the low 31 bits of its
///   magnitude.
///
/// RESULT:
/// x - n * y for the whole n nearest x / y, the even one of two as near.
///
/// BEHAVIOR:
/// The remainder is `remainder`'s, exact. `quotient` is told n cut to 31
/// bits with the sign of x / y: enough to know which part of a period `x`
/// fell into. A `y` of 0 and an infinite `x` are domain errors: a NaN,
/// errno EDOM, and a quotient of 0. A NaN in either argument answers a
/// NaN, with a quotient of 0.
///
/// For arguments a double holds the answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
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
/// `remquo`, `remainder`, `fmod`
pub fn remquol(base: *LibCBase, x: c_longdouble, y: c_longdouble, quotient: *c_int) callconv(.c) c_longdouble {
    return _math.remquo(base, _math.fromLong(x), _math.fromLong(y), quotient);
}
