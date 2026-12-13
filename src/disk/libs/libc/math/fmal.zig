// SPDX-License-Identifier: MIT
//! fmal: a product and a sum, rounded once, for a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers `x` * `y` + `z`, rounded once, for a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn fmal(base: *LibCBase, x: c_longdouble, y: c_longdouble, z: c_longdouble) c_longdouble
/// ```
///
/// SINCE: 1.1. LVO -1140.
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
/// BUGS:
/// Computed at the precision of a double: the arguments are rounded to the
/// nearest double first - one beyond a double's range is an infinity to
/// this call - and the answer is a double widened. For a number no double
/// holds that is 11 bits (x86-64) or 60 bits (AArch64, RISC-V 64) short of
/// what the type could carry.
///
/// SEE ALSO:
/// `fma`, `fmod`, `scalbn`
pub fn fmal(base: *LibCBase, x: c_longdouble, y: c_longdouble, z: c_longdouble) callconv(.c) c_longdouble {
    return _math.fma(f64, base, _math.fromLong(x), _math.fromLong(y), _math.fromLong(z));
}
