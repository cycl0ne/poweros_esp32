// SPDX-License-Identifier: MIT
//! nextafterl: the next number towards another, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the number of the type next to `x` in the direction of `y`, for
/// a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn nextafterl(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1084.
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
/// For arguments a double holds the answer is exact.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `nexttowardl` is this call under its other name: both of its arguments
/// are long doubles.
///
/// BUGS:
/// Computed at the precision of a double: the arguments are rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry. The neighbour answered is a double's
/// neighbour, not a long double's: the step is that much coarser.
///
/// SEE ALSO:
/// `nextafter`, `nexttoward`
pub fn nextafterl(base: *LibCBase, x: c_longdouble, y: c_longdouble) callconv(.c) c_longdouble {
    return _math.nextafter(f64, base, _math.fromLong(x), _math.fromLong(y));
}
