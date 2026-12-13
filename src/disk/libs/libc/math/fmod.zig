// SPDX-License-Identifier: MIT
//! fmod: the remainder of a division cut towards zero.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the remainder of `x` / `y`, the quotient cut towards zero.
///
/// SYNOPSIS:
/// ```zig
/// fn fmod(base: *LibCBase, x: f64, y: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -1016.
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
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `remainder`, `remquo`, `modf`
pub fn fmod(base: *LibCBase, x: f64, y: f64) callconv(.c) f64 {
    return _math.fmod(base, x, y);
}
