// SPDX-License-Identifier: MIT
//! floor: a number rounded down.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number down to a whole number.
///
/// SYNOPSIS:
/// ```zig
/// fn floor(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -944.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The largest whole number not above `x`, in the type of `x`.
///
/// BEHAVIOR:
/// A whole number, a zero, an infinity and a NaN answer themselves. There
/// is no error.
///
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `ceil`, `trunc`, `round`, `rint`
pub fn floor(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.floor(base, x);
}
