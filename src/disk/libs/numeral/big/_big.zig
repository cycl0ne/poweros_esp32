// SPDX-License-Identifier: MIT
//! Whole numbers of any size in 32-bit limbs, the lowest first, as both
//! directions need them: multiplied and divided by a limb, shifted and
//! rounded by a number of bits, and the two steps every conversion is
//! made of - a number times a power of the radix (`mulPow`), and a
//! number rounded to the 53 bits of a double or the 24 of a float
//! (`roundToFloat`).
//!
//! A division by a limb is a multiplication by its reciprocal, the
//! divisor shifted until its top bit is set (`inverseOf`,
//! `divideNormalized`); powers of 5 up to 5^13 have theirs in a table.
//! The numbers live in the caller's room - a few hundred bytes on its
//! stack -, which holds the largest any conversion makes.

const _radix = @import("../radix/_radix.zig");

pub const Limb = u32;
pub const limb_bits = 32;

/// sum(tab[i] * 2^(32 * i)) for i below `len`, at least 1; `tab` is the
/// room, and holds what any step on the number writes.
pub const Big = struct {
    len: usize,
    tab: []Limb,

    pub fn setU64(big: *Big, value: u64) void {
        big.tab[0] = @truncate(value);
        big.tab[1] = @truncate(value >> limb_bits);
        big.len = if (big.tab[1] == 0) 1 else 2;
    }

    /// The low 64 bits.
    pub fn getU64(big: *const Big) u64 {
        if (big.len == 1) return big.tab[0];
        return big.tab[0] | @as(u64, big.tab[1]) << limb_bits;
    }

    pub fn isZero(big: *const Big) bool {
        return big.len == 1 and big.tab[0] == 0;
    }

    /// The zero limbs on top dropped.
    pub fn trim(big: *Big) void {
        while (big.len > 1 and big.tab[big.len - 1] == 0) big.len -= 1;
    }

    /// The place of the highest bit set; -1 for zero.
    pub fn floorLog2(big: *const Big) i32 {
        const top = big.tab[big.len - 1];
        if (top == 0) return -1;
        return @as(i32, @intCast(big.len * limb_bits)) - 1 - @clz(top);
    }

    /// Bit `place`, 0 the lowest.
    fn bitAt(big: *const Big, place: u32) u1 {
        const limb = place / limb_bits;
        if (limb >= big.len) return 0;
        return @truncate(big.tab[limb] >> @intCast(place % limb_bits));
    }

    /// The number times `factor`, plus `addend`, below `factor`.
    pub fn mulAdd(big: *Big, factor: Limb, addend: Limb) void {
        big.tab[big.len] = mulLimb(big.tab, big.len, factor, addend);
        big.len += 1;
        big.trim();
    }
};

/// A binary format a number is rounded to: a double or a float.
pub const Float = struct {
    /// The bits of its mantissa, the one before the point counted.
    bits: i32,
    /// e such that its smallest normal number is 2^(e - 1).
    lowest_normal: i32,
    /// e such that its numbers lie below 2^e.
    max_exponent: i32,
};

/// A double: 53 bits, from 2^-1022 to below 2^1024.
pub const double: Float = .{ .bits = 53, .lowest_normal = -1021, .max_exponent = 1024 };

/// A float: 24 bits, from 2^-126 to below 2^128.
pub const single: Float = .{ .bits = 24, .lowest_normal = -125, .max_exponent = 128 };

/// How a number is rounded to fewer bits or digits.
pub const Rounding = enum {
    /// To the nearer; on a tie, to the even one.
    nearest_even,
    /// To the nearer; on a tie, away from zero.
    nearest_away,
    /// Toward zero: what is cut off is dropped.
    toward_zero,
};

/// `tab[0..count]` plus `addend`; the carry out of the top.
fn addLimb(tab: []Limb, count: usize, addend: Limb) Limb {
    var carry = addend;
    for (tab[0..count]) |*limb| {
        if (carry == 0) break;
        const sum = limb.* +% carry;
        carry = @intFromBool(sum < carry);
        limb.* = sum;
    }
    return carry;
}

/// `tab[0..count]` times `factor` plus `low`, in place; the limb that
/// carries out of the top.
fn mulLimb(tab: []Limb, count: usize, factor: Limb, low: Limb) Limb {
    var carry = low;
    for (tab[0..count]) |*limb| {
        const product = @as(u64, limb.*) * factor + carry;
        limb.* = @truncate(product);
        carry = @truncate(product >> limb_bits);
    }
    return carry;
}

/// `tab[0..count]` divided by `divisor`, in place, from `remainder`
/// above it; the remainder.
pub fn divideLimb(tab: []Limb, count: usize, divisor: Limb, remainder: Limb) Limb {
    var left = remainder;
    var index = count;
    while (index > 0) {
        index -= 1;
        const wide = @as(u64, left) << limb_bits | tab[index];
        tab[index] = @truncate(wide / divisor);
        left = @truncate(wide % divisor);
    }
    return left;
}

/// floor((2^64 - 1) / divisor) - 2^32: the reciprocal of a divisor with
/// its top bit set, for `divideNormalized`.
fn inverseOf(divisor: Limb) Limb {
    const high: u64 = ~divisor;
    return @truncate((high << limb_bits | 0xFFFF_FFFF) / divisor);
}

/// (`high` * 2^32 + `low`) / `divisor`, `high` below `divisor`, by its
/// reciprocal `inverse`; the remainder into `remainder`.
fn divideNormalized(remainder: *Limb, high: Limb, low: Limb, divisor: Limb, inverse: Limb) Limb {
    const low_top: Limb = @bitCast(@as(i32, @bitCast(low)) >> (limb_bits - 1));
    const adjusted = low +% (low_top & divisor);
    var wide = @as(u64, inverse) * (high -% low_top) + adjusted;
    var quotient = @as(Limb, @truncate(wide >> limb_bits)) +% high;
    // What is left, the quotient put right so it lies from 0 to the
    // divisor less one.
    wide = (@as(u64, high) << limb_bits | low) -% @as(u64, quotient) * divisor -% divisor;
    const top: Limb = @truncate(wide >> limb_bits);
    quotient +%= 1 +% top;
    remainder.* = @as(Limb, @truncate(wide)) +% (top & divisor);
    return quotient;
}

/// `tab[0..count]` shifted right by `shift`, 1 to 31, `high` coming in
/// from above; the bits shifted out.
fn shiftRight(tab: []Limb, count: usize, shift: u5, high: Limb) Limb {
    var above = high;
    var index = count;
    while (index > 0) {
        index -= 1;
        const limb = tab[index];
        tab[index] = limb >> shift | above << @intCast(limb_bits - @as(u32, shift));
        above = limb;
    }
    return above & ((@as(Limb, 1) << shift) - 1);
}

/// `tab[0..count]` shifted left by `shift`, 1 to 31, `low` coming in
/// from below; the bits shifted out of the top.
fn shiftLeft(tab: []Limb, count: usize, shift: u5, low: Limb) Limb {
    var below = low;
    for (tab[0..count]) |*limb| {
        const value = limb.*;
        limb.* = value << shift | below;
        below = value >> @intCast(limb_bits - @as(u32, shift));
    }
    return below;
}

/// `tab[0..count]` divided by `divisor` << `shift` - a divisor whose top
/// bit the shift sets, `inverse` its reciprocal -, in place; the
/// remainder.
noinline fn divideByNormalized(tab: []Limb, count: usize, divisor: Limb, inverse: Limb, shift: u5) Limb {
    var remainder: Limb = 0;
    if (shift != 0) remainder = shiftLeft(tab, count, shift, 0);
    var index = count;
    while (index > 0) {
        index -= 1;
        tab[index] = divideNormalized(&remainder, remainder, tab[index], divisor, inverse);
    }
    return remainder >> shift;
}

/// 5^1 to 5^17, the low 32 bits.
const pow5_low = [17]u32{
    0x00000005, 0x00000019, 0x0000007d, 0x00000271,
    0x00000c35, 0x00003d09, 0x0001312d, 0x0005f5e1,
    0x001dcd65, 0x009502f9, 0x02e90edd, 0x0e8d4a51,
    0x48c27395, 0x6bcc41e9, 0x1afd498d, 0x86f26fc1,
    0xa2bc2ec5,
};

/// 5^14 to 5^17, the bits above the low 32.
const pow5_high = [4]u8{ 0x01, 0x07, 0x23, 0xb1 };

/// The reciprocals of 5^1 to 5^13, each shifted until its top bit is set.
const pow5_inverse = [13]u32{
    0x99999999, 0x47ae147a, 0x0624dd2f, 0xa36e2eb1,
    0x4f8b588e, 0x0c6f7a0b, 0xad7f29ab, 0x5798ee23,
    0x12e0be82, 0xb7cdfd9d, 0x5fd7fe17, 0x19799812,
    0xc25c2684,
};

/// `base` to the power `exponent`, the low 64 bits.
pub fn pow(base: u32, exponent: u32) u64 {
    if (exponent == 0) return 1;
    if (exponent == 1) return base;
    if ((base == 5 or base == 10) and exponent <= 17) {
        var result: u64 = pow5_low[exponent - 1];
        if (exponent >= 14) result |= @as(u64, pow5_high[exponent - 14]) << 32;
        if (base == 10) result <<= @intCast(exponent);
        return result;
    }
    var result: u64 = base;
    var bit: i32 = 30 - @as(i32, @clz(exponent));
    while (bit >= 0) : (bit -= 1) {
        result *%= result;
        if ((exponent >> @intCast(bit)) & 1 != 0) result *%= base;
    }
    return result;
}

/// `base` to the power `exponent`, which fits 32 bits, shifted until its
/// top bit is set: the shift into `shift`, its reciprocal into `inverse`.
fn powNormalized(inverse: *Limb, shift: *u5, base: u32, exponent: u32) Limb {
    if (base == 5 and exponent >= 1 and exponent <= 13) {
        const power = pow5_low[exponent - 1];
        shift.* = @intCast(@clz(power));
        inverse.* = pow5_inverse[exponent - 1];
        return power << shift.*;
    }
    const power: Limb = @truncate(pow(base, exponent));
    shift.* = @intCast(@clz(power));
    const normalized = power << shift.*;
    inverse.* = inverseOf(normalized);
    return normalized;
}

/// round(`big` / 2^`shift`); `shift` below 0 shifts left.
pub fn shiftRound(big: *Big, shift: i32, rounding: Rounding) void {
    if (shift == 0) return;
    if (shift < 0) {
        const bits: u32 = @intCast(-shift);
        const limbs = bits / limb_bits;
        const rest: u5 = @intCast(bits % limb_bits);
        if (rest != 0) {
            big.tab[big.len] = shiftLeft(big.tab, big.len, rest, 0);
            big.len += 1;
            big.trim();
        }
        if (limbs > 0) {
            var index = big.len;
            while (index > 0) {
                index -= 1;
                big.tab[index + limbs] = big.tab[index];
            }
            @memset(big.tab[0..limbs], 0);
            big.len += limbs;
        }
        return;
    }
    const bits: u32 = @intCast(shift);
    const add_one: u1 = switch (rounding) {
        .toward_zero => 0,
        .nearest_even, .nearest_away => up: {
            if (big.bitAt(bits - 1) == 0) break :up 0;
            if (rounding == .nearest_away) break :up 1;
            // Above half when any bit below the half bit is set; on
            // the half, to the even one.
            var below: Limb = 0;
            if (bits >= 2) {
                const place = bits - 1;
                const limbs = place / limb_bits;
                for (big.tab[0..@min(limbs, big.len)]) |limb| below |= limb;
                if (limbs < big.len) below |= big.tab[limbs] & ((@as(Limb, 1) << @intCast(place % limb_bits)) - 1);
            }
            if (below != 0) break :up 1;
            break :up big.bitAt(bits);
        },
    };
    const limbs = bits / limb_bits;
    const rest: u5 = @intCast(bits % limb_bits);
    if (limbs >= big.len) {
        big.len = 1;
        big.tab[0] = add_one;
        return;
    }
    if (limbs > 0) {
        big.len -= limbs;
        for (0..big.len) |index| big.tab[index] = big.tab[index + limbs];
    }
    if (rest != 0) {
        _ = shiftRight(big.tab, big.len, rest, 0);
        big.trim();
    }
    if (add_one != 0) {
        const carry = addLimb(big.tab, big.len, 1);
        if (carry != 0) {
            big.tab[big.len] = carry;
            big.len += 1;
        }
    }
}

/// -1, 0 or 1 as `first` is below, equal to or above `second`.
pub fn compare(first: *const Big, second: *const Big) i32 {
    if (first.len != second.len) return if (first.len < second.len) -1 else 1;
    var index = first.len;
    while (index > 0) {
        index -= 1;
        if (first.tab[index] != second.tab[index]) return if (first.tab[index] < second.tab[index]) -1 else 1;
    }
    return 0;
}

/// `big` made `big` * (`radix_odd` * 2^`radix_shift`)^`power` * 2^-offset,
/// the offset answered; `power` may be below 0. Dividing, `big` is first
/// shifted far enough left that the quotient keeps at least
/// `bits_wanted` bits - or, `whole`, that it keeps two bits below the
/// point 2^`bits_wanted` -, and a remainder sets its lowest bit, so that
/// rounding it later rounds the exact quotient.
pub fn mulPow(big: *Big, radix_odd: u32, radix_shift: u5, power: i32, whole: bool, bits_wanted: i32) i32 {
    var offset: i32 = -power * radix_shift;
    if (radix_odd == 1) return offset;
    const per_limb: i32 = _radix.digits_per_limb[radix_odd - 2];
    if (power >= 0) {
        var left = power;
        var factor: Limb = 0;
        var factor_digits: i32 = 0;
        while (left != 0) {
            const digits = @min(left, per_limb);
            if (digits != factor_digits) {
                factor = @truncate(pow(radix_odd, @intCast(digits)));
                factor_digits = digits;
            }
            big.mulAdd(factor, 0);
            left -= digits;
        }
        return offset;
    }
    var left = -power;
    // The limbs the quotient may lose, at most.
    const limbs = @divTrunc(left + per_limb - 1, per_limb);
    offset += limbs * limb_bits;
    const extra_bits = if (!whole)
        @max(bits_wanted - big.floorLog2(), 0)
    else
        @max(2 + bits_wanted - offset, 0);
    offset += extra_bits;
    shiftRound(big, -(limbs * limb_bits + extra_bits), .toward_zero);
    var divisor: Limb = 0;
    var inverse: Limb = 0;
    var shift: u5 = 0;
    var divisor_digits: i32 = 0;
    var remainders: Limb = 0;
    while (left != 0) {
        const digits = @min(left, per_limb);
        if (digits != divisor_digits) {
            divisor = powNormalized(&inverse, &shift, radix_odd, @intCast(digits));
            divisor_digits = digits;
        }
        remainders |= divideByNormalized(big.tab, big.len, divisor, inverse, shift);
        big.trim();
        left -= digits;
    }
    big.tab[0] |= @intFromBool(remainders != 0);
    return offset;
}

/// `result` made round(`mantissa` * 2^`exponent` * radix^`power`), the
/// radix `radix_odd` * 2^`radix_shift`.
pub fn mulPowRound(result: *Big, mantissa: u64, exponent: i32, radix_odd: u32, radix_shift: u5, power: i32, rounding: Rounding) void {
    result.setU64(mantissa);
    const offset = mulPow(result, radix_odd, radix_shift, power, true, exponent);
    shiftRound(result, -exponent + offset, rounding);
}

/// round(`big` * 2^-`offset`) to the bits of `float` - a double's 53,
/// a float's 24, fewer where it is subnormal -: the mantissa, from 2^52
/// to 2^53 less one, the bits past the format's 0, or 0; and into
/// `exponent` e such that the number is mantissa * 2^(e - 53). A float
/// so is in the form of the double it widens to. `big` is used up.
pub fn roundToFloat(exponent: *i32, big: *Big, offset: i32, float: Float, rounding: Rounding) u64 {
    if (big.isZero()) {
        exponent.* = 0;
        return 0;
    }
    var power = big.floorLog2() + 1 - offset;
    // A subnormal keeps fewer bits, the fewer the smaller it is.
    const precision: i32 = if (power < float.lowest_normal) float.bits - (float.lowest_normal - power) else float.bits;
    shiftRound(big, power + offset - precision, rounding);
    var mantissa = big.getU64();
    if (precision <= 0) {
        // Below every subnormal's bits: 0, or 1 rounded up into the
        // smallest's place.
        mantissa = if (mantissa != 0) @as(u64, 1) << 53 else 0;
    } else mantissa <<= @intCast(53 - precision);
    // Rounding carried into a bit more.
    if (mantissa >= @as(u64, 1) << 53) {
        mantissa >>= 1;
        power += 1;
    }
    exponent.* = power;
    return mantissa;
}

/// (mantissa, e), mantissa * 2^(e - 53) = round(`big` * radix^`power`)
/// to the bits of `float` (`roundToFloat`), the radix `radix_odd` *
/// 2^`radix_shift`; with `halved`, `big` is twice the number. `big` is
/// used up.
pub fn mulPowRoundToFloat(exponent: *i32, big: *Big, radix_odd: u32, radix_shift: u5, power: i32, halved: bool, float: Float, rounding: Rounding) u64 {
    const offset = mulPow(big, radix_odd, radix_shift, power, false, 55);
    return roundToFloat(exponent, big, offset + @intFromBool(halved), float, rounding);
}
