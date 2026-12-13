// SPDX-License-Identifier: MIT
//! remquo: the remainder and the low bits of the quotient.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers the remainder of `x` / `y` as `remainder` does, and tells the
/// quotient's low bits.
///
/// SYNOPSIS:
/// ```zig
/// fn remquo(base: *LibCBase, x: f64, y: f64, quotient: *c_int) f64
/// ```
///
/// SINCE: 1.1. LVO -1040.
///
/// INPUTS:
/// - `x`: the number divided.
/// - `y`: the number divided by.
/// - `quotient`: told the whole quotient's sign and the low 31 bits of its
///   magnitude.
///
/// RESULT:
/// x - n * y for the whole n nearest x / y, the even one of two as near.
///
/// BEHAVIOR:
/// The remainder is `remainder`'s, exact. `quotient` is told n cut to 31
/// bits with the sign of x / y: enough to know which part of a period `x`
/// fell into. A `y` of 0 and an infinite `x` are domain errors: a NaN,
/// errno EDOM, and a quotient of 0. A NaN in either argument answers a
/// NaN, with a quotient of 0.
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
/// `remainder`, `fmod`
pub fn remquo(base: *LibCBase, x: f64, y: f64, quotient: *c_int) callconv(.c) f64 {
    return _math.remquo(base, x, y, quotient);
}
