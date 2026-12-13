// SPDX-License-Identifier: MIT
//! The host tests of the Opus encoder's signal analysis
//! (opus/encode/tonality.zig), on signals made here and in encode.zig,
//! in packets of 20 ms at 48 kHz, the first second left out while the
//! analysis settles.
//!
//! **Tonality**: a steady sine is tonal in every frame, white noise in
//! none. **Bandwidth**: white noise reaches band 20, the same noise
//! through a low-pass at 7.5 kHz band 16 - wideband - in every frame.
//! **Music and speech**: chords of harmonic notes are music, syllables of
//! changing vowels with fricatives and pauses between are speech, and
//! both are sound; a noise floor some 46 dB under full scale is neither.
//! **Silence**: once a whole window is digital silence, each frame keeps
//! the analysis of the one before; a stream that starts silent has none.
//! **The read position**: a packet of 40 ms analysed, then asked again
//! frame by frame after `rewind`, ends where it was and its second frame
//! says what the packet said.

const std = @import("std");
const encode_tests = @import("encode.zig");
const tonality = @import("../opus/encode/tonality.zig");

const testing = std.testing;
const allocator = testing.allocator;
const pi = std.math.pi;

/// 20 ms at 48 kHz.
const packet = 960;
/// The packets of the first second, left out of the figures.
const settling = 50;

/// What the analysis said of a signal's packets after the first second.
const Figures = struct {
    packets: usize = 0,
    tonality_min: f32 = 1,
    tonality_max: f32 = 0,
    music_mean: f32 = 0,
    activity_mean: f32 = 0,
    activity_max: f32 = 0,
    bandwidth_min: u32 = 20,
    bandwidth_max: u32 = 0,
};

/// The mono `samples` analysed in packets of 20 ms.
fn analyse(samples: []const i16) !Figures {
    const analysis = try allocator.create(tonality.Analysis);
    defer allocator.destroy(analysis);
    analysis.init();
    var figures: Figures = .{};
    var pcm: [packet]f32 = undefined;
    var music_sum: f32 = 0;
    var activity_sum: f32 = 0;
    for (0..samples.len / packet) |index| {
        for (&pcm, samples[index * packet ..][0..packet]) |*value, sample| value.* = @floatFromInt(sample);
        const info = analysis.run(&pcm, packet, 1, 16);
        if (index < settling) continue;
        try testing.expect(info.valid);
        figures.packets += 1;
        figures.tonality_min = @min(figures.tonality_min, info.tonality);
        figures.tonality_max = @max(figures.tonality_max, info.tonality);
        music_sum += info.music_prob;
        activity_sum += info.activity_probability;
        figures.activity_max = @max(figures.activity_max, info.activity_probability);
        figures.bandwidth_min = @min(figures.bandwidth_min, info.bandwidth);
        figures.bandwidth_max = @max(figures.bandwidth_max, info.bandwidth);
    }
    const count: f32 = @floatFromInt(figures.packets);
    figures.music_mean = music_sum / count;
    figures.activity_mean = activity_sum / count;
    return figures;
}

/// `source` through a low-pass of 255 taps at `cutoff` Hz: a sinc under
/// a Blackman window, its gain at DC 1.
fn lowPassed(source: []const i16, cutoff: f64) ![]i16 {
    const taps = 255;
    var kernel: [taps]f64 = undefined;
    var gain: f64 = 0;
    for (&kernel, 0..) |*tap, i| {
        const from_middle = @as(f64, @floatFromInt(i)) - (taps - 1) / 2.0;
        const width = 2.0 * cutoff / 48000.0;
        const sinc = if (from_middle == 0) width else @sin(pi * width * from_middle) / (pi * from_middle);
        const phase = 2.0 * pi * @as(f64, @floatFromInt(i)) / (taps - 1);
        tap.* = sinc * (0.42 - 0.5 * @cos(phase) + 0.08 * @cos(2.0 * phase));
        gain += tap.*;
    }
    const filtered = try allocator.alloc(i16, source.len);
    for (filtered, 0..) |*out, n| {
        var sum: f64 = 0;
        for (kernel, 0..) |tap, i| {
            if (n + i < taps - 1) continue;
            sum += tap * @as(f64, @floatFromInt(source[n + i - (taps - 1)]));
        }
        out.* = @intFromFloat(@round(sum / gain));
    }
    return filtered;
}

/// One section of a two-pole resonator at 48 kHz.
fn resonate(state: *[2]f64, input: f64, frequency: f64, bandwidth: f64) f64 {
    const radius = @exp(-pi * bandwidth / 48000.0);
    const angle = 2.0 * pi * frequency / 48000.0;
    const output = (1.0 - radius) * input + 2.0 * radius * @cos(angle) * state[0] - radius * radius * state[1];
    state[1] = state[0];
    state[0] = output;
    return output;
}

/// `frames` samples of something like speech: syllables of 0.2 s, each a
/// voice falling from 150 to 110 Hz through three formants gliding from
/// one vowel towards the next, then a fricative - noise with its lows
/// taken off - then a gap; four syllables and a pause of 0.32 s, over a
/// noise floor of 3.
pub fn speech(frames: usize) ![]i16 {
    const samples = try allocator.alloc(i16, frames);
    const vowels = [_][2]f64{ .{ 730, 1090 }, .{ 270, 2290 }, .{ 300, 870 }, .{ 530, 1840 }, .{ 570, 840 } };
    var seed: u32 = 12345;
    var glottis: f64 = 0;
    var formants: [3][2]f64 = @splat(.{ 0, 0 });
    var noise_before: f64 = 0;
    for (samples, 0..) |*sample, n| {
        const time = @as(f64, @floatFromInt(n)) / 48000.0;
        const syllable: usize = @intFromFloat(@floor(time / 0.32));
        const into = @mod(time, 0.32);
        const noise = encode_tests.noise(&seed);
        var value: f64 = 0;
        if (@mod(time, 1.6) < 1.28) {
            if (into < 0.2) {
                const vowel = vowels[syllable % vowels.len];
                const next = vowels[(syllable + 1) % vowels.len];
                const along = into / 0.2;
                glottis += (150.0 - 40.0 * along + 10.0 * @sin(2.0 * pi * 0.3 * time)) / 48000.0;
                var pulse: f64 = 0;
                if (glottis >= 1) {
                    glottis -= 1;
                    pulse = @sin(pi * along);
                }
                const first = vowel[0] + (next[0] - vowel[0]) * along * 0.5;
                const second = vowel[1] + (next[1] - vowel[1]) * along * 0.5;
                const shaped = resonate(&formants[2], resonate(&formants[1], resonate(&formants[0], pulse, first, 80), second, 100), 2600, 150);
                value = 3e5 * shaped;
            } else if (into < 0.27) {
                value = 2500.0 * (noise - noise_before) * @sin(pi * (into - 0.2) / 0.07);
            }
        }
        noise_before = noise;
        value += 3.0 * noise;
        sample.* = @intFromFloat(@round(@max(-32768.0, @min(32767.0, value))));
    }
    return samples;
}

/// `frames` samples of music: chords of three notes - a root, its major
/// third and its fifth, each with five harmonics - a new root every half
/// second, each chord struck and dying down to a hold.
pub fn chords(frames: usize) ![]i16 {
    const samples = try allocator.alloc(i16, frames);
    const roots = [_]f64{ 220.0, 246.94, 196.0, 261.63 };
    for (samples, 0..) |*sample, n| {
        const time = @as(f64, @floatFromInt(n)) / 48000.0;
        const chord: usize = @intFromFloat(@floor(time / 0.5));
        const into = @mod(time, 0.5);
        const root = roots[chord % roots.len];
        var value: f64 = 0;
        for ([_]f64{ 1.0, 1.25, 1.5 }) |interval| {
            for (1..6) |harmonic| {
                const order: f64 = @floatFromInt(harmonic);
                value += @sin(2.0 * pi * root * interval * order * time) / order;
            }
        }
        sample.* = @intFromFloat(@round(2500.0 * (0.6 + 0.4 * @exp(-into / 0.15)) * value));
    }
    return samples;
}

test "a steady sine is tonal, noise is not" {
    const sine = try encode_tests.make(.sine, 48000, 1, 3 * 48000);
    defer allocator.free(sine);
    const tone = try analyse(sine);
    try testing.expect(tone.tonality_min > 0.8);

    const noise = try encode_tests.make(.noise, 48000, 1, 3 * 48000);
    defer allocator.free(noise);
    const hiss = try analyse(noise);
    try testing.expect(hiss.tonality_max < 0.3);
}

test "the bandwidth: full-band noise reaches band 20, low-passed noise band 16" {
    const noise = try encode_tests.make(.noise, 48000, 1, 3 * 48000);
    defer allocator.free(noise);
    const full = try analyse(noise);
    try testing.expectEqual(@as(u32, 20), full.bandwidth_min);

    const filtered = try lowPassed(noise, 7500);
    defer allocator.free(filtered);
    const wide = try analyse(filtered);
    try testing.expectEqual(@as(u32, 16), wide.bandwidth_min);
    try testing.expectEqual(@as(u32, 16), wide.bandwidth_max);
}

test "music is music, speech is speech, a noise floor neither" {
    const music_samples = try chords(6 * 48000);
    defer allocator.free(music_samples);
    const music = try analyse(music_samples);
    try testing.expect(music.music_mean > 0.7);
    try testing.expect(music.activity_mean > 0.9);

    const speech_samples = try speech(6 * 48000);
    defer allocator.free(speech_samples);
    const voice = try analyse(speech_samples);
    try testing.expect(voice.music_mean < 0.2);
    try testing.expect(voice.activity_mean > 0.6);

    // Noise 46 dB under full scale.
    const noise = try encode_tests.make(.noise, 48000, 1, 3 * 48000);
    defer allocator.free(noise);
    for (noise) |*sample| sample.* = @divTrunc(sample.*, 200);
    const floor = try analyse(noise);
    try testing.expect(floor.activity_mean < 0.05);
    try testing.expect(floor.activity_max < 0.1);
}

test "silence keeps the analysis before it" {
    const analysis = try allocator.create(tonality.Analysis);
    defer allocator.destroy(analysis);
    analysis.init();
    const sound = try chords(48000);
    defer allocator.free(sound);
    var pcm: [packet]f32 = undefined;

    // Nothing to keep yet: no analysis.
    @memset(&pcm, 0);
    for (0..5) |_| try testing.expect(!analysis.run(&pcm, packet, 1, 16).valid);

    for (0..sound.len / packet) |index| {
        for (&pcm, sound[index * packet ..][0..packet]) |*value, sample| value.* = @floatFromInt(sample);
        try testing.expect(analysis.run(&pcm, packet, 1, 16).valid);
    }
    // The first packet of silence still has sound in its window.
    @memset(&pcm, 0);
    const kept = analysis.run(&pcm, packet, 1, 16);
    try testing.expect(kept.valid);
    for (0..20) |_| {
        const info = analysis.run(&pcm, packet, 1, 16);
        try testing.expect(info.valid);
        try testing.expectEqual(kept.tonality, info.tonality);
        try testing.expectEqual(kept.tonality_slope, info.tonality_slope);
        try testing.expectEqual(kept.noisiness, info.noisiness);
        try testing.expectEqual(kept.activity, info.activity);
        try testing.expectEqual(kept.music_prob, info.music_prob);
        try testing.expectEqual(kept.activity_probability, info.activity_probability);
        try testing.expectEqual(kept.max_pitch_ratio, info.max_pitch_ratio);
        try testing.expectEqualSlices(u8, &kept.leak_boost, &info.leak_boost);
    }
}

test "a packet of two frames asked again frame by frame" {
    const analysis = try allocator.create(tonality.Analysis);
    defer allocator.destroy(analysis);
    analysis.init();
    const sound = try chords(2 * 48000);
    defer allocator.free(sound);
    var pcm: [2 * packet]f32 = undefined;
    for (0..sound.len / (2 * packet)) |index| {
        for (&pcm, sound[index * 2 * packet ..][0 .. 2 * packet]) |*value, sample| value.* = @floatFromInt(sample);
        const whole = analysis.run(&pcm, 2 * packet, 1, 16);
        const read_pos = analysis.read_pos;
        const read_subframe = analysis.read_subframe;
        analysis.rewind();
        _ = analysis.info(packet);
        const second = analysis.info(packet);
        try testing.expectEqual(read_pos, analysis.read_pos);
        try testing.expectEqual(read_subframe, analysis.read_subframe);
        if (!whole.valid) continue;
        try testing.expectEqual(whole.tonality, second.tonality);
        try testing.expectEqual(whole.music_prob, second.music_prob);
        try testing.expectEqual(whole.activity_probability, second.activity_probability);
    }
}
