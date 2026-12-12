// SPDX-License-Identifier: MIT
//! ceil: a number rounded up.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number up to a whole number.
///
/// SYNOPSIS:
/// ```zig
/// fn ceil(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -932.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The smallest whole number not below `x`, in the type of `x`.
///
/// BEHAVIOR:
/// A whole number, a zero, an infinity and a NaN answer themselves. A
/// number between -1 and 0 answers -0. There is no error.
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
/// `floor`, `trunc`, `round`, `rint`
pub fn ceil(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.ceil(base, x);
}
