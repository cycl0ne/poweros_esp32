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

const fix = @import("../silk_fix.zig");
const frame = @import("../silk_frame.zig");
const RangeEncoder = @import("../range.zig").RangeEncoder;
const enc_frame = @import("silk_frame.zig");
const Channel = enc_frame.Channel;
const stereo = @import("silk_stereo.zig");

/// How far a packet's bits may run ahead of the rate, in ms of it.
const bit_reservoir_decay_ms = 500;

/// What the Opus layer asks of a packet.
pub const Control = struct {
    /// The channels of the input and the channels coded.
    channels_api: u32,
    channels_internal: u32,
    /// 8, 12 or 16.
    fs_khz: u32,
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
    }

    /// The internal rate the encoder codes at.
    pub fn fsKhz(e: *const Encoder) u32 {
        return e.channel[0].fs_khz;
    }
};

/// The channels set up for the packet: the rate, the frames, the
/// complexity; a stream that becomes stereo starts its side over.
fn controlChannels(e: *Encoder, ctl: *const Control) void {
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
        const fs_khz = if (n == 1) e.channel[0].fs_khz else ctl.fs_khz;
        if (ch.fs_khz != fs_khz) ch.resampler.init(fs_khz);
        enc_frame.setupFs(ch, fs_khz, ctl.payload_size_ms);
        enc_frame.setupComplexity(ch, ctl.complexity);
        ch.use_cbr = ctl.use_cbr;
    }
}

/// `n_samples` samples a channel of `pcm` (48 kHz, `channels_api`
/// interleaved) coded into `enc` as one SILK packet: the bytes its
/// frames came to.
pub fn encode(e: *Encoder, ctl: *const Control, pcm_in: [*]const i16, n_samples_in: usize, enc: *RangeEncoder) u32 {
    var pcm = pcm_in;
    var n_samples = n_samples_in;
    const ch0 = &e.channel[0];
    const ch1 = &e.channel[1];
    ch0.n_frames_encoded = 0;
    ch1.n_frames_encoded = 0;
    controlChannels(e, ctl);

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

        if (ch0.input_buf_ix < ch0.frame_length) break;
        const frames_per_packet = ch0.frames_per_packet;
        const nfe = ch0.n_frames_encoded;
        if (nfe == 0) {
            // Room for the VAD and LBRR flags, written at the end.
            const icdf = [2]u8{ @intCast(256 - (@as(u32, 256) >> @intCast((frames_per_packet + 1) * ctl.channels_internal))), 0 };
            enc.icdf(0, &icdf, 8);
        }
        enc_frame.hpVariableCutoff(ch0);

        // The rate of this frame: its share, less what has gone over.
        var n_bits: i32 = @divTrunc(ctl.bit_rate * @as(i32, @intCast(ctl.payload_size_ms)), 1000);
        n_bits = @divTrunc(n_bits, @as(i32, @intCast(frames_per_packet)));
        var target_rate: i32 = if (ctl.payload_size_ms == 10) n_bits * 100 else n_bits * 50;
        target_rate -= @divTrunc(e.n_bits_exceeded * 1000, bit_reservoir_decay_ms);
        if (nfe > 0) {
            const bits_balance = enc.tell() - n_bits * @as(i32, @intCast(nfe));
            target_rate -= @divTrunc(bits_balance * 1000, bit_reservoir_decay_ms);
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
                enc_frame.doVad(ch1);
            } else {
                ch1.vad_flags[nfe] = false;
            }
            stereo.encodePred(enc, &e.stereo.pred_ix[nfe]);
            if (!ch1.vad_flags[nfe]) stereo.encodeMidOnly(enc, split.mid_only);
        } else {
            ch0.input_buf[0] = e.stereo.s_mid[0];
            ch0.input_buf[1] = e.stereo.s_mid[1];
            e.stereo.s_mid = .{ ch0.input_buf[ch0.frame_length], ch0.input_buf[ch0.frame_length + 1] };
        }
        enc_frame.doVad(ch0);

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
                enc_frame.encodeFrame(ch, enc, cond, max_bits, use_cbr, &e.scratch);
                n_bytes_out = @intCast((enc.tell() + 7) >> 3);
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
            enc.patchInitialBits(flags, @intCast((frames_per_packet + 1) * ctl.channels_internal));
            e.n_bits_exceeded += @as(i32, @intCast(n_bytes_out * 8));
            e.n_bits_exceeded -= @divTrunc(ctl.bit_rate * @as(i32, @intCast(ctl.payload_size_ms)), 1000);
            e.n_bits_exceeded = fix.limit(e.n_bits_exceeded, 0, 10000);
        }
        if (n_samples == 0) break;
        curr_block += 1;
    }
    e.prev_channels_internal = ctl.channels_internal;
    return n_bytes_out;
}
