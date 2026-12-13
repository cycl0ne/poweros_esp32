// SPDX-License-Identifier: MIT
//! exp2: 2 to a power.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _math = @import("_math.zig");

/// Answers 2 to the power `x`.
///
/// SYNOPSIS:
/// ```zig
/// fn exp2(base: *LibCBase, x: f64) f64
/// ```
///
/// SINCE: 1.1. LVO -680.
///
/// INPUTS:
/// - `x`: the power.
///
/// RESULT:
/// 2^x, above 0.
///
/// BEHAVIOR:
/// exp2(+-0) is 1, exp2(+inf) is +inf and exp2(-inf) is +0. A whole `x`
/// answers the power of two exactly. An answer too large for the type is
/// +inf, and one too small to be anything but 0 is +0, each with errno
/// ERANGE; a subnormal answer sets nothing. A NaN answers a NaN.
///
/// A double overflows for an `x` of 1024 and above and is 0 below -1075.
///
/// The answer is within 1 unit in the last place of the true one, as
/// measured against a reference of 113 bits; that is not proven.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `exp`, `log2`, `scalbn`, `pow`
pub fn exp2(base: *LibCBase, x: f64) callconv(.c) f64 {
    return _math.exp2(base, x);
}
