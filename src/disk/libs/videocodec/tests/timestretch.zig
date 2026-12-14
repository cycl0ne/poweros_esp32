// SPDX-License-Identifier: MIT
//! timestretch: a sound played faster and slower at its own pitch, with
//! Chrome's numbers.

const std = @import("std");
const ts = @import("../timestretch.zig");
const testing = std.testing;

/// A sine of `hz` at `rate`, `seconds` long, read as a source reads.
const Tone = struct {
    rate: u32,
    hz: f64,
    channels: u32,
    total: u32,
    at: u32 = 0,

    pub fn read(t: *Tone, into: [*]i16, frames: u32) u32 {
        const n = @min(frames, t.total - t.at);
        for (0..n) |i| {
            const x: f64 = @floatFromInt(t.at + i);
            const v: i16 = @intFromFloat(@round(12000 * @sin(2 * std.math.pi * t.hz * x / @as(f64, @floatFromInt(t.rate)))));
            for (0..t.channels) |k| into[i * t.channels + k] = v;
        }
        t.at += @intCast(n);
        return @intCast(n);
    }
};

fn made(sample_rate: u32, channels: u32) !struct { memory: []align(8) u8, s: ts.Stretch } {
    const memory = try testing.allocator.alignedAlloc(u8, .@"8", ts.bytesFor(sample_rate, channels));
    return .{ .memory = memory, .s = ts.Stretch.init(memory.ptr, sample_rate, channels) };
}

/// The frequency of channel 0 of `samples`, by its rising zero
/// crossings, between `from` and `to`.
fn pitch(samples: []const i16, channels: u32, from: usize, to: usize, sample_rate: u32) f64 {
    var crossings: usize = 0;
    var first: ?usize = null;
    var last: usize = 0;
    var i = from + 1;
    while (i < to) : (i += 1) {
        if (samples[(i - 1) * channels] < 0 and samples[i * channels] >= 0) {
            if (first == null) first = i else crossings += 1;
            last = i;
        }
    }
    const span: f64 = @floatFromInt(last - (first orelse return 0));
    return @as(f64, @floatFromInt(crossings)) * @as(f64, @floatFromInt(sample_rate)) / span;
}

test "Chrome's sizes: a window of 20 ms made even, a hop of half, 30 ms of places, the room's middle" {
    const at48 = ts.Sizes.of(48000, 2);
    try testing.expectEqual(@as(u32, 960), at48.window);
    try testing.expectEqual(@as(u32, 480), at48.hop);
    try testing.expectEqual(@as(u32, 1440), at48.candidates);
    try testing.expectEqual(@as(u32, 1440 + 959), at48.search);
    const at44 = ts.Sizes.of(44100, 1);
    try testing.expectEqual(@as(u32, 882), at44.window);
    try testing.expectEqual(@as(u32, 1323), at44.candidates);
    // 11025 Hz: 220.5 rounded up to 221, then made even.
    try testing.expectEqual(@as(u32, 222), ts.Sizes.of(11025, 1).window);
    const it = try made(48000, 2);
    defer testing.allocator.free(it.memory);
    try testing.expectEqual(@as(i32, 720 + 479), it.s.center_offset);
}

test "the periodic Hann window adds up to 1 overlapped by half" {
    var w: [960]f32 = undefined;
    ts.periodicHann(&w);
    try testing.expectEqual(@as(f32, 0), w[0]);
    for (0..480) |n| try testing.expectApproxEqAbs(@as(f32, 1), w[n] + w[n + 480], 1e-5);
}

test "the mode: copied within a frame of a window of 1, silent outside 1/16 to 16" {
    const it = try made(48000, 2);
    defer testing.allocator.free(it.memory);
    const s = &it.s;
    try testing.expectEqual(ts.Mode.passthrough, s.chooseMode(1.0));
    // A 16.16 step either side of 1 is within a frame of 960.
    try testing.expectEqual(ts.Mode.passthrough, s.chooseMode(1.0 + 1.0 / 65536.0));
    try testing.expectEqual(ts.Mode.passthrough, s.chooseMode(1.0 - 1.0 / 65536.0));
    try testing.expectEqual(ts.Mode.wsola, s.chooseMode(1.0 + 1.0 / 900.0));
    try testing.expectEqual(ts.Mode.wsola, s.chooseMode(0.25));
    try testing.expectEqual(ts.Mode.wsola, s.chooseMode(2.0));
    try testing.expectEqual(ts.Mode.wsola, s.chooseMode(0.0625));
    try testing.expectEqual(ts.Mode.wsola, s.chooseMode(16.0));
    try testing.expectEqual(ts.Mode.muted, s.chooseMode(0.06));
    try testing.expectEqual(ts.Mode.muted, s.chooseMode(16.5));
}

test "at 1 the sound comes through as it is" {
    var it = try made(48000, 2);
    defer testing.allocator.free(it.memory);
    var tone = Tone{ .rate = 48000, .hz = 440, .channels = 2, .total = 10000 };
    var out: [10000 * 2]i16 = undefined;
    var got: u32 = 0;
    while (got < 10000) {
        const n = it.s.render(out[got * 2 ..].ptr, @min(4096, 10000 - got), 1.0, &tone);
        if (n == 0) break;
        got += n;
    }
    try testing.expectEqual(@as(u32, 10000), got);
    var again = Tone{ .rate = 48000, .hz = 440, .channels = 2, .total = 10000 };
    var want: [10000 * 2]i16 = undefined;
    _ = again.read(&want, 10000);
    try testing.expectEqualSlices(i16, &want, &out);
}

/// `seconds` of a 440 Hz tone at `sample_rate` played at `rate`: how
/// many frames came out, and their pitch in the middle.
fn stretched(sample_rate: u32, channels: u32, rate: f64, seconds: f64) !struct { frames: u32, hz: f64 } {
    var it = try made(sample_rate, channels);
    defer testing.allocator.free(it.memory);
    const total: u32 = @intFromFloat(seconds * @as(f64, @floatFromInt(sample_rate)));
    var tone = Tone{ .rate = sample_rate, .hz = 440, .channels = channels, .total = total };
    const most: usize = @intFromFloat(@as(f64, @floatFromInt(total)) / rate + 8192);
    const out = try testing.allocator.alloc(i16, most * channels);
    defer testing.allocator.free(out);
    var got: u32 = 0;
    while (got + 4096 <= most) {
        const n = it.s.render(out[got * channels ..].ptr, 4096, rate, &tone);
        got += n;
        if (n < 4096) break;
    }
    return .{ .frames = got, .hz = pitch(out, channels, got / 4, got * 3 / 4, sample_rate) };
}

test "at 2 a 440 Hz tone lasts half as long and is still 440 Hz" {
    const r = try stretched(48000, 2, 2.0, 2.0);
    // Two seconds at twice the speed: a second, less what the last
    // step cannot reach - the last 25 ms of the sound or so.
    try testing.expect(r.frames > 48000 - 1200 and r.frames <= 48000);
    try testing.expectApproxEqAbs(@as(f64, 440), r.hz, 4);
}

test "at 0.5 it lasts twice as long, at 1.5 two thirds, at 0.25 four times, each at 440 Hz" {
    const half = try stretched(48000, 1, 0.5, 1.0);
    try testing.expect(half.frames >= 96000 - 2400 and half.frames <= 96000);
    try testing.expectApproxEqAbs(@as(f64, 440), half.hz, 4);
    const faster = try stretched(44100, 2, 1.5, 1.5);
    try testing.expect(faster.frames >= 44100 - 1500 and faster.frames <= 44100);
    try testing.expectApproxEqAbs(@as(f64, 440), faster.hz, 4);
    const slowest = try stretched(48000, 1, 0.25, 0.5);
    try testing.expect(slowest.frames >= 96000 - 4800 and slowest.frames <= 96000);
    try testing.expectApproxEqAbs(@as(f64, 440), slowest.hz, 4);
}

test "outside 1/16 to 16 it is silent, the sound passed over at the rate" {
    var it = try made(48000, 1);
    defer testing.allocator.free(it.memory);
    var tone = Tone{ .rate = 48000, .hz = 440, .channels = 1, .total = 48000 };
    var out: [1000]i16 = undefined;
    const n = it.s.render(&out, 1000, 20.0, &tone);
    try testing.expectEqual(@as(u32, 1000), n);
    for (out) |v| try testing.expectEqual(@as(i16, 0), v);
    // 1000 frames at 20 passed over 20000 of the sound.
    try testing.expectEqual(@as(u32, 20000), tone.at - it.s.held);
}

test "the search finds where a wave joins: a sine's period" {
    // A target a window of a sine; the room the same sine from a place
    // 37 frames on: the best place is where the phase is the target's.
    const window = 96;
    const len = 96 + 143;
    var target: [window]i16 = undefined;
    var search: [len]i16 = undefined;
    const period = 48.0;
    for (0..window) |n| target[n] = @intFromFloat(@round(10000 * @sin(2 * std.math.pi * @as(f64, @floatFromInt(n)) / period)));
    for (0..len) |n| search[n] = @intFromFloat(@round(10000 * @sin(2 * std.math.pi * @as(f64, @floatFromInt(n + 37)) / period)));
    var energy: [len]i64 = undefined;
    const at = ts.optimalIndex(&search, len, &target, window, 1, null, &energy);
    // 48 - 37 = 11, or a period later.
    try testing.expect(at % 48 == 11);
    // Excluding round there finds the next period's.
    const other = ts.optimalIndex(&search, len, &target, window, 1, .{ .low = 0, .high = 20 }, &energy);
    try testing.expect(other % 48 == 11 and other != 11);
}

test "the parabola's vertex" {
    const v = ts.quadratic(.{ 1, 3, 2 });
    try testing.expectApproxEqAbs(@as(f32, 1.0 / 6.0), v.at, 1e-6);
    // In a line: no vertex, the middle answered.
    const line = ts.quadratic(.{ 1, 2, 3 });
    try testing.expectEqual(@as(f32, 0), line.at);
    try testing.expectEqual(@as(f32, 2), line.value);
}

test "the frame heard told by the buffers' marks, each at its rate, as Chrome's AudioClock counts it" {
    const marks = [_]ts.Mark{
        .{ .out_start = 0, .frames = 4096, .media = 0, .rate = 0x10000 },
        .{ .out_start = 4096, .frames = 2048, .media = 4096 << 16, .rate = 0x20000 },
    };
    try testing.expectEqual(@as(u64, 0), ts.placeOf(&marks, 0, 0x10000).media);
    try testing.expectEqual(@as(u64, 1000 << 16), ts.placeOf(&marks, 1000, 0x10000).media);
    // 1024 frames into the buffer made at twice: 2048 of the sound on.
    const twice = ts.placeOf(&marks, 5120, 0x10000);
    try testing.expectEqual(@as(u64, 6144 << 16), twice.media);
    try testing.expectEqual(@as(u32, 0x20000), twice.rate);
    // Past the last buffer: its end.
    try testing.expectEqual(@as(u64, 8192 << 16), ts.placeOf(&marks, 100_000, 0x10000).media);
    // None sent yet: the start, at the rate asked.
    try testing.expectEqual(@as(u32, 0x8000), ts.placeOf(&.{}, 10, 0x8000).rate);

    var kept: [ts.marks_kept]ts.Mark = undefined;
    var count: u32 = 0;
    for (0..ts.marks_kept + 1) |i| ts.addMark(&kept, &count, .{ .out_start = @intCast(i * 100), .frames = 100 });
    try testing.expectEqual(@as(u32, ts.marks_kept), count);
    try testing.expectEqual(@as(u32, 100), kept[0].out_start);
}
