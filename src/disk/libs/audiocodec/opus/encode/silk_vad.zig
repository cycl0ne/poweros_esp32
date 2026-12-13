// SPDX-License-Identifier: MIT
//! SILK's voice activity detector: the frame split into four bands
//! (0-1, 1-2, 2-4 and 4-8 kHz at 16 kHz) by a tree of half-band
//! filters, each band's energy against a noise level that follows the
//! quietest moments, and from the bands' signal-to-noise ratios how
//! likely speech is (`speech_activity_q8`), how the spectrum tilts and
//! how clean each band is (`input_quality_bands_q15`) - which the noise
//! shaping, the rate control and the high-pass look at.

const fix = @import("../silk_fix.zig");

const n_bands = 4;
const subframes_log2 = 2;
const noise_level_smooth_coef_q16 = 1024;
const noise_levels_bias = 50;
const negative_offset_q5 = 128;
const snr_factor_q16 = 45000;
const snr_smooth_coef_q18 = 4096;

const tilt_weights = [n_bands]i32{ 30000, 6000, -12000, -12000 };

/// The half-band filters' all-pass coefficients.
const a_fb1_20: i32 = 5394 << 1;
const a_fb1_21: i32 = -24290;

pub const Vad = struct {
    ana_state: [2]i32 = @splat(0),
    ana_state1: [2]i32 = @splat(0),
    ana_state2: [2]i32 = @splat(0),
    xnrg_subfr: [n_bands]i32 = @splat(0),
    nrg_ratio_smth_q8: [n_bands]i32 = @splat(100 * 256),
    hp_state: i16 = 0,
    nl: [n_bands]i32 = @splat(0),
    inv_nl: [n_bands]i32 = @splat(0),
    noise_level_bias: [n_bands]i32 = @splat(0),
    counter: i32 = 15,
    /// The bands of a frame, side by side.
    x: [400]i16 = undefined,

    pub fn init(v: *Vad) void {
        v.* = .{};
        for (0..n_bands) |b| {
            v.noise_level_bias[b] = @max(@divTrunc(noise_levels_bias, @as(i32, @intCast(b + 1))), 1);
            v.nl[b] = 100 * v.noise_level_bias[b];
            v.inv_nl[b] = @divTrunc(@as(i32, 0x7FFF_FFFF), v.nl[b]);
        }
    }
};

/// What the detector says of a frame.
pub const Activity = struct {
    speech_activity_q8: i32,
    input_tilt_q15: i32,
    input_quality_bands_q15: [n_bands]i32,
};

/// The sigmoid, about, of a Q5 number, in Q15.
pub fn sigmQ15(in_q5: i32) i32 {
    const slope_q10 = [6]i32{ 237, 153, 73, 30, 12, 7 };
    const pos_q15 = [6]i32{ 16384, 23955, 28861, 31213, 32178, 32548 };
    const neg_q15 = [6]i32{ 16384, 8812, 3906, 1554, 589, 219 };
    if (in_q5 < 0) {
        const x = -in_q5;
        if (x >= 6 * 32) return 0;
        const ind: usize = @intCast(x >> 5);
        return neg_q15[ind] - fix.smulbb(slope_q10[ind], x & 0x1F);
    }
    if (in_q5 >= 6 * 32) return 32767;
    const ind: usize = @intCast(in_q5 >> 5);
    return pos_q15[ind] + fix.smulbb(slope_q10[ind], in_q5 & 0x1F);
}

/// a + b of two non-negative numbers, held below 2^31.
pub inline fn addPosSat32(a: i32, b: i32) i32 {
    const sum = a +% b;
    return if (sum < 0) 0x7FFF_FFFF else sum;
}

/// A band split in two: its low half into `out_l`, its high half into
/// `out_h`, each `in.len / 2` samples.
fn anaFiltBank1(in: []const i16, state: *[2]i32, out_l: []i16, out_h: []i16) void {
    for (0..in.len / 2) |k| {
        var in32 = @as(i32, in[2 * k]) << 10;
        var y = in32 -% state[0];
        var x = fix.smlawb(y, y, a_fb1_21);
        const out_1 = state[0] +% x;
        state[0] = in32 +% x;
        in32 = @as(i32, in[2 * k + 1]) << 10;
        y = in32 -% state[1];
        x = fix.smulwb(y, a_fb1_20);
        const out_2 = state[1] +% x;
        state[1] = in32 +% x;
        out_l[k] = fix.sat16(fix.rshiftRound(out_2 +% out_1, 11));
        out_h[k] = fix.sat16(fix.rshiftRound(out_2 -% out_1, 11));
    }
}

/// The frame `in` (`fs_khz` kHz) looked at.
pub fn getSaQ8(v: *Vad, in: []const i16, fs_khz: u32) Activity {
    const frame_length = in.len;
    const dec1 = frame_length >> 1;
    const dec2 = frame_length >> 2;
    var dec = frame_length >> 3;
    var x_offset: [n_bands]usize = undefined;
    x_offset[0] = 0;
    x_offset[1] = dec + dec2;
    x_offset[2] = x_offset[1] + dec;
    x_offset[3] = x_offset[2] + dec2;
    const x = &v.x;

    // The bands: 0-1 kHz (after a high-pass), 1-2, 2-4 and 4-8.
    anaFiltBank1(in, &v.ana_state, x[0..], x[x_offset[3]..]);
    anaFiltBank1(x[0..dec1], &v.ana_state1, x[0..], x[x_offset[2]..]);
    anaFiltBank1(x[0..dec2], &v.ana_state2, x[0..], x[x_offset[1]..]);
    x[dec - 1] >>= 1;
    const hp_state_tmp = x[dec - 1];
    var i = dec - 1;
    while (i > 0) : (i -= 1) {
        x[i - 1] >>= 1;
        x[i] -%= x[i - 1];
    }
    x[0] -%= v.hp_state;
    v.hp_state = hp_state_tmp;

    // Each band's energy, the last of its four subframes counted half
    // (and the other half in the next frame).
    var xnrg: [n_bands]i32 = undefined;
    for (0..n_bands) |b| {
        dec = frame_length >> @intCast(@min(n_bands - b, n_bands - 1));
        const sub_len = dec >> subframes_log2;
        var offset: usize = 0;
        xnrg[b] = v.xnrg_subfr[b];
        var sum_squared: i32 = 0;
        for (0..1 << subframes_log2) |s| {
            sum_squared = 0;
            for (0..sub_len) |j| {
                const t = @as(i32, x[x_offset[b] + j + offset]) >> 3;
                sum_squared = fix.smlabb(sum_squared, t, t);
            }
            if (s < (1 << subframes_log2) - 1) {
                xnrg[b] = addPosSat32(xnrg[b], sum_squared);
            } else {
                xnrg[b] = addPosSat32(xnrg[b], sum_squared >> 1);
            }
            offset += sub_len;
        }
        v.xnrg_subfr[b] = sum_squared;
    }

    noiseLevels(v, &xnrg);

    // The signal-to-noise ratio of each band, and their spread.
    var sum_squared: i32 = 0;
    var input_tilt: i32 = 0;
    var nrg_to_noise_q8: [n_bands]i32 = undefined;
    for (0..n_bands) |b| {
        const speech_nrg = xnrg[b] - v.nl[b];
        if (speech_nrg > 0) {
            if (@as(u32, @bitCast(xnrg[b])) & 0xFF80_0000 == 0) {
                nrg_to_noise_q8[b] = @divTrunc(xnrg[b] << 8, v.nl[b] + 1);
            } else {
                nrg_to_noise_q8[b] = @divTrunc(xnrg[b], (v.nl[b] >> 8) + 1);
            }
            var snr_q7 = fix.lin2log(nrg_to_noise_q8[b]) - 8 * 128;
            sum_squared = fix.smlabb(sum_squared, snr_q7, snr_q7);
            if (speech_nrg < (1 << 20)) {
                snr_q7 = fix.smulwb(fix.lshift(fix.sqrtApprox(speech_nrg), 6), snr_q7);
            }
            input_tilt = fix.smlawb(input_tilt, tilt_weights[b], snr_q7);
        } else {
            nrg_to_noise_q8[b] = 256;
        }
    }
    sum_squared = @divTrunc(sum_squared, n_bands);
    const p_snr_db_q7: i32 = @as(i16, @truncate(3 * fix.sqrtApprox(sum_squared)));
    var sa_q15 = sigmQ15(fix.smulwb(snr_factor_q16, p_snr_db_q7) - negative_offset_q5);

    var act: Activity = undefined;
    act.input_tilt_q15 = fix.lshift(sigmQ15(input_tilt) - 16384, 1);

    // Scaled by the energy above the noise.
    var speech_nrg: i32 = 0;
    for (0..n_bands) |b| speech_nrg += @as(i32, @intCast(b + 1)) * ((xnrg[b] - v.nl[b]) >> 4);
    if (frame_length == 20 * fs_khz) speech_nrg >>= 1;
    if (speech_nrg <= 0) {
        sa_q15 >>= 1;
    } else if (speech_nrg < 16384) {
        speech_nrg = fix.lshift(speech_nrg, 16);
        speech_nrg = fix.sqrtApprox(speech_nrg);
        sa_q15 = fix.smulwb(32768 + speech_nrg, sa_q15);
    }
    act.speech_activity_q8 = @min(sa_q15 >> 7, 255);

    // Each band's quality, from its smoothed ratio.
    var smooth_coef_q16 = fix.smulwb(snr_smooth_coef_q18, fix.smulwb(sa_q15, sa_q15));
    if (frame_length == 10 * fs_khz) smooth_coef_q16 >>= 1;
    for (0..n_bands) |b| {
        v.nrg_ratio_smth_q8[b] = fix.smlawb(v.nrg_ratio_smth_q8[b], nrg_to_noise_q8[b] - v.nrg_ratio_smth_q8[b], smooth_coef_q16);
        const snr_q7 = 3 * (fix.lin2log(v.nrg_ratio_smth_q8[b]) - 8 * 128);
        act.input_quality_bands_q15[b] = sigmQ15((snr_q7 - 16 * 128) >> 4);
    }
    return act;
}

/// The noise levels moved towards the band energies, fast while they are
/// below and slowly while above.
fn noiseLevels(v: *Vad, px: *const [n_bands]i32) void {
    var min_coef: i32 = 0;
    if (v.counter < 1000) {
        min_coef = @divTrunc(@as(i32, 32767), (v.counter >> 4) + 1);
        v.counter += 1;
    }
    for (0..n_bands) |k| {
        var nl = v.nl[k];
        const nrg = addPosSat32(px[k], v.noise_level_bias[k]);
        const inv_nrg = @divTrunc(@as(i32, 0x7FFF_FFFF), nrg);
        var coef: i32 = undefined;
        if (nrg > fix.lshift(nl, 3)) {
            coef = noise_level_smooth_coef_q16 >> 3;
        } else if (nrg < nl) {
            coef = noise_level_smooth_coef_q16;
        } else {
            coef = fix.smulwb(fix.smulww(inv_nrg, nl), noise_level_smooth_coef_q16 << 1);
        }
        coef = @max(coef, min_coef);
        v.inv_nl[k] = fix.smlawb(v.inv_nl[k], inv_nrg - v.inv_nl[k], coef);
        nl = @divTrunc(@as(i32, 0x7FFF_FFFF), v.inv_nl[k]);
        v.nl[k] = @min(nl, 0x00FF_FFFF);
    }
}
