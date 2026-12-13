// SPDX-License-Identifier: MIT
//! lroundf: a number rounded to a long, halves away from zero, for a
//! float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number to the nearest whole number, a half away from zero, as
/// a long, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn lroundf(base: *LibCBase, x: f32) c_long
/// ```
///
/// SINCE: 1.1. LVO -1008.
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
/// `llroundf` is this call under its other name: a long long is as wide as
/// a long.
///
/// SEE ALSO:
/// `lround`, `round`, `lrint`
pub fn lroundf(base: *LibCBase, x: f32) callconv(.c) c_long {
    return _math.lround(base, x);
}
