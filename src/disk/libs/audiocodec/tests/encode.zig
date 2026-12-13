// SPDX-License-Identifier: MIT
//! The AAC encoder's host tests, and the helpers the Opus encoder's
//! (`opus_encode.zig`) share: the forward transform held against its
//! definition and the inverse; then signals made here - a sine, a sweep,
//! white noise, silence, clicks, two channels apart - encoded through
//! audiocodec.library into an MP4 by media.library, and decoded again by
//! the library's own decoder through the same MP4. The sound comes back
//! as many frames as went in, aligned to the frame - the priming is the
//! track's edit - and each signal's SNR is at least what the cases say,
//! at 128 kbit/s in stereo at 44.1 kHz and 64 kbit/s in mono at 48 kHz.
//! Ten seconds are coded at their bit rate to within 2 %, no packet is
//! larger than 6144 bits a channel, and every frame's elements are
//! written in the bits that were counted for them. A rate AAC has no
//! tables for is coded at the nearest it has, the sound converted to it
//! and back in step.
//!
//! With `-Daac-dump=<dir>` each file is written there as
//! `<signal>-<rate>-<channels>ch.m4a`, the samples coded as `.src.raw`
//! and the decoder's as `.raw` (signed 16-bit, the channels interleaved),
//! a table of the SNR and bit rates as `table.txt`, and of the ten
//! seconds' bit rates and the coding's speed as `rates.txt`.
//! `<dir>/music.wav`, 16-bit PCM, is coded the same way when it is there,
//! at 32, 48 and 64 kbit/s a channel, as `music-<kbit/s>.m4a`, and its
//! table is `music.txt`.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const ac = sdk.audiocodec;
const media = sdk.media;
const utility = sdk.utility;
const test_options = @import("test_options");
const suite = @import("audiocodec.zig");
const imdct = @import("../vorbis/imdct.zig");
const setup = @import("../vorbis/setup.zig");
const _encode = @import("../encode/_encode.zig");
const aac_encoder = @import("../aac/encode/encoder.zig");
const AudioCodecBase = sdk.interface.audiocodec.AudioCodecBase;
const MediaBase = sdk.interface.media.MediaBase;

const testing = std.testing;
const allocator = testing.allocator;

test {
    _ = @import("../aac/encode/writer.zig");
    _ = @import("../aac/encode/codebook.zig");
}

// --- the transform ----------------------------------------------------------------

test "the forward MDCT is its sum, and the inverse after it gives the signal back" {
    const kexec = @import("host_rom").exec;
    try kexec.setUp();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const pool = sys.CreatePool(exec.MEMF_ANY | exec.MEMF_CLEAR, 16 * 1024, 4 * 1024) orelse return error.NoMemory;
    defer sys.DeletePool(pool);

    for ([_]u32{ 256, 2048 }) |n| {
        var transform: imdct.Transform = undefined;
        try testing.expect(imdct.init(sys, pool, n, &transform));
        const samples = try allocator.alloc(f32, 2 * n);
        defer allocator.free(samples);
        const spectrum = try allocator.alloc(f32, n);
        defer allocator.free(spectrum);
        var seed: u32 = 0x5EED_0000 + n;
        for (samples) |*sample| sample.* = noise(&seed);

        // X[k] = sum of x[i] cos(2 pi / n (i + 1/2 + n/4)(k + 1/2)).
        imdct.forward(&transform, samples.ptr, spectrum.ptr);
        const half = n / 2;
        const size: f64 = @floatFromInt(n);
        for (0..half) |k| {
            var sum: f64 = 0;
            for (0..n) |i| {
                const phase = 2.0 * std.math.pi / size * (@as(f64, @floatFromInt(i)) + 0.5 + size / 4.0) * (@as(f64, @floatFromInt(k)) + 0.5);
                sum += samples[i] * @cos(phase);
            }
            try testing.expectApproxEqAbs(sum, spectrum[k], 1e-3 * @sqrt(size));
        }

        // Blocks half over one another, windowed by sine both ways and
        // added: where two overlap the sum is the signal, times n / 4
        // from the unnormalised pair - which AAC's 2 and 2/N make 1.
        const window = try allocator.alloc(f32, n);
        defer allocator.free(window);
        for (window, 0..) |*weight, i| weight.* = @floatCast(@sin(std.math.pi / size * (@as(f64, @floatFromInt(i)) + 0.5)));
        const block = try allocator.alloc(f32, n);
        defer allocator.free(block);
        const added = try allocator.alloc(f32, 2 * n);
        defer allocator.free(added);
        @memset(added, 0);
        for (0..3) |b| {
            const start = b * half;
            if (start + n > 2 * n) break;
            for (0..n) |i| block[i] = samples[start + i] * window[i];
            imdct.forward(&transform, block.ptr, spectrum.ptr);
            @memcpy(block[0..half], spectrum[0..half]);
            imdct.inverse(&transform, block.ptr);
            for (0..n) |i| added[start + i] += block[i] * window[i];
        }
        for (half..n + half) |i| try testing.expectApproxEqAbs(samples[i] * size / 4.0, added[i], 1e-3 * size);
    }
}

/// A sample of white noise in -1 to 1.
pub fn noise(seed: *u32) f32 {
    seed.* = seed.* *% 1664525 +% 1013904223;
    return @as(f32, @floatFromInt(@as(i32, @bitCast(seed.*)))) / 2147483648.0;
}

// --- the signals ------------------------------------------------------------------

pub const Signal = enum { sine, sweep, noise, silence, clicks, stereo, vowel };

/// One section of a two-pole resonator at `frequency`, `bandwidth` wide,
/// its gain at DC about 1.
fn resonate(state: *[2]f64, x: f64, frequency: f64, bandwidth: f64, hertz: f64) f64 {
    const r = @exp(-std.math.pi * bandwidth / hertz);
    const theta = 2.0 * std.math.pi * frequency / hertz;
    const y = (1.0 - r) * x + 2.0 * r * @cos(theta) * state[0] - r * r * state[1];
    state[1] = state[0];
    state[0] = y;
    return y;
}

/// `frames` frames of `signal` in `channels` channels at `rate`.
pub fn make(signal: Signal, rate: u32, channels: u32, frames: usize) ![]i16 {
    const samples = try allocator.alloc(i16, frames * channels);
    const hertz: f64 = @floatFromInt(rate);
    var seed: u32 = 0x00AA_C0DE;
    var glottis: f64 = 0;
    var formant1: [2]f64 = .{ 0, 0 };
    var formant2: [2]f64 = .{ 0, 0 };
    for (0..frames) |n| {
        const time = @as(f64, @floatFromInt(n)) / hertz;
        // The stereo signal's noise is the same on both sides.
        const shared: f64 = if (signal == .stereo) 2500.0 * noise(&seed) else 0;
        // A voice's vowel: pulses at a pitch gliding between 110 and
        // 170 Hz through two formants (700 and 1220 Hz), in syllables of
        // 0.25 s with 0.1 s between, over a breath of noise.
        const voice: f64 = if (signal == .vowel) vowel: {
            glottis += (140.0 + 30.0 * @sin(2.0 * std.math.pi * 0.7 * time)) / hertz;
            var pulse: f64 = 0;
            if (glottis >= 1.0) {
                glottis -= 1.0;
                pulse = 1.0;
            }
            const sounding = @mod(time, 0.35) < 0.25;
            const excitation = (if (sounding) pulse else 0) + 0.002 * noise(&seed);
            const shaped = resonate(&formant2, resonate(&formant1, excitation, 700, 90, hertz), 1220, 110, hertz);
            break :vowel 4.5e5 * shaped;
        } else 0;
        for (0..channels) |ch| {
            const side: f64 = @floatFromInt(ch);
            const value: f64 = switch (signal) {
                .sine => 16000.0 * @sin(2.0 * std.math.pi * 1000.0 * time + 0.3 * side) * (1.0 - 0.3 * side),
                .sweep => sweep: {
                    // 50 Hz to 16 kHz, rising exponentially, over the whole.
                    const length = @as(f64, @floatFromInt(frames)) / hertz;
                    const rise = @log(16000.0 / 50.0);
                    const phase = 2.0 * std.math.pi * 50.0 * length / rise * (@exp(rise * time / length) - 1.0);
                    break :sweep 12000.0 * @sin(phase + 0.5 * side);
                },
                .noise => 8000.0 * noise(&seed),
                .silence => 0,
                .clicks => click: {
                    // Every 0.1 s a 2 kHz tone that starts at once and
                    // dies away in some 10 ms, on silence: an attack.
                    const into = n % (rate / 10);
                    const since = @as(f64, @floatFromInt(into)) / hertz;
                    if (since >= 0.03) break :click 0;
                    break :click 24000.0 * @exp(-since / 0.003) * @sin(2.0 * std.math.pi * 2000.0 * since) * (1.0 - 0.4 * side);
                },
                .stereo => apart: {
                    // A tone each side, over a noise the sides share.
                    const tone: f64 = if (ch == 0) 440.0 else 660.0;
                    break :apart 9000.0 * @sin(2.0 * std.math.pi * tone * time) + shared;
                },
                // The voice to the left of the middle, a tone of its own
                // on the right.
                .vowel => voice * (1.0 - 0.4 * side) + side * 1500.0 * @sin(2.0 * std.math.pi * 330.0 * time),
            };
            samples[n * channels + ch] = @intFromFloat(@round(@max(-32768.0, @min(32767.0, value))));
        }
    }
    return samples;
}

// --- coding and decoding ----------------------------------------------------------

/// What a file's coding came to.
pub const Coded = struct {
    packets: u32 = 0,
    bytes: u64 = 0,
    largest: u32 = 0,
    miscounted: u32 = 0,
    info: ac.AudioEncoderInfo = .{},
};

/// `samples` coded as AAC into an MP4 at `name` on the rig's disk - a
/// Matroska file when the name ends in `.mka` - handed in in pieces of
/// `piece` frames.
fn encodeFile(rig: *suite.Rig, name: [*:0]const u8, samples: []const i16, rate: u32, channels: u32, bitrate: u32, piece: u32) !Coded {
    return encodeFileWith(rig, name, samples, &[_]utility.TagItem{
        .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_AAC },
        .{ .tag = ac.ACA_Rate, .data = rate },
        .{ .tag = ac.ACA_Channels, .data = channels },
        .{ .tag = ac.ACA_BitRate, .data = bitrate },
        .{},
    }, piece);
}

/// The kind of file a name says: `.mka` Matroska, `.webm` a WebM, `.opus`
/// Ogg Opus, any other an MP4.
fn kindOf(name: []const u8) u32 {
    if (std.mem.endsWith(u8, name, ".mka")) return media.MEDIA_MKV;
    if (std.mem.endsWith(u8, name, ".webm")) return media.MEDIA_WEBM;
    if (std.mem.endsWith(u8, name, ".opus")) return media.MEDIA_OGG;
    return media.MEDIA_MP4;
}

/// `samples` coded by the encoder `tags` open into a file at `name`, as
/// `encodeFile` codes them, titled "Coded": every packet's time and
/// number checked on the way.
pub fn encodeFileWith(rig: *suite.Rig, name: [*:0]const u8, samples: []const i16, tags: []const utility.TagItem, piece: u32) !Coded {
    const acb = rig.acb;
    const mb: *MediaBase = @ptrCast(rig.sysLib().OpenLibrary(media.MEDIANAME, 1) orelse return error.NoMedia);
    defer rig.sysLib().CloseLibrary(mb.lib());
    var err: i32 = 0;
    const encoder = acb.OpenAudioEncoder(tags.ptr, &err) orelse {
        std.debug.print("OpenAudioEncoder: {d}\n", .{err});
        return error.NoEncoder;
    };
    defer acb.CloseAudioEncoder(encoder);
    var coded: Coded = .{};
    acb.GetAudioEncoderInfo(encoder, &coded.info);
    const info = &coded.info;

    var opened: i32 = 0;
    const writer = mb.OpenMediaWriter(&[_]utility.TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr(name) },
        .{ .tag = media.MDA_Kind, .data = kindOf(std.mem.span(name)) },
        .{ .tag = media.MDA_Title, .data = @intFromPtr("Coded") },
        .{},
    }, &opened) orelse return error.NoWriter;
    const channels = info.channels;
    const frames = samples.len / channels;
    // The sound's length at the rate it is coded at: the samples' own
    // (`ACA_Rate`), or the one they are converted to, rounded up.
    const rate_in: u64 = for (tags) |tag| {
        if (tag.tag == ac.ACA_Rate) break tag.data;
    } else info.rate;
    const length = (@as(u64, frames) * info.rate + rate_in - 1) / rate_in;
    const track: media.MediaTrack = .{
        .kind = media.MTRACK_AUDIO,
        .codec = if (info.codec == ac.ACODEC_OPUS) media.MCODEC_OPUS else media.MCODEC_AAC,
        .timescale = info.rate,
        .rate = info.rate,
        .channels = info.channels,
        .bitrate = info.bitrate,
        .max_packet = info.max_packet,
        .delay = info.delay,
        .length = length,
        .config = info.config,
        .config_size = info.config_size,
    };
    const number = mb.AddMediaTrack(writer, &track);
    try testing.expect(number >= 0);

    var at: usize = 0;
    var packet: media.MediaPacket = .{};
    while (true) {
        const left: u32 = @intCast(frames - at);
        const took = acb.EncodeAudio(encoder, if (left == 0) null else samples[at * channels ..].ptr, @min(left, piece));
        try testing.expect(took >= 0);
        at += @intCast(took);
        while (true) {
            const got = acb.ReceiveAudioPacket(encoder, &packet);
            if (got == ac.ACERR_NEED_DATA or got == ac.ACERR_END) break;
            try testing.expectEqual(ac.ACERR_OK, got);
            // Each packet's time is where its frames begin, the priming
            // before the first sample.
            const begins = @as(i64, coded.packets) * info.frame_size - info.delay;
            try testing.expectEqual(@divFloor(begins * 1_000_000, info.rate), packet.pts);
            try testing.expectEqual(coded.packets, packet.index);
            try testing.expectEqual(media.MPKT_KEY, packet.flags);
            coded.packets += 1;
            coded.bytes += packet.size;
            coded.largest = @max(coded.largest, packet.size);
            try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, @intCast(number), &packet));
        }
        if (left == 0) break;
    }
    // Ended: nothing more taken, nothing more handed out.
    try testing.expectEqual(@as(i32, 0), acb.EncodeAudio(encoder, samples.ptr, 1));
    try testing.expectEqual(ac.ACERR_END, acb.ReceiveAudioPacket(encoder, &packet));
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));

    if (info.codec == ac.ACODEC_AAC) {
        const own = _encode.encoderOf(encoder);
        const state: *aac_encoder.AacEncoder = @ptrCast(@alignCast(own.coder.state.?));
        coded.miscounted = state.miscounted;
    }
    return coded;
}

/// The file at `name` says it lasts as long as its sound, to the
/// millisecond: what is presented, not the frames priming and padding add.
pub fn expectDuration(rig: *suite.Rig, name: [*:0]const u8, frames: usize, rate: u32) !void {
    const duration = try durationOf(rig, name);
    const wanted: u64 = @as(u64, frames) * 1_000_000 / rate;
    try testing.expect(duration + 1000 >= wanted and duration <= wanted + 1000);
}

/// How long media.library says the file at `name` lasts, in microseconds.
pub fn durationOf(rig: *suite.Rig, name: [*:0]const u8) !u64 {
    const mb: *MediaBase = @ptrCast(rig.sysLib().OpenLibrary(media.MEDIANAME, 1) orelse return error.NoMedia);
    defer rig.sysLib().CloseLibrary(mb.lib());
    var err: i32 = 0;
    const file = mb.OpenMedia(&[_]utility.TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr(name) },
        .{},
    }, &err) orelse return error.NoFile;
    defer mb.CloseMedia(file);
    var info: media.MediaInfo = .{};
    mb.GetMediaInfo(file, &info);
    return info.duration;
}

/// The file at `name` decoded by the library: every frame, into memory of
/// the test's.
fn decodeFile(rig: *suite.Rig, name: [*:0]const u8, channels: u32) ![]i16 {
    return decodeFileOf(rig, name, ac.ACODEC_AAC, channels);
}

/// The same, of a file whose sound is `codec`.
pub fn decodeFileOf(rig: *suite.Rig, name: [*:0]const u8, codec: u32, channels: u32) ![]i16 {
    const acb = rig.acb;
    var err: i32 = 0;
    const stream = acb.OpenAudioStream(&[_]utility.TagItem{
        .{ .tag = ac.ACA_Name, .data = @intFromPtr(name) },
        .{},
    }, &err) orelse {
        std.debug.print("OpenAudioStream: {d}\n", .{err});
        return error.NoStream;
    };
    defer acb.CloseAudioStream(stream);
    var info: ac.AudioStreamInfo = .{};
    acb.GetAudioStreamInfo(stream, &info);
    try testing.expectEqual(codec, info.codec);
    try testing.expectEqual(channels, info.channels);
    var decoded: std.ArrayList(i16) = .empty;
    errdefer decoded.deinit(allocator);
    var buffer: [2048 * 2]i16 = undefined;
    while (true) {
        const got = acb.DecodeAudio(stream, &buffer, 2048);
        try testing.expect(got >= 0);
        if (got == 0) break;
        try decoded.appendSlice(allocator, buffer[0 .. @as(usize, @intCast(got)) * channels]);
    }
    return decoded.toOwnedSlice(allocator);
}

/// The signal over the noise the coding added, in dB, over every sample.
pub fn snr(original: []const i16, decoded: []const i16) f64 {
    var signal: f64 = 0;
    var error_power: f64 = 0;
    for (original, decoded) |want, got| {
        const value: f64 = @floatFromInt(want);
        const difference = value - @as(f64, @floatFromInt(got));
        signal += value * value;
        error_power += difference * difference;
    }
    if (error_power == 0) return 200;
    return 10.0 * @log10(signal / error_power);
}

/// The shift of `decoded` against `original` within 200 frames that
/// matches it best, on the first channel.
pub fn lag(original: []const i16, decoded: []const i16, channels: usize) i32 {
    var best: f64 = -std.math.inf(f64);
    var best_lag: i32 = 0;
    const frames = original.len / channels;
    var shift: i32 = -200;
    while (shift <= 200) : (shift += 1) {
        var sum: f64 = 0;
        for (200..frames - 200) |n| {
            const other: usize = @intCast(@as(i64, @intCast(n)) + shift);
            sum += @as(f64, @floatFromInt(original[n * channels])) * @as(f64, @floatFromInt(decoded[other * channels]));
        }
        if (sum > best) {
            best = sum;
            best_lag = shift;
        }
    }
    return best_lag;
}

/// What a case is held to.
const Case = struct {
    signal: Signal,
    /// The least SNR, in dB.
    least: f64,
};

/// A configuration the cases are coded in.
const Setting = struct {
    rate: u32,
    channels: u32,
    bitrate: u32,
    seconds: f64,
    cases: []const Case,
};

fn runSetting(rig: *suite.Rig, setting: *const Setting, table: *std.ArrayList(u8)) !void {
    const frames: usize = @intFromFloat(setting.seconds * @as(f64, @floatFromInt(setting.rate)));
    for (setting.cases) |case| {
        const samples = try make(case.signal, setting.rate, setting.channels, frames);
        defer allocator.free(samples);
        var name_buffer: [64]u8 = undefined;
        const name = try std.fmt.bufPrintZ(&name_buffer, "WORK:{s}-{d}-{d}ch.m4a", .{ @tagName(case.signal), setting.rate, setting.channels });
        // Pieces of an odd size: the encoder gathers them into packets.
        const coded = try encodeFile(rig, name, samples, setting.rate, setting.channels, setting.bitrate, 999);
        const decoded = try decodeFile(rig, name, setting.channels);
        defer allocator.free(decoded);
        try testing.expectEqual(samples.len, decoded.len);
        try expectDuration(rig, name, frames, setting.rate);
        try testing.expectEqual(@as(u32, 0), coded.miscounted);
        try testing.expect(coded.largest * 8 <= 6144 * setting.channels);
        try testing.expectEqual(@as(u32, @intCast((frames + 1023) / 1024 + 1)), coded.packets);
        const quality = snr(samples, decoded);
        const shift: i32 = if (case.signal == .noise or case.signal == .stereo) lag(samples, decoded, setting.channels) else 0;
        const bits_second = @as(f64, @floatFromInt(coded.bytes * 8)) * @as(f64, @floatFromInt(setting.rate)) / @as(f64, @floatFromInt(frames));
        const line = try std.fmt.allocPrint(allocator, "{s} {d} Hz {d} ch {d} bit/s: SNR {d:.2} dB (least {d:.0}), {d:.0} bit/s, largest packet {d} bytes, lag {d}\n", .{
            @tagName(case.signal), setting.rate, setting.channels, setting.bitrate, quality, case.least, bits_second, coded.largest, shift,
        });
        defer allocator.free(line);
        try table.appendSlice(allocator, line);
        if (test_options.aac_dump.len > 0) try dump(rig, name, samples, decoded);
        try testing.expectEqual(@as(i32, 0), shift);
        if (case.signal == .silence) {
            for (decoded) |sample| try testing.expect(sample == 0);
        } else {
            try testing.expect(quality >= case.least);
        }
        try testing.expect(rig.dosLib().DeleteFile(name));
    }
}

/// The file, the samples coded and the decoder's written for
/// `-Daac-dump`.
fn dump(rig: *suite.Rig, name: [*:0]const u8, samples: []const i16, decoded: []const i16) !void {
    const io = testing.io;
    const directory = std.Io.Dir.cwd();
    const plain = std.mem.span(name)["WORK:".len..];
    const file = try readDisk(rig, name);
    defer allocator.free(file);
    const file_path = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ test_options.aac_dump, plain });
    defer allocator.free(file_path);
    try directory.writeFile(io, .{ .sub_path = file_path, .data = file });
    const stem = plain[0 .. plain.len - ".m4a".len];
    const source_path = try std.fmt.allocPrint(allocator, "{s}/{s}.src.raw", .{ test_options.aac_dump, stem });
    defer allocator.free(source_path);
    try directory.writeFile(io, .{ .sub_path = source_path, .data = std.mem.sliceAsBytes(samples) });
    const decoded_path = try std.fmt.allocPrint(allocator, "{s}/{s}.raw", .{ test_options.aac_dump, stem });
    defer allocator.free(decoded_path);
    try directory.writeFile(io, .{ .sub_path = decoded_path, .data = std.mem.sliceAsBytes(decoded) });
}

/// A file of the rig's disk, whole.
pub fn readDisk(rig: *suite.Rig, name: [*:0]const u8) ![]u8 {
    const dl = rig.dosLib();
    const handle = dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    defer _ = dl.Close(handle);
    var bytes: std.ArrayList(u8) = .empty;
    errdefer bytes.deinit(allocator);
    var buffer: [8192]u8 = undefined;
    while (true) {
        const got = dl.Read(handle, &buffer, buffer.len);
        if (got <= 0) break;
        try bytes.appendSlice(allocator, buffer[0..@intCast(got)]);
    }
    return bytes.toOwnedSlice(allocator);
}

test "signals coded into an MP4 and decoded again: every frame back, aligned, at their SNR" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});

    var table: std.ArrayList(u8) = .empty;
    defer table.deinit(allocator);
    // Each about 3 dB below what it comes to. White noise is coded at
    // its thresholds, which noise masks at a few dB.
    const stereo_cases = [_]Case{
        .{ .signal = .sine, .least = 48 },
        .{ .signal = .sweep, .least = 37 },
        .{ .signal = .noise, .least = 2.5 },
        .{ .signal = .silence, .least = 0 },
        .{ .signal = .clicks, .least = 38 },
        .{ .signal = .stereo, .least = 14 },
    };
    const mono_cases = [_]Case{
        .{ .signal = .sine, .least = 44 },
        .{ .signal = .sweep, .least = 45 },
        .{ .signal = .noise, .least = 2 },
        .{ .signal = .silence, .least = 0 },
        .{ .signal = .clicks, .least = 35 },
    };
    const settings = [_]Setting{
        .{ .rate = 44100, .channels = 2, .bitrate = 128000, .seconds = 1.5, .cases = &stereo_cases },
        .{ .rate = 48000, .channels = 1, .bitrate = 64000, .seconds = 1.5, .cases = &mono_cases },
    };
    for (&settings) |*setting| try runSetting(&rig, setting, &table);
    if (test_options.aac_dump.len > 0) {
        const path = try std.fmt.allocPrint(allocator, "{s}/table.txt", .{test_options.aac_dump});
        defer allocator.free(path);
        try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = path, .data = table.items });
    }
}

test "what is encoded: the kinds the modules say, and what an AAC encoder refuses and says of itself" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const acb = rig.acb;

    var kinds: u32 = 0;
    try testing.expectEqual(@as(u32, 1), acb.GetAudioStreamAttrs(null, &[_]utility.TagItem{
        .{ .tag = ac.ACA_Encoders, .data = @intFromPtr(&kinds) },
        .{},
    }));
    try testing.expectEqual(@as(u32, 1) << @intCast(ac.ACODEC_AAC) | @as(u32, 1) << @intCast(ac.ACODEC_OPUS), kinds);

    // A kind no module encodes, channels AAC's module does not code,
    // rates the resampler does not convert from: refused, and nothing
    // left behind.
    const refused = [_][3]u32{
        .{ ac.ACODEC_MP3, 44100, 2 },
        .{ ac.ACODEC_UNKNOWN, 44100, 2 },
        .{ ac.ACODEC_AAC, 500, 2 },
        .{ ac.ACODEC_AAC, 800000, 2 },
        .{ ac.ACODEC_AAC, 48000, 3 },
        .{ ac.ACODEC_AAC, 48000, 0 },
    };
    for (refused) |asked| {
        var err: i32 = 0;
        try testing.expect(acb.OpenAudioEncoder(&[_]utility.TagItem{
            .{ .tag = ac.ACA_Codec, .data = asked[0] },
            .{ .tag = ac.ACA_Rate, .data = asked[1] },
            .{ .tag = ac.ACA_Channels, .data = asked[2] },
            .{},
        }, &err) == null);
        try testing.expectEqual(ac.ACERR_UNSUPPORTED, err);
    }

    // Every rate the band tables have; the bit rate held to what a frame
    // can take; the AudioSpecificConfig.
    const rates = [_]u32{ 96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350 };
    for (rates, 0..) |rate, index| {
        for ([_]u32{ 1, 2 }) |channels| {
            var err: i32 = 0;
            const encoder = acb.OpenAudioEncoder(&[_]utility.TagItem{
                .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_AAC },
                .{ .tag = ac.ACA_Rate, .data = rate },
                .{ .tag = ac.ACA_Channels, .data = channels },
                .{ .tag = ac.ACA_BitRate, .data = 1_000_000 },
                .{},
            }, &err) orelse return error.NoEncoder;
            defer acb.CloseAudioEncoder(encoder);
            var info: ac.AudioEncoderInfo = .{};
            acb.GetAudioEncoderInfo(encoder, &info);
            try testing.expectEqual(ac.ACODEC_AAC, info.codec);
            try testing.expectEqual(rate, info.rate);
            try testing.expectEqual(channels, info.channels);
            try testing.expectEqual(@as(u32, 1024), info.frame_size);
            try testing.expectEqual(@as(u32, 1024), info.delay);
            try testing.expectEqual(768 * channels, info.max_packet);
            const most: u32 = @intCast(@as(u64, 6144) * rate / 1024 * channels);
            try testing.expectEqual(@min(most, 1_000_000), info.bitrate);
            try testing.expectEqual(@as(u32, 2), info.config_size);
            const config = info.config.?;
            const word = @as(u32, config[0]) << 8 | config[1];
            try testing.expectEqual(@as(u32, 2), word >> 11);
            try testing.expectEqual(@as(u32, @intCast(index)), word >> 7 & 15);
            try testing.expectEqual(channels, word >> 3 & 15);
            try testing.expectEqual(@as(u32, 0), word & 7);
        }
    }

    // A rate the tables do not have: coded at the nearest, the higher of
    // two as near, which the encoder and its setup say.
    const nearest = [_][2]u32{
        .{ 44000, 44100 }, .{ 12345, 12000 }, .{ 192000, 96000 }, .{ 768000, 96000 },
        .{ 1000, 7350 },   .{ 46050, 48000 }, .{ 9512, 8000 },    .{ 9513, 11025 },
    };
    for (nearest) |asked| {
        var err: i32 = 0;
        const encoder = acb.OpenAudioEncoder(&[_]utility.TagItem{
            .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_AAC },
            .{ .tag = ac.ACA_Rate, .data = asked[0] },
            .{ .tag = ac.ACA_Channels, .data = 1 },
            .{},
        }, &err) orelse return error.NoEncoder;
        defer acb.CloseAudioEncoder(encoder);
        var info: ac.AudioEncoderInfo = .{};
        acb.GetAudioEncoderInfo(encoder, &info);
        try testing.expectEqual(asked[1], info.rate);
        const index = std.mem.indexOfScalar(u32, &rates, asked[1]).?;
        const config = info.config.?;
        const word = @as(u32, config[0]) << 8 | config[1];
        try testing.expectEqual(@as(u32, @intCast(index)), word >> 7 & 15);
    }

    // The module's own choice: 44.1 kHz in stereo, 64 kbit/s a channel.
    var err: i32 = 0;
    const chosen = acb.OpenAudioEncoder(&[_]utility.TagItem{
        .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_AAC },
        .{},
    }, &err) orelse return error.NoEncoder;
    var info: ac.AudioEncoderInfo = .{};
    acb.GetAudioEncoderInfo(chosen, &info);
    try testing.expectEqual(@as(u32, 44100), info.rate);
    try testing.expectEqual(@as(u32, 2), info.channels);
    try testing.expectEqual(@as(u32, 128000), info.bitrate);
    // Samples handed in up to a packet's frames, then none until it is
    // received; closed with them in it, they are dropped.
    const quiet: [2 * 1500]i16 = @splat(0);
    try testing.expectEqual(@as(i32, 1024), acb.EncodeAudio(chosen, &quiet, 1500));
    try testing.expectEqual(@as(i32, 0), acb.EncodeAudio(chosen, &quiet, 1500));
    var packet: media.MediaPacket = .{};
    // The first packet's frames are held to look ahead.
    try testing.expectEqual(ac.ACERR_NEED_DATA, acb.ReceiveAudioPacket(chosen, &packet));
    try testing.expectEqual(@as(i32, 300), acb.EncodeAudio(chosen, &quiet, 300));
    acb.CloseAudioEncoder(chosen);

    try testing.expect(std.mem.indexOf(u8, std.mem.span(acb.AudioErrorText(ac.ACERR_NEED_DATA)), "more") != null);
    try testing.expect(std.mem.indexOf(u8, std.mem.span(acb.AudioErrorText(ac.ACERR_END)), "last") != null);
}

test "a sine coded into a Matroska file and decoded again: every frame back, aligned" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const frames = 44100;
    const samples = try make(.sine, 44100, 2, frames);
    defer allocator.free(samples);
    const name = "WORK:sine.mka";
    const coded = try encodeFile(&rig, name, samples, 44100, 2, 128000, 999);
    const decoded = try decodeFile(&rig, name, 2);
    defer allocator.free(decoded);
    try testing.expectEqual(samples.len, decoded.len);
    try testing.expectEqual(@as(u32, 0), coded.miscounted);
    try testing.expectEqual(@as(i32, 0), lag(samples, decoded, 2));
    try testing.expect(snr(samples, decoded) >= 45);
    // The file as long as the sound: its priming and its last packet's
    // padding not in its length.
    try expectDuration(&rig, name, frames, 44100);
    if (test_options.aac_dump.len > 0) try dump(&rig, name, samples, decoded);
    try testing.expect(rig.dosLib().DeleteFile(name));
}

test "sound at a rate AAC has no tables for: coded at the nearest, every frame back at that rate, as long and in step" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    // A second and a bit at 30 kHz, coded at 32: as many frames at 32
    // kHz, rounded up.
    const frames = 30000 + 333;
    const made = (frames * 32000 + 29999) / 30000;
    const samples = try make(.sine, 30000, 2, frames);
    defer allocator.free(samples);
    const name = "WORK:thirty.m4a";
    const coded = try encodeFile(&rig, name, samples, 30000, 2, 128000, 999);
    try testing.expectEqual(@as(u32, 32000), coded.info.rate);
    try testing.expectEqual(@as(u32, (made + 1023) / 1024 + 1), coded.packets);
    try testing.expectEqual(@as(u32, 0), coded.miscounted);
    const decoded = try decodeFile(&rig, name, 2);
    defer allocator.free(decoded);
    try testing.expectEqual(@as(usize, made * 2), decoded.len);
    try expectDuration(&rig, name, frames, 30000);
    // What was coded is the sine at 32 kHz, frame 0 where it was: a frame
    // out of step would bring it down to some 14 dB. The first and last
    // frames are left out, where the conversion starts and ends on
    // silence.
    const wanted = try make(.sine, 32000, 2, made);
    defer allocator.free(wanted);
    const edge = 512 * 2;
    try testing.expect(snr(wanted[edge .. wanted.len - edge], decoded[edge .. decoded.len - edge]) >= 40);
    try testing.expect(rig.dosLib().DeleteFile(name));
}

/// Every packet of `samples` coded, nothing written: the bits they came
/// to, the largest packet, the nanoseconds the coding took and the bytes
/// the encoder took.
const Run = struct {
    bits: u64 = 0,
    largest: u32 = 0,
    packets: u32 = 0,
    nanoseconds: u64 = 0,
    miscounted: u32 = 0,
    memory: usize = 0,
};

fn codeOnly(rig: *suite.Rig, samples: []const i16, rate: u32, channels: u32, bitrate: u32) !Run {
    const acb = rig.acb;
    const free_before = rig.sysLib().AvailMem(exec.MEMF_ANY);
    var err: i32 = 0;
    const encoder = acb.OpenAudioEncoder(&[_]utility.TagItem{
        .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_AAC },
        .{ .tag = ac.ACA_Rate, .data = rate },
        .{ .tag = ac.ACA_Channels, .data = channels },
        .{ .tag = ac.ACA_BitRate, .data = bitrate },
        .{},
    }, &err) orelse return error.NoEncoder;
    defer acb.CloseAudioEncoder(encoder);
    var run: Run = .{ .memory = free_before - rig.sysLib().AvailMem(exec.MEMF_ANY) };
    const frames = samples.len / channels;
    var at: usize = 0;
    var packet: media.MediaPacket = .{};
    const start = std.Io.Timestamp.now(testing.io, .awake);
    while (true) {
        const left: u32 = @intCast(frames - at);
        const took = acb.EncodeAudio(encoder, if (left == 0) null else samples[at * channels ..].ptr, left);
        try testing.expect(took >= 0);
        at += @intCast(took);
        while (acb.ReceiveAudioPacket(encoder, &packet) == ac.ACERR_OK) {
            run.bits += @as(u64, packet.size) * 8;
            run.largest = @max(run.largest, packet.size);
            run.packets += 1;
        }
        if (left == 0) break;
    }
    const end = std.Io.Timestamp.now(testing.io, .awake);
    run.nanoseconds = @intCast(start.durationTo(end).nanoseconds);
    const own = _encode.encoderOf(encoder);
    const state: *aac_encoder.AacEncoder = @ptrCast(@alignCast(own.coder.state.?));
    run.miscounted = state.miscounted;
    return run;
}

test "ten seconds coded at their bit rate, to within 2 %, no packet over 6144 bits a channel" {
    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});

    const settings = [_]struct { signal: Signal, rate: u32, channels: u32, bitrate: u32 }{
        .{ .signal = .stereo, .rate = 44100, .channels = 2, .bitrate = 128000 },
        .{ .signal = .stereo, .rate = 48000, .channels = 2, .bitrate = 96000 },
        .{ .signal = .sweep, .rate = 48000, .channels = 1, .bitrate = 64000 },
        .{ .signal = .clicks, .rate = 44100, .channels = 1, .bitrate = 48000 },
    };
    var table: std.ArrayList(u8) = .empty;
    defer table.deinit(allocator);
    for (settings) |setting| {
        const frames: usize = 10 * setting.rate;
        const samples = try make(setting.signal, setting.rate, setting.channels, frames);
        defer allocator.free(samples);
        const run = try codeOnly(&rig, samples, setting.rate, setting.channels, setting.bitrate);
        const seconds = @as(f64, @floatFromInt(frames)) / @as(f64, @floatFromInt(setting.rate));
        const bits_second = @as(f64, @floatFromInt(run.bits)) / seconds;
        const off = bits_second / @as(f64, @floatFromInt(setting.bitrate)) - 1.0;
        const speed = seconds / (@as(f64, @floatFromInt(run.nanoseconds)) / 1e9);
        const line = try std.fmt.allocPrint(allocator, "10 s of {s} at {d} Hz, {d} ch, {d} bit/s: {d:.0} bit/s ({d:.2} %), largest packet {d} bytes, {d:.1} s of sound coded a second, encoder {d} bytes\n", .{
            @tagName(setting.signal), setting.rate, setting.channels, setting.bitrate, bits_second, off * 100.0, run.largest, speed, run.memory,
        });
        defer allocator.free(line);
        try table.appendSlice(allocator, line);
        try testing.expect(@abs(off) < 0.02);
        try testing.expect(run.largest * 8 <= 6144 * setting.channels);
        try testing.expectEqual(@as(u32, @intCast((frames + 1023) / 1024 + 1)), run.packets);
        try testing.expectEqual(@as(u32, 0), run.miscounted);
    }
    if (test_options.aac_dump.len > 0) {
        const path = try std.fmt.allocPrint(allocator, "{s}/rates.txt", .{test_options.aac_dump});
        defer allocator.free(path);
        try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = path, .data = table.items });
    }
}

/// A WAV of 16-bit PCM: its rate, its channels and its samples, which
/// are `bytes`' own.
const Wav = struct {
    rate: u32,
    channels: u32,
    samples: []align(1) const i16,
};

fn readWav(bytes: []const u8) !Wav {
    if (bytes.len < 12 or !std.mem.eql(u8, bytes[0..4], "RIFF") or !std.mem.eql(u8, bytes[8..12], "WAVE")) return error.NotWav;
    var at: usize = 12;
    var rate: u32 = 0;
    var channels: u32 = 0;
    while (at + 8 <= bytes.len) {
        const size = std.mem.readInt(u32, bytes[at + 4 ..][0..4], .little);
        const body = bytes[at + 8 ..][0..@min(size, bytes.len - at - 8)];
        if (std.mem.eql(u8, bytes[at..][0..4], "fmt ")) {
            if (std.mem.readInt(u16, body[0..2], .little) != 1 or std.mem.readInt(u16, body[14..16], .little) != 16) return error.NotPcm16;
            channels = std.mem.readInt(u16, body[2..4], .little);
            rate = std.mem.readInt(u32, body[4..8], .little);
        } else if (std.mem.eql(u8, bytes[at..][0..4], "data")) {
            if (channels == 0) return error.NoFormat;
            const count = body.len / 2 / channels * channels;
            return .{ .rate = rate, .channels = channels, .samples = std.mem.bytesAsSlice(i16, body[0 .. count * 2]) };
        }
        at += 8 + size + (size & 1);
    }
    return error.NoData;
}

test "music coded and decoded, with -Daac-dump and a music.wav in its directory" {
    if (test_options.aac_dump.len == 0) return error.SkipZigTest;
    const path = try std.fmt.allocPrint(allocator, "{s}/music.wav", .{test_options.aac_dump});
    defer allocator.free(path);
    const bytes = std.Io.Dir.cwd().readFileAlloc(testing.io, path, allocator, .limited(64 << 20)) catch |failure| switch (failure) {
        error.FileNotFound => return error.SkipZigTest,
        else => return failure,
    };
    defer allocator.free(bytes);
    const wav = try readWav(bytes);
    const samples = try allocator.alloc(i16, wav.samples.len);
    defer allocator.free(samples);
    for (samples, wav.samples) |*into, sample| into.* = sample;

    var rig: suite.Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    var table: std.ArrayList(u8) = .empty;
    defer table.deinit(allocator);
    // 32, 48 and 64 kbit/s a channel.
    for ([_]u32{ 32000, 48000, 64000 }) |per_channel| {
        const bitrate = per_channel * wav.channels;
        var name_buffer: [64]u8 = undefined;
        const name = try std.fmt.bufPrintZ(&name_buffer, "WORK:music-{d}.m4a", .{bitrate / 1000});
        const coded = try encodeFile(&rig, name, samples, wav.rate, wav.channels, bitrate, 4096);
        const decoded = try decodeFile(&rig, name, wav.channels);
        defer allocator.free(decoded);
        try testing.expectEqual(samples.len, decoded.len);
        try testing.expectEqual(@as(u32, 0), coded.miscounted);
        const frames = samples.len / wav.channels;
        const bits_second = @as(f64, @floatFromInt(coded.bytes * 8)) * @as(f64, @floatFromInt(wav.rate)) / @as(f64, @floatFromInt(frames));
        const line = try std.fmt.allocPrint(allocator, "music {d} Hz {d} ch {d} bit/s: SNR {d:.2} dB, {d:.0} bit/s, largest packet {d} bytes, lag {d}\n", .{
            wav.rate, wav.channels, bitrate, snr(samples, decoded), bits_second, coded.largest, lag(samples, decoded, wav.channels),
        });
        defer allocator.free(line);
        try table.appendSlice(allocator, line);
        try dump(&rig, name, samples, decoded);
        try testing.expect(rig.dosLib().DeleteFile(name));
    }
    // How fast the encoder alone is, without the file.
    const run = try codeOnly(&rig, samples, wav.rate, wav.channels, 64000 * wav.channels);
    const seconds = @as(f64, @floatFromInt(samples.len / wav.channels)) / @as(f64, @floatFromInt(wav.rate));
    const speed_line = try std.fmt.allocPrint(allocator, "music coded alone at 64000 bit/s a channel: {d:.1} s of sound a second\n", .{
        seconds / (@as(f64, @floatFromInt(run.nanoseconds)) / 1e9),
    });
    defer allocator.free(speed_line);
    try table.appendSlice(allocator, speed_line);
    const table_path = try std.fmt.allocPrint(allocator, "{s}/music.txt", .{test_options.aac_dump});
    defer allocator.free(table_path);
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = table_path, .data = table.items });
}
