// SPDX-License-Identifier: MIT
//! fma: a product and a sum, rounded once.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers `x` * `y` + `z`, rounded once.
///
/// SYNOPSIS:
/// ```zig
/// fn fma(base: *LibCBase, x: f64, y: f64, z: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -1132.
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
/// `fmod`, `scalbn`
pub fn fma(base: *LibCBase, x: f64, y: f64, z: f64) callconv(.c) f64 {
    return _math.fma(f64, base, x, y, z);
}
