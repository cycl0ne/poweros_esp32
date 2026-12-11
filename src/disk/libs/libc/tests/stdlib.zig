// SPDX-License-Identifier: MIT
//! Host tests of libc.library's `stdlib/` calls, through the jump table.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const Rig = @import("rig.zig").Rig;
const LibCBase = @import("rig.zig").LibCBase;

const testing = std.testing;

const long_max: c_long = std.math.maxInt(c_long);
const long_min: c_long = std.math.minInt(c_long);
const ulong_max: c_ulong = std.math.maxInt(c_ulong);

/// What a call that reads a number is expected to answer for a text:
/// the number, how many bytes of the text it took, and errno, which was
/// 0 before.
fn Case(comptime Number: type) type {
    return struct { text: [*:0]const u8, radix: c_int = 10, value: Number, taken: usize, errno: c_int = 0 };
}

test "libc: strtol reads a whole number in any base and says where it stopped" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const cases = [_]Case(c_long){
        .{ .text = "123", .value = 123, .taken = 3 },
        .{ .text = "  -42xyz", .value = -42, .taken = 5 },
        .{ .text = "\t\n\x0b\x0c\r +7 8", .value = 7, .taken = 8 },
        .{ .text = "0", .value = 0, .taken = 1 },
        .{ .text = "-0", .value = 0, .taken = 2 },
        .{ .text = "00012", .value = 12, .taken = 5 },
        // The base by the prefix.
        .{ .text = "0x1F", .radix = 0, .value = 31, .taken = 4 },
        .{ .text = "0X1f", .radix = 0, .value = 31, .taken = 4 },
        .{ .text = "-0x10", .radix = 0, .value = -16, .taken = 5 },
        .{ .text = "017", .radix = 0, .value = 15, .taken = 3 },
        .{ .text = "17", .radix = 0, .value = 17, .taken = 2 },
        .{ .text = "0", .radix = 0, .value = 0, .taken = 1 },
        .{ .text = "08", .radix = 0, .value = 0, .taken = 1 },
        .{ .text = "0b101", .radix = 0, .value = 0, .taken = 1 },
        // A 0x with no digit behind it is the number 0.
        .{ .text = "0x", .radix = 0, .value = 0, .taken = 1 },
        .{ .text = "0xg", .radix = 16, .value = 0, .taken = 1 },
        .{ .text = "0x", .radix = 16, .value = 0, .taken = 1 },
        // The prefix is base 16's alone.
        .{ .text = "0x1f", .radix = 16, .value = 31, .taken = 4 },
        .{ .text = "1f", .radix = 16, .value = 31, .taken = 2 },
        .{ .text = "0x10", .radix = 10, .value = 0, .taken = 1 },
        .{ .text = "0x10", .radix = 8, .value = 0, .taken = 1 },
        .{ .text = "0x10", .radix = 36, .value = 33 * 36 * 36 + 36, .taken = 4 },
        // Digits of the base, and no others.
        .{ .text = "1012", .radix = 2, .value = 5, .taken = 3 },
        .{ .text = "778", .radix = 8, .value = 63, .taken = 2 },
        .{ .text = "Zz!", .radix = 36, .value = 35 * 36 + 35, .taken = 2 },
        .{ .text = "12a", .radix = 10, .value = 12, .taken = 2 },
        .{ .text = "z", .radix = 35, .value = 0, .taken = 0 },
        // No number: nothing is taken, the white space neither.
        .{ .text = "", .value = 0, .taken = 0 },
        .{ .text = "   ", .value = 0, .taken = 0 },
        .{ .text = "abc", .value = 0, .taken = 0 },
        .{ .text = "  -", .value = 0, .taken = 0 },
        .{ .text = "+ 1", .value = 0, .taken = 0 },
        .{ .text = "--1", .value = 0, .taken = 0 },
        .{ .text = " -x1", .radix = 16, .value = 0, .taken = 0 },
        // The limits, and one beyond each.
        .{ .text = "9223372036854775807", .value = long_max, .taken = 19 },
        .{ .text = "9223372036854775808", .value = long_max, .taken = 19, .errno = libc.ERANGE },
        .{ .text = "-9223372036854775808", .value = long_min, .taken = 20 },
        .{ .text = "-9223372036854775809", .value = long_min, .taken = 20, .errno = libc.ERANGE },
        .{ .text = "0x7fffffffffffffff", .radix = 0, .value = long_max, .taken = 18 },
        .{ .text = "-0x8000000000000000", .radix = 0, .value = long_min, .taken = 19 },
        .{ .text = "0x8000000000000000", .radix = 0, .value = long_max, .taken = 18, .errno = libc.ERANGE },
        // Every digit is taken, however far out of range.
        .{ .text = "99999999999999999999999999999999 ", .value = long_max, .taken = 32, .errno = libc.ERANGE },
        .{ .text = "-99999999999999999999999999999999", .value = long_min, .taken = 33, .errno = libc.ERANGE },
        .{ .text = "18446744073709551617", .value = long_max, .taken = 20, .errno = libc.ERANGE },
        // A base that is none: nothing is read.
        .{ .text = "123", .radix = 1, .value = 0, .taken = 0, .errno = libc.EINVAL },
        .{ .text = "123", .radix = -1, .value = 0, .taken = 0, .errno = libc.EINVAL },
        .{ .text = "123", .radix = 37, .value = 0, .taken = 0, .errno = libc.EINVAL },
    };
    for (cases) |case| {
        errdefer std.debug.print("strtol(\"{s}\", {d})\n", .{ case.text, case.radix });
        var end: ?[*:0]u8 = null;
        lb.libc_errno().* = 0;
        try testing.expectEqual(case.value, lb.strtol(case.text, &end, case.radix));
        try testing.expectEqual(@intFromPtr(case.text) + case.taken, @intFromPtr(end));
        try testing.expectEqual(case.errno, lb.libc_errno().*);
        // And the same with nobody asking where it stopped.
        try testing.expectEqual(case.value, lb.strtol(case.text, null, case.radix));
    }
    // errno is left alone by a number that is read.
    lb.libc_errno().* = libc.EIO;
    try testing.expectEqual(@as(c_long, 5), lb.strtol("5", null, 10));
    try testing.expectEqual(libc.EIO, lb.libc_errno().*);
    try rig.deinit();
}

test "libc: strtoul reads an unsigned number, negates one with a minus, and knows its one limit" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const cases = [_]Case(c_ulong){
        .{ .text = "123", .value = 123, .taken = 3 },
        .{ .text = "  +42 ", .value = 42, .taken = 5 },
        .{ .text = "0xff", .radix = 0, .value = 255, .taken = 4 },
        .{ .text = "0777", .radix = 0, .value = 511, .taken = 4 },
        .{ .text = "0x", .radix = 0, .value = 0, .taken = 1 },
        .{ .text = "zz", .radix = 36, .value = 1295, .taken = 2 },
        .{ .text = "18446744073709551615", .value = ulong_max, .taken = 20 },
        .{ .text = "18446744073709551616", .value = ulong_max, .taken = 20, .errno = libc.ERANGE },
        .{ .text = "0xffffffffffffffff", .radix = 16, .value = ulong_max, .taken = 18 },
        .{ .text = "0x10000000000000000", .radix = 16, .value = ulong_max, .taken = 19, .errno = libc.ERANGE },
        .{ .text = "9223372036854775808", .value = 1 << 63, .taken = 19 },
        // A minus negates what the digits come to, as an unsigned number.
        .{ .text = "-1", .value = ulong_max, .taken = 2 },
        .{ .text = "-0", .value = 0, .taken = 2 },
        .{ .text = "-0x10", .radix = 16, .value = ulong_max - 15, .taken = 5 },
        .{ .text = "-18446744073709551615", .value = 1, .taken = 21 },
        .{ .text = "-18446744073709551616", .value = ulong_max, .taken = 21, .errno = libc.ERANGE },
        .{ .text = "", .value = 0, .taken = 0 },
        .{ .text = " - 1", .value = 0, .taken = 0 },
        .{ .text = "x", .value = 0, .taken = 0 },
        .{ .text = "1", .radix = 1, .value = 0, .taken = 0, .errno = libc.EINVAL },
        .{ .text = "1", .radix = 99, .value = 0, .taken = 0, .errno = libc.EINVAL },
        .{ .text = "1", .radix = -10, .value = 0, .taken = 0, .errno = libc.EINVAL },
    };
    for (cases) |case| {
        errdefer std.debug.print("strtoul(\"{s}\", {d})\n", .{ case.text, case.radix });
        var end: ?[*:0]u8 = null;
        lb.libc_errno().* = 0;
        try testing.expectEqual(case.value, lb.strtoul(case.text, &end, case.radix));
        try testing.expectEqual(@intFromPtr(case.text) + case.taken, @intFromPtr(end));
        try testing.expectEqual(case.errno, lb.libc_errno().*);
        try testing.expectEqual(case.value, lb.strtoul(case.text, null, case.radix));
    }
    try rig.deinit();
}

/// A double by its bits: what a number has to come out as, to the last
/// one.
const Bits = struct { text: [*:0]const u8, bits: u64, taken: usize, errno: c_int = 0 };

const infinity: u64 = 0x7FF0_0000_0000_0000;
const minus: u64 = 0x8000_0000_0000_0000;
const one: u64 = 0x3FF0_0000_0000_0000;
const highest: u64 = 0x7FEF_FFFF_FFFF_FFFF;
const smallest_normal: u64 = 0x0010_0000_0000_0000;

fn bitsOf(comptime value: f64) u64 {
    return @bitCast(value);
}

test "libc: strtod reads decimal numbers to the nearest double and stops where C says" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const cases = [_]Bits{
        .{ .text = "0", .bits = 0, .taken = 1 },
        .{ .text = "-0", .bits = minus, .taken = 2 },
        .{ .text = "-0.0e5", .bits = minus, .taken = 6 },
        .{ .text = "1", .bits = one, .taken = 1 },
        .{ .text = "  \t\n+3.25abc", .bits = bitsOf(3.25), .taken = 9 },
        .{ .text = "-2.5", .bits = bitsOf(-2.5), .taken = 4 },
        .{ .text = ".5", .bits = bitsOf(0.5), .taken = 2 },
        .{ .text = "5.", .bits = bitsOf(5.0), .taken = 2 },
        .{ .text = "5.e1", .bits = bitsOf(50.0), .taken = 4 },
        .{ .text = "1e3", .bits = bitsOf(1000.0), .taken = 3 },
        .{ .text = "1E+3", .bits = bitsOf(1000.0), .taken = 4 },
        .{ .text = "125e-3", .bits = bitsOf(0.125), .taken = 6 },
        .{ .text = "000012.5000", .bits = bitsOf(12.5), .taken = 11 },
        .{ .text = "1e0005", .bits = bitsOf(100000.0), .taken = 6 },
        // An exponent with no digits is not the number's.
        .{ .text = "1e", .bits = one, .taken = 1 },
        .{ .text = "1e+", .bits = one, .taken = 1 },
        .{ .text = "1e-x", .bits = one, .taken = 1 },
        .{ .text = "1.5e3x", .bits = bitsOf(1500.0), .taken = 5 },
        .{ .text = "1e5e2", .bits = bitsOf(100000.0), .taken = 3 },
        // One point.
        .{ .text = "1..2", .bits = one, .taken = 2 },
        .{ .text = "1.2.3", .bits = bitsOf(1.2), .taken = 3 },
        .{ .text = "12,5", .bits = bitsOf(12.0), .taken = 2 },
        .{ .text = "1_000", .bits = one, .taken = 1 },
        .{ .text = "0x", .bits = 0, .taken = 1 },
        // No number: nothing is taken.
        .{ .text = "", .bits = 0, .taken = 0 },
        .{ .text = "   ", .bits = 0, .taken = 0 },
        .{ .text = ".", .bits = 0, .taken = 0 },
        .{ .text = "+", .bits = 0, .taken = 0 },
        .{ .text = " -.e1", .bits = 0, .taken = 0 },
        .{ .text = "e5", .bits = 0, .taken = 0 },
        .{ .text = "abc", .bits = 0, .taken = 0 },
        .{ .text = "+-1", .bits = 0, .taken = 0 },
        .{ .text = "- 1", .bits = 0, .taken = 0 },
        // Rounding to the nearest double.
        .{ .text = "0.1", .bits = 0x3FB9_9999_9999_999A, .taken = 3 },
        .{ .text = "0.3", .bits = 0x3FD3_3333_3333_3333, .taken = 3 },
        .{ .text = "1e23", .bits = 0x44B5_2D02_C7E1_4AF6, .taken = 4 },
        .{ .text = "3.141592653589793238462643383279", .bits = 0x4009_21FB_5444_2D18, .taken = 32 },
        .{ .text = "123456789012345678", .bits = 0x437B_69B4_BA63_0F35, .taken = 18 },
        // 2^53 + 1 lies halfway: to the even neighbour, 2^53.
        .{ .text = "9007199254740993", .bits = 0x4340_0000_0000_0000, .taken = 16 },
        // A digit far behind tips it over.
        .{ .text = "9007199254740993.000000000000000000000000000000000001", .bits = 0x4340_0000_0000_0001, .taken = 53 },
        .{ .text = "9007199254740992.999999999999999999999999999999999999", .bits = 0x4340_0000_0000_0000, .taken = 53 },
        // 2^53 + 3 lies halfway too: to the even one above, 2^53 + 4.
        .{ .text = "9007199254740995", .bits = 0x4340_0000_0000_0002, .taken = 16 },
        // 1 + 2^-53, to the last digit: halfway between 1 and the next.
        .{ .text = "1.00000000000000011102230246251565404236316680908203125", .bits = one, .taken = 55 },
        .{ .text = "1.00000000000000011102230246251565404236316680908203126", .bits = one + 1, .taken = 55 },
        .{ .text = "1.00000000000000011102230246251565404236316680908203124", .bits = one, .taken = 55 },
        // 1 + 3 * 2^-53: halfway again, to the even one above.
        .{ .text = "1.00000000000000033306690738754696212708950042724609375", .bits = one + 2, .taken = 55 },
        // The ends of the range.
        .{ .text = "1.7976931348623157e308", .bits = highest, .taken = 22 },
        .{ .text = "1.7976931348623158e308", .bits = highest, .taken = 22 },
        .{ .text = "1.7976931348623159e308", .bits = infinity, .taken = 22, .errno = libc.ERANGE },
        .{ .text = "1e309", .bits = infinity, .taken = 5, .errno = libc.ERANGE },
        .{ .text = "-1e309", .bits = minus | infinity, .taken = 6, .errno = libc.ERANGE },
        .{ .text = "1e99999999999999999999", .bits = infinity, .taken = 22, .errno = libc.ERANGE },
        .{ .text = "2.2250738585072014e-308", .bits = smallest_normal, .taken = 23 },
        // The largest subnormal number, and the text that once hung PHP.
        .{ .text = "2.2250738585072011e-308", .bits = smallest_normal - 1, .taken = 23 },
        .{ .text = "2.2250738585072012e-308", .bits = smallest_normal, .taken = 23 },
        .{ .text = "5e-324", .bits = 1, .taken = 6 },
        .{ .text = "4.9406564584124654e-324", .bits = 1, .taken = 23 },
        .{ .text = "3e-324", .bits = 1, .taken = 6 },
        // Half the smallest number lies at 2.4703282292062327208...e-324.
        .{ .text = "2.4703282292062328e-324", .bits = 1, .taken = 23 },
        .{ .text = "2.4703282292062327e-324", .bits = 0, .taken = 23, .errno = libc.ERANGE },
        .{ .text = "1e-400", .bits = 0, .taken = 6, .errno = libc.ERANGE },
        .{ .text = "-1e-400", .bits = minus, .taken = 7, .errno = libc.ERANGE },
        .{ .text = "0.000001e-99999999999999999999", .bits = 0, .taken = 30, .errno = libc.ERANGE },
        // A zero is a zero whatever its exponent.
        .{ .text = "0e99999999999", .bits = 0, .taken = 13 },
        .{ .text = "0.000e-99999999999", .bits = 0, .taken = 18 },
    };
    for (cases) |case| {
        errdefer std.debug.print("strtod(\"{s}\")\n", .{case.text});
        var end: ?[*:0]u8 = null;
        lb.libc_errno().* = 0;
        try testing.expectEqual(case.bits, @as(u64, @bitCast(lb.strtod(case.text, &end))));
        try testing.expectEqual(@intFromPtr(case.text) + case.taken, @intFromPtr(end));
        try testing.expectEqual(case.errno, lb.libc_errno().*);
        try testing.expectEqual(case.bits, @as(u64, @bitCast(lb.strtod(case.text, null))));
    }

    // A number of a thousand digits is read to its end: 1 and 999
    // zeros and a point, and then 1e-999 of it.
    var many: [1100:0]u8 = undefined;
    many[0] = '1';
    @memset(many[1..1000], '0');
    @memcpy(many[1000..1006], "e-999\x00");
    var end: ?[*:0]u8 = null;
    lb.libc_errno().* = 0;
    try testing.expectEqual(@as(f64, 1.0), lb.strtod(&many, &end));
    try testing.expectEqual(@intFromPtr(&many) + 1005, @intFromPtr(end));
    try testing.expectEqual(@as(c_int, 0), lb.libc_errno().*);
    // errno is left alone by a number that is read.
    lb.libc_errno().* = libc.EIO;
    try testing.expectEqual(@as(f64, 2.5), lb.strtod("2.5", null));
    try testing.expectEqual(libc.EIO, lb.libc_errno().*);
    try rig.deinit();
}

test "libc: strtod reads hexadecimal numbers bit for bit, rounded once" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const cases = [_]Bits{
        .{ .text = "0x1p0", .bits = one, .taken = 5 },
        .{ .text = "0x1", .bits = one, .taken = 3 },
        .{ .text = "0X1.8P1", .bits = bitsOf(3.0), .taken = 7 },
        .{ .text = "0x.8", .bits = bitsOf(0.5), .taken = 4 },
        .{ .text = "0x8.", .bits = bitsOf(8.0), .taken = 4 },
        .{ .text = "0x10", .bits = bitsOf(16.0), .taken = 4 },
        .{ .text = "-0x1p-1", .bits = bitsOf(-0.5), .taken = 7 },
        .{ .text = " +0xA.8p+2z", .bits = bitsOf(42.0), .taken = 10 },
        .{ .text = "0xabcdef", .bits = bitsOf(11259375.0), .taken = 8 },
        .{ .text = "0XABCDEF.0", .bits = bitsOf(11259375.0), .taken = 10 },
        .{ .text = "0x0p0", .bits = 0, .taken = 5 },
        .{ .text = "-0x0.0p5", .bits = minus, .taken = 8 },
        .{ .text = "0x0p99999999999", .bits = 0, .taken = 15 },
        .{ .text = "0x1.999999999999ap-4", .bits = 0x3FB9_9999_9999_999A, .taken = 20 },
        // What is begun and not finished is not the number's.
        .{ .text = "0x", .bits = 0, .taken = 1 },
        .{ .text = "0xp1", .bits = 0, .taken = 1 },
        .{ .text = "0x.p1", .bits = 0, .taken = 1 },
        .{ .text = "0xg", .bits = 0, .taken = 1 },
        .{ .text = "0x1p", .bits = one, .taken = 3 },
        .{ .text = "0x1.p+", .bits = one, .taken = 4 },
        .{ .text = "0x1p-x", .bits = one, .taken = 3 },
        .{ .text = "0x1.8.8", .bits = bitsOf(1.5), .taken = 5 },
        // The exponent is decimal digits: the `f` is not its.
        .{ .text = "0x1p1f", .bits = bitsOf(2.0), .taken = 5 },
        // Zeros in front and behind the point move the number, digit by digit.
        .{ .text = "0x0.0000000000000000000000001p100", .bits = one, .taken = 33 },
        .{ .text = "0x100000000000000000000", .bits = bitsOf(0x1p80), .taken = 23 },
        .{ .text = "0x000000000000000000000001.000000000000000000000", .bits = one, .taken = 48 },
        .{ .text = "0x123456789abcdef0123456789abcdefp-120", .bits = 0x3FF2_3456_789A_BCDF, .taken = 38 },
        // Halfway between two doubles: to the even one.
        .{ .text = "0x1.00000000000008p0", .bits = one, .taken = 20 },
        .{ .text = "0x1.00000000000018p0", .bits = one + 2, .taken = 20 },
        .{ .text = "0x1.00000000000008000000000000000000p0", .bits = one, .taken = 38 },
        .{ .text = "0x1.00000000000018000000000000000000p0", .bits = one + 2, .taken = 38 },
        // A bit far behind tips it over; one short of half does not.
        .{ .text = "0x1.00000000000008000000000000000001p0", .bits = one + 1, .taken = 38 },
        .{ .text = "0x1.00000000000007ffffffffffffffffffp0", .bits = one, .taken = 38 },
        .{ .text = "0x1.00000000000017ffffffffffffffffffp0", .bits = one + 1, .taken = 38 },
        // The top of the range.
        .{ .text = "0x1.fffffffffffffp1023", .bits = highest, .taken = 22 },
        .{ .text = "0x1.fffffffffffff7p1023", .bits = highest, .taken = 23 },
        .{ .text = "0x1.fffffffffffff8p1023", .bits = infinity, .taken = 23, .errno = libc.ERANGE },
        .{ .text = "0x1p1024", .bits = infinity, .taken = 8, .errno = libc.ERANGE },
        .{ .text = "-0x1p1024", .bits = minus | infinity, .taken = 9, .errno = libc.ERANGE },
        .{ .text = "0x1p99999999999999999999", .bits = infinity, .taken = 24, .errno = libc.ERANGE },
        .{ .text = "0x.0000000000000001p1088", .bits = infinity, .taken = 24, .errno = libc.ERANGE },
        .{ .text = "0x.0000000000000001p1087", .bits = 0x7FE0_0000_0000_0000, .taken = 24 },
        // The bottom: subnormal numbers keep fewer bits, and round there.
        .{ .text = "0x1p-1022", .bits = smallest_normal, .taken = 9 },
        .{ .text = "0x0.fffffffffffffp-1022", .bits = smallest_normal - 1, .taken = 23 },
        .{ .text = "0x0.fffffffffffff8p-1022", .bits = smallest_normal, .taken = 24 },
        .{ .text = "0x0.fffffffffffff4p-1022", .bits = smallest_normal - 1, .taken = 24 },
        .{ .text = "0x1p-1074", .bits = 1, .taken = 9 },
        .{ .text = "0x1.8p-1074", .bits = 2, .taken = 11 },
        .{ .text = "0x1.4p-1074", .bits = 1, .taken = 11 },
        .{ .text = "0x2.8p-1074", .bits = 2, .taken = 11 },
        .{ .text = "0x2.8000001p-1074", .bits = 3, .taken = 17 },
        // Half the smallest number goes to zero, the even one; a bit
        // more than half to the smallest.
        .{ .text = "0x1p-1075", .bits = 0, .taken = 9, .errno = libc.ERANGE },
        .{ .text = "0x1.0000000000000000000001p-1075", .bits = 1, .taken = 32 },
        .{ .text = "0x1.fffffffffffffp-1076", .bits = 0, .taken = 23, .errno = libc.ERANGE },
        .{ .text = "0x1p-1076", .bits = 0, .taken = 9, .errno = libc.ERANGE },
        .{ .text = "-0x1p-5000", .bits = minus, .taken = 10, .errno = libc.ERANGE },
        .{ .text = "0x1p-99999999999999999999", .bits = 0, .taken = 25, .errno = libc.ERANGE },
    };
    for (cases) |case| {
        errdefer std.debug.print("strtod(\"{s}\")\n", .{case.text});
        var end: ?[*:0]u8 = null;
        lb.libc_errno().* = 0;
        try testing.expectEqual(case.bits, @as(u64, @bitCast(lb.strtod(case.text, &end))));
        try testing.expectEqual(@intFromPtr(case.text) + case.taken, @intFromPtr(end));
        try testing.expectEqual(case.errno, lb.libc_errno().*);
    }
    try rig.deinit();
}

test "libc: strtod reads inf, infinity and nan in any case" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const Named = struct { text: [*:0]const u8, taken: usize, negative: bool = false };
    const infinities = [_]Named{
        .{ .text = "inf", .taken = 3 },
        .{ .text = "INF", .taken = 3 },
        .{ .text = "  +Inf ", .taken = 6 },
        .{ .text = "-inf", .taken = 4, .negative = true },
        .{ .text = "infinity", .taken = 8 },
        .{ .text = "-iNfInItY!", .taken = 9, .negative = true },
        .{ .text = "INFINITYX", .taken = 8 },
        // Begun and not finished: the `inf` alone.
        .{ .text = "infinit", .taken = 3 },
        .{ .text = "infx", .taken = 3 },
        .{ .text = "inf(1)", .taken = 3 },
    };
    for (infinities) |case| {
        errdefer std.debug.print("strtod(\"{s}\")\n", .{case.text});
        var end: ?[*:0]u8 = null;
        lb.libc_errno().* = 0;
        const value = lb.strtod(case.text, &end);
        try testing.expect(std.math.isInf(value));
        try testing.expectEqual(case.negative, value < 0);
        try testing.expectEqual(@intFromPtr(case.text) + case.taken, @intFromPtr(end));
        // Infinity written out is no error.
        try testing.expectEqual(@as(c_int, 0), lb.libc_errno().*);
    }
    const nans = [_]Named{
        .{ .text = "nan", .taken = 3 },
        .{ .text = "NaN", .taken = 3 },
        .{ .text = " -NAN", .taken = 5, .negative = true },
        .{ .text = "+nan", .taken = 4 },
        .{ .text = "nan()", .taken = 5 },
        .{ .text = "NAN(abc_123XYZ)", .taken = 15 },
        .{ .text = "-nan(0x7ff)+1", .taken = 11, .negative = true },
        // Brackets that hold something else, or never close: the `nan` alone.
        .{ .text = "nan(", .taken = 3 },
        .{ .text = "nan(abc", .taken = 3 },
        .{ .text = "nan(a-b)", .taken = 3 },
        .{ .text = "nan(a b)", .taken = 3 },
        .{ .text = "nanx", .taken = 3 },
    };
    for (nans) |case| {
        errdefer std.debug.print("strtod(\"{s}\")\n", .{case.text});
        var end: ?[*:0]u8 = null;
        lb.libc_errno().* = 0;
        const value = lb.strtod(case.text, &end);
        try testing.expect(std.math.isNan(value));
        try testing.expectEqual(case.negative, std.math.signbit(value));
        try testing.expectEqual(@intFromPtr(case.text) + case.taken, @intFromPtr(end));
        try testing.expectEqual(@as(c_int, 0), lb.libc_errno().*);
    }
    // Words that only begin like these are no numbers.
    for ([_][*:0]const u8{ "in", "i", "na", "n", "-in", "nfinity", " +na(1)", "INity" }) |text| {
        errdefer std.debug.print("strtod(\"{s}\")\n", .{text});
        var end: ?[*:0]u8 = null;
        try testing.expectEqual(@as(u64, 0), @as(u64, @bitCast(lb.strtod(text, &end))));
        try testing.expectEqual(@intFromPtr(text), @intFromPtr(end));
    }
    try rig.deinit();
}

/// Items of `size` bytes, ordered as their bytes are.
fn Item(comptime size: usize) type {
    return struct {
        const Bytes = [size]u8;

        fn compare(a: *const anyopaque, b: *const anyopaque) callconv(.c) c_int {
            const first: *const Bytes = @ptrCast(a);
            const second: *const Bytes = @ptrCast(b);
            return switch (std.mem.order(u8, first, second)) {
                .lt => -1,
                .eq => 0,
                .gt => 1,
            };
        }

        fn lessThan(_: void, a: Bytes, b: Bytes) bool {
            return std.mem.order(u8, &a, &b) == .lt;
        }
    };
}

/// How many times `compareNumbers` was called.
var comparisons: usize = 0;

fn compareNumbers(a: *const anyopaque, b: *const anyopaque) callconv(.c) c_int {
    comparisons += 1;
    const first: *const i32 = @ptrCast(@alignCast(a));
    const second: *const i32 = @ptrCast(@alignCast(b));
    return if (first.* < second.*) -1 else if (first.* > second.*) 1 else 0;
}

test "libc: qsort sorts items of any size as std.mem.sort does" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var random: std.Random.DefaultPrng = .init(0x50f7);
    const r = random.random();

    inline for ([_]usize{ 1, 2, 3, 4, 7, 8, 13, 16, 63, 64, 65, 100, 200 }) |size| {
        const Sized = Item(size);
        for ([_]usize{ 0, 1, 2, 3, 4, 5, 16, 17, 100, 257 }) |count| {
            var items: [257]Sized.Bytes = undefined;
            var expected: [257]Sized.Bytes = undefined;
            for (items[0..count]) |*item| {
                r.bytes(item);
                // Few different first bytes: many items begin alike,
                // and of one byte many are equal.
                item[0] %= 16;
            }
            @memcpy(expected[0..count], items[0..count]);
            std.mem.sort(Sized.Bytes, expected[0..count], {}, Sized.lessThan);
            lb.qsort(&items, count, size, &Sized.compare);
            try testing.expectEqualSlices(u8, std.mem.sliceAsBytes(expected[0..count]), std.mem.sliceAsBytes(items[0..count]));
        }
    }

    // Numbers: in order already, in the reverse order, all the same,
    // and at random; and never more comparisons than a heapsort makes.
    var numbers: [1000]i32 = undefined;
    var sorted: [1000]i32 = undefined;
    for (0..4) |shape| {
        for (&numbers, 0..) |*number, i| number.* = switch (shape) {
            0 => @intCast(i),
            1 => 1000 - @as(i32, @intCast(i)),
            2 => 7,
            else => r.intRangeAtMost(i32, -500, 500),
        };
        sorted = numbers;
        std.mem.sort(i32, &sorted, {}, std.sort.asc(i32));
        comparisons = 0;
        lb.qsort(&numbers, numbers.len, @sizeOf(i32), &compareNumbers);
        try testing.expectEqualSlices(i32, &sorted, &numbers);
        try testing.expect(comparisons <= 2 * 1000 * 10 + 2 * 1000);
    }

    // Nothing to sort: the order is not asked for, and nothing moves.
    comparisons = 0;
    var pair = [2]i32{ 2, 1 };
    lb.qsort(&pair, 1, @sizeOf(i32), &compareNumbers);
    lb.qsort(&pair, 0, @sizeOf(i32), &compareNumbers);
    lb.qsort(null, 0, @sizeOf(i32), &compareNumbers);
    lb.qsort(&pair, 2, 0, &compareNumbers);
    try testing.expectEqual(@as(usize, 0), comparisons);
    try testing.expectEqualSlices(i32, &.{ 2, 1 }, &pair);
    // A part of an array: what stands beside it stays.
    var guarded = [_]i32{ 9, 3, 1, 2, -9 };
    lb.qsort(&guarded[1], 3, @sizeOf(i32), &compareNumbers);
    try testing.expectEqualSlices(i32, &.{ 9, 1, 2, 3, -9 }, &guarded);
    try rig.deinit();
}

/// An order that contradicts itself: whatever is asked, the first
/// stands before the second.
fn compareBadly(_: *const anyopaque, _: *const anyopaque) callconv(.c) c_int {
    return -1;
}

test "libc: qsort keeps every item, also with an order that contradicts itself" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var numbers: [100]u8 = undefined;
    for (&numbers, 0..) |*number, i| number.* = @intCast(i);
    lb.qsort(&numbers, numbers.len, 1, &compareBadly);
    var seen: [100]bool = @splat(false);
    for (numbers) |number| {
        try testing.expect(!seen[number]);
        seen[number] = true;
    }
    try rig.deinit();
}

test "libc: bsearch finds an item of a sorted array, or says there is none" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // The even numbers from 0 to 198.
    var numbers: [100]i32 = undefined;
    for (&numbers, 0..) |*number, i| number.* = @intCast(2 * i);
    for ([_]usize{ 100, 99, 64, 3, 2, 1 }) |count| {
        var wanted: i32 = -3;
        while (wanted <= 202) : (wanted += 1) {
            const found = lb.bsearch(&wanted, &numbers, count, @sizeOf(i32), &compareNumbers);
            const index: usize = @intCast(@max(wanted, 0) >> 1);
            if (wanted >= 0 and @mod(wanted, 2) == 0 and index < count) {
                try testing.expectEqual(@intFromPtr(&numbers[index]), @intFromPtr(found));
            } else {
                try testing.expect(found == null);
            }
        }
    }
    var wanted: i32 = 4;
    try testing.expect(lb.bsearch(&wanted, &numbers, 0, @sizeOf(i32), &compareNumbers) == null);
    try testing.expect(lb.bsearch(&wanted, null, 0, @sizeOf(i32), &compareNumbers) == null);
    // No more questions than halving needs.
    comparisons = 0;
    _ = lb.bsearch(&wanted, &numbers, 100, @sizeOf(i32), &compareNumbers);
    try testing.expect(comparisons <= 7);
    // Of several equal items, one of them.
    const same = [_]i32{ 1, 5, 5, 5, 5, 9 };
    wanted = 5;
    const found: *const i32 = @ptrCast(@alignCast(lb.bsearch(&wanted, &same, same.len, @sizeOf(i32), &compareNumbers).?));
    try testing.expectEqual(@as(i32, 5), found.*);
    try testing.expect(@intFromPtr(found) >= @intFromPtr(&same[1]) and @intFromPtr(found) <= @intFromPtr(&same[4]));

    // Items of an odd size, and a key that is no item: a name looked
    // up in a table of names and numbers.
    const Entry = extern struct {
        name: [5]u8,
        number: u8,

        fn compare(key: *const anyopaque, item: *const anyopaque) callconv(.c) c_int {
            const name: [*:0]const u8 = @ptrCast(key);
            const entry: *const @This() = @ptrCast(item);
            return switch (std.mem.order(u8, std.mem.span(name), std.mem.sliceTo(&entry.name, 0))) {
                .lt => -1,
                .eq => 0,
                .gt => 1,
            };
        }
    };
    const table = [_]Entry{
        .{ .name = "five\x00".*, .number = 5 },
        .{ .name = "four\x00".*, .number = 4 },
        .{ .name = "one\x00\x00".*, .number = 1 },
        .{ .name = "three".*, .number = 3 },
        .{ .name = "two\x00\x00".*, .number = 2 },
    };
    for ([_][*:0]const u8{ "one", "two", "three", "four", "five" }, 1..) |name, number| {
        const entry: *const Entry = @ptrCast(lb.bsearch(name, &table, table.len, @sizeOf(Entry), &Entry.compare).?);
        try testing.expectEqual(@as(u8, @intCast(number)), entry.number);
    }
    try testing.expect(lb.bsearch("six", &table, table.len, @sizeOf(Entry), &Entry.compare) == null);
    try testing.expect(lb.bsearch("", &table, table.len, @sizeOf(Entry), &Entry.compare) == null);
    try rig.deinit();
}

test "libc: rand's numbers follow from the seed, each opener's from its own" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;

    // Never seeded: the sequence of srand(1).
    var unseeded: [16]c_int = undefined;
    for (&unseeded) |*number| number.* = lb.rand();
    lb.srand(1);
    for (unseeded) |number| try testing.expectEqual(number, lb.rand());
    lb.srand(1);
    try testing.expectEqual(unseeded[0], lb.rand());

    // SplitMix64's numbers for the seed 1234567, as its authors' code
    // gives them: the top 31 bits of each are handed out.
    const reference = [_]u64{
        6457827717110365317,
        3203168211198807973,
        9817491932198370423,
        4593380528125082431,
        16408922859458223821,
    };
    lb.srand(1234567);
    for (reference) |number| try testing.expectEqual(@as(c_int, @intCast(number >> 33)), lb.rand());

    // Other seeds, other numbers; 0 is a seed as any other.
    var sequences: [4][8]c_int = undefined;
    for (&sequences, [_]c_uint{ 0, 1, 2, 0xFFFF_FFFF }) |*sequence, seed| {
        lb.srand(seed);
        for (sequence) |*number| number.* = lb.rand();
    }
    for (sequences, 0..) |a, i| {
        for (sequences[i + 1 ..]) |b| try testing.expect(!std.mem.eql(c_int, &a, &b));
        try testing.expect(!std.mem.allEqual(c_int, &a, a[0]));
    }

    // From 0 to RAND_MAX, the upper half as often as the lower, and
    // every bit set about half the time.
    lb.srand(42);
    var set: [31]usize = @splat(0);
    var highest_seen: c_int = 0;
    for (0..20_000) |_| {
        const number = lb.rand();
        try testing.expect(number >= 0 and number <= libc.RAND_MAX);
        highest_seen = @max(highest_seen, number);
        for (&set, 0..) |*times, bit| times.* += @intCast((number >> @intCast(bit)) & 1);
    }
    try testing.expect(highest_seen > libc.RAND_MAX / 2);
    for (set) |times| try testing.expect(times > 9_500 and times < 10_500);

    // Another opener has a sequence of its own, at its start.
    const other = try rig.open();
    try testing.expectEqual(unseeded[0], other.rand());
    lb.srand(7);
    const mine = lb.rand();
    try testing.expectEqual(unseeded[1], other.rand());
    lb.srand(7);
    try testing.expectEqual(mine, lb.rand());
    @import("host_rom").exec.SysBase.iface().CloseLibrary(other.lib());
    try rig.deinit();
}

/// A local variable of the test's process set, or taken away with null.
fn setLocal(rig: *Rig, name: [*:0]const u8, value: ?[]const u8) !void {
    if (value) |text| {
        try testing.expect(rig.dl.SetVar(name, text.ptr, @intCast(text.len), dos.LV_VAR | dos.GVF_LOCAL_ONLY));
    } else {
        try testing.expect(rig.dl.DeleteVar(name, dos.LV_VAR | dos.GVF_LOCAL_ONLY));
    }
}

test "libc: getenv answers a local variable's value and keeps one copy for each name" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;

    lb.libc_errno().* = 0;
    try testing.expect(lb.getenv("nothing") == null);
    try testing.expect(lb.getenv("") == null);
    try testing.expectEqual(@as(c_int, 0), lb.libc_errno().*);

    try setLocal(&rig, "editor", "ed");
    try setLocal(&rig, "home", "WORK:home");
    const editor = lb.getenv("editor") orelse return error.NoVariable;
    const home = lb.getenv("home") orelse return error.NoVariable;
    try testing.expectEqualStrings("ed", std.mem.span(editor));
    try testing.expectEqualStrings("WORK:home", std.mem.span(home));
    // Asked again: the same text at the same place, and the other
    // name's is left alone.
    try testing.expectEqual(home, lb.getenv("home").?);
    try testing.expectEqual(editor, lb.getenv("editor").?);
    try testing.expectEqualStrings("WORK:home", std.mem.span(home));

    // A value that fits where the last one was is written there.
    try setLocal(&rig, "home", "WORK:");
    try testing.expectEqual(home, lb.getenv("home").?);
    try testing.expectEqualStrings("WORK:", std.mem.span(home));
    try setLocal(&rig, "home", "");
    try testing.expectEqual(home, lb.getenv("home").?);
    try testing.expectEqual(@as(u8, 0), home[0]);
    // One that has outgrown it is answered whole from another place,
    // and the text handed out before is a string still.
    try setLocal(&rig, "home", "WORK:a/much/longer/path/than/before");
    const grown = lb.getenv("home") orelse return error.NoVariable;
    try testing.expectEqualStrings("WORK:a/much/longer/path/than/before", std.mem.span(grown));
    try testing.expect(grown != home);
    try testing.expectEqual(@as(u8, 0), home[0]);
    // The new place is the name's from now on.
    try setLocal(&rig, "home", "WORK:another/path");
    try testing.expectEqual(grown, lb.getenv("home").?);
    try testing.expectEqualStrings("WORK:another/path", std.mem.span(grown));
    try testing.expectEqual(@as(u8, 0), home[0]);
    try testing.expectEqualStrings("ed", std.mem.span(lb.getenv("editor").?));
    // Text ends at its first newline.
    try setLocal(&rig, "lines", "first\nsecond");
    try testing.expectEqualStrings("first", std.mem.span(lb.getenv("lines").?));

    // A variable that has gone answers null, and comes back when it
    // is set again.
    try setLocal(&rig, "editor", null);
    try testing.expect(lb.getenv("editor") == null);
    try setLocal(&rig, "editor", "vi");
    try testing.expectEqualStrings("vi", std.mem.span(lb.getenv("editor").?));

    // Values around the size of the first buffer, and far beyond it.
    var value: [3000]u8 = undefined;
    for (&value, 0..) |*byte, i| byte.* = 'a' + @as(u8, @intCast(i % 26));
    for ([_]usize{ 250, 251, 252, 253, 254, 255, 256, 257, 300, 511, 512, 1000, 3000, 10 }) |length| {
        try setLocal(&rig, "long", value[0..length]);
        const got = lb.getenv("long") orelse return error.NoVariable;
        try testing.expectEqualSlices(u8, value[0..length], std.mem.span(got));
    }
    // A character of several bytes where a buffer ends is not cut.
    @memset(value[0..253], 'x');
    @memcpy(value[253..257], "\xf0\x9f\x98\x80");
    try setLocal(&rig, "long", value[0..257]);
    try testing.expectEqualSlices(u8, value[0..257], std.mem.span(lb.getenv("long").?));

    // Asking for the same names for ever takes no more memory: the
    // test machine has 128 KiB, and this would come to megabytes.
    for (&value, 0..) |*byte, i| byte.* = 'A' + @as(u8, @intCast(i % 26));
    for (0..4000) |round| {
        const length = 1 + (round * 37) % 600;
        try setLocal(&rig, "loop", value[0..length]);
        const got = lb.getenv("loop") orelse return error.NoMemory;
        try testing.expectEqual(length, std.mem.len(got));
        try testing.expect(lb.getenv("editor") != null);
    }
    try testing.expectEqual(@as(c_int, 0), lb.libc_errno().*);

    inline for (.{ "editor", "home", "lines", "long", "loop" }) |name| try setLocal(&rig, name, null);
    try rig.deinit();
}

test "libc: getenv looks in ENV: when the process has no such variable" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try testing.expect(rig.dl.AssignLate("ENV", "WORK:ENV"));
    try testing.expect(rig.dl.SetVar("global", "of ENV:\nand more", -1, dos.GVF_GLOBAL_ONLY));

    // Another opener reads the same variables and keeps copies of its
    // own, which go with its base. (One heap at a time: the test
    // machine has no room for two.)
    const other = try rig.open();
    try testing.expectEqualStrings("of ENV:", std.mem.span(other.getenv("global").?));
    @import("host_rom").exec.SysBase.iface().CloseLibrary(other.lib());

    try testing.expectEqualStrings("of ENV:", std.mem.span(lb.getenv("global").?));
    try testing.expect(lb.getenv("other") == null);

    // The process's own comes first, and ENV:'s again once it is gone.
    try setLocal(&rig, "global", "local");
    try testing.expectEqualStrings("local", std.mem.span(lb.getenv("global").?));
    try setLocal(&rig, "global", null);
    try testing.expectEqualStrings("of ENV:", std.mem.span(lb.getenv("global").?));

    // A file longer than the first buffer.
    var value: [700]u8 = undefined;
    for (&value, 0..) |*byte, i| byte.* = '0' + @as(u8, @intCast(i % 10));
    try testing.expect(rig.dl.SetVar("large", &value, value.len, dos.GVF_GLOBAL_ONLY));
    try testing.expectEqualSlices(u8, &value, std.mem.span(lb.getenv("large").?));

    try testing.expect(rig.dl.DeleteVar("global", dos.GVF_GLOBAL_ONLY));
    try testing.expect(rig.dl.DeleteVar("large", dos.GVF_GLOBAL_ONLY));
    try testing.expect(lb.getenv("global") == null);
    try testing.expect(rig.dl.AssignLock("ENV", null)); // its lock goes before the disk
    try rig.deinit();
}

test "libc: abs and labs drop the sign, div and ldiv cut towards zero, and none traps" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try testing.expectEqual(@as(c_int, 7), lb.abs(7));
    try testing.expectEqual(@as(c_int, 7), lb.abs(-7));
    try testing.expectEqual(@as(c_int, 0), lb.abs(0));
    try testing.expectEqual(@as(c_int, std.math.maxInt(c_int)), lb.abs(-std.math.maxInt(c_int)));
    try testing.expectEqual(@as(c_int, std.math.minInt(c_int)), lb.abs(std.math.minInt(c_int)));
    try testing.expectEqual(@as(c_long, 5_000_000_000), lb.labs(-5_000_000_000));
    try testing.expectEqual(@as(c_long, 5_000_000_000), lb.labs(5_000_000_000));
    try testing.expectEqual(@as(c_long, std.math.minInt(c_long)), lb.labs(std.math.minInt(c_long)));

    const Division = struct { n: c_int, d: c_int, quot: c_int, rem: c_int };
    for ([_]Division{
        .{ .n = 7, .d = 2, .quot = 3, .rem = 1 },
        .{ .n = -7, .d = 2, .quot = -3, .rem = -1 },
        .{ .n = 7, .d = -2, .quot = -3, .rem = 1 },
        .{ .n = -7, .d = -2, .quot = 3, .rem = -1 },
        .{ .n = 0, .d = 5, .quot = 0, .rem = 0 },
        .{ .n = 6, .d = 3, .quot = 2, .rem = 0 },
        .{ .n = 5, .d = -1, .quot = -5, .rem = 0 },
        // What C leaves undefined answers here.
        .{ .n = 9, .d = 0, .quot = 0, .rem = 9 },
        .{ .n = std.math.minInt(c_int), .d = -1, .quot = std.math.minInt(c_int), .rem = 0 },
    }) |case| {
        const answer = lb.div(case.n, case.d);
        try testing.expectEqual(case.quot, answer.quot);
        try testing.expectEqual(case.rem, answer.rem);
        const long = lb.ldiv(case.n, case.d);
        // A long holds what an int's lowest number is without its sign.
        const wide: c_long = if (case.n == std.math.minInt(c_int) and case.d == -1) -@as(c_long, case.n) else case.quot;
        try testing.expectEqual(wide, long.quot);
        try testing.expectEqual(@as(c_long, case.rem), long.rem);
    }
    const big = lb.ldiv(-10_000_000_000_007, 1_000_000);
    try testing.expectEqual(@as(c_long, -10_000_000), big.quot);
    try testing.expectEqual(@as(c_long, -7), big.rem);
    const lowest = lb.ldiv(std.math.minInt(c_long), -1);
    try testing.expectEqual(@as(c_long, std.math.minInt(c_long)), lowest.quot);
    try testing.expectEqual(@as(c_long, 0), lowest.rem);
    try rig.deinit();
}

test "libc: atoi, atol and atof read what strtol and strtod read, strtof rounds to a float" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const errno = lb.libc_errno();
    try testing.expectEqual(@as(c_int, 42), lb.atoi("42"));
    try testing.expectEqual(@as(c_int, -17), lb.atoi("  \t-17 apples"));
    try testing.expectEqual(@as(c_int, 0), lb.atoi("apples"));
    try testing.expectEqual(@as(c_int, 0), lb.atoi(""));
    try testing.expectEqual(@as(c_int, 12), lb.atoi("0012"));
    try testing.expectEqual(@as(c_int, 0), lb.atoi("0x1F")); // base 10 alone
    // Past an int: the low 32 bits.
    try testing.expectEqual(@as(c_int, 705032704), lb.atoi("5000000000"));
    try testing.expectEqual(@as(c_long, 5_000_000_000), lb.atol("5000000000"));
    try testing.expectEqual(@as(c_long, -9), lb.atol("-9"));
    errno.* = 0;
    try testing.expectEqual(@as(c_long, std.math.maxInt(c_long)), lb.atol("99999999999999999999"));
    try testing.expectEqual(libc.ERANGE, errno.*);

    try testing.expectEqual(@as(f64, 2.5), lb.atof("2.5"));
    try testing.expectEqual(@as(f64, -1e-3), lb.atof(" -1e-3x"));
    try testing.expectEqual(@as(f64, 0), lb.atof("x"));
    try testing.expectEqual(@as(f64, 0.1), lb.atof("0.1"));

    var end: ?[*:0]u8 = null;
    const text: [*:0]const u8 = "0.1 rest";
    errno.* = 0;
    try testing.expectEqual(@as(f32, 0.1), lb.strtof(text, &end));
    try testing.expectEqual(@intFromPtr(text) + 3, @intFromPtr(end.?));
    try testing.expectEqual(@as(c_int, 0), errno.*);
    try testing.expectEqual(@as(f32, 16777216), lb.strtof("16777216", null));
    try testing.expectEqual(std.math.floatMax(f32), lb.strtof("3.4028234e38", null));
    try testing.expectEqual(@as(c_int, 0), errno.*);
    // A double holds it, a float does not.
    try testing.expectEqual(std.math.inf(f32), lb.strtof("1e39", null));
    try testing.expectEqual(libc.ERANGE, errno.*);
    errno.* = 0;
    try testing.expectEqual(-std.math.inf(f32), lb.strtof("-1e39", null));
    try testing.expectEqual(libc.ERANGE, errno.*);
    errno.* = 0;
    try testing.expectEqual(@as(f32, 0), lb.strtof("1e-60", null));
    try testing.expectEqual(libc.ERANGE, errno.*);
    errno.* = 0;
    // An infinity that was asked for is no error, and neither is 0.
    try testing.expectEqual(std.math.inf(f32), lb.strtof("inf", null));
    try testing.expectEqual(@as(f32, 0), lb.strtof("0.0", null));
    try testing.expect(std.math.isNan(lb.strtof("nan", null)));
    try testing.expectEqual(@as(c_int, 0), errno.*);
    // The smallest float there is.
    try testing.expectEqual(std.math.floatTrueMin(f32), lb.strtof("1.4e-45", null));

    end = null;
    try testing.expectEqual(@as(c_longdouble, 2.5), lb.strtold("2.5e0;", &end));
    try testing.expectEqual(@as(u8, ';'), end.?[0]);
    try testing.expectEqual(@as(c_longdouble, @as(f64, 0.1)), lb.strtold("0.1", null));
    try rig.deinit();
}
