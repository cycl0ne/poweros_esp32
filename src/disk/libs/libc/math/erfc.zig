// SPDX-License-Identifier: MIT
//! erfc: the complement of the error function.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers 1 - erf(`x`).
///
/// SYNOPSIS:
/// ```zig
/// fn erfc(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -896.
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
/// For a double that is from 27.3 on; from 26.6 on the answer is
/// subnormal, and has fewer good bits the smaller it is.
///
/// The answer is within 4 units in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `erf`, `exp`
pub fn erfc(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.erfc(base, x);
}
