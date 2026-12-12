// SPDX-License-Identifier: MIT
//! pow's arithmetic: x to the power y in double precision, for `pow`,
//! `powf` and `powl` (`_math.zig` sets errno around it).
//!
//! Zig's `std.math.pow` multiplies its way up and is some twenty units
//! in the last place off for large exponents; this one stays under one.
//!
//! Ported from musl 1.1.21's `src/math/pow.c`, which is FreeBSD's
//! `/usr/src/lib/msun/src/e_pow.c`:
//!
//!   Copyright (C) 2004 by Sun Microsystems, Inc. All rights reserved.
//!
//!   Permission to use, copy, modify, and distribute this
//!   software is freely granted, provided that this notice
//!   is preserved.
//!
//! **Method.** Let x = 2^n * (1 + f).
//! 1. log2(x) is computed in two pieces, w1 + w2, where w1 has 53 - 24 =
//!    29 trailing zero bits.
//! 2. y * log2(x) = n + y' is made by simulating multi-precision
//!    arithmetic, where |y'| <= 0.5.
//! 3. x^y = 2^n * exp(y' * log 2).
//!
//! **Special cases**, as IEEE 754 and C's annex F have them: anything to
//! the power 0 is 1, and 1 to any power is 1, a NaN among them; otherwise
//! a NaN gives a NaN. A negative x has a power only for a whole y. The
//! rest is in `pow`'s contract.
//!
//! What the original does to raise floating-point exceptions (`huge *
//! huge`, `(x - x) / (x - x)`) answers the value here and raises
//! nothing: the library promises errno alone.

const std = @import("std");
const math = std.math;
const _bits = @import("_bits.zig");
const highWord = _bits.highWord;
const lowWord = _bits.lowWord;
const withHigh = _bits.withHigh;
const withLow = _bits.withLow;

const bp = [2]f64{ 1.0, 1.5 };
const dp_h = [2]f64{ 0.0, 5.84962487220764160156e-01 }; // 0x3FE2B803, 0x40000000
const dp_l = [2]f64{ 0.0, 1.35003920212974897128e-08 }; // 0x3E4CFDEB, 0x43CFD006
const two53: f64 = 9007199254740992.0; // 0x43400000, 0x00000000
const L1: f64 = 5.99999999999994648725e-1; // 0x3FE33333, 0x33333303
const L2: f64 = 4.28571428578550184252e-1; // 0x3FDB6DB6, 0xDB6FABFF
const L3: f64 = 3.33333329818377432918e-1; // 0x3FD55555, 0x518F264D
const L4: f64 = 2.72728123808534006489e-1; // 0x3FD17460, 0xA91D4101
const L5: f64 = 2.30660745775561754067e-1; // 0x3FCD864A, 0x93C9DB65
const L6: f64 = 2.06975017800338417784e-1; // 0x3FCA7E28, 0x4A454EEF
const P1: f64 = 1.66666666666666019037e-1; // 0x3FC55555, 0x5555553E
const P2: f64 = -2.77777777770155933842e-3; // 0xBF66C16C, 0x16BEBD93
const P3: f64 = 6.61375632143793436117e-5; // 0x3F11566A, 0xAF25DE2C
const P4: f64 = -1.65339022054652515390e-6; // 0xBEBBBD41, 0xC5D26BF1
const P5: f64 = 4.13813679705723846039e-8; // 0x3E663769, 0x72BEA4D0
const lg2: f64 = 6.93147180559945286227e-1; // 0x3FE62E42, 0xFEFA39EF
const lg2_h: f64 = 6.93147182464599609375e-1; // 0x3FE62E43, 0x00000000
const lg2_l: f64 = -1.90465429995776804525e-9; // 0xBE205C61, 0x0CA86C39
const ovt: f64 = 8.0085662595372944372e-17; // -(1024-log2(ovfl+.5ulp))
const cp: f64 = 9.61796693925975554329e-1; // 0x3FEEC709, 0xDC3A03FD =2/(3ln2)
const cp_h: f64 = 9.61796700954437255859e-1; // 0x3FEEC709, 0xE0000000 =(float)cp
const cp_l: f64 = -7.02846165095275826516e-9; // 0xBE3E2FE0, 0x145B01F5 =tail of cp_h
const ivln2: f64 = 1.44269504088896338700e0; // 0x3FF71547, 0x652B82FE =1/ln2
const ivln2_h: f64 = 1.44269502162933349609e0; // 0x3FF71547, 0x60000000 =24b 1/ln2
const ivln2_l: f64 = 1.92596299112661746887e-8; // 0x3E54AE0B, 0xF85DDF44 =1/ln2 tail

const inf = math.inf(f64);

/// x to the power y.
pub fn pow(x: f64, y: f64) f64 {
    const hx: i32 = @bitCast(highWord(x));
    const lx = lowWord(x);
    const hy: i32 = @bitCast(highWord(y));
    const ly = lowWord(y);
    var ix: i32 = hx & 0x7fffffff;
    const iy: i32 = hy & 0x7fffffff;

    // x^0 = 1, even if x is a NaN.
    if ((@as(u32, @bitCast(iy)) | ly) == 0) return 1.0;
    // 1^y = 1, even if y is a NaN.
    if (hx == 0x3ff00000 and lx == 0) return 1.0;
    // A NaN if either argument is one.
    if (ix > 0x7ff00000 or (ix == 0x7ff00000 and lx != 0) or
        iy > 0x7ff00000 or (iy == 0x7ff00000 and ly != 0))
        return x + y;

    // Whether y is an odd whole number, when x < 0: 0 for not whole, 1
    // for odd, 2 for even.
    var yisint: i32 = 0;
    if (hx < 0) {
        if (iy >= 0x43400000) {
            yisint = 2; // even
        } else if (iy >= 0x3ff00000) {
            const k = (iy >> 20) - 0x3ff; // the exponent
            if (k > 20) {
                const shift: u5 = @intCast(52 - k);
                const j = ly >> shift;
                if ((j << shift) == ly) yisint = 2 - @as(i32, @intCast(j & 1));
            } else if (ly == 0) {
                const shift: u5 = @intCast(20 - k);
                const j = @as(u32, @bitCast(iy)) >> shift;
                if ((j << shift) == @as(u32, @bitCast(iy))) yisint = 2 - @as(i32, @intCast(j & 1));
            }
        }
    }

    // Special values of y.
    if (ly == 0) {
        if (iy == 0x7ff00000) { // y is +-inf
            if ((@as(u32, @bitCast(ix - 0x3ff00000)) | lx) == 0) return 1.0; // (-1)^+-inf is 1
            if (ix >= 0x3ff00000) return if (hy >= 0) y else 0.0; // (|x| > 1)^+-inf = inf, 0
            return if (hy >= 0) 0.0 else -y; // (|x| < 1)^+-inf = 0, inf
        }
        if (iy == 0x3ff00000) { // y is +-1
            if (hy >= 0) return x;
            return 1.0 / x;
        }
        if (hy == 0x40000000) return x * x; // y is 2
        if (hy == 0x3fe00000) { // y is 0.5
            if (hx >= 0) return @sqrt(x); // x >= +0
        }
    }

    var ax = @abs(x);
    // Special values of x.
    if (lx == 0) {
        if (ix == 0x7ff00000 or ix == 0 or ix == 0x3ff00000) { // x is +-0, +-inf, +-1
            var z = ax;
            if (hy < 0) z = 1.0 / z; // z = 1/|x|
            if (hx < 0) {
                if (((ix - 0x3ff00000) | yisint) == 0) {
                    z = math.nan(f64); // (-1)^(not whole) is a NaN
                } else if (yisint == 1) {
                    z = -z; // (x < 0)^odd = -(|x|^odd)
                }
            }
            return z;
        }
    }

    var s: f64 = 1.0; // the sign of the result
    if (hx < 0) {
        if (yisint == 0) return math.nan(f64); // (x < 0)^(not whole) is a NaN
        if (yisint == 1) s = -1.0; // (x < 0)^odd
    }

    var t1: f64 = undefined;
    var t2: f64 = undefined;
    if (iy > 0x41e00000) { // |y| > 2^31
        if (iy > 0x43f00000) { // |y| > 2^64: must overflow or underflow
            if (ix <= 0x3fefffff) return if (hy < 0) inf else 0.0;
            if (ix >= 0x3ff00000) return if (hy > 0) inf else 0.0;
        }
        // Over or under if x is not close to one.
        if (ix < 0x3fefffff) return if (hy < 0) s * inf else s * 0.0;
        if (ix > 0x3ff00000) return if (hy > 0) s * inf else s * 0.0;
        // Now |1 - x| is tiny, <= 2^-20: log(x) by x - x^2/2 + x^3/3 -
        // x^4/4 suffices.
        const t = ax - 1.0; // t has 20 trailing zeros
        const w = (t * t) * (0.5 - t * (0.3333333333333333333333 - t * 0.25));
        const u = ivln2_h * t; // ivln2_h has 21 significant bits
        const v = t * ivln2_l - w * ivln2;
        t1 = withLow(u + v, 0);
        t2 = v - (t1 - u);
    } else {
        var n: i32 = 0;
        // A subnormal number.
        if (ix < 0x00100000) {
            ax *= two53;
            n -= 53;
            ix = @bitCast(highWord(ax));
        }
        n += (ix >> 20) - 0x3ff;
        const j = ix & 0x000fffff;
        // The interval.
        ix = j | 0x3ff00000; // normalize ix
        var k: usize = 0;
        if (j <= 0x3988E) { // |x| < sqrt(3/2)
            k = 0;
        } else if (j < 0xBB67A) { // |x| < sqrt(3)
            k = 1;
        } else {
            k = 0;
            n += 1;
            ix -= 0x00100000;
        }
        ax = withHigh(ax, @bitCast(ix));

        // ss = s_h + s_l = (x - 1)/(x + 1) or (x - 1.5)/(x + 1.5)
        const u = ax - bp[k]; // bp[0] = 1.0, bp[1] = 1.5
        const v = 1.0 / (ax + bp[k]);
        const ss = u * v;
        const s_h = withLow(ss, 0);
        // t_h = ax + bp[k], its high part
        var t_h = withHigh(0.0, @bitCast(((ix >> 1) | 0x20000000) + 0x00080000 + (@as(i32, @intCast(k)) << 18)));
        var t_l = ax - (t_h - bp[k]);
        const s_l = v * ((u - s_h * t_h) - s_h * t_l);
        // log(ax)
        var s2 = ss * ss;
        var r = s2 * s2 * (L1 + s2 * (L2 + s2 * (L3 + s2 * (L4 + s2 * (L5 + s2 * L6)))));
        r += s_l * (s_h + ss);
        s2 = s_h * s_h;
        t_h = withLow(3.0 + s2 + r, 0);
        t_l = r - ((t_h - 3.0) - s2);
        // u + v = ss * (1 + ...)
        const uh = s_h * t_h;
        const vh = s_l * t_h + t_l * ss;
        // 2/(3 log 2) * (ss + ...)
        const p_h = withLow(uh + vh, 0);
        const p_l = vh - (p_h - uh);
        const z_h = cp_h * p_h; // cp_h + cp_l = 2/(3 log 2)
        const z_l = cp_l * p_h + p_l * cp + dp_l[k];
        // log2(ax) = (ss + ...) * 2/(3 log 2) = n + dp_h + z_h + z_l
        const t: f64 = @floatFromInt(n);
        t1 = withLow(((z_h + z_l) + dp_h[k]) + t, 0);
        t2 = z_l - (((t1 - t) - dp_h[k]) - z_h);
    }

    // y split into y1 + y2, and (y1 + y2) * (t1 + t2).
    const y1 = withLow(y, 0);
    const p_l = (y - y1) * t1 + y * t2;
    var p_h = y1 * t1;
    var z = p_l + p_h;
    var j: i32 = @bitCast(highWord(z));
    const i = lowWord(z);
    if (j >= 0x40900000) { // z >= 1024
        if ((@as(u32, @bitCast(j - 0x40900000)) | i) != 0) return s * inf; // z > 1024: overflow
        if (p_l + ovt > z - p_h) return s * inf; // overflow
    } else if ((j & 0x7fffffff) >= 0x4090cc00) { // z <= -1075
        if (((@as(u32, @bitCast(j)) -% 0xc090cc00) | i) != 0) return s * 0.0; // z < -1075: underflow
        if (p_l <= z - p_h) return s * 0.0; // underflow
    }
    // 2^(p_h + p_l)
    const magnitude = j & 0x7fffffff;
    var k = (magnitude >> 20) - 0x3ff;
    var n: i32 = 0;
    if (magnitude > 0x3fe00000) { // |z| > 0.5: n = [z + 0.5]
        n = j + (@as(i32, 0x00100000) >> @intCast(k + 1));
        k = ((n & 0x7fffffff) >> 20) - 0x3ff; // the new k, for n
        const t = withHigh(0.0, @bitCast(n & ~(@as(i32, 0x000fffff) >> @intCast(k))));
        n = ((n & 0x000fffff) | 0x00100000) >> @intCast(20 - k);
        if (j < 0) n = -n;
        p_h -= t;
    }
    var t = withLow(p_l + p_h, 0);
    const u = t * lg2_h;
    const v = (p_l - (t - p_h)) * lg2 + t * lg2_l;
    z = u + v;
    const w = v - (z - u);
    t = z * z;
    t1 = z - t * (P1 + t * (P2 + t * (P3 + t * (P4 + t * P5))));
    const r = (z * t1) / (t1 - 2.0) - (w + z * w);
    z = 1.0 - (r - z);
    j = @bitCast(highWord(z));
    j +%= n *% (1 << 20);
    if ((j >> 20) <= 0) { // a subnormal result
        z = math.scalbn(z, n);
    } else {
        z = withHigh(z, @bitCast(j));
    }
    return s * z;
}
