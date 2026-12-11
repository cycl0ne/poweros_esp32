// SPDX-License-Identifier: MIT
//! strtoul: an unsigned whole number read from a string in base
//! `radix`.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _number = @import("_number.zig");

/// Reads an unsigned whole number from a string in base `radix`.
///
/// SYNOPSIS:
/// ```zig
/// fn strtoul(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8, radix: c_int) c_ulong
/// ```
///
/// SINCE: 1.0. LVO -288.
///
/// INPUTS:
/// - `text`: the string: white space, a `+` or a `-`, and digits.
/// - `end`: told where the number stopped: the first byte that is not
///   part of it, `text` itself when there was no number. Null when the
///   caller does not want to know.
/// - `radix`: the base, 2 to 36, or 0 to take it from the number's
///   start, as in `strtol`.
///
/// RESULT:
/// The number. 0 when the string holds none; errno is then left alone,
/// and `end` is `text`. `ULONG_MAX`, errno ERANGE, when the digits say
/// more than an `unsigned long` of 64 bits holds, with a `-` in front or
/// without; `end` is still behind the last digit. 0, errno EINVAL, `end`
/// at `text`, for a `radix` that is neither 0 nor 2 to 36.
///
/// BEHAVIOR:
/// The string is read as `strtol` reads it: white space, one sign, in
/// base 16 a `0x`, the digits. A `-` is taken, as C has it: the digits'
/// number is read first and then negated as an unsigned one, so "-1" is
/// `ULONG_MAX` and no error. Only what the digits themselves come to
/// can be out of range. errno is set on a failure alone and never to 0.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe in itself; nothing is allocated. errno is the
///   base's, written without a lock.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// A caller who must refuse negative numbers looks for the `-` itself:
/// nothing in the result tells "-1" from "18446744073709551615".
///
/// SEE ALSO:
/// `strtol`, `strtod`
pub fn strtoul(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8, radix: c_int) callconv(.c) c_ulong {
    if (!_number.validRadix(radix)) {
        if (end) |told| told.* = @constCast(text);
        _errno.set(base, libc.EINVAL);
        return 0;
    }
    const whole = _number.readWhole(text, radix);
    if (end) |told| told.* = @constCast(whole.end);
    if (whole.overflow) {
        _errno.set(base, libc.ERANGE);
        return std.math.maxInt(c_ulong);
    }
    return if (whole.negative) 0 -% whole.magnitude else whole.magnitude;
}
