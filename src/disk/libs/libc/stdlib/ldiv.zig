// SPDX-License-Identifier: MIT
//! ldiv: a long division's quotient and what is left.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Divides two long numbers, and answers the quotient and what is left.
///
/// SYNOPSIS:
/// ```zig
/// fn ldiv(base: *LibCBase, numerator: c_long, denominator: c_long) libc.ldiv_t
/// ```
///
/// SINCE: 1.0. LVO -328.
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
/// `lldiv` and `imaxdiv` are this call under their names: their numbers
/// are as wide as a `long` on the 64-bit machines.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It looks at its arguments alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `div`, `labs`
pub fn ldiv(_: *LibCBase, numerator: c_long, denominator: c_long) callconv(.c) libc.ldiv_t {
    if (denominator == 0) return .{ .quot = 0, .rem = numerator };
    if (denominator == -1) return .{ .quot = -%numerator, .rem = 0 };
    return .{ .quot = @divTrunc(numerator, denominator), .rem = @rem(numerator, denominator) };
}
