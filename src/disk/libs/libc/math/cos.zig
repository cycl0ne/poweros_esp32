// SPDX-License-Identifier: MIT
//! cos: the cosine of an angle.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the cosine of an angle in radians.
///
/// SYNOPSIS:
/// ```zig
/// fn cos(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -560.
///
/// INPUTS:
/// - `x`: the angle, in radians.
///
/// RESULT:
/// The cosine, from -1 to 1.
///
/// BEHAVIOR:
/// cos(+-0) is 1. An infinity is a domain error: a NaN, and errno EDOM. A
/// NaN answers a NaN.
///
/// An angle of any size is reduced by a pi of as many bits as it takes:
/// cos(1e300) is as good as cos(1).
///
/// The answer is within 1 unit in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `sin`, `tan`, `acos`
pub fn cos(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.cos(base, x);
}
