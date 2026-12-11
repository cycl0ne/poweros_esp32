// SPDX-License-Identifier: MIT
//! strtod: a number read from a string to the double nearest it.
//!
//! What a number looks like is C's business and read here, byte by byte,
//! so that `end` stops where C says it stops: "1e" is the number 1 and
//! an `e`, "0x" a 0 and an `x`. The decimal digits found are then made
//! a double by `std.fmt.parseFloat`, which rounds correctly whatever
//! their count (Eisel and Lemire's method, and exact decimal arithmetic
//! where that cannot decide). Hexadecimal digits are bits already: they
//! are gathered and rounded here (`fromBits`), once, to even on a tie.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _number = @import("_number.zig");

/// Reads a number from a string to the double nearest it.
///
/// SYNOPSIS:
/// ```zig
/// fn strtod(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) f64
/// ```
///
/// SINCE: 1.0. LVO -132.
///
/// INPUTS:
/// - `text`: the string: white space, a `+` or a `-`, and a number in
///   one of the forms below.
/// - `end`: told where the number stopped: the first byte that is not
///   part of it, `text` itself when there was no number. Null when the
///   caller does not want to know.
///
/// RESULT:
/// The double nearest the number, to even on a tie. 0 when the string
/// holds no number; errno is then left alone, and `end` is `text`.
/// `HUGE_VAL` - infinity - with the number's sign, errno ERANGE, for a
/// number too large for a double. A zero with the number's sign, errno
/// ERANGE, for a number that is not zero and too small to be anything
/// else.
///
/// BEHAVIOR:
/// White space in front is passed over, and one sign taken. Then, the
/// longest of these that stands there:
/// - decimal digits with a point among them, before them or after them
///   or with none, and then an `e` or `E`, a sign or none, and decimal
///   digits for a power of ten: `12`, `.5`, `3.`, `6.02e23`, `1E-7`;
/// - `0x` or `0X`, hexadecimal digits with a point or without, and then
///   a `p` or `P`, a sign or none, and decimal digits for a power of
///   two: `0x1p-3`, `0X1.8`, `0x.8p1`;
/// - `inf` or `infinity`, in any case: infinity;
/// - `nan`, in any case, and then nothing or letters, digits and
///   underscores in round brackets: a quiet NaN, whatever the brackets
///   hold.
/// A part that is begun and not finished is not the number's: an `e`
/// with no digits behind it, a `0x` with no hexadecimal digit, `nan(`
/// with no closing bracket and `infin` end the number before them. The
/// point is a `.` always. A `-` in front makes the result negative,
/// zeros, infinity and NaN too. As many digits as stand there are read,
/// and all of them count: the result is the double nearest the number
/// written, not the one nearest its first seventeen digits. errno is
/// set on a failure alone and never to 0.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe in itself; nothing is allocated, and the stack
///   used does not grow with the number's length. errno is the base's,
///   written without a lock.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// A number so small that it comes out as a subnormal double, less
/// exact than a double is, is not reported: errno is set when the
/// result is zero alone. "infinity" written out is infinity and no
/// error.
///
/// SEE ALSO:
/// `strtol`, `strtoul`
pub fn strtod(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) callconv(.c) f64 {
    var at = _number.skipSpace(text);
    const negative = at[0] == '-';
    if (at[0] == '+' or at[0] == '-') at += 1;
    const read = named(at) orelse hexadecimal(at) orelse decimal(at) orelse {
        if (end) |told| told.* = @constCast(text);
        return 0;
    };
    if (end) |told| told.* = @constCast(read.end);
    if (read.out_of_range) _errno.set(base, libc.ERANGE);
    return if (negative) -read.value else read.value;
}

/// A number as it was read, without its sign.
const Read = struct {
    value: f64,
    /// Behind its last byte.
    end: [*:0]const u8,
    /// Too large for a double, or too small to be anything but zero.
    out_of_range: bool = false,
};

/// Whether `word`, written in small letters, stands at `at` in any
/// case.
fn standsAt(at: [*:0]const u8, comptime word: []const u8) bool {
    inline for (word, 0..) |letter, i| {
        // A NUL is no letter: the comparison ends at the string's end.
        if (at[i] | 0x20 != letter) return false;
    }
    return true;
}

/// `inf`, `infinity`, `nan` or `nan(...)`; null when none stands there.
fn named(at: [*:0]const u8) ?Read {
    if (standsAt(at, "inf")) {
        const whole = standsAt(at + 3, "inity");
        return .{ .value = std.math.inf(f64), .end = at + @as(usize, if (whole) 8 else 3) };
    }
    if (!standsAt(at, "nan")) return null;
    var end = at + 3;
    if (end[0] == '(') {
        var inside = end + 1;
        while (_number.digitOf(inside[0]) != null or inside[0] == '_') inside += 1;
        if (inside[0] == ')') end = inside + 1;
    }
    return .{ .value = std.math.nan(f64), .end = end };
}

/// The exponent behind an `e` or a `p`: a sign or none, and decimal
/// digits. Null when no digit stands there; the letter is then not the
/// number's. A value beyond any double's reach stays beyond it.
const Exponent = struct { value: i64, end: [*:0]const u8 };

fn exponent(at: [*:0]const u8) ?Exponent {
    var digits = at;
    const negative = digits[0] == '-';
    if (digits[0] == '+' or digits[0] == '-') digits += 1;
    if (digits[0] < '0' or digits[0] > '9') return null;
    var value: i64 = 0;
    while (digits[0] >= '0' and digits[0] <= '9') : (digits += 1) {
        if (value < 100_000_000) value = value * 10 + (digits[0] - '0');
    }
    return .{ .value = if (negative) -value else value, .end = digits };
}

/// A decimal number: digits, a point and digits, an exponent. Null when
/// there is no digit.
fn decimal(at: [*:0]const u8) ?Read {
    var end = at;
    var digits: usize = 0;
    var nonzero = false;
    var point = false;
    while (true) : (end += 1) {
        if (end[0] >= '0' and end[0] <= '9') {
            digits += 1;
            if (end[0] != '0') nonzero = true;
        } else if (end[0] == '.' and !point) {
            point = true;
        } else break;
    }
    if (digits == 0) return null;
    if (end[0] == 'e' or end[0] == 'E') {
        if (exponent(end + 1)) |power| end = power.end;
    }
    const length = @intFromPtr(end) - @intFromPtr(at);
    // What was read is a number as parseFloat writes one too: it has no
    // fault to find.
    const value = std.fmt.parseFloat(f64, at[0..length]) catch 0;
    return .{
        .value = value,
        .end = end,
        .out_of_range = std.math.isInf(value) or (value == 0 and nonzero),
    };
}

/// A hexadecimal number: `0x`, digits, a point and digits, an exponent
/// of two. Null when no `0x` with a digit behind it stands there: the
/// `0` is then a decimal number.
fn hexadecimal(at: [*:0]const u8) ?Read {
    if (at[0] != '0' or (at[1] != 'x' and at[1] != 'X')) return null;
    var end = at + 2;
    // The number is `bits` × 2^`power`, and `more` when digits that
    // were not all zero no longer fitted into `bits`.
    var bits: u64 = 0;
    var power: i64 = 0;
    var more = false;
    var digits: usize = 0;
    var point = false;
    while (true) : (end += 1) {
        if (_number.digitIn(end[0], 16)) |digit| {
            digits += 1;
            if (bits >> 60 == 0) {
                bits = bits << 4 | digit;
                if (point) power -= 4;
            } else {
                if (digit != 0) more = true;
                if (!point) power += 4;
            }
        } else if (end[0] == '.' and !point) {
            point = true;
        } else break;
    }
    if (digits == 0) return null;
    if (end[0] == 'p' or end[0] == 'P') {
        if (exponent(end + 1)) |by| {
            power += by.value;
            end = by.end;
        }
    }
    const value = fromBits(bits, power, more);
    return .{
        .value = value,
        .end = end,
        .out_of_range = std.math.isInf(value) or (value == 0 and bits != 0),
    };
}

/// The double nearest `bits` × 2^`power` - a little more than that when
/// `more` -, to even on a tie; infinity when it is too large.
fn fromBits(bits: u64, power: i64, more: bool) f64 {
    if (bits == 0) return 0;
    // The highest bit set brought to the top: the number is now from
    // 1 up to 2, times 2^`top`.
    const lead = @clz(bits);
    const whole = bits << @intCast(lead);
    const top = power - lead + 63;
    if (top > 1023) return std.math.inf(f64);
    // A double keeps 53 bits of that, and one fewer for each power of
    // two below the smallest normal number's.
    const kept: i64 = if (top >= -1022) 53 else 53 - (-1022 - top);
    if (kept < 0) return 0;
    const dropped: u7 = @intCast(64 - kept);
    var mantissa: u64 = if (dropped == 64) 0 else whole >> @intCast(dropped);
    const rest: u64 = if (dropped == 64) whole else whole & ((@as(u64, 1) << @intCast(dropped)) - 1);
    const half = @as(u64, 1) << @intCast(dropped - 1);
    if (rest > half or (rest == half and (more or mantissa & 1 == 1))) mantissa += 1;
    if (top < -1022) {
        // A subnormal number is its bits and nothing else; one rounded
        // up to 2^52 is the smallest normal number, bit for bit.
        return @bitCast(mantissa);
    }
    var scale = top;
    if (mantissa == 1 << 53) {
        mantissa >>= 1;
        scale += 1;
        if (scale > 1023) return std.math.inf(f64);
    }
    const field: u64 = @intCast(scale + 1023);
    return @bitCast(field << 52 | (mantissa & ((1 << 52) - 1)));
}
