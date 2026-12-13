// SPDX-License-Identifier: MIT
//! ceilf: a number rounded up, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Rounds a number up to a whole number, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn ceilf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -936.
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
/// `ceil`, `floor`, `trunc`, `round`, `rint`
pub fn ceilf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.ceil(base, x));
}
