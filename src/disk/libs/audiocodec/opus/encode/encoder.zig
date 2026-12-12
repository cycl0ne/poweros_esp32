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
//! same. `ACAPP_LOWDELAY` codes without the 192, its pre-skip 120.
//!
//! **The modes**: the rate decides, as the TOC can say: the bandwidth
//! and, for two channels, whether the stream is stereo or the two mixed
//! into one; each with hysteresis, the thresholds set between music's
//! and voice's by the square of how likely voice is - 48 of 127 for
//! `ACAPP_AUDIO`, a seventh of the way, 115 for `ACAPP_VOICE`, four
//! fifths. A stream is SILK (`silk.zig`) or CELT (`celt.zig`) from its
//! first packet to its last: SILK for `ACAPP_VOICE` in packets of 10 ms
//! or more whose rate lies below the one where CELT takes over from the
//! linear predictive modes (some 62 kbit/s for voice, at 20 ms) and
//! affords no more than wideband - below about 13 kbit/s, or at any
//! rate below that one when `max_bandwidth` holds it to wideband - at
//! the internal rate of the bandwidth: 8 kHz for narrowband, 12 for
//! mediumband, 16 for wideband, at most 12 when the packet's room
//! leaves under 8 kbit/s; CELT for everything else. A rate whose
//! bandwidth calls for SILK and CELT together (hybrid) is CELT, and a
//! stream does not change between them as its rate or its sound would
//! have it. Below 32 kbit/s two channels
//! of CELT are drawn towards the middle, gradually, so the step to one
//! channel is not heard; SILK narrows them itself, and keeps a second
//! channel for one packet more when the stream becomes one, to fade it
//! out.
//!
//! **A packet** is a TOC byte and the frame. CELT's 40 and 60 ms are two
//! or three 20 ms frames in one packet (code 1, 2 or 3), each frame held
//! to the average; SILK's are one frame of two or three of its own. In
//! CBR every packet has the bytes the rate gives it - one of gathered
//! frames, or SILK's, padded to them, which code 3 says; in VBR each
//! frame is sized by its coder and the rate is the average, SILK's
//! trailing zero bytes left out (a decoder reads zeros past the end).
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

/// The most samples a CELT frame codes, and a packet.
const frame_max = 960;
const packet_max = 3 * frame_max;
/// The samples kept before the frame: the room a SILK frame looks ahead.
const encoder_buffer = 480;
const delay_compensation = 192;
/// The most bytes a frame has, its TOC with it.
const frame_bytes_max = 1276;

/// The TOC's bandwidths.
pub const Bandwidth = enum(u32) { narrow, medium, wide, superwide, full };

/// Which coder a stream is.
const Mode = enum { celt, silk };

/// The bit rates at which the bandwidth steps up (and the hysteresis):
/// narrow to medium, medium to wide, wide to superwide, superwide to full;
/// for voice and for music.
const voice_thresholds = [8]i32{ 9000, 700, 9000, 700, 13500, 1000, 14000, 2000 };
const music_thresholds = [8]i32{ 9000, 700, 9000, 700, 11000, 1000, 12000, 2000 };
/// The rate above which two channels stay two.
const stereo_voice_threshold = 19000;
const stereo_music_threshold = 17000;
/// The rate below which voice and music go to SILK (or hybrid) rather
/// than CELT, for one channel; voice gets 8000 more.
const mode_voice_threshold = 64000;
const mode_music_threshold = 10000;

pub const OpusEncoder = struct {
    channels: u32,
    application: u32,
    /// Samples a packet, and the CELT frames it is coded in.
    packet_size: u32,
    frames: u32,
    /// Bits a second asked for, VBR (and constrained) or CBR.
    bitrate: i32,
    vbr: bool,
    constrained: bool,
    complexity: u32,
    /// How likely voice is, 0 to 127.
    voice_est: i32,
    delay: u32,
    stream_channels: u32,
    /// The channels of the packet before, and whether this one is the
    /// last of two before one.
    prev_channels: u32,
    to_mono: bool,
    bandwidth: Bandwidth,
    /// The bandwidth the rate chose, before `max_bandwidth`.
    auto_bandwidth: Bandwidth,
    max_bandwidth: Bandwidth,
    mode: Mode,
    /// SILK's internal rate, 8, 12 or 16.
    silk_fs_khz: u32,
    first: bool,
    /// The high-pass's memory, two a channel; voice's cutoff, the log of
    /// it in Q15, smoothed.
    hp_mem: [4]f32,
    variable_hp_smth2_q15: i32,
    /// How wide two channels are coded, 0 to 1.
    stereo_width: f32,
    /// The sound before the frame, `encoder_buffer` samples of each
    /// channel, interleaved.
    delay_buffer: [2 * encoder_buffer]f32,
    /// A frame with the samples before it, filtered; a packet's samples
    /// as floats; SILK's packet in 16 bits.
    pcm_buf: [2 * (packet_max + delay_compensation)]f32,
    input: [2 * packet_max]f32,
    silk_pcm: [2 * packet_max]i16,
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

/// The TOC of a frame of `frame_size` samples.
fn toc(st: *const OpusEncoder, frame_size: u32) u8 {
    var period: u8 = 0;
    var rate: u32 = 48000 / frame_size;
    while (rate < 400) : (period += 1) rate <<= 1;
    const stereo: u8 = @intFromBool(st.stream_channels == 2);
    if (st.mode == .silk) {
        const band: u8 = switch (st.silk_fs_khz) {
            8 => 0,
            12 => 1,
            else => 2,
        };
        return band << 5 | (period - 2) << 3 | stereo << 2;
    }
    const band: u8 = @intCast(@max(1, @intFromEnum(st.bandwidth)) - 1);
    return 0x80 | band << 5 | period << 3 | stereo << 2;
}

/// The coder a rate is judged for: not known yet, SILK or CELT.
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

/// The bandwidth the rate affords, into `auto_bandwidth`; `bandwidth`
/// that held to `max_bandwidth`.
fn chooseBandwidth(st: *OpusEncoder, equiv_rate: i32) void {
    var thresholds: [8]i32 = undefined;
    for (0..8) |i| thresholds[i] = music_thresholds[i] + ((st.voice_est * st.voice_est * (voice_thresholds[i] - music_thresholds[i])) >> 14);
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
    st.bandwidth = @enumFromInt(@min(bandwidth, @intFromEnum(st.max_bandwidth)));
}

/// The coder of a stream, from its first packet (`max_bytes` the most it
/// may have): SILK for voice at a rate that affords no more than
/// wideband, with its internal rate; CELT else.
fn chooseMode(st: *OpusEncoder, bitrate: i32, frame_rate: i32, max_bytes: u32) Mode {
    if (st.application != ac.ACAPP_VOICE or st.packet_size < 480) return .celt;
    // The threshold between the linear predictive modes and CELT, for a
    // stream judged as one channel.
    const equiv = equivRate(bitrate, st.stream_channels, frame_rate, st.vbr, st.complexity, .unknown);
    const threshold = mode_music_threshold + ((st.voice_est * st.voice_est * (mode_voice_threshold - mode_music_threshold)) >> 14) + 8000;
    if (equiv >= threshold) return .celt;
    // Too few bytes for SILK to say anything.
    const least: i32 = @divTrunc(@as(i32, if (frame_rate > 50) 9000 else 6000) * @as(i32, @intCast(st.packet_size)), 48000 * 8);
    if (@as(i32, @intCast(max_bytes)) < least) return .celt;
    chooseBandwidth(st, equivRate(bitrate, st.stream_channels, frame_rate, st.vbr, st.complexity, .silk));
    // A packet held under 15 kbit/s stays wideband at most.
    const max_rate = frame_rate * @as(i32, @intCast(max_bytes)) * 8;
    if (max_rate < 15000 and @intFromEnum(st.bandwidth) > @intFromEnum(Bandwidth.wide)) st.bandwidth = .wide;
    // More is hybrid, which is not coded: CELT.
    if (@intFromEnum(st.bandwidth) > @intFromEnum(Bandwidth.wide)) return .celt;
    var fs_khz: u32 = switch (st.bandwidth) {
        .narrow => 8,
        .medium => 12,
        else => 16,
    };
    // At the fewest bytes a narrower internal rate.
    var effective_max_rate = max_rate;
    if (frame_rate > 50) effective_max_rate = @divTrunc(effective_max_rate * 2, 3);
    if (effective_max_rate < 8000) fs_khz = @min(fs_khz, 12);
    if (effective_max_rate < 7000) fs_khz = 8;
    st.silk_fs_khz = fs_khz;
    return .silk;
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

/// The samples kept and the frame of `pcm` (`frame_size` samples a
/// channel), filtered, into `pcm_buf`, and the samples kept moved on;
/// voice's cutoff drawn towards `hp_smth1_q15` (the log of a frequency in
/// Q15).
fn prepare(st: *OpusEncoder, pcm: [*]const f32, frame_size: u32, hp_smth1_q15: i32) void {
    const channels = st.channels;
    const total = st.delay + frame_size;
    st.variable_hp_smth2_q15 = fix.smlawb(st.variable_hp_smth2_q15, hp_smth1_q15 - st.variable_hp_smth2_q15, 983);
    const cutoff_hz = fix.log2lin(st.variable_hp_smth2_q15 >> 8);
    @memcpy(st.pcm_buf[0 .. st.delay * channels], st.delay_buffer[(encoder_buffer - st.delay) * channels ..][0 .. st.delay * channels]);
    const fresh = @as([*]f32, &st.pcm_buf) + st.delay * channels;
    if (st.application == ac.ACAPP_VOICE) hpCutoff(st, pcm, fresh, frame_size, cutoff_hz) else dcReject(st, pcm, fresh, frame_size);
    if (encoder_buffer > total) {
        const keep = (encoder_buffer - total) * channels;
        for (0..keep) |i| st.delay_buffer[i] = st.delay_buffer[i + frame_size * channels];
        @memcpy(st.delay_buffer[keep..][0 .. total * channels], st.pcm_buf[0 .. total * channels]);
    } else {
        @memcpy(st.delay_buffer[0 .. encoder_buffer * channels], st.pcm_buf[(total - encoder_buffer) * channels ..][0 .. encoder_buffer * channels]);
    }
}

/// One CELT frame of `pcm` (`frame_size` samples a channel) coded into
/// `out` with its TOC, in at most `room` bytes: the bytes.
fn codeFrame(st: *OpusEncoder, pcm: [*]const f32, frame_size: u32, out: [*]u8, room: u32, equiv_rate: i32) u32 {
    const channels = st.channels;
    prepare(st, pcm, frame_size, fix.lshift(fix.lin2log(60), 8));
    // Narrower at low rates.
    var width: f32 = 1;
    if (equiv_rate < 16000) {
        width = 0;
    } else if (equiv_rate <= 32000) {
        const q14 = 16384 - @divTrunc(2048 * (32000 - equiv_rate), equiv_rate - 14000);
        width = @as(f32, @floatFromInt(q14)) / 16384.0;
    }
    if (channels == 2 and (st.stereo_width < 1 or width < 1)) {
        stereoFade(&st.pcm_buf, st.stereo_width, width, frame_size);
        st.stereo_width = width;
    }

    const c = &st.celt;
    c.end = switch (st.bandwidth) {
        .narrow => 13,
        .medium, .wide => 17,
        .superwide => 19,
        .full => 21,
    };
    c.stream_channels = st.stream_channels;
    c.vbr = st.vbr;
    c.constrained_vbr = st.constrained;
    c.bitrate = if (st.vbr) st.bitrate else celt.bitrate_max;
    out[0] = toc(st, frame_size);
    const bytes = c.encode(&st.pcm_buf, frame_size, out + 1, room - 1);
    st.range_final = c.rng;
    return bytes + 1;
}

/// A packet of `pcm` (`packet_size` samples a channel) coded as one SILK
/// frame into `out` with its TOC, in at most `max_bytes` bytes (exactly
/// that many in CBR): the bytes.
fn codeSilk(st: *OpusEncoder, pcm: [*]const f32, out: [*]u8, max_bytes: u32, bitrate: i32) u32 {
    const frame_size = st.packet_size;
    const channels = st.channels;
    prepare(st, pcm, frame_size, st.silk.channel[0].variable_hp_smth1_q15);
    // SILK takes the samples as they come, in 16 bits.
    const fresh = st.pcm_buf[st.delay * channels ..][0 .. frame_size * channels];
    for (fresh, 0..) |x, i| st.silk_pcm[i] = @intCast(flp.float2int(@min(32767.0, @max(-32768.0, x))));

    // The bytes the rate gives the packet, less the TOC's, as a rate -
    // at 50/3 packets a second for 60 ms, not 16, which would give 4 %
    // less.
    const wanted: i64 = @divTrunc(@as(i64, bitrate) * frame_size, 48000 * 8);
    const bytes_target: i64 = @min(@as(i64, max_bytes), wanted) - 1;
    const ctl: silk.Control = .{
        .channels_api = channels,
        .channels_internal = st.stream_channels,
        .fs_khz = st.silk_fs_khz,
        .payload_size_ms = 1000 * frame_size / 48000,
        .bit_rate = @intCast(@divTrunc(8 * bytes_target * 48000, frame_size)),
        .max_bits = @intCast((max_bytes - 1) * 8),
        .use_cbr = !st.vbr,
        .complexity = st.complexity,
        .to_mono = st.to_mono,
    };
    var enc = RangeEncoder.init(out + 1, max_bytes - 1);
    _ = silk.encode(&st.silk, &ctl, &st.silk_pcm, frame_size, &enc);
    out[0] = toc(st, frame_size);
    var bytes: u32 = undefined;
    if (enc.tell() > @as(i32, @intCast((max_bytes - 1) * 8))) {
        // Over the room: a frame that tells the decoder to conceal it.
        out[1] = 0;
        bytes = 1;
        st.range_final = 0;
    } else {
        bytes = @intCast((enc.tell() + 7) >> 3);
        enc.done();
        // A decoder reads zeros past the end: the last ones left out.
        while (bytes > 2 and out[bytes] == 0) bytes -= 1;
        st.range_final = enc.rng;
    }
    bytes += 1;
    if (!st.vbr) return padFrame(out, bytes, max_bytes);
    return bytes;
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

/// A packet's sound (`packet_size` samples a channel, interleaved, at
/// 16-bit scale) coded into `out`: its bytes.
pub fn codePacket(st: *OpusEncoder, pcm: [*]const f32, out: [*]u8, room: u32) u32 {
    const frame_size = st.packet_size / st.frames;
    const frame_rate: i32 = @intCast(48000 / st.packet_size);
    var bitrate = st.bitrate;
    var max_bytes: u32 = @min(room, frame_bytes_max);
    var cbr_bytes: u32 = 0;
    if (!st.vbr) {
        // Twelve times the rate of packets, a whole number for 60 ms too.
        const rate12: i32 = @intCast(12 * 48000 / st.packet_size);
        cbr_bytes = @intCast(@min(@divTrunc(@divTrunc(12 * bitrate, 8) + @divTrunc(rate12, 2), rate12), @as(i32, @intCast(room))));
        bitrate = @divTrunc(@as(i32, @intCast(cbr_bytes)) * rate12 * 8, 12);
        max_bytes = @max(1, cbr_bytes);
    }
    // One channel or two.
    var equiv_rate = equivRate(bitrate, st.channels, frame_rate, st.vbr, st.complexity, .unknown);
    if (st.channels == 2) {
        var threshold = stereo_music_threshold + ((st.voice_est * st.voice_est * (stereo_voice_threshold - stereo_music_threshold)) >> 14);
        if (st.stream_channels == 2) threshold -= 1000 else threshold += 1000;
        st.stream_channels = if (equiv_rate > threshold) 2 else 1;
    } else {
        st.stream_channels = 1;
    }
    if (st.first) st.mode = chooseMode(st, bitrate, frame_rate, max_bytes);
    if (st.mode == .silk) {
        // Two channels becoming one keep two for a packet more.
        if (st.stream_channels == 1 and st.prev_channels == 2 and !st.to_mono) {
            st.to_mono = true;
            st.stream_channels = 2;
        } else {
            st.to_mono = false;
        }
        st.first = false;
        const bytes = codeSilk(st, pcm, out, max_bytes, bitrate);
        st.prev_channels = st.stream_channels;
        return bytes;
    }
    equiv_rate = equivRate(bitrate, st.stream_channels, frame_rate, st.vbr, st.complexity, .celt);
    chooseBandwidth(st, equiv_rate);
    // CELT has no medium band.
    if (st.bandwidth == .medium) st.bandwidth = .wide;
    st.first = false;
    st.prev_channels = st.stream_channels;

    const saved_rate = st.bitrate;
    st.bitrate = bitrate;
    defer st.bitrate = saved_rate;
    if (st.frames == 1) return codeFrame(st, pcm, frame_size, out, max_bytes, equiv_rate);

    // Several 20 ms frames, then one packet of them.
    const header_max: u32 = if (st.frames == 2) 3 else 2 + (st.frames - 1) * 2;
    const total_room: u32 = if (st.vbr) room else @min(cbr_bytes, room);
    const sum_max = st.frames + total_room - header_max;
    var sizes: [3]u32 = undefined;
    var spent: u32 = 0;
    for (0..st.frames) |i| {
        const per_rate: u32 = @intCast(@divTrunc(3 * bitrate, @divTrunc(3 * 8 * 48000, @as(i32, @intCast(frame_size)))));
        var frame_room = @min(per_rate, sum_max / st.frames);
        frame_room = @min(sum_max - spent, frame_room);
        frame_room = @min(frame_room, frame_bytes_max);
        sizes[i] = codeFrame(st, pcm + i * frame_size * st.channels, frame_size, &st.frame_data[i], frame_room, equiv_rate) - 1;
        spent += sizes[i] + 1;
    }
    var data_bytes: u32 = 0;
    var same = true;
    for (0..st.frames) |i| {
        data_bytes += sizes[i];
        same = same and sizes[i] == sizes[0];
    }
    // Code 3 counts the frames in a byte of its own, and gives each
    // frame's size but the last's when they differ.
    var counted: u32 = 2 + data_bytes;
    if (!same) {
        for (0..st.frames - 1) |i| counted += @as(u32, if (sizes[i] >= 252) 2 else 1);
    }
    const two: u32 = if (same) 1 + data_bytes else 2 + data_bytes + @intFromBool(sizes[0] >= 252);
    const shortest = if (st.frames == 2) two else counted;
    // At a constant rate the packet is padded to its size, which only
    // code 3 can say.
    const pad = !st.vbr and shortest < total_room;
    const first = toc(st, frame_size);
    var at: u32 = 1;
    if (st.frames == 2 and !pad) {
        if (same) {
            out[0] = first | 1;
        } else {
            out[0] = first | 2;
            at += putSize(out + at, sizes[0]);
        }
    } else {
        const padding = if (pad) total_room - counted else 0;
        out[0] = first | 3;
        out[1] = @intCast(st.frames | (if (same) @as(u32, 0) else 0x80) | (if (padding > 0) @as(u32, 0x40) else 0));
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
            for (0..st.frames - 1) |i| at += putSize(out + at, sizes[i]);
        }
    }
    for (0..st.frames) |i| {
        @memcpy(out[at..][0..sizes[i]], st.frame_data[i][1..][0..sizes[i]]);
        at += sizes[i];
    }
    if (pad) {
        @memset(out[at..total_room], 0);
        return total_room;
    }
    return at;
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
    });
    const pre_skip: u32 = st.delay + 120;
    const bitrate = st.bitrate;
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
        .max_packet = frame_bytes_max * st.frames + 2 * st.frames,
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
    /// The widest band coded: SILK codes up to wideband, so at most
    /// `.wide` lets voice above 13 kbit/s be SILK.
    max_bandwidth: Bandwidth = .full,
};

/// `st` made ready for a stream, as `settings` ask.
pub fn setup(st: *OpusEncoder, settings: Settings) void {
    const channels = settings.channels;
    const packet_size = settings.packet_size;
    st.channels = channels;
    st.application = settings.application;
    st.packet_size = packet_size;
    st.frames = if (packet_size > frame_max) packet_size / frame_max else 1;
    st.vbr = settings.rate_control != ac.ACRATE_CBR;
    st.constrained = settings.rate_control == ac.ACRATE_CVBR;
    st.complexity = settings.complexity;
    st.voice_est = if (settings.application == ac.ACAPP_VOICE) 115 else 48;
    st.delay = if (settings.application == ac.ACAPP_LOWDELAY) 0 else delay_compensation;
    st.stream_channels = channels;
    st.prev_channels = 0;
    st.to_mono = false;
    st.bandwidth = .full;
    st.auto_bandwidth = .full;
    st.max_bandwidth = settings.max_bandwidth;
    st.mode = .celt;
    st.silk_fs_khz = 16;
    st.first = true;
    st.hp_mem = @splat(0);
    st.variable_hp_smth2_q15 = fix.lshift(fix.lin2log(60), 8);
    st.range_final = 0;
    st.stereo_width = 1;
    st.delay_buffer = @splat(0);
    st.packets = 0;
    st.celt.init(channels, settings.complexity);
    st.silk.init();

    // The rate: the module's choice is 60 bits a frame and a bit a sample
    // a channel; what is asked is held to 6 kbit/s at the least (more for
    // the shortest frames), and to what a packet holds.
    const frame_rate: i32 = @intCast(48000 / packet_size);
    var bitrate: i32 = @intCast(@min(settings.bitrate, 4_000_000));
    if (bitrate == 0) bitrate = @as(i32, @intCast(60 * 48000 / packet_size)) + 48000 * @as(i32, @intCast(channels));
    const most: i32 = @intCast(8 * (frame_bytes_max - 1) * 48000 * st.frames / packet_size);
    st.bitrate = @max(@max(6000, 32 * frame_rate), @min(bitrate, most));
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
