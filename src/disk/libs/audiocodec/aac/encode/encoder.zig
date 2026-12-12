// SPDX-License-Identifier: MIT
//! AAC-LC encoded: 16-bit samples in, a packet - a raw data block - out
//! for each 1024 frames, mono or stereo, at any of the thirteen rates the
//! band tables have, at an average bit rate. Sound at another rate is
//! coded at the nearest of them - the higher of two as near - which the
//! encoder says as its rate, and audiocodec.library converts the samples
//! to it on their way in.
//!
//! **The frames**: packet k codes samples 1024 (k - 1) to 1024 (k + 1),
//! and the decoder's frame k is the first half of that added to the second
//! half of packet k - 1. So the first packet's sound is the 1024 frames
//! before the first sample - the priming, which the container's track
//! says the decoder makes and does not play - and the last packet is the
//! one after the chunk the last sample is in: n samples take
//! ceil(n / 1024) + 1 packets. Each packet is coded once the chunk after
//! it is in, for the attacks there (`analysis.zig`), so the first chunk
//! makes no packet and the end makes two.
//!
//! **A frame** is windowed and transformed (`analysis.zig`), its bands'
//! energies and thresholds found (`psy.zig`), the bands coded - those of
//! a short window's group together, the bands above the bit rate's
//! bandwidth not at all - and, in stereo, each band sent as left and
//! right or as middle and side, whichever the thresholds say costs less:
//! M = (L + R) / 2 and S = (L - R) / 2, each allowed half the smaller of
//! the two thresholds, since both their noises reach each channel.
//!
//! **The bit rate** is held by the bit reservoir: a frame may take more
//! than its share where earlier ones took less. What a frame asks for is
//! what it takes to code at its thresholds, offset 0; a frame gets its
//! share times what it asks over what frames have lately asked on
//! average - so the noise stays at about the same offset from frame to
//! frame, and an attack, a stop or a tone's start gets the bits it needs
//! - and a quarter of what the reservoir holds over half its room, or
//! less by a quarter of what it lacks, which keeps it near the middle.
//! It never takes more than the reservoir holds over its share. The room
//! is what the decoder's buffer holds, 6144 bits a channel, less a
//! frame's share; it starts full, as a file's decoder has each packet
//! whole before it decodes it. Within its bits a frame is quantised at
//! the smallest offset over the bands' thresholds that fits
//! (`quantise.zig`), found by halving; bits a frame could not use, past
//! the reservoir's room, are written as fill, so the average is the rate
//! asked for. TNS, PNS, intensity stereo and pulses are not used.

const sdk = @import("sdk");
const exec = sdk.exec;
const ac = sdk.audiocodec;
const acodec = sdk.acodec;
const tables = @import("../tables.zig");
const ics = @import("../ics.zig");
const filterbank = @import("../filterbank.zig");
const setup = @import("../../vorbis/setup.zig");
const analysis = @import("analysis.zig");
const psy = @import("psy.zig");
const quantise = @import("quantise.zig");
const syntax = @import("syntax.zig");
const Writer = @import("writer.zig").Writer;

const ACodecEncoder = acodec.ACodecEncoder;

/// The frames a packet codes, and the priming before the first sample.
pub const frame_samples = 1024;

/// The bits a channel's frame may take at most: the decoder's buffer.
const most_channel_bits = 6144;

/// A channel's history and what is kept of it from frame to frame.
const Channel = struct {
    /// Three chunks: the frame's 2048 samples and the chunk after it.
    samples: [*]f32,
    attack: analysis.Attack = .{},
    /// Each band's threshold in the frame before (`psy.long`).
    previous: [psy.max_long]f32 = @splat(0),
    long_energy: [psy.max_long]f32 = @splat(0),
    long_threshold: [psy.max_long]f32 = @splat(0),
    short_energy: [8][psy.max_short]f32 = undefined,
    short_threshold: [8][psy.max_short]f32 = undefined,
};

pub const AacEncoder = struct {
    /// The tables and buffers.
    pool: ?*anyopaque = null,
    bank: filterbank.Bank = undefined,
    model: psy.Model = .{},
    channels: u8 = 0,
    rate_index: u8 = 0,
    /// The bands coded of a long window and of a short one: those below
    /// the bandwidth.
    long_bands: u8 = 0,
    short_bands: u8 = 0,
    /// The bits a frame takes on average; the reservoir and its room;
    /// what frames have lately asked for, on average.
    mean_bits: f64 = 0,
    reservoir: f64 = 0,
    reservoir_room: f64 = 0,
    demand: f64 = 0,
    /// The chunks taken in, and the chunks of silence after the end.
    chunks: u32 = 0,
    ends: u32 = 0,
    /// Whether the frame to code, the one after it and the one after that
    /// have short windows.
    short: [3]bool = @splat(false),
    /// The window sequence of the frame coded before.
    sequence: u8 = ics.ONLY_LONG,
    /// What the frame being coded is.
    info: ics.Info = .{},
    ms: [ics.max_bands]bool = @splat(false),
    channel: [2]Channel = undefined,
    source: [2]quantise.Source = undefined,
    coded: [2]quantise.Coded = undefined,
    /// The frames whose elements were written in other bits than were
    /// counted for them: for the tests.
    miscounted: u32 = 0,
};

/// An encoder for what `encoder` asks: AAC-LC, at one of the band tables'
/// rates, in one or two channels. The bit rate is held to what a frame
/// can take: 8000 bits a second a channel at the least, 6144 bits a
/// channel a frame at the most.
pub fn open(encoder: *ACodecEncoder) i32 {
    if (encoder.codec != ac.ACODEC_AAC) return ac.ACERR_UNSUPPORTED;
    if (encoder.channels == 0 or encoder.channels > 2) return ac.ACERR_UNSUPPORTED;
    const rate_index = nearestRate(encoder.rate);
    const rate = tables.sample_rates[rate_index];
    const channels: u8 = @intCast(encoder.channels);
    const sys = encoder.base.sys_base;

    const memory = sys.AllocVec(@sizeOf(AacEncoder), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return ac.ACERR_NOMEMORY;
    encoder.state = memory;
    const state: *AacEncoder = @ptrCast(@alignCast(memory));
    state.* = .{ .channels = channels, .rate_index = rate_index };
    const pool = sys.CreatePool(exec.MEMF_ANY | exec.MEMF_CLEAR, 32 * 1024, 8 * 1024) orelse return ac.ACERR_NOMEMORY;
    state.pool = pool;
    if (!filterbank.init(sys, pool, &state.bank)) return ac.ACERR_NOMEMORY;
    for (0..2) |ch| {
        state.channel[ch] = .{ .samples = setup.allocate(sys, pool, f32, 3 * frame_samples) orelse return ac.ACERR_NOMEMORY };
        state.source[ch] = .{
            .lines = setup.allocate(sys, pool, f32, frame_samples) orelse return ac.ACERR_NOMEMORY,
            .powered = setup.allocate(sys, pool, f32, frame_samples) orelse return ac.ACERR_NOMEMORY,
        };
        state.coded[ch] = .{ .quant = setup.allocate(sys, pool, i32, frame_samples) orelse return ac.ACERR_NOMEMORY };
    }
    psy.init(&state.model, rate_index, rate);

    // The bit rate: the module's choice, or what was asked within what a
    // frame can take.
    const most_rate: u64 = @as(u64, most_channel_bits) * rate / frame_samples * channels;
    var bitrate: u64 = if (encoder.bitrate != 0) encoder.bitrate else 64000 * @as(u64, channels);
    bitrate = @max(@as(u64, 8000) * channels, @min(bitrate, most_rate));
    state.mean_bits = @as(f64, @floatFromInt(bitrate)) * frame_samples / @as(f64, @floatFromInt(rate));
    state.reservoir_room = @max(0.0, @as(f64, @floatFromInt(@as(u32, most_channel_bits) * channels)) - state.mean_bits);
    state.reservoir = state.reservoir_room;
    bandwidth(state, @intCast(bitrate), rate);

    encoder.info = .{
        .codec = ac.ACODEC_AAC,
        .rate = rate,
        .channels = channels,
        .bitrate = @intCast(bitrate),
        .frame_size = frame_samples,
        .delay = frame_samples,
        .max_packet = most_channel_bits / 8 * @as(u32, channels),
        .config = &encoder.config,
        .config_size = syntax.audioSpecificConfig(&encoder.config, rate_index, channels),
    };
    return ac.ACERR_OK;
}

/// The band tables' rate nearest `rate`, the higher of two as near: the
/// one the sound is coded at, its index the AudioSpecificConfig's.
fn nearestRate(rate: u32) u8 {
    var nearest: u8 = 0;
    for (tables.sample_rates, 0..) |coded, index| {
        const apart = @abs(@as(i64, coded) - rate);
        if (apart < @abs(@as(i64, tables.sample_rates[nearest]) - rate)) nearest = @intCast(index);
    }
    return nearest;
}

/// The bands coded: those below a bandwidth that grows with the bits a
/// channel has - 3 kHz and 0.22 Hz a bit a second, up to 20 kHz - and
/// below half the rate.
fn bandwidth(state: *AacEncoder, bitrate: u32, rate: u32) void {
    const per_channel: f64 = @as(f64, @floatFromInt(bitrate)) / @as(f64, @floatFromInt(state.channels));
    const nyquist: f64 = @as(f64, @floatFromInt(rate)) / 2.0;
    const cutoff = @min(@min(3000.0 + 0.22 * per_channel, 20000.0), nyquist);
    const line = cutoff / nyquist * frame_samples;
    const model = &state.model;
    state.long_bands = 0;
    while (state.long_bands < model.long_bands and @as(f64, @floatFromInt(model.long_offsets[state.long_bands])) < line) state.long_bands += 1;
    state.short_bands = 0;
    while (state.short_bands < model.short_bands and @as(f64, @floatFromInt(model.short_offsets[state.short_bands])) * 8.0 < line) state.short_bands += 1;
}

/// What the encoder holds given back.
pub fn free(encoder: *ACodecEncoder, state: *AacEncoder) void {
    if (state.pool) |pool| encoder.base.sys_base.DeletePool(pool);
    state.pool = null;
}

/// A chunk of 1024 frames in - or, `samples` null, silence after the
/// end - and the packet it lets be coded into `out`: its bytes, 0 when
/// none is ready - the first chunk's, and after the end's second.
pub fn encode(_: *ACodecEncoder, state: *AacEncoder, samples: ?[*]const i16, out: [*]u8, room: u32) i32 {
    if (samples == null) {
        if (state.ends >= 2) return 0;
        state.ends += 1;
    }
    const channels: usize = state.channels;
    // Each frame's three chunks move on by one; the new one goes last.
    var found: analysis.Found = .{};
    for (0..channels) |ch| {
        const history = state.channel[ch].samples;
        for (0..2 * frame_samples) |n| history[n] = history[n + frame_samples];
        const chunk = history + 2 * frame_samples;
        if (samples) |given| {
            for (0..frame_samples) |n| chunk[n] = @floatFromInt(given[n * channels + ch]);
        } else {
            @memset(chunk[0..frame_samples], 0);
        }
        const here = analysis.attacks(&state.channel[ch].attack, chunk);
        found.early = found.early or here.early;
        found.late = found.late or here.late;
    }
    state.short = .{ state.short[1], state.short[2], false };
    if (found.early) state.short[1] = true;
    if (found.late) state.short[2] = true;
    state.chunks += 1;
    if (state.chunks < 2) return 0;
    return codeFrame(state, out, room);
}

/// The frame of the first two chunks held coded into `out`.
fn codeFrame(state: *AacEncoder, out: [*]u8, room: u32) i32 {
    const channels: usize = state.channels;
    const sequence = analysis.sequenceOf(state.short[0], state.short[1], state.sequence);
    const info = &state.info;
    const short = sequence == ics.EIGHT_SHORT;
    info.* = .{
        .sequence = sequence,
        .shape = 0,
        .max_sfb = if (short) state.short_bands else state.long_bands,
        .windows = if (short) 8 else 1,
        .offsets = if (short) state.model.short_offsets else state.model.long_offsets,
        .bands = if (short) state.model.short_bands else state.model.long_bands,
    };
    for (0..channels) |ch| {
        const channel = &state.channel[ch];
        const lines = state.source[ch].lines;
        analysis.transform(&state.bank, sequence, 0, 0, channel.samples, lines);
        if (short) {
            psy.short(&state.model, lines, &channel.short_energy, &channel.short_threshold);
        } else {
            psy.long(&state.model, lines, &channel.previous, state.sequence != ics.EIGHT_SHORT, &channel.long_energy, &channel.long_threshold);
        }
    }
    if (short) group(state) else {
        info.groups = 1;
        info.group_len = .{ 1, 0, 0, 0, 0, 0, 0, 0 };
    }
    for (0..channels) |ch| bandsOf(state, ch);
    var ms_present: u32 = 0;
    if (channels == 2) ms_present = stereo(state);
    for (0..channels) |ch| shapeOf(state, ch);

    // The bits this frame may take, by what it asks for against what
    // frames lately asked; and the offset that fits them.
    const most_bits: f64 = @floatFromInt(@as(u32, most_channel_bits) * state.channels);
    const mean = state.mean_bits;
    const asked: f64 = @floatFromInt(frameBits(state, 0, ms_present));
    state.demand = if (state.demand == 0) asked else 0.85 * state.demand + 0.15 * asked;
    const share = @max(0.5, @min(4.0, asked / @max(state.demand, 0.25 * mean)));
    var budget = mean * share + 0.25 * (state.reservoir - state.reservoir_room / 2.0);
    budget = @min(budget, @min(mean + state.reservoir, most_bits));
    budget = @max(budget, @min(0.5 * mean, mean + state.reservoir));
    const allowed: u32 = @intFromFloat(budget);
    var fits: i32 = 120;
    var over: i32 = -80;
    if (frameBits(state, over, ms_present) <= allowed) {
        fits = over;
    } else {
        while (fits - over > 1) {
            const middle = @divFloor(fits + over, 2);
            if (frameBits(state, middle, ms_present) <= allowed) fits = middle else over = middle;
        }
    }
    const used = frameBits(state, fits, ms_present);

    // Bits past the reservoir's room are filled in.
    var element_bits = used - 3;
    var whole: u32 = (used + 7) / 8 * 8;
    var fill: u32 = 0;
    const left = state.reservoir + state.mean_bits - @as(f64, @floatFromInt(whole));
    if (left > state.reservoir_room) {
        const extra: u32 = @intFromFloat(@ceil(left - state.reservoir_room));
        fill = (extra + 7) / 8;
        while (fill > 0 and element_bits + syntax.fillBits(fill) + 3 > @as(u32, @intFromFloat(most_bits))) fill -= 1;
        element_bits += syntax.fillBits(fill);
        whole = (element_bits + 3 + 7) / 8 * 8;
    }
    if (whole / 8 > room) return ac.ACERR_NOMEMORY;

    var w: Writer = .{ .bytes = out, .room = room };
    if (channels == 1) {
        syntax.writeSingle(&w, info, &state.coded[0]);
    } else {
        syntax.writePair(&w, info, ms_present, &state.ms, &state.coded[0], &state.coded[1]);
    }
    if (w.at != used - 3) state.miscounted += 1;
    syntax.writeFill(&w, fill);
    syntax.writeEnd(&w);
    if (w.overrun()) return ac.ACERR_NOMEMORY;
    // The packet is whole bytes: its last byte's padding is bits it took.
    const length = w.length();
    state.reservoir += state.mean_bits - @as(f64, @floatFromInt(length * 8));
    state.reservoir = @max(0.0, @min(state.reservoir, state.reservoir_room));
    state.sequence = sequence;
    return @intCast(length);
}

/// The bits of the frame coded at `offset`, with its end element.
fn frameBits(state: *AacEncoder, offset: i32, ms_present: u32) u32 {
    var channel_bits: u32 = 0;
    for (0..state.channels) |ch| channel_bits += quantise.code(&state.info, &state.source[ch], offset, &state.coded[ch]);
    const element = if (state.channels == 1)
        syntax.singleBits(&state.info, channel_bits)
    else
        syntax.pairBits(&state.info, ms_present, channel_bits);
    return element + 3;
}

/// The short windows put in groups: a window begins a group of its own
/// where it is more than four times as loud as the one before or less
/// than a quarter, both channels together.
fn group(state: *AacEncoder) void {
    var loudness: [8]f32 = @splat(1e7);
    for (0..state.channels) |ch| {
        const lines = state.source[ch].lines;
        for (0..8) |w| {
            var sum: f32 = 0;
            for (lines[w * 128 ..][0..128]) |line| sum += line * line;
            loudness[w] += sum;
        }
    }
    const info = &state.info;
    info.groups = 1;
    info.group_len = .{ 1, 0, 0, 0, 0, 0, 0, 0 };
    for (1..8) |w| {
        const ratio = loudness[w] / loudness[w - 1];
        if (ratio > 4.0 or ratio < 0.25) {
            info.group_len[info.groups] = 1;
            info.groups += 1;
        } else {
            info.group_len[info.groups - 1] += 1;
        }
    }
}

/// A channel's coding bands' energies and thresholds: a long window's
/// bands as the model gave them; a group's band the sum of its windows'
/// energies, and as much noise as each window may carry - its least - in
/// each.
fn bandsOf(state: *AacEncoder, ch: usize) void {
    const info = &state.info;
    const channel = &state.channel[ch];
    const source = &state.source[ch];
    const max_sfb: usize = info.max_sfb;
    if (!info.short()) {
        for (0..max_sfb) |band| {
            source.energy[band] = channel.long_energy[band];
            source.threshold[band] = channel.long_threshold[band];
            source.quiet[band] = state.model.long_quiet[band];
        }
        return;
    }
    var window: usize = 0;
    for (0..info.groups) |g| {
        const len: usize = info.group_len[g];
        for (0..max_sfb) |band| {
            var energy: f32 = 0;
            var least: f32 = 3.0e38;
            for (window..window + len) |w| {
                energy += channel.short_energy[w][band];
                least = @min(least, channel.short_threshold[w][band]);
            }
            source.energy[g * max_sfb + band] = energy;
            source.threshold[g * max_sfb + band] = least * @as(f32, @floatFromInt(len));
            source.quiet[g * max_sfb + band] = state.model.short_quiet[band] * @as(f32, @floatFromInt(len));
        }
        window += len;
    }
}

/// Each band of the pair sent as left and right or as middle and side,
/// whichever costs less by the thresholds: each side's log2 of its energy
/// over its threshold, summed. Both noises of middle and side reach each
/// channel, so each may carry half the smaller threshold, and half the
/// threshold in quiet. Answers ms_mask_present.
fn stereo(state: *AacEncoder) u32 {
    const info = &state.info;
    const left = &state.source[0];
    const right = &state.source[1];
    const max_sfb: usize = info.max_sfb;
    var used: u32 = 0;
    var window: usize = 0;
    for (0..info.groups) |g| {
        const len: usize = info.group_len[g];
        for (0..max_sfb) |band| {
            const index = g * max_sfb + band;
            const start = info.offsets[band];
            const end = info.offsets[band + 1];
            var middle: f32 = 0;
            var side: f32 = 0;
            for (window..window + len) |w| {
                for (start..end) |k| {
                    const l = left.lines[w * 128 + k];
                    const r = right.lines[w * 128 + k];
                    middle += (l + r) * (l + r) * 0.25;
                    side += (l - r) * (l - r) * 0.25;
                }
            }
            const shared = @min(left.threshold[index], right.threshold[index]) * 0.5;
            const apart = cost(left.energy[index], left.threshold[index]) + cost(right.energy[index], right.threshold[index]);
            const together = cost(middle, shared) + cost(side, shared);
            state.ms[index] = together < apart;
            if (!state.ms[index]) continue;
            used += 1;
            for (window..window + len) |w| {
                for (start..end) |k| {
                    const l = left.lines[w * 128 + k];
                    const r = right.lines[w * 128 + k];
                    left.lines[w * 128 + k] = (l + r) * 0.5;
                    right.lines[w * 128 + k] = (l - r) * 0.5;
                }
            }
            left.energy[index] = middle;
            right.energy[index] = side;
            left.threshold[index] = shared;
            right.threshold[index] = shared;
            left.quiet[index] *= 0.5;
            right.quiet[index] *= 0.5;
        }
        window += len;
    }
    const count = @as(u32, info.groups) * @as(u32, @intCast(max_sfb));
    if (used == 0) return 0;
    if (used == count) return 2;
    return 1;
}

/// The bits a band of `energy` takes over its threshold, roughly: log2 of
/// one over the other, 0 below it.
fn cost(energy: f32, threshold: f32) f32 {
    if (energy <= threshold or threshold <= 0) return 0;
    return @log2(energy / threshold);
}

/// A channel's lines raised to 3/4, and each coding band's sum of
/// sqrt|x| and largest |x|^(3/4).
fn shapeOf(state: *AacEncoder, ch: usize) void {
    const info = &state.info;
    const source = &state.source[ch];
    for (0..frame_samples) |k| {
        const magnitude = @abs(source.lines[k]);
        source.powered[k] = @sqrt(magnitude * @sqrt(magnitude));
    }
    const max_sfb: usize = info.max_sfb;
    var window: usize = 0;
    for (0..info.groups) |g| {
        const len: usize = info.group_len[g];
        for (0..max_sfb) |band| {
            var form: f32 = 0;
            var peak: f32 = 0;
            for (window..window + len) |w| {
                for (info.offsets[band]..info.offsets[band + 1]) |k| {
                    const magnitude = @abs(source.lines[w * 128 + k]);
                    form += @sqrt(magnitude);
                    peak = @max(peak, source.powered[w * 128 + k]);
                }
            }
            source.form[g * max_sfb + band] = form;
            source.peak[g * max_sfb + band] = peak;
        }
        window += len;
    }
}
