// SPDX-License-Identifier: MIT
//! fdiml: the positive difference, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers `x` - `y` when `x` is the larger, and +0 otherwise, for a long
/// double.
///
/// SYNOPSIS:
/// ```zig
/// fn fdiml(base: *LibCBase, x: c_longdouble, y: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1104.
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
/// BUGS:
/// Computed at the precision of a double: the arguments are rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `fdim`, `fmax`, `fmin`, `fabs`
pub fn fdiml(base: *LibCBase, x: c_longdouble, y: c_longdouble) callconv(.c) c_longdouble {
    return _math.fdim(f64, base, _math.fromLong(x), _math.fromLong(y));
}
