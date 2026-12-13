// SPDX-License-Identifier: MIT
//! erfcf: the complement of the error function, for a float.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers 1 - erf(`x`), for a float.
///
/// SYNOPSIS:
/// ```zig
/// fn erfcf(base: *LibCBase, x: f32) f32
/// ```
///
/// SINCE: 1.1. LVO -900.
///
/// INPUTS:
/// - `x`: any number.
///
/// RESULT:
/// erfc(x), from 0 to 2.
///
/// BEHAVIOR:
/// For a large `x`, where erf(x) is 1 to every digit, the answer still has
/// its own digits. erfc(-inf) is 2 and erfc(+inf) is +0. An answer too
/// small to be anything but 0 is +0, with errno ERANGE. A NaN answers a
/// NaN.
///
/// What is too large or too small is told by a float's range, though the
/// arithmetic is a double's: the double answer is rounded to a float, and
/// errno set to ERANGE when that makes an infinity of a finite number or a
/// 0 of one that is not.
///
/// The arithmetic is done in double precision and the answer rounded to a
/// float once: it is within 1 unit in the last place of the true one, and
/// the float nearest it but for the rare tie.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `erfc`, `erf`, `exp`
pub fn erfcf(base: *LibCBase, x: f32) callconv(.c) f32 {
    return _math.narrow(base, _math.erfc(base, x));
}
