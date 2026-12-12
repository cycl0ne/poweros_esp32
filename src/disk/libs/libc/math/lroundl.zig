// SPDX-License-Identifier: MIT
//! lroundl: a number rounded to a long, halves away from zero, for a long
//! double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number to the nearest whole number, a half away from zero, as
/// a long, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn lroundl(base: *LibCBase, x: c_longdouble) c_long
/// ```
///
/// SINCE: 1.1. LVO -1012.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The whole number nearest `x`.
///
/// BEHAVIOR:
/// 2.5 answers 3 and -2.5 answers -3, as `round` rounds. A number beyond a
/// long, an infinity among them, answers LONG_MAX or LONG_MIN, whichever
/// is nearer, and a NaN answers 0, each with errno EDOM: C leaves the
/// answer open there.
///
/// For arguments a double holds the answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `llroundl` is this call under its other name: a long long is as wide as
/// a long.
///
/// BUGS:
/// Computed at the precision of a double: the argument is rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is found from that. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `lround`, `round`, `lrint`
pub fn lroundl(base: *LibCBase, x: c_longdouble) callconv(.c) c_long {
    return _math.lround(base, _math.fromLong(x));
}
