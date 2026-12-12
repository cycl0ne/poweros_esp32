// SPDX-License-Identifier: MIT
//! The SILK encoder's short-term prediction: the LPC filter of a frame by
//! Burg's method (with the choice of interpolating the first half's NLSFs
//! from the frame before's when that predicts better), the filter's line
//! spectral frequencies, and their quantisation - the first stage's
//! vectors ranked by a weighted error, the best few each coded through
//! a trellis of four states over the second stage's residuals, and the
//! path whose distortion and bits together cost least taken. The
//! decoder's NLSF code (`silk_lpc.zig`) unpacks and decodes the path the
//! same way.

const fix = @import("../silk_fix.zig");
const lpc = @import("../silk_lpc.zig");
const tables = @import("../silk_tables.zig");
const flp = @import("silk_float.zig");

const max_order = lpc.max_order;

/// `x0` moved towards `x1` by `ifact_q2` quarters.
pub fn interpolate(xi: []i16, x0: []const i16, x1: []const i16, ifact_q2: i32, d: usize) void {
    for (0..d) |i| xi[i] = @truncate(@as(i32, x0[i]) + (fix.smulbb(@as(i32, x1[i]) - x0[i], ifact_q2) >> 2));
}

/// The NLSFs (Q15) of a whitening filter in Q16: the roots of its two
/// polynomials found on the cosine table's grid and refined by halving,
/// the filter expanded until all `d` are found.
pub fn a2nlsf(nlsf: []i16, a_q16: []i32, d: usize) void {
    const dd = d >> 1;
    var p: [max_order / 2 + 1]i32 = undefined;
    var q: [max_order / 2 + 1]i32 = undefined;
    a2nlsfInit(a_q16, &p, &q, dd);
    var poly: *[max_order / 2 + 1]i32 = &p;
    var xlo: i32 = tables.lsf_cos_q12[0];
    var ylo = evalPoly(poly, xlo, dd);
    var root_ix: usize = 0;
    if (ylo < 0) {
        nlsf[0] = 0;
        poly = &q;
        ylo = evalPoly(poly, xlo, dd);
        root_ix = 1;
    }
    var k: usize = 1;
    var i: u5 = 0;
    var thr: i32 = 0;
    while (true) {
        var xhi: i32 = tables.lsf_cos_q12[k];
        var yhi = evalPoly(poly, xhi, dd);
        if ((ylo <= 0 and yhi >= thr) or (ylo >= 0 and yhi <= -thr)) {
            thr = if (yhi == 0) 1 else 0;
            var ffrac: i32 = -256;
            for (0..3) |m| {
                const xmid = fix.rshiftRound(xlo + xhi, 1);
                const ymid = evalPoly(poly, xmid, dd);
                if ((ylo <= 0 and ymid >= 0) or (ylo >= 0 and ymid <= 0)) {
                    xhi = xmid;
                    yhi = ymid;
                } else {
                    xlo = xmid;
                    ylo = ymid;
                    ffrac += @as(i32, 128) >> @intCast(m);
                }
            }
            if (fix.abs(ylo) < 65536) {
                const den = ylo - yhi;
                const nom = (ylo << 5) + (den >> 1);
                if (den != 0) ffrac += @divTrunc(nom, den);
            } else {
                ffrac += @divTrunc(ylo, (ylo - yhi) >> 5);
            }
            nlsf[root_ix] = @intCast(@min((@as(i32, @intCast(k)) << 8) + ffrac, 32767));
            root_ix += 1;
            if (root_ix >= d) break;
            poly = if (root_ix & 1 == 0) &p else &q;
            xlo = tables.lsf_cos_q12[k - 1];
            ylo = (1 - @as(i32, @intCast(root_ix & 2))) << 12;
        } else {
            k += 1;
            xlo = xhi;
            ylo = yhi;
            thr = 0;
            if (k > 128) {
                i += 1;
                if (i > 16) {
                    nlsf[0] = @intCast(@divTrunc(@as(i32, 1) << 15, @as(i32, @intCast(d + 1))));
                    for (1..d) |n| nlsf[n] = nlsf[n - 1] + nlsf[0];
                    return;
                }
                lpc.bwexpander32(a_q16[0..d], 65536 - (@as(i32, 1) << i));
                a2nlsfInit(a_q16, &p, &q, dd);
                poly = &p;
                xlo = tables.lsf_cos_q12[0];
                ylo = evalPoly(poly, xlo, dd);
                if (ylo < 0) {
                    nlsf[0] = 0;
                    poly = &q;
                    ylo = evalPoly(poly, xlo, dd);
                    root_ix = 1;
                } else {
                    root_ix = 0;
                }
                k = 1;
            }
        }
    }
}

fn transPoly(p: []i32, dd: usize) void {
    var k: usize = 2;
    while (k <= dd) : (k += 1) {
        var n = dd;
        while (n > k) : (n -= 1) p[n - 2] -= p[n];
        p[k - 2] -= p[k] << 1;
    }
}

fn evalPoly(p: []const i32, x: i32, dd: usize) i32 {
    var y32 = p[dd];
    const x_q16 = x << 4;
    var n = dd;
    while (n > 0) {
        n -= 1;
        y32 = fix.smlaww(p[n], y32, x_q16);
    }
    return y32;
}

fn a2nlsfInit(a_q16: []const i32, p: []i32, q: []i32, dd: usize) void {
    p[dd] = 1 << 16;
    q[dd] = 1 << 16;
    for (0..dd) |k| {
        p[k] = -a_q16[dd - k - 1] - a_q16[dd + k];
        q[k] = -a_q16[dd - k - 1] + a_q16[dd + k];
    }
    var k = dd;
    while (k > 0) : (k -= 1) {
        p[k - 1] -= p[k];
        q[k - 1] += q[k];
    }
    transPoly(p, dd);
    transPoly(q, dd);
}

/// The NLSFs of the float prediction filter `ar`.
pub fn a2nlsfFlp(nlsf_q15: []i16, ar: []const f32, order: usize) void {
    var a_q16: [max_order]i32 = undefined;
    for (0..order) |i| a_q16[i] = flp.float2int(ar[i] * 65536.0);
    a2nlsf(nlsf_q15, &a_q16, order);
}

/// The float prediction filter of the NLSFs, through the decoder's
/// conversion to Q12.
pub fn nlsf2aFlp(ar: []f32, nlsf_q15: []const i16, order: usize) void {
    var a_q12: [max_order]i16 = undefined;
    lpc.nlsf2a(&a_q12, nlsf_q15, order);
    for (0..order) |i| ar[i] = @as(f32, @floatFromInt(a_q12[i])) * (1.0 / 4096.0);
}

/// What the frame's LPC analysis decided.
pub const LpcInput = struct {
    order: usize,
    subfr_length: usize,
    nb_subfr: usize,
    use_interpolated: bool,
    first_frame_after_reset: bool,
};

/// The NLSFs of `x` (`nb_subfr` subframes of `order` history and
/// `subfr_length` samples each), and how much of the frame before's the
/// first half takes (4: none).
pub fn findLpc(nlsf_q15: []i16, interp_q2: *i8, prev_nlsfq_q15: []const i16, x: [*]const f32, min_inv_gain: f32, in: LpcInput, lpc_res: []f32) void {
    const subfr_length = in.subfr_length + in.order;
    var a: [max_order]f32 = undefined;
    var a_tmp: [max_order]f32 = undefined;
    var nlsf0: [max_order]i16 = undefined;
    interp_q2.* = 4;
    var res_nrg = flp.burg(&a, x, min_inv_gain, subfr_length, in.nb_subfr, in.order);
    if (in.use_interpolated and !in.first_frame_after_reset and in.nb_subfr == 4) {
        res_nrg -= flp.burg(&a_tmp, x + 2 * subfr_length, min_inv_gain, subfr_length, 2, in.order);
        a2nlsfFlp(nlsf_q15, &a_tmp, in.order);
        var res_nrg_2nd: f32 = 3.4028234663852886e38;
        var k: i32 = 3;
        while (k >= 0) : (k -= 1) {
            interpolate(&nlsf0, prev_nlsfq_q15, nlsf_q15, k, in.order);
            nlsf2aFlp(&a_tmp, &nlsf0, in.order);
            flp.lpcAnalysisFilter(lpc_res.ptr, a_tmp[0..in.order], x, 2 * subfr_length, in.order);
            const res_nrg_interp: f32 = @floatCast(flp.energy(lpc_res[in.order..subfr_length]) +
                flp.energy(lpc_res[in.order + subfr_length .. 2 * subfr_length]));
            if (res_nrg_interp < res_nrg) {
                res_nrg = res_nrg_interp;
                interp_q2.* = @intCast(k);
            } else if (res_nrg_interp > res_nrg_2nd) {
                break;
            }
            res_nrg_2nd = res_nrg_interp;
        }
    }
    if (interp_q2.* == 4) a2nlsfFlp(nlsf_q15, &a, in.order);
}

/// Each NLSF's weight by how close its neighbours are (Q2).
pub fn weightsLaroia(w: []i16, nlsf: []const i16, d: usize) void {
    const one: i32 = 1 << 17;
    var tmp1 = @divTrunc(one, @max(@as(i32, nlsf[0]), 1));
    var tmp2 = @divTrunc(one, @max(@as(i32, nlsf[1]) - nlsf[0], 1));
    w[0] = @intCast(@min(tmp1 + tmp2, 32767));
    var k: usize = 1;
    while (k < d - 1) : (k += 2) {
        tmp1 = @divTrunc(one, @max(@as(i32, nlsf[k + 1]) - nlsf[k], 1));
        w[k] = @intCast(@min(tmp1 + tmp2, 32767));
        tmp2 = @divTrunc(one, @max(@as(i32, nlsf[k + 2]) - nlsf[k + 1], 1));
        w[k + 1] = @intCast(@min(tmp1 + tmp2, 32767));
    }
    tmp1 = @divTrunc(one, @max((@as(i32, 1) << 15) - nlsf[d - 1], 1));
    w[d - 1] = @intCast(@min(tmp1 + tmp2, 32767));
}

/// The first stage's weighted error for every vector.
fn vq(err_q24: []i32, in_q15: []const i16, cb: *const tables.NlsfCodebook) void {
    const order = cb.order;
    for (0..cb.n_vectors) |i| {
        const cb_q8 = cb.cb1_q8[i * order ..];
        const w_q9 = cb.cb1_wght_q9[i * order ..];
        var sum_error: i32 = 0;
        var pred: i32 = 0;
        var m: usize = order;
        while (m >= 2) {
            m -= 2;
            var diff = @as(i32, in_q15[m + 1]) - (@as(i32, cb_q8[m + 1]) << 7);
            var diffw = fix.smulbb(diff, w_q9[m + 1]);
            sum_error +%= fix.abs(diffw - (pred >> 1));
            pred = diffw;
            diff = @as(i32, in_q15[m]) - (@as(i32, cb_q8[m]) << 7);
            diffw = fix.smulbb(diff, w_q9[m]);
            sum_error +%= fix.abs(diffw - (pred >> 1));
            pred = diffw;
        }
        err_q24[i] = sum_error;
    }
}

const del_dec_states = 4;
const max_amplitude = 4;
const max_amplitude_ext = 10;
const level_adj_q10 = 102;

/// The second stage's residuals through a trellis of four states: the
/// indices into `indices`, the rate-distortion cost in Q25 returned.
fn delDecQuant(indices: []i8, x_q10: []const i16, w_q5: []const i16, pred_coef_q8: []const u8, ec_ix: []const i16, ec_rates_q5: []const u8, quant_step_q16: i32, inv_quant_step_q6: i32, mu_q20: i32, order: usize) i32 {
    var out0_table: [2 * max_amplitude_ext]i32 = undefined;
    var out1_table: [2 * max_amplitude_ext]i32 = undefined;
    var t: i32 = -max_amplitude_ext;
    while (t <= max_amplitude_ext - 1) : (t += 1) {
        var out0: i32 = t << 10;
        var out1: i32 = out0 + 1024;
        if (t > 0) {
            out0 -= level_adj_q10;
            out1 -= level_adj_q10;
        } else if (t == 0) {
            out1 -= level_adj_q10;
        } else if (t == -1) {
            out0 += level_adj_q10;
        } else {
            out0 += level_adj_q10;
            out1 += level_adj_q10;
        }
        const ix: usize = @intCast(t + max_amplitude_ext);
        out0_table[ix] = fix.smulbb(out0, quant_step_q16) >> 16;
        out1_table[ix] = fix.smulbb(out1, quant_step_q16) >> 16;
    }

    var ind: [del_dec_states][max_order]i8 = undefined;
    var prev_out_q10: [2 * del_dec_states]i16 = undefined;
    var rd_q25: [2 * del_dec_states]i32 = undefined;
    var rd_min_q25: [del_dec_states]i32 = undefined;
    var rd_max_q25: [del_dec_states]i32 = undefined;
    var ind_sort: [del_dec_states]usize = undefined;
    var n_states: usize = 1;
    rd_q25[0] = 0;
    prev_out_q10[0] = 0;
    var i = order;
    while (i > 0) {
        i -= 1;
        const rates_q5 = ec_rates_q5[@intCast(ec_ix[i])..];
        const in_q10: i32 = x_q10[i];
        for (0..n_states) |j| {
            const pred_q10 = fix.smulbb(pred_coef_q8[i], prev_out_q10[j]) >> 8;
            const res_q10: i32 = in_q10 - pred_q10;
            var ind_tmp = fix.smulbb(inv_quant_step_q6, res_q10) >> 16;
            ind_tmp = fix.limit(ind_tmp, -max_amplitude_ext, max_amplitude_ext - 1);
            ind[j][i] = @intCast(ind_tmp);
            const tix: usize = @intCast(ind_tmp + max_amplitude_ext);
            const out0: i16 = @truncate(out0_table[tix] + pred_q10);
            const out1: i16 = @truncate(out1_table[tix] + pred_q10);
            prev_out_q10[j] = out0;
            prev_out_q10[j + n_states] = out1;
            var rate0: i32 = undefined;
            var rate1: i32 = undefined;
            if (ind_tmp + 1 >= max_amplitude) {
                if (ind_tmp + 1 == max_amplitude) {
                    rate0 = rates_q5[@intCast(ind_tmp + max_amplitude)];
                    rate1 = 280;
                } else {
                    rate0 = 280 - 43 * max_amplitude + 43 * ind_tmp;
                    rate1 = rate0 + 43;
                }
            } else if (ind_tmp <= -max_amplitude) {
                if (ind_tmp == -max_amplitude) {
                    rate0 = 280;
                    rate1 = rates_q5[@intCast(ind_tmp + 1 + max_amplitude)];
                } else {
                    rate0 = 280 - 43 * max_amplitude - 43 * ind_tmp;
                    rate1 = rate0 - 43;
                }
            } else {
                rate0 = rates_q5[@intCast(ind_tmp + max_amplitude)];
                rate1 = rates_q5[@intCast(ind_tmp + 1 + max_amplitude)];
            }
            const rd_tmp = rd_q25[j];
            var diff: i32 = in_q10 - out0;
            rd_q25[j] = fix.smlabb(rd_tmp +% fix.smulbb(diff, diff) *% w_q5[i], mu_q20, rate0);
            diff = in_q10 - out1;
            rd_q25[j + n_states] = fix.smlabb(rd_tmp +% fix.smulbb(diff, diff) *% w_q5[i], mu_q20, rate1);
        }
        if (n_states <= del_dec_states / 2) {
            for (0..n_states) |j| ind[j + n_states][i] = ind[j][i] + 1;
            n_states <<= 1;
            for (n_states..del_dec_states) |j| ind[j][i] = ind[j - n_states][i];
        } else {
            for (0..del_dec_states) |j| {
                if (rd_q25[j] > rd_q25[j + del_dec_states]) {
                    rd_max_q25[j] = rd_q25[j];
                    rd_min_q25[j] = rd_q25[j + del_dec_states];
                    rd_q25[j] = rd_min_q25[j];
                    rd_q25[j + del_dec_states] = rd_max_q25[j];
                    const tmp = prev_out_q10[j];
                    prev_out_q10[j] = prev_out_q10[j + del_dec_states];
                    prev_out_q10[j + del_dec_states] = tmp;
                    ind_sort[j] = j + del_dec_states;
                } else {
                    rd_min_q25[j] = rd_q25[j];
                    rd_max_q25[j] = rd_q25[j + del_dec_states];
                    ind_sort[j] = j;
                }
            }
            while (true) {
                var min_max: i32 = 0x7FFF_FFFF;
                var max_min: i32 = 0;
                var ind_min_max: usize = 0;
                var ind_max_min: usize = 0;
                for (0..del_dec_states) |j| {
                    if (min_max > rd_max_q25[j]) {
                        min_max = rd_max_q25[j];
                        ind_min_max = j;
                    }
                    if (max_min < rd_min_q25[j]) {
                        max_min = rd_min_q25[j];
                        ind_max_min = j;
                    }
                }
                if (min_max >= max_min) break;
                ind_sort[ind_max_min] = ind_sort[ind_min_max] ^ del_dec_states;
                rd_q25[ind_max_min] = rd_q25[ind_min_max + del_dec_states];
                prev_out_q10[ind_max_min] = prev_out_q10[ind_min_max + del_dec_states];
                rd_min_q25[ind_max_min] = 0;
                rd_max_q25[ind_min_max] = 0x7FFF_FFFF;
                ind[ind_max_min] = ind[ind_min_max];
            }
            for (0..del_dec_states) |j| ind[j][i] += @intCast(ind_sort[j] >> 2);
        }
    }
    var best: usize = 0;
    var min_q25: i32 = 0x7FFF_FFFF;
    for (0..2 * del_dec_states) |j| {
        if (min_q25 > rd_q25[j]) {
            min_q25 = rd_q25[j];
            best = j;
        }
    }
    for (0..order) |j| indices[j] = ind[best & (del_dec_states - 1)][j];
    indices[0] += @intCast(best >> 2);
    return min_q25;
}

/// The NLSFs quantised: `indices` the path, `nlsf_q15` (stabilised on the
/// way in) what it decodes to.
pub fn encode(indices: []i8, nlsf_q15: []i16, cb: *const tables.NlsfCodebook, w_q2: []const i16, mu_q20: i32, n_survivors: usize, signal_type: i32) i32 {
    const order = cb.order;
    lpc.nlsfStabilize(nlsf_q15[0..order], cb.delta_min_q15);
    var err_q24: [32]i32 = undefined;
    vq(&err_q24, nlsf_q15, cb);
    var temp_indices1: [32]usize = undefined;
    flp.sortIncreasing(err_q24[0..cb.n_vectors], &temp_indices1, n_survivors);

    var rd_q25: [32]i32 = undefined;
    var temp_indices2: [16][max_order]i8 = undefined;
    for (0..n_survivors) |s| {
        const ind1 = temp_indices1[s];
        const element = cb.cb1_q8[ind1 * order ..];
        const weight = cb.cb1_wght_q9[ind1 * order ..];
        var res_q10: [max_order]i16 = undefined;
        var w_adj_q5: [max_order]i16 = undefined;
        for (0..order) |i| {
            const nlsf_tmp: i32 = @as(i32, element[i]) << 7;
            const w_tmp: i32 = weight[i];
            res_q10[i] = @truncate(fix.smulbb(@as(i32, nlsf_q15[i]) - nlsf_tmp, w_tmp) >> 14);
            w_adj_q5[i] = @truncate(fix.div32VarQ(w_q2[i], fix.smulbb(w_tmp, w_tmp), 21));
        }
        var ec_ix: [max_order]i16 = undefined;
        var pred_q8: [max_order]u8 = undefined;
        lpc.nlsfUnpack(&ec_ix, &pred_q8, cb, @intCast(ind1));
        rd_q25[s] = delDecQuant(&temp_indices2[s], &res_q10, &w_adj_q5, &pred_q8, &ec_ix, cb.ec_rates_q5, cb.quant_step_q16, cb.inv_quant_step_q6, mu_q20, order);
        const icdf = cb.cb1_icdf[@as(usize, @intCast(signal_type >> 1)) * cb.n_vectors ..];
        const prob_q8: i32 = if (ind1 == 0) 256 - @as(i32, icdf[0]) else @as(i32, icdf[ind1 - 1]) - icdf[ind1];
        const bits_q7 = (8 << 7) - fix.lin2log(prob_q8);
        rd_q25[s] = fix.smlabb(rd_q25[s], bits_q7, mu_q20 >> 2);
    }
    var best: [1]usize = undefined;
    flp.sortIncreasing(rd_q25[0..n_survivors], &best, 1);
    indices[0] = @intCast(temp_indices1[best[0]]);
    @memcpy(indices[1 .. order + 1], temp_indices2[best[0]][0..order]);
    lpc.nlsfDecode(nlsf_q15, indices, cb);
    return rd_q25[0];
}

/// The frame's NLSFs weighted and quantised, and the prediction filters
/// (Q12) of the two halves - the first interpolated from the frame
/// before's when the analysis chose so.
pub fn process(pred_coef_q12: *[2][max_order]i16, nlsf_q15: []i16, prev_nlsfq_q15: []const i16, indices: []i8, interp_q2: i8, cb: *const tables.NlsfCodebook, speech_activity_q8: i32, nb_subfr: usize, use_interpolated: bool, n_survivors: usize, signal_type: i32) void {
    const order = cb.order;
    var mu_q20 = fix.smlawb(3146, -268435, speech_activity_q8);
    if (nb_subfr == 2) mu_q20 += mu_q20 >> 1;
    var w: [max_order]i16 = undefined;
    weightsLaroia(&w, nlsf_q15, order);
    const do_interpolate = use_interpolated and interp_q2 < 4;
    var nlsf0: [max_order]i16 = undefined;
    if (do_interpolate) {
        var w0: [max_order]i16 = undefined;
        interpolate(&nlsf0, prev_nlsfq_q15, nlsf_q15, interp_q2, order);
        weightsLaroia(&w0, &nlsf0, order);
        const i_sqr_q15: i32 = fix.smulbb(interp_q2, interp_q2) << 11;
        for (0..order) |i| w[i] = @truncate((@as(i32, w[i]) >> 1) + (fix.smulbb(w0[i], i_sqr_q15) >> 16));
    }
    _ = encode(indices, nlsf_q15, cb, &w, mu_q20, n_survivors, signal_type);
    lpc.nlsf2a(&pred_coef_q12[1], nlsf_q15, order);
    if (do_interpolate) {
        interpolate(&nlsf0, prev_nlsfq_q15, nlsf_q15, interp_q2, order);
        lpc.nlsf2a(&pred_coef_q12[0], &nlsf0, order);
    } else {
        @memcpy(pred_coef_q12[0][0..order], pred_coef_q12[1][0..order]);
    }
}
