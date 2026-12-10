// SPDX-License-Identifier: MIT
//! Host tests of numeral.library's reading, every call made through its
//! jump table: signs, points, exponents, prefixes, underscores and
//! `Infinity`; where a number ends and a text that starts with none;
//! the rounding at the edges - halfway between two doubles, past the
//! largest, below half the smallest -, decimal numbers longer than the
//! 38 digits read the first time, to 800 digits and past them; and every
//! double written as few digits as read back, in every radix, read back
//! as itself; and texts read as the float nearest them
//! (`NUMERALPF_SINGLE`), against std's `parseFloat`. The library is made
//! from its ROM tag and nothing is left behind.

const std = @import("std");
const sdk = @import("sdk");
const numeral = sdk.numeral;
const Rig = @import("format.zig").Rig;

const testing = std.testing;

const integer = numeral.NUMERALPF_INTEGER;
const prefixes = numeral.NUMERALPF_PREFIXES;
const legacy_octal = numeral.NUMERALPF_LEGACYOCTAL;
const underscores = numeral.NUMERALPF_UNDERSCORES;

const nan_bits: u64 = 0x7FF8000000000000;

/// The bits of what `text` reads as, its length in `used`.
fn bitsOf(rig: *Rig, text: []const u8, radix: u32, flags: u32, used: *usize) u64 {
    used.* = 12345;
    return @bitCast(rig.nb.ParseDouble(text.ptr, text.len, radix, flags, used));
}

test "texts read: signs, points, exponents, prefixes, underscores, Infinity, where each number ends" {
    var rig: Rig = .{};
    try rig.init();
    const Case = struct { text: []const u8, radix: u32, flags: u32, bits: u64, used: usize };
    const cases = [_]Case{
        .{ .text = "0", .radix = 10, .flags = 0, .bits = 0x0000000000000000, .used = 1 },
        .{ .text = "-0", .radix = 10, .flags = 0, .bits = 0x8000000000000000, .used = 2 },
        .{ .text = "+1", .radix = 10, .flags = 0, .bits = 0x3FF0000000000000, .used = 2 },
        .{ .text = "1.5", .radix = 10, .flags = 0, .bits = 0x3FF8000000000000, .used = 3 },
        .{ .text = ".5", .radix = 10, .flags = 0, .bits = 0x3FE0000000000000, .used = 2 },
        .{ .text = "5.", .radix = 10, .flags = 0, .bits = 0x4014000000000000, .used = 2 },
        .{ .text = "1e3", .radix = 10, .flags = 0, .bits = 0x408F400000000000, .used = 3 },
        .{ .text = "1E-3", .radix = 10, .flags = 0, .bits = 0x3F50624DD2F1A9FC, .used = 4 },
        .{ .text = "-1.5e+2", .radix = 10, .flags = 0, .bits = 0xC062C00000000000, .used = 7 },
        .{ .text = "1.5e3x", .radix = 10, .flags = 0, .bits = 0x4097700000000000, .used = 5 },
        .{ .text = "12.5px", .radix = 10, .flags = 0, .bits = 0x4029000000000000, .used = 4 },
        .{ .text = "00012", .radix = 10, .flags = 0, .bits = 0x4028000000000000, .used = 5 },
        .{ .text = "1.2.3", .radix = 10, .flags = 0, .bits = 0x3FF3333333333333, .used = 3 },
        .{ .text = "Infinity", .radix = 10, .flags = 0, .bits = 0x7FF0000000000000, .used = 8 },
        .{ .text = "-Infinity", .radix = 10, .flags = 0, .bits = 0xFFF0000000000000, .used = 9 },
        .{ .text = "+Infinity", .radix = 10, .flags = 0, .bits = 0x7FF0000000000000, .used = 9 },
        .{ .text = "infinity", .radix = 10, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "abc", .radix = 10, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "", .radix = 10, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "-", .radix = 10, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = ".", .radix = 10, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "-.", .radix = 10, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "+.5", .radix = 10, .flags = 0, .bits = 0x3FE0000000000000, .used = 3 },
        .{ .text = " 1", .radix = 10, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "0x1F", .radix = 0, .flags = 0, .bits = 0x403F000000000000, .used = 4 },
        .{ .text = "0x1F", .radix = 10, .flags = 0, .bits = 0x0000000000000000, .used = 1 },
        .{ .text = "0x", .radix = 0, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "0xg", .radix = 0, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "0X1f", .radix = 16, .flags = 0, .bits = 0x403F000000000000, .used = 4 },
        .{ .text = "ff", .radix = 16, .flags = 0, .bits = 0x406FE00000000000, .used = 2 },
        .{ .text = "z", .radix = 36, .flags = 0, .bits = 0x4041800000000000, .used = 1 },
        .{ .text = "Z", .radix = 36, .flags = 0, .bits = 0x4041800000000000, .used = 1 },
        .{ .text = "12", .radix = 3, .flags = 0, .bits = 0x4014000000000000, .used = 2 },
        .{ .text = "1.1", .radix = 2, .flags = 0, .bits = 0x3FF8000000000000, .used = 3 },
        .{ .text = "1p-30", .radix = 2, .flags = 0, .bits = 0x3E10000000000000, .used = 5 },
        .{ .text = "1@+3", .radix = 7, .flags = 0, .bits = 0x4075700000000000, .used = 4 },
        .{ .text = "0b101", .radix = 0, .flags = prefixes, .bits = 0x4014000000000000, .used = 5 },
        .{ .text = "0b101", .radix = 0, .flags = 0, .bits = 0x0000000000000000, .used = 1 },
        .{ .text = "0o17", .radix = 0, .flags = prefixes, .bits = 0x402E000000000000, .used = 4 },
        .{ .text = "017", .radix = 0, .flags = legacy_octal, .bits = 0x402E000000000000, .used = 3 },
        .{ .text = "019", .radix = 0, .flags = legacy_octal, .bits = 0x4033000000000000, .used = 3 },
        .{ .text = "017", .radix = 0, .flags = 0, .bits = 0x4031000000000000, .used = 3 },
        .{ .text = "1_000", .radix = 10, .flags = underscores, .bits = 0x408F400000000000, .used = 5 },
        .{ .text = "1__0", .radix = 10, .flags = underscores, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "_1", .radix = 10, .flags = underscores, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "1_", .radix = 10, .flags = underscores, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "1_000", .radix = 10, .flags = 0, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "1.0_1", .radix = 10, .flags = underscores, .bits = 0x3FF028F5C28F5C29, .used = 5 },
        .{ .text = "1e1_0", .radix = 10, .flags = underscores, .bits = 0x4202A05F20000000, .used = 5 },
        .{ .text = "0x_1", .radix = 0, .flags = underscores, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "123.5", .radix = 10, .flags = integer, .bits = 0x405EC00000000000, .used = 3 },
        .{ .text = "1e5", .radix = 10, .flags = integer, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "Infinity", .radix = 10, .flags = integer, .bits = 0x7FF8000000000000, .used = 0 },
        .{ .text = "1e400", .radix = 10, .flags = 0, .bits = 0x7FF0000000000000, .used = 5 },
        .{ .text = "1e-400", .radix = 10, .flags = 0, .bits = 0x0000000000000000, .used = 6 },
        .{ .text = "-1e-400", .radix = 10, .flags = 0, .bits = 0x8000000000000000, .used = 7 },
        .{ .text = "2.4703282292062328e-324", .radix = 10, .flags = 0, .bits = 0x0000000000000001, .used = 23 },
        .{ .text = "2.4703282292062327e-324", .radix = 10, .flags = 0, .bits = 0x0000000000000000, .used = 23 },
        .{ .text = "9007199254740993", .radix = 10, .flags = 0, .bits = 0x4340000000000000, .used = 16 },
        .{ .text = "2.2250738585072011e-308", .radix = 10, .flags = 0, .bits = 0x000FFFFFFFFFFFFF, .used = 23 },
        .{ .text = "2.2250738585072012e-308", .radix = 10, .flags = 0, .bits = 0x0010000000000000, .used = 23 },
        .{ .text = "1.7976931348623157e308", .radix = 10, .flags = 0, .bits = 0x7FEFFFFFFFFFFFFF, .used = 22 },
        .{ .text = "1.7976931348623158e308", .radix = 10, .flags = 0, .bits = 0x7FEFFFFFFFFFFFFF, .used = 22 },
        .{ .text = "1.7976931348623159e308", .radix = 10, .flags = 0, .bits = 0x7FF0000000000000, .used = 22 },
        .{ .text = "1e99999999999", .radix = 10, .flags = 0, .bits = 0x7FF0000000000000, .used = 13 },
        .{ .text = "0e99999999999", .radix = 10, .flags = 0, .bits = 0x0000000000000000, .used = 13 },
        .{ .text = "1e-99999999999", .radix = 10, .flags = 0, .bits = 0x0000000000000000, .used = 14 },
        .{ .text = "0.000000000000000000000000000000000000000000000000001", .radix = 10, .flags = 0, .bits = 0x3557F1FB6F10934C, .used = 53 },
        .{ .text = "0.1", .radix = 3, .flags = 0, .bits = 0x3FD5555555555555, .used = 3 },
        .{ .text = "0.0001100110011001100110011001100110011001100110011001101", .radix = 2, .flags = 0, .bits = 0x3FB999999999999A, .used = 57 },
        .{ .text = "3f.gez4w97ry", .radix = 36, .flags = 0, .bits = 0x405EDD2F1A9FBE77, .used = 12 },
        .{ .text = "1.6201341553122251064@+118", .radix = 7, .flags = 0, .bits = 0x54B249AD2594C37D, .used = 26 },
        .{ .text = "-1.7e43c8800759cp+996", .radix = 16, .flags = 0, .bits = 0xFE37E43C8800759C, .used = 21 },
        .{ .text = "ffffffffffffffffff", .radix = 16, .flags = 0, .bits = 0x4470000000000000, .used = 18 },
        .{ .text = "123456789012345678901234567890", .radix = 10, .flags = 0, .bits = 0x45F8EE90FF6C373E, .used = 30 },
        .{ .text = "1e", .radix = 10, .flags = 0, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "1e+", .radix = 10, .flags = 0, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "1ex", .radix = 10, .flags = 0, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "1E-", .radix = 10, .flags = 0, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "1p", .radix = 2, .flags = 0, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "1@", .radix = 7, .flags = 0, .bits = 0x3FF0000000000000, .used = 1 },
        .{ .text = "2.5e", .radix = 10, .flags = 0, .bits = 0x4004000000000000, .used = 3 },
        .{ .text = "9007199254740993.0000000000000000000000000000000000001", .radix = 10, .flags = 0, .bits = 0x4340000000000001, .used = 54 },
        .{ .text = "9007199254740992.9999999999999999999999999999999999999999", .radix = 10, .flags = 0, .bits = 0x4340000000000000, .used = 57 },
    };
    for (cases) |case| {
        var used: usize = undefined;
        const got = bitsOf(&rig, case.text, case.radix, case.flags, &used);
        testing.expectEqual(case.bits, got) catch |failure| {
            std.debug.print("\"{s}\" in radix {d}, flags {x}\n", .{ case.text, case.radix, case.flags });
            return failure;
        };
        try testing.expectEqual(case.used, used);
    }
    // A radix that is none: NaN, nothing used.
    var used: usize = undefined;
    try testing.expectEqual(nan_bits, bitsOf(&rig, "1", 1, 0, &used));
    try testing.expectEqual(@as(usize, 0), used);
    try testing.expectEqual(nan_bits, bitsOf(&rig, "1", 37, 0, &used));
    // The text's length is its end: a digit past it is not read, and
    // a NUL in it ends the number.
    try testing.expectEqual(@as(u64, 0x4028000000000000), @as(u64, @bitCast(rig.nb.ParseDouble("123", 2, 10, 0, &used))));
    try testing.expectEqual(@as(usize, 2), used);
    try testing.expectEqual(@as(u64, 0x3FF0000000000000), bitsOf(&rig, "1\x002", 10, 0, &used));
    try testing.expectEqual(@as(usize, 1), used);
    try testing.expectEqual(@as(f64, 2.5), rig.nb.ParseDouble("2.5", 3, 10, 0, null));
    try rig.deinit();
}

/// 2^-1075 exactly, halfway between 0 and the smallest double, as its
/// digits and an exponent.
const half_smallest =
    "2.47032822920623272088284396434110686182529901307162382212792841250337753635104375932649" ++
    "9181808179961898982823477228588654633283551779698981993873980053909390631503565951557022" ++
    "6392290858392449105184435931802849936536152500319370457678249219365623669863658480757001" ++
    "5857692699037063119282795585513329278343384093519780155312465972635795746227664652728272" ++
    "2005637400648549997709659947045402082816622623785739345073633900796776193057750674017632" ++
    "4673600968951340535537458516661134223766678604162159680461914467291840300530057530849048" ++
    "7653917113865916462395249126236538818796362393732804238910186723484976682350898633885879" ++
    "2562830275599565752445550725518931369083625477918694866799496832404970582102851318545139" ++
    "6213837722826145437693412532098591327667236328125";

test "decimal numbers past the 38 digits read the first time: every digit counts, to 800 and past them" {
    var rig: Rig = .{};
    try rig.init();
    var room: [1200]u8 = undefined;
    var used: usize = undefined;
    // 2^53 + 1 lies halfway between two doubles: on it, the even one;
    // a little above it, however far down, the one above.
    const halfway = "9007199254740993.";
    const below: u64 = 0x4340000000000000;
    const above: u64 = 0x4340000000000001;
    try testing.expectEqual(below, bitsOf(&rig, halfway, 10, 0, &used));
    for ([_]usize{ 20, 21, 30, 200, 782, 783, 784, 900 }) |zeros| {
        @memcpy(room[0..halfway.len], halfway);
        @memset(room[halfway.len..][0..zeros], '0');
        const text_len = halfway.len + zeros;
        try testing.expectEqual(below, bitsOf(&rig, room[0..text_len], 10, 0, &used));
        try testing.expectEqual(text_len, used);
        room[text_len] = '1';
        try testing.expectEqual(above, bitsOf(&rig, room[0 .. text_len + 1], 10, 0, &used));
        try testing.expectEqual(text_len + 1, used);
        // A little below it: the even one again.
        @memcpy(room[0..halfway.len], "9007199254740992.");
        @memset(room[halfway.len..][0..zeros], '9');
        try testing.expectEqual(below, bitsOf(&rig, room[0..text_len], 10, 0, &used));
    }
    // Halfway between 0 and the smallest double: 0, and the smallest
    // a digit above it.
    const text = half_smallest ++ "e-324";
    try testing.expectEqual(@as(u64, 0), bitsOf(&rig, text, 10, 0, &used));
    try testing.expectEqual(text.len, used);
    const more = half_smallest ++ "1e-324";
    try testing.expectEqual(@as(u64, 1), bitsOf(&rig, more, 10, 0, &used));
    try testing.expectEqual(@as(u64, 0x8000000000000001), bitsOf(&rig, "-" ++ more, 10, 0, &used));
    // Long and large, long and small.
    @memset(room[0..401], '0');
    room[0] = '1';
    @memcpy(room[401..406], "e-400");
    try testing.expectEqual(@as(u64, 0x3FF0000000000000), bitsOf(&rig, room[0..406], 10, 0, &used));
    try rig.deinit();
}

/// A run of 64-bit numbers that look random.
const Random = struct {
    state: u64,

    fn next(random: *Random) u64 {
        random.state ^= random.state << 13;
        random.state ^= random.state >> 7;
        random.state ^= random.state << 17;
        return random.state;
    }
};

test "every double written as few digits as read back, in every radix, read back as itself" {
    var rig: Rig = .{};
    try rig.init();
    var random: Random = .{ .state = 0x9E3779B97F4A7C15 };
    var radix: u32 = 2;
    while (radix <= 36) : (radix += 1) {
        const count: usize = if (radix == 10) 20000 else 400;
        for (0..count) |index| {
            var bits = random.next();
            // Half of them small exponents and whole numbers, where the
            // short ways are taken.
            if (index % 4 == 1) bits = bits & 0x800FFFFFFFFFFFFF | @as(u64, 1023 + bits % 64) << 52;
            if (index % 4 == 2) bits = @bitCast(@as(f64, @floatFromInt(bits >> 11)));
            if (index % 4 == 3) bits &= 0x800FFFFFFFFFFFFF; // subnormal
            const value: f64 = @bitCast(bits);
            if (std.math.isNan(value)) continue;
            var room: [1100]u8 = undefined;
            const text = try rig.format(value, radix, 0, numeral.NUMERALF_MINUSZERO, &room);
            var used: usize = undefined;
            const back: u64 = @bitCast(rig.nb.ParseDouble(text.ptr, text.len, radix, 0, &used));
            testing.expectEqual(bits, back) catch |failure| {
                std.debug.print("{e} in radix {d}: \"{s}\"\n", .{ value, radix, text });
                return failure;
            };
            try testing.expectEqual(text.len, used);
            if (radix == 10) {
                // 17 significant digits always read back.
                const precise = try rig.format(value, 10, 17, numeral.NUMERALF_PRECISION | numeral.NUMERALF_MINUSZERO, &room);
                try testing.expectEqual(bits, @as(u64, @bitCast(rig.nb.ParseDouble(precise.ptr, precise.len, 10, 0, null))));
            }
        }
    }
    try rig.deinit();
}

test "texts read as the float nearest them (NUMERALPF_SINGLE, 1.3): rounded once from their digits, a tie to the even one" {
    var rig: Rig = .{};
    try rig.init();
    const single = numeral.NUMERALPF_SINGLE;
    const Case = struct { text: []const u8, radix: u32, bits: u32, used: usize };
    const cases = [_]Case{
        .{ .text = "0.1", .radix = 10, .bits = 0x3DCCCCCD, .used = 3 },
        .{ .text = "-1.5e+2px", .radix = 10, .bits = 0xC3160000, .used = 7 },
        .{ .text = "-0", .radix = 10, .bits = 0x80000000, .used = 2 },
        .{ .text = "Infinity", .radix = 10, .bits = 0x7F800000, .used = 8 },
        // Halfway between 1 and the float after it: the even one; a
        // digit past it either way decides. The double nearest the second
        // and the third is that halfway point, which rounded again goes
        // to the even float.
        .{ .text = "1.000000059604644775390625", .radix = 10, .bits = 0x3F800000, .used = 26 },
        .{ .text = "1.000000059604644775390625000000000000000000001", .radix = 10, .bits = 0x3F800001, .used = 47 },
        .{ .text = "1.00000005960464477539062501", .radix = 10, .bits = 0x3F800001, .used = 28 },
        .{ .text = "1.00000017881393432617187499", .radix = 10, .bits = 0x3F800001, .used = 28 },
        .{ .text = "1.00000017881393432617187501", .radix = 10, .bits = 0x3F800002, .used = 28 },
        // The largest float, halfway past it (the even one: an infinity),
        // and just below halfway, whose double is the halfway point.
        .{ .text = "3.4028234663852886e38", .radix = 10, .bits = 0x7F7FFFFF, .used = 21 },
        .{ .text = "340282356779733661637539395458142568448", .radix = 10, .bits = 0x7F800000, .used = 39 },
        .{ .text = "340282356779733661637539395458142568447.99", .radix = 10, .bits = 0x7F7FFFFF, .used = 42 },
        .{ .text = "3.4028235677973366e38", .radix = 10, .bits = 0x7F7FFFFF, .used = 21 },
        .{ .text = "-1e39", .radix = 10, .bits = 0xFF800000, .used = 5 },
        // The smallest: half of it is zero (the even one), a little more
        // the smallest; three halves the even one, 2^-148.
        .{ .text = "1e-45", .radix = 10, .bits = 0x00000001, .used = 5 },
        .{ .text = "7.00649232162408535461864791644958065640130970938257885878534141944895541342930300743319094181060791015625e-46", .radix = 10, .bits = 0x00000000, .used = 110 },
        .{ .text = "7.0064923216240854e-46", .radix = 10, .bits = 0x00000001, .used = 22 },
        .{ .text = "2.101947696487225606385594374934874196920392912814773657635602425834686624028790902229957282543182373046875e-45", .radix = 10, .bits = 0x00000002, .used = 111 },
        .{ .text = "1.1754942e-38", .radix = 10, .bits = 0x007FFFFF, .used = 13 },
        .{ .text = "1.1754944e-38", .radix = 10, .bits = 0x00800000, .used = 13 },
        .{ .text = "1e-400", .radix = 10, .bits = 0x00000000, .used = 6 },
        // Below zero, past the largest an infinity and below half the
        // smallest minus zero.
        .{ .text = "-Infinity", .radix = 10, .bits = 0xFF800000, .used = 9 },
        .{ .text = "-1e-46", .radix = 10, .bits = 0x80000000, .used = 6 },
        .{ .text = "-7.0064923216240854e-46", .radix = 10, .bits = 0x80000001, .used = 23 },
        .{ .text = "-1e-400", .radix = 10, .bits = 0x80000000, .used = 7 },
        .{ .text = "-3.4028236e38", .radix = 10, .bits = 0xFF800000, .used = 13 },
        // Other radices: halfway after 1 in hex, the even one; a third.
        .{ .text = "1.000001", .radix = 16, .bits = 0x3F800000, .used = 8 },
        .{ .text = "1.000003", .radix = 16, .bits = 0x3F800002, .used = 8 },
        .{ .text = "0x1.0000010000000001p0", .radix = 0, .bits = 0x3F800001, .used = 22 },
        .{ .text = "0.1", .radix = 3, .bits = 0x3EAAAAAB, .used = 3 },
    };
    for (cases) |case| {
        var used: usize = 0;
        const value = rig.nb.ParseDouble(case.text.ptr, case.text.len, case.radix, single, &used);
        const narrow: f32 = @floatCast(value);
        testing.expectEqual(case.bits, @as(u32, @bitCast(narrow))) catch |failure| {
            std.debug.print("\"{s}\": {e}\n", .{ case.text, value });
            return failure;
        };
        // Handed back as the double the float widens to.
        try testing.expectEqual(@as(f64, narrow), value);
        try testing.expectEqual(case.used, used);
    }
    var used: usize = 12345;
    try testing.expectEqual(nan_bits, @as(u64, @bitCast(rig.nb.ParseDouble("x", 1, 10, single, &used))));
    try testing.expectEqual(@as(usize, 0), used);

    // Against std's parseFloat(f32): halfway between two floats with every
    // digit, a digit more or less, at random, long, subnormal, near the
    // largest.
    var prng = std.Random.DefaultPrng.init(0x5146);
    const r = prng.random();
    var room: [1300]u8 = undefined;
    for (0..60_000) |n| {
        var length: usize = 0;
        switch (n % 5) {
            0, 1 => {
                // Halfway between a float and the next, as the library
                // writes it with 101 digits - every one, where they reach.
                const bits = r.intRangeAtMost(u32, 0x00800000, 0x7F7FFFFE);
                const low: f32 = @bitCast(bits);
                const high: f32 = @bitCast(bits + 1);
                const half = (@as(f64, low) + @as(f64, high)) / 2;
                const text = try rig.format(half, 10, 101, numeral.NUMERALF_PRECISION | numeral.NUMERALF_EXPONENT, &room);
                length = text.len;
                if (n % 5 == 1) {
                    // A little above or below it: the last digit one more,
                    // or 800 nines after one less.
                    const e_at = std.mem.indexOfScalar(u8, text, 'e').?;
                    if (r.boolean()) {
                        room[e_at - 1] += @intFromBool(room[e_at - 1] < '9');
                    } else {
                        const tail = try std.fmt.bufPrint(room[1200..], "{s}", .{text[e_at..]});
                        var at = e_at - 1;
                        while (room[at] == '0') : (at -= 1) room[at] = '9';
                        room[at] -= 1;
                        @memset(room[e_at..][0..300], '9');
                        @memcpy(room[e_at + 300 ..][0..tail.len], tail);
                        length = e_at + 300 + tail.len;
                    }
                }
            },
            2 => {
                // Digits at random, 1 to 60 of them, anywhere in a float's
                // range and past it.
                const digits = r.intRangeAtMost(usize, 1, 60);
                for (room[0..digits]) |*c| c.* = '0' + r.intRangeAtMost(u8, 0, 9);
                length = digits + (try std.fmt.bufPrint(room[digits..], "e{d}", .{r.intRangeAtMost(i32, -110, 50)})).len;
            },
            3 => {
                // The subnormal range.
                room[0] = '0' + r.intRangeAtMost(u8, 1, 9);
                room[1] = '.';
                const digits = r.intRangeAtMost(usize, 1, 30);
                for (room[2..][0..digits]) |*c| c.* = '0' + r.intRangeAtMost(u8, 0, 9);
                length = 2 + digits + (try std.fmt.bufPrint(room[2 + digits ..], "e{d}", .{r.intRangeAtMost(i32, -47, -37)})).len;
            },
            else => {
                // Near the largest float and 2^128.
                const near = "3402823567797336616375393954581425684480000";
                length = r.intRangeAtMost(usize, 30, near.len);
                @memcpy(room[0..length], near[0..length]);
                if (r.boolean()) room[length - 1] = '0' + r.intRangeAtMost(u8, 0, 9);
                length += (try std.fmt.bufPrint(room[length..], "e{d}", .{38 - @as(i32, @intCast(length)) + 1})).len;
            },
        }
        const text = room[0..length];
        const want = std.fmt.parseFloat(f32, text) catch unreachable;
        const got = rig.nb.ParseDouble(text.ptr, text.len, 10, single, &used);
        testing.expectEqual(@as(u32, @bitCast(want)), @as(u32, @bitCast(@as(f32, @floatCast(got))))) catch |failure| {
            std.debug.print("\"{s}\"\n", .{text});
            return failure;
        };
        try testing.expectEqual(text.len, used);
    }
    try rig.deinit();
}
