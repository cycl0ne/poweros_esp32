// SPDX-License-Identifier: MIT
//! fabs: a number without its sign.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers a number without its sign.
///
/// SYNOPSIS:
/// ```zig
/// fn fabs(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -848.
///
/// INPUTS:
/// - `x`: the number.
///
/// RESULT:
/// The magnitude of `x`.
///
/// BEHAVIOR:
/// The sign bit is cleared and nothing else done: -0 answers +0, minus
/// infinity +inf, and a NaN a NaN. There is no error.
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
/// `copysign`, `abs`
pub fn fabs(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.fabs(base, x);
}
