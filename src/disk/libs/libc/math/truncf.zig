// SPDX-License-Identifier: MIT
//! truncf: a number cut towards zero, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Cuts a number to a whole number, towards zero, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn truncf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -960.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// `x` without its fraction, in the type of `x`.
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
/// `trunc`, `floor`, `ceil`, `round`, `modf`
pub fn truncf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.trunc(base, x));
}
