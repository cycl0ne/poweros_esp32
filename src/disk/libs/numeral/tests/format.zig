// SPDX-License-Identifier: MIT
//! Host tests of numeral.library's writing, every call made through its
//! jump table: numbers as few digits as read back the same, with a
//! number of significant digits and of digits after the point, in radix
//! 10 and others, with and without an exponent - each against the text
//! ECMAScript's own conversions write -; the text cut to the room given,
//! its length asked with no room, and the arguments refused. The library
//! is made from its ROM tag and nothing is left behind.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const numeral = sdk.numeral;
const host_rom = @import("host_rom");
const kexec = host_rom.exec;
const numeral_init = @import("../numeral_init.zig");
const NumeralBase = sdk.interface.numeral.NumeralBase;

const testing = std.testing;

test {
    _ = @import("../numeral_lvo.zig");
    _ = @import("../radix/_radix.zig");
}

/// exec, with numeral.library made and opened.
pub const Rig = struct {
    library: *exec.Library = undefined,
    nb: *NumeralBase = undefined,

    pub fn init(rig: *Rig) !void {
        try kexec.setUp();
        const made = kexec.InitResident(kexec.SysBase, &numeral_init.numeral_library_tag, null) orelse return error.NoLibrary;
        rig.library = @ptrCast(@alignCast(made));
        rig.nb = @ptrCast(kexec.SysBase.iface().OpenLibrary(numeral.NUMERALNAME, 1) orelse return error.NoBase);
    }

    /// The library closed and expunged, and nothing left behind.
    pub fn deinit(rig: *Rig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.nb.lib());
        _ = sys.RemLibrary(rig.library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, numeral.NUMERALNAME) == null);
        try kexec.expectNoLeaks();
        kexec.deinit();
    }

    /// `value` written into `room`, its length checked against the
    /// length asked with no room.
    pub fn format(rig: *Rig, value: f64, radix: u32, digits: u32, flags: u32, room: []u8) ![]const u8 {
        const len = rig.nb.FormatDouble(value, radix, digits, flags, room.ptr, room.len);
        try testing.expectEqual(len, rig.nb.FormatDouble(value, radix, digits, flags, null, 0));
        try testing.expect(len < room.len);
        try testing.expectEqual(@as(u8, 0), room[len]);
        return room[0..len];
    }
};

const shortest = numeral.NUMERALF_SHORTEST;
const precision = numeral.NUMERALF_PRECISION;
const fraction = numeral.NUMERALF_FRACTION;
const exponent = numeral.NUMERALF_EXPONENT;
const noexponent = numeral.NUMERALF_NOEXPONENT;
const minuszero = numeral.NUMERALF_MINUSZERO;

test "numbers written as ECMAScript writes them: toString, toPrecision, toFixed, toExponential, in radix 10 and others" {
    var rig: Rig = .{};
    try rig.init();
    const Case = struct { bits: u64, radix: u32, digits: u32, flags: u32, want: []const u8 };
    const cases = [_]Case{
        .{ .bits = 0x0000000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "0" }, // 0.0
        .{ .bits = 0x8000000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "0" }, // -0.0
        .{ .bits = 0x8000000000000000, .radix = 10, .digits = 0, .flags = shortest | minuszero, .want = "-0" }, // -0.0
        .{ .bits = 0x3FF0000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "1" }, // 1.0
        .{ .bits = 0xBFF0000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "-1" }, // -1.0
        .{ .bits = 0x3FB999999999999A, .radix = 10, .digits = 0, .flags = shortest, .want = "0.1" }, // 0.1
        .{ .bits = 0x3FD3333333333334, .radix = 10, .digits = 0, .flags = shortest, .want = "0.30000000000000004" }, // 0.30000000000000004
        .{ .bits = 0x3FD5555555555555, .radix = 10, .digits = 0, .flags = shortest, .want = "0.3333333333333333" }, // 0.3333333333333333
        .{ .bits = 0x405EDD2F1A9FBE77, .radix = 10, .digits = 0, .flags = shortest, .want = "123.456" }, // 123.456
        .{ .bits = 0x444B1AE4D6E2EF50, .radix = 10, .digits = 0, .flags = shortest, .want = "1e+21" }, // 1e+21
        .{ .bits = 0x4415AF1D78B58C40, .radix = 10, .digits = 0, .flags = shortest, .want = "100000000000000000000" }, // 1e+20
        .{ .bits = 0x441AC53A7E04BCDA, .radix = 10, .digits = 0, .flags = shortest, .want = "123456789012345680000" }, // 1.2345678901234568e+20
        .{ .bits = 0x3EB0C6F7A0B5ED8D, .radix = 10, .digits = 0, .flags = shortest, .want = "0.000001" }, // 1e-06
        .{ .bits = 0x3E7AD7F29ABCAF48, .radix = 10, .digits = 0, .flags = shortest, .want = "1e-7" }, // 1e-07
        .{ .bits = 0x3E8421F5F40D8376, .radix = 10, .digits = 0, .flags = shortest, .want = "1.5e-7" }, // 1.5e-07
        .{ .bits = 0x0000000000000001, .radix = 10, .digits = 0, .flags = shortest, .want = "5e-324" }, // 5e-324
        .{ .bits = 0x7FEFFFFFFFFFFFFF, .radix = 10, .digits = 0, .flags = shortest, .want = "1.7976931348623157e+308" }, // 1.7976931348623157e+308
        .{ .bits = 0xFFEFFFFFFFFFFFFF, .radix = 10, .digits = 0, .flags = shortest, .want = "-1.7976931348623157e+308" }, // -1.7976931348623157e+308
        .{ .bits = 0x4340000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "9007199254740992" }, // 9007199254740992.0
        .{ .bits = 0x4340000000000001, .radix = 10, .digits = 0, .flags = shortest, .want = "9007199254740994" }, // 9007199254740994.0
        .{ .bits = 0x0010000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "2.2250738585072014e-308" }, // 2.2250738585072014e-308
        .{ .bits = 0x3EE9CB8320B15070, .radix = 10, .digits = 0, .flags = shortest, .want = "0.0000123" }, // 1.23e-05
        .{ .bits = 0xBEB4B66DC01EC6F8, .radix = 10, .digits = 0, .flags = shortest, .want = "-0.000001234567890123456" }, // -1.234567890123456e-06
        .{ .bits = 0x7FF0000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "Infinity" }, // inf
        .{ .bits = 0xFFF0000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "-Infinity" }, // -inf
        .{ .bits = 0x7FF8000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "NaN" }, // nan
        .{ .bits = 0x406FE00000000000, .radix = 16, .digits = 0, .flags = shortest, .want = "ff" }, // 255.0
        .{ .bits = 0xC06FE00000000000, .radix = 2, .digits = 0, .flags = shortest, .want = "-11111111" }, // -255.0
        .{ .bits = 0x3FE0000000000000, .radix = 2, .digits = 0, .flags = shortest, .want = "0.1" }, // 0.5
        .{ .bits = 0x3FB999999999999A, .radix = 2, .digits = 0, .flags = shortest, .want = "0.0001100110011001100110011001100110011001100110011001101" }, // 0.1
        .{ .bits = 0x400E000000000000, .radix = 16, .digits = 0, .flags = shortest, .want = "3.c" }, // 3.75
        .{ .bits = 0x4041800000000000, .radix = 36, .digits = 0, .flags = shortest, .want = "z" }, // 35.0
        .{ .bits = 0x444B1AE4D6E2EF50, .radix = 16, .digits = 0, .flags = shortest, .want = "3635c9adc5dea00000" }, // 1e+21
        .{ .bits = 0x3E7AD7F29ABCAF48, .radix = 2, .digits = 0, .flags = shortest, .want = "1.1010110101111111001010011010101111001010111101001p-24" }, // 1e-07
        .{ .bits = 0x3FD5555555555555, .radix = 3, .digits = 0, .flags = shortest, .want = "0.1" }, // 0.3333333333333333
        .{ .bits = 0x405EDD2F1A9FBE77, .radix = 36, .digits = 0, .flags = shortest, .want = "3f.gez4w97ry" }, // 123.456
        .{ .bits = 0x3E10000000000000, .radix = 2, .digits = 0, .flags = shortest, .want = "1p-30" }, // 9.313225746154785e-10
        .{ .bits = 0x54B249AD2594C37D, .radix = 7, .digits = 0, .flags = shortest, .want = "1.6201341553122251064@+118" }, // 1e+100
        .{ .bits = 0x3E10000000000000, .radix = 8, .digits = 0, .flags = shortest, .want = "1p-30" }, // 9.313225746154785e-10
        .{ .bits = 0x3E112E0BE826D695, .radix = 32, .digits = 0, .flags = shortest, .want = "0.0000012bgbt0jdd58" }, // 1e-09
        .{ .bits = 0xFE37E43C8800759C, .radix = 16, .digits = 0, .flags = shortest, .want = "-1.7e43c8800759cp+996" }, // -1e+300
        .{ .bits = 0x405EDD2F1A9FBE77, .radix = 10, .digits = 4, .flags = precision, .want = "123.5" }, // 123.456
        .{ .bits = 0x3F201F31F46ED246, .radix = 10, .digits = 2, .flags = precision, .want = "0.00012" }, // 0.000123
        .{ .bits = 0x40FE240000000000, .radix = 10, .digits = 2, .flags = precision, .want = "1.2e+5" }, // 123456.0
        .{ .bits = 0x3FF7333333333333, .radix = 10, .digits = 2, .flags = precision, .want = "1.4" }, // 1.45
        .{ .bits = 0x444B1AE4D6E2EF50, .radix = 10, .digits = 3, .flags = precision, .want = "1.00e+21" }, // 1e+21
        .{ .bits = 0x0000000000000000, .radix = 10, .digits = 5, .flags = precision, .want = "0.0000" }, // 0.0
        .{ .bits = 0x0000000000000001, .radix = 10, .digits = 3, .flags = precision, .want = "4.94e-324" }, // 5e-324
        .{ .bits = 0x3FD5555555555555, .radix = 10, .digits = 30, .flags = precision, .want = "0.333333333333333314829616256247" }, // 0.3333333333333333
        .{ .bits = 0x3E7AD7F29ABCAF48, .radix = 10, .digits = 1, .flags = precision, .want = "1e-7" }, // 1e-07
        .{ .bits = 0x408F3FEB851EB852, .radix = 10, .digits = 3, .flags = precision, .want = "1.00e+3" }, // 999.99
        .{ .bits = 0x4004000000000000, .radix = 10, .digits = 1, .flags = precision, .want = "3" }, // 2.5
        .{ .bits = 0x3FF0147AE147AE14, .radix = 10, .digits = 2, .flags = fraction, .want = "1.00" }, // 1.005
        .{ .bits = 0x4004000000000000, .radix = 10, .digits = 0, .flags = fraction, .want = "3" }, // 2.5
        .{ .bits = 0xC004000000000000, .radix = 10, .digits = 0, .flags = fraction, .want = "-3" }, // -2.5
        .{ .bits = 0x444B1AE4D6E2EF50, .radix = 10, .digits = 2, .flags = fraction, .want = "1000000000000000000000.00" }, // 1e+21
        .{ .bits = 0x0000000000000000, .radix = 10, .digits = 2, .flags = fraction, .want = "0.00" }, // 0.0
        .{ .bits = 0x8000000000000000, .radix = 10, .digits = 2, .flags = fraction, .want = "0.00" }, // -0.0
        .{ .bits = 0x8000000000000000, .radix = 10, .digits = 2, .flags = fraction | minuszero, .want = "-0.00" }, // -0.0
        .{ .bits = 0x3EB0C6F7A0B5ED8D, .radix = 10, .digits = 7, .flags = fraction, .want = "0.0000010" }, // 1e-06
        .{ .bits = 0x405EDD2F1A9FBE77, .radix = 10, .digits = 1, .flags = fraction, .want = "123.5" }, // 123.456
        .{ .bits = 0x3FE0000000000000, .radix = 10, .digits = 0, .flags = fraction, .want = "1" }, // 0.5
        .{ .bits = 0x3FA999999999999A, .radix = 10, .digits = 1, .flags = fraction, .want = "0.1" }, // 0.05
        .{ .bits = 0x4058E00000000000, .radix = 10, .digits = 0, .flags = fraction, .want = "100" }, // 99.5
        .{ .bits = 0x7FEFFFFFFFFFFFFF, .radix = 10, .digits = 0, .flags = fraction, .want = "179769313486231570814527423731704356798070567525844996598917476803157260780028538760589558632766878171540458953514382464234321326889464182768467546703537516986049910576551282076245490090389328944075868508455133942304583236903222948165808559332123348274797826204144723168738177180919299881250404026184124858368" }, // 1.7976931348623157e+308
        .{ .bits = 0x40FE240000000000, .radix = 10, .digits = 0, .flags = shortest | exponent, .want = "1.23456e+5" }, // 123456.0
        .{ .bits = 0x40FE240000000000, .radix = 10, .digits = 3, .flags = precision | exponent, .want = "1.23e+5" }, // 123456.0
        .{ .bits = 0x0000000000000000, .radix = 10, .digits = 0, .flags = shortest | exponent, .want = "0e+0" }, // 0.0
        .{ .bits = 0x3FF8000000000000, .radix = 10, .digits = 0, .flags = shortest | exponent, .want = "1.5e+0" }, // 1.5
        .{ .bits = 0x444B1AE4D6E2EF50, .radix = 10, .digits = 0, .flags = shortest | noexponent, .want = "1000000000000000000000" }, // 1e+21
        .{ .bits = 0x3E7AD7F29ABCAF48, .radix = 10, .digits = 0, .flags = shortest | noexponent, .want = "0.0000001" }, // 1e-07
        .{ .bits = 0x3E7AD7F29ABCAF48, .radix = 10, .digits = 2, .flags = precision | noexponent, .want = "0.00000010" }, // 1e-07
        .{ .bits = 0x45208B2A2C280291, .radix = 10, .digits = 3, .flags = precision | noexponent, .want = "10000000000000000000000000" }, // 1e+25
        .{ .bits = 0x406FE00000000000, .radix = 16, .digits = 0, .flags = shortest | exponent, .want = "f.fp+4" }, // 255.0
        .{ .bits = 0x3FB999999999999A, .radix = 3, .digits = 0, .flags = shortest | exponent, .want = "2.2002200220022002200220022002201@-3" }, // 0.1
    };
    for (cases) |case| {
        var room: [400]u8 = undefined;
        const value: f64 = @bitCast(case.bits);
        const got = try rig.format(value, case.radix, case.digits, case.flags, &room);
        testing.expectEqualStrings(case.want, got) catch |failure| {
            std.debug.print("{e} in radix {d}, {d} digits, flags {x}\n", .{ value, case.radix, case.digits, case.flags });
            return failure;
        };
    }
    try rig.deinit();
}

test "the text cut to the room, a NUL after it, and its whole length answered" {
    var rig: Rig = .{};
    try rig.init();
    const value: f64 = 0.1 + @as(f64, 0.2);
    var room: [8]u8 = undefined;
    try testing.expectEqual(@as(usize, 19), rig.nb.FormatDouble(value, 10, 0, 0, &room, room.len));
    try testing.expectEqualStrings("0.30000", std.mem.sliceTo(&room, 0));
    try testing.expectEqual(@as(usize, 19), rig.nb.FormatDouble(value, 10, 0, 0, &room, 1));
    try testing.expectEqual(@as(u8, 0), room[0]);
    try testing.expectEqual(@as(usize, 19), rig.nb.FormatDouble(value, 10, 0, 0, null, 0));
    // The longest text there is: minus the smallest double, in radix 2,
    // every zero written.
    const smallest: f64 = @bitCast(@as(u64, 0x8000000000000001));
    var long: [1100]u8 = undefined;
    const text = try rig.format(smallest, 2, 0, noexponent, &long);
    try testing.expectEqual(@as(usize, 1077), text.len);
    try testing.expectEqualStrings("-0.000", text[0..6]);
    try testing.expectEqual(@as(u8, '1'), text[text.len - 1]);
    try testing.expectEqual(@as(usize, 1025), rig.nb.FormatDouble(-std.math.floatMax(f64), 2, 0, noexponent, null, 0));
    try rig.deinit();
}

test "arguments asking for nothing it writes: 0, and an empty text" {
    var rig: Rig = .{};
    try rig.init();
    const Case = struct { radix: u32, digits: u32, flags: u32 };
    const cases = [_]Case{
        .{ .radix = 1, .digits = 0, .flags = shortest },
        .{ .radix = 37, .digits = 0, .flags = shortest },
        .{ .radix = 0, .digits = 0, .flags = shortest },
        .{ .radix = 10, .digits = 0, .flags = precision },
        .{ .radix = 10, .digits = 102, .flags = precision },
        .{ .radix = 10, .digits = 102, .flags = fraction },
        .{ .radix = 16, .digits = 3, .flags = precision },
        .{ .radix = 2, .digits = 3, .flags = fraction },
        .{ .radix = 10, .digits = 0, .flags = numeral.NUMERALF_FORMAT },
        .{ .radix = 10, .digits = 0, .flags = numeral.NUMERALF_EXPONENTS },
    };
    for (cases) |case| {
        var room = [_]u8{'x'} ** 4;
        try testing.expectEqual(@as(usize, 0), rig.nb.FormatDouble(1.5, case.radix, case.digits, case.flags, &room, room.len));
        try testing.expectEqual(@as(u8, 0), room[0]);
    }
    // The limits themselves are allowed.
    var room: [600]u8 = undefined;
    _ = try rig.format(1.5, 10, 101, precision, &room);
    _ = try rig.format(1.5, 10, 101, fraction, &room);
    _ = try rig.format(1.5, 10, 0, fraction, &room);
    _ = try rig.format(1.5, 10, 1, precision, &room);
    try rig.deinit();
}
