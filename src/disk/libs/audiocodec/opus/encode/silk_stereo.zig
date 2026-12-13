// SPDX-License-Identifier: MIT
//! Two channels as SILK codes them: mid (their mean) and side (half
//! their difference), the side predicted from the mid - below and above
//! about 2 kHz each its own weight - so that only what the mid does not
//! explain is coded. The weights are quantised as the decoder reads
//! them (`silk.zig`), the rate shared between the two by how much the
//! side holds, and a side too weak for its bits is left out (the frame
//! coded mid-only), its width narrowed smoothly to nothing first. The
//! decoder undoes the same prediction with the same interpolation over
//! the first 8 ms.

const fix = @import("../silk_fix.zig");
const tables = @import("../silk_tables.zig");
const RangeEncoder = @import("../range.zig").RangeEncoder;

const interp_len_ms = 8;
const la_shape_ms = 5;

pub const State = struct {
    pred_prev_q13: [2]i32 = @splat(0),
    s_mid: [2]i16 = @splat(0),
    s_side: [2]i16 = @splat(0),
    mid_side_amp_q0: [4]i32 = .{ 0, 1, 0, 1 },
    smth_width_q14: i32 = 16384,
    width_prev_q14: i32 = 0,
    silent_side_len: i32 = 0,
    pred_ix: [3][2][3]i8 = @splat(@splat(@splat(0))),
    mid_only_flags: [3]bool = @splat(false),
};

/// The predictor of `y` from `x` (Q13), and the smoothed amplitudes of
/// `x` and of what the prediction leaves.
fn findPredictor(ratio_q14: *i32, x: []const i16, y: []const i16, mid_res_amp_q0: []i32, smooth_coef_in: i32) i32 {
    const sx = fix.sumSqrShift(x);
    const sy = fix.sumSqrShift(y);
    var scale: u5 = @max(sx.shift, sy.shift);
    scale += scale & 1;
    var nrgy = sy.energy >> (scale - sy.shift);
    var nrgx = sx.energy >> (scale - sx.shift);
    nrgx = @max(nrgx, 1);
    var corr: i32 = 0;
    for (x, y) |a, b| corr +%= fix.smulbb(a, b) >> scale;
    var pred_q13 = fix.div32VarQ(corr, nrgx, 13);
    pred_q13 = fix.limit(pred_q13, -(1 << 14), 1 << 14);
    const pred2_q10 = fix.smulwb(pred_q13, pred_q13);
    const smooth_coef = @max(smooth_coef_in, fix.abs(pred2_q10));
    const half: u5 = scale >> 1;
    mid_res_amp_q0[0] = fix.smlawb(mid_res_amp_q0[0], fix.lshift(fix.sqrtApprox(nrgx), half) - mid_res_amp_q0[0], smooth_coef);
    nrgy = nrgy -% fix.lshift(fix.smulwb(corr, pred_q13), 4);
    nrgy = nrgy +% fix.lshift(fix.smulwb(nrgx, pred2_q10), 6);
    mid_res_amp_q0[1] = fix.smlawb(mid_res_amp_q0[1], fix.lshift(fix.sqrtApprox(nrgy), half) - mid_res_amp_q0[1], smooth_coef);
    ratio_q14.* = fix.div32VarQ(mid_res_amp_q0[1], @max(mid_res_amp_q0[0], 1), 14);
    ratio_q14.* = fix.limit(ratio_q14.*, 0, 32767);
    return pred_q13;
}

/// The two predictors quantised to the table's levels and their fifths:
/// `ix` the indices, `pred_q13` what they decode to (the first less the
/// second, as the decoder applies them).
fn quantPred(pred_q13: *[2]i32, ix: *[2][3]i8) void {
    var quant: i32 = 0;
    for (0..2) |n| {
        var err_min: i32 = 0x7FFF_FFFF;
        search: for (0..tables.stereo_pred_quant_q13.len - 1) |i| {
            const low: i32 = tables.stereo_pred_quant_q13[i];
            const step = fix.smulwb(@as(i32, tables.stereo_pred_quant_q13[i + 1]) - low, 6554);
            for (0..5) |j| {
                const lvl = fix.smlabb(low, step, @intCast(2 * j + 1));
                const err = fix.abs(pred_q13[n] - lvl);
                if (err < err_min) {
                    err_min = err;
                    quant = lvl;
                    ix[n][0] = @intCast(i);
                    ix[n][1] = @intCast(j);
                } else {
                    break :search;
                }
            }
        }
        ix[n][2] = @divTrunc(ix[n][0], 3);
        ix[n][0] -= ix[n][2] * 3;
        pred_q13[n] = quant;
    }
    pred_q13[0] -= pred_q13[1];
}

/// What `toMidSide` decided for a frame.
pub const Split = struct {
    mid_only: bool,
    rates: [2]i32,
};

/// The frame of `x1` and `x2` (each with 2 samples of room before it)
/// made mid and side: the mid in `x1` from 2 before, the side, less its
/// prediction, in `x2` from 1 before; the predictors' indices into `ix`.
/// `to_mono` fades the side out for a stream about to become one
/// channel.
pub fn toMidSide(st: *State, x1: [*]i16, x2: [*]i16, ix: *[2][3]i8, total_rate_in: i32, prev_speech_act_q8: i32, to_mono: bool, fs_khz: u32, frame_length: usize, side: []i16, lp_mid: []i16, hp_mid: []i16, lp_side: []i16, hp_side: []i16) Split {
    const mid = x1 - 2;
    for (0..frame_length + 2) |n| {
        const a: i32 = (x1 - 2)[n];
        const b: i32 = (x2 - 2)[n];
        mid[n] = @truncate(fix.rshiftRound(a + b, 1));
        side[n] = fix.sat16(fix.rshiftRound(a - b, 1));
    }
    mid[0] = st.s_mid[0];
    mid[1] = st.s_mid[1];
    side[0] = st.s_side[0];
    side[1] = st.s_side[1];
    st.s_mid = .{ mid[frame_length], mid[frame_length + 1] };
    st.s_side = .{ side[frame_length], side[frame_length + 1] };

    // Each split at about 2 kHz: a three-tap low-pass and what it leaves.
    for (0..frame_length) |n| {
        const sum = fix.rshiftRound(@as(i32, mid[n]) + mid[n + 2] + (@as(i32, mid[n + 1]) << 1), 2);
        lp_mid[n] = @truncate(sum);
        hp_mid[n] = @truncate(@as(i32, mid[n + 1]) - sum);
    }
    for (0..frame_length) |n| {
        const sum = fix.rshiftRound(@as(i32, side[n]) + side[n + 2] + (@as(i32, side[n + 1]) << 1), 2);
        lp_side[n] = @truncate(sum);
        hp_side[n] = @truncate(@as(i32, side[n + 1]) - sum);
    }

    const fs: i32 = @intCast(fs_khz);
    const is10ms = frame_length == 10 * fs_khz;
    var smooth_coef_q16: i32 = if (is10ms) 328 else 655;
    smooth_coef_q16 = fix.smulwb(fix.smulbb(prev_speech_act_q8, prev_speech_act_q8), smooth_coef_q16);
    var lp_ratio_q14: i32 = undefined;
    var hp_ratio_q14: i32 = undefined;
    var pred_q13: [2]i32 = undefined;
    pred_q13[0] = findPredictor(&lp_ratio_q14, lp_mid[0..frame_length], lp_side[0..frame_length], st.mid_side_amp_q0[0..2], smooth_coef_q16);
    pred_q13[1] = findPredictor(&hp_ratio_q14, hp_mid[0..frame_length], hp_side[0..frame_length], st.mid_side_amp_q0[2..4], smooth_coef_q16);
    var frac_q16 = fix.smlabb(hp_ratio_q14, lp_ratio_q14, 3);
    frac_q16 = @min(frac_q16, 1 << 16);

    var total_rate = total_rate_in - @as(i32, if (is10ms) 1200 else 600);
    if (total_rate < 1) total_rate = 1;
    const min_mid_rate = fix.smlabb(2000, fs, 600);
    const frac_3_q16 = 3 * frac_q16;
    var rates: [2]i32 = undefined;
    var width_q14: i32 = undefined;
    rates[0] = fix.div32VarQ(total_rate, (13 << 16) + frac_3_q16, 16 + 3);
    if (rates[0] < min_mid_rate) {
        rates[0] = min_mid_rate;
        rates[1] = total_rate - rates[0];
        width_q14 = fix.div32VarQ((rates[1] << 1) - min_mid_rate, fix.smulwb((1 << 16) + frac_3_q16, min_mid_rate), 14 + 2);
        width_q14 = fix.limit(width_q14, 0, 1 << 14);
    } else {
        rates[1] = total_rate - rates[0];
        width_q14 = 1 << 14;
    }
    st.smth_width_q14 = @as(i16, @truncate(fix.smlawb(st.smth_width_q14, width_q14 - st.smth_width_q14, smooth_coef_q16)));

    var mid_only = false;
    if (to_mono) {
        width_q14 = 0;
        pred_q13 = .{ 0, 0 };
        quantPred(&pred_q13, ix);
    } else if (st.width_prev_q14 == 0 and (8 * total_rate < 13 * min_mid_rate or fix.smulwb(frac_q16, st.smth_width_q14) < 819)) {
        pred_q13[0] = fix.smulbb(st.smth_width_q14, pred_q13[0]) >> 14;
        pred_q13[1] = fix.smulbb(st.smth_width_q14, pred_q13[1]) >> 14;
        quantPred(&pred_q13, ix);
        width_q14 = 0;
        pred_q13 = .{ 0, 0 };
        rates = .{ total_rate, 0 };
        mid_only = true;
    } else if (st.width_prev_q14 != 0 and (8 * total_rate < 11 * min_mid_rate or fix.smulwb(frac_q16, st.smth_width_q14) < 328)) {
        pred_q13[0] = fix.smulbb(st.smth_width_q14, pred_q13[0]) >> 14;
        pred_q13[1] = fix.smulbb(st.smth_width_q14, pred_q13[1]) >> 14;
        quantPred(&pred_q13, ix);
        width_q14 = 0;
        pred_q13 = .{ 0, 0 };
    } else if (st.smth_width_q14 > 15565) {
        quantPred(&pred_q13, ix);
        width_q14 = 1 << 14;
    } else {
        pred_q13[0] = fix.smulbb(st.smth_width_q14, pred_q13[0]) >> 14;
        pred_q13[1] = fix.smulbb(st.smth_width_q14, pred_q13[1]) >> 14;
        quantPred(&pred_q13, ix);
        width_q14 = st.smth_width_q14;
    }

    // A side left out only once it has been silent for a while.
    if (mid_only) {
        st.silent_side_len += @as(i32, @intCast(frame_length)) - interp_len_ms * fs;
        if (st.silent_side_len < la_shape_ms * fs) {
            mid_only = false;
        } else {
            st.silent_side_len = 10000;
        }
    } else {
        st.silent_side_len = 0;
    }
    if (!mid_only and rates[1] < 1) {
        rates[1] = 1;
        rates[0] = @max(1, total_rate - rates[1]);
    }

    // The side less its prediction, the weights moved from the frame
    // before's over the first 8 ms.
    var pred0_q13 = -st.pred_prev_q13[0];
    var pred1_q13 = -st.pred_prev_q13[1];
    var w_q24 = fix.lshift(st.width_prev_q14, 10);
    const interp_len: usize = interp_len_ms * fs_khz;
    const denom_q16 = @divTrunc(@as(i32, 1) << 16, @as(i32, @intCast(interp_len)));
    const delta0_q13 = -fix.rshiftRound(fix.smulbb(pred_q13[0] - st.pred_prev_q13[0], denom_q16), 16);
    const delta1_q13 = -fix.rshiftRound(fix.smulbb(pred_q13[1] - st.pred_prev_q13[1], denom_q16), 16);
    const deltaw_q24 = fix.lshift(fix.smulwb(width_q14 - st.width_prev_q14, denom_q16), 10);
    for (0..interp_len) |n| {
        pred0_q13 += delta0_q13;
        pred1_q13 += delta1_q13;
        w_q24 += deltaw_q24;
        (x2 - 1)[n] = predictSide(mid, side, n, w_q24, pred0_q13, pred1_q13);
    }
    pred0_q13 = -pred_q13[0];
    pred1_q13 = -pred_q13[1];
    w_q24 = fix.lshift(width_q14, 10);
    for (interp_len..frame_length) |n| (x2 - 1)[n] = predictSide(mid, side, n, w_q24, pred0_q13, pred1_q13);
    st.pred_prev_q13 = .{ @as(i16, @truncate(pred_q13[0])), @as(i16, @truncate(pred_q13[1])) };
    st.width_prev_q14 = @as(i16, @truncate(width_q14));
    return .{ .mid_only = mid_only, .rates = rates };
}

fn predictSide(mid: [*]const i16, side: []const i16, n: usize, w_q24: i32, pred0_q13: i32, pred1_q13: i32) i16 {
    var sum = fix.lshift(@as(i32, mid[n]) + mid[n + 2] + (@as(i32, mid[n + 1]) << 1), 9);
    sum = fix.smlawb(fix.smulwb(w_q24, side[n + 1]), sum, pred0_q13);
    sum = fix.smlawb(sum, @as(i32, mid[n + 1]) << 11, pred1_q13);
    return fix.sat16(fix.rshiftRound(sum, 8));
}

/// The predictors' indices written, as the decoder reads them.
pub fn encodePred(enc: *RangeEncoder, ix: *const [2][3]i8) void {
    enc.icdf(@intCast(5 * @as(i32, ix[0][2]) + ix[1][2]), &tables.stereo_pred_joint_icdf, 8);
    for (0..2) |n| {
        enc.icdf(@intCast(ix[n][0]), &tables.uniform3_icdf, 8);
        enc.icdf(@intCast(ix[n][1]), &tables.uniform5_icdf, 8);
    }
}

/// Whether the frame is mid-only, written.
pub fn encodeMidOnly(enc: *RangeEncoder, mid_only: bool) void {
    enc.icdf(@intFromBool(mid_only), &tables.stereo_only_code_mid_icdf, 8);
}
