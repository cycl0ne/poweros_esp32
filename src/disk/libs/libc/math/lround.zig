// SPDX-License-Identifier: MIT
//! lround: a number rounded to a long, halves away from zero.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number to the nearest whole number, a half away from zero, as
/// a long.
///
/// SYNOPSIS:
/// ```zig
/// fn lround(base: *LibCBase, x: f64) c_long
/// ```
///
/// SINCE: 1.1. LVO -1004.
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
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `llround` is this call under its other name: a long long is as wide as
/// a long.
///
/// SEE ALSO:
/// `round`, `lrint`
pub fn lround(base: *LibCBase, x: f64) callconv(.c) c_long {
    return _math.lround(base, x);
}
