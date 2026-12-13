// SPDX-License-Identifier: MIT
//! How SILK shapes its noise and sets its gains, per frame.
//!
//! **Noise shaping** (`analyze`): for each subframe an LPC fit of the
//! windowed signal (warped towards the low frequencies from complexity 4
//! on) is the filter the quantisation noise is given, widened as the
//! signal is more predictable, so that the noise follows the spectrum and
//! hides under it; the subframe's gain is its residual's level, raised
//! or lowered by the SNR the rate affords - more for clean input and
//! voiced frames, less for background at a variable rate. A low shelf
//! and a tilt shape it further, and in a voiced frame its harmonics
//! follow the pitch's. Unvoiced frames whose energy varies little take
//! the larger quantiser offset.
//!
//! **Gains** (`processGains`): lowered where the long-term prediction
//! already gains much, held so the excitation stays in range, quantised
//! (`silk_frame.gainsQuant`), and the rate-distortion weight `lambda` of
//! the quantiser set from the activity, the quality and the offset.

const tables = @import("../silk_tables.zig");
const frame = @import("../silk_frame.zig");
const flp = @import("silk_float.zig");
const enc_frame = @import("silk_frame.zig");
const Channel = enc_frame.Channel;
const Control = enc_frame.Control;

pub const max_shape_order = 24;
const shape_win_max = 15 * 16;

/// The gain of the warped filter `coefs` at DC.
fn warpedGain(coefs: []const f32, lambda_in: f32, order: usize) f32 {
    const lambda = -lambda_in;
    var gain = coefs[order - 1];
    var i = order - 1;
    while (i > 0) {
        i -= 1;
        gain = lambda * gain + coefs[i];
    }
    return 1.0 / (1.0 - lambda * gain);
}

/// A warped filter made monic, its coefficients held to `limit`.
fn warpedTrue2Monic(coefs: []f32, lambda: f32, limit: f32, order: usize) void {
    var i = order - 1;
    while (i > 0) : (i -= 1) coefs[i - 1] -= lambda * coefs[i];
    var gain = (1.0 - lambda * lambda) / (1.0 + lambda * coefs[0]);
    for (coefs[0..order]) |*c| c.* *= gain;
    for (0..10) |iter| {
        var maxabs: f32 = -1;
        var ind: usize = 0;
        for (0..order) |k| {
            const tmp = @abs(coefs[k]);
            if (tmp > maxabs) {
                maxabs = tmp;
                ind = k;
            }
        }
        if (maxabs <= limit) return;
        for (1..order) |k| coefs[k - 1] += lambda * coefs[k];
        gain = 1.0 / gain;
        for (coefs[0..order]) |*c| c.* *= gain;
        const chirp = 0.99 - (0.8 + 0.1 * @as(f32, @floatFromInt(iter))) * (maxabs - limit) / (maxabs * @as(f32, @floatFromInt(ind + 1)));
        flp.bwexpander(coefs[0..order], chirp);
        i = order - 1;
        while (i > 0) : (i -= 1) coefs[i - 1] -= lambda * coefs[i];
        gain = (1.0 - lambda * lambda) / (1.0 + lambda * coefs[0]);
        for (coefs[0..order]) |*c| c.* *= gain;
    }
}

/// A filter's coefficients held to `limit` by bandwidth expansion.
fn limitCoefs(coefs: []f32, limit: f32, order: usize) void {
    for (0..10) |iter| {
        var maxabs: f32 = -1;
        var ind: usize = 0;
        for (0..order) |k| {
            const tmp = @abs(coefs[k]);
            if (tmp > maxabs) {
                maxabs = tmp;
                ind = k;
            }
        }
        if (maxabs <= limit) return;
        const chirp = 0.99 - (0.8 + 0.1 * @as(f32, @floatFromInt(iter))) * (maxabs - limit) / (maxabs * @as(f32, @floatFromInt(ind + 1)));
        flp.bwexpander(coefs[0..order], chirp);
    }
}

/// The autocorrelation of `input` on a frequency axis warped by
/// `warping`: a chain of first-order all-passes, in double precision.
fn warpedAutocorrelation(corr: []f32, input: []const f32, warping: f32, order: usize) void {
    var state: [max_shape_order + 1]f64 = @splat(0);
    var c: [max_shape_order + 1]f64 = @splat(0);
    const w: f64 = warping;
    for (input) |sample| {
        var tmp1: f64 = sample;
        var i: usize = 0;
        while (i < order) : (i += 2) {
            const tmp2 = state[i] + w * state[i + 1] - w * tmp1;
            state[i] = tmp1;
            c[i] += state[0] * tmp1;
            tmp1 = state[i + 1] + w * state[i + 2] - w * tmp2;
            state[i + 1] = tmp2;
            c[i + 1] += state[0] * tmp2;
        }
        state[order] = tmp1;
        c[order] += state[0] * tmp1;
    }
    for (0..order + 1) |i| corr[i] = @floatCast(c[i]);
}

/// The shaping of the frame `x` (its look-ahead before it), from the
/// pitch analysis's residual `pitch_res`.
pub fn analyze(ch: *Channel, ctrl: *Control, pitch_res: [*]const f32, x: [*]const f32) void {
    const fs: f32 = @floatFromInt(ch.fs_khz);
    const activity: f32 = @as(f32, @floatFromInt(ch.speech_activity_q8)) * (1.0 / 256.0);
    const snr_db: f32 = @as(f32, @floatFromInt(ch.snr_db_q7)) * (1.0 / 128.0);
    var snr_adj_db = snr_db;
    ctrl.input_quality = 0.5 * @as(f32, @floatFromInt(ch.input_quality_bands_q15[0] + ch.input_quality_bands_q15[1])) * (1.0 / 32768.0);
    ctrl.coding_quality = flp.sigmoid(0.25 * (snr_adj_db - 20.0));
    // Less SNR for the background, at a variable rate.
    if (!ch.use_cbr) {
        const b = 1.0 - activity;
        snr_adj_db -= 2.0 * ctrl.coding_quality * (0.5 + 0.5 * ctrl.input_quality) * b * b;
    }
    if (ch.indices.signal_type == frame.type_voiced) {
        snr_adj_db += 2.0 * ch.ltp_corr;
    } else {
        snr_adj_db += (-0.4 * snr_db + 6.0) * (1.0 - ctrl.input_quality);
    }

    // The quantiser's offset: the smaller for voiced frames and for
    // unvoiced ones whose energy varies.
    if (ch.indices.signal_type == frame.type_voiced) {
        ch.indices.quant_offset_type = 0;
    } else {
        const n_samples = 2 * ch.fs_khz;
        var energy_variation: f32 = 0;
        var log_energy_prev: f32 = 0;
        const n_segs = 5 * ch.nb_subfr / 2;
        for (0..n_segs) |k| {
            const nrg: f32 = @as(f32, @floatFromInt(n_samples)) + @as(f32, @floatCast(flp.energy(pitch_res[k * n_samples ..][0..n_samples])));
            const log_energy = flp.log2(nrg);
            if (k > 0) energy_variation += @abs(log_energy - log_energy_prev);
            log_energy_prev = log_energy;
        }
        ch.indices.quant_offset_type = if (energy_variation > 0.6 * @as(f32, @floatFromInt(n_segs - 1))) 0 else 1;
    }

    // The more predictable the signal, the narrower the shaping.
    var strength: f32 = 1e-3 * ctrl.pred_gain;
    const bw_exp: f32 = 0.94 / (1.0 + strength * strength);
    const warping: f32 = @as(f32, @floatFromInt(ch.warping_q16)) / 65536.0 + 0.01 * ctrl.coding_quality;
    const order = ch.shaping_order;
    var windowed: [shape_win_max]f32 = undefined;
    var auto_corr: [max_shape_order + 1]f32 = undefined;
    var rc: [max_shape_order + 1]f32 = undefined;
    var x_ptr = x - ch.la_shape;
    for (0..ch.nb_subfr) |k| {
        const flat_part = 3 * ch.fs_khz;
        const slope_part = (ch.shape_win_length - flat_part) / 2;
        flp.applySineWindow(&windowed, x_ptr, 1, slope_part);
        var shift = slope_part;
        @memcpy(windowed[shift..][0..flat_part], x_ptr[shift..][0..flat_part]);
        shift += flat_part;
        flp.applySineWindow(windowed[shift..].ptr, x_ptr + shift, 2, slope_part);
        x_ptr += ch.subfr_length;
        const win = windowed[0..ch.shape_win_length];
        if (ch.warping_q16 > 0) {
            warpedAutocorrelation(&auto_corr, win, warping, order);
        } else {
            flp.autocorrelation(&auto_corr, win, order + 1);
        }
        auto_corr[0] += auto_corr[0] * 3e-5 + 1.0;
        const nrg = flp.schur(&rc, &auto_corr, order);
        const ar = ctrl.ar[k * max_shape_order ..][0..order];
        flp.k2a(ar, &rc, order);
        ctrl.gains[k] = @sqrt(nrg);
        if (ch.warping_q16 > 0) ctrl.gains[k] *= warpedGain(ar, warping, order);
        flp.bwexpander(ar, bw_exp);
        if (ch.warping_q16 > 0) {
            warpedTrue2Monic(ar, warping, 3.999, order);
        } else {
            limitCoefs(ar, 3.999, order);
        }
    }

    // The gains raised or lowered to the SNR, with a floor.
    const gain_mult = flp.pow2(-0.16 * snr_adj_db);
    const gain_add = flp.pow2(0.16 * 2.0);
    for (ctrl.gains[0..ch.nb_subfr]) |*g| g.* = g.* * gain_mult + gain_add;

    // A low shelf, a tilt, and the harmonics.
    strength = 4.0 * (1.0 + 0.5 * (@as(f32, @floatFromInt(ch.input_quality_bands_q15[0])) * (1.0 / 32768.0) - 1.0));
    strength *= activity;
    var tilt: f32 = undefined;
    if (ch.indices.signal_type == frame.type_voiced) {
        for (0..ch.nb_subfr) |k| {
            const b = 0.2 / fs + 3.0 / @as(f32, @floatFromInt(ctrl.pitch_l[k]));
            ctrl.lf_ma_shp[k] = -1.0 + b;
            ctrl.lf_ar_shp[k] = 1.0 - b - b * strength;
        }
        const hp_noise_coef: f32 = 0.25;
        const harm_hp_noise_coef: f32 = 0.35;
        tilt = -hp_noise_coef - (1 - hp_noise_coef) * harm_hp_noise_coef * @as(f32, @floatFromInt(ch.speech_activity_q8)) * (1.0 / 256.0);
    } else {
        const b = 1.3 / fs;
        ctrl.lf_ma_shp[0] = -1.0 + b;
        ctrl.lf_ar_shp[0] = 1.0 - b - b * strength * 0.6;
        for (1..ch.nb_subfr) |k| {
            ctrl.lf_ma_shp[k] = ctrl.lf_ma_shp[0];
            ctrl.lf_ar_shp[k] = ctrl.lf_ar_shp[0];
        }
        tilt = -0.25;
    }
    var harm_shape_gain: f32 = 0;
    if (ch.indices.signal_type == frame.type_voiced) {
        harm_shape_gain = 0.3;
        harm_shape_gain += 0.2 * (1.0 - (1.0 - ctrl.coding_quality) * ctrl.input_quality);
        harm_shape_gain *= @sqrt(ch.ltp_corr);
    }
    for (0..ch.nb_subfr) |k| {
        ch.harm_shape_gain_smth += 0.4 * (harm_shape_gain - ch.harm_shape_gain_smth);
        ctrl.harm_shape_gain[k] = ch.harm_shape_gain_smth;
        ch.tilt_smth += 0.4 * (tilt - ch.tilt_smth);
        ctrl.tilt[k] = ch.tilt_smth;
    }
}

/// The gains made final and quantised, the voiced offset and `lambda`.
pub fn processGains(ch: *Channel, ctrl: *Control, cond: frame.CondCoding) void {
    const nb_subfr = ch.nb_subfr;
    if (ch.indices.signal_type == frame.type_voiced) {
        const s = 1.0 - 0.5 * flp.sigmoid(0.25 * (ctrl.lt_pred_cod_gain - 12.0));
        for (ctrl.gains[0..nb_subfr]) |*g| g.* *= s;
    }
    // Held so that the excitation stays in range.
    const snr_db: f32 = @as(f32, @floatFromInt(ch.snr_db_q7)) * (1.0 / 128.0);
    const inv_max_sqr_val: f32 = @floatCast(@exp2(@as(f64, 0.33 * (21.0 - snr_db))) / @as(f64, @floatFromInt(ch.subfr_length)));
    for (0..nb_subfr) |k| {
        var gain = ctrl.gains[k];
        gain = @sqrt(gain * gain + ctrl.res_nrg[k] * inv_max_sqr_val);
        ctrl.gains[k] = @min(gain, 32767.0);
    }
    var gains_q16: [4]i32 = undefined;
    for (0..nb_subfr) |k| gains_q16[k] = @intFromFloat(ctrl.gains[k] * 65536.0);
    ctrl.gains_unq_q16 = gains_q16;
    ctrl.last_gain_index_prev = ch.last_gain_index;
    frame.gainsQuant(ch.indices.gains[0..nb_subfr], gains_q16[0..nb_subfr], &ch.last_gain_index, cond == .conditionally);
    for (0..nb_subfr) |k| ctrl.gains[k] = @as(f32, @floatFromInt(gains_q16[k])) / 65536.0;

    if (ch.indices.signal_type == frame.type_voiced) {
        ch.indices.quant_offset_type = if (ctrl.lt_pred_cod_gain + @as(f32, @floatFromInt(ch.input_tilt_q15)) * (1.0 / 32768.0) > 1.0) 0 else 1;
    }
    const st: usize = @intCast(ch.indices.signal_type >> 1);
    const qo: usize = @intCast(ch.indices.quant_offset_type);
    const quant_offset = @as(f32, @floatFromInt(tables.quantization_offsets_q10[st][qo])) / 1024.0;
    ctrl.lambda = 1.2 - 0.05 * @as(f32, @floatFromInt(ch.n_states)) - 0.2 * activityOf(ch) - 0.1 * ctrl.input_quality - 0.2 * ctrl.coding_quality + 0.8 * quant_offset;
}

fn activityOf(ch: *const Channel) f32 {
    return @as(f32, @floatFromInt(ch.speech_activity_q8)) * (1.0 / 256.0);
}
