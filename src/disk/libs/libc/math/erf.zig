// SPDX-License-Identifier: MIT
//! erf: the error function.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the error function of `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn erf(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -884.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// erf(x), from -1 to 1, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero answers itself, and an infinity 1 with its sign. A NaN answers a
/// NaN. There is no error.
///
/// The answer is within 1 unit in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `erfc`, `exp`
pub fn erf(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.erf(base, x);
}
