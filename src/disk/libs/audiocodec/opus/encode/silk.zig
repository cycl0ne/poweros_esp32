// SPDX-License-Identifier: MIT
//! SILK's packet layer encoded: a packet of 10, 20, 40 or 60 ms of sound
//! at 48 kHz, one or two channels, as the frames of one Opus frame.
//!
//! **The input** is taken down to the internal rate (8, 12 or 16 kHz) by
//! each channel's own resampler (`silk_resample.zig`); two channels are
//! coded as mid and side (`silk_stereo.zig`), or mixed into one when the
//! stream has one.
//!
//! **The packet** begins with each channel's VAD flags and LBRR flag,
//! written last into the bits a placeholder kept for them; no LBRR
//! (low-bitrate redundant) frames are coded - they serve a decoder that
//! has lost packets, and the encoder is not told of any - so every LBRR
//! flag is 0. Then each 20 ms (or 10 ms) frame: the stereo predictors,
//! the mid channel's frame, the side's unless the frame is mid-only.
//!
//! **The rate**: each frame is aimed at the packet's bits shared out
//! over its frames, less what earlier packets went over (a reservoir
//! emptied over 500 ms) and what earlier frames of this one went over;
//! in CBR the last frame of a packet is held to the bits that are left.
//! The SNR each frame aims at follows from its rate by tables measured
//! for each internal rate (`silk_frame.controlSnr`).
//!
//! **The internal rate** is the one the Opus layer asks for (`Control`'s
//! `desired_fs_khz`), held between its least and most. A change is made
//! only where it is not heard: while a pause lets it (the speech activity
//! under a threshold that rises the longer none came, to any activity
//! after 5 s) or when the Opus layer says it may - it codes a CELT frame
//! across the step. A step down closes the low-pass of
//! `silk_frame.LpState` first, over 128 frames, and is then ready
//! (`Result.switch_ready`, 5 / (ms + 5) of the packet's bits kept back
//! for the CELT frame); a step up is made once ready the same way, and
//! the low-pass opens after it, over 256 frames.
//! The frames kept for the analysis are taken to the new rate through
//! 48 kHz, so the resampler goes on from where the stream is.
//!
//! **A prefill** (`prefill`) takes 10 ms in through a reset encoder with
//! nothing written, so a stream that starts over - after CELT, or at a new
//! rate - has its history and its resampler's.

const fix = @import("../silk_fix.zig");
const frame = @import("../silk_frame.zig");
const silk_tables = @import("../silk_tables.zig");
const RangeEncoder = @import("../range.zig").RangeEncoder;
const UpResampler = @import("../silk_resampler.zig").Resampler;
const enc_frame = @import("silk_frame.zig");
const Channel = enc_frame.Channel;
const stereo = @import("silk_stereo.zig");
const flp = @import("silk_float.zig");

/// How far a packet's bits may run ahead of the rate, in ms of it.
const bit_reservoir_decay_ms = 500;
/// The longest a change of internal rate waits for a pause, in ms.
const max_bandwidth_switch_delay_ms = 5000;
/// The longest history a change of rate takes along: 2 frames of 20 ms
/// and the 5 ms of look-ahead.
const history_ms_max = 45;

/// What the Opus layer asks of a packet.
pub const Control = struct {
    /// The channels of the input and the channels coded.
    channels_api: u32,
    channels_internal: u32,
    /// The internal rate the bandwidth asks for, and the least and the
    /// most it may be (kHz: 8, 12 or 16).
    desired_fs_khz: u32,
    min_fs_khz: u32 = 8,
    max_fs_khz: u32 = 16,
    /// 10, 20, 40 or 60.
    payload_size_ms: u32,
    /// Bits a second, and the most bits the packet's frames may take.
    bit_rate: i32,
    max_bits: i32,
    use_cbr: bool,
    complexity: u32,
    /// The last packet before a stream of two channels becomes one: the
    /// side faded out.
    to_mono: bool,
    /// The Opus layer codes what a change of internal rate needs around
    /// this packet: the change may be made now.
    opus_can_switch: bool = false,
    /// The signal analysis found nothing in the packet: the VAD is held
    /// just under its threshold.
    inactive: bool = false,
};

/// What a packet came to.
pub const Result = struct {
    /// The bytes its frames take (0 for a prefill).
    bytes: u32 = 0,
    /// The internal rate it was coded at.
    fs_khz: u32 = 16,
    /// A change of rate waits only for the Opus layer's word.
    switch_ready: bool = false,
    /// A pause: the bandwidth may change before the next packet.
    allow_bandwidth_switch: bool = false,
    /// Wideband, no change of rate under way.
    in_wb_mode_without_variable_lp: bool = false,
    /// How wide the two channels were coded (Q14), 0 for one.
    stereo_width_q14: i32 = 0,
    /// The first channel's last frame: its type and quantisation offset,
    /// which a hybrid packet's CELT part weighs its bits by.
    signal_type: i32 = 0,
    offset: i32 = 0,
};

pub const Encoder = struct {
    channel: [2]Channel,
    stereo: stereo.State,
    channels_api: u32,
    channels_internal: u32,
    prev_channels_internal: u32,
    prev_decode_only_middle: bool,
    /// The bits the packets have gone over the rate, at most 10000.
    n_bits_exceeded: i32,
    /// Whether the last packet ended in a pause a change of rate may take,
    /// and how long none came.
    allow_bandwidth_switch: bool,
    time_since_switch_allowed_ms: i32,
    /// A change of rate's history at 16 bits and at 48 kHz.
    history: [history_ms_max * 16]i16,
    history_api: [history_ms_max * 48]i16,
    scratch: enc_frame.Scratch,
    /// One channel's samples of a frame at 48 kHz.
    buf: [960]i16,
    /// The stereo split's working memory.
    side: [enc_frame.max_frame_length + 2]i16,
    lp_mid: [enc_frame.max_frame_length]i16,
    hp_mid: [enc_frame.max_frame_length]i16,
    lp_side: [enc_frame.max_frame_length]i16,
    hp_side: [enc_frame.max_frame_length]i16,

    /// Ready for a stream.
    pub fn init(e: *Encoder) void {
        for (&e.channel) |*ch| ch.init();
        e.stereo = .{ .mid_side_amp_q0 = @splat(0), .smth_width_q14 = 0 };
        e.channels_api = 1;
        e.channels_internal = 1;
        e.prev_channels_internal = 0;
        e.prev_decode_only_middle = false;
        e.n_bits_exceeded = 0;
        e.allow_bandwidth_switch = false;
        e.time_since_switch_allowed_ms = 0;
    }

    /// The internal rate the encoder codes at.
    pub fn fsKhz(e: *const Encoder) u32 {
        return e.channel[0].fs_khz;
    }
};

/// The channels set up for the packet: the rate, the frames, the
/// complexity; a stream that becomes stereo starts its side over. A step
/// of the rate that is ready sets `switch_ready` and takes the bits it
/// leaves room for out of `max_bits`.
fn controlChannels(e: *Encoder, ctl: *Control, switch_ready: *bool) void {
    if (ctl.channels_internal > e.channels_internal) {
        const side = &e.channel[1];
        side.init();
        e.stereo.pred_prev_q13 = .{ 0, 0 };
        e.stereo.s_side = .{ 0, 0 };
        e.stereo.mid_side_amp_q0 = .{ 0, 1, 0, 1 };
        e.stereo.width_prev_q14 = 0;
        e.stereo.smth_width_q14 = 1 << 14;
        if (e.channels_api == 2) side.resampler = e.channel[0].resampler;
    }
    e.channels_api = ctl.channels_api;
    e.channels_internal = ctl.channels_internal;
    for (0..ctl.channels_internal) |n| {
        const ch = &e.channel[n];
        var fs_khz = controlBandwidth(ch, ctl, e.allow_bandwidth_switch, switch_ready);
        // The side at the mid's rate.
        if (n == 1) fs_khz = e.channel[0].fs_khz;
        setupResampler(e, ch, fs_khz);
        enc_frame.setupFs(ch, fs_khz, ctl.payload_size_ms);
        enc_frame.setupComplexity(ch, ctl.complexity);
        ch.use_cbr = ctl.use_cbr;
    }
}

/// The internal rate of a channel's packet: the one it has, held to
/// `min_fs_khz` and `max_fs_khz`, a step towards `desired_fs_khz` when
/// it may be made - the low-pass closed before a step down, opened after
/// a step up.
fn controlBandwidth(ch: *Channel, ctl: *Control, allow_switch: bool, switch_ready: *bool) u32 {
    const lp = &ch.lp;
    // After a restart that keeps a change going, the rate before it.
    const orig_khz = if (ch.fs_khz != 0) ch.fs_khz else lp.saved_fs_khz;
    if (orig_khz == 0) return ctl.desired_fs_khz;
    if (orig_khz > ctl.max_fs_khz or orig_khz < ctl.min_fs_khz) return @max(ctl.min_fs_khz, @min(48, ctl.max_fs_khz));
    if (lp.transition_frame_no >= enc_frame.transition_frames) lp.mode = 0;
    if (!allow_switch and !ctl.opus_can_switch) return orig_khz;
    const make_room = @divTrunc(ctl.max_bits * 5, @as(i32, @intCast(ctl.payload_size_ms + 5)));
    if (orig_khz > ctl.desired_fs_khz) {
        if (lp.mode == 0) {
            lp.transition_frame_no = enc_frame.transition_frames;
            lp.in_lp_state = .{ 0, 0 };
        }
        if (ctl.opus_can_switch) {
            lp.mode = 0;
            return if (orig_khz == 16) 12 else 8;
        }
        if (lp.transition_frame_no <= 0) {
            switch_ready.* = true;
            ctl.max_bits -= make_room;
        } else {
            lp.mode = -2;
        }
    } else if (orig_khz < ctl.desired_fs_khz) {
        if (ctl.opus_can_switch) {
            lp.transition_frame_no = 0;
            lp.in_lp_state = .{ 0, 0 };
            lp.mode = 1;
            return if (orig_khz == 8) 12 else 16;
        }
        if (lp.mode == 0) {
            switch_ready.* = true;
            ctl.max_bits -= make_room;
        } else {
            lp.mode = 1;
        }
    } else if (lp.mode < 0) {
        lp.mode = 1;
    }
    return orig_khz;
}

/// A channel's resampler set for `fs_khz`: a new one for a channel that
/// starts; for a change of rate the history kept for the analysis taken
/// up to 48 kHz and down through the new resampler, so it is at the new
/// rate and the resampler in the state the stream left it in.
fn setupResampler(e: *Encoder, ch: *Channel, fs_khz: u32) void {
    if (ch.fs_khz == fs_khz) return;
    if (ch.fs_khz == 0) {
        ch.resampler.init(fs_khz);
        return;
    }
    const length_ms = ch.nb_subfr * 5 * 2 + 5;
    const old_samples = length_ms * ch.fs_khz;
    const new_samples = length_ms * fs_khz;
    const api = e.history_api[0 .. length_ms * 48];
    for (0..old_samples) |i| e.history[i] = flp.float2short(ch.x_buf[i]);
    var up: UpResampler = undefined;
    up.init(ch.fs_khz);
    up.process(api, e.history[0..old_samples]);
    ch.resampler.init(fs_khz);
    ch.resampler.process(e.history[0..new_samples], api);
    for (0..new_samples) |i| ch.x_buf[i] = @floatFromInt(e.history[i]);
}

/// 10 ms of `pcm` (48 kHz, `channels_api` interleaved) taken in by an
/// encoder started over, nothing written: its history and its
/// resampler's filled. `keep_transition` keeps a change of rate going
/// across the restart.
pub fn prefill(e: *Encoder, ctl_in: *const Control, pcm: [*]const i16, keep_transition: bool) Result {
    var saved = e.channel[0].lp;
    saved.saved_fs_khz = e.channel[0].fs_khz;
    for (0..ctl_in.channels_internal) |n| {
        const ch = &e.channel[n];
        ch.init();
        if (keep_transition) ch.lp = saved;
        ch.prefill = true;
    }
    var ctl = ctl_in.*;
    ctl.payload_size_ms = 10;
    ctl.complexity = 0;
    const result = run(e, &ctl, pcm, 480, null);
    for (0..ctl_in.channels_internal) |n| e.channel[n].prefill = false;
    return result;
}

/// `n_samples` samples a channel of `pcm` (48 kHz, `channels_api`
/// interleaved) coded into `enc` as one SILK packet: what it came to.
pub fn encode(e: *Encoder, ctl: *const Control, pcm: [*]const i16, n_samples: usize, enc: *RangeEncoder) Result {
    var own = ctl.*;
    return run(e, &own, pcm, n_samples, enc);
}

/// The packet coded, into `enc`, or - `enc` null - only taken in.
fn run(e: *Encoder, ctl: *Control, pcm_in: [*]const i16, n_samples_in: usize, enc_or_null: ?*RangeEncoder) Result {
    var pcm = pcm_in;
    var n_samples = n_samples_in;
    const ch0 = &e.channel[0];
    const ch1 = &e.channel[1];
    ch0.n_frames_encoded = 0;
    ch1.n_frames_encoded = 0;
    var switch_ready = false;
    controlChannels(e, ctl, &switch_ready);

    const n_blocks_10ms = 100 * n_samples / 48000;
    const tot_blocks: u32 = if (n_blocks_10ms > 1) @intCast(n_blocks_10ms >> 1) else 1;
    var curr_block: u32 = 0;
    const fs_khz = ch0.fs_khz;
    const to_buffer_max = 10 * n_blocks_10ms * fs_khz;
    var n_bytes_out: u32 = 0;
    const stereo_api = ctl.channels_api == 2;

    while (true) {
        var to_buffer = @min(ch0.frame_length - ch0.input_buf_ix, to_buffer_max);
        const from_input = to_buffer * 48 / fs_khz;
        const buf = e.buf[0..from_input];
        if (stereo_api and ctl.channels_internal == 2) {
            const id = ch0.n_frames_encoded;
            for (buf, 0..) |*b, n| b.* = pcm[2 * n];
            // A side starting after a single channel takes the mid's
            // resampler as it stands.
            if (e.prev_channels_internal == 1 and id == 0) ch1.resampler = ch0.resampler;
            ch0.resampler.process(ch0.input_buf[ch0.input_buf_ix + 2 ..][0..to_buffer], buf);
            ch0.input_buf_ix += to_buffer;
            to_buffer = @min(ch1.frame_length - ch1.input_buf_ix, 10 * n_blocks_10ms * ch1.fs_khz);
            for (buf, 0..) |*b, n| b.* = pcm[2 * n + 1];
            ch1.resampler.process(ch1.input_buf[ch1.input_buf_ix + 2 ..][0..to_buffer], buf);
            ch1.input_buf_ix += to_buffer;
        } else if (stereo_api) {
            for (buf, 0..) |*b, n| b.* = @truncate(fix.rshiftRound(@as(i32, pcm[2 * n]) + pcm[2 * n + 1], 1));
            ch0.resampler.process(ch0.input_buf[ch0.input_buf_ix + 2 ..][0..to_buffer], buf);
            // Just after two channels: the side's resampler kept going
            // and the two averaged, so the step is not heard.
            if (e.prev_channels_internal == 2 and ch0.n_frames_encoded == 0) {
                ch1.resampler.process(ch1.input_buf[ch1.input_buf_ix + 2 ..][0..to_buffer], buf);
                for (0..ch0.frame_length) |n| {
                    const sum = @as(i32, ch0.input_buf[ch0.input_buf_ix + n + 2]) + ch1.input_buf[ch1.input_buf_ix + n + 2];
                    ch0.input_buf[ch0.input_buf_ix + n + 2] = @truncate(sum >> 1);
                }
            }
            ch0.input_buf_ix += to_buffer;
        } else {
            @memcpy(buf, pcm[0..from_input]);
            ch0.resampler.process(ch0.input_buf[ch0.input_buf_ix + 2 ..][0..to_buffer], buf);
            ch0.input_buf_ix += to_buffer;
        }
        pcm += from_input * ctl.channels_api;
        n_samples -= from_input;
        e.allow_bandwidth_switch = false;

        if (ch0.input_buf_ix < ch0.frame_length) break;
        const frames_per_packet = ch0.frames_per_packet;
        const nfe = ch0.n_frames_encoded;
        if (nfe == 0) {
            if (enc_or_null) |enc| {
                // Room for the VAD and LBRR flags, written at the end.
                const icdf = [2]u8{ @intCast(256 - (@as(u32, 256) >> @intCast((frames_per_packet + 1) * ctl.channels_internal))), 0 };
                enc.icdf(0, &icdf, 8);
            }
        }
        enc_frame.hpVariableCutoff(ch0);

        // The rate of this frame: its share, less what has gone over.
        var n_bits: i32 = @divTrunc(ctl.bit_rate * @as(i32, @intCast(ctl.payload_size_ms)), 1000);
        n_bits = @divTrunc(n_bits, @as(i32, @intCast(frames_per_packet)));
        var target_rate: i32 = if (ctl.payload_size_ms == 10) n_bits * 100 else n_bits * 50;
        target_rate -= @divTrunc(e.n_bits_exceeded * 1000, bit_reservoir_decay_ms);
        if (nfe > 0) {
            if (enc_or_null) |enc| {
                const bits_balance = enc.tell() - n_bits * @as(i32, @intCast(nfe));
                target_rate -= @divTrunc(bits_balance * 1000, bit_reservoir_decay_ms);
            }
        }
        target_rate = fix.limit(target_rate, ctl.bit_rate, 5000);

        var ms_rates: [2]i32 = .{ target_rate, 0 };
        if (ctl.channels_internal == 2) {
            const split = stereo.toMidSide(&e.stereo, ch0.input_buf[2..].ptr, ch1.input_buf[2..].ptr, &e.stereo.pred_ix[nfe], target_rate, ch0.speech_activity_q8, ctl.to_mono, fs_khz, ch0.frame_length, &e.side, &e.lp_mid, &e.hp_mid, &e.lp_side, &e.hp_side);
            e.stereo.mid_only_flags[nfe] = split.mid_only;
            ms_rates = split.rates;
            if (!split.mid_only) {
                // The side's first frame after mid-only ones starts over.
                if (e.prev_decode_only_middle) ch1.restart();
                enc_frame.doVad(ch1, ctl.inactive);
            } else {
                ch1.vad_flags[nfe] = false;
            }
            if (enc_or_null) |enc| {
                stereo.encodePred(enc, &e.stereo.pred_ix[nfe]);
                if (!ch1.vad_flags[nfe]) stereo.encodeMidOnly(enc, split.mid_only);
            }
        } else {
            ch0.input_buf[0] = e.stereo.s_mid[0];
            ch0.input_buf[1] = e.stereo.s_mid[1];
            e.stereo.s_mid = .{ ch0.input_buf[ch0.frame_length], ch0.input_buf[ch0.frame_length + 1] };
        }
        enc_frame.doVad(ch0, ctl.inactive);

        for (0..ctl.channels_internal) |n| {
            const ch = &e.channel[n];
            var max_bits = ctl.max_bits;
            if (tot_blocks == 2 and curr_block == 0) {
                max_bits = @divTrunc(max_bits * 3, 5);
            } else if (tot_blocks == 3) {
                if (curr_block == 0) {
                    max_bits = @divTrunc(max_bits * 2, 5);
                } else if (curr_block == 1) {
                    max_bits = @divTrunc(max_bits * 3, 4);
                }
            }
            var use_cbr = ctl.use_cbr and curr_block == tot_blocks - 1;
            var channel_rate = target_rate;
            if (ctl.channels_internal == 2) {
                channel_rate = ms_rates[n];
                if (n == 0 and ms_rates[1] > 0) {
                    use_cbr = false;
                    max_bits -= @divTrunc(ctl.max_bits, @as(i32, @intCast(tot_blocks * 2)));
                }
            }
            if (channel_rate > 0) {
                enc_frame.controlSnr(ch, channel_rate);
                // The mid's count has gone up by the side's turn, so the
                // side codes its first frame of a packet independently
                // and the rest conditionally, as the decoder reads them.
                const cond: frame.CondCoding = if (@as(i32, @intCast(ch0.n_frames_encoded)) - @as(i32, @intCast(n)) <= 0)
                    .independently
                else if (n > 0 and e.prev_decode_only_middle)
                    .independently_no_ltp_scaling
                else
                    .conditionally;
                if (enc_or_null) |enc| {
                    enc_frame.encodeFrame(ch, enc, cond, max_bits, use_cbr, &e.scratch);
                    n_bytes_out = @intCast((enc.tell() + 7) >> 3);
                } else {
                    enc_frame.prefillFrame(ch);
                }
            }
            ch.input_buf_ix = 0;
            ch.n_frames_encoded += 1;
        }
        e.prev_decode_only_middle = e.stereo.mid_only_flags[ch0.n_frames_encoded - 1];

        if (n_bytes_out > 0 and ch0.n_frames_encoded == frames_per_packet) {
            // The flags, into the room kept for them.
            var flags: u32 = 0;
            for (0..ctl.channels_internal) |n| {
                const ch = &e.channel[n];
                for (0..frames_per_packet) |i| flags = flags << 1 | @intFromBool(ch.vad_flags[i]);
                flags <<= 1;
            }
            if (enc_or_null) |enc| enc.patchInitialBits(flags, @intCast((frames_per_packet + 1) * ctl.channels_internal));
            e.n_bits_exceeded += @as(i32, @intCast(n_bytes_out * 8));
            e.n_bits_exceeded -= @divTrunc(ctl.bit_rate * @as(i32, @intCast(ctl.payload_size_ms)), 1000);
            e.n_bits_exceeded = fix.limit(e.n_bits_exceeded, 0, 10000);
            // A change of rate may be made in a pause: the activity under
            // a threshold that rises the longer none came.
            const threshold_q8 = fix.smlawb(enc_frame.activity_threshold_q8, @intFromFloat((1.0 - 0.05) / @as(f64, max_bandwidth_switch_delay_ms) * (1 << 24) + 0.5), e.time_since_switch_allowed_ms);
            if (ch0.speech_activity_q8 < threshold_q8) {
                e.allow_bandwidth_switch = true;
                e.time_since_switch_allowed_ms = 0;
            } else {
                e.allow_bandwidth_switch = false;
                e.time_since_switch_allowed_ms += @intCast(ctl.payload_size_ms);
            }
        }
        if (n_samples == 0) break;
        curr_block += 1;
    }
    e.prev_channels_internal = ctl.channels_internal;
    const signal_type: i32 = ch0.indices.signal_type;
    return .{
        .bytes = n_bytes_out,
        .fs_khz = ch0.fs_khz,
        .switch_ready = switch_ready,
        .allow_bandwidth_switch = e.allow_bandwidth_switch,
        .in_wb_mode_without_variable_lp = ch0.fs_khz == 16 and ch0.lp.mode == 0,
        .stereo_width_q14 = if (ctl.to_mono) 0 else e.stereo.smth_width_q14,
        .signal_type = signal_type,
        .offset = silk_tables.quantization_offsets_q10[@intCast(signal_type >> 1)][@intCast(ch0.indices.quant_offset_type)],
    };
}
