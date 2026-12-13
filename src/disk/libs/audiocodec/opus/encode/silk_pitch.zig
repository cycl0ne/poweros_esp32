// SPDX-License-Identifier: MIT
//! SILK's pitch search, on the LPC residual of 20 ms of history and the
//! frame: first at 4 kHz over every lag from 2 to 18 ms, each scored by
//! its normalised correlation summed over the frame and a little against
//! long lags; then at 8 kHz around the best few, a contour (how the lag
//! moves from subframe to subframe) chosen with each, biased towards the
//! frame before's lag; last, above 8 kHz, at the full rate within two
//! samples of that, over the contours the complexity allows. A frame
//! whose best correlation is too low is unvoiced.

const silk_float = @import("silk_float.zig");
const resample = @import("silk_resample.zig");
const tables = @import("../silk_tables.zig");
const fix = @import("../silk_fix.zig");
const celt_pitch = @import("../pitch.zig");

const ltp_mem_ms = 20;
const subfr_ms = 5;
const min_lag_ms = 2;
const max_lag_ms = 18;
const max_lag_8khz_half = (max_lag_ms * 16 >> 1) + 5;
const nb_stage3_lags = 5;
const nb_cbks_stage3_max = 34;
const scratch_size = 22;

pub const Scratch = struct {
    frame_16_fix: [16 * 40]i16,
    frame_8_fix: [8 * 40]i16,
    frame_4_fix: [4 * 40]i16,
    frame_8khz: [8 * 40]f32,
    frame_4khz: [4 * 40]f32,
    down2_3_buf: [resample.down2_3_buf_len]i32,
    c: [4][max_lag_8khz_half]f32,
    xcorr: [max_lag_ms * 4 - min_lag_ms * 4 + 1]f32,
    d_comp: [max_lag_8khz_half]i16,
    energies_st3: [4][nb_cbks_stage3_max][nb_stage3_lags]f32,
    cross_corr_st3: [4][nb_cbks_stage3_max][nb_stage3_lags]f32,
};

/// What the search found.
pub const Result = struct {
    voiced: bool,
    lag_index: i16 = 0,
    contour_index: i8 = 0,
};

/// The pitch of `frame` (the residual: 20 ms of history, then `nb_subfr`
/// subframes of 5 ms at `fs_khz`): each subframe's lag into `pitch_out`
/// and its correlation into `ltp_corr` (which comes in as the frame
/// before's).
pub fn analysisCore(frame: [*]const f32, pitch_out: *[4]i32, ltp_corr: *f32, prev_lag_in: i32, search_thres1: f32, search_thres2: f32, fs_khz: u32, complexity: u32, nb_subfr: u32, s: *Scratch) Result {
    const fs: i32 = @intCast(fs_khz);
    const nsub: usize = nb_subfr;
    const frame_length = (ltp_mem_ms + nsub * subfr_ms) * fs_khz;
    const frame_length_4khz = (ltp_mem_ms + nsub * subfr_ms) * 4;
    const frame_length_8khz = (ltp_mem_ms + nsub * subfr_ms) * 8;
    const sf_length: usize = subfr_ms * fs_khz;
    const sf_length_4khz = subfr_ms * 4;
    const sf_length_8khz = subfr_ms * 8;
    const min_lag: i32 = min_lag_ms * fs;
    const min_lag_4khz = min_lag_ms * 4;
    const min_lag_8khz = min_lag_ms * 8;
    const max_lag: i32 = max_lag_ms * fs - 1;
    const max_lag_4khz = max_lag_ms * 4;
    const max_lag_8khz = max_lag_ms * 8 - 1;

    // The frame at 8 and 4 kHz.
    if (fs_khz == 16) {
        for (0..frame_length) |i| s.frame_16_fix[i] = silk_float.float2short(frame[i]);
        var state = [2]i32{ 0, 0 };
        resample.down2(&state, &s.frame_8_fix, s.frame_16_fix[0..frame_length]);
        for (0..frame_length_8khz) |i| s.frame_8khz[i] = @floatFromInt(s.frame_8_fix[i]);
    } else if (fs_khz == 12) {
        for (0..frame_length) |i| s.frame_16_fix[i] = silk_float.float2short(frame[i]);
        var state: [6]i32 = @splat(0);
        resample.down2_3(&state, &s.frame_8_fix, s.frame_16_fix[0..frame_length], &s.down2_3_buf);
        for (0..frame_length_8khz) |i| s.frame_8khz[i] = @floatFromInt(s.frame_8_fix[i]);
    } else {
        for (0..frame_length_8khz) |i| s.frame_8_fix[i] = silk_float.float2short(frame[i]);
    }
    var state2 = [2]i32{ 0, 0 };
    resample.down2(&state2, &s.frame_4_fix, s.frame_8_fix[0..frame_length_8khz]);
    for (0..frame_length_4khz) |i| s.frame_4khz[i] = @floatFromInt(s.frame_4_fix[i]);
    // A low-pass.
    var i = frame_length_4khz - 1;
    while (i > 0) : (i -= 1) {
        const sum: i32 = @as(i32, @intFromFloat(s.frame_4khz[i])) + @as(i32, @intFromFloat(s.frame_4khz[i - 1]));
        s.frame_4khz[i] = @floatFromInt(fix.sat16(sum));
    }

    // First stage, at 4 kHz: every lag, over the two halves of the frame.
    for (0..nsub) |k| @memset(&s.c[k], 0);
    var target: [*]const f32 = @as([*]const f32, &s.frame_4khz) + (sf_length_4khz << 2);
    for (0..nsub >> 1) |_| {
        var basis = target - min_lag_4khz;
        const y = target - max_lag_4khz;
        for (0..max_lag_4khz - min_lag_4khz + 1) |j| s.xcorr[j] = celt_pitch.innerProduct(target, y + j, sf_length_8khz);
        var cross_corr: f64 = s.xcorr[max_lag_4khz - min_lag_4khz];
        var normalizer: f64 = silk_float.energy(target[0..sf_length_8khz]) + silk_float.energy(basis[0..sf_length_8khz]) + @as(f32, sf_length_8khz * 4000.0);
        s.c[0][min_lag_4khz] += @floatCast(2 * cross_corr / normalizer);
        for (min_lag_4khz + 1..max_lag_4khz + 1) |d| {
            basis -= 1;
            cross_corr = s.xcorr[max_lag_4khz - d];
            normalizer += @as(f64, basis[0]) * basis[0] - @as(f64, basis[sf_length_8khz]) * basis[sf_length_8khz];
            s.c[0][d] += @floatCast(2 * cross_corr / normalizer);
        }
        target += sf_length_8khz;
    }
    // A little against long lags.
    var d_i: usize = max_lag_4khz;
    while (d_i >= min_lag_4khz) : (d_i -= 1) {
        s.c[0][d_i] -= s.c[0][d_i] * @as(f32, @floatFromInt(d_i)) / 4096.0;
    }

    var d_srch: [24]usize = undefined;
    var length_d_srch: usize = 4 + 2 * complexity;
    silk_float.sortDecreasing(s.c[0][min_lag_4khz .. max_lag_4khz + 1], &d_srch, length_d_srch);
    const cmax = s.c[0][min_lag_4khz];
    if (cmax < 0.2) {
        pitch_out.* = @splat(0);
        ltp_corr.* = 0;
        return .{ .voiced = false };
    }
    const threshold = search_thres1 * cmax;
    for (0..length_d_srch) |j| {
        if (s.c[0][min_lag_4khz + j] > threshold) {
            d_srch[j] = (d_srch[j] + min_lag_4khz) << 1;
        } else {
            length_d_srch = j;
            break;
        }
    }

    // The lags at 8 kHz near those: each and its neighbours, and those
    // whose correlations the contours reach.
    const d_comp = &s.d_comp;
    for (min_lag_8khz - 5..max_lag_8khz + 5) |j| d_comp[j] = 0;
    for (0..length_d_srch) |j| d_comp[d_srch[j]] = 1;
    var j2: usize = max_lag_8khz + 3;
    while (j2 >= min_lag_8khz) : (j2 -= 1) d_comp[j2] += d_comp[j2 - 1] + d_comp[j2 - 2];
    length_d_srch = 0;
    for (min_lag_8khz..max_lag_8khz + 1) |j| {
        if (d_comp[j + 1] > 0) {
            d_srch[length_d_srch] = j;
            length_d_srch += 1;
        }
    }
    j2 = max_lag_8khz + 3;
    while (j2 >= min_lag_8khz) : (j2 -= 1) d_comp[j2] += d_comp[j2 - 1] + d_comp[j2 - 2] + d_comp[j2 - 3];
    var length_d_comp: usize = 0;
    for (min_lag_8khz..max_lag_8khz + 4) |j| {
        if (d_comp[j] > 0) {
            d_comp[length_d_comp] = @intCast(j - 2);
            length_d_comp += 1;
        }
    }

    // Second stage, at 8 kHz: each subframe's normalised correlation at
    // those lags.
    for (0..4) |k| @memset(&s.c[k], 0);
    target = if (fs_khz == 8) frame + ltp_mem_ms * 8 else @as([*]const f32, &s.frame_8khz) + ltp_mem_ms * 8;
    for (0..nsub) |k| {
        const energy_tmp = silk_float.energy(target[0..sf_length_8khz]) + 1.0;
        for (0..length_d_comp) |j| {
            const d: usize = @intCast(d_comp[j]);
            const basis = target - d;
            const cross_corr = silk_float.innerProduct(basis, target, sf_length_8khz);
            if (cross_corr > 0) {
                const nrg = silk_float.energy(basis[0..sf_length_8khz]);
                s.c[k][d] = @floatCast(2 * cross_corr / (nrg + energy_tmp));
            } else {
                s.c[k][d] = 0;
            }
        }
        target += sf_length_8khz;
    }

    var cc_max: f32 = 0;
    var cc_max_b: f32 = -1000;
    var cb_imax: usize = 0;
    var lag: i32 = -1;
    var prev_lag = prev_lag_in;
    var prev_lag_log2: f32 = 0;
    if (prev_lag > 0) {
        if (fs_khz == 12) {
            prev_lag = @divTrunc(prev_lag << 1, 3);
        } else if (fs_khz == 16) {
            prev_lag >>= 1;
        }
        prev_lag_log2 = silk_float.log2(@floatFromInt(prev_lag));
    }
    const nsub_f: f32 = @floatFromInt(nsub);
    const nb_cbk_search: usize = if (nsub == 4) (if (fs_khz == 8 and complexity > 0) 11 else 3) else 3;
    for (d_srch[0..length_d_srch]) |d| {
        var cc: [11]f32 = undefined;
        for (0..nb_cbk_search) |j| {
            cc[j] = 0;
            for (0..nsub) |k| {
                const off: i32 = if (nsub == 4) tables.cb_lags_stage2[k][j] else tables.cb_lags_stage2_10_ms[k][j];
                cc[j] += s.c[k][@intCast(@as(i32, @intCast(d)) + off)];
            }
        }
        var cc_max_new: f32 = -1000;
        var cb_imax_new: usize = 0;
        for (0..nb_cbk_search) |j| {
            if (cc[j] > cc_max_new) {
                cc_max_new = cc[j];
                cb_imax_new = j;
            }
        }
        const lag_log2 = silk_float.log2(@floatFromInt(d));
        var cc_max_new_b = cc_max_new - 0.2 * nsub_f * lag_log2;
        if (prev_lag > 0) {
            var delta = lag_log2 - prev_lag_log2;
            delta *= delta;
            cc_max_new_b -= 0.2 * nsub_f * ltp_corr.* * delta / (delta + 0.5);
        }
        if (cc_max_new_b > cc_max_b and cc_max_new > nsub_f * search_thres2) {
            cc_max_b = cc_max_new_b;
            cc_max = cc_max_new;
            lag = @intCast(d);
            cb_imax = cb_imax_new;
        }
    }
    if (lag == -1) {
        pitch_out.* = @splat(0);
        ltp_corr.* = 0;
        return .{ .voiced = false };
    }
    ltp_corr.* = cc_max / nsub_f;

    if (fs_khz == 8) {
        for (0..nsub) |k| {
            const off: i32 = if (nsub == 4) tables.cb_lags_stage2[k][cb_imax] else tables.cb_lags_stage2_10_ms[k][cb_imax];
            pitch_out[k] = fix.limit(lag + off, min_lag_8khz, max_lag_ms * 8);
        }
        return .{ .voiced = true, .lag_index = @intCast(lag - min_lag_8khz), .contour_index = @intCast(cb_imax) };
    }

    // Third stage, at the full rate, within two samples.
    if (fs_khz == 12) {
        lag = fix.rshiftRound(lag * 3, 1);
    } else {
        lag <<= 1;
    }
    lag = fix.limit(lag, min_lag, max_lag);
    const start_lag = @max(lag - 2, min_lag);
    const end_lag = @min(lag + 2, max_lag);
    var lag_new = lag;
    cb_imax = 0;
    cc_max = -1000;
    calcCorrSt3(&s.cross_corr_st3, frame, start_lag, sf_length, nsub, complexity);
    calcEnergySt3(&s.energies_st3, frame, start_lag, sf_length, nsub, complexity);
    const contour_bias: f32 = 0.05 / @as(f32, @floatFromInt(lag));
    const nb_cbk3: usize = if (nsub == 4) tables.nb_cbk_searchs_stage3[complexity] else 12;
    target = frame + ltp_mem_ms * fs_khz;
    const energy_tmp = silk_float.energy(target[0 .. nsub * sf_length]) + 1.0;
    var lag_counter: usize = 0;
    var d = start_lag;
    while (d <= end_lag) : (d += 1) {
        for (0..nb_cbk3) |j| {
            var cross_corr: f64 = 0;
            var nrg = energy_tmp;
            for (0..nsub) |k| {
                cross_corr += s.cross_corr_st3[k][j][lag_counter];
                nrg += s.energies_st3[k][j][lag_counter];
            }
            var cc_max_new: f32 = 0;
            if (cross_corr > 0) {
                cc_max_new = @floatCast(2 * cross_corr / nrg);
                cc_max_new *= 1.0 - contour_bias * @as(f32, @floatFromInt(j));
            }
            if (cc_max_new > cc_max and d + tables.cb_lags_stage3[0][j] <= max_lag) {
                cc_max = cc_max_new;
                lag_new = d;
                cb_imax = j;
            }
        }
        lag_counter += 1;
    }
    for (0..nsub) |k| {
        const off: i32 = if (nsub == 4) tables.cb_lags_stage3[k][cb_imax] else tables.cb_lags_stage3_10_ms[k][cb_imax];
        pitch_out[k] = fix.limit(lag_new + off, min_lag, max_lag_ms * fs);
    }
    return .{ .voiced = true, .lag_index = @intCast(lag_new - min_lag), .contour_index = @intCast(cb_imax) };
}

fn stage3Tables(nsub: usize, complexity: u32, k: usize) struct { low: i32, high: i32, n: usize } {
    if (nsub == 4) {
        const r = tables.lag_range_stage3[complexity][k];
        return .{ .low = r[0], .high = r[1], .n = tables.nb_cbk_searchs_stage3[complexity] };
    }
    const r = tables.lag_range_stage3_10_ms[k];
    return .{ .low = r[0], .high = r[1], .n = 12 };
}

fn cbLag3(nsub: usize, k: usize, i: usize) i32 {
    return if (nsub == 4) tables.cb_lags_stage3[k][i] else tables.cb_lags_stage3_10_ms[k][i];
}

/// The correlations the third stage needs, each subframe's lags once.
fn calcCorrSt3(out: *[4][nb_cbks_stage3_max][nb_stage3_lags]f32, frame: [*]const f32, start_lag: i32, sf_length: usize, nsub: usize, complexity: u32) void {
    var scratch_mem: [scratch_size]f32 = undefined;
    var target = frame + (sf_length << 2);
    for (0..nsub) |k| {
        const t = stage3Tables(nsub, complexity, k);
        const count: usize = @intCast(t.high - t.low + 1);
        const y = target - @as(usize, @intCast(start_lag + t.high));
        // xcorr[n] is the lag start_lag + high - n.
        for (0..count) |n| {
            const lag_off: usize = @intCast(t.high - (t.low + @as(i32, @intCast(n))));
            scratch_mem[n] = celt_pitch.innerProduct(target, y + lag_off, sf_length);
        }
        for (0..t.n) |i| {
            const idx: usize = @intCast(cbLag3(nsub, k, i) - t.low);
            for (0..nb_stage3_lags) |j| out[k][i][j] = scratch_mem[idx + j];
        }
        target += sf_length;
    }
}

/// The energies the third stage needs, each running from the last.
fn calcEnergySt3(out: *[4][nb_cbks_stage3_max][nb_stage3_lags]f32, frame: [*]const f32, start_lag: i32, sf_length: usize, nsub: usize, complexity: u32) void {
    var scratch_mem: [scratch_size]f32 = undefined;
    var target = frame + (sf_length << 2);
    for (0..nsub) |k| {
        const t = stage3Tables(nsub, complexity, k);
        const basis = target - @as(usize, @intCast(start_lag + t.low));
        var nrg = silk_float.energy(basis[0..sf_length]) + 1e-3;
        scratch_mem[0] = @floatCast(nrg);
        const lag_diff: usize = @intCast(t.high - t.low + 1);
        for (1..lag_diff) |i| {
            nrg -= @as(f64, basis[sf_length - i]) * basis[sf_length - i];
            nrg += @as(f64, (basis - i)[0]) * (basis - i)[0];
            scratch_mem[i] = @floatCast(nrg);
        }
        for (0..t.n) |i| {
            const idx: usize = @intCast(cbLag3(nsub, k, i) - t.low);
            for (0..nb_stage3_lags) |j| out[k][i][j] = scratch_mem[idx + j];
        }
        target += sf_length;
    }
}
