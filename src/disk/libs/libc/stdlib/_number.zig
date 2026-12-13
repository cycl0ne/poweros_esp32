// SPDX-License-Identifier: MIT
//! What the calls that read a number from a string share: the white
//! space in front of one, a digit's worth, and the whole number of
//! `strtol` and `strtoul` read up to where it stops.
//!
//! A whole number in a string is, as C writes it: white space, a `+` or
//! a `-`, in base 16 a `0x` or `0X`, and digits of the base - `0` to
//! `9`, then the letters `a` to `z` in either case for 10 to 35. A base
//! of 0 takes the base from what stands there: `0x` and a hexadecimal
//! digit mean 16, another leading `0` means 8, anything else 10.

const std = @import("std");

/// Whether a byte is white space as C's "C" locale has it: the space,
/// the tab, the newline, the vertical tab, the form feed and the
/// carriage return.
pub fn isSpace(byte: u8) bool {
    return byte == ' ' or (byte >= '\t' and byte <= '\r');
}

/// The first byte of a string that is no white space; its NUL when
/// there is nothing else.
pub fn skipSpace(text: [*:0]const u8) [*:0]const u8 {
    var at = text;
    while (isSpace(at[0])) at += 1;
    return at;
}

/// What a byte is worth as a digit: 0 to 9 for `0` to `9`, 10 to 35 for
/// a letter in either case. Null for a byte that is neither.
pub fn digitOf(byte: u8) ?u8 {
    return switch (byte) {
        '0'...'9' => byte - '0',
        'a'...'z' => byte - 'a' + 10,
        'A'...'Z' => byte - 'A' + 10,
        else => null,
    };
}

/// A byte's worth in base `radix`; null when it is no digit of it.
pub fn digitIn(byte: u8, radix: u8) ?u8 {
    const digit = digitOf(byte) orelse return null;
    return if (digit < radix) digit else null;
}

/// A whole number as it was read.
pub const Whole = struct {
    /// What the digits come to, without the sign. Not to be used when
    /// `overflow` is set.
    magnitude: u64 = 0,
    /// A `-` stood in front.
    negative: bool = false,
    /// The digits say more than 64 bits hold.
    overflow: bool = false,
    /// Behind the last digit read; the start of the text - white space
    /// and all - when no digit was.
    end: [*:0]const u8,
};

/// Whether `radix` is a base the calls take: 0, or 2 to 36.
pub fn validRadix(radix: c_int) bool {
    return radix == 0 or (radix >= 2 and radix <= 36);
}

/// The whole number at the start of `text` in base `radix`, which is 0
/// or 2 to 36. Every digit that belongs to the number is read, also
/// when the number has long outgrown 64 bits, so `end` is behind the
/// number in either case.
pub fn readWhole(text: [*:0]const u8, radix: c_int) Whole {
    var whole: Whole = .{ .end = text };
    var at = skipSpace(text);
    if (at[0] == '+' or at[0] == '-') {
        whole.negative = at[0] == '-';
        at += 1;
    }
    var base: u8 = @intCast(radix);
    // "0x" belongs to the number only with a hexadecimal digit behind
    // it: in "0xg" the number is the 0, and it stops at the x.
    if ((base == 0 or base == 16) and at[0] == '0' and (at[1] == 'x' or at[1] == 'X') and digitIn(at[2], 16) != null) {
        at += 2;
        base = 16;
    } else if (base == 0) {
        base = if (at[0] == '0') 8 else 10;
    }
    const digits = at;
    while (digitIn(at[0], base)) |digit| : (at += 1) {
        if (whole.overflow) continue;
        const scaled = @mulWithOverflow(whole.magnitude, @as(u64, base));
        const summed = @addWithOverflow(scaled[0], @as(u64, digit));
        if (scaled[1] != 0 or summed[1] != 0) {
            whole.overflow = true;
        } else {
            whole.magnitude = summed[0];
        }
    }
    if (at != digits) whole.end = at;
    return whole;
}

// --- tests (host: ./zig build test-libc) --------------------------------------

const testing = std.testing;

test "a whole number: its sign, its base by its prefix, and where it stops" {
    const plain = readWhole("  \t\n-123abc", 10);
    try testing.expectEqual(@as(u64, 123), plain.magnitude);
    try testing.expect(plain.negative and !plain.overflow);
    try testing.expectEqual(@as(u8, 'a'), plain.end[0]);

    const text: [*:0]const u8 = "0xg";
    const zero = readWhole(text, 0);
    try testing.expectEqual(@as(u64, 0), zero.magnitude);
    try testing.expectEqual(text + 1, zero.end);

    const none: [*:0]const u8 = "  +";
    try testing.expectEqual(none, readWhole(none, 10).end);

    const most = readWhole("18446744073709551615", 10);
    try testing.expectEqual(@as(u64, std.math.maxInt(u64)), most.magnitude);
    try testing.expect(!most.overflow);
    const more = readWhole("18446744073709551616 ", 10);
    try testing.expect(more.overflow);
    try testing.expectEqual(@as(u8, ' '), more.end[0]);
}
