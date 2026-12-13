// SPDX-License-Identifier: MIT
//! The H.264 encoder's host tests of rate control, on ten seconds of
//! `rows.h264`'s pictures - forward, back and forward again - each
//! stream read by videoparse.library and decoded by the module's decoder
//! as the encoder reconstructed it: an average bit rate met within 5%
//! with the buffer neither dry nor full, with CAVLC and with CABAC; a
//! buffer of a few pictures, the QP moved from row to row, which never
//! runs dry; and pictures at times of their own - motion, a still
//! second, two a second - each second of motion near the bit rate, an
//! IDR picture once two seconds have passed.

const std = @import("std");
const h264 = @import("h264core");
const encode = @import("encode.zig");
const clip = @import("clip.zig");
const Frame = encode.Frame;

const testing = std.testing;
const allocator = testing.allocator;

const width = 128;
const height = 128;
const per_second = 25;

/// `count` pictures of `real`, forward and back: a sequence that moves
/// on without a cut.
fn sequence(real: []const Frame, count: usize) ![]Frame {
    const frames = try allocator.alloc(Frame, count);
    var at: usize = 0;
    var forward = true;
    for (frames) |*frame| {
        frame.* = real[at];
        if (forward and at + 1 == real.len) forward = false;
        if (!forward and at == 0) forward = true;
        at = if (forward) at + 1 else at - 1;
    }
    return frames;
}

/// The bits a stream's pictures take as rate control counts them: each
/// slice's RBSP, its NAL unit header and a start code.
fn streamBits(coded: *const encode.Coded) u64 {
    var bits: u64 = 0;
    for (coded.pictures) |picture| bits += picture.bytes * 8 + 40;
    return bits;
}

test "an average bit rate over ten seconds lands within 5%, the buffer neither dry nor full" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var real: [24]Frame = undefined;
    try encode.rowsPictures(rig.vpb, &real);
    defer for (&real) |*frame| frame.free();
    const frames = try sequence(&real, 10 * per_second);
    defer allocator.free(frames);
    const bit_rate = 120_000;
    for ([_]h264.EncoderProfile{ .baseline, .main }) |profile| {
        var coded = try encode.codeWith(frames, .{ .width = width, .height = height, .gop = 50, .rate_control = .average, .bit_rate = bit_rate, .profile = profile });
        defer coded.free();
        try encode.decodeAll(rig.vpb, &coded, width, height);
        const rate = @as(f64, @floatFromInt(streamBits(&coded))) / 10;
        try testing.expect(@abs(rate - bit_rate) < 0.05 * bit_rate);
        // A second's buffer, the bit rate's.
        try testing.expect(coded.buffer_range[0] >= 0);
        try testing.expect(coded.buffer_range[1] <= bit_rate);
        var kinds: [2]u32 = .{ 0, 0 };
        for (coded.pictures) |picture| kinds[@intFromEnum(picture.kind)] += 1;
        try testing.expectEqual([2]u32{ 5, 245 }, kinds);
    }
}

test "a buffer of a few pictures, the QP moved row by row: decoded as reconstructed, never dry" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var real: [24]Frame = undefined;
    try encode.rowsPictures(rig.vpb, &real);
    defer for (&real) |*frame| frame.free();
    const frames = try sequence(&real, 2 * per_second);
    defer allocator.free(frames);
    const bit_rate = 120_000;
    // Three pictures' worth: less than an IDR picture takes at the QP the
    // bit rate gives, so it is coded again, coarser.
    const buffer = 3 * bit_rate / per_second;
    var coded = try encode.codeWith(frames, .{ .width = width, .height = height, .gop = 25, .rate_control = .average, .bit_rate = bit_rate, .buffer_bits = buffer, .row_qp = true });
    defer coded.free();
    try encode.decodeAll(rig.vpb, &coded, width, height);
    // The QP moved within a picture, or from the slice's: mb_qp_delta.
    var moved: u32 = 0;
    for (coded.pictures) |picture| moved += @intFromBool(picture.mean_qp != @as(f64, @floatFromInt(picture.qp)));
    try testing.expect(moved > 0);
    try testing.expect(coded.buffer_range[0] >= 0);
}

test "pictures at times of their own: each second of motion near the bit rate around a still one and sparse ones, an IDR picture once two seconds passed" {
    var rig: clip.Rig = .{};
    try rig.up();
    defer rig.down() catch |failure| std.debug.panic("down: {}", .{failure});
    var real: [24]Frame = undefined;
    try encode.rowsPictures(rig.vpb, &real);
    defer for (&real) |*frame| frame.free();
    // Ten seconds at 25 a second at most: motion for 2 s, a still second,
    // motion for 3 s, a picture every half second for 2 s, motion to the
    // end; the clip forward and back, a picture on for each shown.
    var frames: [10 * per_second]Frame = undefined;
    var times: [10 * per_second]i64 = undefined;
    var ticks: [10 * per_second]u32 = undefined;
    var count: usize = 0;
    var at: usize = 0;
    var forward = true;
    for (0..10 * per_second) |tick_index| {
        const tick: u32 = @intCast(tick_index);
        const shown = tick < 50 or (tick >= 75 and tick < 150) or (tick >= 150 and tick < 200 and tick % 12 == 0) or tick >= 200;
        if (!shown) continue;
        frames[count] = real[at];
        times[count] = @as(i64, tick) * (1_000_000 / per_second);
        ticks[count] = tick;
        count += 1;
        if (forward and at + 1 == real.len) forward = false;
        if (!forward and at == 0) forward = true;
        at = if (forward) at + 1 else at - 1;
    }
    const bit_rate = 120_000;
    var coded = try encode.codeTimed(frames[0..count], times[0..count], .{ .width = width, .height = height, .gop = 50, .rate_control = .average, .bit_rate = bit_rate, .frame_times = true });
    defer coded.free();
    try encode.decodeAll(rig.vpb, &coded, width, height);
    var seconds: [10]f64 = @splat(0);
    var last_idr: u32 = 0;
    for (coded.pictures, ticks[0..count], 0..) |picture, tick, n| {
        seconds[tick / per_second] += @floatFromInt(picture.bytes * 8 + 40);
        if (picture.kind == .idr) {
            if (n != 0) try testing.expect(tick - last_idr >= 50);
            last_idr = tick;
        } else {
            try testing.expect(tick - last_idr < 50);
        }
    }
    // Measured: 125, 109, 0, 134, 113, 131, 14, 32, 120 and 131 kbit.
    for (seconds, 0..) |bits, second| {
        switch (second) {
            2 => try testing.expectEqual(@as(f64, 0), bits),
            6, 7 => try testing.expect(bits < 0.4 * bit_rate),
            else => try testing.expect(bits > 0.85 * bit_rate and bits < 1.15 * bit_rate),
        }
    }
    try testing.expect(coded.buffer_range[0] >= 0);
}
