// SPDX-License-Identifier: MIT
//! FormatDouble: a double written as text in a radix from 2 to 36.

const sdk = @import("sdk");
const numeral = sdk.numeral;
const NumeralBase = @import("../numeral_base.zig").NumeralBase;
const _big = @import("../big/_big.zig");
const _radix = @import("../radix/_radix.zig");
const _output = @import("_output.zig");
const Big = _big.Big;
const Limb = _big.Limb;
const Output = _output.Output;

/// Writes a double - or a float - as text: as few digits as read back as
/// the same number, a number of significant digits, or a number of
/// digits after the point.
///
/// SYNOPSIS:
/// ```zig
/// fn FormatDouble(base: *NumeralBase, value: f64, radix: u32, digits: u32, flags: u32, into: ?[*]u8, size: usize) usize
/// ```
///
/// SINCE: 1.0. LVO -20.
///
/// INPUTS:
/// - `value`: the number.
/// - `radix`: 2 to 36; 10 with `NUMERALF_PRECISION` and
///   `NUMERALF_FRACTION`.
/// - `digits`: with `NUMERALF_PRECISION` the significant digits, 1 to
///   `NUMERAL_MAXDIGITS` (101); with `NUMERALF_FRACTION` the digits after
///   the point, 0 to 101; not looked at otherwise.
/// - `flags`: one of `NUMERALF_SHORTEST` (0), `NUMERALF_PRECISION` and
///   `NUMERALF_FRACTION`; one of `NUMERALF_AUTOEXPONENT` (0),
///   `NUMERALF_EXPONENT` and `NUMERALF_NOEXPONENT`; and
///   `NUMERALF_MINUSZERO`, `NUMERALF_SINGLE` (since 1.3) and
///   `NUMERALF_TIEEVEN` (since 1.3).
/// - `into`: where the text goes; null to ask only its length.
/// - `size`: the room at `into` in bytes, the NUL included.
///
/// RESULT:
/// The length in bytes the whole text takes, the NUL not counted. It
/// fitted where that is below `size`. 0 when the arguments ask for
/// nothing it writes - a radix past 2 to 36, `digits` out of its range,
/// a radix other than 10 with `NUMERALF_PRECISION` or
/// `NUMERALF_FRACTION`, both exponent flags at once -, `into` then
/// holding an empty text.
///
/// BEHAVIOR:
/// The digits are those of the number's exact value, rounded once:
///
/// - `NUMERALF_SHORTEST` writes as few digits as `ParseDouble` reads
///   back as the same double, the nearest to the exact value where
///   several such are as few, a tie to the even one. A whole number
///   below 2^53 is its digits.
/// - `NUMERALF_PRECISION` writes `digits` significant digits, a tie
///   rounded away from zero; trailing zeros stay.
/// - `NUMERALF_FRACTION` writes `digits` digits after the point - none,
///   and no point, for 0 -, a tie rounded away from zero, every digit
///   before the point written out and never an exponent.
///
/// `NUMERALF_TIEEVEN` rounds the tie of `NUMERALF_PRECISION` and
/// `NUMERALF_FRACTION` - a value exactly halfway between two numbers of
/// the digits asked for - to the one whose last digit is even, as C's
/// `printf` does: 0.125 to two places is `0.12`, 2.5 to none `2`, and
/// 1234565 to six significant digits `1.23456e+6`; a value only near
/// halfway rounds to the nearer as before. `NUMERALF_SHORTEST` does not
/// look at it.
///
/// `NUMERALF_SINGLE` takes the value as a float (f32) widened to a
/// double - a double that is none is first rounded to the nearest
/// float, a tie to the even one, past the largest an infinity -, and
/// `NUMERALF_SHORTEST` writes as few digits as `ParseDouble` with
/// `NUMERALPF_SINGLE` reads back as the same float: the digits Ryu and
/// Zig's `{d}` and `{e}` write for an f32 (0.1 as a float is `0.1`, not
/// `0.10000000149011612`; the largest float `3.4028235e+38`). A whole
/// number below 2^24 is its digits; where an exponent is written stays
/// as without it. The other two formats write the float's exact value
/// as they write a double's.
///
/// The text is a `-` for a number below zero, the digits - `0`-`9`, then
/// `a`-`z` from 10 - and a point where there is a fraction:
///
/// - Without an exponent, a number below 1 starts `0.`, and a large one
///   ends in zeros where its digits run out.
/// - With an exponent, one digit stands before the point, and after the
///   digits `e` in radix 10, `p` in radix 2, 4, 8 and 16 - its exponent
///   then of 2 -, `@` in any other, and the exponent with its sign:
///   `1e+21`, `1.5e-7`, `1p-30`.
/// - `NUMERALF_AUTOEXPONENT` writes an exponent where the number is
///   below radix^-6, or from radix^n on: n is 21 for `NUMERALF_SHORTEST`
///   in radix 10, 4 past the most digits a double needs in another
///   radix (58 in radix 2), and `digits` for `NUMERALF_PRECISION` - as
///   ECMAScript's `toString`, `toPrecision` and `toFixed` write numbers.
///   `NUMERALF_EXPONENT` always writes one, `NUMERALF_NOEXPONENT` never.
///
/// Zero is `0` (`-0` for minus zero with `NUMERALF_MINUSZERO`), with the
/// zeros its format asks for after it; NaN is `NaN`, the infinities
/// `Infinity` and `-Infinity`. As much as fits in `size - 1` bytes is
/// written into `into`, and a NUL after it.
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
/// It takes up to 1 KiB of the caller's stack: 830 bytes on the
/// ESP32-P4, 880 on the ESP32-S3, 1040 on x86-64. The longest text is
/// written in radix 2 without an exponent: 1077 bytes and the NUL, for
/// minus the smallest double. In radix 10 `NUMERALF_SHORTEST` takes at most 25
/// bytes, and `NUMERALF_FRACTION` with 101 digits 412; a float's
/// fewest digits (`NUMERALF_SINGLE`) take at most 22 bytes, 48 with
/// `NUMERALF_NOEXPONENT`.
///
/// Before 1.3 the library knows neither `NUMERALF_SINGLE` nor
/// `NUMERALF_TIEEVEN` and passes them over: a caller that needs them
/// checks the library's revision.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseDouble`
///
/// EXAMPLES:
/// ```zig
/// var text: [32]u8 = undefined;
/// _ = nb.FormatDouble(0.1 + 0.2, 10, 0, numeral.NUMERALF_SHORTEST, &text, text.len);
/// // "0.30000000000000004"
/// _ = nb.FormatDouble(2.5, 10, 0, numeral.NUMERALF_FRACTION, &text, text.len);
/// // "3"
/// _ = nb.FormatDouble(255, 16, 0, 0, &text, text.len);
/// // "ff"
/// _ = nb.FormatDouble(@as(f32, 0.1), 10, 0, numeral.NUMERALF_SINGLE, &text, text.len);
/// // "0.1"
/// _ = nb.FormatDouble(0.125, 10, 2, numeral.NUMERALF_FRACTION | numeral.NUMERALF_TIEEVEN, &text, text.len);
/// // "0.12"
/// ```
pub fn FormatDouble(_: *NumeralBase, value: f64, radix: u32, digits: u32, flags: u32, into: ?[*]u8, size: usize) usize {
    var out: Output = .{ .into = into, .size = size };
    if (allowed(radix, digits, flags)) write(&out, value, radix, digits, flags);
    return out.finish();
}

fn allowed(radix: u32, digits: u32, flags: u32) bool {
    if (radix < 2 or radix > _radix.max_radix) return false;
    if (flags & numeral.NUMERALF_EXPONENTS == numeral.NUMERALF_EXPONENTS) return false;
    return switch (flags & numeral.NUMERALF_FORMAT) {
        numeral.NUMERALF_SHORTEST => true,
        numeral.NUMERALF_PRECISION => radix == 10 and digits >= 1 and digits <= numeral.NUMERAL_MAXDIGITS,
        numeral.NUMERALF_FRACTION => radix == 10 and digits <= numeral.NUMERAL_MAXDIGITS,
        else => false,
    };
}

/// The room of the number the digits are worked out in: 2^1125 times
/// 10^101 at the most, a limb to spare.
const work_limbs = 53;

/// The room of 10^101, NUMERALF_PRECISION's limit, a limb to spare.
const limit_limbs = 19;

const mantissa_mask: u64 = (1 << 52) - 1;

const infinity_bits: u64 = 0x7FF << 52;

/// A double's bits rounded to the nearest float - a tie to the even one,
/// past the largest an infinity -, as the bits of the double that float
/// widens to: what a cast to f32 makes of it, worked in whole numbers.
fn narrowed(bits: u64) u64 {
    const sign = bits & 1 << 63;
    const biased: i32 = @intCast(bits >> 52 & 0x7FF);
    if (biased == 0x7FF) return bits; // infinite, or NaN
    // A subnormal double lies far below half the smallest float.
    if (biased == 0) return sign;
    // The number is mantissa * 2^(power - 52).
    var power = biased - 1023;
    const mantissa = bits & mantissa_mask | 1 << 52;
    // A float keeps 24 bits, fewer below 2^-126; below 2^-151 nothing.
    const kept: i32 = if (power >= -126) 24 else 150 + power;
    if (kept < -1) return sign;
    const cut: u6 = @intCast(53 - kept);
    var rounded = mantissa >> cut;
    const rest = mantissa & ((@as(u64, 1) << cut) - 1);
    const half = @as(u64, 1) << (cut - 1);
    if (rest > half or (rest == half and rounded & 1 != 0)) rounded += 1;
    if (rounded == 0) return sign;
    var whole = rounded << cut;
    // Rounded up into a bit more.
    if (whole >= 1 << 53) {
        whole >>= 1;
        power += 1;
    }
    if (power > 127) return sign | infinity_bits;
    return sign | @as(u64, @intCast(power + 1023)) << 52 | (whole & mantissa_mask);
}

/// The text of `value`; the arguments are allowed.
fn write(out: *Output, value: f64, radix: u32, digits: u32, flags: u32) void {
    var work_room: [work_limbs]Limb = undefined;
    var work: Big = .{ .len = 1, .tab = &work_room };
    const format = flags & numeral.NUMERALF_FORMAT;
    const radix_shift: u5 = @intCast(@ctz(radix));
    const radix_odd = radix >> radix_shift;
    const single = flags & numeral.NUMERALF_SINGLE != 0;
    const float = if (single) _big.single else _big.double;
    // A tie of NUMERALF_PRECISION and NUMERALF_FRACTION.
    const tie: _big.Rounding = if (flags & numeral.NUMERALF_TIEEVEN != 0) .nearest_even else .nearest_away;
    const bits: u64 = if (single) narrowed(@bitCast(value)) else @bitCast(value);
    const negative = bits >> 63 != 0;
    var exponent: i32 = @intCast(bits >> 52 & 0x7FF);
    var mantissa: u64 = bits & mantissa_mask;
    const radix_digits: i32 = @intCast(digits);

    if (exponent == 0x7FF) {
        if (mantissa != 0) return out.put("NaN");
        if (negative) out.putByte('-');
        return out.put("Infinity");
    }
    if (exponent == 0) {
        if (mantissa == 0) {
            work.tab[0] = 0;
            const count: i32 = switch (format) {
                numeral.NUMERALF_SHORTEST => 1,
                numeral.NUMERALF_FRACTION => radix_digits + 1,
                else => radix_digits,
            };
            if (negative and flags & numeral.NUMERALF_MINUSZERO != 0) out.putByte('-');
            return place(out, &work, radix, radix_shift, radix_odd, 1, count, format, radix_digits, flags);
        }
        // A subnormal number, made normal with a lower exponent.
        const lead: u6 = @intCast(@clz(mantissa) - 11);
        exponent -= @as(i32, lead) - 1;
        mantissa <<= lead;
    } else mantissa |= 1 << 52;
    if (negative) out.putByte('-');
    exponent -= 1022;
    // The number is mantissa * 2^(exponent - 53).

    if (format == numeral.NUMERALF_SHORTEST and exponent >= 1 and exponent <= float.bits and
        mantissa & ((@as(u64, 1) << @intCast(53 - exponent)) - 1) == 0 and
        flags & numeral.NUMERALF_EXPONENTS != numeral.NUMERALF_EXPONENT)
    {
        // A whole number below 2^53 (2^24 for a float): its digits.
        return _output.putWhole(out, mantissa >> @intCast(53 - exponent), radix);
    }

    // The digits before the point, so that the number lies from
    // radix^(places - 1) to 2 * radix^places.
    var places = 1 + _radix.floorOverLog2(exponent - 1, radix);
    var count: i32 = undefined;
    switch (format) {
        numeral.NUMERALF_SHORTEST => {
            // Fewer and fewer digits, while they read back as the same
            // double (float); the most it needs always do. At a power of
            // two above the smallest normal one the number below lies
            // half as far as the one above: where the nearest digits,
            // below it, read back as that one, the digits one higher may
            // still read back as this.
            const first_places = places;
            const power_of_two = mantissa == 1 << 52 and exponent > float.lowest_normal;
            var found_count: i32 = 0;
            var found_places: i32 = 0;
            var found: u64 = 0;
            count = if (single) _radix.shortest_max_digits_single[radix - 2] else _radix.shortest_max_digits[radix - 2];
            while (true) {
                const limit = _big.pow(radix, @intCast(count));
                places = first_places;
                var candidate: u64 = undefined;
                while (true) {
                    _big.mulPowRound(&work, mantissa, exponent - 53, radix_odd, radix_shift, count - places, .nearest_even);
                    candidate = work.getU64();
                    if (candidate < limit) break;
                    places += 1; // once at the most
                }
                const all = candidate;
                const all_count = count;
                while (candidate % radix == 0) {
                    candidate /= radix;
                    count -= 1;
                }
                if (found_count != 0 and !readsBack(&work, candidate, places - count, mantissa, exponent, radix_odd, radix_shift, float)) {
                    if (!power_of_two) break;
                    candidate = all + 1;
                    count = all_count;
                    if (candidate == limit) {
                        // Carried into a digit more: radix^places.
                        candidate = 1;
                        count = 1;
                        places += 1;
                    }
                    while (candidate % radix == 0) {
                        candidate /= radix;
                        count -= 1;
                    }
                    if (!readsBack(&work, candidate, places - count, mantissa, exponent, radix_odd, radix_shift, float)) break;
                }
                found_count = count;
                found_places = places;
                found = candidate;
                if (count == 1) break;
                count -= 1;
            }
            count = found_count;
            places = found_places;
            work.setU64(found);
        },
        numeral.NUMERALF_FRACTION => {
            _big.mulPowRound(&work, mantissa, exponent - 53, radix_odd, radix_shift, radix_digits, tie);
            // A digit more before the point than the number can need,
            // left out where it is 0.
            const integer_digits: u32 = @intCast(@max(places + 1, 1));
            _output.putDigits(out, &work, radix, integer_digits + digits, integer_digits, integer_digits >= 2);
            return;
        },
        else => {
            count = radix_digits;
            var limit_room: [limit_limbs]Limb = undefined;
            var limit: Big = .{ .len = 1, .tab = &limit_room };
            limit.tab[0] = 1;
            const shift = _big.mulPow(&limit, radix_odd, radix_shift, count, false, 0);
            _big.shiftRound(&limit, shift, .toward_zero);
            while (true) {
                _big.mulPowRound(&work, mantissa, exponent - 53, radix_odd, radix_shift, count - places, tie);
                if (_big.compare(&work, &limit) < 0) break;
                places += 1; // once at the most
            }
        },
    }
    place(out, &work, radix, radix_shift, radix_odd, places, count, format, radix_digits, flags);
}

/// Whether `digits` times radix^`power` reads back as the double (or
/// float, `float`) mantissa * 2^(exponent - 53). `work` is used up.
fn readsBack(work: *Big, digits: u64, power: i32, mantissa: u64, exponent: i32, radix_odd: u32, radix_shift: u5, float: _big.Float) bool {
    work.setU64(digits);
    var back_exponent: i32 = undefined;
    const back = _big.mulPowRoundToFloat(&back_exponent, work, radix_odd, radix_shift, power, false, float, .nearest_even);
    return back == mantissa and back_exponent == exponent;
}

/// `count` digits of `work`, `places` of them before the point, written
/// with or without an exponent as `flags` and the format ask.
fn place(out: *Output, work: *Big, radix: u32, radix_shift: u5, radix_odd: u32, places: i32, count: i32, format: u32, digits: i32, flags: u32) void {
    const most: i32 = if (format == numeral.NUMERALF_PRECISION) digits else @as(i32, _radix.shortest_max_digits[radix - 2]) + 4;
    const exponents = if (format == numeral.NUMERALF_FRACTION) numeral.NUMERALF_NOEXPONENT else flags & numeral.NUMERALF_EXPONENTS;
    const digit_count: u32 = @intCast(count);
    if (exponents == numeral.NUMERALF_EXPONENT or
        (exponents == numeral.NUMERALF_AUTOEXPONENT and (places <= -6 or places > most)))
    {
        _output.putDigits(out, work, radix, digit_count, 1, false);
        var power = places - 1;
        if (radix == 10) {
            out.putByte('e');
        } else if (radix_odd == 1 and radix_shift <= 4) {
            power *= radix_shift;
            out.putByte('p');
        } else out.putByte('@');
        out.putByte(if (power < 0) '-' else '+');
        _output.putWhole(out, @abs(power), 10);
    } else if (places <= 0) {
        out.put("0.");
        out.putZeros(@intCast(-places));
        _output.putDigits(out, work, radix, digit_count, digit_count, false);
    } else {
        _output.putDigits(out, work, radix, digit_count, @intCast(@min(count, places)), false);
        if (places > count) out.putZeros(@intCast(places - count));
    }
}
