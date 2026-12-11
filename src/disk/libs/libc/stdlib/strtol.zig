// SPDX-License-Identifier: MIT
//! strtol: a whole number read from a string in base `radix`.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _number = @import("_number.zig");

/// Reads a whole number from a string in base `radix`.
///
/// SYNOPSIS:
/// ```zig
/// fn strtol(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8, radix: c_int) c_long
/// ```
///
/// SINCE: 1.0. LVO -124.
///
/// INPUTS:
/// - `text`: the string: white space, a `+` or a `-`, and digits.
/// - `end`: told where the number stopped: the first byte that is not
///   part of it, `text` itself when there was no number. Null when the
///   caller does not want to know.
/// - `radix`: the base, 2 to 36, the letters `a` to `z` in either case
///   being the digits from 10 on; or 0, to take it from the number's
///   start: `0x` or `0X` means 16, another leading `0` means 8,
///   anything else 10.
///
/// RESULT:
/// The number. 0 when the string holds none; errno is then left alone,
/// and `end` is `text`. `LONG_MAX` or `LONG_MIN`, errno ERANGE, for a
/// number above or below what a `long` of 64 bits holds; `end` is still
/// behind its last digit. 0, errno EINVAL, `end` at `text`, for a
/// `radix` that is none of the above.
///
/// BEHAVIOR:
/// White space in front is passed over - the space and the bytes 9 to
/// 13. One sign may follow, then in base 16 a `0x` or `0X`, then the
/// digits, as many as there are: the number ends at the first byte that
/// is no digit of the base. A `0x` with no hexadecimal digit behind it
/// is the number 0, stopped at the `x`. A sign with no digit behind it
/// is no number. `-9223372036854775808` is `LONG_MIN` and no error.
/// errno is set on a failure alone and never to 0: who wants to tell
/// `LONG_MAX` read from `LONG_MAX` out of range sets errno to 0 before
/// the call.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe in itself; nothing is allocated. errno is the
///   base's, written without a lock.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `0b` for base 2 is C23's and is not read: in base 2 or 0, "0b101" is
/// the number 0, stopped at the `b`.
///
/// SEE ALSO:
/// `strtoul`, `strtod`
pub fn strtol(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8, radix: c_int) callconv(.c) c_long {
    if (!_number.validRadix(radix)) {
        if (end) |told| told.* = @constCast(text);
        _errno.set(base, libc.EINVAL);
        return 0;
    }
    const whole = _number.readWhole(text, radix);
    if (end) |told| told.* = @constCast(whole.end);
    // A long's lowest number has no counterpart above 0: its magnitude
    // is one more than the highest's.
    const highest: u64 = std.math.maxInt(c_long);
    const limit = if (whole.negative) highest + 1 else highest;
    if (whole.overflow or whole.magnitude > limit) {
        _errno.set(base, libc.ERANGE);
        return if (whole.negative) std.math.minInt(c_long) else std.math.maxInt(c_long);
    }
    const value: u64 = if (whole.negative) 0 -% whole.magnitude else whole.magnitude;
    return @bitCast(value);
}
