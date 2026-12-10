// SPDX-License-Identifier: MIT
//! ParseDouble: the double nearest the number a text starts with, or
//! the float nearest it.

const std = @import("std");
const sdk = @import("sdk");
const numeral = sdk.numeral;
const NumeralBase = @import("../numeral_base.zig").NumeralBase;
const _big = @import("../big/_big.zig");
const _radix = @import("../radix/_radix.zig");
const Big = _big.Big;
const Limb = _big.Limb;

/// Reads the number a text starts with, as the double nearest it - or
/// the float nearest it, widened to a double.
///
/// SYNOPSIS:
/// ```zig
/// fn ParseDouble(base: *NumeralBase, text: [*]const u8, length: usize, radix: u32, flags: u32, used: ?*usize) f64
/// ```
///
/// SINCE: 1.0. LVO -24.
///
/// INPUTS:
/// - `text`, `length`: the text; it needs no NUL at its end, and a NUL
///   in it ends the number.
/// - `radix`: 2 to 36, or 0 for 10 with the prefixes `flags` allow.
/// - `flags`: `NUMERALPF_INTEGER`, `NUMERALPF_PREFIXES`,
///   `NUMERALPF_LEGACYOCTAL`, `NUMERALPF_UNDERSCORES` and
///   `NUMERALPF_SINGLE` (since 1.3).
/// - `used`: where the bytes the number takes are written; null where
///   they are not wanted.
///
/// RESULT:
/// The double nearest the number, a tie to the even one - with
/// `NUMERALPF_SINGLE` the float nearest it, a tie to the even one,
/// widened to a double; NaN, with 0 in `used`, when the text starts with
/// no number or `radix` is none of the above.
///
/// BEHAVIOR:
/// The number is read from the first byte - white space before it is no
/// number:
///
/// - A sign, `+` or `-`.
/// - With a radix of 0, `0x` or `0X` before hex digits, and with
///   `NUMERALPF_PREFIXES` `0o` before octal and `0b` before binary ones;
///   `0x` is also passed over with a radix of 16. A prefix must be
///   followed by a digit of its radix. With `NUMERALPF_LEGACYOCTAL` a
///   0 before digits from 0 to 7 alone makes them octal.
/// - Digits of the radix - `0`-`9`, then `a`-`z` or `A`-`Z` from 10 -,
///   with a point among them or before them; `5.` and `.5` are numbers,
///   `.` alone is none. With `NUMERALPF_UNDERSCORES` a `_` between two
///   digits is passed over.
/// - An exponent, in radix 10 after `e` or `E`, in another after `@`,
///   and in radix 2, 4, 8 and 16 also after `p` or `P` as an exponent of
///   2: an optional sign and decimal digits. Where no digit follows the
///   letter and its sign, the number ends before the letter.
/// - Instead of all that, `Infinity`.
///
/// `NUMERALPF_INTEGER` reads no point, no exponent and no `Infinity`.
/// The number ends at the first byte that continues none of these, and
/// `used` says where. Past the largest double it is an infinity, below
/// half the smallest one zero, each with the number's sign.
///
/// The result is the double nearest the exact value of every digit, in
/// radix 10 and in the powers of two. In the other radices the digits
/// after the first 128 bits' worth only count as being there.
///
/// `NUMERALPF_SINGLE` reads the same text, and rounds its exact value
/// once to a float's 24 bits (fewer below 2^-126): not the double
/// nearest it rounded again, which goes wrong where that double lies
/// halfway between two floats and the text does not
/// (`3.4028235677973366e38`, just below halfway between the largest
/// float and 2^128, is the largest float, though the double nearest it
/// is that halfway point). From halfway past the largest float on - the
/// tie to the even one - it is an infinity, at half the smallest float
/// (2^-150) or below it zero. The float is handed back as the double it
/// widens to, which a cast to f32 takes as it is.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it allocates nothing.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Everything is the caller's; nothing is kept.
///
/// NOTES:
/// It takes up to 1 KiB of the caller's stack: 640 bytes on the
/// ESP32-P4, 1000 on 64-bit RISC-V. A decimal number of more than 38
/// significant digits takes 800 bytes more: such a number is read a
/// second time, to 800 digits.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FormatDouble`
///
/// EXAMPLES:
/// ```zig
/// var used: usize = 0;
/// const width = nb.ParseDouble("12.5px", 6, 10, 0, &used);
/// // 12.5, used 4
/// const mask = nb.ParseDouble("0xff", 4, 0, 0, null);
/// // 255
/// const million = nb.ParseDouble("1_000_000", 9, 10, numeral.NUMERALPF_UNDERSCORES, null);
/// // 1000000
/// const tenth: f32 = @floatCast(nb.ParseDouble("0.1", 3, 10, numeral.NUMERALPF_SINGLE, null));
/// // 0.1 as a float: 0.100000001490116119384765625
/// ```
pub fn ParseDouble(_: *NumeralBase, text: [*]const u8, length: usize, radix: u32, flags: u32, used: ?*usize) f64 {
    const source: Text = .{ .bytes = text, .length = length };
    var reading: Reading = .{};
    if (radix == 1 or radix > _radix.max_radix) {
        reading.value = nan;
    } else {
        var room: [short_limbs]Limb = undefined;
        reading = read(source, radix, flags, &room, false);
        if (reading.cut) reading = readLong(source, radix, flags);
    }
    if (used) |place| place.* = reading.used;
    return reading.value;
}

/// The room a number is read into: its 38 digits, or 128 bits' worth in
/// another radix, times radix^-679 at the most, as divided.
const short_limbs = 53;

/// The most significant digits a decimal number is read to the second
/// time: more than the 767 of the longest number halfway between two
/// doubles, so that a digit past them only decides a tie.
const long_digits = 800;

/// The room for that: its 800 digits, twice and one more, divided by
/// 10^1123 at the most.
const long_limbs = 177;

/// A decimal number of more digits than the first reading keeps, read
/// again to 800 of them; out of line, so that its room is on the stack
/// only then.
noinline fn readLong(source: Text, radix: u32, flags: u32) Reading {
    var room: [long_limbs]Limb = undefined;
    return read(source, radix, flags, &room, true);
}

const Text = struct {
    bytes: [*]const u8,
    length: usize,

    /// The byte at `index`; 0 past the end.
    fn byte(text: Text, index: usize) u8 {
        return if (index < text.length) text.bytes[index] else 0;
    }

    fn digit(text: Text, index: usize) u32 {
        return _radix.digitOf(text.byte(index));
    }

    fn startsWith(text: Text, index: usize, word: []const u8) bool {
        if (index + word.len > text.length) return false;
        for (word, 0..) |character, offset| {
            if (text.bytes[index + offset] != character) return false;
        }
        return true;
    }
};

const Reading = struct {
    value: f64 = 0,
    /// The bytes the number takes; 0 where there is none.
    used: usize = 0,
    /// A decimal number whose digits past the first reading's are not
    /// all 0.
    cut: bool = false,
};

const infinity_bits: u64 = 0x7FF << 52;
const nan: f64 = @bitCast(@as(u64, 0x7FF8 << 48));

fn failed() Reading {
    return .{ .value = nan, .used = 0 };
}

/// The number at the start of `source`, read into `room`; `long`, to 800
/// decimal digits, a digit past them kept as a half below the last.
fn read(source: Text, radix_wanted: u32, flags: u32, room: []Limb, long: bool) Reading {
    const integer = flags & numeral.NUMERALPF_INTEGER != 0;
    const float = if (flags & numeral.NUMERALPF_SINGLE != 0) _big.single else _big.double;
    var separator: u32 = if (flags & numeral.NUMERALPF_UNDERSCORES != 0) '_' else 256;
    var radix = radix_wanted;
    var index: usize = 0;
    var negative = false;
    switch (source.byte(0)) {
        '+' => index = 1,
        '-' => {
            negative = true;
            index = 1;
        },
        else => {},
    }
    const start = index;
    var bits: u64 = 0;

    if (source.byte(index) == '0') {
        const next = source.byte(index + 1);
        var prefixed = true;
        if ((next == 'x' or next == 'X') and (radix == 0 or radix == 16)) {
            index += 2;
            radix = 16;
        } else if ((next == 'o' or next == 'O') and radix == 0 and flags & numeral.NUMERALPF_PREFIXES != 0) {
            index += 2;
            radix = 8;
        } else if ((next == 'b' or next == 'B') and radix == 0 and flags & numeral.NUMERALPF_PREFIXES != 0) {
            index += 2;
            radix = 2;
        } else if (next >= '0' and next <= '9' and radix == 0 and flags & numeral.NUMERALPF_LEGACYOCTAL != 0) {
            var probe = index + 1;
            while (source.byte(probe) >= '0' and source.byte(probe) <= '7') probe += 1;
            if (source.byte(probe) == '8' or source.byte(probe) == '9') {
                prefixed = false;
            } else {
                separator = 256;
                index += 1;
                radix = 8;
            }
        } else prefixed = false;
        // A digit must follow the prefix.
        if (prefixed and source.digit(index) >= radix) return failed();
    } else if (!integer and source.startsWith(index, "Infinity")) {
        index += 8;
        return finished(infinity_bits, negative, index);
    }
    if (radix == 0) radix = 10;

    const max_digits: u32 = if (long and radix == 10) long_digits else _radix.read_max_digits[radix - 2];
    const per_limb: u32 = _radix.digits_per_limb[radix - 2];
    const limb_base: Limb = _radix.limb_base[radix - 2];
    const radix_shift: u5 = @intCast(@ctz(radix));
    const radix_odd = radix >> radix_shift;
    const radix_bits: u32 = if (radix_odd == 1) radix_shift else 0;

    var number: Big = .{ .len = 1, .tab = room };
    number.tab[0] = 0;
    var limb: Limb = 0;
    var limb_digits: u32 = 0;
    var digit_count: u32 = 0;
    var past: u32 = 0;
    var place: i64 = 0;
    var dot: i64 = -1;

    // The zeros before the first other digit.
    while (true) {
        if (isPoint(source, index, start, radix, integer)) {
            if (dot >= 0) break;
            dot = place;
            index += 1;
        }
        if (source.byte(index) == separator and index > start and source.byte(index + 1) == '0') index += 1;
        if (source.byte(index) != '0') break;
        index += 1;
        place += 1;
    }
    const first_place = place;
    while (true) {
        if (isPoint(source, index, start, radix, integer)) {
            if (dot >= 0) break;
            dot = place;
            index += 1;
        }
        if (source.byte(index) == separator and index > start and source.digit(index + 1) < radix) index += 1;
        const digit = source.digit(index);
        if (digit >= radix) break;
        index += 1;
        place += 1;
        if (digit_count < max_digits) {
            limb = limb * radix + digit;
            limb_digits += 1;
            if (limb_digits == per_limb) {
                addDigits(&number, limb_base, limb);
                limb = 0;
                limb_digits = 0;
            }
            digit_count += 1;
        } else past |= digit;
    }
    if (limb_digits != 0) addDigits(&number, @truncate(_big.pow(radix, limb_digits)), limb);
    const zero = digit_count == 0;
    // How many of the digits read lie after the point.
    var after_point: i64 = 0;
    if (!zero) {
        if (dot < 0) dot = place;
        after_point = first_place + digit_count - dot;
    }
    var halved = false;
    if (past != 0) {
        if (radix_bits != 0) {
            // A power of two: the bits cut off only say it is above.
            number.tab[0] |= 1;
        } else if (radix == 10) {
            if (!long) return .{ .cut = true };
            // Twice the number and one: a half below the last digit,
            // which no number halfway between two doubles is.
            number.mulAdd(2, 1);
            halved = true;
        }
    }

    // The exponent.
    var power: i64 = 0;
    var power_overflow = false;
    var binary_power = false;
    const marker = source.byte(index);
    if (!integer and index > start and
        ((radix == 10 and (marker == 'e' or marker == 'E')) or
            (radix != 10 and (marker == '@' or
                (radix_bits >= 1 and radix_bits <= 4 and (marker == 'p' or marker == 'P'))))))
    {
        var probe = index + 1;
        var power_negative = false;
        switch (source.byte(probe)) {
            '+' => probe += 1,
            '-' => {
                power_negative = true;
                probe += 1;
            },
            else => {},
        }
        // Without a digit after it the letter is not the number's.
        if (source.digit(probe) < 10) {
            binary_power = marker == 'p' or marker == 'P';
            index = probe;
            while (true) {
                if (source.byte(index) == separator and source.digit(index + 1) < 10) index += 1;
                const digit = source.digit(index);
                if (digit >= 10) break;
                if (!power_overflow) {
                    if (power > (std.math.maxInt(i32) - 2 - 9) / 10) {
                        power_overflow = true;
                    } else power = power * 10 + digit;
                }
                index += 1;
            }
            if (power_negative) power = -power;
            // A zero is zero whatever its exponent.
            if (!zero and power_overflow) return finished(if (power_negative) 0 else infinity_bits, negative, index);
        }
    }
    if (index == start) return failed();
    if (zero) return finished(0, negative, index);

    var double_exponent: i32 = undefined;
    var mantissa: u64 = undefined;
    if (radix_bits != 0) {
        if (!binary_power) power *= radix_bits;
        power -= after_point * radix_bits;
        const top = power + @as(i64, digit_count) * radix_bits;
        if (top >= 1024 + radix_bits) return finished(infinity_bits, negative, index);
        if (top <= -1075) return finished(0, negative, index);
        mantissa = _big.roundToFloat(&double_exponent, &number, @intCast(-power), float, .nearest_even);
    } else {
        power -= after_point;
        const top = power + digit_count;
        if (top >= _radix.max_exponent[radix - 2] + 1) return finished(infinity_bits, negative, index);
        if (top <= _radix.min_exponent[radix - 2]) return finished(0, negative, index);
        mantissa = _big.mulPowRoundToFloat(&double_exponent, &number, radix_odd, radix_shift, @intCast(power), halved, float, .nearest_even);
    }
    // A float is a normal double: the last two never hold for one.
    if (mantissa == 0) {
        bits = 0;
    } else if (double_exponent > float.max_exponent) {
        bits = infinity_bits;
    } else if (double_exponent < -1073) {
        bits = 0;
    } else if (double_exponent < -1021) {
        // Subnormal.
        bits = mantissa >> @intCast(-double_exponent - 1021);
    } else {
        bits = @as(u64, @intCast(double_exponent + 1022)) << 52 | (mantissa & ((1 << 52) - 1));
    }
    return finished(bits, negative, index);
}

/// A point at `index` that belongs to the number: after a digit, or
/// before one.
fn isPoint(source: Text, index: usize, start: usize, radix: u32, integer: bool) bool {
    return !integer and source.byte(index) == '.' and (index > start or source.digit(index + 1) < radix);
}

/// `number` times `limb_base` - 0 for 2^32 - plus `limb`.
fn addDigits(number: *Big, limb_base: Limb, limb: Limb) void {
    if (number.isZero()) {
        number.tab[0] = limb;
        return;
    }
    if (limb_base == 0) {
        var index = number.len;
        while (index > 0) {
            index -= 1;
            number.tab[index + 1] = number.tab[index];
        }
        number.tab[0] = limb;
        number.len += 1;
        number.trim();
        return;
    }
    number.mulAdd(limb_base, limb);
}

fn finished(bits: u64, negative: bool, used: usize) Reading {
    const signed = bits | @as(u64, @intFromBool(negative)) << 63;
    return .{ .value = @bitCast(signed), .used = used };
}
