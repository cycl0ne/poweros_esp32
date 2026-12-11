// SPDX-License-Identifier: MIT
//! A double's value in decimal, every digit of it: what `%e`, `%f` and
//! `%g` print from.
//!
//! A finite double is a whole number below 2^53 times a power of two,
//! and so has a decimal expansion that ends: at most 309 digits before
//! the point, at most 1074 after it. `Decimal` holds that expansion
//! exactly, nine digits to a `u32` ("limb"), in an array with the
//! decimal point at a fixed place. The mantissa is put in as it is and
//! then doubled or halved, a few bits at a time, as often as the
//! exponent says - a multiplication or a division of each limb with a
//! carry, nothing more. A number has either a long whole part or a long
//! fraction, never both, so 164 limbs hold any double.
//!
//! Rounding to a place is then exact as well: what is cut off is looked
//! at whole, and a tie - which only a number that ends in a 5 right
//! there is - goes to the even digit, as IEEE 754's default rounding
//! has it and as other C libraries print. No memory is allocated and
//! nothing calls itself; a `Decimal` is under 700 bytes on the caller's
//! stack.

const std = @import("std");

/// What a limb counts up to: nine decimal digits.
const limb_base: u32 = 1_000_000_000;
/// Digits in a limb.
const limb_digits = 9;
/// The limb the fraction begins with: those before it are the whole
/// part. 35 limbs hold the largest double; a carry out of rounding
/// takes one more.
const point = 40;
/// Limbs in all: `point` for the whole part, 120 for the 1074 digits
/// the smallest double has after the point, and four to spare.
const size = point + 124;

const powers = [limb_digits + 1]u32{ 1, 10, 100, 1_000, 10_000, 100_000, 1_000_000, 10_000_000, 100_000_000, 1_000_000_000 };

/// A double's magnitude, digit for digit.
pub const Decimal = struct {
    /// The digits, nine to a limb, the most significant limb first;
    /// `limbs[point]` holds the first nine after the decimal point.
    /// Every limb outside `first` to `last` is 0.
    limbs: [size]u32,
    /// The first limb that is not 0.
    first: usize,
    /// One past the last limb that is not 0; `first` when the value is 0.
    last: usize,

    /// The magnitude of `value`, which is finite; its sign is left out.
    pub fn set(d: *Decimal, value: f64) void {
        const bits: u64 = @bitCast(value);
        const biased: i32 = @intCast((bits >> 52) & 0x7FF);
        var mantissa: u64 = bits & ((1 << 52) - 1);
        // The value is the mantissa times two to this power.
        var binary: i32 = -1074;
        if (biased != 0) {
            mantissa |= 1 << 52;
            binary = biased - 1075;
        }
        d.limbs = @splat(0);
        d.limbs[point - 2] = @intCast(mantissa / limb_base);
        d.limbs[point - 1] = @intCast(mantissa % limb_base);
        d.first = point - 2;
        d.last = point;
        d.trim();
        if (d.first == d.last) return;
        if (binary > 0) d.double(@intCast(binary)) else d.halve(@intCast(-binary));
        d.trim();
    }

    /// The value times 2^`bits`: each limb shifted, from the last to the
    /// first, what does not fit carried into the one before.
    fn double(d: *Decimal, bits: u32) void {
        var left = bits;
        while (left > 0) {
            // 29 bits at a time: a limb shifted that far and a carry
            // still fit 64 bits.
            const step: u6 = @intCast(@min(left, 29));
            var carry: u64 = 0;
            var i = d.last;
            while (i > d.first) {
                i -= 1;
                const wide = (@as(u64, d.limbs[i]) << step) + carry;
                d.limbs[i] = @intCast(wide % limb_base);
                carry = wide / limb_base;
            }
            if (carry != 0) {
                d.first -= 1;
                d.limbs[d.first] = @intCast(carry);
            }
            left -= step;
        }
    }

    /// The value divided by 2^`bits`: each limb shifted, from the first
    /// to the last, the bits that fall out carried into the one after.
    fn halve(d: *Decimal, bits: u32) void {
        var left = bits;
        while (left > 0) {
            // 9 bits at a time: 10^9 is 2^9 times a whole number, so
            // the bits that fall out of a limb are a whole number of
            // the next one's units.
            const step: u5 = @intCast(@min(left, 9));
            const mask = (@as(u32, 1) << step) - 1;
            const scale = limb_base >> step;
            var carry: u32 = 0;
            var i = d.first;
            while (i < d.last) : (i += 1) {
                const out = d.limbs[i] & mask;
                d.limbs[i] = (d.limbs[i] >> step) + carry;
                carry = out * scale;
            }
            if (carry != 0) {
                d.limbs[d.last] = carry;
                d.last += 1;
            }
            while (d.first < d.last and d.limbs[d.first] == 0) d.first += 1;
            left -= step;
        }
    }

    /// `first` and `last` drawn in to the limbs that are not 0.
    fn trim(d: *Decimal) void {
        while (d.last > d.first and d.limbs[d.last - 1] == 0) d.last -= 1;
        while (d.first < d.last and d.limbs[d.first] == 0) d.first += 1;
        if (d.first >= d.last) {
            d.first = point;
            d.last = point;
        }
    }

    /// Whether the value is 0.
    pub fn isZero(d: *const Decimal) bool {
        return d.first == d.last;
    }

    /// The power of ten the first digit that is not 0 stands for: 2 for
    /// 123.4, -3 for 0.0012. 0 for 0.
    pub fn exponent(d: *const Decimal) i32 {
        if (d.isZero()) return 0;
        return limb_digits * (position(point) - 1 - position(d.first)) + digitCount(d.limbs[d.first]) - 1;
    }

    /// The power of ten the last digit that is not 0 stands for: -1 for
    /// 123.4, 2 for 1200. 0 for 0.
    pub fn lowest(d: *const Decimal) i32 {
        if (d.isZero()) return 0;
        return limb_digits * (position(point) - position(d.last)) + zerosAtEnd(d.limbs[d.last - 1]);
    }

    /// The digit, 0 to 9, that stands for ten to the `power`: 0 for the
    /// ones, -1 for the tenths.
    pub fn digit(d: *const Decimal, power: i32) u8 {
        const index = position(point) - 1 - @divFloor(power, limb_digits);
        if (index < position(d.first) or index >= position(d.last)) return 0;
        const within: usize = @intCast(@mod(power, limb_digits));
        return @intCast(d.limbs[@intCast(index)] / powers[within] % 10);
    }

    /// The value rounded to the digit that stands for ten to the
    /// `power`: every digit below it becomes 0. To the nearest, and a
    /// tie to the even digit.
    pub fn round(d: *Decimal, power: i64) void {
        if (d.isZero() or power <= d.lowest()) return;
        // Above the array's first limb nothing is left to keep, and no
        // double is half of such a unit.
        const index = position(point) - 1 - @divFloor(power, limb_digits);
        if (index < 1) {
            d.limbs = @splat(0);
            d.trim();
            return;
        }
        const i: usize = @intCast(index);
        const within: usize = @intCast(@mod(power, limb_digits));
        const unit = powers[within];
        // What is cut off: the limb's digits below the unit, and every
        // limb after it. `last` is past a limb that is not 0, so limbs
        // after this one say there is more.
        const cut = d.limbs[i] % unit;
        const more = i + 1 < d.last;
        const kept_odd = d.limbs[i] / unit % 2 == 1;
        const up = if (within == 0) blk: {
            // The unit is this limb's last digit: half of it is half a
            // limb of the next.
            const next = if (more) d.limbs[i + 1] else 0;
            const half = limb_base / 2;
            if (next != half) break :blk next > half;
            break :blk i + 2 < d.last or kept_odd;
        } else blk: {
            const half = unit / 2;
            if (cut != half) break :blk cut > half;
            break :blk more or kept_odd;
        };
        d.limbs[i] -= cut;
        var j = i + 1;
        while (j < d.last) : (j += 1) d.limbs[j] = 0;
        var top = i;
        if (up) {
            d.limbs[top] += unit;
            while (d.limbs[top] >= limb_base) {
                d.limbs[top] -= limb_base;
                top -= 1;
                d.limbs[top] += 1;
            }
        }
        d.first = @min(d.first, top);
        d.last = i + 1;
        d.trim();
    }
};

/// A limb's index as a number that may be subtracted from.
fn position(index: usize) i32 {
    return @intCast(index);
}

/// How many digits a limb that is not 0 has.
fn digitCount(limb: u32) i32 {
    var count: i32 = 1;
    while (count < limb_digits and limb >= powers[@intCast(count)]) count += 1;
    return count;
}

/// How many zeros a limb that is not 0 ends in.
fn zerosAtEnd(limb: u32) i32 {
    var count: i32 = 0;
    var rest = limb;
    while (rest % 10 == 0) : (rest /= 10) count += 1;
    return count;
}
