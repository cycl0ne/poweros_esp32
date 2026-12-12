// SPDX-License-Identifier: MIT
//! SILK's noise shaping quantiser: the excitation of a frame, a sample at
//! a time, as the decoder will rebuild it - the residual of the input
//! after the short- and long-term predictions from what has been
//! quantised so far, with the error fed back through the shaping filters
//! (the noise shaped like the signal's spectrum and harmonics, so that
//! the signal masks it), rounded to the level whose distortion and rate
//! together cost least. The delayed-decision version keeps up to four
//! candidate sequences, each sample extending every one by its two best
//! levels and dropping the worst, and settles a sample only some
//! samples later (up to 40, less than the pitch lag); its shaping
//! filter can be warped towards the low frequencies.

const fix = @import("../silk_fix.zig");
const lpc = @import("../silk_lpc.zig");
const tables = @import("../silk_tables.zig");
const frame = @import("../silk_frame.zig");

pub const max_frame_length = frame.max_frame_length;
const max_sub_frame_length = frame.max_sub_frame_length;
const ltp_order = frame.ltp_order;
const lpc_buf_length = 16;
pub const max_shape_order = 24;
const harm_shape_fir_taps = 3;
const quant_level_adjust_q10 = 80;
const decision_delay = 40;
pub const max_del_dec_states = 4;

/// What the quantiser carries from one frame to the next.
pub const State = struct {
    xq: [2 * max_frame_length]i16 = @splat(0),
    sltp_shp_q14: [2 * max_frame_length]i32 = @splat(0),
    slpc_q14: [max_sub_frame_length + lpc_buf_length]i32 = @splat(0),
    sar2_q14: [max_shape_order]i32 = @splat(0),
    slf_ar_shp_q14: i32 = 0,
    sdiff_shp_q14: i32 = 0,
    lag_prev: i32 = 0,
    sltp_buf_idx: usize = 0,
    sltp_shp_buf_idx: usize = 0,
    rand_seed: i32 = 0,
    prev_gain_q16: i32 = 65536,
    rewhite_flag: bool = false,
};

/// A frame's quantisation parameters, in the forms the loops take.
pub const Params = struct {
    pred_coef_q12: [2][lpc.max_order]i16,
    ltp_coef_q14: [ltp_order * 4]i16,
    ar_q13: [4 * max_shape_order]i16,
    harm_shape_gain_q14: [4]i32,
    tilt_q14: [4]i32,
    lf_shp_q14: [4]i32,
    gains_q16: [4]i32,
    pitch_l: [4]i32,
    lambda_q10: i32,
    ltp_scale_q14: i32,
};

/// The frame's shape.
pub const Shape = struct {
    ltp_mem_length: usize,
    frame_length: usize,
    subfr_length: usize,
    nb_subfr: usize,
    predict_order: usize,
    shaping_order: usize,
    warping_q16: i32,
    n_states: usize,
};

/// One delayed-decision candidate.
const DelDec = extern struct {
    slpc_q14: [max_sub_frame_length + lpc_buf_length]i32,
    rand_state: [decision_delay]i32,
    q_q10: [decision_delay]i32,
    xq_q14: [decision_delay]i32,
    pred_q15: [decision_delay]i32,
    shape_q14: [decision_delay]i32,
    sar2_q14: [max_shape_order]i32,
    lf_ar_q14: i32,
    diff_q14: i32,
    seed: i32,
    seed_init: i32,
    rd_q10: i32,
};

const Sample = struct {
    q_q10: i32,
    rd_q10: i32,
    xq_q14: i32,
    lf_ar_q14: i32,
    diff_q14: i32,
    sltp_shp_q14: i32,
    lpc_exc_q14: i32,
};

/// The quantiser's working memory.
pub const Scratch = struct {
    sltp_q15: [2 * max_frame_length]i32,
    sltp: [2 * max_frame_length]i16,
    x_sc_q10: [max_sub_frame_length]i32,
    del_dec: [max_del_dec_states]DelDec,
};

/// The frame `x16` quantised into `pulses` (the decoder's excitation);
/// `ind.seed` may change with the delayed decision.
pub fn quantize(nsq: *State, shape: Shape, ind: *frame.Indices, x16: []const i16, pulses: []i8, p: *const Params, s: *Scratch) void {
    if (shape.n_states > 1 or shape.warping_q16 > 0) {
        delDec(nsq, shape, ind, x16, pulses, p, s);
    } else {
        simple(nsq, shape, ind, x16, pulses, p, s);
    }
}

fn harmShapePacked(gain_q14: i32) i32 {
    return (gain_q14 >> 2) | ((gain_q14 >> 1) << 16);
}

/// a + (b * (c >> 16)) >> 16.
inline fn smlawt(a: i32, b: i32, c: i32) i32 {
    return @truncate(@as(i64, a) + ((@as(i64, b) * (c >> 16)) >> 16));
}

inline fn smulwt(a: i32, b: i32) i32 {
    return @truncate((@as(i64, a) * (b >> 16)) >> 16);
}

fn shortPrediction(buf: [*]const i32, coef: []const i16, order: usize) i32 {
    var out: i32 = @intCast(order >> 1);
    for (0..order) |k| out = fix.smlawb(out, (buf - k)[0], coef[k]);
    return out;
}

fn feedbackLoop(data0: i32, data1: []i32, coef: []const i16, order: usize) i32 {
    var tmp2 = data0;
    var tmp1 = data1[0];
    data1[0] = tmp2;
    var out: i32 = @intCast(order >> 1);
    out = fix.smlawb(out, tmp2, coef[0]);
    var j: usize = 2;
    while (j < order) : (j += 2) {
        tmp2 = data1[j - 1];
        data1[j - 1] = tmp1;
        out = fix.smlawb(out, tmp1, coef[j - 1]);
        tmp1 = data1[j];
        data1[j] = tmp2;
        out = fix.smlawb(out, tmp2, coef[j]);
    }
    data1[order - 1] = tmp1;
    out = fix.smlawb(out, tmp1, coef[order - 1]);
    return fix.lshift(out, 1);
}

/// The two levels nearest `r_q10` and what each costs: the first the
/// lower.
const Levels = struct { q1: i32, q2: i32, rd1: i32, rd2: i32 };

fn levels(r_q10: i32, offset_q10: i32, lambda_q10: i32) Levels {
    var q1_q10 = r_q10 - offset_q10;
    var q1_q0 = q1_q10 >> 10;
    if (lambda_q10 > 2048) {
        const rdo_offset = @divTrunc(lambda_q10, 2) - 512;
        if (q1_q10 > rdo_offset) {
            q1_q0 = (q1_q10 - rdo_offset) >> 10;
        } else if (q1_q10 < -rdo_offset) {
            q1_q0 = (q1_q10 + rdo_offset) >> 10;
        } else if (q1_q10 < 0) {
            q1_q0 = -1;
        } else {
            q1_q0 = 0;
        }
    }
    var q2_q10: i32 = undefined;
    var rd1: i32 = undefined;
    var rd2: i32 = undefined;
    if (q1_q0 > 0) {
        q1_q10 = (q1_q0 << 10) - quant_level_adjust_q10 + offset_q10;
        q2_q10 = q1_q10 + 1024;
        rd1 = fix.smulbb(q1_q10, lambda_q10);
        rd2 = fix.smulbb(q2_q10, lambda_q10);
    } else if (q1_q0 == 0) {
        q1_q10 = offset_q10;
        q2_q10 = q1_q10 + 1024 - quant_level_adjust_q10;
        rd1 = fix.smulbb(q1_q10, lambda_q10);
        rd2 = fix.smulbb(q2_q10, lambda_q10);
    } else if (q1_q0 == -1) {
        q2_q10 = offset_q10;
        q1_q10 = q2_q10 - (1024 - quant_level_adjust_q10);
        rd1 = fix.smulbb(-q1_q10, lambda_q10);
        rd2 = fix.smulbb(q2_q10, lambda_q10);
    } else {
        q1_q10 = (q1_q0 << 10) + quant_level_adjust_q10 + offset_q10;
        q2_q10 = q1_q10 + 1024;
        rd1 = fix.smulbb(-q1_q10, lambda_q10);
        rd2 = fix.smulbb(-q2_q10, lambda_q10);
    }
    return .{ .q1 = q1_q10, .q2 = q2_q10, .rd1 = rd1, .rd2 = rd2 };
}

/// The LTP history rewhitened with the current filter, for a voiced
/// subframe that starts a new one.
fn rewhiten(nsq: *State, shape: Shape, s: *Scratch, a_q12: []const i16, lag: i32, k: usize) void {
    const start_idx = shape.ltp_mem_length - @as(usize, @intCast(lag)) - shape.predict_order - ltp_order / 2;
    const len = shape.ltp_mem_length - start_idx;
    lpc.analysisFilter(s.sltp[start_idx..][0..len], nsq.xq[start_idx + k * shape.subfr_length ..][0..len], a_q12, len, shape.predict_order);
    nsq.sltp_buf_idx = shape.ltp_mem_length;
    nsq.rewhite_flag = true;
}

/// The input scaled by the subframe's gain, the rewhitened history to
/// match, and the state scaled when the gain changed.
fn scaleStates(nsq: *State, shape: Shape, x16: []const i16, s: *Scratch, subfr: usize, p: *const Params, signal_type: i32, dd: ?[]DelDec, delay: usize) void {
    const lag: usize = @intCast(p.pitch_l[subfr]);
    var inv_gain_q31 = fix.inverse32VarQ(@max(p.gains_q16[subfr], 1), 47);
    const inv_gain_q26 = fix.rshiftRound(inv_gain_q31, 5);
    for (0..shape.subfr_length) |i| s.x_sc_q10[i] = fix.smulww(x16[i], inv_gain_q26);
    if (nsq.rewhite_flag) {
        if (subfr == 0) inv_gain_q31 = fix.lshift(fix.smulwb(inv_gain_q31, p.ltp_scale_q14), 2);
        for (nsq.sltp_buf_idx - lag - ltp_order / 2..nsq.sltp_buf_idx) |i| s.sltp_q15[i] = fix.smulwb(inv_gain_q31, s.sltp[i]);
    }
    if (p.gains_q16[subfr] != nsq.prev_gain_q16) {
        const gain_adj_q16 = fix.div32VarQ(nsq.prev_gain_q16, p.gains_q16[subfr], 16);
        for (nsq.sltp_shp_buf_idx - shape.ltp_mem_length..nsq.sltp_shp_buf_idx) |i| nsq.sltp_shp_q14[i] = fix.smulww(gain_adj_q16, nsq.sltp_shp_q14[i]);
        if (signal_type == frame.type_voiced and !nsq.rewhite_flag) {
            for (nsq.sltp_buf_idx - lag - ltp_order / 2..nsq.sltp_buf_idx - delay) |i| s.sltp_q15[i] = fix.smulww(gain_adj_q16, s.sltp_q15[i]);
        }
        if (dd) |states| {
            for (states) |*d| {
                d.lf_ar_q14 = fix.smulww(gain_adj_q16, d.lf_ar_q14);
                d.diff_q14 = fix.smulww(gain_adj_q16, d.diff_q14);
                for (d.slpc_q14[0..lpc_buf_length]) |*v| v.* = fix.smulww(gain_adj_q16, v.*);
                for (&d.sar2_q14) |*v| v.* = fix.smulww(gain_adj_q16, v.*);
                for (0..decision_delay) |i| {
                    d.pred_q15[i] = fix.smulww(gain_adj_q16, d.pred_q15[i]);
                    d.shape_q14[i] = fix.smulww(gain_adj_q16, d.shape_q14[i]);
                }
            }
        } else {
            nsq.slf_ar_shp_q14 = fix.smulww(gain_adj_q16, nsq.slf_ar_shp_q14);
            nsq.sdiff_shp_q14 = fix.smulww(gain_adj_q16, nsq.sdiff_shp_q14);
            for (nsq.slpc_q14[0..lpc_buf_length]) |*v| v.* = fix.smulww(gain_adj_q16, v.*);
            for (&nsq.sar2_q14) |*v| v.* = fix.smulww(gain_adj_q16, v.*);
        }
        nsq.prev_gain_q16 = p.gains_q16[subfr];
    }
}

fn simple(nsq: *State, shape: Shape, ind: *frame.Indices, x16_in: []const i16, pulses_in: []i8, p: *const Params, s: *Scratch) void {
    nsq.rand_seed = ind.seed;
    var lag = nsq.lag_prev;
    const offset_q10: i32 = tables.quantization_offsets_q10[@intCast(ind.signal_type >> 1)][@intCast(ind.quant_offset_type)];
    const interp = ind.nlsf_interp_coef_q2 != 4;
    nsq.sltp_shp_buf_idx = shape.ltp_mem_length;
    nsq.sltp_buf_idx = shape.ltp_mem_length;
    var pos: usize = 0;
    for (0..shape.nb_subfr) |k| {
        const a_q12 = p.pred_coef_q12[(k >> 1) | @intFromBool(!interp)][0..shape.predict_order];
        const b_q14 = p.ltp_coef_q14[k * ltp_order ..][0..ltp_order];
        const ar_shp_q13 = p.ar_q13[k * max_shape_order ..][0..shape.shaping_order];
        const harm_packed = harmShapePacked(p.harm_shape_gain_q14[k]);
        nsq.rewhite_flag = false;
        if (ind.signal_type == frame.type_voiced) {
            lag = p.pitch_l[k];
            const mask: usize = if (interp) 1 else 3;
            if (k & mask == 0) rewhiten(nsq, shape, s, a_q12, lag, k);
        }
        scaleStates(nsq, shape, x16_in[pos..], s, k, p, ind.signal_type, null, 0);
        quantizerSimple(nsq, ind.signal_type, s, pulses_in[pos..], nsq.xq[shape.ltp_mem_length + pos ..], a_q12, b_q14, ar_shp_q13, lag, harm_packed, p.tilt_q14[k], p.lf_shp_q14[k], p.gains_q16[k], p.lambda_q10, offset_q10, shape);
        pos += shape.subfr_length;
    }
    nsq.lag_prev = p.pitch_l[shape.nb_subfr - 1];
    moveDown(i16, nsq.xq[0..shape.ltp_mem_length], nsq.xq[shape.frame_length..][0..shape.ltp_mem_length]);
    moveDown(i32, nsq.sltp_shp_q14[0..shape.ltp_mem_length], nsq.sltp_shp_q14[shape.frame_length..][0..shape.ltp_mem_length]);
}

/// `src` moved into `dst`, which begins before it in the same buffer:
/// front to back, so the overlap is read before it is written.
fn moveDown(comptime T: type, dst: []T, src: []const T) void {
    for (dst, 0..) |*d, i| d.* = src[i];
}

fn quantizerSimple(nsq: *State, signal_type: i32, s: *Scratch, pulses: []i8, xq: []i16, a_q12: []const i16, b_q14: []const i16, ar_shp_q13: []const i16, lag: i32, harm_packed: i32, tilt_q14: i32, lf_shp_q14: i32, gain_q16: i32, lambda_q10: i32, offset_q10: i32, shape: Shape) void {
    const length = shape.subfr_length;
    var shp_lag_idx: usize = nsq.sltp_shp_buf_idx + harm_shape_fir_taps / 2 -% @as(usize, @bitCast(@as(isize, lag)));
    var pred_lag_idx: usize = nsq.sltp_buf_idx + ltp_order / 2 -% @as(usize, @bitCast(@as(isize, lag)));
    const gain_q10 = gain_q16 >> 6;
    var lpc_idx: usize = lpc_buf_length - 1;
    for (0..length) |i| {
        nsq.rand_seed = fix.rand(nsq.rand_seed);
        const lpc_pred_q10 = shortPrediction(@as([*]const i32, &nsq.slpc_q14) + lpc_idx, a_q12, shape.predict_order);
        var ltp_pred_q13: i32 = 0;
        if (signal_type == frame.type_voiced) {
            ltp_pred_q13 = 2;
            for (0..5) |t| ltp_pred_q13 = fix.smlawb(ltp_pred_q13, s.sltp_q15[pred_lag_idx - t], b_q14[t]);
            pred_lag_idx += 1;
        }
        var n_ar_q12 = feedbackLoop(nsq.sdiff_shp_q14, nsq.sar2_q14[0..shape.shaping_order], ar_shp_q13, shape.shaping_order);
        n_ar_q12 = fix.smlawb(n_ar_q12, nsq.slf_ar_shp_q14, tilt_q14);
        var n_lf_q12 = fix.smulwb(nsq.sltp_shp_q14[nsq.sltp_shp_buf_idx - 1], lf_shp_q14);
        n_lf_q12 = smlawt(n_lf_q12, nsq.slf_ar_shp_q14, lf_shp_q14);
        var tmp1 = fix.lshift(lpc_pred_q10, 2) -% n_ar_q12;
        tmp1 -%= n_lf_q12;
        if (lag > 0) {
            var n_ltp_q13 = fix.smulwb(fix.addSat32(nsq.sltp_shp_q14[shp_lag_idx], nsq.sltp_shp_q14[shp_lag_idx - 2]), harm_packed);
            n_ltp_q13 = smlawt(n_ltp_q13, nsq.sltp_shp_q14[shp_lag_idx - 1], harm_packed);
            n_ltp_q13 = fix.lshift(n_ltp_q13, 1);
            shp_lag_idx += 1;
            const tmp2 = ltp_pred_q13 -% n_ltp_q13;
            tmp1 = tmp2 +% fix.lshift(tmp1, 1);
            tmp1 = fix.rshiftRound(tmp1, 3);
        } else {
            tmp1 = fix.rshiftRound(tmp1, 2);
        }
        var r_q10 = s.x_sc_q10[i] -% tmp1;
        if (nsq.rand_seed < 0) r_q10 = -%r_q10;
        r_q10 = fix.limit(r_q10, -(31 << 10), 30 << 10);
        const lv = levels(r_q10, offset_q10, lambda_q10);
        var rr = r_q10 - lv.q1;
        const rd1 = fix.smlabb(lv.rd1, rr, rr);
        rr = r_q10 - lv.q2;
        const rd2 = fix.smlabb(lv.rd2, rr, rr);
        const q1_q10 = if (rd2 < rd1) lv.q2 else lv.q1;
        pulses[i] = @truncate(fix.rshiftRound(q1_q10, 10));
        var exc_q14 = fix.lshift(q1_q10, 4);
        if (nsq.rand_seed < 0) exc_q14 = -%exc_q14;
        const lpc_exc_q14 = exc_q14 +% fix.lshift(ltp_pred_q13, 1);
        const xq_q14 = lpc_exc_q14 +% fix.lshift(lpc_pred_q10, 4);
        xq[i] = fix.sat16(fix.rshiftRound(fix.smulww(xq_q14, gain_q10), 8));
        lpc_idx += 1;
        nsq.slpc_q14[lpc_idx] = xq_q14;
        nsq.sdiff_shp_q14 = xq_q14 -% fix.lshift(s.x_sc_q10[i], 4);
        const slf_ar_shp_q14 = nsq.sdiff_shp_q14 -% fix.lshift(n_ar_q12, 2);
        nsq.slf_ar_shp_q14 = slf_ar_shp_q14;
        nsq.sltp_shp_q14[nsq.sltp_shp_buf_idx] = slf_ar_shp_q14 -% fix.lshift(n_lf_q12, 2);
        s.sltp_q15[nsq.sltp_buf_idx] = fix.lshift(lpc_exc_q14, 1);
        nsq.sltp_shp_buf_idx += 1;
        nsq.sltp_buf_idx += 1;
        nsq.rand_seed +%= pulses[i];
    }
    moveDown(i32, nsq.slpc_q14[0..lpc_buf_length], nsq.slpc_q14[length..][0..lpc_buf_length]);
}

fn delDec(nsq: *State, shape: Shape, ind: *frame.Indices, x16_in: []const i16, pulses_in: []i8, p: *const Params, s: *Scratch) void {
    var lag = nsq.lag_prev;
    const n_states = shape.n_states;
    const dds = s.del_dec[0..n_states];
    for (dds, 0..) |*d, k| {
        d.* = @bitCast(@as([@sizeOf(DelDec)]u8, @splat(0)));
        d.seed = @intCast((k + @as(usize, @intCast(ind.seed))) & 3);
        d.seed_init = d.seed;
        d.rd_q10 = 0;
        d.lf_ar_q14 = nsq.slf_ar_shp_q14;
        d.diff_q14 = nsq.sdiff_shp_q14;
        d.shape_q14[0] = nsq.sltp_shp_q14[shape.ltp_mem_length - 1];
        @memcpy(d.slpc_q14[0..lpc_buf_length], nsq.slpc_q14[0..lpc_buf_length]);
        d.sar2_q14 = nsq.sar2_q14;
    }
    const offset_q10: i32 = tables.quantization_offsets_q10[@intCast(ind.signal_type >> 1)][@intCast(ind.quant_offset_type)];
    var smpl_buf_idx: usize = 0;
    var delay: usize = @min(decision_delay, shape.subfr_length);
    if (ind.signal_type == frame.type_voiced) {
        for (0..shape.nb_subfr) |k| delay = @min(delay, @as(usize, @intCast(p.pitch_l[k] - ltp_order / 2 - 1)));
    } else if (lag > 0) {
        delay = @min(delay, @as(usize, @intCast(lag - ltp_order / 2 - 1)));
    }
    const interp = ind.nlsf_interp_coef_q2 != 4;
    var delayed_gain_q10: [decision_delay]i32 = @splat(0);
    const xq_base = shape.ltp_mem_length;
    nsq.sltp_shp_buf_idx = shape.ltp_mem_length;
    nsq.sltp_buf_idx = shape.ltp_mem_length;
    var subfr: usize = 0;
    var pos: usize = 0;
    for (0..shape.nb_subfr) |k| {
        const a_q12 = p.pred_coef_q12[(k >> 1) | @intFromBool(!interp)][0..shape.predict_order];
        const b_q14 = p.ltp_coef_q14[k * ltp_order ..][0..ltp_order];
        const ar_shp_q13 = p.ar_q13[k * max_shape_order ..][0..shape.shaping_order];
        const harm_packed = harmShapePacked(p.harm_shape_gain_q14[k]);
        nsq.rewhite_flag = false;
        if (ind.signal_type == frame.type_voiced) {
            lag = p.pitch_l[k];
            const mask: usize = if (interp) 1 else 3;
            if (k & mask == 0) {
                if (k == 2) {
                    // Settle the first half on its best candidate.
                    var winner: usize = 0;
                    var rd_min = dds[0].rd_q10;
                    for (1..n_states) |i| {
                        if (dds[i].rd_q10 < rd_min) {
                            rd_min = dds[i].rd_q10;
                            winner = i;
                        }
                    }
                    for (dds, 0..) |*d, i| {
                        if (i != winner) d.rd_q10 +%= 0x7FFF_FFFF >> 4;
                    }
                    const w = &dds[winner];
                    var last = smpl_buf_idx + delay;
                    for (0..delay) |i| {
                        last = (last + decision_delay - 1) % decision_delay;
                        pulses_in[pos + i - delay] = @truncate(fix.rshiftRound(w.q_q10[last], 10));
                        nsq.xq[xq_base + pos + i - delay] = fix.sat16(fix.rshiftRound(fix.smulww(w.xq_q14[last], p.gains_q16[1]), 14));
                        nsq.sltp_shp_q14[nsq.sltp_shp_buf_idx - delay + i] = w.shape_q14[last];
                    }
                    subfr = 0;
                }
                rewhiten(nsq, shape, s, a_q12, lag, k);
            }
        }
        scaleStates(nsq, shape, x16_in[pos..], s, k, p, ind.signal_type, dds, delay);
        quantizerDelDec(nsq, dds, ind.signal_type, s, pulses_in, nsq.xq[xq_base..], pos, &delayed_gain_q10, a_q12, b_q14, ar_shp_q13, lag, harm_packed, p.tilt_q14[k], p.lf_shp_q14[k], p.gains_q16[k], p.lambda_q10, offset_q10, subfr, shape, &smpl_buf_idx, delay);
        subfr += 1;
        pos += shape.subfr_length;
    }

    var winner: usize = 0;
    var rd_min = dds[0].rd_q10;
    for (1..n_states) |k| {
        if (dds[k].rd_q10 < rd_min) {
            rd_min = dds[k].rd_q10;
            winner = k;
        }
    }
    const w = &dds[winner];
    ind.seed = @intCast(w.seed_init);
    var last = smpl_buf_idx + delay;
    const gain_q10 = p.gains_q16[shape.nb_subfr - 1] >> 6;
    for (0..delay) |i| {
        last = (last + decision_delay - 1) % decision_delay;
        pulses_in[pos + i - delay] = @truncate(fix.rshiftRound(w.q_q10[last], 10));
        nsq.xq[xq_base + pos + i - delay] = fix.sat16(fix.rshiftRound(fix.smulww(w.xq_q14[last], gain_q10), 8));
        nsq.sltp_shp_q14[nsq.sltp_shp_buf_idx - delay + i] = w.shape_q14[last];
    }
    @memcpy(nsq.slpc_q14[0..lpc_buf_length], w.slpc_q14[shape.subfr_length..][0..lpc_buf_length]);
    nsq.sar2_q14 = w.sar2_q14;
    nsq.slf_ar_shp_q14 = w.lf_ar_q14;
    nsq.sdiff_shp_q14 = w.diff_q14;
    nsq.lag_prev = p.pitch_l[shape.nb_subfr - 1];
    moveDown(i16, nsq.xq[0..shape.ltp_mem_length], nsq.xq[shape.frame_length..][0..shape.ltp_mem_length]);
    moveDown(i32, nsq.sltp_shp_q14[0..shape.ltp_mem_length], nsq.sltp_shp_q14[shape.frame_length..][0..shape.ltp_mem_length]);
}

fn quantizerDelDec(nsq: *State, dds: []DelDec, signal_type: i32, s: *Scratch, pulses: []i8, xq: []i16, pos: usize, delayed_gain_q10: *[decision_delay]i32, a_q12: []const i16, b_q14: []const i16, ar_shp_q13: []const i16, lag: i32, harm_packed: i32, tilt_q14: i32, lf_shp_q14: i32, gain_q16: i32, lambda_q10: i32, offset_q10: i32, subfr: usize, shape: Shape, smpl_buf_idx: *usize, delay: usize) void {
    const n_states = dds.len;
    const order = shape.shaping_order;
    const warping_q16 = shape.warping_q16;
    var sample_state: [max_del_dec_states][2]Sample = undefined;
    var shp_lag_idx: usize = nsq.sltp_shp_buf_idx + harm_shape_fir_taps / 2 -% @as(usize, @bitCast(@as(isize, lag)));
    var pred_lag_idx: usize = nsq.sltp_buf_idx + ltp_order / 2 -% @as(usize, @bitCast(@as(isize, lag)));
    const gain_q10 = gain_q16 >> 6;
    for (0..shape.subfr_length) |i| {
        var ltp_pred_q14: i32 = 0;
        if (signal_type == frame.type_voiced) {
            ltp_pred_q14 = 2;
            for (0..5) |t| ltp_pred_q14 = fix.smlawb(ltp_pred_q14, s.sltp_q15[pred_lag_idx - t], b_q14[t]);
            ltp_pred_q14 = fix.lshift(ltp_pred_q14, 1);
            pred_lag_idx += 1;
        }
        var n_ltp_q14: i32 = 0;
        if (lag > 0) {
            n_ltp_q14 = fix.smulwb(fix.addSat32(nsq.sltp_shp_q14[shp_lag_idx], nsq.sltp_shp_q14[shp_lag_idx - 2]), harm_packed);
            n_ltp_q14 = smlawt(n_ltp_q14, nsq.sltp_shp_q14[shp_lag_idx - 1], harm_packed);
            n_ltp_q14 = ltp_pred_q14 -% fix.lshift(n_ltp_q14, 2);
            shp_lag_idx += 1;
        }
        for (dds, 0..) |*d, k| {
            const ss = &sample_state[k];
            d.seed = fix.rand(d.seed);
            var lpc_pred_q14 = shortPrediction(@as([*]const i32, &d.slpc_q14) + lpc_buf_length - 1 + i, a_q12, shape.predict_order);
            lpc_pred_q14 = fix.lshift(lpc_pred_q14, 4);

            // The shaping filter, warped.
            var tmp2 = fix.smlawb(d.diff_q14, d.sar2_q14[0], warping_q16);
            var tmp1 = fix.smlawb(d.sar2_q14[0], d.sar2_q14[1] -% tmp2, warping_q16);
            d.sar2_q14[0] = tmp2;
            var n_ar_q14: i32 = @intCast(order >> 1);
            n_ar_q14 = fix.smlawb(n_ar_q14, tmp2, ar_shp_q13[0]);
            var j: usize = 2;
            while (j < order) : (j += 2) {
                tmp2 = fix.smlawb(d.sar2_q14[j - 1], d.sar2_q14[j] -% tmp1, warping_q16);
                d.sar2_q14[j - 1] = tmp1;
                n_ar_q14 = fix.smlawb(n_ar_q14, tmp1, ar_shp_q13[j - 1]);
                tmp1 = fix.smlawb(d.sar2_q14[j], d.sar2_q14[j + 1] -% tmp2, warping_q16);
                d.sar2_q14[j] = tmp2;
                n_ar_q14 = fix.smlawb(n_ar_q14, tmp2, ar_shp_q13[j]);
            }
            d.sar2_q14[order - 1] = tmp1;
            n_ar_q14 = fix.smlawb(n_ar_q14, tmp1, ar_shp_q13[order - 1]);
            n_ar_q14 = fix.lshift(n_ar_q14, 1);
            n_ar_q14 = fix.smlawb(n_ar_q14, d.lf_ar_q14, tilt_q14);
            n_ar_q14 = fix.lshift(n_ar_q14, 2);
            var n_lf_q14 = fix.smulwb(d.shape_q14[smpl_buf_idx.*], lf_shp_q14);
            n_lf_q14 = smlawt(n_lf_q14, d.lf_ar_q14, lf_shp_q14);
            n_lf_q14 = fix.lshift(n_lf_q14, 2);
            tmp1 = fix.addSat32(n_ar_q14, n_lf_q14);
            tmp2 = n_ltp_q14 +% lpc_pred_q14;
            tmp1 = fix.subSat32(tmp2, tmp1);
            tmp1 = fix.rshiftRound(tmp1, 4);
            var r_q10 = s.x_sc_q10[i] -% tmp1;
            if (d.seed < 0) r_q10 = -%r_q10;
            r_q10 = fix.limit(r_q10, -(31 << 10), 30 << 10);
            const lv = levels(r_q10, offset_q10, lambda_q10);
            var rr = r_q10 - lv.q1;
            const rd1 = fix.smlabb(lv.rd1, rr, rr) >> 10;
            rr = r_q10 - lv.q2;
            const rd2 = fix.smlabb(lv.rd2, rr, rr) >> 10;
            if (rd1 < rd2) {
                ss[0].rd_q10 = d.rd_q10 +% rd1;
                ss[1].rd_q10 = d.rd_q10 +% rd2;
                ss[0].q_q10 = lv.q1;
                ss[1].q_q10 = lv.q2;
            } else {
                ss[0].rd_q10 = d.rd_q10 +% rd2;
                ss[1].rd_q10 = d.rd_q10 +% rd1;
                ss[0].q_q10 = lv.q2;
                ss[1].q_q10 = lv.q1;
            }
            for (0..2) |c| {
                var exc_q14 = fix.lshift(ss[c].q_q10, 4);
                if (d.seed < 0) exc_q14 = -%exc_q14;
                const lpc_exc_q14 = exc_q14 +% ltp_pred_q14;
                const xq_q14 = lpc_exc_q14 +% lpc_pred_q14;
                ss[c].diff_q14 = xq_q14 -% fix.lshift(s.x_sc_q10[i], 4);
                const slf_ar_shp_q14 = ss[c].diff_q14 -% n_ar_q14;
                ss[c].sltp_shp_q14 = fix.subSat32(slf_ar_shp_q14, n_lf_q14);
                ss[c].lf_ar_q14 = slf_ar_shp_q14;
                ss[c].lpc_exc_q14 = lpc_exc_q14;
                ss[c].xq_q14 = xq_q14;
            }
        }

        smpl_buf_idx.* = (smpl_buf_idx.* + decision_delay - 1) % decision_delay;
        const last = (smpl_buf_idx.* + delay) % decision_delay;
        var rd_min = sample_state[0][0].rd_q10;
        var winner: usize = 0;
        for (1..n_states) |k| {
            if (sample_state[k][0].rd_q10 < rd_min) {
                rd_min = sample_state[k][0].rd_q10;
                winner = k;
            }
        }
        // Candidates that disagree with the winner on the sample about to
        // be settled are pushed out of the running.
        const winner_rand = dds[winner].rand_state[last];
        for (0..n_states) |k| {
            if (dds[k].rand_state[last] != winner_rand) {
                sample_state[k][0].rd_q10 +%= 0x7FFF_FFFF >> 4;
                sample_state[k][1].rd_q10 +%= 0x7FFF_FFFF >> 4;
            }
        }
        // The worst first choice replaced by the best second one.
        var rd_max = sample_state[0][0].rd_q10;
        rd_min = sample_state[0][1].rd_q10;
        var rd_max_ind: usize = 0;
        var rd_min_ind: usize = 0;
        for (1..n_states) |k| {
            if (sample_state[k][0].rd_q10 > rd_max) {
                rd_max = sample_state[k][0].rd_q10;
                rd_max_ind = k;
            }
            if (sample_state[k][1].rd_q10 < rd_min) {
                rd_min = sample_state[k][1].rd_q10;
                rd_min_ind = k;
            }
        }
        if (rd_min < rd_max) {
            const words = @sizeOf(DelDec) / 4;
            const dst: [*]i32 = @ptrCast(&dds[rd_max_ind]);
            const src: [*]const i32 = @ptrCast(&dds[rd_min_ind]);
            @memcpy(dst[i..words], src[i..words]);
            sample_state[rd_max_ind][0] = sample_state[rd_min_ind][1];
        }

        const w = &dds[winner];
        if (subfr > 0 or i >= delay) {
            pulses[pos + i - delay] = @truncate(fix.rshiftRound(w.q_q10[last], 10));
            xq[pos + i - delay] = fix.sat16(fix.rshiftRound(fix.smulww(w.xq_q14[last], delayed_gain_q10[last]), 8));
            nsq.sltp_shp_q14[nsq.sltp_shp_buf_idx - delay] = w.shape_q14[last];
            s.sltp_q15[nsq.sltp_buf_idx - delay] = w.pred_q15[last];
        }
        nsq.sltp_shp_buf_idx += 1;
        nsq.sltp_buf_idx += 1;

        for (dds, 0..) |*d, k| {
            const ss = &sample_state[k][0];
            d.lf_ar_q14 = ss.lf_ar_q14;
            d.diff_q14 = ss.diff_q14;
            d.slpc_q14[lpc_buf_length + i] = ss.xq_q14;
            d.xq_q14[smpl_buf_idx.*] = ss.xq_q14;
            d.q_q10[smpl_buf_idx.*] = ss.q_q10;
            d.pred_q15[smpl_buf_idx.*] = fix.lshift(ss.lpc_exc_q14, 1);
            d.shape_q14[smpl_buf_idx.*] = ss.sltp_shp_q14;
            d.seed +%= fix.rshiftRound(ss.q_q10, 10);
            d.rand_state[smpl_buf_idx.*] = d.seed;
            d.rd_q10 = ss.rd_q10;
        }
        delayed_gain_q10[smpl_buf_idx.*] = gain_q10;
    }
    for (dds) |*d| moveDown(i32, d.slpc_q14[0..lpc_buf_length], d.slpc_q14[shape.subfr_length..][0..lpc_buf_length]);
}
