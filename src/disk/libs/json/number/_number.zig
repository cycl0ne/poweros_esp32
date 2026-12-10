// SPDX-License-Identifier: MIT
//! Numbers between JSON's text and doubles, both ways and exactly, by
//! numeral.library (since 1.1; `numbers.zig`, imported as `numeral`).
//!
//! **Read** (`toDouble`): the double nearest the text, a tie to the even
//! one - and the whole number too where the text is one that fits 64
//! bits.
//!
//! **Written** (`write`): the fewest digits that read back as the same
//! double, the nearest such, put down as JavaScript writes a number:
//! plainly from 10^-6 up to 10^21, with an exponent outside that; minus
//! zero `-0`. A whole number of 64 bits as its digits (`writeWhole`).

const numeral = @import("numeral");
const sdk = @import("sdk");

/// The longest text `write` makes.
pub const text_max = 32;

/// A number read: its double, and the whole number when its text is one
/// that fits 64 bits.
pub const Read = struct {
    number: f64,
    integer: ?i64 = null,
};

/// The number a JSON number's `text` writes, its grammar checked already.
pub fn toDouble(text: []const u8) Read {
    const negative = text.len > 0 and text[0] == '-';
    const unsigned = if (negative) text[1..] else text;
    return .{ .number = numeral.parseDouble(text, 10, 0, null), .integer = wholeOf(unsigned, negative) };
}

/// The number when its text is a whole number of 64 bits, `negative` for
/// a minus before it; null for anything else.
fn wholeOf(text: []const u8, negative: bool) ?i64 {
    var magnitude: u64 = 0;
    const limit: u64 = if (negative) @as(u64, 1) << 63 else (@as(u64, 1) << 63) - 1;
    for (text) |char| {
        if (char < '0' or char > '9') return null;
        const digit: u64 = char - '0';
        if (magnitude > (limit - digit) / 10) return null;
        magnitude = magnitude * 10 + digit;
    }
    if (negative) return if (magnitude == @as(u64, 1) << 63) -9223372036854775807 - 1 else -@as(i64, @intCast(magnitude));
    return @intCast(magnitude);
}

/// A finite double as the shortest JSON text that reads back as it, into
/// `into`.
pub fn write(number: f64, into: *[text_max]u8) []const u8 {
    return numeral.write(number, 0, sdk.numeral.NUMERALF_SHORTEST | sdk.numeral.NUMERALF_MINUSZERO, into).?;
}

/// A whole number's digits, a minus before a negative one, into `into`.
pub fn writeWhole(integer: i64, into: *[text_max]u8) []const u8 {
    const length = numeral.formatInteger(@bitCast(integer), 10, sdk.numeral.NUMERALIF_SIGNED, into);
    return into[0..length];
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;

fn readBack(text: []const u8) !f64 {
    return toDouble(text).number;
}

fn written(number: f64, into: *[text_max]u8) ![]const u8 {
    return write(number, into);
}

test "numbers read to the nearest double" {
    const cases = [_][]const u8{
        "0",                "-0",                      "1",                                               "3.6",
        "-273.15",          "1e22",                    "1e23",                                            "123456789012345678901234567890",
        "0.1",              "2.2250738585072014e-308", "4.9e-324",                                        "1.7976931348623157e308",
        "9007199254740993", "0.30000000000000004",     "1E+2",                                            "12.5e-3",
        "2.5e-325",         "1e400",                   "0.000000000000000000000000000000000000000000001", "7.2057594037927933e16",
        "89255.0e-22",      "1448997445238699",
    };
    for (cases) |text| {
        const expected = try std.fmt.parseFloat(f64, text);
        const got = try readBack(text);
        try testing.expectEqual(@as(u64, @bitCast(expected)), @as(u64, @bitCast(got)));
    }
}

test "a whole number's text is kept exactly when it fits 64 bits" {
    try testing.expectEqual(@as(?i64, 9007199254740993), toDouble("9007199254740993").integer);
    try testing.expectEqual(@as(?i64, -9223372036854775808), toDouble("-9223372036854775808").integer);
    try testing.expectEqual(@as(?i64, null), toDouble("9223372036854775808").integer);
    try testing.expectEqual(@as(?i64, null), toDouble("1.0").integer);
}

test "numbers written in the fewest digits that read back the same" {
    var into: [text_max]u8 = undefined;
    const cases = [_]struct { number: f64, text: []const u8 }{
        .{ .number = 0, .text = "0" },
        .{ .number = -0.0, .text = "-0" },
        .{ .number = 3.6, .text = "3.6" },
        .{ .number = -273.15, .text = "-273.15" },
        .{ .number = 0.30000000000000004, .text = "0.30000000000000004" },
        .{ .number = 1e21, .text = "1e+21" },
        .{ .number = 1e20, .text = "100000000000000000000" },
        .{ .number = 123456789, .text = "123456789" },
        .{ .number = 0.000001, .text = "0.000001" },
        .{ .number = 0.0000001, .text = "1e-7" },
        .{ .number = 5e-324, .text = "5e-324" },
        .{ .number = 1.7976931348623157e308, .text = "1.7976931348623157e+308" },
        .{ .number = 2.5, .text = "2.5" },
        .{ .number = 9007199254740993.0, .text = "9007199254740992" },
        // A power of two, whose double below is nearer than the one
        // above: the 16 digits above it, as JavaScript writes it.
        .{ .number = 0x1p-24, .text = "5.960464477539063e-8" },
    };
    for (cases) |case| try testing.expectEqualStrings(case.text, try written(case.number, &into));
}

test "a thousand doubles written and read back are the same doubles" {
    var prng = std.Random.DefaultPrng.init(0x5EED);
    var into: [text_max]u8 = undefined;
    var count: usize = 0;
    while (count < 1000) : (count += 1) {
        const bits = prng.random().int(u64);
        const number: f64 = @bitCast(bits);
        if (std.math.isNan(number) or std.math.isInf(number)) continue;
        const text = try written(number, &into);
        const back = try readBack(text);
        try testing.expectEqual(bits, @as(u64, @bitCast(back)));
        // And as short as the shortest there is.
        var shortest: [64]u8 = undefined;
        const theirs = try std.fmt.bufPrint(&shortest, "{e}", .{number});
        try testing.expectEqual(significantDigits(theirs), significantDigits(text));
    }
}

/// How many digits a number's text has from its first nonzero one to its
/// last nonzero one, its exponent aside.
fn significantDigits(text: []const u8) usize {
    var first: ?usize = null;
    var last: usize = 0;
    var n: usize = 0;
    for (text) |char| {
        if (char == 'e') break;
        if (char < '0' or char > '9') continue;
        if (char != '0') {
            if (first == null) first = n;
            last = n;
        }
        n += 1;
    }
    return if (first) |at| last - at + 1 else 0;
}

test "whole numbers written exactly" {
    var into: [text_max]u8 = undefined;
    try testing.expectEqualStrings("-9223372036854775808", writeWhole(-9223372036854775808, &into));
    try testing.expectEqualStrings("0", writeWhole(0, &into));
    try testing.expectEqualStrings("42", writeWhole(42, &into));
}
