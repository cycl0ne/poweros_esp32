// SPDX-License-Identifier: MIT
//! The gamma function and the logarithm of its absolute value in double
//! precision, for `tgamma`, `lgamma` and their `float` and `long double`
//! forms.
//!
//! Zig's `std.math.gamma` and `lgamma` are a hundred units in the last
//! place off and more - `lgamma` thousands near its zeros at 1 and 2 -;
//! these stay within a few.
//!
//! Both are ported from musl 1.2.5.
//!
//! `lgamma` is `src/math/lgamma_r.c`, which is FreeBSD's
//! `/usr/src/lib/msun/src/e_lgamma_r.c`:
//!
//!   Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//!
//!   Developed at SunPro, a Sun Microsystems, Inc. business.
//!   Permission to use, copy, modify, and distribute this
//!   software is freely granted, provided that this notice
//!   is preserved.
//!
//! Its method: for x < 2, lgamma(x) = lgamma(x + 1) - log(x), and on [1,
//! 2] three polynomials around 1, around the minimum at 1.4616... and
//! around 2; for 2 <= x < 8 a rational function on the fraction and the
//! logarithm of the product (x - 1)...(x - n); from 8 on Stirling's
//! series; for x < 0 the reflection lgamma(x) = log(pi / |x sin(pi x)|) -
//! lgamma(-x).
//!
//! `tgamma` is `src/math/tgamma.c` (MIT, Szabolcs Nagy), the Lanczos
//! approximation with g = 6.0246800407767296 and 13 terms, its constants
//! from boost and Python:
//!
//!   Gamma(x) = (x + g - 0.5)^(x - 0.5) * S(x) / exp(x + g - 0.5)
//!
//! and for x < 0 the reflection Gamma(x) * Gamma(-x) = -pi / (x sin(pi
//! x)). The whole numbers up to 23 are answered from a table of
//! factorials, exactly.
//!
//! What the originals do to raise floating-point exceptions answers the
//! value here and raises nothing.

const std = @import("std");
const math = std.math;
const _pow = @import("_pow.zig");

const pi: f64 = 3.14159265358979311600e0; // 0x400921FB, 0x54442D18
const a0: f64 = 7.72156649015328655494e-2; // 0x3FB3C467, 0xE37DB0C8
const a1: f64 = 3.22467033424113591611e-1; // 0x3FD4A34C, 0xC4A60FAD
const a2: f64 = 6.73523010531292681824e-2; // 0x3FB13E00, 0x1A5562A7
const a3: f64 = 2.05808084325167332806e-2; // 0x3F951322, 0xAC92547B
const a4: f64 = 7.38555086081402883957e-3; // 0x3F7E404F, 0xB68FEFE8
const a5: f64 = 2.89051383673415629091e-3; // 0x3F67ADD8, 0xCCB7926B
const a6: f64 = 1.19270763183362067845e-3; // 0x3F538A94, 0x116F3F5D
const a7: f64 = 5.10069792153511336608e-4; // 0x3F40B6C6, 0x89B99C00
const a8: f64 = 2.20862790713908385557e-4; // 0x3F2CF2EC, 0xED10E54D
const a9: f64 = 1.08011567247583939954e-4; // 0x3F1C5088, 0x987DFB07
const a10: f64 = 2.52144565451257326939e-5; // 0x3EFA7074, 0x428CFA52
const a11: f64 = 4.48640949618915160150e-5; // 0x3F07858E, 0x90A45837
const tc: f64 = 1.46163214496836224576e0; // 0x3FF762D8, 0x6356BE3F
const tf: f64 = -1.21486290535849611461e-1; // 0xBFBF19B9, 0xBCC38A42
const tt: f64 = -3.63867699703950536541e-18; // 0xBC50C7CA, 0xA48A971F
const t0: f64 = 4.83836122723810047042e-1; // 0x3FDEF72B, 0xC8EE38A2
const t1: f64 = -1.47587722994593911752e-1; // 0xBFC2E427, 0x8DC6C509
const t2: f64 = 6.46249402391333854778e-2; // 0x3FB08B42, 0x94D5419B
const t3: f64 = -3.27885410759859649565e-2; // 0xBFA0C9A8, 0xDF35B713
const t4: f64 = 1.79706750811820387126e-2; // 0x3F9266E7, 0x970AF9EC
const t5: f64 = -1.03142241298341437450e-2; // 0xBF851F9F, 0xBA91EC6A
const t6: f64 = 6.10053870246291332635e-3; // 0x3F78FCE0, 0xE370E344
const t7: f64 = -3.68452016781138256760e-3; // 0xBF6E2EFF, 0xB3E914D7
const t8: f64 = 2.25964780900612472250e-3; // 0x3F6282D3, 0x2E15C915
const t9: f64 = -1.40346469989232843813e-3; // 0xBF56FE8E, 0xBF2D1AF1
const t10: f64 = 8.81081882437654011382e-4; // 0x3F4CDF0C, 0xEF61A8E9
const t11: f64 = -5.38595305356740546715e-4; // 0xBF41A610, 0x9C73E0EC
const t12: f64 = 3.15632070903625950361e-4; // 0x3F34AF6D, 0x6C0EBBF7
const t13: f64 = -3.12754168375120860518e-4; // 0xBF347F24, 0xECC38C38
const t14: f64 = 3.35529192635519073543e-4; // 0x3F35FD3E, 0xE8C2D3F4
const uu0: f64 = -7.72156649015328655494e-2; // 0xBFB3C467, 0xE37DB0C8
const uu1: f64 = 6.32827064025093366517e-1; // 0x3FE4401E, 0x8B005DFF
const uu2: f64 = 1.45492250137234768737e0; // 0x3FF7475C, 0xD119BD6F
const uu3: f64 = 9.77717527963372745603e-1; // 0x3FEF4976, 0x44EA8450
const uu4: f64 = 2.28963728064692451092e-1; // 0x3FCD4EAE, 0xF6010924
const uu5: f64 = 1.33810918536787660377e-2; // 0x3F8B678B, 0xBF2BAB09
const v1: f64 = 2.45597793713041134822e0; // 0x4003A5D7, 0xC2BD619C
const v2: f64 = 2.12848976379893395361e0; // 0x40010725, 0xA42B18F5
const v3: f64 = 7.69285150456672783825e-1; // 0x3FE89DFB, 0xE45050AF
const v4: f64 = 1.04222645593369134254e-1; // 0x3FBAAE55, 0xD6537C88
const v5: f64 = 3.21709242282423911810e-3; // 0x3F6A5ABB, 0x57D0CF61
const s0: f64 = -7.72156649015328655494e-2; // 0xBFB3C467, 0xE37DB0C8
const s1: f64 = 2.14982415960608852501e-1; // 0x3FCB848B, 0x36E20878
const s2: f64 = 3.25778796408930981787e-1; // 0x3FD4D98F, 0x4F139F59
const s3: f64 = 1.46350472652464452805e-1; // 0x3FC2BB9C, 0xBEE5F2F7
const s4: f64 = 2.66422703033638609560e-2; // 0x3F9B481C, 0x7E939961
const s5: f64 = 1.84028451407337715652e-3; // 0x3F5E26B6, 0x7368F239
const s6: f64 = 3.19475326584100867617e-5; // 0x3F00BFEC, 0xDD17E945
const r1: f64 = 1.39200533467621045958e0; // 0x3FF645A7, 0x62C4AB74
const r2: f64 = 7.21935547567138069525e-1; // 0x3FE71A18, 0x93D3DCDC
const r3: f64 = 1.71933865632803078993e-1; // 0x3FC601ED, 0xCCFBDF27
const r4: f64 = 1.86459191715652901344e-2; // 0x3F9317EA, 0x742ED475
const r5: f64 = 7.77942496381893596434e-4; // 0x3F497DDA, 0xCA41A95B
const r6: f64 = 7.32668430744625636189e-6; // 0x3EDEBAF7, 0xA5B38140
const w0: f64 = 4.18938533204672725052e-1; // 0x3FDACFE3, 0x90C97D69
const w1: f64 = 8.33333333333329678849e-2; // 0x3FB55555, 0x5555553B
const w2: f64 = -2.77777777728775536470e-3; // 0xBF66C16C, 0x16B02E5C
const w3: f64 = 7.93650558643019558500e-4; // 0x3F4A019F, 0x98CF38B6
const w4: f64 = -5.95187557450339963135e-4; // 0xBF4380CB, 0x8C0FE741
const w5: f64 = 8.36339918996282139126e-4; // 0x3F4B67BA, 0x4CDAD5D1
const w6: f64 = -1.63092934096575273989e-3; // 0xBF5AB89D, 0x0B9E43E4

/// sin(pi * x) for x > 2^-100; when it is 0 its sign is arbitrary.
fn sinPi(x_in: f64) f64 {
    // x mod 2
    var x = 2.0 * (x_in * 0.5 - @floor(x_in * 0.5));
    var n: i32 = @intFromFloat(x * 4.0);
    n = @divTrunc(n + 1, 2);
    x -= @as(f64, @floatFromInt(n)) * 0.5;
    x *= pi;
    // x is in [-pi/4, pi/4] now.
    return switch (n) {
        1 => @cos(x),
        2 => @sin(-x),
        3 => -@cos(x),
        else => @sin(x), // 0 and 4
    };
}

/// log(|Gamma(x)|); `sign` is told the sign of Gamma(x), 1 or -1.
pub fn lgamma(x_in: f64, sign: *c_int) f64 {
    var x = x_in;
    const bits: u64 = @bitCast(x);
    const negative = bits >> 63 != 0;
    const ix: u32 = @truncate(bits >> 32 & 0x7fffffff);
    var nadj: f64 = 0;

    // +-inf, NaN, +-0, tiny and negative arguments
    sign.* = 1;
    if (ix >= 0x7ff00000) return x * x;
    if (ix < (0x3ff - 70) << 20) { // |x| < 2^-70: -log(|x|)
        if (negative) {
            x = -x;
            sign.* = -1;
        }
        return -@log(x);
    }
    if (negative) {
        x = -x;
        var t = sinPi(x);
        if (t == 0.0) return math.inf(f64); // a negative whole number
        if (t > 0.0) {
            sign.* = -1;
        } else {
            t = -t;
        }
        nadj = @log(pi / (t * x));
    }

    var r: f64 = undefined;
    if ((ix == 0x3ff00000 or ix == 0x40000000) and @as(u32, @truncate(bits)) == 0) {
        // 1 and 2
        r = 0;
    } else if (ix < 0x40000000) { // x < 2.0
        var y: f64 = undefined;
        var i: u32 = undefined;
        if (ix <= 0x3feccccc) { // lgamma(x) = lgamma(x + 1) - log(x)
            r = -@log(x);
            if (ix >= 0x3FE76944) {
                y = 1.0 - x;
                i = 0;
            } else if (ix >= 0x3FCDA661) {
                y = x - (tc - 1.0);
                i = 1;
            } else {
                y = x;
                i = 2;
            }
        } else {
            r = 0.0;
            if (ix >= 0x3FFBB4C3) { // [1.7316, 2]
                y = 2.0 - x;
                i = 0;
            } else if (ix >= 0x3FF3B4C4) { // [1.23, 1.73]
                y = x - tc;
                i = 1;
            } else {
                y = x - 1.0;
                i = 2;
            }
        }
        switch (i) {
            0 => {
                const z = y * y;
                const p1 = a0 + z * (a2 + z * (a4 + z * (a6 + z * (a8 + z * a10))));
                const p2 = z * (a1 + z * (a3 + z * (a5 + z * (a7 + z * (a9 + z * a11)))));
                const p = y * p1 + p2;
                r += (p - 0.5 * y);
            },
            1 => {
                const z = y * y;
                const w = z * y;
                const p1 = t0 + w * (t3 + w * (t6 + w * (t9 + w * t12)));
                const p2 = t1 + w * (t4 + w * (t7 + w * (t10 + w * t13)));
                const p3 = t2 + w * (t5 + w * (t8 + w * (t11 + w * t14)));
                const p = z * p1 - (tt - w * (p2 + y * p3));
                r += tf + p;
            },
            else => {
                const p1 = y * (uu0 + y * (uu1 + y * (uu2 + y * (uu3 + y * (uu4 + y * uu5)))));
                const p2 = 1.0 + y * (v1 + y * (v2 + y * (v3 + y * (v4 + y * v5))));
                r += -0.5 * y + p1 / p2;
            },
        }
    } else if (ix < 0x40200000) { // x < 8.0
        const i: i32 = @intFromFloat(x);
        const y = x - @as(f64, @floatFromInt(i));
        const p = y * (s0 + y * (s1 + y * (s2 + y * (s3 + y * (s4 + y * (s5 + y * s6))))));
        const q = 1.0 + y * (r1 + y * (r2 + y * (r3 + y * (r4 + y * (r5 + y * r6)))));
        r = 0.5 * y + p / q;
        // lgamma(1 + s) = log(s) + lgamma(s)
        var z: f64 = 1.0;
        if (i >= 7) z *= y + 6.0;
        if (i >= 6) z *= y + 5.0;
        if (i >= 5) z *= y + 4.0;
        if (i >= 4) z *= y + 3.0;
        if (i >= 3) {
            z *= y + 2.0;
            r += @log(z);
        }
    } else if (ix < 0x43900000) { // 8.0 <= x < 2^58
        const t = @log(x);
        const z = 1.0 / x;
        const y = z * z;
        const w = w0 + z * (w1 + y * (w2 + y * (w3 + y * (w4 + y * (w5 + y * w6)))));
        r = (x - 0.5) * (t - 1.0) + w;
    } else { // 2^58 <= x <= inf
        r = x * (@log(x) - 1.0);
    }
    if (negative) r = nadj - r;
    return r;
}

const gmhalf: f64 = 5.524680040776729583740234375;
const lanczos_n = 12;
const Snum = [lanczos_n + 1]f64{
    23531376880.410759688572007674451636754734846804940,
    42919803642.649098768957899047001988850926355848959,
    35711959237.355668049440185451547166705960488635843,
    17921034426.037209699919755754458931112671403265390,
    6039542586.3520280050642916443072979210699388420708,
    1439720407.3117216736632230727949123939715485786772,
    248874557.86205415651146038641322942321632125127801,
    31426415.585400194380614231628318205362874684987640,
    2876370.6289353724412254090516208496135991145378768,
    186056.26539522349504029498971604569928220784236328,
    8071.6720023658162106380029022722506138218516325024,
    210.82427775157934587250973392071336271166969580291,
    2.5066282746310002701649081771338373386264310793408,
};
const Sden = [lanczos_n + 1]f64{
    0,       39916800, 120543840, 150917976, 105258076, 45995730, 13339535,
    2637558, 357423,   32670,     1925,      66,        1,
};
/// n! for the small whole numbers.
const fact = [_]f64{
    1,           1,            2,             6,               24,               120,               720,                5040.0,               40320.0,               362880.0,               3628800.0,                39916800.0,
    479001600.0, 6227020800.0, 87178291200.0, 1307674368000.0, 20922789888000.0, 355687428096000.0, 6402373705728000.0, 121645100408832000.0, 2432902008176640000.0, 51090942171709440000.0, 1124000727777607680000.0,
};

/// The rational function S(x) for a positive x.
fn S(x: f64) f64 {
    var num: f64 = 0;
    var den: f64 = 0;
    // A large x is handled the other way round, so that nothing
    // overflows.
    if (x < 8) {
        var i: usize = lanczos_n + 1;
        while (i > 0) {
            i -= 1;
            num = num * x + Snum[i];
            den = den * x + Sden[i];
        }
    } else {
        for (Snum, Sden) |n, d| {
            num = num / x + n;
            den = den / x + d;
        }
    }
    return num / den;
}

/// Gamma(x).
pub fn tgamma(x: f64) f64 {
    const bits: u64 = @bitCast(x);
    const ix: u32 = @truncate(bits >> 32 & 0x7fffffff);
    const negative = bits >> 63 != 0;

    // tgamma(nan) = nan, tgamma(inf) = inf, tgamma(-inf) = nan
    if (ix >= 0x7ff00000) {
        if (x != x) return x;
        return if (negative) math.nan(f64) else x;
    }
    // |x| < 2^-54: tgamma(x) ~ 1/x, and +-0 gives +-inf
    if (ix < (0x3ff - 54) << 20) return 1 / x;

    // whole numbers
    if (x == @floor(x)) {
        if (negative) return math.nan(f64);
        if (x <= fact.len) return fact[@as(usize, @intFromFloat(x)) - 1];
    }

    // x >= 172: tgamma(x) = inf; x <= -184: tgamma(x) = +-0
    if (ix >= 0x40670000) { // |x| >= 184
        if (negative) {
            if (@floor(x) * 0.5 == @floor(x * 0.5)) return 0;
            return -0.0;
        }
        return math.inf(f64);
    }

    const absx = if (negative) -x else x;

    // the error of x + g - 0.5
    var y = absx + gmhalf;
    var dy: f64 = undefined;
    if (absx > gmhalf) {
        dy = y - absx;
        dy -= gmhalf;
    } else {
        dy = y - gmhalf;
        dy -= absx;
    }

    var z = absx - 0.5;
    var r = S(absx) * @exp(-y);
    if (x < 0) {
        // The reflection formula for a negative x. sinPi(absx) is not 0:
        // the whole numbers are handled above.
        r = -pi / (sinPi(absx) * absx * r);
        dy = -dy;
        z = -z;
    }
    r += dy * (gmhalf + 0.5) * r / y;
    z = _pow.pow(y, 0.5 * z);
    y = r * z * z;
    return y;
}
