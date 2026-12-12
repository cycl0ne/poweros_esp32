// SPDX-License-Identifier: MIT
//! sqrt: the square root.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the square root of `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn sqrt(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -824.
///
/// INPUTS:
/// - `x`: a number that is 0 or above.
///
/// RESULT:
/// The root, 0 or above.
///
/// BEHAVIOR:
/// A zero answers itself, its sign kept, and +inf answers +inf. An `x`
/// below 0, minus infinity among them, is a domain error: a NaN, and errno
/// EDOM. A NaN answers a NaN.
///
/// The answer is the number of the type nearest the true root.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `cbrt`, `hypot`, `pow`
pub fn sqrt(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.sqrt(base, x);
}
