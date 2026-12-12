// SPDX-License-Identifier: MIT
//! fdim: the positive difference.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers `x` - `y` when `x` is the larger, and +0 otherwise.
///
/// SYNOPSIS:
/// ```zig
/// fn fdim(base: *LibCBase, x: f64, y: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -1096.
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
/// `fmax`, `fmin`, `fabs`
pub fn fdim(base: *LibCBase, x: f64, y: f64) callconv(.c) f64 {
    return _math.fdim(f64, base, x, y);
}
