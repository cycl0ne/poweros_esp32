// SPDX-License-Identifier: MIT
//! One channel of SILK encoded, a frame (10 or 20 ms at 8, 12 or 16 kHz)
//! at a time.
//!
//! **The analysis** looks 5 ms ahead and 20 ms back. The pitch analysis
//! whitens the frame with a short LPC fit and searches the residual
//! (`silk_pitch.zig`): a frame with speech and a clear pitch is voiced.
//! The noise shaping and the gains follow (`silk_shape.zig`); a voiced
//! frame gets its long-term predictors (`silk_ltp.zig`), and the residual
//! of those, each subframe divided by its gain, is what the short-term
//! predictor is fitted to by Burg's method and quantised as NLSFs
//! (`silk_nlsf.zig`).
//!
//! **The rate**: the noise shaping quantiser (`silk_nsq.zig`) makes the
//! excitation and the frame is written (`../silk_frame.zig`'s coders). In
//! VBR a frame within its most bits is kept; otherwise - and always in
//! CBR, to come close to the bits - the gains are scaled and the frame
//! coded again, up to six more times: up or down by half again or a
//! fifth until one try lies under the bits and one over, then between
//! the two. A subframe whose excitation stops getting cheaper keeps its
//! best scale. If no try fits, the last is replaced by a frame of no
//! excitation.
//!
//! **What a channel keeps** from frame to frame: the input before the
//! frame, the quantiser's state, the NLSFs, the pitch lag and the gains
//! the next frame's are coded against, and the VAD's noise levels.
//!
//! **A change of internal rate** is eased by a low-pass whose cutoff
//! moves over 5.12 s (`LpState`): before a step down the band above the
//! lower rate fades out, after a step up the new band fades in. A frame
//! taken in to fill the history (`prefill`) is only moved through it,
//! nothing analysed or written.

const fix = @import("../silk_fix.zig");
const tables = @import("../silk_tables.zig");
const frame = @import("../silk_frame.zig");
const lpc = @import("../silk_lpc.zig");
const RangeEncoder = @import("../range.zig").RangeEncoder;
const flp = @import("silk_float.zig");
const pitch = @import("silk_pitch.zig");
const nlsf = @import("silk_nlsf.zig");
const ltp = @import("silk_ltp.zig");
const nsq = @import("silk_nsq.zig");
const shape = @import("silk_shape.zig");
const vad = @import("silk_vad.zig");
const resample = @import("silk_resample.zig");

pub const max_frame_length = frame.max_frame_length;
const max_order = lpc.max_order;
const max_shape_order = shape.max_shape_order;
const la_shape_ms = 5;
const la_pitch_ms = 2;
const la_shape_max = la_shape_ms * 16;
const la_pitch_max = la_pitch_ms * 16;
const ltp_mem_ms = 20;
const find_pitch_lpc_win_max = (20 + 2 * la_pitch_ms) * 16;
/// The speech activity (Q8) below which a frame counts as inactive.
pub const activity_threshold_q8 = 13;
/// The frames over which the low-pass of a change of rate moves, and the
/// five filters it moves between (elliptic, from wide open to the lower
/// rate's band; Q28).
pub const transition_frames = 256;
const transition_lp_b_q28 = [5][3]i32{
    .{ 250767114, 501534038, 250767114 },
    .{ 209867381, 419732057, 209867381 },
    .{ 170987846, 341967853, 170987846 },
    .{ 131531482, 263046905, 131531482 },
    .{ 89306658, 178584282, 89306658 },
};
const transition_lp_a_q28 = [5][2]i32{
    .{ 506393414, 239854379 },
    .{ 411067935, 169683996 },
    .{ 306733530, 116694253 },
    .{ 185807084, 77959395 },
    .{ 35497197, 57401098 },
};

/// The low-pass of a change of internal rate.
pub const LpState = struct {
    in_lp_state: [2]i32 = @splat(0),
    /// How far the cutoff has come, 0 (the lower band) to
    /// `transition_frames` (open).
    transition_frame_no: i32 = 0,
    /// 0 off, 1 opening, -2 closing (at twice the pace).
    mode: i32 = 0,
    /// The rate before a restart that keeps a change going.
    saved_fs_khz: u32 = 0,
};
/// The most bytes a packet's frames are written into.
const packet_bytes_max = 1275;

/// One channel's encoder: how it is set up and what it keeps.
pub const Channel = struct {
    // The setup: the rate and the packet, then the complexity.
    fs_khz: u32 = 0,
    packet_size_ms: u32 = 0,
    frames_per_packet: u32 = 0,
    nb_subfr: u32 = 0,
    frame_length: usize = 0,
    subfr_length: usize = 0,
    ltp_mem_length: usize = 0,
    la_pitch: usize = 0,
    pitch_lpc_win_length: usize = 0,
    predict_order: usize = 0,
    nlsf_cb: *const tables.NlsfCodebook = &tables.nlsf_cb_nb_mb,
    pitch_lag_low_bits_icdf: []const u8 = &tables.uniform4_icdf,
    pitch_contour_icdf: []const u8 = &tables.pitch_contour_nb_icdf,
    complexity: u32 = 0,
    pitch_complexity: u32 = 0,
    pitch_threshold_q16: i32 = 0,
    pitch_order: usize = 0,
    shaping_order: usize = 0,
    la_shape: usize = 0,
    shape_win_length: usize = 0,
    n_states: usize = 0,
    use_interpolated_nlsfs: bool = false,
    nlsf_survivors: usize = 0,
    warping_q16: i32 = 0,
    use_cbr: bool = false,

    // The input: the frame as it comes (two samples before it), and the
    // frame with its history and look-ahead; the low-pass of a change of
    // rate; whether frames only fill the history.
    resampler: resample.DownResampler = .{},
    lp: LpState = .{},
    prefill: bool = false,
    input_buf: [max_frame_length + 2]i16 = @splat(0),
    input_buf_ix: usize = 0,
    x_buf: [2 * max_frame_length + la_shape_max]f32 = @splat(0),

    // What the analysis found and carries on.
    vad: vad.Vad = .{},
    speech_activity_q8: i32 = 0,
    input_tilt_q15: i32 = 0,
    input_quality_bands_q15: [4]i32 = @splat(0),
    snr_db_q7: i32 = 0,
    target_rate_bps: i32 = 0,
    variable_hp_smth1_q15: i32 = 0,
    ltp_corr: f32 = 0,
    sum_log_gain_q7: i32 = 0,
    harm_shape_gain_smth: f32 = 0,
    tilt_smth: f32 = 0,
    last_gain_index: i8 = 0,
    prev_nlsfq_q15: [max_order]i16 = @splat(0),
    prev_lag: i32 = 0,
    prev_signal_type: i32 = 0,
    first_frame_after_reset: bool = true,
    frame_counter: i32 = 0,
    no_speech_counter: i32 = 0,
    nsq: nsq.State = .{},

    // The frame being written, and what its indices are coded against.
    indices: frame.Indices = .{},
    pulses: [max_frame_length + 16]i8 = @splat(0),
    ec_prev_signal_type: i32 = 0,
    ec_prev_lag_index: i16 = 0,
    vad_flags: [3]bool = @splat(false),
    n_frames_encoded: u32 = 0,

    /// Ready for a stream.
    pub fn init(ch: *Channel) void {
        ch.* = .{};
        ch.variable_hp_smth1_q15 = fix.lshift(fix.lin2log(60 << 16) - (16 << 7), 8);
        ch.first_frame_after_reset = true;
        ch.vad.init();
    }

    /// The history a new start forgets: shaping, quantiser, NLSFs, the
    /// lag and the gains.
    pub fn restart(ch: *Channel) void {
        ch.harm_shape_gain_smth = 0;
        ch.tilt_smth = 0;
        ch.nsq = .{};
        ch.nsq.lag_prev = 100;
        ch.prev_nlsfq_q15 = @splat(0);
        ch.prev_lag = 100;
        ch.last_gain_index = 10;
        ch.prev_signal_type = frame.type_no_voice_activity;
        ch.first_frame_after_reset = true;
        ch.lp.in_lp_state = .{ 0, 0 };
    }
};

/// The low-pass of a change of rate run over `x` in place, while one is
/// under way, its cutoff a step further on.
pub fn lpVariableCutoff(lp: *LpState, x: []i16) void {
    if (lp.mode == 0) return;
    var fac_q16: i32 = (transition_frames - lp.transition_frame_no) << 10;
    const ind: usize = @intCast(fac_q16 >> 16);
    fac_q16 -= @as(i32, @intCast(ind)) << 16;
    var b: [3]i32 = undefined;
    var a: [2]i32 = undefined;
    if (ind < 4 and fac_q16 > 0) {
        const lo_b = &transition_lp_b_q28[ind];
        const hi_b = &transition_lp_b_q28[ind + 1];
        const lo_a = &transition_lp_a_q28[ind];
        const hi_a = &transition_lp_a_q28[ind + 1];
        // Between two filters, from the nearer one.
        if (fac_q16 < 32768) {
            for (0..3) |k| b[k] = fix.smlawb(lo_b[k], hi_b[k] - lo_b[k], fac_q16);
            for (0..2) |k| a[k] = fix.smlawb(lo_a[k], hi_a[k] - lo_a[k], fac_q16);
        } else {
            for (0..3) |k| b[k] = fix.smlawb(hi_b[k], hi_b[k] - lo_b[k], fac_q16 - (1 << 16));
            for (0..2) |k| a[k] = fix.smlawb(hi_a[k], hi_a[k] - lo_a[k], fac_q16 - (1 << 16));
        }
    } else {
        b = transition_lp_b_q28[@min(ind, 4)];
        a = transition_lp_a_q28[@min(ind, 4)];
    }
    lp.transition_frame_no = fix.limit(lp.transition_frame_no + lp.mode, 0, transition_frames);
    biquad(x, &b, &a, &lp.in_lp_state);
}

/// A second-order filter in transposed direct form II over `x` in place,
/// its feedback coefficients split in two for the precision.
fn biquad(x: []i16, b_q28: *const [3]i32, a_q28: *const [2]i32, s: *[2]i32) void {
    const a0_l = (-a_q28[0]) & 0x3FFF;
    const a0_u = (-a_q28[0]) >> 14;
    const a1_l = (-a_q28[1]) & 0x3FFF;
    const a1_u = (-a_q28[1]) >> 14;
    for (x) |*sample| {
        const in: i32 = sample.*;
        const out_q14 = fix.lshift(fix.smlawb(s[0], b_q28[0], in), 2);
        s[0] = s[1] +% fix.rshiftRound(fix.smulwb(out_q14, a0_l), 14);
        s[0] = fix.smlawb(s[0], out_q14, a0_u);
        s[0] = fix.smlawb(s[0], b_q28[1], in);
        s[1] = fix.rshiftRound(fix.smulwb(out_q14, a1_l), 14);
        s[1] = fix.smlawb(s[1], out_q14, a1_u);
        s[1] = fix.smlawb(s[1], b_q28[2], in);
        sample.* = fix.sat16((out_q14 +% ((1 << 14) - 1)) >> 14);
    }
}

/// A frame's analysis: what the quantiser and the coders are given.
pub const Control = struct {
    gains: [4]f32 = @splat(0),
    ltp_coef: [4 * ltp.ltp_order]f32 = @splat(0),
    pred_coef: [2][max_order]f32 = @splat(@splat(0)),
    ar: [4 * max_shape_order]f32 = @splat(0),
    lf_ma_shp: [4]f32 = @splat(0),
    lf_ar_shp: [4]f32 = @splat(0),
    tilt: [4]f32 = @splat(0),
    harm_shape_gain: [4]f32 = @splat(0),
    lambda: f32 = 0,
    input_quality: f32 = 0,
    coding_quality: f32 = 0,
    pred_gain: f32 = 0,
    lt_pred_cod_gain: f32 = 0,
    res_nrg: [4]f32 = @splat(0),
    pitch_l: [4]i32 = @splat(0),
    gains_unq_q16: [4]i32 = @splat(0),
    last_gain_index_prev: i8 = 0,
};

/// The working memory of a frame's encoding, shared by the channels.
pub const Scratch = struct {
    ctrl: Control,
    res_pitch: [2 * max_frame_length + la_pitch_max]f32,
    pitch: pitch.Scratch,
    lpc_in_pre: [4 * max_order + max_frame_length]f32,
    xx_ltp: [4 * 25]f32,
    x_x_ltp: [4 * 5]f32,
    lpc_res: [2 * (max_order + frame.max_sub_frame_length)]f32,
    params: nsq.Params,
    x16: [max_frame_length]i16,
    nsq: nsq.Scratch,
    /// The quantiser and the bytes as they were before a try, and at the
    /// best try under the bits.
    nsq_copy: nsq.State,
    nsq_copy2: nsq.State,
    ec_buf_copy: [packet_bytes_max]u8,
};

/// The rate and the frame's length set; a new rate starts the analysis
/// over (`frames_per_packet` frames of `packet_size_ms` / their number).
pub fn setupFs(ch: *Channel, fs_khz: u32, packet_size_ms: u32) void {
    if (packet_size_ms != ch.packet_size_ms) {
        if (packet_size_ms <= 10) {
            ch.frames_per_packet = 1;
            ch.nb_subfr = if (packet_size_ms == 10) 2 else 1;
            ch.frame_length = packet_size_ms * fs_khz;
            ch.pitch_lpc_win_length = (10 + 2 * la_pitch_ms) * fs_khz;
        } else {
            ch.frames_per_packet = packet_size_ms / 20;
            ch.nb_subfr = 4;
            ch.frame_length = 20 * fs_khz;
            ch.pitch_lpc_win_length = (20 + 2 * la_pitch_ms) * fs_khz;
        }
        // The contours of the rate the channel has (a new rate sets its
        // own below).
        if (ch.fs_khz == 8) {
            ch.pitch_contour_icdf = if (ch.nb_subfr == 4) &tables.pitch_contour_nb_icdf else &tables.pitch_contour_10_ms_nb_icdf;
        } else {
            ch.pitch_contour_icdf = if (ch.nb_subfr == 4) &tables.pitch_contour_icdf else &tables.pitch_contour_10_ms_icdf;
        }
        ch.packet_size_ms = packet_size_ms;
        ch.target_rate_bps = 0;
    }
    if (ch.fs_khz != fs_khz) {
        ch.restart();
        ch.input_buf_ix = 0;
        ch.n_frames_encoded = 0;
        ch.target_rate_bps = 0;
        ch.fs_khz = fs_khz;
        if (fs_khz == 8) {
            ch.pitch_contour_icdf = if (ch.nb_subfr == 4) &tables.pitch_contour_nb_icdf else &tables.pitch_contour_10_ms_nb_icdf;
        } else {
            ch.pitch_contour_icdf = if (ch.nb_subfr == 4) &tables.pitch_contour_icdf else &tables.pitch_contour_10_ms_icdf;
        }
        if (fs_khz == 16) {
            ch.predict_order = 16;
            ch.nlsf_cb = &tables.nlsf_cb_wb;
        } else {
            ch.predict_order = 10;
            ch.nlsf_cb = &tables.nlsf_cb_nb_mb;
        }
        ch.subfr_length = 5 * fs_khz;
        ch.frame_length = ch.subfr_length * ch.nb_subfr;
        ch.ltp_mem_length = ltp_mem_ms * fs_khz;
        ch.la_pitch = la_pitch_ms * fs_khz;
        ch.pitch_lpc_win_length = (if (ch.nb_subfr == 4) @as(usize, 20) else 10) * fs_khz + 2 * ch.la_pitch;
        ch.pitch_lag_low_bits_icdf = switch (fs_khz) {
            16 => &tables.uniform8_icdf,
            12 => &tables.uniform6_icdf,
            else => &tables.uniform4_icdf,
        };
    }
}

/// What a complexity (0 to 10) spends: the pitch search, the orders of
/// the analyses, the look-ahead of the shaping, the delayed decision's
/// candidates, interpolated NLSFs, the NLSF search's survivors and the
/// warping of the shaping filter.
pub fn setupComplexity(ch: *Channel, complexity: u32) void {
    const Row = struct { pitch: u32, threshold: f64, pitch_order: usize, shape_order: usize, la_ms: usize, states: usize, interp: bool, survivors: usize, warp: bool };
    const row: Row = switch (complexity) {
        0 => .{ .pitch = 0, .threshold = 0.8, .pitch_order = 6, .shape_order = 12, .la_ms = 3, .states = 1, .interp = false, .survivors = 2, .warp = false },
        1 => .{ .pitch = 1, .threshold = 0.76, .pitch_order = 8, .shape_order = 14, .la_ms = 5, .states = 1, .interp = false, .survivors = 3, .warp = false },
        2 => .{ .pitch = 0, .threshold = 0.8, .pitch_order = 6, .shape_order = 12, .la_ms = 3, .states = 2, .interp = false, .survivors = 2, .warp = false },
        3 => .{ .pitch = 1, .threshold = 0.76, .pitch_order = 8, .shape_order = 14, .la_ms = 5, .states = 2, .interp = false, .survivors = 4, .warp = false },
        4, 5 => .{ .pitch = 1, .threshold = 0.74, .pitch_order = 10, .shape_order = 16, .la_ms = 5, .states = 2, .interp = true, .survivors = 6, .warp = true },
        6, 7 => .{ .pitch = 1, .threshold = 0.72, .pitch_order = 12, .shape_order = 20, .la_ms = 5, .states = 3, .interp = true, .survivors = 8, .warp = true },
        else => .{ .pitch = 2, .threshold = 0.7, .pitch_order = 16, .shape_order = 24, .la_ms = 5, .states = nsq.max_del_dec_states, .interp = true, .survivors = 16, .warp = true },
    };
    ch.pitch_complexity = row.pitch;
    ch.pitch_threshold_q16 = @intFromFloat(row.threshold * 65536.0 + 0.5);
    ch.pitch_order = @min(row.pitch_order, ch.predict_order);
    ch.shaping_order = row.shape_order;
    ch.la_shape = row.la_ms * ch.fs_khz;
    ch.n_states = row.states;
    ch.use_interpolated_nlsfs = row.interp;
    ch.nlsf_survivors = row.survivors;
    // 0.015 a kHz, in Q16.
    ch.warping_q16 = if (row.warp) @intCast(ch.fs_khz * 983) else 0;
    ch.shape_win_length = 5 * ch.fs_khz + 2 * ch.la_shape;
    ch.complexity = complexity;
}

/// The SNRs (dB / 21) each band's encoder reaches at a rate, every 400
/// bit/s from 4 kbit/s.
const target_rate_nb_21 = [_]u8{
    0,   15,  39,  52,  61,  68,  74,  79,  84,  88,  92,  95,  99,  102, 105, 108, 111, 114, 117, 119, 122, 124,
    126, 129, 131, 133, 135, 137, 139, 142, 143, 145, 147, 149, 151, 153, 155, 157, 158, 160, 162, 163, 165, 167,
    168, 170, 171, 173, 174, 176, 177, 179, 180, 182, 183, 185, 186, 187, 189, 190, 192, 193, 194, 196, 197, 199,
    200, 201, 203, 204, 205, 207, 208, 209, 211, 212, 213, 215, 216, 217, 219, 220, 221, 223, 224, 225, 227, 228,
    230, 231, 232, 234, 235, 236, 238, 239, 241, 242, 243, 245, 246, 248, 249, 250, 252, 253, 255,
};
const target_rate_mb_21 = [_]u8{
    0,   0,   28,  43,  52,  59,  65,  70,  74,  78,  81,  85,  87,  90,  93,  95,  98,  100, 102, 105, 107, 109,
    111, 113, 115, 116, 118, 120, 122, 123, 125, 127, 128, 130, 131, 133, 134, 136, 137, 138, 140, 141, 143, 144,
    145, 147, 148, 149, 151, 152, 153, 154, 156, 157, 158, 159, 160, 162, 163, 164, 165, 166, 167, 168, 169, 171,
    172, 173, 174, 175, 176, 177, 178, 179, 180, 181, 182, 183, 184, 185, 186, 187, 188, 188, 189, 190, 191, 192,
    193, 194, 195, 196, 197, 198, 199, 200, 201, 202, 203, 203, 204, 205, 206, 207, 208, 209, 210, 211, 212, 213,
    214, 214, 215, 216, 217, 218, 219, 220, 221, 222, 223, 224, 224, 225, 226, 227, 228, 229, 230, 231, 232, 233,
    234, 235, 236, 236, 237, 238, 239, 240, 241, 242, 243, 244, 245, 246, 247, 248, 249, 250, 251, 252, 253, 254,
    255,
};
const target_rate_wb_21 = [_]u8{
    0,   0,   0,   8,   29,  41,  49,  56,  62,  66,  70,  74,  77,  80,  83,  86,  88,  91,  93,  95,  97,  99,
    101, 103, 105, 107, 108, 110, 112, 113, 115, 116, 118, 119, 121, 122, 123, 125, 126, 127, 129, 130, 131, 132,
    134, 135, 136, 137, 138, 140, 141, 142, 143, 144, 145, 146, 147, 148, 149, 150, 151, 152, 153, 154, 156, 157,
    158, 159, 159, 160, 161, 162, 163, 164, 165, 166, 167, 168, 169, 170, 171, 171, 172, 173, 174, 175, 176, 177,
    177, 178, 179, 180, 181, 181, 182, 183, 184, 185, 185, 186, 187, 188, 189, 189, 190, 191, 192, 192, 193, 194,
    195, 195, 196, 197, 198, 198, 199, 200, 200, 201, 202, 203, 203, 204, 205, 206, 206, 207, 208, 209, 209, 210,
    211, 211, 212, 213, 214, 214, 215, 216, 216, 217, 218, 219, 219, 220, 221, 221, 222, 223, 224, 224, 225, 226,
    226, 227, 228, 229, 229, 230, 231, 232, 232, 233, 234, 234, 235, 236, 237, 237, 238, 239, 240, 240, 241, 242,
    243, 243, 244, 245, 246, 246, 247, 248, 249, 249, 250, 251, 252, 253, 255,
};

comptime {
    if (target_rate_nb_21.len != 107 or target_rate_mb_21.len != 155 or target_rate_wb_21.len != 191) @compileError("SNR tables");
}

/// The SNR the channel aims at for `target_rate_bps`.
pub fn controlSnr(ch: *Channel, target_rate_bps: i32) void {
    ch.target_rate_bps = target_rate_bps;
    var rate = target_rate_bps;
    if (ch.nb_subfr == 2) rate -= 2000 + @as(i32, @intCast(ch.fs_khz / 16));
    const table: []const u8 = switch (ch.fs_khz) {
        8 => &target_rate_nb_21,
        12 => &target_rate_mb_21,
        else => &target_rate_wb_21,
    };
    var id = @divTrunc(rate + 200, 400);
    id = @min(id - 10, @as(i32, @intCast(table.len)) - 1);
    ch.snr_db_q7 = if (id <= 0) 0 else @as(i32, table[@intCast(id)]) * 21;
}

/// The VAD on the frame: its activity, tilt and bands' quality; an
/// inactive frame is coded as such. `inactive`: the signal analysis
/// found nothing there, which holds the activity just under the
/// threshold.
pub fn doVad(ch: *Channel, inactive: bool) void {
    const found = vad.getSaQ8(&ch.vad, ch.input_buf[1..][0..ch.frame_length], ch.fs_khz);
    ch.speech_activity_q8 = found.speech_activity_q8;
    if (inactive and ch.speech_activity_q8 >= activity_threshold_q8) ch.speech_activity_q8 = activity_threshold_q8 - 1;
    ch.input_tilt_q15 = found.input_tilt_q15;
    ch.input_quality_bands_q15 = found.input_quality_bands_q15;
    if (ch.speech_activity_q8 < activity_threshold_q8) {
        ch.indices.signal_type = frame.type_no_voice_activity;
        ch.no_speech_counter += 1;
        ch.vad_flags[ch.n_frames_encoded] = false;
    } else {
        ch.no_speech_counter = 0;
        ch.indices.signal_type = frame.type_unvoiced;
        ch.vad_flags[ch.n_frames_encoded] = true;
    }
}

/// The input high-pass's cutoff (Q15 of its log, in
/// `variable_hp_smth1_q15`) drawn towards the pitch of voiced speech -
/// less for a noisy low band - between 60 and 100 Hz.
pub fn hpVariableCutoff(ch: *Channel) void {
    if (ch.prev_signal_type != frame.type_voiced) return;
    const pitch_freq_hz_q16 = @divTrunc(fix.lshift(@as(i32, @intCast(ch.fs_khz * 1000)), 16), ch.prev_lag);
    var pitch_freq_log_q7 = fix.lin2log(pitch_freq_hz_q16) - (16 << 7);
    const quality_q15 = ch.input_quality_bands_q15[0];
    pitch_freq_log_q7 = fix.smlawb(pitch_freq_log_q7, fix.smulwb(fix.lshift(-quality_q15, 2), quality_q15), pitch_freq_log_q7 - (fix.lin2log(60 << 16) - (16 << 7)));
    var delta_freq_q7 = pitch_freq_log_q7 - (ch.variable_hp_smth1_q15 >> 8);
    if (delta_freq_q7 < 0) delta_freq_q7 *= 3;
    delta_freq_q7 = fix.limit(delta_freq_q7, -51, 51);
    ch.variable_hp_smth1_q15 = fix.smlawb(ch.variable_hp_smth1_q15, fix.smulbb(ch.speech_activity_q8, delta_freq_q7), 6554);
    ch.variable_hp_smth1_q15 = fix.limit(ch.variable_hp_smth1_q15, fix.lshift(fix.lin2log(60), 8), fix.lshift(fix.lin2log(100), 8));
}

/// The pitch analysis: the residual of a short LPC fit over the frame,
/// its history and the look-ahead (into `res`), and - for a frame with
/// speech - its lags, voiced if they are clear enough.
fn findPitchLags(ch: *Channel, ctrl: *Control, res: [*]f32, x: [*]const f32, s: *Scratch) void {
    const buf_len = ch.la_pitch + ch.frame_length + ch.ltp_mem_length;
    const x_buf = x - ch.ltp_mem_length;
    const win_len = ch.pitch_lpc_win_length;
    const la = ch.la_pitch;
    const order = ch.pitch_order;
    const x_win = x_buf + buf_len - win_len;
    var wsig: [find_pitch_lpc_win_max]f32 = undefined;
    flp.applySineWindow(&wsig, x_win, 1, la);
    const middle = win_len - 2 * la;
    @memcpy(wsig[la..][0..middle], x_win[la..][0..middle]);
    flp.applySineWindow(wsig[la + middle ..].ptr, x_win + la + middle, 2, la);

    var auto_corr: [max_order + 1]f32 = undefined;
    flp.autocorrelation(&auto_corr, wsig[0..win_len], order + 1);
    auto_corr[0] += auto_corr[0] * 1e-3 + 1;
    var refl_coef: [max_order]f32 = undefined;
    const res_nrg = flp.schur(&refl_coef, &auto_corr, order);
    ctrl.pred_gain = auto_corr[0] / @max(res_nrg, 1.0);
    var a: [max_order]f32 = undefined;
    flp.k2a(a[0..order], &refl_coef, order);
    flp.bwexpander(a[0..order], 0.99);
    flp.lpcAnalysisFilter(res, a[0..order], x_buf, buf_len, order);

    if (ch.indices.signal_type != frame.type_no_voice_activity and !ch.first_frame_after_reset) {
        var thrhld: f32 = 0.6;
        thrhld -= 0.004 * @as(f32, @floatFromInt(order));
        thrhld -= 0.1 * @as(f32, @floatFromInt(ch.speech_activity_q8)) * (1.0 / 256.0);
        thrhld -= 0.15 * @as(f32, @floatFromInt(ch.prev_signal_type >> 1));
        thrhld -= 0.1 * @as(f32, @floatFromInt(ch.input_tilt_q15)) * (1.0 / 32768.0);
        const found = pitch.analysisCore(res, &ctrl.pitch_l, &ch.ltp_corr, ch.prev_lag, @as(f32, @floatFromInt(ch.pitch_threshold_q16)) / 65536.0, thrhld, ch.fs_khz, ch.pitch_complexity, ch.nb_subfr, &s.pitch);
        ch.indices.lag_index = found.lag_index;
        ch.indices.contour_index = found.contour_index;
        ch.indices.signal_type = if (found.voiced) frame.type_voiced else frame.type_unvoiced;
    } else {
        ctrl.pitch_l = @splat(0);
        ch.indices.lag_index = 0;
        ch.indices.contour_index = 0;
        ch.ltp_corr = 0;
    }
}

/// The predictors: for a voiced frame the LTP filters, quantised; the
/// short-term filter fitted to what they leave (each subframe divided by
/// its gain), quantised as NLSFs; each subframe's residual energy.
fn findPredCoefs(ch: *Channel, ctrl: *Control, res_pitch: [*]const f32, x: [*]const f32, s: *Scratch) void {
    const nb_subfr = ch.nb_subfr;
    const subfr_length = ch.subfr_length;
    const order = ch.predict_order;
    var inv_gains: [4]f32 = undefined;
    for (0..nb_subfr) |i| inv_gains[i] = 1.0 / ctrl.gains[i];

    if (ch.indices.signal_type == frame.type_voiced) {
        ltp.find(&s.xx_ltp, &s.x_x_ltp, res_pitch, ctrl.pitch_l[0..nb_subfr], subfr_length, nb_subfr);
        const gains = ltp.quantGains(&ctrl.ltp_coef, ch.indices.ltp[0..nb_subfr], &ch.sum_log_gain_q7, &s.xx_ltp, &s.x_x_ltp, subfr_length, nb_subfr);
        ch.indices.per_index = gains.periodicity;
        ctrl.lt_pred_cod_gain = gains.pred_gain_db;
        // Without packet loss to plan for, the LTP is never scaled down.
        ch.indices.ltp_scale_index = 0;
        ltp.analysisFilter(&s.lpc_in_pre, x - order, &ctrl.ltp_coef, ctrl.pitch_l[0..nb_subfr], &inv_gains, subfr_length, nb_subfr, order);
    } else {
        var x_ptr = x - order;
        var pre: [*]f32 = &s.lpc_in_pre;
        for (0..nb_subfr) |i| {
            flp.scaleCopy(pre, x_ptr, inv_gains[i], subfr_length + order);
            pre += subfr_length + order;
            x_ptr += subfr_length;
        }
        @memset(ctrl.ltp_coef[0 .. nb_subfr * ltp.ltp_order], 0);
        ctrl.lt_pred_cod_gain = 0;
        ch.sum_log_gain_q7 = 0;
    }

    // The most prediction gain the filter may have.
    var min_inv_gain: f32 = undefined;
    if (ch.first_frame_after_reset) {
        min_inv_gain = 1.0 / 1e2;
    } else {
        min_inv_gain = flp.pow2(ctrl.lt_pred_cod_gain / 3.0) / 1e4;
        min_inv_gain /= 0.25 + 0.75 * ctrl.coding_quality;
    }
    var nlsf_q15: [max_order]i16 = @splat(0);
    nlsf.findLpc(nlsf_q15[0..order], &ch.indices.nlsf_interp_coef_q2, ch.prev_nlsfq_q15[0..order], &s.lpc_in_pre, min_inv_gain, .{
        .order = order,
        .subfr_length = subfr_length,
        .nb_subfr = nb_subfr,
        .use_interpolated = ch.use_interpolated_nlsfs,
        .first_frame_after_reset = ch.first_frame_after_reset,
    }, &s.lpc_res);
    var pred_coef_q12: [2][max_order]i16 = undefined;
    nlsf.process(&pred_coef_q12, nlsf_q15[0..order], ch.prev_nlsfq_q15[0..order], ch.indices.nlsf[0 .. order + 1], ch.indices.nlsf_interp_coef_q2, ch.nlsf_cb, ch.speech_activity_q8, nb_subfr, ch.use_interpolated_nlsfs, ch.nlsf_survivors, ch.indices.signal_type);
    for (0..2) |j| {
        for (0..order) |i| ctrl.pred_coef[j][i] = @as(f32, @floatFromInt(pred_coef_q12[j][i])) * (1.0 / 4096.0);
    }
    ltp.residualEnergy(&ctrl.res_nrg, &s.lpc_in_pre, &ctrl.pred_coef, &ctrl.gains, subfr_length, nb_subfr, order, &s.lpc_res);
    ch.prev_nlsfq_q15 = nlsf_q15;
}

/// The frame `x` quantised into `ch.pulses` with the parameters in the
/// forms the quantiser takes.
fn quantize(ch: *Channel, ctrl: *const Control, x: [*]const f32, s: *Scratch) void {
    const p = &s.params;
    const nb_subfr = ch.nb_subfr;
    for (0..nb_subfr) |i| {
        for (0..ch.shaping_order) |j| {
            const k = i * max_shape_order + j;
            p.ar_q13[k] = @truncate(flp.float2int(ctrl.ar[k] * 8192.0));
        }
    }
    for (0..nb_subfr) |i| {
        const ar_q14: u32 = @bitCast(flp.float2int(ctrl.lf_ar_shp[i] * 16384.0));
        const ma_q14: u16 = @truncate(@as(u32, @bitCast(flp.float2int(ctrl.lf_ma_shp[i] * 16384.0))));
        p.lf_shp_q14[i] = @bitCast(ar_q14 << 16 | ma_q14);
        p.tilt_q14[i] = flp.float2int(ctrl.tilt[i] * 16384.0);
        p.harm_shape_gain_q14[i] = flp.float2int(ctrl.harm_shape_gain[i] * 16384.0);
        p.gains_q16[i] = flp.float2int(ctrl.gains[i] * 65536.0);
    }
    p.lambda_q10 = flp.float2int(ctrl.lambda * 1024.0);
    for (0..nb_subfr * ltp.ltp_order) |i| p.ltp_coef_q14[i] = @truncate(flp.float2int(ctrl.ltp_coef[i] * 16384.0));
    for (0..2) |j| {
        for (0..ch.predict_order) |i| p.pred_coef_q12[j][i] = @truncate(flp.float2int(ctrl.pred_coef[j][i] * 4096.0));
    }
    p.pitch_l = ctrl.pitch_l;
    p.ltp_scale_q14 = if (ch.indices.signal_type == frame.type_voiced) tables.ltp_scales_q14[@intCast(ch.indices.ltp_scale_index)] else 0;
    for (0..ch.frame_length) |i| s.x16[i] = @truncate(flp.float2int(x[i]));
    nsq.quantize(&ch.nsq, .{
        .ltp_mem_length = ch.ltp_mem_length,
        .frame_length = ch.frame_length,
        .subfr_length = ch.subfr_length,
        .nb_subfr = nb_subfr,
        .predict_order = ch.predict_order,
        .shaping_order = ch.shaping_order,
        .warping_q16 = ch.warping_q16,
        .n_states = ch.n_states,
    }, &ch.indices, s.x16[0..ch.frame_length], &ch.pulses, p, &s.nsq);
}

/// The gain indices as one number, to tell two tries apart.
fn gainsId(ind: []const i8) i32 {
    var id: i32 = 0;
    for (ind) |g| id = g +% (id << 8);
    return id;
}

/// The frame in `ch.input_buf` analysed and written to `enc`, within
/// `max_bits` (all the packet's so far included) - as close below as the
/// tries come when `use_cbr`.
pub fn encodeFrame(ch: *Channel, enc: *RangeEncoder, cond: frame.CondCoding, max_bits: i32, use_cbr: bool, s: *Scratch) void {
    const ctrl = &s.ctrl;
    ctrl.* = .{};
    const nb_subfr = ch.nb_subfr;
    const frame_length = ch.frame_length;
    const bits_margin: i32 = if (use_cbr) 5 else @divTrunc(max_bits, 4);
    const x_frame = takeFrame(ch);
    const res_pitch_frame = @as([*]f32, &s.res_pitch) + ch.ltp_mem_length;

    findPitchLags(ch, ctrl, &s.res_pitch, x_frame, s);
    shape.analyze(ch, ctrl, res_pitch_frame, x_frame);
    findPredCoefs(ch, ctrl, res_pitch_frame, x_frame, s);
    shape.processGains(ch, ctrl, cond);

    // The tries: the gains scaled until the frame fits the bits.
    const max_iter = 6;
    var gain_mult_q8: i32 = 256;
    var found_lower = false;
    var found_upper = false;
    var gains_id = gainsId(ch.indices.gains[0..nb_subfr]);
    var gains_id_lower: i32 = -1;
    var gains_id_upper: i32 = -1;
    const range_copy = enc.*;
    s.nsq_copy = ch.nsq;
    const seed_copy = ch.indices.seed;
    const ec_prev_lag_index_copy = ch.ec_prev_lag_index;
    const ec_prev_signal_type_copy = ch.ec_prev_signal_type;
    var range_copy2: RangeEncoder = enc.*;
    var n_bits: i32 = 0;
    var n_bits_lower: i32 = 0;
    var n_bits_upper: i32 = 0;
    var gain_mult_lower: i32 = 0;
    var gain_mult_upper: i32 = 0;
    var last_gain_index_copy2: i8 = 0;
    var gain_lock: [4]bool = @splat(false);
    var best_gain_mult: [4]i32 = @splat(0);
    var best_sum: [4]i32 = @splat(0);
    var iter: u32 = 0;
    while (true) : (iter += 1) {
        if (gains_id == gains_id_lower) {
            n_bits = n_bits_lower;
        } else if (gains_id == gains_id_upper) {
            n_bits = n_bits_upper;
        } else {
            if (iter > 0) {
                enc.* = range_copy;
                ch.nsq = s.nsq_copy;
                ch.indices.seed = seed_copy;
                ch.ec_prev_lag_index = ec_prev_lag_index_copy;
                ch.ec_prev_signal_type = ec_prev_signal_type_copy;
            }
            quantize(ch, ctrl, x_frame, s);
            if (iter == max_iter and !found_lower) range_copy2 = enc.*;
            frame.encodeIndices(ch, enc, &ch.indices, cond);
            frame.encodePulses(enc, &ch.pulses, ch.indices.signal_type, ch.indices.quant_offset_type, @intCast(frame_length));
            n_bits = enc.tell();
            // Nothing fitted: a frame of no excitation instead.
            if (iter == max_iter and !found_lower and n_bits > max_bits) {
                enc.* = range_copy2;
                ch.last_gain_index = ctrl.last_gain_index_prev;
                @memset(ch.indices.gains[0..nb_subfr], 4);
                if (cond != .conditionally) ch.indices.gains[0] = ctrl.last_gain_index_prev;
                ch.ec_prev_lag_index = ec_prev_lag_index_copy;
                ch.ec_prev_signal_type = ec_prev_signal_type_copy;
                @memset(ch.pulses[0..frame_length], 0);
                frame.encodeIndices(ch, enc, &ch.indices, cond);
                frame.encodePulses(enc, &ch.pulses, ch.indices.signal_type, ch.indices.quant_offset_type, @intCast(frame_length));
                n_bits = enc.tell();
            }
            if (!use_cbr and iter == 0 and n_bits <= max_bits) break;
        }
        if (iter == max_iter) {
            if (found_lower and (gains_id == gains_id_lower or n_bits > max_bits)) {
                enc.* = range_copy2;
                @memcpy(enc.buf[0..range_copy2.offs], s.ec_buf_copy[0..range_copy2.offs]);
                ch.nsq = s.nsq_copy2;
                ch.last_gain_index = last_gain_index_copy2;
            }
            break;
        }
        if (n_bits > max_bits) {
            if (!found_lower and iter >= 2) {
                // Still over after two tries: a coarser quantiser.
                ctrl.lambda = @max(ctrl.lambda * 1.5, 1.5);
                ch.indices.quant_offset_type = 0;
                found_upper = false;
                gains_id_upper = -1;
            } else {
                found_upper = true;
                n_bits_upper = n_bits;
                gain_mult_upper = gain_mult_q8;
                gains_id_upper = gains_id;
            }
        } else if (n_bits < max_bits - bits_margin) {
            found_lower = true;
            n_bits_lower = n_bits;
            gain_mult_lower = gain_mult_q8;
            if (gains_id != gains_id_lower) {
                gains_id_lower = gains_id;
                range_copy2 = enc.*;
                @memcpy(s.ec_buf_copy[0..enc.offs], enc.buf[0..enc.offs]);
                s.nsq_copy2 = ch.nsq;
                last_gain_index_copy2 = ch.last_gain_index;
            }
        } else {
            break;
        }

        if (!found_lower and n_bits > max_bits) {
            for (0..nb_subfr) |i| {
                var sum: i32 = 0;
                for (ch.pulses[i * ch.subfr_length ..][0..ch.subfr_length]) |pulse| sum += @intCast(@abs(@as(i32, pulse)));
                if (iter == 0 or (sum < best_sum[i] and !gain_lock[i])) {
                    best_sum[i] = sum;
                    best_gain_mult[i] = gain_mult_q8;
                } else {
                    gain_lock[i] = true;
                }
            }
        }
        if (!(found_lower and found_upper)) {
            if (n_bits > max_bits) {
                gain_mult_q8 = @min(1024, @divTrunc(gain_mult_q8 * 3, 2));
            } else {
                gain_mult_q8 = @max(64, @divTrunc(gain_mult_q8 * 4, 5));
            }
        } else {
            // Between the two, no nearer either than a quarter of the way.
            gain_mult_q8 = gain_mult_lower + @divTrunc((gain_mult_upper - gain_mult_lower) * (max_bits - n_bits_lower), n_bits_upper - n_bits_lower);
            const top = gain_mult_lower + ((gain_mult_upper - gain_mult_lower) >> 2);
            const bottom = gain_mult_upper - ((gain_mult_upper - gain_mult_lower) >> 2);
            if (gain_mult_q8 > top) {
                gain_mult_q8 = top;
            } else if (gain_mult_q8 < bottom) {
                gain_mult_q8 = bottom;
            }
        }
        gain_mult_q8 = @as(i16, @truncate(gain_mult_q8));
        var gains_q16: [4]i32 = undefined;
        for (0..nb_subfr) |i| {
            const mult = if (gain_lock[i]) best_gain_mult[i] else gain_mult_q8;
            gains_q16[i] = fix.lshiftSat32(fix.smulwb(ctrl.gains_unq_q16[i], mult), 8);
        }
        ch.last_gain_index = ctrl.last_gain_index_prev;
        frame.gainsQuant(ch.indices.gains[0..nb_subfr], gains_q16[0..nb_subfr], &ch.last_gain_index, cond == .conditionally);
        gains_id = gainsId(ch.indices.gains[0..nb_subfr]);
        for (0..nb_subfr) |i| ctrl.gains[i] = @as(f32, @floatFromInt(gains_q16[i])) / 65536.0;
    }

    moveHistory(ch);
    ch.prev_lag = ctrl.pitch_l[nb_subfr - 1];
    ch.prev_signal_type = ch.indices.signal_type;
    ch.first_frame_after_reset = false;
}

/// The frame in `ch.input_buf` taken into the history with nothing
/// analysed or written, as a stream that starts over fills it.
pub fn prefillFrame(ch: *Channel) void {
    _ = takeFrame(ch);
    moveHistory(ch);
}

/// The frame in `ch.input_buf` - through the low-pass of a change of rate
/// - put after the history with 5 ms of look-ahead in front of it, a
/// trace of noise keeping silence from being exactly zero: where it lies.
fn takeFrame(ch: *Channel) [*]f32 {
    const frame_length = ch.frame_length;
    ch.indices.seed = @intCast(ch.frame_counter & 3);
    ch.frame_counter +%= 1;
    lpVariableCutoff(&ch.lp, ch.input_buf[1..][0..frame_length]);
    const x_frame = @as([*]f32, &ch.x_buf) + ch.ltp_mem_length;
    const la = la_shape_ms * ch.fs_khz;
    for (0..frame_length) |i| x_frame[la + i] = @floatFromInt(ch.input_buf[1 + i]);
    for (0..8) |i| {
        const sign: f32 = @floatFromInt(1 - @as(i32, @intCast(i & 2)));
        x_frame[la + i * (frame_length >> 3)] += sign * 1e-6;
    }
    return x_frame;
}

/// The history moved on by the frame.
fn moveHistory(ch: *Channel) void {
    const keep = ch.ltp_mem_length + la_shape_ms * ch.fs_khz;
    for (0..keep) |i| ch.x_buf[i] = ch.x_buf[i + ch.frame_length];
}
