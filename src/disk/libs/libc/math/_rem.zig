// SPDX-License-Identifier: MIT
//! The two remainders of a division in double precision, both exact:
//! the one whose quotient is cut towards zero (`fmod`) and the one whose
//! quotient is rounded to the nearest whole number (`remainder`,
//! `remquo`). They work on the numbers' bits - shift and subtract, one
//! bit of the quotient at a time -, so no rounding takes part.
//!
//! Ported from musl 1.2.5's `src/math/fmod.c` and `src/math/remquo.c`
//! (MIT, Szabolcs Nagy). Where the originals compute `(x * y) / (x * y)`
//! to make a NaN and raise "invalid", a NaN is answered here and nothing
//! raised.

const std = @import("std");
const math = std.math;

const mantissa_mask: u64 = (1 << 52) - 1;
const implicit_bit: u64 = 1 << 52;
const sign_bit: u64 = 1 << 63;

/// A number's mantissa with its leading 1 at bit 52, and its exponent
/// field changed to match: a subnormal number is shifted up and its
/// exponent goes to 0 and below.
fn normalize(bits: u64, exponent: *i32) u64 {
    if (exponent.* == 0) {
        var i = bits << 12;
        while (i >> 63 == 0) : (i <<= 1) exponent.* -= 1;
        return bits << @intCast(-exponent.* + 1);
    }
    return bits & mantissa_mask | implicit_bit;
}

/// A mantissa with its leading 1 at bit 52 and an exponent field, which
/// may be 0 or below, as the bits of a double without a sign.
fn scale(mantissa: u64, exponent: i32) u64 {
    if (exponent > 0) return mantissa - implicit_bit | @as(u64, @intCast(exponent)) << 52;
    return mantissa >> @intCast(-exponent + 1);
}

/// x - n * y, n being x / y cut towards zero: the result has the sign of
/// x and is smaller than y. A NaN when y is 0, x is infinite or either
/// is a NaN.
pub fn fmod(x: f64, y: f64) f64 {
    var ux: u64 = @bitCast(x);
    var uy: u64 = @bitCast(y);
    var ex: i32 = @intCast(ux >> 52 & 0x7ff);
    var ey: i32 = @intCast(uy >> 52 & 0x7ff);
    const sx = ux & sign_bit;

    if (uy << 1 == 0 or math.isNan(y) or ex == 0x7ff) return math.nan(f64);
    if (ux << 1 <= uy << 1) {
        if (ux << 1 == uy << 1) return 0 * x;
        return x;
    }

    ux = normalize(ux, &ex);
    uy = normalize(uy, &ey);

    // x mod y
    while (ex > ey) : (ex -= 1) {
        const i = ux -% uy;
        if (i >> 63 == 0) {
            if (i == 0) return 0 * x;
            ux = i;
        }
        ux <<= 1;
    }
    const i = ux -% uy;
    if (i >> 63 == 0) {
        if (i == 0) return 0 * x;
        ux = i;
    }
    while (ux >> 52 == 0) : (ux <<= 1) ex -= 1;

    return @bitCast(scale(ux, ex) | sx);
}

/// x - n * y, n being x / y rounded to the nearest whole number, to the
/// even one of two as near; `quotient` is told n's sign and its low 31
/// bits. The result is at most half of y, of either sign. A NaN, and a
/// quotient of 0, when y is 0, x is infinite or either is a NaN.
pub fn remquo(x_in: f64, y_in: f64, quotient: *c_int) f64 {
    var x = x_in;
    var y = y_in;
    var ux: u64 = @bitCast(x);
    var uy: u64 = @bitCast(y);
    var ex: i32 = @intCast(ux >> 52 & 0x7ff);
    var ey: i32 = @intCast(uy >> 52 & 0x7ff);
    const sx = ux >> 63 != 0;
    const sy = uy >> 63 != 0;

    quotient.* = 0;
    if (uy << 1 == 0 or math.isNan(y) or ex == 0x7ff) return math.nan(f64);
    if (ux << 1 == 0) return x;

    ux = normalize(ux, &ex);
    uy = normalize(uy, &ey);

    var q: u32 = 0;
    scaled: {
        if (ex < ey) {
            if (ex + 1 == ey) break :scaled;
            return x;
        }

        // x mod y
        while (ex > ey) : (ex -= 1) {
            const i = ux -% uy;
            if (i >> 63 == 0) {
                ux = i;
                q +%= 1;
            }
            ux <<= 1;
            q <<= 1;
        }
        const i = ux -% uy;
        if (i >> 63 == 0) {
            ux = i;
            q +%= 1;
        }
        if (ux == 0) {
            ex = -60;
        } else {
            while (ux >> 52 == 0) : (ux <<= 1) ex -= 1;
        }
    }
    // The result scaled, and the choice between |x| and |x| - |y|.
    x = @bitCast(scale(ux, ex));
    if (sy) y = -y;
    if (ex == ey or (ex + 1 == ey and (2 * x > y or (2 * x == y and q % 2 != 0)))) {
        x -= y;
        q +%= 1;
    }
    q &= 0x7fffffff;
    const magnitude: c_int = @intCast(q);
    quotient.* = if (sx != sy) -magnitude else magnitude;
    return if (sx) -x else x;
}
