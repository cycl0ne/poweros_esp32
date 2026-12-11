// SPDX-License-Identifier: MIT
//! Host tests of numeral.library's writing, every call made through its
//! jump table: numbers as few digits as read back the same, with a
//! number of significant digits and of digits after the point, in radix
//! 10 and others, with and without an exponent - each against the text
//! ECMAScript's own conversions write -; a float's fewest digits
//! (`NUMERALF_SINGLE`) against std's, and ties to the even digit
//! (`NUMERALF_TIEEVEN`) as C's `printf` rounds them; the text cut to the
//! room given, its length asked with no room, and the arguments refused;
//! and whole numbers of 64 bits, signed and not, in every radix against
//! std's own.
//! The library is made from its ROM tag and nothing is left behind.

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

test "every power of two in the fewest digits that read back, as std's shortest digits (1.2)" {
    var rig: Rig = .{};
    try rig.init();
    var room: [40]u8 = undefined;
    var theirs: [40]u8 = undefined;
    // 2^-1074 to 2^1023: the subnormal ones a bit each, the normal ones a
    // mantissa of nothing but its hidden bit, whose double below is
    // nearer than the one above.
    var power: i32 = -1074;
    while (power <= 1023) : (power += 1) {
        const value = std.math.ldexp(@as(f64, 1), power);
        const ours = try rig.format(value, 10, 0, shortest | exponent, &room);
        const std_text = try std.fmt.bufPrint(&theirs, "{e}", .{value});
        var want_digits: [40]u8 = undefined;
        var got_digits: [40]u8 = undefined;
        testing.expectEqualStrings(significand(std_text, &want_digits), significand(ours, &got_digits)) catch |failure| {
            std.debug.print("2^{d}: {s} against {s}\n", .{ power, ours, std_text });
            return failure;
        };
        try testing.expectEqual(exponentOf(std_text), exponentOf(ours));
    }
    try rig.deinit();
}

/// A text's digits up to its exponent, the point taken out, into `into`.
fn significand(text: []const u8, into: *[40]u8) []const u8 {
    var count: usize = 0;
    for (text) |char| {
        if (char == 'e') break;
        if (char == '.') continue;
        into[count] = char;
        count += 1;
    }
    return into[0..count];
}

/// The exponent after a text's `e`.
fn exponentOf(text: []const u8) i32 {
    const at = std.mem.indexOfScalar(u8, text, 'e').?;
    const written = text[at + 1 ..];
    const unsigned = if (written[0] == '+') written[1..] else written;
    return std.fmt.parseInt(i32, unsigned, 10) catch unreachable;
}

const single = numeral.NUMERALF_SINGLE;
const tieeven = numeral.NUMERALF_TIEEVEN;

test "a float in the fewest digits that read back as it (NUMERALF_SINGLE, 1.3): as ECMAScript and Ryu write an f32" {
    var rig: Rig = .{};
    try rig.init();
    const Case = struct { bits: u32, radix: u32, digits: u32, flags: u32, want: []const u8 };
    const cases = [_]Case{
        .{ .bits = 0x3DCCCCCD, .radix = 10, .digits = 0, .flags = single, .want = "0.1" }, // 0.1
        .{ .bits = 0x3EAAAAAB, .radix = 10, .digits = 0, .flags = single, .want = "0.33333334" }, // 1/3
        .{ .bits = 0x3F800000, .radix = 10, .digits = 0, .flags = single, .want = "1" },
        .{ .bits = 0x80000000, .radix = 10, .digits = 0, .flags = single, .want = "0" }, // -0
        .{ .bits = 0x80000000, .radix = 10, .digits = 0, .flags = single | minuszero, .want = "-0" },
        .{ .bits = 0x00000001, .radix = 10, .digits = 0, .flags = single, .want = "1e-45" }, // the smallest
        .{ .bits = 0x00800000, .radix = 10, .digits = 0, .flags = single, .want = "1.1754944e-38" }, // the smallest normal
        .{ .bits = 0x7F7FFFFF, .radix = 10, .digits = 0, .flags = single, .want = "3.4028235e+38" }, // the largest
        .{ .bits = 0xFF7FFFFF, .radix = 10, .digits = 0, .flags = single | noexponent, .want = "-340282350000000000000000000000000000000" },
        .{ .bits = 0x00000001, .radix = 10, .digits = 0, .flags = single | noexponent | minuszero, .want = "0.000000000000000000000000000000000000000000001" },
        .{ .bits = 0x7F800000, .radix = 10, .digits = 0, .flags = single, .want = "Infinity" },
        .{ .bits = 0x4B800000, .radix = 10, .digits = 0, .flags = single, .want = "16777216" }, // 2^24, whole
        .{ .bits = 0x4E800000, .radix = 10, .digits = 0, .flags = single, .want = "1073741800" }, // 2^30: fewer digits than a double's
        .{ .bits = 0x33800000, .radix = 10, .digits = 0, .flags = single, .want = "5.9604645e-8" }, // 2^-24
        .{ .bits = 0x4A000001, .radix = 10, .digits = 0, .flags = single, .want = "2097152.2" }, // a tie between .2 and .3: the even one
        .{ .bits = 0x3F8CCCCD, .radix = 10, .digits = 0, .flags = single | exponent, .want = "1.1e+0" },
        .{ .bits = 0x3DCCCCCD, .radix = 2, .digits = 0, .flags = single, .want = "0.000110011001100110011001101" },
        .{ .bits = 0x3DCCCCCD, .radix = 16, .digits = 0, .flags = single, .want = "0.199999a" },
        .{ .bits = 0x3DCCCCCD, .radix = 36, .digits = 0, .flags = single, .want = "0.3llllp" },
        // The other formats write the float's exact value, as a double's.
        .{ .bits = 0x3DCCCCCD, .radix = 10, .digits = 20, .flags = single | precision, .want = "0.10000000149011611938" },
        .{ .bits = 0x3DCCCCCD, .radix = 10, .digits = 3, .flags = single | fraction, .want = "0.100" },
    };
    for (cases) |case| {
        var room: [80]u8 = undefined;
        const value: f32 = @bitCast(case.bits);
        const got = try rig.format(value, case.radix, case.digits, case.flags, &room);
        testing.expectEqualStrings(case.want, got) catch |failure| {
            std.debug.print("{e} ({x}) in radix {d}, flags {x}\n", .{ value, case.bits, case.radix, case.flags });
            return failure;
        };
    }
    // A double that is no float is first rounded to the nearest float,
    // as a cast does: 0.1 is the float 0.1, past the largest float an
    // infinity, below half the smallest zero, and halfway between two
    // floats the even one.
    const Narrowed = struct { value: f64, want: []const u8 };
    for ([_]Narrowed{
        .{ .value = 0.1, .want = "0.1" },
        .{ .value = 1e39, .want = "Infinity" },
        .{ .value = -1e39, .want = "-Infinity" },
        .{ .value = 0x1.ffffffp127, .want = "Infinity" }, // halfway past the largest: the even one, 2^128
        .{ .value = 0x1.fffffefffffffp127, .want = "3.4028235e+38" },
        .{ .value = 0x1p-150, .want = "0" }, // half the smallest: the even one, 0
        .{ .value = 0x1.0000001p-150, .want = "1e-45" },
        .{ .value = 0x1.8p-149, .want = "3e-45" }, // halfway between 2^-149 and 2^-148: the even one
        .{ .value = 0x1.000001p0, .want = "1" }, // halfway between 1 and the next: the even one
        .{ .value = 0x1.000003p0, .want = "1.0000002" },
        .{ .value = 5e-324, .want = "0" },
    }) |case| {
        var room: [40]u8 = undefined;
        try testing.expectEqualStrings(case.want, try rig.format(case.value, 10, 0, single, &room));
    }
    // NaN and the infinities as words; a number below zero that rounds
    // to zero is minus zero, `-0` with NUMERALF_MINUSZERO, in each format.
    for ([_]struct { value: f64, flags: u32, want: []const u8 }{
        .{ .value = std.math.nan(f64), .flags = single, .want = "NaN" },
        .{ .value = std.math.nan(f64), .flags = single | precision, .want = "NaN" },
        .{ .value = -std.math.inf(f64), .flags = single | exponent, .want = "-Infinity" },
        .{ .value = -1e39, .flags = single | fraction, .want = "-Infinity" },
        .{ .value = -5e-324, .flags = single | minuszero, .want = "-0" },
        .{ .value = -0x1p-150, .flags = single | minuszero | exponent, .want = "-0e+0" },
        .{ .value = -0x1p-150, .flags = single, .want = "0" },
        .{ .value = -1e-46, .flags = single | minuszero | fraction, .want = "-0.00" },
        .{ .value = -0x1.0000001p-150, .flags = single | minuszero, .want = "-1e-45" },
        .{ .value = -0x1p-149, .flags = single | precision | exponent, .want = "-1.40e-45" },
    }) |case| {
        var room: [40]u8 = undefined;
        const digits: u32 = if (case.flags & numeral.NUMERALF_FORMAT == precision) 3 else 2;
        testing.expectEqualStrings(case.want, try rig.format(case.value, 10, digits, case.flags, &room)) catch |failure| {
            std.debug.print("{e}, flags {x}\n", .{ case.value, case.flags });
            return failure;
        };
    }

    // Every power of two a float has and the floats beside it, and
    // floats at random: the digits and the exponent std's `{e}` writes,
    // read back by NUMERALPF_SINGLE as the same float, in every radix.
    var theirs: [40]u8 = undefined;
    var room: [80]u8 = undefined;
    var prng = std.Random.DefaultPrng.init(0x51461E);
    const r = prng.random();
    var n: usize = 0;
    while (n < 120_000) : (n += 1) {
        const value: f32 = if (n < 277 * 3) power: {
            const p = std.math.ldexp(@as(f32, 1), @as(i32, @intCast(n / 3)) - 149);
            break :power switch (n % 3) {
                0 => p,
                1 => std.math.nextAfter(f32, p, 0),
                else => std.math.nextAfter(f32, p, std.math.inf(f32)),
            };
        } else @bitCast(r.int(u32));
        if (!std.math.isFinite(value) or value == 0) continue;
        const ours = try rig.format(value, 10, 0, single | exponent, &room);
        const std_text = try std.fmt.bufPrint(&theirs, "{e}", .{value});
        var want_digits: [40]u8 = undefined;
        var got_digits: [40]u8 = undefined;
        testing.expectEqualStrings(significand(std_text, &want_digits), significand(ours, &got_digits)) catch |failure| {
            std.debug.print("{x}: {s} against {s}\n", .{ @as(u32, @bitCast(value)), ours, std_text });
            return failure;
        };
        try testing.expectEqual(exponentOf(std_text), exponentOf(ours));
        const radix: u32 = if (n % 4 == 0) r.intRangeAtMost(u32, 2, 36) else 10;
        const text = try rig.format(value, radix, 0, single | minuszero, &room);
        var used: usize = 0;
        const back = rig.nb.ParseDouble(text.ptr, text.len, radix, numeral.NUMERALPF_SINGLE, &used);
        testing.expectEqual(@as(f64, value), back) catch |failure| {
            std.debug.print("{x} in radix {d}: \"{s}\"\n", .{ @as(u32, @bitCast(value)), radix, text });
            return failure;
        };
        try testing.expectEqual(text.len, used);
    }
    try rig.deinit();
}

test "a tie to the even digit (NUMERALF_TIEEVEN, 1.3) as C's printf rounds it, and away from zero without it as before" {
    var rig: Rig = .{};
    try rig.init();
    const Case = struct { value: f64, digits: u32, flags: u32, even: []const u8, away: []const u8 };
    const cases = [_]Case{
        // %.2f, %.0f, %.6g of exact ties.
        .{ .value = 0.125, .digits = 2, .flags = fraction, .even = "0.12", .away = "0.13" },
        .{ .value = 0.375, .digits = 2, .flags = fraction, .even = "0.38", .away = "0.38" },
        .{ .value = 2.5, .digits = 0, .flags = fraction, .even = "2", .away = "3" },
        .{ .value = 3.5, .digits = 0, .flags = fraction, .even = "4", .away = "4" },
        .{ .value = -2.5, .digits = 0, .flags = fraction, .even = "-2", .away = "-3" },
        .{ .value = 0.5, .digits = 0, .flags = fraction, .even = "0", .away = "1" },
        .{ .value = -0.5, .digits = 0, .flags = fraction, .even = "-0", .away = "-1" },
        .{ .value = 9.5, .digits = 0, .flags = fraction, .even = "10", .away = "10" },
        .{ .value = 1234565, .digits = 6, .flags = precision, .even = "1.23456e+6", .away = "1.23457e+6" },
        .{ .value = 1234575, .digits = 6, .flags = precision, .even = "1.23458e+6", .away = "1.23458e+6" },
        .{ .value = 2.5, .digits = 1, .flags = precision, .even = "2", .away = "3" },
        .{ .value = 9.5, .digits = 1, .flags = precision, .even = "1e+1", .away = "1e+1" },
        .{ .value = 0.0625, .digits = 3, .flags = precision | exponent, .even = "6.25e-2", .away = "6.25e-2" },
        .{ .value = 0.0625, .digits = 2, .flags = precision | exponent, .even = "6.2e-2", .away = "6.3e-2" },
        .{ .value = 12345000, .digits = 4, .flags = precision | noexponent, .even = "12340000", .away = "12350000" },
        // Near a tie but not on one: the nearer, both ways.
        .{ .value = 1.005, .digits = 2, .flags = fraction, .even = "1.00", .away = "1.00" },
        .{ .value = 0.15, .digits = 1, .flags = fraction, .even = "0.1", .away = "0.1" },
        .{ .value = 0.35, .digits = 1, .flags = fraction, .even = "0.3", .away = "0.3" },
        .{ .value = 2.675, .digits = 2, .flags = fraction, .even = "2.67", .away = "2.67" },
        .{ .value = 1.45, .digits = 2, .flags = precision, .even = "1.4", .away = "1.4" },
    };
    for (cases) |case| {
        var room: [64]u8 = undefined;
        const even = try rig.format(case.value, 10, case.digits, case.flags | tieeven, &room);
        testing.expectEqualStrings(case.even, even) catch |failure| {
            std.debug.print("{e} with {d} digits, flags {x}\n", .{ case.value, case.digits, case.flags });
            return failure;
        };
        try testing.expectEqualStrings(case.away, try rig.format(case.value, 10, case.digits, case.flags, &room));
        // The shortest form does not look at it.
        var other: [64]u8 = undefined;
        try testing.expectEqualStrings(try rig.format(case.value, 10, 0, shortest, &room), try rig.format(case.value, 10, 0, shortest | tieeven, &other));
    }

    // At random, the ties made on purpose: odd * 2^-k has k digits after
    // the point, the last a 5 - to k - 1 places a tie, kept where the
    // digit before it is even and rounded up (as away from zero) where it
    // is odd; any other number of places as without the flag. And odd *
    // 2^k to one significant digit fewer than its exact value has, where
    // that ends in a 5.
    var prng = std.Random.DefaultPrng.init(0x71E);
    const r = prng.random();
    var exact_room: [400]u8 = undefined;
    var even_room: [400]u8 = undefined;
    var away_room: [400]u8 = undefined;
    var ties: usize = 0;
    for (0..60_000) |n| {
        const odd = r.intRangeAtMost(u64, 0, (@as(u64, 1) << @intCast(r.intRangeAtMost(u32, 1, 53))) - 1) | 1;
        const sign: f64 = if (r.boolean()) -1 else 1;
        if (n % 2 == 0) {
            const k = r.intRangeAtMost(u32, 1, 60);
            const value = sign * std.math.ldexp(@as(f64, @floatFromInt(odd)), -@as(i32, @intCast(k)));
            const places = if (n % 4 == 0) k - 1 else r.intRangeAtMost(u32, 0, 70);
            const even = try rig.format(value, 10, places, fraction | tieeven, &even_room);
            const away = try rig.format(value, 10, places, fraction, &away_room);
            if (places != k - 1) {
                try testing.expectEqualStrings(away, even);
                continue;
            }
            ties += 1;
            // Every digit, the 5 the last.
            const exact = try rig.format(value, 10, k, fraction, &exact_room);
            try testing.expectEqual(@as(u8, '5'), exact[exact.len - 1]);
            var kept = exact[0 .. exact.len - 1];
            if (kept[kept.len - 1] == '.') kept = kept[0 .. kept.len - 1];
            const want = if ((kept[kept.len - 1] - '0') % 2 == 0) kept else away;
            testing.expectEqualStrings(want, even) catch |failure| {
                std.debug.print("{e} to {d} places\n", .{ value, places });
                return failure;
            };
        } else {
            const k = r.intRangeAtMost(i32, -40, 20);
            const value = sign * std.math.ldexp(@as(f64, @floatFromInt(odd)), k);
            // Its exact digits, the zeros after them.
            const exact = try rig.format(value, 10, 101, precision | exponent, &exact_room);
            const e_at = std.mem.indexOfScalar(u8, exact, 'e').?;
            var last = e_at - 1;
            while (exact[last] == '0' or exact[last] == '.') last -= 1;
            // The significant digits up to the last that is not 0.
            var count: u32 = 0;
            for (exact[0 .. last + 1]) |c| count += @intFromBool(c >= '0' and c <= '9');
            if (exact[last] != '5' or count < 2 or count > 101) continue;
            ties += 1;
            const even = try rig.format(value, 10, count - 1, precision | exponent | tieeven, &even_room);
            const away = try rig.format(value, 10, count - 1, precision | exponent, &away_room);
            // The digits kept, then the exponent as it is.
            var want_room: [400]u8 = undefined;
            var kept = exact[0..last];
            if (kept[kept.len - 1] == '.') kept = kept[0 .. kept.len - 1];
            const want = if ((kept[kept.len - 1] - '0') % 2 == 0)
                try std.fmt.bufPrint(&want_room, "{s}{s}", .{ kept, exact[e_at..] })
            else
                away;
            testing.expectEqualStrings(want, even) catch |failure| {
                std.debug.print("{e} to {d} digits: {s}\n", .{ value, count - 1, exact });
                return failure;
            };
        }
    }
    try testing.expect(ties > 20_000);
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
        // A tie to the even digit only in radix 10 (1.3).
        .{ .radix = 3, .digits = 0, .flags = fraction | numeral.NUMERALF_TIEEVEN },
        .{ .radix = 16, .digits = 2, .flags = precision | numeral.NUMERALF_TIEEVEN },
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

// --- FormatInteger -------------------------------------------------------------

const signed = numeral.NUMERALIF_SIGNED;

/// `value` written by FormatInteger into `room`, its length checked
/// against the length asked with no room.
fn formatInteger(rig: *Rig, value: u64, radix: u32, flags: u32, room: []u8) ![]const u8 {
    const len = rig.nb.FormatInteger(value, radix, flags, room.ptr, room.len);
    try testing.expectEqual(len, rig.nb.FormatInteger(value, radix, flags, null, 0));
    try testing.expect(len >= 1 and len < room.len);
    try testing.expectEqual(@as(u8, 0), room[len]);
    return room[0..len];
}

test "whole numbers written: the edges of 32 and 64 bits, signed and not, in radix 2, 10, 16 and 36" {
    var rig: Rig = .{};
    try rig.init();
    const Case = struct { value: u64, radix: u32, flags: u32, want: []const u8 };
    const cases = [_]Case{
        .{ .value = 0, .radix = 10, .flags = 0, .want = "0" },
        .{ .value = 0, .radix = 10, .flags = signed, .want = "0" },
        .{ .value = 0, .radix = 2, .flags = 0, .want = "0" },
        .{ .value = 7, .radix = 10, .flags = 0, .want = "7" },
        .{ .value = 35, .radix = 36, .flags = 0, .want = "z" },
        .{ .value = 36, .radix = 36, .flags = 0, .want = "10" },
        .{ .value = 0xDEADBEEF, .radix = 16, .flags = 0, .want = "deadbeef" },
        .{ .value = 0xFFFFFFFF, .radix = 10, .flags = 0, .want = "4294967295" },
        .{ .value = 0x100000000, .radix = 10, .flags = 0, .want = "4294967296" },
        .{ .value = 999_999_999, .radix = 10, .flags = 0, .want = "999999999" },
        .{ .value = 1_000_000_000, .radix = 10, .flags = 0, .want = "1000000000" },
        .{ .value = 10_000_000_000_000_000_000, .radix = 10, .flags = 0, .want = "10000000000000000000" },
        .{ .value = std.math.maxInt(u64), .radix = 10, .flags = 0, .want = "18446744073709551615" },
        .{ .value = std.math.maxInt(u64), .radix = 10, .flags = signed, .want = "-1" },
        .{ .value = std.math.maxInt(u64), .radix = 16, .flags = 0, .want = "ffffffffffffffff" },
        .{ .value = std.math.maxInt(u64), .radix = 36, .flags = 0, .want = "3w5e11264sgsf" },
        .{ .value = std.math.maxInt(u64), .radix = 2, .flags = 0, .want = "1" ** 64 },
        .{ .value = 1 << 63, .radix = 2, .flags = signed, .want = "-1" ++ "0" ** 63 },
        .{ .value = 1 << 63, .radix = 10, .flags = signed, .want = "-9223372036854775808" },
        .{ .value = 1 << 63, .radix = 10, .flags = 0, .want = "9223372036854775808" },
        .{ .value = std.math.maxInt(i64), .radix = 10, .flags = signed, .want = "9223372036854775807" },
        .{ .value = @bitCast(@as(i64, -42)), .radix = 10, .flags = signed, .want = "-42" },
        .{ .value = @bitCast(@as(i64, -255)), .radix = 16, .flags = signed, .want = "-ff" },
        .{ .value = @bitCast(@as(i64, std.math.minInt(i32))), .radix = 10, .flags = signed, .want = "-2147483648" },
        .{ .value = 9007199254740993, .radix = 10, .flags = 0, .want = "9007199254740993" },
    };
    var room: [80]u8 = undefined;
    for (cases) |case| {
        try testing.expectEqualStrings(case.want, try formatInteger(&rig, case.value, case.radix, case.flags, &room));
    }
    try rig.deinit();
}

test "whole numbers written in every radix as std writes them, around each power of the radix and at random" {
    var rig: Rig = .{};
    try rig.init();
    var prng = std.Random.DefaultPrng.init(0x6e756d6572616c);
    const random = prng.random();
    var room: [80]u8 = undefined;
    var want: [80]u8 = undefined;
    var radix: u32 = 2;
    while (radix <= 36) : (radix += 1) {
        // Each power of the radix, one below and one above it.
        var power: u64 = 1;
        while (true) {
            for ([_]u64{ power -% 1, power, power + 1 }) |value| {
                const length = std.fmt.printInt(&want, value, @intCast(radix), .lower, .{});
                try testing.expectEqualStrings(want[0..length], try formatInteger(&rig, value, radix, 0, &room));
            }
            power = std.math.mul(u64, power, radix) catch break;
        }
        for (0..2000) |index| {
            // Every width of number, not only the long ones.
            const value = random.int(u64) >> @intCast(index % 64);
            const plain = std.fmt.printInt(&want, value, @intCast(radix), .lower, .{});
            try testing.expectEqualStrings(want[0..plain], try formatInteger(&rig, value, radix, 0, &room));
            const as_signed: i64 = @bitCast(value ^ (@as(u64, index & 1) << 63));
            const with_sign = std.fmt.printInt(&want, as_signed, @intCast(radix), .lower, .{});
            try testing.expectEqualStrings(want[0..with_sign], try formatInteger(&rig, @bitCast(as_signed), radix, signed, &room));
        }
    }
    try rig.deinit();
}

test "whole numbers: the text cut to the room, its whole length answered, a radix past 2 to 36 refused" {
    var rig: Rig = .{};
    try rig.init();
    var room: [5]u8 = undefined;
    try testing.expectEqual(@as(usize, 20), rig.nb.FormatInteger(1 << 63, 10, signed, &room, room.len));
    try testing.expectEqualStrings("-922", std.mem.sliceTo(&room, 0));
    try testing.expectEqual(@as(usize, 65), rig.nb.FormatInteger(1 << 63, 2, signed, null, 0));
    try testing.expectEqual(@as(usize, 3), rig.nb.FormatInteger(123, 10, 0, &room, 1));
    try testing.expectEqual(@as(u8, 0), room[0]);
    for ([_]u32{ 0, 1, 37, 1000 }) |radix| {
        var refused = [_]u8{'x'} ** 4;
        try testing.expectEqual(@as(usize, 0), rig.nb.FormatInteger(123, radix, 0, &refused, refused.len));
        try testing.expectEqual(@as(u8, 0), refused[0]);
    }
    try rig.deinit();
}
