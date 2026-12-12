// SPDX-License-Identifier: MIT
//! The SILK encoder's analysis in floating point: energies and inner
//! products summed in double precision, autocorrelation, the Schur
//! recursion and the step from reflection to prediction coefficients,
//! bandwidth expansion, the sine windows, the LPC residual, Burg's method
//! over several subframes at once, and the partial sorts the searches
//! keep their best candidates with.

/// The energy of `data`, summed in double precision four at a time.
pub fn energy(data: []const f32) f64 {
    var result: f64 = 0;
    var i: usize = 0;
    while (i + 3 < data.len) : (i += 4) {
        result += @as(f64, data[i]) * data[i] + @as(f64, data[i + 1]) * data[i + 1] +
            @as(f64, data[i + 2]) * data[i + 2] + @as(f64, data[i + 3]) * data[i + 3];
    }
    while (i < data.len) : (i += 1) result += @as(f64, data[i]) * data[i];
    return result;
}

/// The inner product of `a` and `b` over `len`, as `energy` sums.
pub fn innerProduct(a: [*]const f32, b: [*]const f32, len: usize) f64 {
    var result: f64 = 0;
    var i: usize = 0;
    while (i + 3 < len) : (i += 4) {
        result += @as(f64, a[i]) * b[i] + @as(f64, a[i + 1]) * b[i + 1] +
            @as(f64, a[i + 2]) * b[i + 2] + @as(f64, a[i + 3]) * b[i + 3];
    }
    while (i < len) : (i += 1) result += @as(f64, a[i]) * b[i];
    return result;
}

/// The first `count` lags of the autocorrelation of `data`.
pub fn autocorrelation(results: []f32, data: []const f32, count_in: usize) void {
    const count = @min(count_in, data.len);
    for (0..count) |i| results[i] = @floatCast(innerProduct(data.ptr, data.ptr + i, data.len - i));
}

/// The reflection coefficients of an autocorrelation (`order` + 1 lags),
/// and the energy left.
pub fn schur(refl_coef: []f32, auto_corr: []const f32, order: usize) f32 {
    var c: [25][2]f64 = undefined;
    for (0..order + 1) |k| {
        c[k][0] = auto_corr[k];
        c[k][1] = auto_corr[k];
    }
    for (0..order) |k| {
        const rc_tmp = -c[k + 1][0] / @max(c[0][1], @as(f64, @as(f32, 1e-9)));
        refl_coef[k] = @floatCast(rc_tmp);
        for (0..order - k) |n| {
            const ctmp1 = c[n + k + 1][0];
            const ctmp2 = c[n][1];
            c[n + k + 1][0] = ctmp1 + ctmp2 * rc_tmp;
            c[n][1] = ctmp2 + ctmp1 * rc_tmp;
        }
    }
    return @floatCast(c[0][1]);
}

/// The prediction coefficients of `order` reflection coefficients.
pub fn k2a(a: []f32, rc: []const f32, order: usize) void {
    for (0..order) |k| {
        const rck = rc[k];
        for (0..(k + 1) >> 1) |n| {
            const tmp1 = a[n];
            const tmp2 = a[k - n - 1];
            a[n] = tmp1 + tmp2 * rck;
            a[k - n - 1] = tmp2 + tmp1 * rck;
        }
        a[k] = -rck;
    }
}

/// Coefficient k times chirp^(k+1).
pub fn bwexpander(ar: []f32, chirp: f32) void {
    var cfac = chirp;
    for (ar[0 .. ar.len - 1]) |*a| {
        a.* *= cfac;
        cfac *= chirp;
    }
    ar[ar.len - 1] *= cfac;
}

/// `px` times the rising (`win_type` 1) or falling (2) half of a sine
/// window of `length` (a multiple of 4).
pub fn applySineWindow(px_win: [*]f32, px: [*]const f32, win_type: u32, length: usize) void {
    const freq: f32 = 3.1415926536 / @as(f32, @floatFromInt(length + 1));
    const c = 2.0 - freq * freq;
    var s0: f32 = 0;
    var s1: f32 = freq;
    if (win_type >= 2) {
        s0 = 1;
        s1 = 0.5 * c;
    }
    var k: usize = 0;
    while (k < length) : (k += 4) {
        px_win[k] = px[k] * 0.5 * (s0 + s1);
        px_win[k + 1] = px[k + 1] * s1;
        s0 = c * s1 - s0;
        px_win[k + 2] = px[k + 2] * 0.5 * (s1 + s0);
        px_win[k + 3] = px[k + 3] * s0;
        s1 = c * s0 - s1;
    }
}

/// The LPC residual of `s` (`length` samples) by `pred_coef`; the first
/// `order` have no history and are 0.
pub fn lpcAnalysisFilter(r_lpc: [*]f32, pred_coef: []const f32, s: [*]const f32, length: usize, order: usize) void {
    var ix = order;
    while (ix < length) : (ix += 1) {
        const p = s + ix - 1;
        var pred: f32 = p[0] * pred_coef[0];
        for (1..order) |j| pred += (p - j)[0] * pred_coef[j];
        r_lpc[ix] = s[ix] - pred;
    }
    @memset(r_lpc[0..order], 0);
}

/// `out` = `gain` times `in`.
pub fn scaleCopy(out: [*]f32, in: [*]const f32, gain: f32, len: usize) void {
    for (0..len) |i| out[i] = gain * in[i];
}

/// The `k` largest of `a` at its front in decreasing order, and where
/// each was in `idx`.
pub fn sortDecreasing(a: []f32, idx: []usize, k: usize) void {
    for (0..k) |i| idx[i] = i;
    for (1..k) |i| {
        const value = a[i];
        var j: usize = i;
        while (j > 0 and value > a[j - 1]) : (j -= 1) {
            a[j] = a[j - 1];
            idx[j] = idx[j - 1];
        }
        a[j] = value;
        idx[j] = i;
    }
    for (k..a.len) |i| {
        const value = a[i];
        if (value > a[k - 1]) {
            var j: usize = k - 1;
            while (j > 0 and value > a[j - 1]) : (j -= 1) {
                a[j] = a[j - 1];
                idx[j] = idx[j - 1];
            }
            a[j] = value;
            idx[j] = i;
        }
    }
}

/// The `k` smallest of `a` at its front in increasing order, and where
/// each was in `idx`.
pub fn sortIncreasing(a: []i32, idx: []usize, k: usize) void {
    for (0..k) |i| idx[i] = i;
    for (1..k) |i| {
        const value = a[i];
        var j: usize = i;
        while (j > 0 and value < a[j - 1]) : (j -= 1) {
            a[j] = a[j - 1];
            idx[j] = idx[j - 1];
        }
        a[j] = value;
        idx[j] = i;
    }
    for (k..a.len) |i| {
        const value = a[i];
        if (value < a[k - 1]) {
            var j: usize = k - 1;
            while (j > 0 and value < a[j - 1]) : (j -= 1) {
                a[j] = a[j - 1];
                idx[j] = idx[j - 1];
            }
            a[j] = value;
            idx[j] = i;
        }
    }
}

/// `x` to the nearest integer, ties to even.
pub fn float2int(x: f32) i32 {
    const r = @round(x);
    if (@abs(x - @trunc(x)) == 0.5) return @intFromFloat(2 * @round(x * 0.5));
    return @intFromFloat(r);
}

/// `x` rounded and held to 16 bits.
pub fn float2short(x: f32) i16 {
    return @intCast(@max(-32768, @min(32767, float2int(@max(-1e9, @min(1e9, x))))));
}

/// 1 / (1 + e^-x).
pub fn sigmoid(x: f32) f32 {
    return @floatCast(1.0 / (1.0 + @exp(-@as(f64, x))));
}

/// log2 as SILK's analysis takes it.
pub fn log2(x: f64) f32 {
    return @floatCast(3.32192809488736 * @log10(x));
}

/// 2^x, in double precision.
pub fn pow2(x: f32) f32 {
    return @floatCast(@exp2(@as(f64, x)));
}

/// Burg's method over `nb_subfr` stacked subframes of `subfr_length`
/// (the first `d` samples of each its history): the `d` prediction
/// coefficients into `a`, the prediction gain held to 1 / `min_inv_gain`;
/// the energy left.
pub fn burg(a: []f32, x: [*]const f32, min_inv_gain: f32, subfr_length: usize, nb_subfr: usize, d: usize) f32 {
    const cond_fac: f64 = @as(f32, 1e-5);
    var c_first_row: [16]f64 = @splat(0);
    var c_last_row: [16]f64 = undefined;
    var caf: [17]f64 = undefined;
    var cab: [17]f64 = undefined;
    var af: [16]f64 = undefined;

    var c0 = energy(x[0 .. nb_subfr * subfr_length]);
    for (0..nb_subfr) |s| {
        const xp = x + s * subfr_length;
        for (1..d + 1) |n| c_first_row[n - 1] += innerProduct(xp, xp + n, subfr_length - n);
    }
    c_last_row = c_first_row;
    caf[0] = c0 + cond_fac * c0 + @as(f32, 1e-9);
    cab[0] = caf[0];
    var inv_gain: f64 = 1;
    var reached_max_gain = false;
    for (0..d) |n| {
        for (0..nb_subfr) |s| {
            const xp = x + s * subfr_length;
            var tmp1: f64 = xp[n];
            var tmp2: f64 = xp[subfr_length - n - 1];
            for (0..n) |k| {
                c_first_row[k] -= xp[n] * xp[n - k - 1];
                c_last_row[k] -= xp[subfr_length - n - 1] * xp[subfr_length - n + k];
                const atmp = af[k];
                tmp1 += xp[n - k - 1] * atmp;
                tmp2 += xp[subfr_length - n + k] * atmp;
            }
            for (0..n + 1) |k| {
                caf[k] -= tmp1 * xp[n - k];
                cab[k] -= tmp2 * xp[subfr_length - n + k - 1];
            }
        }
        var tmp1 = c_first_row[n];
        var tmp2 = c_last_row[n];
        for (0..n) |k| {
            const atmp = af[k];
            tmp1 += c_last_row[n - k - 1] * atmp;
            tmp2 += c_first_row[n - k - 1] * atmp;
        }
        caf[n + 1] = tmp1;
        cab[n + 1] = tmp2;

        var num = cab[n + 1];
        var nrg_b = cab[0];
        var nrg_f = caf[0];
        for (0..n) |k| {
            const atmp = af[k];
            num += cab[n - k] * atmp;
            nrg_b += cab[k + 1] * atmp;
            nrg_f += caf[k + 1] * atmp;
        }
        var rc = -2.0 * num / (nrg_f + nrg_b);
        tmp1 = inv_gain * (1.0 - rc * rc);
        if (tmp1 <= min_inv_gain) {
            rc = @sqrt(1.0 - min_inv_gain / inv_gain);
            if (num > 0) rc = -rc;
            inv_gain = min_inv_gain;
            reached_max_gain = true;
        } else {
            inv_gain = tmp1;
        }
        for (0..(n + 1) >> 1) |k| {
            const t1 = af[k];
            const t2 = af[n - k - 1];
            af[k] = t1 + rc * t2;
            af[n - k - 1] = t2 + rc * t1;
        }
        af[n] = rc;
        if (reached_max_gain) {
            for (n + 1..d) |k| af[k] = 0;
            break;
        }
        for (0..n + 2) |k| {
            const t1 = caf[k];
            caf[k] += rc * cab[n + 1 - k];
            cab[n + 1 - k] += rc * t1;
        }
    }

    if (reached_max_gain) {
        for (0..d) |k| a[k] = @floatCast(-af[k]);
        for (0..nb_subfr) |s| c0 -= energy((x + s * subfr_length)[0..d]);
        return @floatCast(c0 * inv_gain);
    }
    var nrg_f = caf[0];
    var tmp1: f64 = 1;
    for (0..d) |k| {
        const atmp = af[k];
        nrg_f += caf[k + 1] * atmp;
        tmp1 += atmp * atmp;
        a[k] = @floatCast(-atmp);
    }
    nrg_f -= cond_fac * c0 * tmp1;
    return @floatCast(nrg_f);
}
