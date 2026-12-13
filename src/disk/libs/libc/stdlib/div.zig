// SPDX-License-Identifier: MIT
//! div: a division's quotient and what is left.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Divides two numbers, and answers the quotient and what is left.
///
/// SYNOPSIS:
/// ```zig
/// fn div(base: *LibCBase, numerator: c_int, denominator: c_int) libc.div_t
/// ```
///
/// SINCE: 1.0. LVO -324.
///
/// INPUTS:
/// - `numerator`: the number divided.
/// - `denominator`: what it is divided by.
///
/// RESULT:
/// `quot`, the quotient cut towards zero, and `rem`, what is left:
/// `quot * denominator + rem` is `numerator`, and `rem` has the
/// numerator's sign or is 0.
///
/// BEHAVIOR:
/// C leaves two cases undefined, and a division of the machine's would
/// trap on them. Here they answer: a `denominator` of 0 gives a `quot`
/// of 0 and the numerator as `rem`; the lowest number divided by -1,
/// whose quotient does not fit, gives itself as `quot` and a `rem` of 0.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It looks at its arguments alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `ldiv`, `abs`
pub fn div(_: *LibCBase, numerator: c_int, denominator: c_int) callconv(.c) libc.div_t {
    if (denominator == 0) return .{ .quot = 0, .rem = numerator };
    if (denominator == -1) return .{ .quot = -%numerator, .rem = 0 };
    return .{ .quot = @divTrunc(numerator, denominator), .rem = @rem(numerator, denominator) };
}
