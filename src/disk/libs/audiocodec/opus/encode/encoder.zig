// SPDX-License-Identifier: MIT
//! Opus encoded (RFC 6716): the layer around the CELT frames (celt.zig)
//! and SILK's (silk.zig) that makes them packets, and the encoder
//! audiocodec.library opens.
//!
//! **The sound** is coded at 48 kHz, one or two channels - the library
//! converts another rate to it, as `info.rate` asks. Its DC is taken
//! out (a 3 Hz high-pass; for voice a second-order one at 60 Hz, which
//! follows a voice's pitch up to 100 Hz while SILK codes it), and CELT
//! codes it 192 samples late - the room a SILK frame needs to look ahead
//! - so the packets begin with 312 samples a decoder makes and does not
//! play (the pre-skip): those and CELT's own 120. SILK codes the samples
//! as they come; its resamplers' and its look-ahead's delays come to the
//! same. `ACAPP_LOWDELAY` codes without the 192, its pre-skip 120, and
//! only as CELT.
//!
//! **What is heard**: from complexity 7 the signal analysis
//! (tonality.zig) runs over every packet: how likely it is music, how
//! tonal and how active the sound is, and how far up it reaches. How
//! likely voice is sets the thresholds below between music's and voice's
//! (by its square); without the analysis it is 48 of 127 for
//! `ACAPP_AUDIO`, a seventh of the way, and 115 for `ACAPP_VOICE`, four
//! fifths. The width of two channels is followed too: how unlike they
//! are, over a second, at its peak.
//!
//! **The modes**, chosen for each packet by its rate, each with
//! hysteresis: whether two channels are coded as two or mixed into one;
//! SILK (the linear predictive speech coder) or CELT - SILK below a
//! threshold between 10 kbit/s for music and 64 for voice (44 for wide
//! stereo), 8 more for `ACAPP_VOICE`, CELT above it, for packets shorter
//! than 10 ms and where the bytes are too few for SILK; and the
//! bandwidth, from narrowband to fullband, held to `max_bandwidth`, to
//! what the analysis heard (not under the rate's least), to wideband
//! where the packet's room leaves under 15 kbit/s. SILK above wideband
//! is hybrid: SILK codes up to 8 kHz at 16 kHz and CELT the bands above
//! in the same range coder, the rate shared out by a table that gives
//! SILK the most at the lowest rates; the high band is turned down where
//! CELT's share is small. SILK's internal rate - 8, 12 or 16 kHz for
//! narrow-, medium- and wideband - changes in a pause or where a packet
//! codes the step (silk.zig).
//!
//! **A change of mode** is made without a click: a CELT frame of 5 ms
//! goes into the packet as well (redundancy) - at the start of the first
//! SILK or hybrid packet after CELT, which SILK starts over from 10 ms
//! of the sound before; at the end of the last SILK or hybrid one before
//! CELT, which starts from 2.5 ms of the sound before and codes its first
//! frame on its own - and the decoder cross-fades. A step of SILK's rate
//! gets one at its end the same way. Two channels becoming one keep two
//! for a packet more, so SILK fades the side out.
//!
//! **A packet** is a TOC byte and the frame. CELT's and hybrid's 40 and
//! 60 ms are two or three 20 ms frames in one packet (code 1, 2 or 3),
//! each frame held to the average; SILK's are one frame of two or three
//! of its own. In CBR every packet has the bytes the rate gives it - one
//! of gathered frames, or SILK's, padded to them, which code 3 says; in
//! VBR each frame is sized by its coders and the rate is the average,
//! SILK's trailing zero bytes left out (a decoder reads zeros past the
//! end) where nothing follows them.
//!
//! **The head** a container keeps (`config`) is a dOps box's body: version
//! 0, the channels, the pre-skip, 48000, no gain, mapping family 0.

const sdk = @import("sdk");
const exec = sdk.exec;
const ac = sdk.audiocodec;
const acodec = sdk.acodec;
const ACodecEncoder = acodec.ACodecEncoder;
const tables = @import("../celt_tables.zig");
const fix = @import("../silk_fix.zig");
const RangeEncoder = @import("../range.zig").RangeEncoder;
const celt = @import("celt.zig");
const silk = @import("silk.zig");
const flp = @import("silk_float.zig");
const tonality = @import("tonality.zig");

/// The most samples a CELT or hybrid frame codes, and a packet.
const frame_max = 960;
const packet_max = 3 * frame_max;
/// The samples kept before the frame: the room a SILK frame looks ahead.
const encoder_buffer = 480;
const delay_compensation = 192;
/// The most bytes a frame has, its TOC with it.
const frame_bytes_max = 1276;
/// 2.5 ms, and the 5 ms of a redundant frame.
const quarter_frame = 120;
const redundant_frame = 240;
/// The activity under which the analysis calls a frame inactive, and how
/// far under the loudest a frame may lie before it is noise.
const activity_threshold: f32 = 0.1;
const pseudo_snr_threshold: f32 = 316.23;

/// The TOC's bandwidths.
pub const Bandwidth = enum(u32) { narrow, medium, wide, superwide, full };

/// How a packet is coded.
const Mode = enum { silk, hybrid, celt };

/// The bit rates at which the bandwidth steps up (and the hysteresis):
/// narrow to medium, medium to wide, wide to superwide, superwide to full;
/// for voice and for music.
const voice_thresholds = [8]i32{ 9000, 700, 9000, 700, 13500, 1000, 14000, 2000 };
const music_thresholds = [8]i32{ 9000, 700, 9000, 700, 11000, 1000, 12000, 2000 };
/// The rate above which two channels stay two.
const stereo_voice_threshold = 19000;
const stereo_music_threshold = 17000;
/// The rate below which sound goes to SILK (or hybrid) rather than CELT:
/// for voice of one channel and of two wide ones, and for music.
const mode_voice_threshold = 64000;
const mode_voice_stereo_threshold = 44000;
const mode_music_threshold = 10000;

/// What the width of two channels is followed by.
const StereoWidth = struct {
    xx: f32 = 0,
    xy: f32 = 0,
    yy: f32 = 0,
    smoothed_width: f32 = 0,
    max_follower: f32 = 0,
};

pub const OpusEncoder = struct {
    channels: u32,
    application: u32,
    /// Samples a packet.
    packet_size: u32,
    /// Bits a second asked for, and the packet's (in CBR its bytes'),
    /// VBR (and constrained) or CBR.
    bitrate: i32,
    bitrate_bps: i32,
    vbr: bool,
    constrained: bool,
    complexity: u32,
    /// How likely voice is by the analysis, 0 to 100, or -1.
    voice_ratio: i32,
    delay: u32,
    stream_channels: u32,
    /// The channels of the packet before, and whether this one is the
    /// last of two before one.
    prev_channels: u32,
    to_mono: bool,
    bandwidth: Bandwidth,
    /// The bandwidth the rate chose, before the limits.
    auto_bandwidth: Bandwidth,
    max_bandwidth: Bandwidth,
    /// What the analysis heard, the last time it said.
    detected_bandwidth: ?Bandwidth,
    mode: Mode,
    prev_mode: ?Mode,
    first: bool,
    /// A 20 ms frame before the last of a packet is being coded.
    nonfinal_frame: bool,
    /// A step of SILK's rate is coded: its redundancy at the end of the
    /// packet before, the step at the start of this one.
    silk_bw_switch: bool,
    opus_can_switch: bool,
    /// What SILK said of the last packet.
    silk_result: silk.Result,
    /// How wide two channels are coded (Q14): what the rate gives (or
    /// SILK's, in a hybrid packet), and what the last frame was.
    silk_stereo_width_q14: i32,
    hybrid_stereo_width_q14: i32,
    /// The high band's gain in a hybrid packet, the last frame's.
    prev_hb_gain: f32,
    /// The high-pass's memory, two a channel; voice's cutoff, the log of
    /// it in Q15, smoothed.
    hp_mem: [4]f32,
    variable_hp_smth2_q15: i32,
    width: StereoWidth,
    /// The loudest an active frame has been, decaying.
    peak_signal_energy: f32,
    analysis: tonality.Analysis,
    /// The sound before the frame, `encoder_buffer` samples of each
    /// channel, interleaved.
    delay_buffer: [2 * encoder_buffer]f32,
    /// A frame with the samples before it, filtered; a packet's samples
    /// as floats; SILK's packet in 16 bits; the 2.5 ms CELT starts over
    /// from.
    pcm_buf: [2 * (packet_max + delay_compensation)]f32,
    input: [2 * packet_max]f32,
    silk_pcm: [2 * packet_max]i16,
    tmp_prefill: [2 * quarter_frame]f32,
    /// The frames of a packet before they are put together.
    frame_data: [3][frame_bytes_max]u8,
    /// Packets handed out.
    packets: u64,
    /// The range coder's state at the end of the last packet, which a
    /// decoder that read it all ends in too (0 for a packet that says
    /// nothing).
    range_final: u32,
    celt: celt.CeltEncoder,
    silk: silk.Encoder,
};

/// The TOC of a frame of `frame_size` samples in `mode` at `bandwidth`.
fn toc(mode: Mode, frame_size: u32, bandwidth: Bandwidth, channels: u32) u8 {
    var period: u8 = 0;
    var rate: u32 = 48000 / frame_size;
    while (rate < 400) : (period += 1) rate <<= 1;
    const stereo: u8 = @intFromBool(channels == 2);
    const band: u8 = @intCast(@intFromEnum(bandwidth));
    return switch (mode) {
        .silk => band << 5 | (period - 2) << 3 | stereo << 2,
        .celt => 0x80 | (@max(1, band) - 1) << 5 | period << 3 | stereo << 2,
        .hybrid => 0x60 | (band - 3) << 4 | (period - 2) << 3 | stereo << 2,
    };
}

/// The coder a rate is judged for: not known yet, SILK (alone or in a
/// hybrid packet) or CELT.
const Judged = enum { unknown, silk, celt };

/// The rate a 20 ms frame of the same quality would take, which the
/// decisions are made by: less the overhead of shorter frames, of CBR, of
/// less complexity.
fn equivRate(bitrate: i32, channels: u32, frame_rate: i32, vbr: bool, complexity: u32, judged: Judged) i32 {
    var equiv = bitrate;
    if (frame_rate > 50) equiv -= (40 * @as(i32, @intCast(channels)) + 20) * (frame_rate - 50);
    if (!vbr) equiv -= @divTrunc(equiv, 12);
    equiv = @divTrunc(equiv * (90 + @as(i32, @intCast(complexity))), 100);
    switch (judged) {
        // SILK without the delayed decision, about a fifth less.
        .silk => if (complexity < 2) {
            equiv = @divTrunc(equiv * 4, 5);
        },
        // CELT without the pitch filter, about a tenth less.
        .celt => if (complexity < 5) {
            equiv = @divTrunc(equiv * 9, 10);
        },
        .unknown => {},
    }
    return equiv;
}

/// The rate SILK gets of a hybrid packet's `rate`: a table by the rate a
/// channel, the most at the lowest rates, half of what lies above
/// 64 kbit/s; a little more in CBR and for superwideband.
fn silkRateForHybrid(rate_in: i32, bandwidth: Bandwidth, frame_20ms: bool, vbr: bool, channels: u32) i32 {
    const table = [_][3]i32{
        .{ 0, 0, 0 },
        .{ 12000, 10000, 10000 },
        .{ 16000, 13500, 13500 },
        .{ 20000, 16000, 16000 },
        .{ 24000, 18000, 18000 },
        .{ 32000, 22000, 22000 },
        .{ 64000, 38000, 38000 },
    };
    const c: i32 = @intCast(channels);
    const rate = @divTrunc(rate_in, c);
    const entry: usize = 1 + @as(usize, @intFromBool(frame_20ms));
    var i: usize = 1;
    while (i < table.len and table[i][0] <= rate) i += 1;
    var silk_rate: i32 = undefined;
    if (i == table.len) {
        silk_rate = table[i - 1][entry] + @divTrunc(rate - table[i - 1][0], 2);
    } else {
        const lo = table[i - 1][entry];
        const hi = table[i][entry];
        const x0 = table[i - 1][0];
        const x1 = table[i][0];
        silk_rate = @divTrunc(lo * (x1 - rate) + hi * (rate - x0), x1 - x0);
    }
    if (!vbr) silk_rate += 100;
    if (bandwidth == .superwide) silk_rate += 300;
    silk_rate *= c;
    if (channels == 2 and rate >= 12000) silk_rate -= 1000;
    return silk_rate;
}

/// The bytes a redundant frame of 5 ms gets: the rate of the packet for
/// 5 ms frames and half again, no more than its share of the packet's
/// room; none where that is too few to be worth it, 257 at most.
fn redundancyBytes(max_data_bytes: u32, bitrate: i32, frame_rate: i32, channels: u32) u32 {
    const base_bits: i32 = 40 * @as(i32, @intCast(channels)) + 20;
    var redundancy_rate = bitrate + base_bits * (200 - frame_rate);
    redundancy_rate = @divTrunc(3 * redundancy_rate, 2);
    var bytes = @divTrunc(redundancy_rate, 1600);
    const available_bits = @as(i32, @intCast(max_data_bytes)) * 8 - 2 * base_bits;
    const cap = @divTrunc(@divTrunc(available_bits * 240, 240 + @divTrunc(48000, frame_rate)) + base_bits, 8);
    bytes = @min(bytes, cap);
    if (bytes > 4 + 8 * @as(i32, @intCast(channels))) return @intCast(@min(257, bytes));
    return 0;
}

/// How unlike two channels are, 0 to 1: their correlation and the
/// difference of their loudness over the packet, smoothed over a second,
/// its peak followed, times 20.
fn stereoWidth(mem: *StereoWidth, pcm: [*]const f32, frame_size: u32) f32 {
    const frame_rate: f32 = @floatFromInt(48000 / frame_size);
    const short_alpha = 1.0 - 25.0 / @max(50.0, frame_rate);
    const scale = 1.0 / 32768.0;
    var xx: f32 = 0;
    var xy: f32 = 0;
    var yy: f32 = 0;
    var i: usize = 0;
    while (i + 3 < frame_size) : (i += 4) {
        var pxx: f32 = 0;
        var pxy: f32 = 0;
        var pyy: f32 = 0;
        inline for (0..4) |k| {
            const x = pcm[2 * (i + k)] * scale;
            const y = pcm[2 * (i + k) + 1] * scale;
            pxx += x * x;
            pxy += x * y;
            pyy += y * y;
        }
        xx += pxx;
        xy += pxy;
        yy += pyy;
    }
    if (!(xx < 1e9) or !(yy < 1e9)) {
        xx = 0;
        xy = 0;
        yy = 0;
    }
    mem.xx += short_alpha * (xx - mem.xx);
    mem.xy += short_alpha * (xy - mem.xy);
    mem.yy += short_alpha * (yy - mem.yy);
    mem.xx = @max(0, mem.xx);
    mem.xy = @max(0, mem.xy);
    mem.yy = @max(0, mem.yy);
    if (@max(mem.xx, mem.yy) > 8e-4) {
        const sqrt_xx = @sqrt(mem.xx);
        const sqrt_yy = @sqrt(mem.yy);
        const qrrt_xx = @sqrt(sqrt_xx);
        const qrrt_yy = @sqrt(sqrt_yy);
        mem.xy = @min(mem.xy, sqrt_xx * sqrt_yy);
        const corr = mem.xy / (1e-15 + sqrt_xx * sqrt_yy);
        const ldiff = @abs(qrrt_xx - qrrt_yy) / (1e-15 + qrrt_xx + qrrt_yy);
        const width = @sqrt(1.0 - corr * corr) * ldiff;
        mem.smoothed_width += (width - mem.smoothed_width) / frame_rate;
        mem.max_follower = @max(mem.max_follower - 0.02 / frame_rate, mem.smoothed_width);
    }
    return @min(1.0, 20 * mem.max_follower);
}

/// Whether nothing in `n` samples lies above the last of 16 bits.
fn digitalSilence(pcm: [*]const f32, n: usize) bool {
    for (0..n) |i| {
        if (@abs(pcm[i]) > 0.5) return false;
    }
    return true;
}

/// The mean of the squares of `n` samples.
fn frameEnergy(pcm: [*]const f32, n: usize) f32 {
    var sum: f32 = 0;
    for (0..n) |i| sum += pcm[i] * pcm[i];
    return sum / @as(f32, @floatFromInt(n));
}

/// The DC taken out: a one-pole high-pass at 3 Hz.
fn dcReject(st: *OpusEncoder, in: [*]const f32, out: [*]f32, len: usize) void {
    const coef: f32 = 6.3 * 3.0 / 48000.0;
    const coef2 = 1 - coef;
    const channels = st.channels;
    for (0..channels) |c| {
        var m = st.hp_mem[2 * c];
        for (0..len) |i| {
            const x = in[channels * i + c];
            out[channels * i + c] = x - m;
            m = coef * x + 1e-30 + coef2 * m;
        }
        st.hp_mem[2 * c] = m;
    }
}

/// Voice's high-pass: a second-order one at `cutoff_hz`, its
/// coefficients in Q28.
fn hpCutoff(st: *OpusEncoder, in: [*]const f32, out: [*]f32, len: usize, cutoff_hz: i32) void {
    // 1.5 pi / 1000 in Q19, over the rate in kHz; 0.92 in Q9.
    const fc_q19 = @divTrunc(fix.smulbb(2471, cutoff_hz), 48);
    const r_q28 = (1 << 28) - 471 * fc_q19;
    const r_q22 = r_q28 >> 6;
    const a_q28 = [2]i32{ fix.smulww(r_q22, fix.smulww(fc_q19, fc_q19) - (2 << 22)), fix.smulww(r_q22, r_q22) };
    const scale: f32 = 1.0 / 268435456.0;
    const r: f32 = @as(f32, @floatFromInt(r_q28)) * scale;
    const b = [3]f32{ r, @as(f32, @floatFromInt(-r_q28 << 1)) * scale, r };
    const a = [2]f32{ @as(f32, @floatFromInt(a_q28[0])) * scale, @as(f32, @floatFromInt(a_q28[1])) * scale };
    const channels = st.channels;
    for (0..channels) |c| {
        var s0 = st.hp_mem[2 * c];
        var s1 = st.hp_mem[2 * c + 1];
        for (0..len) |i| {
            const x = in[channels * i + c];
            const y = s0 + b[0] * x;
            s0 = s1 - y * a[0] + b[1] * x;
            s1 = -y * a[1] + b[2] * x + 1e-30;
            out[channels * i + c] = y;
        }
        st.hp_mem[2 * c] = s0;
        st.hp_mem[2 * c + 1] = s1;
    }
}

/// Two channels drawn towards their middle by 1 - `g2`, from 1 - `g1`
/// over the overlap.
fn stereoFade(buf: [*]f32, g1_in: f32, g2_in: f32, frame_size: usize) void {
    const g1 = 1 - g1_in;
    const g2 = 1 - g2_in;
    for (0..frame_size) |i| {
        var g = g2;
        if (i < tables.overlap) {
            const w = tables.window[i] * tables.window[i];
            g = w * g2 + (1 - w) * g1;
        }
        const diff = g * 0.5 * (buf[2 * i] - buf[2 * i + 1]);
        buf[2 * i] -= diff;
        buf[2 * i + 1] += diff;
    }
}

/// `frame_size` samples a channel scaled by `g2`, from `g1` over the
/// overlap.
fn gainFade(buf: [*]f32, g1: f32, g2: f32, frame_size: usize, channels: u32) void {
    for (0..frame_size) |i| {
        var g = g2;
        if (i < tables.overlap) {
            const w = tables.window[i] * tables.window[i];
            g = w * g2 + (1 - w) * g1;
        }
        for (0..channels) |c| buf[i * channels + c] *= g;
    }
}

/// What the packet layer decided for a frame.
const FramePlan = struct {
    /// A redundant CELT frame of 5 ms goes with it: at its start
    /// (`celt_to_silk`, after CELT) or at its end (before CELT).
    redundancy: bool,
    celt_to_silk: bool,
    /// SILK starts over from the 10 ms before (1), keeping a step of its
    /// rate going (2), or not (0).
    prefill: u2,
    /// The last packet before CELT: coded in this mode, the next as CELT.
    to_celt: bool,
    equiv_rate: i32,
    info: *const tonality.Info,
    is_silence: bool,
    /// Padded to `max_data_bytes` in CBR (false: a frame gathered into a
    /// packet, padded there).
    pad: bool,
};

/// One frame of `pcm` (`frame_size` samples a channel) coded into `out`
/// with its TOC, in at most `max_data_bytes`: the bytes.
fn codeFrame(st: *OpusEncoder, pcm: [*]const f32, frame_size: u32, out: [*]u8, max_data_bytes: u32, plan: FramePlan) u32 {
    const channels = st.channels;
    const total_buffer = st.delay;
    const frame_rate: i32 = @intCast(48000 / frame_size);
    var redundancy = plan.redundancy;
    var celt_to_silk = plan.celt_to_silk;
    var prefill = plan.prefill;
    var curr_bandwidth = st.bandwidth;
    st.range_final = 0;

    // The analysis's word on activity, which holds SILK's VAD down.
    var inactive = false;
    if (plan.is_silence) {
        inactive = true;
    } else if (plan.info.valid and plan.info.activity_probability < activity_threshold) {
        // A loud noise counts as active.
        inactive = st.peak_signal_energy >= pseudo_snr_threshold * frameEnergy(pcm, frame_size * channels);
    }

    // The first frame at a new rate of SILK's.
    if (st.silk_bw_switch) {
        redundancy = true;
        celt_to_silk = true;
        st.silk_bw_switch = false;
        prefill = 2;
    }
    if (st.mode == .celt) redundancy = false;
    var redundancy_bytes: u32 = 0;
    if (redundancy) {
        redundancy_bytes = redundancyBytes(max_data_bytes, st.bitrate_bps, frame_rate, st.stream_channels);
        if (redundancy_bytes == 0) redundancy = false;
    }
    const wanted: i64 = @divTrunc(@as(i64, st.bitrate_bps) * frame_size, 48000 * 8);
    const bytes_target: i32 = @intCast(@min(@as(i64, max_data_bytes - redundancy_bytes), wanted) - 1);

    const data = out + 1;
    var enc = RangeEncoder.init(data, max_data_bytes - 1);

    // The samples kept and the frame, filtered.
    @memcpy(st.pcm_buf[0 .. total_buffer * channels], st.delay_buffer[(encoder_buffer - total_buffer) * channels ..][0 .. total_buffer * channels]);
    const hp_smth1_q15 = if (st.mode == .celt) fix.lshift(fix.lin2log(60), 8) else st.silk.channel[0].variable_hp_smth1_q15;
    st.variable_hp_smth2_q15 = fix.smlawb(st.variable_hp_smth2_q15, hp_smth1_q15 - st.variable_hp_smth2_q15, 983);
    const cutoff_hz = fix.log2lin(st.variable_hp_smth2_q15 >> 8);
    const fresh = @as([*]f32, &st.pcm_buf) + total_buffer * channels;
    if (st.application == ac.ACAPP_VOICE) hpCutoff(st, pcm, fresh, frame_size, cutoff_hz) else dcReject(st, pcm, fresh, frame_size);

    // SILK's part.
    var hb_gain: f32 = 1;
    var silk_bitrate: i32 = 0;
    var ret: u32 = 0;
    if (st.mode != .celt) {
        // In a 60 ms packet at 50/3 packets a second, not 16, which
        // would give 4 % less.
        const total_bitrate: i32 = @intCast(@divTrunc(8 * @as(i64, bytes_target) * 48000, frame_size));
        if (st.mode == .hybrid) {
            silk_bitrate = silkRateForHybrid(total_bitrate, curr_bandwidth, frame_size == 960, st.vbr, st.stream_channels);
            // The high band turned down as it gets fewer bits.
            const celt_rate: f32 = @floatFromInt(total_bitrate - silk_bitrate);
            hb_gain = 1.0 - 0.5 * @exp2(-celt_rate / 1024.0);
        } else {
            silk_bitrate = total_bitrate;
        }
        var ctl: silk.Control = .{
            .channels_api = channels,
            .channels_internal = st.stream_channels,
            .desired_fs_khz = switch (curr_bandwidth) {
                .narrow => 8,
                .medium => 12,
                else => 16,
            },
            // No narrower band in a hybrid packet at the lowest rates.
            .min_fs_khz = if (st.mode == .hybrid) 16 else 8,
            .max_fs_khz = 16,
            .payload_size_ms = 1000 * frame_size / 48000,
            .bit_rate = silk_bitrate,
            .max_bits = @intCast((max_data_bytes - 1) * 8),
            .use_cbr = !st.vbr,
            .complexity = st.complexity,
            .to_mono = st.to_mono,
            .opus_can_switch = st.opus_can_switch,
            .inactive = inactive,
        };
        if (st.mode == .silk) {
            // At the fewest bytes a narrower internal rate.
            var effective_max_rate = frame_rate * @as(i32, @intCast(max_data_bytes)) * 8;
            if (frame_rate > 50) effective_max_rate = @divTrunc(effective_max_rate * 2, 3);
            if (effective_max_rate < 8000) {
                ctl.max_fs_khz = 12;
                ctl.desired_fs_khz = @min(12, ctl.desired_fs_khz);
            }
            if (effective_max_rate < 7000) {
                ctl.max_fs_khz = 8;
                ctl.desired_fs_khz = 8;
            }
        }
        // Room for the redundant frame: its bytes, a bit for where it
        // goes and, in a hybrid packet, 20 for the flag and its size.
        if (redundancy and redundancy_bytes >= 2) {
            ctl.max_bits -= @intCast(redundancy_bytes * 8 + 1);
            if (st.mode == .hybrid) ctl.max_bits -= 20;
        }
        if (ctl.use_cbr) {
            // CBR with CELT after it: SILK in VBR, taking up to a quarter
            // of what is left over its rate; CELT fills the packet.
            if (st.mode == .hybrid) {
                const other_bits: i32 = @max(0, ctl.max_bits - @divTrunc(silk_bitrate * @as(i32, @intCast(frame_size)), 48000));
                ctl.max_bits = @max(0, ctl.max_bits - @divTrunc(other_bits * 3, 4));
                ctl.use_cbr = false;
            }
        } else if (st.mode == .hybrid) {
            // SILK's share of the most bits.
            const max_rate = silkRateForHybrid(@divTrunc(ctl.max_bits * 48000, @as(i32, @intCast(frame_size))), curr_bandwidth, frame_size == 960, st.vbr, st.stream_channels);
            ctl.max_bits = @divTrunc(max_rate * @as(i32, @intCast(frame_size)), 48000);
        }
        if (prefill != 0) {
            // A smooth onset 2.5 ms before the frame: the redundant CELT
            // frame covers the samples from there.
            const offset = channels * (encoder_buffer - st.delay - quarter_frame);
            gainFade(@as([*]f32, &st.delay_buffer) + offset, 0, 1, quarter_frame, channels);
            @memset(st.delay_buffer[0..offset], 0);
            for (0..encoder_buffer * channels) |i| st.silk_pcm[i] = flp.float2short(st.delay_buffer[i]);
            st.silk_result = silk.prefill(&st.silk, &ctl, &st.silk_pcm, prefill == 2);
            ctl.opus_can_switch = false;
        }
        for (0..frame_size * channels) |i| st.silk_pcm[i] = flp.float2short(fresh[i]);
        st.silk_result = silk.encode(&st.silk, &ctl, &st.silk_pcm, frame_size, &enc);
        if (st.mode == .silk) {
            curr_bandwidth = switch (st.silk_result.fs_khz) {
                8 => .narrow,
                12 => .medium,
                else => .wide,
            };
        }
        // A step of the rate is ready: the redundancy at the end of this
        // packet, the step at the start of the next.
        st.opus_can_switch = st.silk_result.switch_ready and !st.nonfinal_frame;
        if (st.opus_can_switch) {
            redundancy_bytes = redundancyBytes(max_data_bytes, st.bitrate_bps, frame_rate, st.stream_channels);
            redundancy = redundancy_bytes != 0;
            celt_to_silk = false;
            st.silk_bw_switch = true;
        }
    }

    // CELT's part: its band, its channels.
    const c = &st.celt;
    c.end = switch (curr_bandwidth) {
        .narrow => 13,
        .medium, .wide => 17,
        .superwide => 19,
        .full => 21,
    };
    c.stream_channels = st.stream_channels;
    c.bitrate = celt.bitrate_max;
    if (st.mode != .silk) {
        c.disable_pf = false;
        c.force_intra = false;
    }
    const mode_change = st.mode != .silk and st.prev_mode != null and st.mode != st.prev_mode.?;
    if (mode_change) @memcpy(st.tmp_prefill[0 .. quarter_frame * channels], st.delay_buffer[(encoder_buffer - total_buffer - quarter_frame) * channels ..][0 .. quarter_frame * channels]);
    const total = total_buffer + frame_size;
    if (encoder_buffer > total) {
        const keep = (encoder_buffer - total) * channels;
        for (0..keep) |i| st.delay_buffer[i] = st.delay_buffer[i + frame_size * channels];
        @memcpy(st.delay_buffer[keep..][0 .. total * channels], st.pcm_buf[0 .. total * channels]);
    } else {
        @memcpy(st.delay_buffer[0 .. encoder_buffer * channels], st.pcm_buf[(total - encoder_buffer) * channels ..][0 .. encoder_buffer * channels]);
    }
    // The fades after the samples are kept: SILK has them as they were.
    if (st.prev_hb_gain < 1 or hb_gain < 1) gainFade(&st.pcm_buf, st.prev_hb_gain, hb_gain, frame_size, channels);
    st.prev_hb_gain = hb_gain;
    // Narrower at low rates: by the rate, or as SILK found in a hybrid
    // packet.
    if (st.mode != .hybrid or st.stream_channels == 1) {
        if (plan.equiv_rate > 32000) {
            st.silk_stereo_width_q14 = 16384;
        } else if (plan.equiv_rate < 16000) {
            st.silk_stereo_width_q14 = 0;
        } else {
            st.silk_stereo_width_q14 = 16384 - @divTrunc(2048 * (32000 - plan.equiv_rate), plan.equiv_rate - 14000);
        }
    } else {
        st.silk_stereo_width_q14 = st.silk_result.stereo_width_q14;
    }
    if (channels == 2 and (st.hybrid_stereo_width_q14 < 16384 or st.silk_stereo_width_q14 < 16384)) {
        const g1 = @as(f32, @floatFromInt(st.hybrid_stereo_width_q14)) / 16384.0;
        const g2 = @as(f32, @floatFromInt(st.silk_stereo_width_q14)) / 16384.0;
        stereoFade(&st.pcm_buf, g1, g2, frame_size);
        st.hybrid_stereo_width_q14 = st.silk_stereo_width_q14;
    }

    // The redundancy said: in a hybrid packet a flag and its size; in
    // SILK's, which it follows, its length tells.
    const hybrid = st.mode == .hybrid;
    const room: i32 = @intCast(max_data_bytes - 1);
    if (st.mode != .celt and enc.tell() + 17 + 20 * @as(i32, @intFromBool(hybrid)) <= 8 * room) {
        if (hybrid) enc.bitLogp(redundancy, 12);
        if (redundancy) {
            enc.bitLogp(celt_to_silk, 1);
            const max_redundancy: i32 = if (hybrid) room - ((enc.tell() + 8 + 3 + 7) >> 3) else room - ((enc.tell() + 7) >> 3);
            redundancy_bytes = @intCast(@min(257, @max(2, @min(max_redundancy, @as(i32, @intCast(redundancy_bytes))))));
            if (hybrid) enc.uint(redundancy_bytes - 2, 256);
        }
    } else {
        redundancy = false;
    }
    if (!redundancy) {
        st.silk_bw_switch = false;
        redundancy_bytes = 0;
    }
    const start_band: u32 = if (st.mode != .celt) 17 else 0;
    var nb_compr_bytes: u32 = undefined;
    if (st.mode == .silk) {
        ret = @intCast((enc.tell() + 7) >> 3);
        enc.done();
        nb_compr_bytes = ret;
    } else {
        nb_compr_bytes = (max_data_bytes - 1) - redundancy_bytes;
        enc.shrink(nb_compr_bytes);
    }
    if (redundancy or st.mode != .silk) c.analysis = plan.info.*;
    if (hybrid) c.silk_info = .{ .signal_type = st.silk_result.signal_type, .offset = st.silk_result.offset };

    // The redundant frame at the start, after CELT: 5 ms of the full
    // band, in its own range coder after the rest; CELT then starts
    // over.
    var redundant_rng: u32 = 0;
    if (redundancy and celt_to_silk) {
        c.start = 0;
        c.vbr = false;
        c.bitrate = celt.bitrate_max;
        _ = c.encode(&st.pcm_buf, redundant_frame, data + nb_compr_bytes, redundancy_bytes);
        redundant_rng = c.rng;
        c.reset();
    }
    c.start = start_band;
    if (st.mode != .silk) {
        c.vbr = st.vbr;
        if (hybrid) {
            if (st.vbr) {
                c.bitrate = st.bitrate_bps - silk_bitrate;
                c.constrained_vbr = false;
            }
        } else if (st.vbr) {
            c.constrained_vbr = st.constrained;
            c.bitrate = st.bitrate_bps;
        }
        // After another mode CELT starts over from the 2.5 ms before,
        // its first frame on its own.
        if (mode_change) {
            var dummy: [2]u8 = undefined;
            c.reset();
            _ = c.encode(&st.tmp_prefill, quarter_frame, &dummy, 2);
            c.disable_pf = true;
            c.force_intra = true;
        }
        if (enc.tell() <= 8 * @as(i32, @intCast(nb_compr_bytes))) {
            ret = c.encodeWith(&st.pcm_buf, frame_size, &enc, nb_compr_bytes);
            // The redundant frame moved up to where CELT's ended.
            if (redundancy and celt_to_silk and hybrid and nb_compr_bytes != ret) {
                for (0..redundancy_bytes) |i| data[ret + i] = data[nb_compr_bytes + i];
                nb_compr_bytes = ret + redundancy_bytes;
            }
        }
    }

    // The redundant frame at the end, before CELT: the 5 ms that end the
    // frame, after 2.5 ms to start from.
    if (redundancy and !celt_to_silk) {
        var dummy: [2]u8 = undefined;
        c.reset();
        c.start = 0;
        c.disable_pf = true;
        c.force_intra = true;
        c.vbr = false;
        c.bitrate = celt.bitrate_max;
        if (hybrid) {
            nb_compr_bytes = ret;
            enc.shrink(nb_compr_bytes);
        }
        _ = c.encode(@as([*]const f32, &st.pcm_buf) + channels * (frame_size - redundant_frame - quarter_frame), quarter_frame, &dummy, 2);
        _ = c.encode(@as([*]const f32, &st.pcm_buf) + channels * (frame_size - redundant_frame), redundant_frame, data + nb_compr_bytes, redundancy_bytes);
        redundant_rng = c.rng;
    }

    out[0] = toc(st.mode, frame_size, curr_bandwidth, st.stream_channels);
    st.range_final = enc.rng ^ redundant_rng;
    st.prev_mode = if (plan.to_celt) .celt else st.mode;
    st.prev_channels = st.stream_channels;
    st.first = false;

    if (enc.tell() > 8 * room) {
        // Over the room: a frame that tells the decoder to conceal it.
        out[1] = 0;
        ret = 1;
        st.range_final = 0;
    } else if (st.mode == .silk and !redundancy) {
        // A decoder reads zeros past the end: the last ones left out.
        while (ret > 2 and out[ret] == 0) ret -= 1;
    }
    ret += 1 + redundancy_bytes;
    if (!st.vbr and plan.pad) return padFrame(out, ret, max_data_bytes);
    return ret;
}

/// A packet of one frame (`bytes` with its TOC) padded to `size` bytes,
/// as code 3 says: the frame count, the padding's length, the frame, the
/// zeros.
fn padFrame(out: [*]u8, bytes: u32, size: u32) u32 {
    if (bytes >= size) return bytes;
    const len = bytes - 1;
    const padding = size - (len + 2);
    const full = if (padding > 0) (padding - 1) / 255 else 0;
    const header: u32 = if (padding > 0) 2 + full + 1 else 2;
    var i = len;
    while (i > 0) {
        i -= 1;
        out[header + i] = out[1 + i];
    }
    out[0] |= 3;
    out[1] = if (padding > 0) 0x41 else 0x01;
    if (padding > 0) {
        for (0..full) |k| out[2 + k] = 255;
        out[2 + full] = @intCast(padding - 255 * full - 1);
    }
    @memset(out[header + len .. size], 0);
    return size;
}

/// Each frame's bytes after a packet's TOC, as code 2 and 3 give them.
fn putSize(out: [*]u8, size: u32) u32 {
    if (size < 252) {
        out[0] = @intCast(size);
        return 1;
    }
    out[0] = @intCast(252 + (size & 3));
    out[1] = @intCast((size - out[0]) >> 2);
    return 2;
}

/// The bandwidth the rate affords, the thresholds between music's and
/// voice's by how likely voice is, into `auto_bandwidth` and `bandwidth`.
fn chooseBandwidth(st: *OpusEncoder, equiv_rate: i32, voice_est: i32) void {
    var thresholds: [8]i32 = undefined;
    for (0..8) |i| thresholds[i] = music_thresholds[i] + ((voice_est * voice_est * (voice_thresholds[i] - music_thresholds[i])) >> 14);
    var bandwidth: u32 = @intFromEnum(Bandwidth.full);
    while (true) {
        const row = 2 * (bandwidth - 1);
        var threshold = thresholds[row];
        const hysteresis = thresholds[row + 1];
        if (!st.first) {
            if (@intFromEnum(st.auto_bandwidth) >= bandwidth) threshold -= hysteresis else threshold += hysteresis;
        }
        if (equiv_rate >= threshold) break;
        bandwidth -= 1;
        if (bandwidth == @intFromEnum(Bandwidth.narrow)) break;
    }
    // Medium only when a limit asks for it.
    if (bandwidth == @intFromEnum(Bandwidth.medium)) bandwidth = @intFromEnum(Bandwidth.wide);
    st.auto_bandwidth = @enumFromInt(bandwidth);
    st.bandwidth = st.auto_bandwidth;
    // No step above wideband before SILK is there with its low-pass open.
    if (!st.first and st.mode != .celt and !st.silk_result.in_wb_mode_without_variable_lp and bandwidth > @intFromEnum(Bandwidth.wide)) st.bandwidth = .wide;
}

/// A packet's sound (`packet_size` samples a channel, interleaved, at
/// 16-bit scale) coded into `out`: its bytes.
pub fn codePacket(st: *OpusEncoder, pcm: [*]const f32, out: [*]u8, room: u32) u32 {
    const frame_size = st.packet_size;
    const channels = st.channels;
    const frame_rate: i32 = @intCast(48000 / frame_size);
    var max_data_bytes: u32 = @min(room, frame_bytes_max);
    st.range_final = 0;

    // What the analysis hears.
    var info: tonality.Info = .{};
    var is_silence = false;
    const analysed = st.complexity >= 7;
    if (analysed) {
        is_silence = digitalSilence(pcm, frame_size * channels);
        info = st.analysis.run(pcm, frame_size, channels, 16);
        if (!is_silence and info.activity_probability > activity_threshold) st.peak_signal_energy = @max(0.999 * st.peak_signal_energy, frameEnergy(pcm, frame_size * channels));
    }
    // A silent packet keeps what was heard before it.
    if (!is_silence) st.voice_ratio = -1;
    st.detected_bandwidth = null;
    if (info.valid) {
        const prob = if (st.prev_mode == null) info.music_prob else if (st.prev_mode.? == .celt) info.music_prob_max else info.music_prob_min;
        st.voice_ratio = @intFromFloat(@floor(0.5 + 100 * (1 - prob)));
        st.detected_bandwidth = if (info.bandwidth <= 12) .narrow else if (info.bandwidth <= 14) .medium else if (info.bandwidth <= 16) .wide else if (info.bandwidth <= 18) .superwide else .full;
    }
    const stereo_width: f32 = if (channels == 2) stereoWidth(&st.width, pcm, frame_size) else 0;

    st.bitrate_bps = st.bitrate;
    var cbr_bytes: u32 = 0;
    if (!st.vbr) {
        // Twelve times the rate of packets, a whole number for 60 ms too.
        const rate12: i32 = @intCast(12 * 48000 / frame_size);
        cbr_bytes = @intCast(@min(@divTrunc(@divTrunc(12 * st.bitrate_bps, 8) + @divTrunc(rate12, 2), rate12), @as(i32, @intCast(max_data_bytes))));
        st.bitrate_bps = @divTrunc(@as(i32, @intCast(cbr_bytes)) * rate12 * 8, 12);
        max_data_bytes = @max(1, cbr_bytes);
    }
    const max_rate = frame_rate * @as(i32, @intCast(max_data_bytes)) * 8;
    var equiv_rate = equivRate(st.bitrate_bps, channels, frame_rate, st.vbr, st.complexity, .unknown);

    // How likely voice is, 0 to 127.
    var voice_est: i32 = 48;
    if (st.voice_ratio >= 0) {
        voice_est = (st.voice_ratio * 327) >> 8;
        // Never more than 90 % sure of voice in music's application.
        if (st.application == ac.ACAPP_AUDIO) voice_est = @min(voice_est, 115);
    } else if (st.application == ac.ACAPP_VOICE) {
        voice_est = 115;
    }

    // One channel or two.
    if (channels == 2) {
        var threshold = stereo_music_threshold + ((voice_est * voice_est * (stereo_voice_threshold - stereo_music_threshold)) >> 14);
        if (st.stream_channels == 2) threshold -= 1000 else threshold += 1000;
        st.stream_channels = if (equiv_rate > threshold) 2 else 1;
    } else {
        st.stream_channels = 1;
    }
    equiv_rate = equivRate(st.bitrate_bps, st.stream_channels, frame_rate, st.vbr, st.complexity, .unknown);

    // SILK or CELT.
    if (st.application == ac.ACAPP_LOWDELAY) {
        st.mode = .celt;
    } else {
        const mode_voice: i32 = @intFromFloat((1 - stereo_width) * mode_voice_threshold + stereo_width * mode_voice_stereo_threshold);
        const mode_music: i32 = mode_music_threshold;
        var threshold = mode_music + ((voice_est * voice_est * (mode_voice - mode_music)) >> 14);
        if (st.application == ac.ACAPP_VOICE) threshold += 8000;
        if (st.prev_mode) |prev| {
            if (prev == .celt) threshold -= 4000 else threshold += 4000;
        }
        st.mode = if (equiv_rate >= threshold) .celt else .silk;
        // Too few bytes for SILK to say anything.
        const least: i32 = @divTrunc(@as(i32, if (frame_rate > 50) 9000 else 6000) * @as(i32, @intCast(frame_size)), 48000 * 8);
        if (@as(i32, @intCast(max_data_bytes)) < least) st.mode = .celt;
    }
    if (st.mode != .celt and frame_size < 480) st.mode = .celt;

    // A change between CELT and the others: a redundant frame; to CELT
    // only from 10 ms, this packet still in the mode before.
    var redundancy = false;
    var celt_to_silk = false;
    var to_celt = false;
    if (st.prev_mode) |prev| {
        if ((st.mode != .celt and prev == .celt) or (st.mode == .celt and prev != .celt)) {
            redundancy = true;
            celt_to_silk = st.mode != .celt;
            if (!celt_to_silk) {
                if (frame_size >= 480) {
                    st.mode = prev;
                    to_celt = true;
                } else {
                    redundancy = false;
                }
            }
        }
    }
    // Two channels becoming one keep two for a packet more.
    if (st.stream_channels == 1 and st.prev_channels == 2 and !st.to_mono and st.mode != .celt and (st.prev_mode == null or st.prev_mode.? != .celt)) {
        st.to_mono = true;
        st.stream_channels = 2;
    } else {
        st.to_mono = false;
    }
    equiv_rate = equivRate(st.bitrate_bps, st.stream_channels, frame_rate, st.vbr, st.complexity, if (st.mode == .celt) .celt else .silk);

    // SILK after CELT starts over.
    var prefill: u2 = 0;
    if (st.mode != .celt and st.prev_mode != null and st.prev_mode.? == .celt) {
        st.silk.init();
        prefill = 1;
    }

    // The bandwidth.
    if (st.mode == .celt or st.first or st.silk_result.allow_bandwidth_switch) chooseBandwidth(st, equiv_rate, voice_est);
    if (@intFromEnum(st.bandwidth) > @intFromEnum(st.max_bandwidth)) st.bandwidth = st.max_bandwidth;
    // No hybrid where the packet's room is small.
    if (st.mode != .celt and max_rate < 15000 and @intFromEnum(st.bandwidth) > @intFromEnum(Bandwidth.wide)) st.bandwidth = .wide;
    // No further up than the sound reaches - not under the rate's least,
    // nor in SILK and hybrid under wideband.
    if (st.detected_bandwidth) |detected| {
        const sc: i32 = @intCast(st.stream_channels);
        const least: Bandwidth = if (equiv_rate <= 18000 * sc and st.mode == .celt)
            .narrow
        else if (equiv_rate <= 24000 * sc and st.mode == .celt)
            .medium
        else if (equiv_rate <= 30000 * sc)
            .wide
        else if (equiv_rate <= 44000 * sc)
            .superwide
        else
            .full;
        const heard: Bandwidth = @enumFromInt(@max(@intFromEnum(detected), @intFromEnum(least)));
        st.detected_bandwidth = heard;
        if (@intFromEnum(st.bandwidth) > @intFromEnum(heard)) st.bandwidth = heard;
    }
    // CELT has no medium band.
    if (st.mode == .celt and st.bandwidth == .medium) st.bandwidth = .wide;
    if (st.mode == .silk and @intFromEnum(st.bandwidth) > @intFromEnum(Bandwidth.wide)) st.mode = .hybrid;
    if (st.mode == .hybrid and @intFromEnum(st.bandwidth) <= @intFromEnum(Bandwidth.wide)) st.mode = .silk;

    const plan: FramePlan = .{
        .redundancy = redundancy,
        .celt_to_silk = celt_to_silk,
        .prefill = prefill,
        .to_celt = to_celt,
        .equiv_rate = equiv_rate,
        .info = &info,
        .is_silence = is_silence,
        .pad = true,
    };
    if (frame_size <= frame_max or st.mode == .silk) return codeFrame(st, pcm, frame_size, out, max_data_bytes, plan);

    // CELT and hybrid code 40 and 60 ms as 20 ms frames, then one packet
    // of them; a change to CELT at the last, a redundant frame after CELT
    // at the first.
    const frames = frame_size / frame_max;
    if (analysed) st.analysis.rewind();
    const header_max: u32 = if (frames == 2) 3 else 2 + (frames - 1) * 2;
    const total_room: u32 = if (st.vbr) room else @min(cbr_bytes, room);
    const sum_max = frames + total_room - header_max;
    const kept_to_mono = st.to_mono;
    if (!kept_to_mono) st.prev_channels = st.stream_channels;
    var sizes: [3]u32 = undefined;
    var spent: u32 = 0;
    var frame_info: tonality.Info = .{};
    for (0..frames) |i| {
        st.to_mono = false;
        st.nonfinal_frame = i < frames - 1;
        var frame_plan = plan;
        frame_plan.to_celt = to_celt and i == frames - 1;
        frame_plan.redundancy = redundancy and (frame_plan.to_celt or (!to_celt and i == 0));
        frame_plan.pad = false;
        if (analysed) {
            frame_plan.is_silence = digitalSilence(pcm, frame_size * channels);
            frame_info = st.analysis.info(frame_max);
            frame_plan.info = &frame_info;
        }
        const per_rate: u32 = @intCast(@divTrunc(3 * st.bitrate_bps, @divTrunc(3 * 8 * 48000, @as(i32, frame_max))));
        var frame_room = @min(per_rate, sum_max / frames);
        frame_room = @min(sum_max - spent, frame_room);
        const bytes = codeFrame(st, pcm + i * frame_max * channels, frame_max, &st.frame_data[i], frame_room, frame_plan);
        sizes[i] = bytes - 1;
        spent += bytes;
    }
    st.nonfinal_frame = false;
    st.to_mono = kept_to_mono;

    var data_bytes: u32 = 0;
    var same = true;
    for (0..frames) |i| {
        data_bytes += sizes[i];
        same = same and sizes[i] == sizes[0];
    }
    // Code 3 counts the frames in a byte of its own, and gives each
    // frame's size but the last's when they differ.
    var counted: u32 = 2 + data_bytes;
    if (!same) {
        for (0..frames - 1) |i| counted += @as(u32, if (sizes[i] >= 252) 2 else 1);
    }
    const two: u32 = if (same) 1 + data_bytes else 2 + data_bytes + @intFromBool(sizes[0] >= 252);
    const shortest = if (frames == 2) two else counted;
    // At a constant rate the packet is padded to its size, which only
    // code 3 can say.
    const pad = !st.vbr and shortest < total_room;
    const first = st.frame_data[0][0] & 0xFC;
    var at: u32 = 1;
    if (frames == 2 and !pad) {
        if (same) {
            out[0] = first | 1;
        } else {
            out[0] = first | 2;
            at += putSize(out + at, sizes[0]);
        }
    } else {
        const padding = if (pad) total_room - counted else 0;
        out[0] = first | 3;
        out[1] = @intCast(frames | (if (same) @as(u32, 0) else 0x80) | (if (padding > 0) @as(u32, 0x40) else 0));
        at = 2;
        if (padding > 0) {
            // The padding's length, its own bytes included: 255 for each
            // 254 bytes more and a last byte below 255.
            const full = (padding - 1) / 255;
            for (0..full) |_| {
                out[at] = 255;
                at += 1;
            }
            out[at] = @intCast(padding - 255 * full - 1);
            at += 1;
        }
        if (!same) {
            for (0..frames - 1) |i| at += putSize(out + at, sizes[i]);
        }
    }
    for (0..frames) |i| {
        @memcpy(out[at..][0..sizes[i]], st.frame_data[i][1..][0..sizes[i]]);
        at += sizes[i];
    }
    if (pad) {
        @memset(out[at..total_room], 0);
        return total_room;
    }
    return at;
}

/// The TOC's bandwidth that reaches `hz`, the widest for 0.
fn bandwidthOf(hz: u32) Bandwidth {
    if (hz == 0) return .full;
    if (hz <= 4000) return .narrow;
    if (hz <= 6000) return .medium;
    if (hz <= 8000) return .wide;
    if (hz <= 12000) return .superwide;
    return .full;
}

/// An encoder for what `encoder` asks: Opus at 48 kHz, one or two
/// channels.
pub fn open(encoder: *ACodecEncoder) i32 {
    if (encoder.codec != ac.ACODEC_OPUS) return ac.ACERR_UNSUPPORTED;
    if (encoder.channels == 0 or encoder.channels > 2) return ac.ACERR_UNSUPPORTED;
    // Any rate: `info.rate` says 48000, and the library converts the
    // samples to it.
    const duration = if (encoder.frame_duration == 0) 20000 else encoder.frame_duration;
    const packet_size: u32 = switch (duration) {
        2500, 5000, 10000, 20000, 40000, 60000 => duration * 48 / 1000,
        else => return ac.ACERR_UNSUPPORTED,
    };
    const channels = encoder.channels;
    const sys = encoder.base.sys_base;
    const memory = sys.AllocVec(@sizeOf(OpusEncoder), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return ac.ACERR_NOMEMORY;
    encoder.state = memory;
    const st: *OpusEncoder = @ptrCast(@alignCast(memory));
    setup(st, .{
        .channels = channels,
        .packet_size = packet_size,
        .bitrate = encoder.bitrate,
        .rate_control = encoder.rate_control,
        .complexity = if (encoder.complexity < 0) 9 else @intCast(encoder.complexity),
        .application = encoder.application,
        .max_bandwidth = bandwidthOf(encoder.bandwidth),
    });
    const pre_skip: u32 = st.delay + 120;
    const bitrate = st.bitrate;
    const frames: u32 = if (packet_size > frame_max) packet_size / frame_max else 1;
    const config = &encoder.config;
    config[0] = 0;
    config[1] = @intCast(channels);
    config[2] = @intCast(pre_skip >> 8);
    config[3] = @intCast(pre_skip & 0xFF);
    config[4] = 0;
    config[5] = 0;
    config[6] = 48000 >> 8;
    config[7] = 48000 & 0xFF;
    config[8] = 0;
    config[9] = 0;
    config[10] = 0;
    encoder.info = .{
        .codec = ac.ACODEC_OPUS,
        .rate = 48000,
        .channels = channels,
        .bitrate = @intCast(bitrate),
        .frame_size = packet_size,
        .delay = pre_skip,
        .max_packet = frame_bytes_max * frames + 2 * frames,
        .config = config,
        .config_size = 11,
    };
    return ac.ACERR_OK;
}

/// What `setup` is asked.
pub const Settings = struct {
    channels: u32,
    /// Samples a packet: 120, 240, 480, 960, 1920 or 2880.
    packet_size: u32,
    /// Bits a second, 0 for the module's choice.
    bitrate: u32,
    rate_control: u32,
    complexity: u32,
    application: u32,
    /// The widest band coded.
    max_bandwidth: Bandwidth = .full,
};

/// `st` made ready for a stream, as `settings` ask.
pub fn setup(st: *OpusEncoder, settings: Settings) void {
    const channels = settings.channels;
    const packet_size = settings.packet_size;
    st.channels = channels;
    st.application = settings.application;
    st.packet_size = packet_size;
    st.vbr = settings.rate_control != ac.ACRATE_CBR;
    st.constrained = settings.rate_control == ac.ACRATE_CVBR;
    st.complexity = settings.complexity;
    st.voice_ratio = -1;
    st.delay = if (settings.application == ac.ACAPP_LOWDELAY) 0 else delay_compensation;
    st.stream_channels = channels;
    st.prev_channels = 0;
    st.to_mono = false;
    st.bandwidth = .full;
    st.auto_bandwidth = .full;
    st.max_bandwidth = settings.max_bandwidth;
    st.detected_bandwidth = null;
    st.mode = .hybrid;
    st.prev_mode = null;
    st.first = true;
    st.nonfinal_frame = false;
    st.silk_bw_switch = false;
    st.opus_can_switch = false;
    st.silk_result = .{};
    st.silk_stereo_width_q14 = 16384;
    st.hybrid_stereo_width_q14 = 16384;
    st.prev_hb_gain = 1;
    st.hp_mem = @splat(0);
    st.variable_hp_smth2_q15 = fix.lshift(fix.lin2log(60), 8);
    st.width = .{};
    st.peak_signal_energy = 0;
    st.analysis.init();
    st.range_final = 0;
    st.delay_buffer = @splat(0);
    st.packets = 0;
    st.celt.init(channels, settings.complexity);
    st.silk.init();

    // The rate: the module's choice is 60 bits a frame and a bit a sample
    // a channel; what is asked is held to 6 kbit/s at the least (more for
    // the shortest frames), and to what a packet holds.
    const frames: u32 = if (packet_size > frame_max) packet_size / frame_max else 1;
    const frame_rate: i32 = @intCast(48000 / packet_size);
    var bitrate: i32 = @intCast(@min(settings.bitrate, 4_000_000));
    if (bitrate == 0) bitrate = @as(i32, @intCast(60 * 48000 / packet_size)) + 48000 * @as(i32, @intCast(channels));
    const most: i32 = @intCast(8 * (frame_bytes_max - 1) * 48000 * frames / packet_size);
    st.bitrate = @max(@max(6000, 32 * frame_rate), @min(bitrate, most));
    st.bitrate_bps = st.bitrate;
}

/// What the encoder holds given back: nothing beyond its state.
pub fn free(_: *ACodecEncoder, _: *OpusEncoder) void {}

/// A packet's samples in - or, `samples` null, silence after the end -
/// and its packet coded into `out`: its bytes; 0 once the packets cover
/// the pre-skip and every sample taken.
pub fn encode(encoder: *ACodecEncoder, st: *OpusEncoder, samples: ?[*]const i16, out: [*]u8, room: u32) i32 {
    const count = st.packet_size * st.channels;
    if (samples) |given| {
        for (0..count) |i| st.input[i] = @floatFromInt(given[i]);
    } else {
        const covered = @as(u64, encoder.info.delay) + encoder.taken;
        if (st.packets * st.packet_size >= covered) return 0;
        @memset(st.input[0..count], 0);
    }
    const bytes = codePacket(st, &st.input, out, room);
    st.packets += 1;
    return @intCast(bytes);
}
