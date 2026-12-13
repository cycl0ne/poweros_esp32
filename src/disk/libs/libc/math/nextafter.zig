// SPDX-License-Identifier: MIT
//! nextafter: the next number towards another.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number of the type next to `x` in the direction of `y`.
///
/// SYNOPSIS:
/// ```zig
/// fn nextafter(base: *LibCBase, x: f64, y: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -1076.
///
/// INPUTS:
/// - `x`: the number to start from.
/// - `y`: the number that names the direction.
///
/// RESULT:
/// The neighbour of `x` on the side of `y`; `y` itself when the two are
/// equal.
///
/// BEHAVIOR:
/// From 0 the neighbour is the smallest subnormal number, of the sign of
/// the direction; from the smallest it is a 0 of that sign. From the
/// largest number onwards the answer is an infinity, with errno ERANGE;
/// from an infinity inwards it is the largest number. Equal arguments
/// answer `y`: nextafter(+0, -0) is -0. A NaN in either argument answers a
/// NaN.
///
/// The answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `nexttoward`
pub fn nextafter(base: *LibCBase, x: f64, y: f64) callconv(.c) f64 {
    return _math.nextafter(f64, base, x, y);
}
