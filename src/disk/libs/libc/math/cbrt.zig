// SPDX-License-Identifier: MIT
//! cbrt: the cube root.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the cube root of `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn cbrt(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -836.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The root, with the sign of `x`.
///
/// BEHAVIOR:
/// A negative number has a negative root, which `pow(x, 1.0 / 3)` has not.
/// A zero and an infinity answer themselves. A NaN answers a NaN. There is
/// no error.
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
/// `sqrt`, `pow`
pub fn cbrt(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.cbrt(base, x);
}
