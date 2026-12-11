// SPDX-License-Identifier: MIT
//! The resampler's host tests, through the library's calls: a sweep taken
//! from 44.1 kHz to 48 and back against the sweep computed at each rate;
//! each quality's passband, and what it lets through above the lower
//! rate's half - images going up, what would fold back going down -
//! measured on tones and held to what `OpenResampler` says; a tone above
//! the half that 16 bits cannot hold; the frames out the same to the bit
//! however the sound is handed in; what a call makes, and takes, for the
//! room it is given; frame 0 out at frame 0 in, the latency as
//! `GetResamplerInfo` says it, and every frame of the end; equal rates,
//! the forms, eight channels, and what is refused.

const std = @import("std");
const sdk = @import("sdk");
const ac = sdk.audiocodec;
const utility = sdk.utility;
const suite = @import("audiocodec.zig");
const AudioCodecBase = sdk.interface.audiocodec.AudioCodecBase;

const testing = std.testing;
const allocator = testing.allocator;

const Options = struct {
    rate: u32,
    to_rate: u32,
    channels: u32 = 1,
    form: u32 = ac.ACFORM_F32,
    to_form: ?u32 = null,
    quality: u32 = ac.ACRS_GOOD,
};

fn open(acb: *AudioCodecBase, options: Options) !*ac.Resampler {
    var err: i32 = 1;
    const resampler = acb.OpenResampler(&[_]utility.TagItem{
        .{ .tag = ac.ACA_Rate, .data = options.rate },
        .{ .tag = ac.ACA_ToRate, .data = options.to_rate },
        .{ .tag = ac.ACA_Channels, .data = options.channels },
        .{ .tag = ac.ACA_Form, .data = options.form },
        .{ .tag = ac.ACA_ToForm, .data = options.to_form orelse options.form },
        .{ .tag = ac.ACA_Quality, .data = options.quality },
        .{},
    }, &err) orelse return error.NotOpened;
    try testing.expectEqual(ac.ACERR_OK, err);
    return resampler;
}

/// How the sound is handed in: frames a call and room for frames out, each
/// a fixed count or, at 0, drawn at random from 1 to 3000.
const Feed = struct {
    block: u32 = 4096,
    room: u32 = 8192,
    seed: u32 = 1,
};

fn draw(fixed: u32, seed: *u32) u32 {
    if (fixed != 0) return fixed;
    seed.* = seed.* *% 1664525 +% 1013904223;
    // Small counts often, a frame among them.
    const drawn = seed.* >> 8;
    return switch (drawn % 4) {
        0 => 1 + drawn / 4 % 8,
        else => 1 + drawn / 4 % 3000,
    };
}

/// Every frame of `in`, a slice of samples in the form the resampler
/// takes, through it and the end after it: the frames out as `T`, the
/// caller's to free.
fn convert(acb: *AudioCodecBase, resampler: *ac.Resampler, comptime T: type, in: anytype, channels: usize, feed: Feed) ![]T {
    var out: std.ArrayList(T) = .empty;
    errdefer out.deinit(allocator);
    const buffer = try allocator.alloc(T, 8192 * channels);
    defer allocator.free(buffer);
    const frames_in = in.len / channels;
    var at: usize = 0;
    var seed = feed.seed;
    var calls: usize = 0;
    while (true) : (calls += 1) {
        try testing.expect(calls < 10 * frames_in + 10000);
        const ending = at == frames_in;
        const room = @min(draw(feed.room, &seed), 8192);
        var frames: u32 = if (ending) 0 else @intCast(@min(draw(feed.block, &seed), frames_in - at));
        const samples: ?*const anyopaque = if (ending) null else @ptrCast(in[at * channels ..].ptr);
        const made = acb.Resample(resampler, samples, &frames, @ptrCast(buffer.ptr), room);
        try testing.expect(made <= room);
        try out.appendSlice(allocator, buffer[0 .. made * channels]);
        at += frames;
        if (ending) {
            try testing.expectEqual(@as(u32, 0), frames);
            if (made == 0) break;
        }
    }
    return out.toOwnedSlice(allocator);
}

/// `length` frames of a sine at `frequency`, `amplitude` of full scale.
fn tone(frequency: f64, rate: u32, length: usize, amplitude: f64) ![]f32 {
    const samples = try allocator.alloc(f32, length);
    const step = 2.0 * std.math.pi * frequency / @as(f64, @floatFromInt(rate));
    for (samples, 0..) |*sample, index| sample.* = @floatCast(amplitude * @sin(step * @as(f64, @floatFromInt(index))));
    return samples;
}

/// A log sweep from 20 Hz to `top` over `seconds`, faded in and out over
/// 50 ms, at half of full scale, `length` frames of it at `rate`: the same
/// sound at any rate.
fn sweep(rate: u32, length: usize, seconds: f64, top: f64) ![]f32 {
    const samples = try allocator.alloc(f32, length);
    const span = @log(top / 20.0);
    for (samples, 0..) |*sample, index| {
        const time = @as(f64, @floatFromInt(index)) / @as(f64, @floatFromInt(rate));
        const phase = 2.0 * std.math.pi * 20.0 * seconds / span * (@exp(time / seconds * span) - 1.0);
        var envelope: f64 = 1.0;
        if (time < 0.05) envelope = 0.5 - 0.5 * @cos(std.math.pi * time / 0.05);
        if (time > seconds - 0.05) envelope = 0.5 - 0.5 * @cos(std.math.pi * @max(seconds - time, 0) / 0.05);
        sample.* = @floatCast(0.5 * envelope * @sin(phase));
    }
    return samples;
}

/// The tone at `frequency` fitted over `samples`: its amplitude, and the
/// rms of what is left beside it.
fn fit(samples: []const f32, frequency: f64, rate: u32) struct { amplitude: f64, rest: f64 } {
    const step = 2.0 * std.math.pi * frequency / @as(f64, @floatFromInt(rate));
    var cc: f64 = 0;
    var ss: f64 = 0;
    var cs: f64 = 0;
    var xc: f64 = 0;
    var xs: f64 = 0;
    for (samples, 0..) |sample, index| {
        const cosine = @cos(step * @as(f64, @floatFromInt(index)));
        const sine = @sin(step * @as(f64, @floatFromInt(index)));
        cc += cosine * cosine;
        ss += sine * sine;
        cs += cosine * sine;
        xc += sample * cosine;
        xs += sample * sine;
    }
    const det = cc * ss - cs * cs;
    const cos_part = (xc * ss - xs * cs) / det;
    const sin_part = (xs * cc - xc * cs) / det;
    var rest: f64 = 0;
    for (samples, 0..) |sample, index| {
        const left = sample - (cos_part * @cos(step * @as(f64, @floatFromInt(index))) + sin_part * @sin(step * @as(f64, @floatFromInt(index))));
        rest += left * left;
    }
    return .{ .amplitude = @sqrt(cos_part * cos_part + sin_part * sin_part), .rest = @sqrt(rest / @as(f64, @floatFromInt(samples.len))) };
}

fn db(ratio: f64) f64 {
    return 20.0 * std.math.log10(@max(ratio, 1e-30));
}

/// The level of `got` against `want` - the error's energy over the
/// sound's, in dB - over the middle, the fades left out.
fn errorDb(got: []const f32, want: []const f32) f64 {
    const from = want.len / 10;
    const to = want.len - want.len / 50;
    var error_energy: f64 = 0;
    var energy: f64 = 0;
    for (from..to) |index| {
        const difference = @as(f64, got[index]) - want[index];
        error_energy += difference * difference;
        energy += @as(f64, want[index]) * want[index];
    }
    return 10.0 * std.math.log10(error_energy / energy);
}

fn infoOf(acb: *AudioCodecBase, resampler: *ac.Resampler) ac.ResamplerInfo {
    var info: ac.ResamplerInfo = .{};
    acb.GetResamplerInfo(resampler, &info);
    return info;
}

test "a sweep taken from 44.1 kHz to 48 and back is the sweep at each rate" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    const seconds = 2.0;
    const in = try sweep(44100, 2 * 44100, seconds, 18000);
    defer allocator.free(in);
    const at48 = try sweep(48000, 2 * 48000, seconds, 18000);
    defer allocator.free(at48);

    const up = try open(acb, .{ .rate = 44100, .to_rate = 48000 });
    defer acb.CloseResampler(up);
    const made = try convert(acb, up, f32, in, 1, .{});
    defer allocator.free(made);
    try testing.expectEqual(at48.len, made.len);
    const up_error = errorDb(made, at48);

    const down = try open(acb, .{ .rate = 48000, .to_rate = 44100 });
    defer acb.CloseResampler(down);
    const back = try convert(acb, down, f32, made, 1, .{});
    defer allocator.free(back);
    try testing.expectEqual(in.len, back.len);
    const back_error = errorDb(back, in);
    // Measured -122.9 and -121.4 dB.
    try testing.expect(up_error < -115.0);
    try testing.expect(back_error < -115.0);

    // In 16 bits, there and back: a step of rounding each way.
    const in16 = try allocator.alloc(i16, in.len);
    defer allocator.free(in16);
    for (in16, in) |*sample, value| sample.* = @intFromFloat(@round(value * 32767.0));
    const up16 = try open(acb, .{ .rate = 44100, .to_rate = 48000, .form = ac.ACFORM_S16 });
    defer acb.CloseResampler(up16);
    const made16 = try convert(acb, up16, i16, in16, 1, .{});
    defer allocator.free(made16);
    const down16 = try open(acb, .{ .rate = 48000, .to_rate = 44100, .form = ac.ACFORM_S16 });
    defer acb.CloseResampler(down16);
    const back16 = try convert(acb, down16, i16, made16, 1, .{});
    defer allocator.free(back16);
    try testing.expectEqual(in16.len, back16.len);
    var most: i32 = 0;
    for (in16[in16.len / 10 .. in16.len - in16.len / 50], back16[in16.len / 10 .. in16.len - in16.len / 50]) |sent, returned| {
        most = @max(most, @as(i32, @intCast(@abs(@as(i32, sent) - returned))));
    }
    try testing.expect(most <= 2);
}

/// What a quality promises: flat within `ripple` dB up to `pass` of the
/// lower rate's half, and `attenuation` dB down from the half on.
const Promise = struct { quality: u32, pass: f64, ripple: f64, attenuation: f64 };
const promises = [_]Promise{
    .{ .quality = ac.ACRS_FAST, .pass = 0.80, .ripple = 0.003, .attenuation = 70 },
    .{ .quality = ac.ACRS_GOOD, .pass = 0.90, .ripple = 0.0001, .attenuation = 100 },
    .{ .quality = ac.ACRS_BEST, .pass = 0.95, .ripple = 0.0001, .attenuation = 120 },
};

/// Tones at `fractions` of the input's half through `rate` to `to_rate`:
/// each one's gain within the ripple where it is in the passband, and what
/// is left beside it - the image going up - or, above the output's half,
/// all of it - what folds back going down - below the attenuation.
fn expectBand(acb: *AudioCodecBase, promise: Promise, rate: u32, to_rate: u32, fractions: []const f64) !void {
    const resampler = try open(acb, .{ .rate = rate, .to_rate = to_rate, .quality = promise.quality });
    defer acb.CloseResampler(resampler);
    const info = infoOf(acb, resampler);
    const low: f64 = @floatFromInt(@min(rate, to_rate));
    try testing.expectEqual(@as(u32, @intFromFloat(promise.pass * low / 2.0)), info.passband);
    try testing.expectEqual(@as(u32, @intFromFloat(low / 2.0)), info.stopband);
    const n_out: usize = 4096;
    const edge: usize = 2 * info.taps * to_rate / rate + 16;
    const n_in: usize = (n_out + 2 * edge) * rate / to_rate + 16;
    const amplitude = 0.5;
    for (fractions) |fraction| {
        const frequency = fraction * @as(f64, @floatFromInt(rate)) / 2.0;
        const in = try tone(frequency, rate, n_in, amplitude);
        defer allocator.free(in);
        const out = try convert(acb, resampler, f32, in, 1, .{});
        defer allocator.free(out);
        const middle = out[edge .. edge + n_out];
        if (frequency > @as(f64, @floatFromInt(to_rate)) / 2.0) {
            var energy: f64 = 0;
            for (middle) |sample| energy += @as(f64, sample) * sample;
            const level = db(@sqrt(energy / @as(f64, @floatFromInt(n_out))) * std.math.sqrt2 / amplitude);
            if (level > -promise.attenuation) std.debug.print("{d} -> {d} q{d}: {d:.0} Hz comes through at {d:.1} dB\n", .{ rate, to_rate, promise.quality, frequency, level });
            try testing.expect(level < -promise.attenuation);
            continue;
        }
        const found = fit(middle, frequency, to_rate);
        if (frequency <= promise.pass * low / 2.0) {
            const gain = db(found.amplitude / amplitude);
            if (@abs(gain) > promise.ripple) std.debug.print("{d} -> {d} q{d}: {d:.0} Hz at {d:.6} dB\n", .{ rate, to_rate, promise.quality, frequency, gain });
            try testing.expect(@abs(gain) <= promise.ripple);
        }
        const rest = db(found.rest * std.math.sqrt2 / amplitude);
        if (rest > -promise.attenuation) std.debug.print("{d} -> {d} q{d}: {d:.0} Hz leaves {d:.1} dB\n", .{ rate, to_rate, promise.quality, frequency, rest });
        try testing.expect(rest < -promise.attenuation);
    }
}

test "each quality: flat in its passband, and nothing above the lower half louder than it says" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    for (promises) |promise| {
        // Going up: the passband, then tones to the top of the input's
        // band, whose images lie above it.
        const pass_up = [_]f64{ 0.01, 0.2, 0.5, 0.75, promise.pass, (1.0 + promise.pass) / 2.0, 0.999 };
        try expectBand(acb, promise, 44100, 48000, &pass_up);
        // Going down: the passband as a share of the input's half, then
        // tones between the output's half and the input's.
        const edge_down = promise.pass * 44100.0 / 48000.0;
        const down = [_]f64{ 0.01, 0.4, edge_down, 44100.0 / 48000.0 + 0.002, 0.95, 0.999 };
        try expectBand(acb, promise, 48000, 44100, &down);
    }
    // Ratios of more rows than a quality keeps: 22.05 into 48 kHz is 320,
    // 44.1 into 47.999 kHz 47999, 11.025 into 48 kHz 640.
    const top = [_]f64{ 0.3, 0.9, 0.97, 0.999 };
    try expectBand(acb, promises[0], 11025, 48000, &top);
    try expectBand(acb, promises[1], 22050, 48000, &top);
    try expectBand(acb, promises[2], 44100, 47999, &top);
    // An integer ratio down, and one up.
    try expectBand(acb, promises[1], 48000, 16000, &[_]f64{ 0.1, 0.3, 0.34, 0.5, 0.9 });
    try expectBand(acb, promises[1], 16000, 48000, &[_]f64{ 0.1, 0.9, 0.999 });
}

test "a tone above the lower half comes out of 16 bits as silence" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    // The tone in floats, at full scale: a tone in 16 bits brings its own
    // rounding noise, spread over the whole band and so mostly within
    // the passband, where it is kept.
    const resampler = try open(acb, .{ .rate = 48000, .to_rate = 44100, .form = ac.ACFORM_F32, .to_form = ac.ACFORM_S16 });
    defer acb.CloseResampler(resampler);
    const taps = infoOf(acb, resampler).taps;
    for ([_]f64{ 22100, 22500, 23000, 23500, 23990 }) |frequency| {
        const length = 8192;
        const in = try allocator.alloc(f32, length);
        defer allocator.free(in);
        const step = 2.0 * std.math.pi * frequency / 48000.0;
        for (in, 0..) |*sample, index| sample.* = @floatCast(@sin(step * @as(f64, @floatFromInt(index))));
        const out = try convert(acb, resampler, i16, in, 1, .{});
        defer allocator.free(out);
        // Past the start and before the end, where the tone begins and
        // stops dead: every sample 0.
        for (out[taps .. out.len - taps]) |sample| try testing.expectEqual(@as(i16, 0), sample);
    }
}

test "the frames out are the same however the sound is handed in" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    const frames = 12000;
    const noise = try allocator.alloc(i16, 2 * frames);
    defer allocator.free(noise);
    var seed: u32 = 0x5EED;
    for (noise) |*sample| {
        seed = seed *% 1664525 +% 1013904223;
        sample.* = @bitCast(@as(u16, @truncate(seed >> 16)));
    }
    const cases = [_]Options{
        .{ .rate = 44100, .to_rate = 48000, .channels = 2, .form = ac.ACFORM_S16 },
        .{ .rate = 48000, .to_rate = 44100, .channels = 2, .form = ac.ACFORM_S16 },
        .{ .rate = 22050, .to_rate = 48000, .channels = 2, .form = ac.ACFORM_S16 },
        .{ .rate = 48000, .to_rate = 16000, .channels = 2, .form = ac.ACFORM_S16, .quality = ac.ACRS_BEST },
        .{ .rate = 44100, .to_rate = 47999, .channels = 2, .form = ac.ACFORM_S16, .quality = ac.ACRS_FAST },
    };
    const feeds = [_]Feed{
        .{ .block = 10000, .room = 8192 },
        .{ .block = 1, .room = 8192 },
        .{ .block = 8192, .room = 1 },
        .{ .block = 0, .room = 0, .seed = 7 },
        .{ .block = 0, .room = 0, .seed = 99 },
    };
    for (cases) |case| {
        const resampler = try open(acb, case);
        defer acb.CloseResampler(resampler);
        const whole = try convert(acb, resampler, i16, noise, 2, feeds[0]);
        defer allocator.free(whole);
        try testing.expectEqual((@as(usize, frames) * case.to_rate + case.rate - 1) / case.rate, whole.len / 2);
        for (feeds[1..]) |feed| {
            const pieces = try convert(acb, resampler, i16, noise, 2, feed);
            defer allocator.free(pieces);
            try testing.expectEqualSlices(i16, whole, pieces);
        }
    }
}

test "a call makes no more than its frames make, and with that room takes them all" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    for ([_][2]u32{ .{ 44100, 48000 }, .{ 48000, 44100 }, .{ 11025, 48000 }, .{ 48000, 8000 } }) |rates| {
        const resampler = try open(acb, .{ .rate = rates[0], .to_rate = rates[1], .form = ac.ACFORM_S16 });
        defer acb.CloseResampler(resampler);
        const info = infoOf(acb, resampler);
        var in: [3000]i16 = @splat(1000);
        var out: [20000]i16 = undefined;
        var seed: u32 = rates[0];
        var total_in: u64 = 0;
        var total_out: u64 = 0;
        for (0..200) |_| {
            const block = draw(0, &seed);
            const room: u32 = @intCast(@as(u64, block) * rates[1] / rates[0] + 1);
            var frames = block;
            const made = acb.Resample(resampler, &in, &frames, &out, room);
            try testing.expectEqual(block, frames);
            try testing.expect(made <= room);
            total_in += frames;
            total_out += made;
        }
        const now = infoOf(acb, resampler);
        try testing.expectEqual(total_in, now.frames_in);
        try testing.expectEqual(total_out, now.frames_out);
        // The end: no more than the latency's frames make.
        const tail_room: u32 = @intCast(@as(u64, info.latency) * rates[1] / rates[0] + 1);
        var frames: u32 = 77;
        const tail = acb.Resample(resampler, null, &frames, &out, tail_room);
        try testing.expectEqual(@as(u32, 0), frames);
        try testing.expectEqual((total_in * rates[1] + rates[0] - 1) / rates[0], total_out + tail);
        // And the next call with null, on a sound with nothing in it.
        try testing.expectEqual(@as(u32, 0), acb.Resample(resampler, null, &frames, &out, tail_room));
        _ = &in;
    }
}

test "frame 0 out is frame 0 in, the latency is half the filter, and the end lets out every frame" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    const resampler = try open(acb, .{ .rate = 44100, .to_rate = 48000 });
    defer acb.CloseResampler(resampler);
    const info = infoOf(acb, resampler);
    try testing.expectEqual(@as(u32, 44100), info.rate);
    try testing.expectEqual(@as(u32, 48000), info.to_rate);
    try testing.expectEqual(@as(u32, 1), info.channels);
    try testing.expectEqual(ac.ACFORM_F32, info.form);
    try testing.expectEqual(ac.ACFORM_F32, info.to_form);
    try testing.expectEqual(ac.ACRS_GOOD, info.quality);
    try testing.expectEqual(@as(u32, 19845), info.passband);
    try testing.expectEqual(@as(u32, 22050), info.stopband);
    try testing.expectEqual(@as(u32, 100), info.attenuation);
    try testing.expectEqual(@as(u32, 144), info.taps);
    try testing.expectEqual(@as(u32, 72), info.latency);
    try testing.expect(info.memory > 144 * 160 * 4);

    // An impulse at frame 441 in, 3 * 147, is at frame 480 out, 3 * 160:
    // the frames out around it the same on either side.
    var in: [1000]f32 = @splat(0);
    in[441] = 1.0;
    var out: [2000]f32 = undefined;
    var frames: u32 = in.len;
    const made = acb.Resample(resampler, &in, &frames, &out, out.len);
    try testing.expectEqual(@as(u32, in.len), frames);
    // What 1000 frames in make before the end: every frame whose moment
    // lies the latency before the last.
    try testing.expectEqual(@as(u32, (1000 - 72) * 160 / 147 + 1), made);
    var end_frames: u32 = 0;
    const tail = acb.Resample(resampler, null, &end_frames, @ptrCast(out[made..].ptr), @intCast(out.len - made));
    try testing.expectEqual(@as(u32, (1000 * 160 + 146) / 147), made + tail);
    var peak: usize = 0;
    for (out[0 .. made + tail], 0..) |sample, index| {
        if (sample > out[peak]) peak = index;
    }
    try testing.expectEqual(@as(usize, 480), peak);
    for (1..80) |distance| try testing.expectApproxEqAbs(out[480 - distance], out[480 + distance], 1e-6);
    // Silence before the moment the filter reaches back to.
    for (out[0 .. 480 - 80]) |sample| try testing.expectApproxEqAbs(@as(f32, 0), sample, 1e-6);
    // After the end the counts begin again.
    const after = infoOf(acb, resampler);
    try testing.expectEqual(@as(u64, 0), after.frames_in);
    try testing.expectEqual(@as(u64, 0), after.frames_out);
}

test "the end begins a new sound, and equal rates are a copy" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    const in = try tone(1000, 32000, 3000, 0.7);
    defer allocator.free(in);
    const resampler = try open(acb, .{ .rate = 32000, .to_rate = 48000 });
    defer acb.CloseResampler(resampler);
    const first = try convert(acb, resampler, f32, in, 1, .{});
    defer allocator.free(first);
    const second = try convert(acb, resampler, f32, in, 1, .{ .block = 333, .room = 77 });
    defer allocator.free(second);
    try testing.expectEqualSlices(f32, first, second);
    try testing.expectEqual(@as(usize, 4500), first.len);

    // The same rate: the frames as they came, in the form asked for, with
    // no latency, and an end that makes nothing.
    var samples: [6]i16 = .{ 0, 1, -1, 32767, -32768, 1234 };
    const same = try open(acb, .{ .rate = 44100, .to_rate = 44100, .channels = 2, .form = ac.ACFORM_S16 });
    defer acb.CloseResampler(same);
    const info = infoOf(acb, same);
    try testing.expectEqual(@as(u32, 0), info.latency);
    try testing.expectEqual(@as(u32, 0), info.taps);
    var out16: [6]i16 = undefined;
    var frames: u32 = 3;
    try testing.expectEqual(@as(u32, 3), acb.Resample(same, &samples, &frames, &out16, 3));
    try testing.expectEqualSlices(i16, &samples, &out16);
    frames = 0;
    try testing.expectEqual(@as(u32, 0), acb.Resample(same, null, &frames, &out16, 3));
    const to_float = try open(acb, .{ .rate = 44100, .to_rate = 44100, .channels = 2, .form = ac.ACFORM_S16, .to_form = ac.ACFORM_F32 });
    defer acb.CloseResampler(to_float);
    var floats: [6]f32 = undefined;
    frames = 3;
    try testing.expectEqual(@as(u32, 2), acb.Resample(to_float, &samples, &frames, &floats, 2));
    try testing.expectEqual(@as(u32, 2), frames);
    for (samples[0..4], floats[0..4]) |sample, value| try testing.expectEqual(@as(f32, @floatFromInt(sample)) / 32768.0, value);
}

test "the forms in and out, and eight channels each their own" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    // A tone in 32 bits out in 16 is the tone in 16 out in 16, to a step.
    const length = 4000;
    const in16 = try allocator.alloc(i16, length);
    defer allocator.free(in16);
    const in32 = try allocator.alloc(i32, length);
    defer allocator.free(in32);
    for (in16, in32, 0..) |*narrow, *wide_sample, index| {
        const value = 0.6 * @sin(2.0 * std.math.pi * 3000.0 * @as(f64, @floatFromInt(index)) / 44100.0);
        narrow.* = @intFromFloat(@round(value * 32768.0));
        wide_sample.* = @as(i32, narrow.*) << 16;
    }
    const from16 = try open(acb, .{ .rate = 44100, .to_rate = 48000, .form = ac.ACFORM_S16 });
    defer acb.CloseResampler(from16);
    const out16 = try convert(acb, from16, i16, in16, 1, .{});
    defer allocator.free(out16);
    const from32 = try open(acb, .{ .rate = 44100, .to_rate = 48000, .form = ac.ACFORM_S32, .to_form = ac.ACFORM_S16 });
    defer acb.CloseResampler(from32);
    const out32 = try convert(acb, from32, i16, in32, 1, .{});
    defer allocator.free(out32);
    try testing.expectEqualSlices(i16, out16, out32);
    // And out in 32 bits: the 16-bit frames out, in their top half, to
    // the 16-bit rounding.
    const to32 = try open(acb, .{ .rate = 44100, .to_rate = 48000, .form = ac.ACFORM_S16, .to_form = ac.ACFORM_S32 });
    defer acb.CloseResampler(to32);
    const wide = try convert(acb, to32, i32, in16, 1, .{});
    defer allocator.free(wide);
    for (out16, wide) |narrow, wide_sample| try testing.expect(@abs(@as(i64, narrow) * 65536 - wide_sample) <= 32768);

    // Eight channels, a tone each: each channel out is what that tone
    // makes alone, to the bit.
    const frames = 2000;
    const eight = try allocator.alloc(f32, 8 * frames);
    defer allocator.free(eight);
    var alone: [8][]f32 = undefined;
    for (0..8) |channel| {
        alone[channel] = try tone(500.0 + 1700.0 * @as(f64, @floatFromInt(channel)), 48000, frames, 0.4);
        for (0..frames) |frame| eight[frame * 8 + channel] = alone[channel][frame];
    }
    defer for (alone) |samples| allocator.free(samples);
    const many = try open(acb, .{ .rate = 48000, .to_rate = 44100, .channels = 8 });
    defer acb.CloseResampler(many);
    const out_many = try convert(acb, many, f32, eight, 8, .{ .block = 0, .room = 0, .seed = 3 });
    defer allocator.free(out_many);
    const one = try open(acb, .{ .rate = 48000, .to_rate = 44100 });
    defer acb.CloseResampler(one);
    for (0..8) |channel| {
        const out_one = try convert(acb, one, f32, alone[channel], 1, .{});
        defer allocator.free(out_one);
        try testing.expectEqual(out_many.len / 8, out_one.len);
        for (out_one, 0..) |value, frame| try testing.expectEqual(value, out_many[frame * 8 + channel]);
    }
}

test "what a resampler is not opened for" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    const refused = [_]Options{
        .{ .rate = 999, .to_rate = 48000 },
        .{ .rate = 44100, .to_rate = 768001 },
        .{ .rate = 44100, .to_rate = 48000, .channels = 0 },
        .{ .rate = 44100, .to_rate = 48000, .channels = 9 },
        .{ .rate = 44100, .to_rate = 48000, .form = 1 },
        .{ .rate = 44100, .to_rate = 48000, .to_form = 5 },
        .{ .rate = 44100, .to_rate = 48000, .quality = 3 },
    };
    for (refused) |options| {
        try testing.expectError(error.NotOpened, open(acb, options));
    }
    // No rate out given.
    var err: i32 = 0;
    try testing.expect(acb.OpenResampler(&[_]utility.TagItem{
        .{ .tag = ac.ACA_Rate, .data = 44100 },
        .{},
    }, &err) == null);
    try testing.expectEqual(ac.ACERR_UNSUPPORTED, err);
    // The ends of the range are taken.
    const lowest = try open(acb, .{ .rate = 1000, .to_rate = 768000, .channels = 8, .quality = ac.ACRS_FAST });
    acb.CloseResampler(lowest);
    acb.CloseResampler(null);
}
