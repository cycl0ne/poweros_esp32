// SPDX-License-Identifier: MIT
//! trunc: a number cut towards zero.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Cuts a number to a whole number, towards zero.
///
/// SYNOPSIS:
/// ```zig
/// fn trunc(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -956.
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
/// `floor`, `ceil`, `round`, `modf`
pub fn trunc(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.trunc(base, x);
}
