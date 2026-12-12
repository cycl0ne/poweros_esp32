// SPDX-License-Identifier: MIT
//! The error function and its complement in double precision, for `erf`,
//! `erfc` and their `float` and `long double` forms. Zig's `std.math`
//! has neither.
//!
//! Ported from musl 1.2.5's `src/math/erf.c`, which is FreeBSD's
//! `/usr/src/lib/msun/src/s_erf.c`:
//!
//!   Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//!
//!   Developed at SunPro, a Sun Microsystems, Inc. business.
//!   Permission to use, copy, modify, and distribute this
//!   software is freely granted, provided that this notice
//!   is preserved.
//!
//! **Method.**
//! 1. For |x| in [0, 0.84375]: erf(x) = x + x * R(x^2), and erfc(x) =
//!    1 - erf(x) for x in [-0.84375, 0.25], 0.5 + ((0.5 - x) - x * R) for
//!    x in [0.25, 0.84375]; R = P/Q, P an odd polynomial of degree 8, Q
//!    one of degree 10.
//! 2. For |x| in [0.84375, 1.25], with s = |x| - 1 and c = 0.84506291151
//!    rounded to single: erf(x) = sign(x) * (c + P1(s)/Q1(s)), erfc(x) =
//!    (1 - c) - P1(s)/Q1(s) for x > 0 and 1 + (c + P1(s)/Q1(s)) for x < 0.
//! 3. For x in [1.25, 1/0.35]: erfc(x) = (1/x) * exp(-x*x - 0.5625 +
//!    R1/S1), erf(x) = 1 - erfc(x), R1 and S1 polynomials in 1/x^2.
//! 4. For x in [1/0.35, 28]: the same with R2 and S2; erf is 1 less
//!    something tiny from 6 on.
//! 5. From 28 on erfc is 0, and 2 for x <= -6.
//!
//! To compute exp(-x*x - 0.5625 + R/S), x is cut to a single-precision
//! s: -x*x = -s*s + (s - x)*(s + x), and the product of two exponentials
//! loses nothing.
//!
//! What the original does to raise floating-point exceptions answers the
//! value here and raises nothing.

const _bits = @import("_bits.zig");
const highWord = _bits.highWord;
const withLow = _bits.withLow;

const erx: f64 = 8.45062911510467529297e-1; // 0x3FEB0AC1, 0x60000000
const efx8: f64 = 1.02703333676410069053e0; // 0x3FF06EBA, 0x8214DB69
const pp0: f64 = 1.28379167095512558561e-1; // 0x3FC06EBA, 0x8214DB68
const pp1: f64 = -3.25042107247001499370e-1; // 0xBFD4CD7D, 0x691CB913
const pp2: f64 = -2.84817495755985104766e-2; // 0xBF9D2A51, 0xDBD7194F
const pp3: f64 = -5.77027029648944159157e-3; // 0xBF77A291, 0x236668E4
const pp4: f64 = -2.37630166566501626084e-5; // 0xBEF8EAD6, 0x120016AC
const qq1: f64 = 3.97917223959155352819e-1; // 0x3FD97779, 0xCDDADC09
const qq2: f64 = 6.50222499887672944485e-2; // 0x3FB0A54C, 0x5536CEBA
const qq3: f64 = 5.08130628187576562776e-3; // 0x3F74D022, 0xC4D36B0F
const qq4: f64 = 1.32494738004321644526e-4; // 0x3F215DC9, 0x221C1A10
const qq5: f64 = -3.96022827877536812320e-6; // 0xBED09C43, 0x42A26120
const pa0: f64 = -2.36211856075265944077e-3; // 0xBF6359B8, 0xBEF77538
const pa1: f64 = 4.14856118683748331666e-1; // 0x3FDA8D00, 0xAD92B34D
const pa2: f64 = -3.72207876035701323847e-1; // 0xBFD7D240, 0xFBB8C3F1
const pa3: f64 = 3.18346619901161753674e-1; // 0x3FD45FCA, 0x805120E4
const pa4: f64 = -1.10894694282396677476e-1; // 0xBFBC6398, 0x3D3E28EC
const pa5: f64 = 3.54783043256182359371e-2; // 0x3FA22A36, 0x599795EB
const pa6: f64 = -2.16637559486879084300e-3; // 0xBF61BF38, 0x0A96073F
const qa1: f64 = 1.06420880400844228286e-1; // 0x3FBB3E66, 0x18EEE323
const qa2: f64 = 5.40397917702171048937e-1; // 0x3FE14AF0, 0x92EB6F33
const qa3: f64 = 7.18286544141962662868e-2; // 0x3FB2635C, 0xD99FE9A7
const qa4: f64 = 1.26171219808761642112e-1; // 0x3FC02660, 0xE763351F
const qa5: f64 = 1.36370839120290507362e-2; // 0x3F8BEDC2, 0x6B51DD1C
const qa6: f64 = 1.19844998467991074170e-2; // 0x3F888B54, 0x5735151D
const ra0: f64 = -9.86494403484714822705e-3; // 0xBF843412, 0x600D6435
const ra1: f64 = -6.93858572707181764372e-1; // 0xBFE63416, 0xE4BA7360
const ra2: f64 = -1.05586262253232909814e1; // 0xC0251E04, 0x41B0E726
const ra3: f64 = -6.23753324503260060396e1; // 0xC04F300A, 0xE4CBA38D
const ra4: f64 = -1.62396669462573470355e2; // 0xC0644CB1, 0x84282266
const ra5: f64 = -1.84605092906711035994e2; // 0xC067135C, 0xEBCCABB2
const ra6: f64 = -8.12874355063065934246e1; // 0xC0545265, 0x57E4D2F2
const ra7: f64 = -9.81432934416914548592e0; // 0xC023A0EF, 0xC69AC25C
const sa1: f64 = 1.96512716674392571292e1; // 0x4033A6B9, 0xBD707687
const sa2: f64 = 1.37657754143519042600e2; // 0x4061350C, 0x526AE721
const sa3: f64 = 4.34565877475229228821e2; // 0x407B290D, 0xD58A1A71
const sa4: f64 = 6.45387271733267880336e2; // 0x40842B19, 0x21EC2868
const sa5: f64 = 4.29008140027567833386e2; // 0x407AD021, 0x57700314
const sa6: f64 = 1.08635005541779435134e2; // 0x405B28A3, 0xEE48AE2C
const sa7: f64 = 6.57024977031928170135e0; // 0x401A47EF, 0x8E484A93
const sa8: f64 = -6.04244152148580987438e-2; // 0xBFAEEFF2, 0xEE749A62
const rb0: f64 = -9.86494292470009928597e-3; // 0xBF843412, 0x39E86F4A
const rb1: f64 = -7.99283237680523006574e-1; // 0xBFE993BA, 0x70C285DE
const rb2: f64 = -1.77579549177547519889e1; // 0xC031C209, 0x555F995A
const rb3: f64 = -1.60636384855821916062e2; // 0xC064145D, 0x43C5ED98
const rb4: f64 = -6.37566443368389627722e2; // 0xC083EC88, 0x1375F228
const rb5: f64 = -1.02509513161107724954e3; // 0xC0900461, 0x6A2E5992
const rb6: f64 = -4.83519191608651397019e2; // 0xC07E384E, 0x9BDC383F
const sb1: f64 = 3.03380607434824582924e1; // 0x403E568B, 0x261D5190
const sb2: f64 = 3.25792512996573918826e2; // 0x40745CAE, 0x221B9F0A
const sb3: f64 = 1.53672958608443695994e3; // 0x409802EB, 0x189D5118
const sb4: f64 = 3.19985821950859553908e3; // 0x40A8FFB7, 0x688C246A
const sb5: f64 = 2.55305040643316442583e3; // 0x40A3F219, 0xCEDF3BE6
const sb6: f64 = 4.74528541206955367215e2; // 0x407DA874, 0xE79FE763
const sb7: f64 = -2.24409524465858183362e1; // 0xC03670E2, 0x42712D62

fn erfc1(x: f64) f64 {
    const s = @abs(x) - 1;
    const P = pa0 + s * (pa1 + s * (pa2 + s * (pa3 + s * (pa4 + s * (pa5 + s * pa6)))));
    const Q = 1 + s * (qa1 + s * (qa2 + s * (qa3 + s * (qa4 + s * (qa5 + s * qa6)))));
    return 1 - erx - P / Q;
}

fn erfc2(ix: u32, x_in: f64) f64 {
    if (ix < 0x3ff40000) return erfc1(x_in); // |x| < 1.25

    const x = @abs(x_in);
    const s = 1 / (x * x);
    var R: f64 = undefined;
    var S: f64 = undefined;
    if (ix < 0x4006db6d) { // |x| < 1/.35 ~ 2.85714
        R = ra0 + s * (ra1 + s * (ra2 + s * (ra3 + s * (ra4 + s * (ra5 + s * (ra6 + s * ra7))))));
        S = 1.0 + s * (sa1 + s * (sa2 + s * (sa3 + s * (sa4 + s * (sa5 + s * (sa6 + s * (sa7 + s * sa8)))))));
    } else { // |x| > 1/.35
        R = rb0 + s * (rb1 + s * (rb2 + s * (rb3 + s * (rb4 + s * (rb5 + s * rb6)))));
        S = 1.0 + s * (sb1 + s * (sb2 + s * (sb3 + s * (sb4 + s * (sb5 + s * (sb6 + s * sb7))))));
    }
    const z = withLow(x, 0);
    return @exp(-z * z - 0.5625) * @exp((z - x) * (z + x) + R / S) / x;
}

/// The error function of x.
pub fn erf(x: f64) f64 {
    var ix = highWord(x);
    const negative = ix >> 31 != 0;
    ix &= 0x7fffffff;
    if (ix >= 0x7ff00000) {
        // erf(nan) = nan, erf(+-inf) = +-1
        if (x != x) return x;
        return if (negative) -1.0 else 1.0;
    }
    if (ix < 0x3feb0000) { // |x| < 0.84375
        if (ix < 0x3e300000) { // |x| < 2^-28
            // avoid underflow
            return 0.125 * (8 * x + efx8 * x);
        }
        const z = x * x;
        const r = pp0 + z * (pp1 + z * (pp2 + z * (pp3 + z * pp4)));
        const s = 1.0 + z * (qq1 + z * (qq2 + z * (qq3 + z * (qq4 + z * qq5))));
        const y = r / s;
        return x + x * y;
    }
    const y = if (ix < 0x40180000) // 0.84375 <= |x| < 6
        1 - erfc2(ix, x)
    else
        1 - 0x1p-1022;
    return if (negative) -y else y;
}

/// 1 - erf(x), without the loss of 1 - erf(x) where erf is near 1.
pub fn erfc(x: f64) f64 {
    var ix = highWord(x);
    const negative = ix >> 31 != 0;
    ix &= 0x7fffffff;
    if (ix >= 0x7ff00000) {
        // erfc(nan) = nan, erfc(+-inf) = 0, 2
        if (x != x) return x;
        return if (negative) 2.0 else 0.0;
    }
    if (ix < 0x3feb0000) { // |x| < 0.84375
        if (ix < 0x3c700000) return 1.0 - x; // |x| < 2^-56
        const z = x * x;
        const r = pp0 + z * (pp1 + z * (pp2 + z * (pp3 + z * pp4)));
        const s = 1.0 + z * (qq1 + z * (qq2 + z * (qq3 + z * (qq4 + z * qq5))));
        const y = r / s;
        if (negative or ix < 0x3fd00000) { // x < 1/4
            return 1.0 - (x + x * y);
        }
        return 0.5 - (x - 0.5 + x * y);
    }
    if (ix < 0x403c0000) { // 0.84375 <= |x| < 28
        return if (negative) 2 - erfc2(ix, x) else erfc2(ix, x);
    }
    return if (negative) 2.0 else 0.0;
}
