// SPDX-License-Identifier: MIT
//! The Opus encoder's host tests. Its range coder and transform, which
//! the decoder shares, are tested in their own files.
//!
//! **The packets**: signals made here (encode.zig's, and the speech and
//! music of the analysis's tests) coded by the encoder's Opus layer and
//! each packet read by the library's own decoder - at every duration a
//! packet may have, one and two channels, each rate control and every
//! complexity. The decoder's range coder ends each packet in the state
//! the encoder's ended in, so every symbol was read as it was written,
//! the redundant CELT frames too; each TOC says SILK, hybrid or CELT, the
//! duration, the band, the channels the stream has and how many frames;
//! a packet at a constant rate has the bytes the rate gives it, one at a
//! variable rate comes to it on average; the decoder makes a packet's
//! samples of each, and the sound comes back at its SNR once the
//! pre-skip is left out. The rate chooses the mode, band and channels:
//! SILK at narrowband and wideband, hybrid at fullband, two channels kept
//! from 24 kbit/s, CELT above, and CELT for voice in packets of 5 ms and
//! for the least delay; silence is decoded as silence.
//!
//! **Tones**: a sine of 100 Hz to 15 kHz, alone and in two channels,
//! taken for a pure tone, its frequency found to within a
//! ten-thousandth; noise not. The sweep at 48 kbit/s in CBR, from
//! complexity 0 up, back at 26 dB or more.
//!
//! **SILK and hybrid**: a vowel coded as voice at each internal rate (8,
//! 12 and 16 kHz), in packets of 10, 20, 40 and 60 ms, VBR and CBR, one
//! channel and two - mid and side, or mixed into one at the lowest rates
//! - read back as above; the side information and excitation of frames
//! of random indices written and read back as they were. Speech in
//! hybrid packets at superwideband and fullband, frames of 10 and 20 ms
//! (configurations 12 to 15), at the rate; the vowel at its SNR in them.
//!
//! **Changes**: speech, music and speech again at complexity 10, where
//! the encoder hears the music and codes it in CELT, the speech in SILK
//! or hybrid - every change with its redundant frame, and around each the
//! coding's error at most 6 dB above that before or after it (no click).
//! SILK's band let up from narrowband to wideband and back while it
//! codes: its rate steps through mediumband, each configuration seen,
//! and on a held vowel no click at a step.
//!
//! **The library**: what an Opus encoder says of itself - its dOps, the
//! pre-skip, a packet's frames - and what it refuses; ACA_Bandwidth
//! holding each packet's band at or below the one asked for; then signals
//! coded through audiocodec.library into a Matroska file and an MP4 by
//! media.library and decoded again through the same file: every frame
//! back, aligned, at their SNR; and a sound at 44.1 kHz, which the
//! library converts to 48 kHz on its way in: as many frames as that
//! makes, in step with what the resampler makes of it alone. Opus coded
//! into an Ogg Opus file and a WebM by media.library and read by the
//! library's own Ogg reader: the length its pages' granule positions say
//! exact - the pre-skip left out, the last packet's padding trimmed - its
//! title, and every frame back in step, from the start and after a seek.

const std = @import("std");
const sdk = @import("sdk");
const ac = sdk.audiocodec;
const media = sdk.media;
const utility = sdk.utility;
const suite = @import("audiocodec.zig");
const encode_tests = @import("encode.zig");
const analysis_tests = @import("opus_analysis.zig");
const encoder = @import("../opus/encode/encoder.zig");
const celt_analysis = @import("../opus/encode/analysis.zig");
const decoder = @import("../opus/decoder.zig");
const silk_frame = @import("../opus/silk_frame.zig");
const range = @import("../opus/range.zig");

const testing = std.testing;
const allocator = testing.allocator;

// --- the packets ------------------------------------------------------------------

/// What a run of packets came to.
const Run = struct {
    packets: u32 = 0,
    bytes: u64 = 0,
    /// Of the sound against what went in, in dB.
    snr: f64 = 0,
    /// The last packet's bandwidth, by its TOC, and its channels.
    bandwidth: encoder.Bandwidth = .narrow,
    stereo: bool = false,
    /// The packets whose (last) frame was coded in short blocks.
    transients: u32 = 0,
    /// The packets of each mode - SILK, hybrid, CELT - and the TOC
    /// configurations they had, a bit each.
    modes: [3]u32 = @splat(0),
    configs: u32 = 0,
    /// Every packet SILK.
    silk: bool = true,
    /// The packets whose mode or bandwidth is not the one before's, and
    /// the most the coding's error rose around one, in dB: its power over
    /// 15 ms from 5 ms before the change over that of the 40 ms before or
    /// after it, whichever is more (a click a rise of many dB).
    changes: u32 = 0,
    rise: f64 = -std.math.inf(f64),
};

/// A limit changed before a packet is coded.
const Change = struct { packet: u32, max_bandwidth: encoder.Bandwidth };

/// The bytes a packet has at a constant rate.
fn cbrBytes(bitrate: i32, packet_size: u32) u32 {
    const rate12: i32 = @intCast(12 * 48000 / packet_size);
    return @intCast(@divTrunc(@divTrunc(12 * bitrate, 8) + @divTrunc(rate12, 2), rate12));
}

/// The TOC's duration of a frame of `frame_size` samples: 0 for 2.5 ms
/// to 3 for 20.
fn period(frame_size: u32) u8 {
    var count: u8 = 0;
    var size = frame_size;
    while (size > 120) : (size >>= 1) count += 1;
    return count;
}

/// A TOC's mode: 0 SILK, 1 hybrid, 2 CELT.
fn modeOf(toc: u8) u8 {
    const config = toc >> 3;
    return if (config < 12) 0 else if (config < 16) 1 else 2;
}

/// A TOC's bandwidth.
fn bandwidthOf(toc: u8) encoder.Bandwidth {
    const config = toc >> 3;
    if (config < 12) return @enumFromInt(config >> 2);
    if (config < 16) return @enumFromInt(3 + (config >> 1 & 1));
    const band = (config - 16) >> 2;
    return @enumFromInt(if (band == 0) 0 else band + 1);
}

/// `samples` (`settings.channels` interleaved) coded by an encoder set up
/// as `settings`, and each packet decoded: checked as the file's header
/// says.
fn roundTrip(samples: []const i16, settings: encoder.Settings) !Run {
    return roundTripWith(samples, settings, &.{});
}

/// The same, the encoder's band limited anew before the packets
/// `changes` name.
fn roundTripWith(samples: []const i16, settings: encoder.Settings, changes: []const Change) !Run {
    const st = try allocator.create(encoder.OpusEncoder);
    defer allocator.destroy(st);
    encoder.setup(st, settings);
    const dec = try allocator.create(decoder.Decoder);
    defer allocator.destroy(dec);
    dec.init(settings.channels);

    const channels = settings.channels;
    const packet_size = settings.packet_size;
    const frames = samples.len / channels;
    const pre_skip = st.delay + 120;
    const packets_wanted = (frames + pre_skip + packet_size - 1) / packet_size;
    const decoded = try allocator.alloc(i16, packets_wanted * packet_size * channels);
    defer allocator.free(decoded);
    const kinds = try allocator.alloc(u8, packets_wanted);
    defer allocator.free(kinds);
    const pcm = try allocator.alloc(f32, packet_size * channels);
    defer allocator.free(pcm);
    const out = try allocator.alloc(u8, 3 * 1276 + 8);
    defer allocator.free(out);
    const sound = try allocator.alloc(f32, decoder.max_frame_size * channels);
    defer allocator.free(sound);

    var run: Run = .{};
    var at: usize = 0;
    while (run.packets < packets_wanted) : (run.packets += 1) {
        for (changes) |change| {
            if (change.packet == run.packets) st.max_bandwidth = change.max_bandwidth;
        }
        for (0..packet_size * channels) |i| {
            pcm[i] = if (at + i < samples.len) @floatFromInt(samples[at + i]) else 0;
        }
        at += packet_size * channels;
        const bytes = encoder.codePacket(st, pcm.ptr, out.ptr, @intCast(out.len));
        try testing.expect(bytes >= 2);
        const toc = out[0];
        const config = toc >> 3;
        const mode = modeOf(toc);
        // CELT and hybrid code 40 and 60 ms in frames of 20; SILK a
        // packet in one frame of 10 to 60 ms.
        const frame_size = if (mode != 0 and packet_size > 960) 960 else packet_size;
        switch (mode) {
            0 => try testing.expectEqual(period(frame_size) - 2, config & 3),
            1 => try testing.expectEqual(period(frame_size) - 2, config & 1),
            else => try testing.expectEqual(period(frame_size), config & 3),
        }
        // One frame a packet, padded to its size in CBR, which code 3
        // says; frames gathered into one, code 1, 2 or 3.
        if (frame_size < packet_size) {
            try testing.expect(toc & 3 != 0);
        } else if (settings.rate_control == ac.ACRATE_CBR) {
            try testing.expect(toc & 3 == 0 or toc & 3 == 3);
        } else {
            try testing.expectEqual(@as(u8, 0), toc & 3);
        }
        try testing.expectEqual(st.stream_channels == 2, toc & 4 != 0);
        if (settings.rate_control == ac.ACRATE_CBR) try testing.expectEqual(cbrBytes(st.bitrate, packet_size), bytes);

        const got = try dec.decode(out[0..bytes], sound, decoder.max_frame_size, false, false);
        try testing.expectEqual(packet_size, got.samples);
        try testing.expectEqual(bytes, got.packet_len);
        try testing.expectEqual(st.range_final, dec.range_final);
        run.silk = run.silk and mode == 0;
        run.modes[mode] += 1;
        run.configs |= @as(u32, 1) << @intCast(config);
        const bandwidth = bandwidthOf(toc);
        kinds[run.packets] = mode << 4 | @as(u8, @intCast(@intFromEnum(bandwidth)));
        for (0..packet_size * channels) |i| decoded[run.packets * packet_size * channels + i] = decoder.toInt16(sound[i]);
        run.bytes += bytes;
        if (st.celt.consec_transient > 0) run.transients += 1;
        run.bandwidth = bandwidth;
        run.stereo = toc & 4 != 0;
    }
    const sound_back = decoded[pre_skip * channels ..];
    if (run.modes[0] + run.modes[1] == 0) {
        run.snr = encode_tests.snr(samples, sound_back[0..samples.len]);
        return run;
    }
    // SILK's resamplers bring its sound out a frame or two early: the
    // shift within 8 frames that matches best.
    const margin = 8;
    const length = (frames - 2 * margin) * channels;
    var best: f64 = -std.math.inf(f64);
    var shift: usize = 0;
    for (0..2 * margin + 1) |candidate| {
        const value = encode_tests.snr(samples[margin * channels ..][0..length], sound_back[candidate * channels ..][0..length]);
        if (value > best) {
            best = value;
            shift = candidate;
        }
    }
    run.snr = best;
    // Around each change of mode or band.
    for (1..run.packets) |k| {
        if (kinds[k] == kinds[k - 1]) continue;
        run.changes += 1;
        const edge = @as(i64, @intCast(k * packet_size)) - @as(i64, @intCast(pre_skip));
        if (edge < 2160 + margin or edge + 2400 + margin > frames) continue;
        const from: usize = @intCast(edge);
        const around = errorPower(samples, sound_back, channels, from - 240, from + 480, shift);
        const before = errorPower(samples, sound_back, channels, from - 2160, from - 240, shift);
        const after = errorPower(samples, sound_back, channels, from + 480, from + 2400, shift);
        run.rise = @max(run.rise, 10.0 * @log10(around / @max(before, after)));
    }
    return run;
}

/// The mean square of the difference between the frames `from` to `to`
/// of `original` and `decoded` shifted by `shift` - 8 frames, a step of
/// 16 bits at the least.
fn errorPower(original: []const i16, decoded: []const i16, channels: usize, from: usize, to: usize, shift: usize) f64 {
    var sum: f64 = 0;
    for (original[from * channels .. to * channels], decoded[(from + shift - 8) * channels .. (to + shift - 8) * channels]) |want, got| {
        const difference = @as(f64, @floatFromInt(want)) - @as(f64, @floatFromInt(got));
        sum += difference * difference;
    }
    return @max(1.0, sum / @as(f64, @floatFromInt((to - from) * channels)));
}

/// The bits a second `run` came to over `frames` of sound.
fn bitsSecond(run: Run, frames: usize) f64 {
    return @as(f64, @floatFromInt(run.bytes * 8)) * 48000.0 / @as(f64, @floatFromInt(frames));
}

test "packets of every duration, rate control and complexity read back: the coders end alike, at the rate, at their SNR" {
    const durations = [_]u32{ 120, 240, 480, 960, 1920, 2880 };
    const controls = [_]u32{ ac.ACRATE_VBR, ac.ACRATE_CVBR, ac.ACRATE_CBR };
    const frames = 48000;
    var case: u32 = 0;
    for ([_]u32{ 1, 2 }) |channels| {
        const signal: encode_tests.Signal = if (channels == 2) .stereo else .sweep;
        const samples = try encode_tests.make(signal, 48000, channels, frames);
        defer allocator.free(samples);
        for (durations) |packet_size| {
            for (controls) |control| {
                // Every complexity in turn, each gate of the encoder's.
                const complexity = case % 11;
                case += 1;
                const bitrate: u32 = 64000 * channels;
                const run = try roundTrip(samples, .{ .channels = channels, .packet_size = packet_size, .bitrate = bitrate, .rate_control = control, .complexity = complexity, .application = ac.ACAPP_AUDIO });
                try testing.expectEqual(encoder.Bandwidth.full, run.bandwidth);
                try testing.expectEqual(channels == 2, run.stereo);
                // The rate on average: VBR follows the sound, within a
                // quarter over a second - the sweep's highs in packets of
                // 5 ms take a fifth more.
                const off = bitsSecond(run, frames) / @as(f64, @floatFromInt(bitrate)) - 1.0;
                if (control == ac.ACRATE_CBR) {
                    try testing.expect(@abs(off) < 0.1);
                } else {
                    try testing.expect(@abs(off) < 0.25);
                }
                // A packet of 2.5 ms holds too little of a sweep's lowest
                // band; the rest come back far above it.
                const least: f64 = if (channels == 2) 12 else if (packet_size == 120) 6 else 20;
                try testing.expect(run.snr >= least);
            }
        }
    }
}

test "the signals at 20 ms: each back at its SNR, silence as silence, attacks in short blocks" {
    const Case = struct { signal: encode_tests.Signal, channels: u32, bitrate: u32, least: f64 };
    const cases = [_]Case{
        .{ .signal = .sine, .channels = 1, .bitrate = 64000, .least = 38 },
        .{ .signal = .sweep, .channels = 1, .bitrate = 64000, .least = 25 },
        .{ .signal = .noise, .channels = 1, .bitrate = 64000, .least = 3 },
        .{ .signal = .clicks, .channels = 1, .bitrate = 64000, .least = 21 },
        .{ .signal = .silence, .channels = 2, .bitrate = 96000, .least = 0 },
        .{ .signal = .stereo, .channels = 2, .bitrate = 128000, .least = 14 },
        .{ .signal = .clicks, .channels = 2, .bitrate = 128000, .least = 30 },
    };
    for (cases) |case| {
        const samples = try encode_tests.make(case.signal, 48000, case.channels, 48000);
        defer allocator.free(samples);
        const run = try roundTrip(samples, .{ .channels = case.channels, .packet_size = 960, .bitrate = case.bitrate, .rate_control = ac.ACRATE_VBR, .complexity = 9, .application = ac.ACAPP_AUDIO });
        if (case.signal == .silence) {
            // Two bytes a frame and the TOC.
            try testing.expectEqual(@as(u64, 3) * run.packets, run.bytes);
            try testing.expectEqual(@as(f64, 200), run.snr);
        } else {
            try testing.expect(run.snr >= case.least);
        }
        // A click every 0.1 s: each in a frame of short blocks.
        if (case.signal == .clicks) try testing.expect(run.transients >= 9);
    }
}

test "a sine from 100 Hz to 15 kHz is a pure tone at its frequency, noise is none" {
    // A 20 ms frame and the overlap before it.
    const len = 960 + 120;
    var x: [len]f32 = undefined;
    var scratch: [len]f32 = undefined;
    for ([_]f64{ 100, 440, 1000, 5000, 15000 }) |hertz| {
        const step = 2.0 * std.math.pi * hertz / 48000.0;
        for (0..len) |i| x[i] = @floatCast(8000.0 * @sin(step * @as(f64, @floatFromInt(i)) + 0.4));
        const tone = celt_analysis.toneDetect(&x, 1, len, &scratch);
        try testing.expect(tone.toneishness > 0.99);
        try testing.expect(@abs(tone.freq - step) < 1e-4 * step);
    }
    // The same tone a little later on the right: the two together.
    var pair: [2 * len]f32 = undefined;
    const step = 2.0 * std.math.pi * 2000.0 / 48000.0;
    for (0..len) |i| {
        const at: f64 = @floatFromInt(i);
        pair[i] = @floatCast(8000.0 * @sin(step * at));
        pair[len + i] = @floatCast(5000.0 * @sin(step * at - 0.3));
    }
    const both = celt_analysis.toneDetect(&pair, 2, len, &scratch);
    try testing.expect(both.toneishness > 0.99);
    try testing.expect(@abs(both.freq - step) < 1e-4 * step);
    var seed: u32 = 0x5EED;
    for (0..len) |i| {
        seed = seed *% 1664525 +% 1013904223;
        x[i] = @floatFromInt(@as(i32, @bitCast(seed)) >> 18);
    }
    try testing.expect(celt_analysis.toneDetect(&x, 1, len, &scratch).toneishness < 0.98);
}

test "a pure tone at 48 kbit/s in CBR: the sweep back at 26 dB from complexity 0 up" {
    const samples = try encode_tests.make(.sweep, 48000, 1, 48000);
    defer allocator.free(samples);
    for ([_]u32{ 0, 3, 5 }) |complexity| {
        const run = try roundTrip(samples, .{ .channels = 1, .packet_size = 960, .bitrate = 48000, .rate_control = ac.ACRATE_CBR, .complexity = complexity, .application = ac.ACAPP_AUDIO });
        try testing.expectEqual(run.packets, run.modes[2]);
        try testing.expect(run.snr >= 26);
    }
}

test "the mode, band and channels by the rate: SILK, hybrid and CELT; voice in short packets and the least delay" {
    const samples = try encode_tests.make(.stereo, 48000, 2, 24000);
    defer allocator.free(samples);
    // The bit rate, and the mode, band and channels of every packet at
    // it, for music and for voice: SILK at narrowband up to some
    // 9 kbit/s, then wideband; hybrid - SILK's wideband, CELT's highs -
    // at fullband from 16, two channels kept from 24; CELT above it.
    const Case = struct { bitrate: u32, mode: u8, bandwidth: encoder.Bandwidth, stereo: bool };
    const cases = [_]Case{
        .{ .bitrate = 8000, .mode = 0, .bandwidth = .narrow, .stereo = false },
        .{ .bitrate = 10000, .mode = 0, .bandwidth = .wide, .stereo = false },
        .{ .bitrate = 12000, .mode = 0, .bandwidth = .wide, .stereo = false },
        .{ .bitrate = 16000, .mode = 1, .bandwidth = .full, .stereo = false },
        .{ .bitrate = 17000, .mode = 1, .bandwidth = .full, .stereo = false },
        .{ .bitrate = 24000, .mode = 1, .bandwidth = .full, .stereo = true },
        .{ .bitrate = 32000, .mode = 1, .bandwidth = .full, .stereo = true },
        .{ .bitrate = 64000, .mode = 2, .bandwidth = .full, .stereo = true },
    };
    for ([_]u32{ ac.ACAPP_AUDIO, ac.ACAPP_VOICE }) |application| {
        for (cases) |case| {
            const run = try roundTrip(samples, .{ .channels = 2, .packet_size = 960, .bitrate = case.bitrate, .rate_control = ac.ACRATE_VBR, .complexity = 9, .application = application });
            try testing.expectEqual(run.packets, run.modes[case.mode]);
            try testing.expectEqual(case.bandwidth, run.bandwidth);
            try testing.expectEqual(case.stereo, run.stereo);
        }
    }
    // Voice in packets of 5 ms is CELT whatever the rate.
    const short = try roundTrip(samples, .{ .channels = 2, .packet_size = 240, .bitrate = 8000, .rate_control = ac.ACRATE_VBR, .complexity = 9, .application = ac.ACAPP_VOICE });
    try testing.expectEqual(short.packets, short.modes[2]);
    // The least delay is CELT alone, at 120 samples' pre-skip.
    const quick = try roundTrip(samples, .{ .channels = 2, .packet_size = 480, .bitrate = 96000, .rate_control = ac.ACRATE_VBR, .complexity = 9, .application = ac.ACAPP_LOWDELAY });
    try testing.expectEqual(quick.packets, quick.modes[2]);
    try testing.expect(quick.snr >= 12);
    const slow = try roundTrip(samples, .{ .channels = 2, .packet_size = 480, .bitrate = 8000, .rate_control = ac.ACRATE_VBR, .complexity = 9, .application = ac.ACAPP_LOWDELAY });
    try testing.expectEqual(slow.packets, slow.modes[2]);
}

test "voice as SILK: every internal rate, duration and rate control, one channel and two, read back at the rate and its SNR" {
    const frames = 48000;
    const Case = struct { bitrate: u32, max_bandwidth: encoder.Bandwidth, bandwidth: encoder.Bandwidth };
    // Narrowband (8 kHz) by the rate; mediumband (12) and wideband (16)
    // where the band is held to them, at rates that are wideband or more
    // at every duration and rate control - and that stay below CELT's for
    // two channels at the highest complexity, which counts a rate as
    // worth more.
    const cases = [_]Case{
        .{ .bitrate = 8000, .max_bandwidth = .full, .bandwidth = .narrow },
        .{ .bitrate = 20000, .max_bandwidth = .medium, .bandwidth = .medium },
        .{ .bitrate = 20000, .max_bandwidth = .wide, .bandwidth = .wide },
        .{ .bitrate = 28000, .max_bandwidth = .wide, .bandwidth = .wide },
    };
    const durations = [_]u32{ 480, 960, 1920, 2880 };
    const controls = [_]u32{ ac.ACRATE_VBR, ac.ACRATE_CBR };
    var complexity: u32 = 0;
    for ([_]u32{ 1, 2 }) |channels| {
        const samples = try encode_tests.make(.vowel, 48000, channels, frames);
        defer allocator.free(samples);
        for (cases) |case| {
            for (durations) |packet_size| {
                for (controls) |control| {
                    // Each complexity up to 6 in turn: from 7 the
                    // encoder listens to the sound first and hears this
                    // vowel - one pitch, unchanging - as music, which it
                    // gives CELT (the hybrid tests below take those).
                    // Narrowband at 8 kbit/s whatever the channels, the
                    // others' rate a channel.
                    complexity = (complexity + 1) % 7;
                    const rate = if (case.bandwidth == .narrow) case.bitrate else case.bitrate * channels;
                    const run = try roundTrip(samples, .{ .channels = channels, .packet_size = packet_size, .bitrate = rate, .rate_control = control, .complexity = complexity, .application = ac.ACAPP_VOICE, .max_bandwidth = case.max_bandwidth });
                    // 10 ms at a constant 8 kbit/s is too few bytes for SILK.
                    if (case.bitrate == 8000 and packet_size == 480 and control == ac.ACRATE_CBR) {
                        try testing.expect(!run.silk);
                        continue;
                    }
                    try testing.expect(run.silk);
                    try testing.expectEqual(case.bandwidth, run.bandwidth);
                    // Two channels stay two from 24 kbit/s.
                    try testing.expectEqual(channels == 2 and rate >= 24000, run.stereo);
                    const off = bitsSecond(run, frames) / @as(f64, @floatFromInt(rate)) - 1.0;
                    if (control == ac.ACRATE_CBR) {
                        try testing.expect(@abs(off) < 0.1);
                    } else {
                        try testing.expect(off < 0.25 and off > -0.6);
                    }
                    // Two channels mixed into one come back as their
                    // middle, each side that far from what it was.
                    const least: f64 = if (channels == 2 and !run.stereo) 1.5 else 3;
                    try testing.expect(run.snr >= least);
                }
            }
        }
    }
}

test "hybrid packets: SILK's wideband and CELT's highs in one range coder, at superwideband and fullband, 10 and 20 ms frames, read back" {
    const speech = try analysis_tests.speech(96000);
    defer allocator.free(speech);
    const frames = speech.len;
    var configs: u32 = 0;
    const durations = [_]u32{ 480, 960, 1920, 2880 };
    const controls = [_]u32{ ac.ACRATE_VBR, ac.ACRATE_CBR };
    for ([_]encoder.Bandwidth{ .superwide, .full }) |limit| {
        for (durations) |packet_size| {
            for (controls) |control| {
                const run = try roundTrip(speech, .{ .channels = 1, .packet_size = packet_size, .bitrate = 24000, .rate_control = control, .complexity = 5, .application = ac.ACAPP_VOICE, .max_bandwidth = limit });
                try testing.expectEqual(run.packets, run.modes[1]);
                try testing.expectEqual(limit, run.bandwidth);
                configs |= run.configs;
                // VBR spends less on the pauses.
                const off = bitsSecond(run, frames) / 24000.0 - 1.0;
                if (control == ac.ACRATE_CBR) {
                    try testing.expect(@abs(off) < 0.1);
                } else {
                    try testing.expect(off < 0.1 and off > -0.4);
                }
            }
        }
    }
    // Configurations 12 to 15: superwideband and fullband, frames of 10
    // and 20 ms.
    try testing.expectEqual(@as(u32, 0xF000), configs & 0xFFFF_F000);
    // The vowel, which keeps its waveform, back at its SNR in both bands'
    // shares, one channel and two.
    for ([_]u32{ 1, 2 }) |channels| {
        const vowel = try encode_tests.make(.vowel, 48000, channels, 48000);
        defer allocator.free(vowel);
        const run = try roundTrip(vowel, .{ .channels = channels, .packet_size = 960, .bitrate = 24000 * channels, .rate_control = ac.ACRATE_VBR, .complexity = 5, .application = ac.ACAPP_VOICE });
        try testing.expectEqual(run.packets, run.modes[1]);
        try testing.expectEqual(encoder.Bandwidth.full, run.bandwidth);
        try testing.expect(run.snr >= 6);
    }
}

test "speech, music and speech again: SILK and hybrid to CELT and back, a redundant frame at each change, and no click" {
    const speech = try analysis_tests.speech(96000);
    defer allocator.free(speech);
    const music = try analysis_tests.chords(96000);
    defer allocator.free(music);
    const mixed = try allocator.alloc(i16, 3 * 96000);
    defer allocator.free(mixed);
    @memcpy(mixed[0..96000], speech);
    @memcpy(mixed[96000..192000], music);
    @memcpy(mixed[192000..], speech);
    // The encoder hears music from complexity 7, and codes it in CELT,
    // the speech in SILK or hybrid.
    const Case = struct { packet_size: u32, bitrate: u32, application: u32 };
    const cases = [_]Case{
        .{ .packet_size = 480, .bitrate = 24000, .application = ac.ACAPP_AUDIO },
        .{ .packet_size = 480, .bitrate = 32000, .application = ac.ACAPP_VOICE },
        .{ .packet_size = 960, .bitrate = 16000, .application = ac.ACAPP_AUDIO },
        .{ .packet_size = 960, .bitrate = 24000, .application = ac.ACAPP_VOICE },
        .{ .packet_size = 2880, .bitrate = 16000, .application = ac.ACAPP_AUDIO },
        .{ .packet_size = 2880, .bitrate = 48000, .application = ac.ACAPP_AUDIO },
    };
    for (cases) |case| {
        const run = try roundTrip(mixed, .{ .channels = 1, .packet_size = case.packet_size, .bitrate = case.bitrate, .rate_control = ac.ACRATE_VBR, .complexity = 10, .application = case.application });
        try testing.expect(run.modes[0] + run.modes[1] > 0);
        try testing.expect(run.modes[2] > 0);
        try testing.expect(run.changes >= 2);
        try testing.expect(run.snr >= 5);
        // No click: the error around a change at most 6 dB above that
        // of the coding before or after it.
        try testing.expect(run.rise <= 6);
    }
}

test "SILK's band changed while it codes: narrowband to wideband a step at a time, through mediumband, and back" {
    // A held vowel and speech, 16 s each. The band is let up to wideband
    // a quarter of a second in and held to narrowband again after 12 s:
    // SILK's rate steps 8, 12, 16 kHz and back, its low-pass filter
    // opening over 256 frames after a step up and closing over 128
    // before a step down - a redundant CELT frame of 5 ms across each
    // step.
    const vowel = try encode_tests.make(.vowel, 48000, 1, 16 * 48000);
    defer allocator.free(vowel);
    const speech = try analysis_tests.speech(96000);
    defer allocator.free(speech);
    const long = try allocator.alloc(i16, 8 * speech.len);
    defer allocator.free(long);
    for (0..8) |k| @memcpy(long[k * speech.len ..][0..speech.len], speech);
    var complexity: u32 = 0;
    for ([_]u32{ 480, 960, 2880 }) |packet_size| {
        const second = 48000 / packet_size;
        const changes = [_]Change{
            .{ .packet = second / 4, .max_bandwidth = .wide },
            .{ .packet = 12 * second, .max_bandwidth = .narrow },
        };
        // Configurations 0, 4 and 8 at 10 ms, 1, 5 and 9 at 20, 3, 7 and
        // 11 at 60.
        const each = @as(u32, 1) << @intCast(period(packet_size) - 2);
        const configs = each | each << 4 | each << 8;
        // The vowel at complexities up to 6, which keep it voice: no
        // click at a step.
        complexity = (complexity + 2) % 7;
        const held = try roundTripWith(vowel, .{ .channels = 1, .packet_size = packet_size, .bitrate = 20000, .rate_control = ac.ACRATE_VBR, .complexity = complexity, .application = ac.ACAPP_VOICE, .max_bandwidth = .narrow }, &changes);
        try testing.expect(held.silk);
        try testing.expectEqual(configs, held.configs);
        try testing.expect(held.changes >= 3);
        try testing.expect(held.snr >= 12);
        try testing.expect(held.rise <= 6);
        // Speech at the highest complexity steps alike. Its steps fall in
        // pauses here: the redundant frame, 24 to 29 bytes at this rate,
        // starts its CELT encoder over, which then lets a band's energy
        // fall by 18 to 22 dB at most in it - less than a pause lies below
        // speech, and what is left of it is heard there, a soft tick some
        // 56 dB below full scale.
        const spoken = try roundTripWith(long, .{ .channels = 1, .packet_size = packet_size, .bitrate = 20000, .rate_control = ac.ACRATE_VBR, .complexity = 10, .application = ac.ACAPP_VOICE, .max_bandwidth = .narrow }, &changes);
        try testing.expect(spoken.silk);
        try testing.expectEqual(configs, spoken.configs);
        try testing.expect(spoken.changes >= 3);
    }
}

test "SILK's side information and excitation read back as they were written" {
    var prng = std.Random.DefaultPrng.init(0x51_1C);
    const random = prng.random();
    for ([_]u32{ 8, 12, 16 }) |fs_khz| {
        for ([_]u32{ 2, 4 }) |nb_subfr| {
            var writer: silk_frame.Channel = .{};
            var reader: silk_frame.Channel = .{};
            for ([_]*silk_frame.Channel{ &writer, &reader }) |ch| {
                ch.reset();
                ch.nb_subfr = nb_subfr;
                ch.setFs(fs_khz, 48000);
            }
            const frame_length: usize = writer.frame_length;
            const count = 3;
            var written: [count]silk_frame.Indices = undefined;
            var pulses: [count][silk_frame.max_frame_length + 16]i8 = undefined;
            var bytes: [4000]u8 = undefined;
            var enc = range.RangeEncoder.init(&bytes, bytes.len);
            for (0..count) |f| {
                const cond: silk_frame.CondCoding = if (f == 0) .independently else .conditionally;
                var ind: silk_frame.Indices = .{};
                ind.signal_type = random.intRangeAtMost(i8, 0, 2);
                ind.quant_offset_type = random.intRangeAtMost(i8, 0, 1);
                for (0..nb_subfr) |k| ind.gains[k] = if (k == 0 and cond != .conditionally) random.intRangeAtMost(i8, 0, 63) else random.intRangeAtMost(i8, 0, 40);
                ind.nlsf[0] = random.intRangeLessThan(i8, 0, @intCast(writer.nlsf_cb.n_vectors));
                for (0..writer.nlsf_cb.order) |k| ind.nlsf[k + 1] = random.intRangeAtMost(i8, -10, 10);
                ind.nlsf_interp_coef_q2 = if (nb_subfr == 4) random.intRangeAtMost(i8, 0, 4) else 4;
                if (ind.signal_type == silk_frame.type_voiced) {
                    ind.lag_index = random.intRangeLessThan(i16, 0, @intCast(16 * fs_khz));
                    const contours: i8 = switch (fs_khz) {
                        8 => if (nb_subfr == 4) 11 else 3,
                        else => if (nb_subfr == 4) 34 else 12,
                    };
                    ind.contour_index = random.intRangeLessThan(i8, 0, contours);
                    ind.per_index = random.intRangeAtMost(i8, 0, 2);
                    const vectors: i8 = @as(i8, 8) << @intCast(ind.per_index);
                    for (0..nb_subfr) |k| ind.ltp[k] = random.intRangeLessThan(i8, 0, vectors);
                    ind.ltp_scale_index = if (cond == .independently) random.intRangeAtMost(i8, 0, 2) else 0;
                }
                ind.seed = random.intRangeAtMost(i8, 0, 3);
                written[f] = ind;
                for (pulses[f][0..frame_length]) |*p| {
                    // Mostly small, now and then large.
                    p.* = if (random.uintLessThan(u32, 20) == 0) random.intRangeAtMost(i8, -100, 100) else random.intRangeAtMost(i8, -3, 3);
                }
                silk_frame.encodeIndices(&writer, &enc, &ind, cond);
                var copy = pulses[f];
                silk_frame.encodePulses(&enc, &copy, ind.signal_type, ind.quant_offset_type, @intCast(frame_length));
            }
            enc.done();
            try testing.expect(!enc.failed);

            var dec = range.Range.init(&bytes);
            for (0..count) |f| {
                const cond: silk_frame.CondCoding = if (f == 0) .independently else .conditionally;
                const want = written[f];
                reader.vad_flags[f] = want.signal_type != silk_frame.type_no_voice_activity;
                silk_frame.decodeIndices(&reader, &dec, f, false, cond);
                const got = reader.indices;
                try testing.expectEqual(want.signal_type, got.signal_type);
                try testing.expectEqual(want.quant_offset_type, got.quant_offset_type);
                try testing.expectEqualSlices(i8, want.gains[0..nb_subfr], got.gains[0..nb_subfr]);
                try testing.expectEqualSlices(i8, want.nlsf[0 .. writer.nlsf_cb.order + 1], got.nlsf[0 .. writer.nlsf_cb.order + 1]);
                try testing.expectEqual(want.nlsf_interp_coef_q2, got.nlsf_interp_coef_q2);
                if (want.signal_type == silk_frame.type_voiced) {
                    try testing.expectEqual(want.lag_index, got.lag_index);
                    try testing.expectEqual(want.contour_index, got.contour_index);
                    try testing.expectEqual(want.per_index, got.per_index);
                    try testing.expectEqualSlices(i8, want.ltp[0..nb_subfr], got.ltp[0..nb_subfr]);
                    try testing.expectEqual(want.ltp_scale_index, got.ltp_scale_index);
                }
                try testing.expectEqual(want.seed, got.seed);
                var read: [silk_frame.max_frame_length + 16]i16 = undefined;
                silk_frame.decodePulses(&dec, &read, want.signal_type, want.quant_offset_type, @intCast(frame_length));
                for (0..frame_length) |i| try testing.expectEqual(@as(i16, pulses[f][i]), read[i]);
            }
            try testing.expectEqual(enc.rng, dec.rng);
        }
    }
}

// --- the library ------------------------------------------------------------------

test "what an Opus encoder says of itself, and what it refuses" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    // Its own choices: 48 kHz, two channels, 20 ms, 60 bits a packet and
    // 48000 bits a second a channel.
    var err: i32 = 0;
    const chosen = acb.OpenAudioEncoder(&[_]utility.TagItem{
        .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_OPUS },
        .{},
    }, &err) orelse return error.NoEncoder;
    var info: ac.AudioEncoderInfo = .{};
    acb.GetAudioEncoderInfo(chosen, &info);
    try testing.expectEqual(ac.ACODEC_OPUS, info.codec);
    try testing.expectEqual(@as(u32, 48000), info.rate);
    try testing.expectEqual(@as(u32, 2), info.channels);
    try testing.expectEqual(@as(u32, 99000), info.bitrate);
    try testing.expectEqual(@as(u32, 960), info.frame_size);
    try testing.expectEqual(@as(u32, 312), info.delay);
    try testing.expectEqual(@as(u32, 1278), info.max_packet);
    // dOps: version 0, the channels, the pre-skip and 48000 big-endian,
    // no gain, mapping family 0.
    try testing.expectEqual(@as(u32, 11), info.config_size);
    try testing.expectEqualSlices(u8, &.{ 0, 2, 0x01, 0x38, 0, 0, 0xBB, 0x80, 0, 0, 0 }, info.config.?[0..11]);
    acb.CloseAudioEncoder(chosen);

    // Each duration a packet may have; the least delay; one channel.
    const Asked = struct { duration: u32, application: u32, channels: u32, frame_size: u32, delay: u32, max_packet: u32 };
    const asked = [_]Asked{
        .{ .duration = 2500, .application = ac.ACAPP_AUDIO, .channels = 1, .frame_size = 120, .delay = 312, .max_packet = 1278 },
        .{ .duration = 5000, .application = ac.ACAPP_VOICE, .channels = 2, .frame_size = 240, .delay = 312, .max_packet = 1278 },
        .{ .duration = 10000, .application = ac.ACAPP_LOWDELAY, .channels = 2, .frame_size = 480, .delay = 120, .max_packet = 1278 },
        .{ .duration = 40000, .application = ac.ACAPP_AUDIO, .channels = 1, .frame_size = 1920, .delay = 312, .max_packet = 2556 },
        .{ .duration = 60000, .application = ac.ACAPP_LOWDELAY, .channels = 2, .frame_size = 2880, .delay = 120, .max_packet = 3834 },
    };
    for (asked) |one| {
        const opened = acb.OpenAudioEncoder(&[_]utility.TagItem{
            .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_OPUS },
            .{ .tag = ac.ACA_Rate, .data = 48000 },
            .{ .tag = ac.ACA_Channels, .data = one.channels },
            .{ .tag = ac.ACA_FrameDuration, .data = one.duration },
            .{ .tag = ac.ACA_Application, .data = one.application },
            .{ .tag = ac.ACA_RateControl, .data = ac.ACRATE_CBR },
            .{ .tag = ac.ACA_Complexity, .data = 0 },
            .{},
        }, &err) orelse return error.NoEncoder;
        defer acb.CloseAudioEncoder(opened);
        acb.GetAudioEncoderInfo(opened, &info);
        try testing.expectEqual(one.channels, info.channels);
        try testing.expectEqual(one.frame_size, info.frame_size);
        try testing.expectEqual(one.delay, info.delay);
        try testing.expectEqual(one.max_packet, info.max_packet);
        try testing.expectEqual(one.channels, info.config.?[1]);
        try testing.expectEqual(one.delay, @as(u32, info.config.?[2]) << 8 | info.config.?[3]);
    }

    // Another rate: coded at 48000, which the encoder says, the samples
    // converted to it.
    const converted = acb.OpenAudioEncoder(&[_]utility.TagItem{
        .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_OPUS },
        .{ .tag = ac.ACA_Rate, .data = 44100 },
        .{},
    }, &err) orelse return error.NoEncoder;
    acb.GetAudioEncoderInfo(converted, &info);
    try testing.expectEqual(@as(u32, 48000), info.rate);
    try testing.expectEqual(@as(u32, 960), info.frame_size);
    try testing.expectEqual(@as(u32, 312), info.delay);
    acb.CloseAudioEncoder(converted);

    // A rate no resampler takes, channels it has no mapping for here, a
    // duration a packet may not have, values no tag takes: refused, and
    // nothing left behind.
    const refused = [_][2]utility.TagItem{
        .{ .{ .tag = ac.ACA_Rate, .data = 500 }, .{} },
        .{ .{ .tag = ac.ACA_Channels, .data = 3 }, .{} },
        .{ .{ .tag = ac.ACA_FrameDuration, .data = 30000 }, .{} },
        .{ .{ .tag = ac.ACA_Complexity, .data = 11 }, .{} },
        .{ .{ .tag = ac.ACA_RateControl, .data = 3 }, .{} },
        .{ .{ .tag = ac.ACA_Application, .data = 3 }, .{} },
        .{ .{ .tag = ac.ACA_Bandwidth, .data = 500 }, .{} },
    };
    for (refused) |one| {
        try testing.expect(acb.OpenAudioEncoder(&[_]utility.TagItem{
            .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_OPUS },
            one[0],
            .{},
        }, &err) == null);
        try testing.expectEqual(ac.ACERR_UNSUPPORTED, err);
    }
}

test "ACA_Bandwidth holds an Opus encoder's band: each packet's TOC at that band or below it, and the whole band without it" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;
    const samples = try encode_tests.make(.sweep, 48000, 1, 24000);
    defer allocator.free(samples);
    // The highest frequency asked for, and the widest band a packet may
    // have under it; 0 leaves it to the rate. The sweep at 64 kbit/s is
    // CELT's, which has no mediumband: up to 6 kHz is wideband there.
    const Case = struct { hertz: u32, widest: encoder.Bandwidth };
    const cases = [_]Case{
        .{ .hertz = 4000, .widest = .narrow },
        .{ .hertz = 5000, .widest = .wide },
        .{ .hertz = 8000, .widest = .wide },
        .{ .hertz = 10000, .widest = .superwide },
        .{ .hertz = 12000, .widest = .superwide },
        .{ .hertz = 16000, .widest = .full },
        .{ .hertz = 0, .widest = .full },
    };
    for (cases) |case| {
        var err: i32 = 0;
        const opened = acb.OpenAudioEncoder(&[_]utility.TagItem{
            .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_OPUS },
            .{ .tag = ac.ACA_Rate, .data = 48000 },
            .{ .tag = ac.ACA_Channels, .data = 1 },
            .{ .tag = ac.ACA_BitRate, .data = 64000 },
            .{ .tag = ac.ACA_Bandwidth, .data = case.hertz },
            .{},
        }, &err) orelse return error.NoEncoder;
        defer acb.CloseAudioEncoder(opened);
        var packet: media.MediaPacket = .{};
        var at: usize = 0;
        var packets: u32 = 0;
        var last: encoder.Bandwidth = .narrow;
        // The bands the packets had, a bit each.
        var seen: u32 = 0;
        while (true) {
            const left: u32 = @intCast(samples.len - at);
            const took = acb.EncodeAudio(opened, if (left == 0) null else samples[at..].ptr, left);
            try testing.expect(took >= 0);
            at += @intCast(took);
            while (acb.ReceiveAudioPacket(opened, &packet) == ac.ACERR_OK) {
                const bandwidth = bandwidthOf(packet.data.?[0]);
                last = bandwidth;
                seen |= @as(u32, 1) << @intCast(@intFromEnum(bandwidth));
                packets += 1;
            }
            if (left == 0) break;
        }
        try testing.expect(seen < @as(u32, 2) << @intCast(@intFromEnum(case.widest)));
        try testing.expect(packets >= 25);
        // At 64 kbit/s the encoder goes as wide as it is let.
        try testing.expectEqual(case.widest, last);
    }
}

test "sound at 44.1 kHz coded as Opus: converted to 48 kHz on its way in, every frame back at 48 kHz, as long and in step" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    for ([_][*:0]const u8{ "WORK:cd.m4a", "WORK:cd.mka" }, [_]u32{ 2, 1 }) |name, channels| {
        // A second and a bit at 44.1 kHz: as many frames at 48 kHz,
        // rounded up.
        const frames = 44100 + 555;
        const made = (frames * 48000 + 44099) / 44100;
        const samples = try encode_tests.make(.stereo, 44100, channels, frames);
        defer allocator.free(samples);
        const coded = try encode_tests.encodeFileWith(&rig, name, samples, &[_]utility.TagItem{
            .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_OPUS },
            .{ .tag = ac.ACA_Rate, .data = 44100 },
            .{ .tag = ac.ACA_Channels, .data = channels },
            .{ .tag = ac.ACA_BitRate, .data = 64000 * channels },
            .{},
        }, 999);
        try testing.expectEqual(@as(u32, 48000), coded.info.rate);
        try testing.expectEqual(@as(u32, @intCast((made + 312 + 959) / 960)), coded.packets);
        const decoded = try encode_tests.decodeFileOf(&rig, name, ac.ACODEC_OPUS, channels);
        defer allocator.free(decoded);
        try testing.expectEqual(@as(usize, made * channels), decoded.len);
        try encode_tests.expectDuration(&rig, name, frames, 44100);
        // The same sound converted by the resampler alone: the encoder
        // converted it as that does, nothing moved.
        const wanted = try convert(&rig, samples, channels, made);
        defer allocator.free(wanted);
        try testing.expectEqual(@as(i32, 0), encode_tests.lag(wanted, decoded, channels));
        try testing.expect(encode_tests.snr(wanted, decoded) >= 10);
        try testing.expect(rig.dosLib().DeleteFile(name));
    }
}

/// `samples` at 44.1 kHz made 48 kHz by the library's resampler alone,
/// `frames` of them: the sound the encoder is to have coded.
fn convert(rig: *suite.Rig, samples: []const i16, channels: u32, frames: usize) ![]i16 {
    const acb = rig.acb;
    var err: i32 = 0;
    const resampler = acb.OpenResampler(&[_]utility.TagItem{
        .{ .tag = ac.ACA_Rate, .data = 44100 },
        .{ .tag = ac.ACA_ToRate, .data = 48000 },
        .{ .tag = ac.ACA_Channels, .data = channels },
        .{},
    }, &err) orelse return error.NoResampler;
    defer acb.CloseResampler(resampler);
    const out = try allocator.alloc(i16, frames * channels);
    errdefer allocator.free(out);
    var given: u32 = @intCast(samples.len / channels);
    var made: usize = acb.Resample(resampler, @ptrCast(samples.ptr), &given, @ptrCast(out.ptr), @intCast(frames));
    try testing.expectEqual(samples.len / channels, given);
    while (made < frames) {
        var none: u32 = 0;
        const more = acb.Resample(resampler, null, &none, @ptrCast(out[made * channels ..].ptr), @intCast(frames - made));
        if (more == 0) break;
        made += more;
    }
    try testing.expectEqual(frames, made);
    return out;
}

test "signals coded as Opus into a Matroska file and an MP4 and decoded again: every frame back, aligned, at their SNR" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const Case = struct {
        name: [*:0]const u8,
        signal: encode_tests.Signal,
        channels: u32,
        bitrate: u32,
        duration: u32,
        control: u32,
        least: f64,
        application: u32 = ac.ACAPP_AUDIO,
    };
    const cases = [_]Case{
        // Voice at 12 kbit/s is SILK.
        .{ .name = "WORK:vowel.mka", .signal = .vowel, .channels = 1, .bitrate = 12000, .duration = 40000, .control = ac.ACRATE_VBR, .least = 3, .application = ac.ACAPP_VOICE },
        .{ .name = "WORK:sine.mka", .signal = .sine, .channels = 2, .bitrate = 128000, .duration = 20000, .control = ac.ACRATE_VBR, .least = 30 },
        .{ .name = "WORK:clicks.mka", .signal = .clicks, .channels = 1, .bitrate = 64000, .duration = 10000, .control = ac.ACRATE_CBR, .least = 15 },
        .{ .name = "WORK:stereo.m4a", .signal = .stereo, .channels = 2, .bitrate = 96000, .duration = 60000, .control = ac.ACRATE_CVBR, .least = 12 },
        // The encoder hears one gliding tone as voice: hybrid packets,
        // SILK's waveform below 8 kHz less exact than CELT's.
        .{ .name = "WORK:sweep.m4a", .signal = .sweep, .channels = 1, .bitrate = 48000, .duration = 20000, .control = ac.ACRATE_VBR, .least = 5 },
        .{ .name = "WORK:silence.mka", .signal = .silence, .channels = 2, .bitrate = 64000, .duration = 5000, .control = ac.ACRATE_VBR, .least = 0 },
    };
    for (cases) |case| {
        // A second and a bit: the last packet only part sound.
        const frames = 48000 + 777;
        const samples = try encode_tests.make(case.signal, 48000, case.channels, frames);
        defer allocator.free(samples);
        const coded = try encode_tests.encodeFileWith(&rig, case.name, samples, &[_]utility.TagItem{
            .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_OPUS },
            .{ .tag = ac.ACA_Channels, .data = case.channels },
            .{ .tag = ac.ACA_BitRate, .data = case.bitrate },
            .{ .tag = ac.ACA_FrameDuration, .data = case.duration },
            .{ .tag = ac.ACA_RateControl, .data = case.control },
            .{ .tag = ac.ACA_Application, .data = case.application },
            .{},
        }, 999);
        const frame_size = case.duration * 48 / 1000;
        try testing.expectEqual(@as(u32, @intCast((frames + 312 + frame_size - 1) / frame_size)), coded.packets);
        const decoded = try encode_tests.decodeFileOf(&rig, case.name, ac.ACODEC_OPUS, case.channels);
        defer allocator.free(decoded);
        try testing.expectEqual(samples.len, decoded.len);
        // An MP4's edit says the frames to the one; a Matroska file ends
        // where the last packet's sound does, less the priming.
        try encode_tests.expectDuration(&rig, case.name, frames, 48000);
        if (case.signal == .silence) {
            for (decoded) |sample| try testing.expect(sample == 0);
        } else {
            if (case.signal == .stereo) try testing.expectEqual(@as(i32, 0), encode_tests.lag(samples, decoded, case.channels));
            try testing.expect(encode_tests.snr(samples, decoded) >= case.least);
        }
        try testing.expect(rig.dosLib().DeleteFile(case.name));
    }
}

test "Opus coded into an Ogg Opus file and a WebM and read back: exactly as long as the sound, its title, every frame in step, and after a seek" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const Case = struct { name: [*:0]const u8, rate: u32, channels: u32, frames: usize };
    const cases = [_]Case{
        // A second and a bit at 48 kHz, the last packet only part sound.
        .{ .name = "WORK:sine.opus", .rate = 48000, .channels = 2, .frames = 48000 + 777 },
        // At 44.1 kHz, converted on the way in: as many frames at 48 kHz,
        // rounded up.
        .{ .name = "WORK:cd.opus", .rate = 44100, .channels = 1, .frames = 2 * 44100 + 555 },
        .{ .name = "WORK:sine.webm", .rate = 48000, .channels = 2, .frames = 48000 + 777 },
    };
    for (cases) |case| {
        const made = (case.frames * 48000 + case.rate - 1) / case.rate;
        const samples = try encode_tests.make(if (case.channels == 2) .stereo else .sweep, case.rate, case.channels, case.frames);
        defer allocator.free(samples);
        const coded = try encode_tests.encodeFileWith(&rig, case.name, samples, &[_]utility.TagItem{
            .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_OPUS },
            .{ .tag = ac.ACA_Rate, .data = case.rate },
            .{ .tag = ac.ACA_Channels, .data = case.channels },
            .{ .tag = ac.ACA_BitRate, .data = 64000 * case.channels },
            .{},
        }, 999);
        try testing.expectEqual(@as(u32, @intCast((made + 312 + 959) / 960)), coded.packets);

        // What the reader says before it decodes: the pages' positions
        // less the pre-skip, to the frame.
        var err: i32 = 0;
        const stream = rig.acb.OpenAudioStream(&[_]utility.TagItem{
            .{ .tag = ac.ACA_Name, .data = @intFromPtr(case.name) },
            .{},
        }, &err) orelse return error.NoStream;
        defer rig.acb.CloseAudioStream(stream);
        var info: ac.AudioStreamInfo = .{};
        rig.acb.GetAudioStreamInfo(stream, &info);
        try testing.expectEqual(ac.ACODEC_OPUS, info.codec);
        try testing.expectEqual(@as(u32, 48000), info.rate);
        try testing.expectEqual(case.channels, info.channels);
        if (std.mem.endsWith(u8, std.mem.span(case.name), ".opus")) {
            try testing.expectEqual(@as(u32, @intCast(made)), info.frames);
        }
        try testing.expectEqualStrings("Coded", std.mem.sliceTo(&info.title, 0));

        // Every frame back, the first where the sound's first is.
        const decoded = try encode_tests.decodeFileOf(&rig, case.name, ac.ACODEC_OPUS, case.channels);
        defer allocator.free(decoded);
        try testing.expectEqual(made * case.channels, decoded.len);
        if (case.rate == 48000) {
            try testing.expectEqual(@as(i32, 0), encode_tests.lag(samples, decoded, case.channels));
            try testing.expect(encode_tests.snr(samples, decoded) >= 12);
        }

        // A seek to a frame: the frames from it come back as they did from
        // the start - the decoder settled on what lies before it - and
        // end where the sound does.
        const target: u32 = 30000;
        try testing.expectEqual(ac.ACERR_OK, rig.acb.SeekAudio(stream, target));
        var after: std.ArrayList(i16) = .empty;
        defer after.deinit(allocator);
        var buffer: [2048 * 2]i16 = undefined;
        while (true) {
            const got = rig.acb.DecodeAudio(stream, &buffer, 2048);
            try testing.expect(got >= 0);
            if (got == 0) break;
            try after.appendSlice(allocator, buffer[0 .. @as(usize, @intCast(got)) * case.channels]);
        }
        try testing.expectEqual((made - target) * case.channels, after.items.len);
        try testing.expect(encode_tests.snr(decoded[target * case.channels ..], after.items) >= 30);
    }
}
