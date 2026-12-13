// SPDX-License-Identifier: MIT
//! tanhf: the hyperbolic tangent, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the hyperbolic tangent of `x`: sinh(x) / cosh(x), for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn tanhf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -660.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// The hyperbolic tangent, from -1 to 1, with the sign of `x`.
///
/// BEHAVIOR:
/// A zero answers itself, and an infinity 1 with its sign. A NaN answers a
/// NaN. There is no error.
///
/// The arithmetic is done in double precision and the answer rounded to a
/// float once: it is within 1 unit in the last place of the true one, and
/// the float nearest it but for the rare tie.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `tanh`, `sinh`, `cosh`, `atanh`
pub fn tanhf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return @floatCast(_math.tanh(base, x));
}
