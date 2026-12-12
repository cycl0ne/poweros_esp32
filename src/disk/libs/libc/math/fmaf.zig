// SPDX-License-Identifier: MIT
//! fmaf: a product and a sum, rounded once, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers `x` * `y` + `z`, rounded once, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn fmaf(base: *LibCBase, x: f32, y: f32, z: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -1136.
///
/// INPUTS:
/// - `x`: one factor.
/// - `y`: the other factor.
/// - `z`: the number added.
///
/// RESULT:
/// x * y + z.
///
/// BEHAVIOR:
/// The product is not rounded before the sum is made, which `x * y + z` in
/// C may or may not do. 0 times an infinity, and an infinite product added
/// to the infinity of the other sign, are domain errors: a NaN, and errno
/// EDOM. A sum too large for the type is an infinity, with errno ERANGE. A
/// NaN in any argument answers a NaN.
///
/// The answer is the number of the type nearest the true x * y + z.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `fma`, `fmod`, `scalbn`
pub fn fmaf(base: *LibCBase, x: f32, y: f32, z: f32) callconv(.c) f32 {
    return _math.fma(f32, base, x, y, z);
}
