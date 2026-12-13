// SPDX-License-Identifier: MIT
//! The SILK encoder's long-term prediction: for each subframe of a voiced
//! frame the correlations of the pitch residual with itself one lag back
//! (five taps around it), the five-tap filter chosen from one of the
//! three codebooks by what it leaves and what it costs, with a cap on how
//! much prediction gain the frames add up so that a lost packet does not
//! ring on; the residual of that filter, scaled by the subframes' gains,
//! is what the LPC analysis then runs on. Also the energy the
//! quantised LPC filter leaves per subframe, which sets the gains.

const fix = @import("../silk_fix.zig");
const tables = @import("../silk_tables.zig");
const flp = @import("silk_float.zig");
const vad = @import("silk_vad.zig");

pub const ltp_order = 5;

/// X'X of the `order` columns of `x` shifted one sample each (`x` has
/// `l` + `order` - 1 samples).
fn corrMatrix(x: [*]const f32, l: usize, order: usize, xx: []f32) void {
    const ptr1 = x + order - 1;
    var energy = flp.energy(ptr1[0..l]);
    xx[0] = @floatCast(energy);
    for (1..order) |j| {
        energy += @as(f64, (ptr1 - j)[0] * (ptr1 - j)[0] - ptr1[l - j] * ptr1[l - j]);
        xx[j * order + j] = @floatCast(energy);
    }
    var ptr2 = x + order - 2;
    for (1..order) |lag| {
        energy = flp.innerProduct(ptr1, ptr2, l);
        xx[lag * order] = @floatCast(energy);
        xx[lag] = @floatCast(energy);
        for (1..order - lag) |j| {
            energy += @as(f64, (ptr1 - j)[0] * (ptr2 - j)[0] - ptr1[l - j] * ptr2[l - j]);
            xx[(lag + j) * order + j] = @floatCast(energy);
            xx[j * order + lag + j] = @floatCast(energy);
        }
        ptr2 -= 1;
    }
}

/// X't of the same columns and the target `t`.
fn corrVector(x: [*]const f32, t: [*]const f32, l: usize, order: usize, xt: []f32) void {
    var ptr1 = x + order - 1;
    for (0..order) |lag| {
        xt[lag] = @floatCast(flp.innerProduct(ptr1, t, l));
        ptr1 -= 1;
    }
}

/// Each subframe's correlations for the LTP filter search, normalised by
/// its energy.
pub fn find(xx_out: *[4 * 25]f32, x_x: *[4 * 5]f32, r_in: [*]const f32, lag: []const i32, subfr_length: usize, nb_subfr: usize) void {
    var r_ptr = r_in;
    for (0..nb_subfr) |k| {
        const lag_ptr = r_ptr - @as(usize, @intCast(lag[k] + ltp_order / 2));
        const xxk = xx_out[k * 25 ..][0..25];
        const xvk = x_x[k * 5 ..][0..5];
        corrMatrix(lag_ptr, subfr_length, ltp_order, xxk);
        corrVector(lag_ptr, r_ptr, subfr_length, ltp_order, xvk);
        const xx: f32 = @floatCast(flp.energy(r_ptr[0 .. subfr_length + ltp_order]));
        const temp = 1.0 / @max(xx, 0.03 * 0.5 * (xxk[0] + xxk[24]) + 1.0);
        for (xxk) |*v| v.* *= temp;
        for (xvk) |*v| v.* *= temp;
        r_ptr += subfr_length;
    }
}

/// The best vector of one codebook for one subframe.
const VqResult = struct { ind: i8, res_nrg_q15: i32, rate_dist_q8: i32, gain_q7: i32 };

fn vqWMatEc(xx: []const i32, x_x: []const i32, cb: []const [5]i8, cb_gain_q7: []const u8, cl_q5: []const u8, subfr_len: i32, max_gain_q7: i32) VqResult {
    var neg: [5]i32 = undefined;
    for (0..5) |i| neg[i] = -%fix.lshift(x_x[i], 7);
    var r: VqResult = .{ .ind = 0, .res_nrg_q15 = 0x7FFF_FFFF, .rate_dist_q8 = 0x7FFF_FFFF, .gain_q7 = 0 };
    for (cb, 0..) |row, k| {
        const gain_tmp: i32 = cb_gain_q7[k];
        var sum1: i32 = 32801; // 1.001 in Q15
        const penalty = fix.lshift(@max(gain_tmp - max_gain_q7, 0), 11);
        var sum2 = neg[0] +% xx[1] *% row[1];
        sum2 +%= xx[2] *% row[2];
        sum2 +%= xx[3] *% row[3];
        sum2 +%= xx[4] *% row[4];
        sum2 = fix.lshift(sum2, 1);
        sum2 +%= xx[0] *% row[0];
        sum1 = fix.smlawb(sum1, sum2, row[0]);
        sum2 = neg[1] +% xx[7] *% row[2];
        sum2 +%= xx[8] *% row[3];
        sum2 +%= xx[9] *% row[4];
        sum2 = fix.lshift(sum2, 1);
        sum2 +%= xx[6] *% row[1];
        sum1 = fix.smlawb(sum1, sum2, row[1]);
        sum2 = neg[2] +% xx[13] *% row[3];
        sum2 +%= xx[14] *% row[4];
        sum2 = fix.lshift(sum2, 1);
        sum2 +%= xx[12] *% row[2];
        sum1 = fix.smlawb(sum1, sum2, row[2]);
        sum2 = neg[3] +% xx[19] *% row[4];
        sum2 = fix.lshift(sum2, 1);
        sum2 +%= xx[18] *% row[3];
        sum1 = fix.smlawb(sum1, sum2, row[3]);
        sum2 = fix.lshift(neg[4], 1);
        sum2 +%= xx[24] *% row[4];
        sum1 = fix.smlawb(sum1, sum2, row[4]);
        if (sum1 >= 0) {
            const bits_res = fix.smulbb(subfr_len, fix.lin2log(sum1 +% penalty) - (15 << 7));
            const bits_tot = bits_res +% (@as(i32, cl_q5[k]) << 2);
            if (bits_tot <= r.rate_dist_q8) {
                r.rate_dist_q8 = bits_tot;
                r.res_nrg_q15 = sum1 +% penalty;
                r.ind = @intCast(k);
                r.gain_q7 = gain_tmp;
            }
        }
    }
    return r;
}

/// What the LTP quantisation chose.
pub const LtpGains = struct {
    periodicity: i8,
    pred_gain_db: f32,
};

/// The LTP filters quantised: the codebook (`periodicity`) and each
/// subframe's vector into `cbk_index`, the filters into `b` and the
/// prediction gain they reach; `sum_log_gain_q7` carries the gain the
/// frames add up from one to the next.
pub fn quantGains(b: *[4 * 5]f32, cbk_index: []i8, sum_log_gain_q7: *i32, xx_f: []const f32, x_x_f: []const f32, subfr_len: usize, nb_subfr: usize) LtpGains {
    var xx_q17: [4 * 25]i32 = undefined;
    var x_x_q17: [4 * 5]i32 = undefined;
    for (0..nb_subfr * 25) |i| xx_q17[i] = flp.float2int(xx_f[i] * 131072.0);
    for (0..nb_subfr * 5) |i| x_x_q17[i] = flp.float2int(x_x_f[i] * 131072.0);

    var min_rate_dist: i32 = 0x7FFF_FFFF;
    var best_sum_log_gain: i32 = 0;
    var periodicity: usize = 0;
    var res_nrg_q15: i32 = 0;
    var temp_idx: [4]i8 = undefined;
    const gain_safety: i32 = 51; // 0.4 in Q7
    for (0..3) |k| {
        res_nrg_q15 = 0;
        var rate_dist: i32 = 0;
        var sum_log_gain_tmp = sum_log_gain_q7.*;
        for (0..nb_subfr) |j| {
            const max_gain_q7 = fix.log2lin((5333 - sum_log_gain_tmp) + (7 << 7)) - gain_safety;
            const r = vqWMatEc(xx_q17[j * 25 ..][0..25], x_x_q17[j * 5 ..][0..5], tables.ltp_vq_q7[k], tables.ltp_vq_gain_q7[k], tables.ltp_gain_bits_q5[k], @intCast(subfr_len), max_gain_q7);
            temp_idx[j] = r.ind;
            res_nrg_q15 = vad.addPosSat32(res_nrg_q15, r.res_nrg_q15);
            rate_dist = vad.addPosSat32(rate_dist, r.rate_dist_q8);
            sum_log_gain_tmp = @max(0, sum_log_gain_tmp + fix.lin2log(gain_safety + r.gain_q7) - (7 << 7));
        }
        if (rate_dist <= min_rate_dist) {
            min_rate_dist = rate_dist;
            periodicity = k;
            @memcpy(cbk_index[0..nb_subfr], temp_idx[0..nb_subfr]);
            best_sum_log_gain = sum_log_gain_tmp;
        }
    }
    // The prediction gain is measured on the residual of the last
    // codebook tried.
    const cbk = tables.ltp_vq_q7[periodicity];
    for (0..nb_subfr) |j| {
        const row = cbk[@intCast(cbk_index[j])];
        for (0..5) |k| b[j * 5 + k] = @as(f32, @floatFromInt(@as(i32, row[k]) << 7)) * (1.0 / 16384.0);
    }
    res_nrg_q15 = if (nb_subfr == 2) res_nrg_q15 >> 1 else res_nrg_q15 >> 2;
    sum_log_gain_q7.* = best_sum_log_gain;
    const pred_gain_db_q7 = fix.smulbb(-3, fix.lin2log(res_nrg_q15) - (15 << 7));
    return .{ .periodicity = @intCast(periodicity), .pred_gain_db = @as(f32, @floatFromInt(pred_gain_db_q7)) * (1.0 / 128.0) };
}

/// The LTP residual of each subframe (with `pre_length` samples before
/// it), scaled by the inverse of its gain.
pub fn analysisFilter(ltp_res: [*]f32, x: [*]const f32, b: []const f32, pitch_l: []const i32, inv_gains: []const f32, subfr_length: usize, nb_subfr: usize, pre_length: usize) void {
    var x_ptr = x;
    var res_ptr = ltp_res;
    for (0..nb_subfr) |k| {
        var x_lag_ptr = x_ptr - @as(usize, @intCast(pitch_l[k]));
        const inv_gain = inv_gains[k];
        const btmp = b[k * 5 ..][0..5];
        for (0..subfr_length + pre_length) |i| {
            res_ptr[i] = x_ptr[i];
            for (0..5) |j| res_ptr[i] -= btmp[j] * (x_lag_ptr + 2 - j)[0];
            res_ptr[i] *= inv_gain;
            x_lag_ptr += 1;
        }
        res_ptr += subfr_length + pre_length;
        x_ptr += subfr_length;
    }
}

/// The energy the quantised LPC filters leave in each subframe, times
/// its gain squared.
pub fn residualEnergy(nrgs: *[4]f32, x: [*]const f32, a: *const [2][16]f32, gains: []const f32, subfr_length: usize, nb_subfr: usize, order: usize, lpc_res: [*]f32) void {
    const shift = order + subfr_length;
    const res = lpc_res + order;
    flp.lpcAnalysisFilter(lpc_res, a[0][0..order], x, 2 * shift, order);
    nrgs[0] = @floatCast(@as(f64, gains[0] * gains[0]) * flp.energy(res[0..subfr_length]));
    nrgs[1] = @floatCast(@as(f64, gains[1] * gains[1]) * flp.energy((res + shift)[0..subfr_length]));
    if (nb_subfr == 4) {
        flp.lpcAnalysisFilter(lpc_res, a[1][0..order], x + 2 * shift, 2 * shift, order);
        nrgs[2] = @floatCast(@as(f64, gains[2] * gains[2]) * flp.energy(res[0..subfr_length]));
        nrgs[3] = @floatCast(@as(f64, gains[3] * gains[3]) * flp.energy((res + shift)[0..subfr_length]));
    }
}
