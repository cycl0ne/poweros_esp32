// SPDX-License-Identifier: MIT
//! modff: a number's whole part and fraction, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Splits a number into its whole part and its fraction, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn modff(base: *LibCBase, x: f32, whole: *f32) f32
/// ```
///
/// SINCE: 1.1. LVO -792.
///
/// INPUTS:
/// - `x`: the number.
/// - `whole`: told the whole part: `x` cut towards zero.
///
/// RESULT:
/// The fraction, with the sign of `x` and a magnitude below 1.
///
/// BEHAVIOR:
/// Both parts have the sign of `x` and add up to it exactly: -3.25 is -3
/// and -0.25, and the fraction of -3 is -0. An infinity is its own whole
/// part, with a fraction of 0 of its sign. A NaN is both parts. There is
/// no error.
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
/// `modf`, `trunc`, `frexp`, `fmod`
pub fn modff(base: *LibCBase, x: f32, whole: *f32) callconv(.c) f32 {
    var cut: f64 = undefined;
    const fraction: f32 = @floatCast(_math.modf(base, x, &cut));
    whole.* = @floatCast(cut);
    return fraction;
}
