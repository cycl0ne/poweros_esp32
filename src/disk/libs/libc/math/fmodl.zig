// SPDX-License-Identifier: MIT
//! fmodl: the remainder of a division cut towards zero, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the remainder of `x` / `y`, the quotient cut towards zero, for
/// a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn fmodl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1024.
///
/// INPUTS:
/// - `x`: the number divided.
/// - `y`: the number divided by.
///
/// RESULT:
/// x - n * y for the whole n that leaves a remainder with the sign of `x`
/// and a magnitude below that of `y`.
///
/// BEHAVIOR:
/// The remainder is exact, whatever the two numbers' sizes. An `x` smaller
/// than `y` answers itself, and so does any finite `x` for an infinite
/// `y`; a zero answers itself. A `y` of 0 and an infinite `x` are domain
/// errors: a NaN, and errno EDOM. A NaN in either argument answers a NaN.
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
/// `fmod`, `remainder`, `remquo`, `modf`
pub fn fmodl(base: *LibCBase, x: c_longdouble, y: c_longdouble) callconv(.c) c_longdouble {
    return _math.fmod(base, _math.fromLong(x), _math.fromLong(y));
}
