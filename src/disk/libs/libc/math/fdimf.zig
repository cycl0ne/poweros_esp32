// SPDX-License-Identifier: MIT
//! fdimf: the positive difference, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers `x` - `y` when `x` is the larger, and +0 otherwise, for a
/// float.
///
/// SYNOPSIS:
/// ```zig
/// fn fdimf(base: *LibCBase, x: f32, y: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -1100.
///
/// INPUTS:
/// - `x`: the number subtracted from.
/// - `y`: the number subtracted.
///
/// RESULT:
/// The difference, 0 or above.
///
/// BEHAVIOR:
/// A NaN in either argument answers a NaN. A difference too large for the
/// type is +inf, with errno ERANGE.
///
/// The difference is rounded once, as a subtraction is.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `fdim`, `fmax`, `fmin`, `fabs`
pub fn fdimf(base: *LibCBase, x: f32, y: f32) callconv(.c) f32 {
    return _math.fdim(f32, base, x, y);
}
