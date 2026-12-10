// SPDX-License-Identifier: MIT
//! Text written into a caller's buffer of a given size - as much as fits
//! before a NUL - with every byte counted, fitted or not, so that
//! `FormatDouble` and `FormatInteger` answer the length the whole takes
//! and a caller can ask with no buffer first; the digits of a large
//! number put down from its top, a point among them; and those of a
//! whole number of 64 bits.

const _big = @import("../big/_big.zig");
const _radix = @import("../radix/_radix.zig");
const Big = _big.Big;
const Limb = _big.Limb;

pub const Output = struct {
    into: ?[*]u8,
    size: usize,
    /// The bytes written so far, the ones past the buffer counted too.
    len: usize = 0,

    pub fn putByte(out: *Output, byte: u8) void {
        if (out.into) |into| {
            if (out.len + 1 < out.size) into[out.len] = byte;
        }
        out.len += 1;
    }

    pub fn put(out: *Output, bytes: []const u8) void {
        for (bytes) |byte| out.putByte(byte);
    }

    pub fn putZeros(out: *Output, count: u32) void {
        for (0..count) |_| out.putByte('0');
    }

    /// The NUL after what fitted; the length the whole takes.
    pub fn finish(out: *Output) usize {
        const into = out.into orelse return out.len;
        if (out.size == 0) return out.len;
        into[@min(out.len, out.size - 1)] = 0;
        return out.len;
    }
};

/// The most limbs of digits a number is written in: NUMERALF_FRACTION's
/// 101 digits after the point and 309 before it, 9 to a limb in radix 10.
const chunk_max = 48;

/// The `count` lowest digits of `big` in `radix`, from the top, a point
/// before digit `dot` unless that is `count`; with `drop_zero` the first
/// digit is left out where it is 0. `big` is used up.
pub fn putDigits(out: *Output, big: *Big, radix: u32, count: u32, dot: u32, drop_zero: bool) void {
    var chunks: [chunk_max]Limb = undefined;
    const per_limb: u32 = _radix.digits_per_limb[radix - 2];
    const chunk_count = (count + per_limb - 1) / per_limb;
    // Cut into limbs of digits, the lowest first.
    if (radix & (radix - 1) == 0) {
        const radix_bits: u32 = 31 - @clz(radix);
        for (chunks[0..chunk_count], 0..) |*chunk, index| {
            chunk.* = big.tab[0];
            if (index + 1 < chunk_count) _big.shiftRound(big, @intCast(per_limb * radix_bits), .toward_zero);
        }
    } else {
        for (chunks[0..chunk_count]) |*chunk| {
            chunk.* = _big.divideLimb(big.tab, big.len, _radix.limb_base[radix - 2], 0);
            big.trim();
        }
    }
    var place: u32 = 0;
    var index = chunk_count;
    while (index > 0) {
        index -= 1;
        const digits = if (index == chunk_count - 1) count - index * per_limb else per_limb;
        var text: [32]u8 = undefined;
        var value = chunks[index];
        var at = digits;
        while (at > 0) {
            at -= 1;
            text[at] = _radix.characterOf(value % radix);
            value /= radix;
        }
        for (text[0..digits]) |character| {
            if (place == dot and dot != count) out.putByte('.');
            if (!(place == 0 and drop_zero and character == '0')) out.putByte(character);
            place += 1;
        }
    }
}

/// A whole number's digits in `radix`, from the highest, no leading
/// zeros. A power of two is taken apart by shifts; in another radix a
/// limb's worth of digits is cut off the top by a 64-bit division while
/// the number is past 32 bits - twice at the most - and the rest is
/// worked in 32 bits.
pub fn putWhole(out: *Output, whole: u64, radix: u32) void {
    var text: [64]u8 = undefined;
    var at: usize = text.len;
    if (radix & (radix - 1) == 0) {
        const radix_bits: u6 = @intCast(@ctz(radix));
        var left = whole;
        while (true) {
            at -= 1;
            text[at] = _radix.characterOf(@intCast(left & (radix - 1)));
            left >>= radix_bits;
            if (left == 0) break;
        }
    } else {
        const per_limb = _radix.digits_per_limb[radix - 2];
        const limb_base: u64 = _radix.limb_base[radix - 2];
        var left = whole;
        while (left > 0xFFFF_FFFF) {
            var low: u32 = @intCast(left % limb_base);
            left /= limb_base;
            for (0..per_limb) |_| {
                at -= 1;
                text[at] = _radix.characterOf(low % radix);
                low /= radix;
            }
        }
        var small: u32 = @intCast(left);
        while (true) {
            at -= 1;
            text[at] = _radix.characterOf(small % radix);
            small /= radix;
            if (small == 0) break;
        }
    }
    out.put(text[at..]);
}
