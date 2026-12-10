// SPDX-License-Identifier: MIT
//! What each radix from 2 to 36 needs, in both directions: how many of
//! its digits a 32-bit limb holds and that power of it, how many digits a
//! double and a float need at most, how many a text is read to, where
//! its exponents overflow and underflow, and a quick floor(x /
//! log2(radix)). Every table is indexed by `radix - 2`.

/// The largest radix.
pub const max_radix = 36;

/// How many digits of the radix a 32-bit limb holds whole.
pub const digits_per_limb = [max_radix - 1]u8{
    32, 20, 16, 13, 12, 11, 10, 10, 9, 9, 8, 8, 8, 8, 8, 7, 7, 7, 7, 7, 7, 7, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6,
};

/// The radix to the power `digits_per_limb`; 0 where that is 2^32.
pub const limb_base = [max_radix - 1]u32{
    0x00000000, 0xcfd41b91, 0x00000000, 0x48c27395,
    0x81bf1000, 0x75db9c97, 0x40000000, 0xcfd41b91,
    0x3b9aca00, 0x8c8b6d2b, 0x19a10000, 0x309f1021,
    0x57f6c100, 0x98c29b81, 0x00000000, 0x18754571,
    0x247dbc80, 0x3547667b, 0x4c4b4000, 0x6b5a6e1d,
    0x94ace180, 0xcaf18367, 0x0b640000, 0x0e8d4a51,
    0x1269ae40, 0x17179149, 0x1cb91000, 0x23744899,
    0x2b73a840, 0x34e63b41, 0x40000000, 0x4cfa3cc1,
    0x5c13d840, 0x6d91b519, 0x81bf1000,
};

/// The most digits a double needs to be read back as itself:
/// 1 + ceil(53 / log2(radix)), more than enough for a power of two.
pub const shortest_max_digits = [max_radix - 1]u8{
    54, 35, 28, 24, 22, 20, 19, 18, 17, 17, 16, 16, 15, 15, 15, 14, 14, 14, 14, 14, 13, 13, 13, 13, 13, 13, 13, 12, 12, 12, 12, 12, 12, 12, 12,
};

/// The most digits a float needs to be read back as itself:
/// 1 + ceil(24 / log2(radix)).
pub const shortest_max_digits_single = [max_radix - 1]u8{
    25, 17, 13, 12, 11, 10, 9, 9, 9, 8, 8, 8, 8, 8, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 6, 6, 6, 6, 6, 6, 6, 6, 6,
};

/// How many significant digits a text is read to: 64 bits' worth in a
/// power of two, read exactly - a digit past them only says the number
/// is above what they hold -, 128 bits' worth in any other radix.
pub const read_max_digits = [max_radix - 1]u8{
    64, 80, 32, 55, 49, 45, 21, 40, 38, 37, 35, 34, 33, 32, 16, 31, 30, 30, 29, 29, 28, 28, 27, 27, 27, 26, 26, 26, 26, 25, 12, 25, 25, 24, 24,
};

/// A number of radix^`max_exponent` or more is past every double:
/// ceil(1024 / log2(radix)).
pub const max_exponent = [max_radix - 1]i16{
    1024, 647, 512, 442, 397, 365, 342, 324,
    309,  297, 286, 277, 269, 263, 256, 251,
    246,  242, 237, 234, 230, 227, 224, 221,
    218,  216, 214, 211, 209, 207, 205, 203,
    202,  200, 199,
};

/// A number of radix^`min_exponent` or less is below half the smallest
/// double: floor(-1075 / log2(radix)).
pub const min_exponent = [max_radix - 1]i16{
    -1075, -679, -538, -463, -416, -383, -359, -340,
    -324,  -311, -300, -291, -283, -276, -269, -263,
    -258,  -254, -249, -245, -242, -238, -235, -232,
    -229,  -227, -224, -222, -220, -217, -215, -214,
    -212,  -210, -208,
};

/// round(2^24 / log2(radix)); 0 for a power of two, which is divided
/// exactly instead.
const log2_reciprocal = [max_radix - 1]u32{
    0x000000, 0xa1849d, 0x000000, 0x6e40d2,
    0x6308c9, 0x5b3065, 0x000000, 0x50c24e,
    0x4d104d, 0x4a0027, 0x4768ce, 0x452e54,
    0x433d00, 0x418677, 0x000000, 0x3ea16b,
    0x3d645a, 0x3c43c2, 0x3b3b9a, 0x3a4899,
    0x39680b, 0x3897b3, 0x37d5af, 0x372069,
    0x367686, 0x35d6df, 0x354072, 0x34b261,
    0x342bea, 0x33ac62, 0x000000, 0x32bfd9,
    0x3251dd, 0x31e8d6, 0x318465,
};

/// floor(`value` / log2(`radix`)), for `value` from -2048 to 2047.
pub fn floorOverLog2(value: i32, radix: u32) i32 {
    if (radix & (radix - 1) == 0) {
        const radix_bits: i32 = @intCast(31 - @clz(radix));
        return @divFloor(value, radix_bits);
    }
    const product = @as(i64, value) * log2_reciprocal[radix - 2];
    return @intCast(product >> 24);
}

/// A byte's value as a digit: `0`-`9`, then `a`-`z` or `A`-`Z` from 10;
/// 36 for any other byte.
pub fn digitOf(byte: u8) u32 {
    return switch (byte) {
        '0'...'9' => byte - '0',
        'A'...'Z' => byte - 'A' + 10,
        'a'...'z' => byte - 'a' + 10,
        else => max_radix,
    };
}

/// A digit's character: `0`-`9`, then `a`-`z`.
pub fn characterOf(digit: u32) u8 {
    const value: u8 = @intCast(digit);
    return if (value < 10) '0' + value else 'a' + value - 10;
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;

test "floor(x / log2(radix)) the quick way agrees with the slow one over its whole range" {
    var radix: u32 = 2;
    while (radix <= max_radix) : (radix += 1) {
        var value: i32 = -2048;
        while (value <= 2047) : (value += 1) {
            const exact: i32 = @intFromFloat(@floor(@as(f64, @floatFromInt(value)) / std.math.log2(@as(f64, @floatFromInt(radix)))));
            try testing.expectEqual(exact, floorOverLog2(value, radix));
        }
    }
}

test "the most digits a double and a float need: 1 + ceil(bits / log2(radix))" {
    var radix: u32 = 2;
    while (radix <= max_radix) : (radix += 1) {
        const log2 = std.math.log2(@as(f64, @floatFromInt(radix)));
        try testing.expectEqual(@as(u8, @intFromFloat(1 + @ceil(53 / log2))), shortest_max_digits[radix - 2]);
        try testing.expectEqual(@as(u8, @intFromFloat(1 + @ceil(24 / log2))), shortest_max_digits_single[radix - 2]);
    }
}

test "each limb base is the radix to the power of its digits per limb" {
    var radix: u32 = 2;
    while (radix <= max_radix) : (radix += 1) {
        var power: u64 = 1;
        for (0..digits_per_limb[radix - 2]) |_| power *= radix;
        try testing.expectEqual(@as(u32, @truncate(power)), limb_base[radix - 2]);
        try testing.expect(power <= 1 << 32);
        try testing.expect(power * radix > 1 << 32);
    }
}
