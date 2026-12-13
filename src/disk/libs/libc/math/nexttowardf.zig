// SPDX-License-Identifier: MIT
//! nexttowardf: the next number towards a long double, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number of the type next to `x` in the direction of `y`, a
/// long double, for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn nexttowardf(base: *LibCBase, x: f32, y: c_longdouble) f32
/// ```
///
/// SINCE: 1.1. LVO -1092.
///
/// INPUTS:
/// - `x`: the number to start from.
/// - `y`: the number that names the direction, at its full precision.
///
/// RESULT:
/// The neighbour of `x` on the side of `y`; `y`, in the type of `x`, when
/// the two are equal.
///
/// BEHAVIOR:
/// As `nextafter`, but the direction is compared at the precision of a
/// long double, so a `y` that differs from `x` by less than the type of
/// `x` can tell still names a side. From the largest number onwards the
/// answer is an infinity, with errno ERANGE. A NaN in either argument
/// answers a NaN.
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
/// `nexttoward`, `nextafter`
pub fn nexttowardf(base: *LibCBase, x: f32, y: c_longdouble) callconv(.c) f32 {
    return _math.nexttoward(f32, base, x, y);
}
