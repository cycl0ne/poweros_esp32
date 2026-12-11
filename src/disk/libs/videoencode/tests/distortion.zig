// SPDX-License-Identifier: MIT
//! Host tests of BlockDistortion, CandidateDistortions and BlockSse,
//! every call made through the jump table: each metric against the same
//! worked out a sample at a time - the Hadamard transforms as plain
//! butterflies, each part rounded as the metric says - on random blocks
//! of every size the encoders use and more, on blocks as far apart as
//! samples go, and on flat ones; a block's last columns past a multiple
//! of the vectors' widths; and the candidates measured as one block each.

const std = @import("std");
const sdk = @import("sdk");
const ve = sdk.videoencode;
const rig_file = @import("rig.zig");
const Rig = rig_file.Rig;
const Random = rig_file.Random;

const testing = std.testing;

/// The plain sum of absolute differences.
fn sadReference(source: []const u8, source_stride: usize, pred: []const u8, pred_stride: usize, width: usize, height: usize) u32 {
    var total: u32 = 0;
    for (0..height) |y| {
        for (0..width) |x| total += @abs(@as(i32, source[y * source_stride + x]) - pred[y * pred_stride + x]);
    }
    return total;
}

fn sseReference(source: []const u8, source_stride: usize, pred: []const u8, pred_stride: usize, width: usize, height: usize) u64 {
    var total: u64 = 0;
    for (0..height) |y| {
        for (0..width) |x| {
            const difference = @as(i64, source[y * source_stride + x]) - pred[y * pred_stride + x];
            total += @intCast(difference * difference);
        }
    }
    return total;
}

fn hadamardReference(comptime size: usize, line: *[size]i32) void {
    var width: usize = 1;
    while (width < size) : (width *= 2) {
        var start: usize = 0;
        while (start < size) : (start += 2 * width) {
            for (start..start + width) |at| {
                const first = line[at];
                const second = line[at + width];
                line[at] = first + second;
                line[at + width] = first - second;
            }
        }
    }
}

/// One `size` x `size` part's sum of magnitudes, shifted down by `shift`
/// and rounded.
fn partReference(comptime size: usize, source: []const u8, source_stride: usize, pred: []const u8, pred_stride: usize, shift: u5) u32 {
    var rows: [size * size]i32 = undefined;
    for (0..size) |row| {
        var line: [size]i32 = undefined;
        for (0..size) |column| line[column] = @as(i32, source[row * source_stride + column]) - pred[row * pred_stride + column];
        hadamardReference(size, &line);
        rows[row * size ..][0..size].* = line;
    }
    var total: u32 = 0;
    for (0..size) |column| {
        var line: [size]i32 = undefined;
        for (0..size) |row| line[row] = rows[row * size + column];
        hadamardReference(size, &line);
        for (line) |value| total += @abs(value);
    }
    return (total + (@as(u32, 1) << (shift - 1))) >> shift;
}

fn satdReference(comptime size: usize, source: []const u8, source_stride: usize, pred: []const u8, pred_stride: usize, width: usize, height: usize, shift: u5) u32 {
    var total: u32 = 0;
    var y: usize = 0;
    while (y < height) : (y += size) {
        var x: usize = 0;
        while (x < width) : (x += size) total += partReference(size, source[y * source_stride + x ..], source_stride, pred[y * pred_stride + x ..], pred_stride, shift);
    }
    return total;
}

/// What BlockDistortion must give for `metric`.
fn expected(metric: u32, source: []const u8, source_stride: usize, pred: []const u8, pred_stride: usize, width: usize, height: usize) u32 {
    const halved: u5 = @intFromBool(metric & ve.VEDISTF_HALVED != 0);
    return switch (metric & ve.VEDIST_METRIC) {
        ve.VEDIST_SAD => sadReference(source, source_stride, pred, pred_stride, width, height),
        ve.VEDIST_SATD4 => satdReference(4, source, source_stride, pred, pred_stride, width, height, 1 + halved),
        ve.VEDIST_SATD8 => satdReference(8, source, source_stride, pred, pred_stride, width, height, 2 + halved),
        ve.VEDIST_SATD => if (width % 8 == 0 and height % 8 == 0)
            satdReference(8, source, source_stride, pred, pred_stride, width, height, 2 + halved)
        else
            satdReference(4, source, source_stride, pred, pred_stride, width, height, 1 + halved),
        else => 0xFFFF_FFFF,
    };
}

const stride = 160;
const picture_rows = 136;

/// Two pictures of samples: unrelated, near each other, as far apart as
/// samples go, or flat - `kind` 0 to 3.
fn fill(random: *Random, source: []u8, pred: []u8, kind: u32) void {
    for (source, pred, 0..) |*from_source, *from_pred, index| {
        switch (kind) {
            0 => {
                from_source.* = random.byte();
                from_pred.* = random.byte();
            },
            1 => {
                from_source.* = random.byte();
                from_pred.* = from_source.* +% @as(u8, @truncate(random.next() >> 29)) -% 3;
            },
            2 => {
                // A checkerboard of 0 and 255 against its opposite.
                const on = (index / stride + index % stride) % 2 == 0;
                from_source.* = if (on) 255 else 0;
                from_pred.* = if (on) 0 else 255;
            },
            else => {
                from_source.* = 200;
                from_pred.* = 13;
            },
        }
    }
}

test "every metric is the one worked out a sample at a time, on every block size and kind of difference" {
    var rig: Rig = .{};
    try rig.init();
    const source = try testing.allocator.alloc(u8, stride * picture_rows);
    defer testing.allocator.free(source);
    const pred = try testing.allocator.alloc(u8, stride * picture_rows);
    defer testing.allocator.free(pred);
    var random: Random = .{ .seed = 0x9E3779B9 };
    const sizes = [_]u32{ 4, 8, 12, 16, 24, 32, 40, 48, 64, 128 };
    const metrics = [_]u32{ ve.VEDIST_SAD, ve.VEDIST_SATD4, ve.VEDIST_SATD8, ve.VEDIST_SATD };
    for (0..12) |round| {
        fill(&random, source, pred, @intCast(round % 4));
        for (sizes) |width| {
            for (sizes) |height| {
                if (width + 7 > stride or height + 5 > picture_rows) continue;
                // Offsets that put the rows anywhere against the vectors.
                const source_at = (round % 5) * stride + round % 7;
                const pred_at = (round % 3) * stride + round % 5;
                for (metrics) |metric| {
                    if (metric == ve.VEDIST_SATD8 and (width % 8 != 0 or height % 8 != 0)) continue;
                    for ([_]u32{ 0, ve.VEDISTF_HALVED }) |flag| {
                        const want = expected(metric | flag, source[source_at..], stride, pred[pred_at..], stride, width, height);
                        const got = rig.veb.BlockDistortion(metric | flag, source[source_at..].ptr, stride, pred[pred_at..].ptr, stride, width, height);
                        try testing.expectEqual(want, got);
                    }
                }
                const sse = rig.veb.BlockSse(source[source_at..].ptr, stride, pred[pred_at..].ptr, stride, width, height);
                try testing.expectEqual(sseReference(source[source_at..], stride, pred[pred_at..], stride, width, height), sse);
            }
        }
    }
    try rig.deinit();
}

test "SAD and SSE of any width: the columns past the vectors a sample at a time" {
    var rig: Rig = .{};
    try rig.init();
    var source: [stride * 20]u8 = undefined;
    var pred: [stride * 20]u8 = undefined;
    var random: Random = .{ .seed = 77 };
    fill(&random, &source, &pred, 0);
    for (1..stride - 1) |width| {
        for ([_]u32{ 1, 3, 4, 7, 16 }) |height| {
            const got = rig.veb.BlockDistortion(ve.VEDIST_SAD, source[1..].ptr, stride, &pred, stride, @intCast(width), height);
            try testing.expectEqual(sadReference(source[1..], stride, &pred, stride, width, height), got);
            const sse = rig.veb.BlockSse(&source, stride, pred[1..].ptr, stride, @intCast(width), height);
            try testing.expectEqual(sseReference(&source, stride, pred[1..], stride, width, height), sse);
        }
    }
    // A SAD of more rows than sixteen-bit sums hold at once.
    const tall = try testing.allocator.alloc(u8, 16 * 600);
    defer testing.allocator.free(tall);
    const flat = try testing.allocator.alloc(u8, 16 * 600);
    defer testing.allocator.free(flat);
    @memset(tall, 255);
    @memset(flat, 0);
    try testing.expectEqual(@as(u32, 16 * 600 * 255), rig.veb.BlockDistortion(ve.VEDIST_SAD, tall.ptr, 16, flat.ptr, 16, 16, 600));
    // A picture's SSE, past 32 bits.
    try testing.expectEqual(@as(u64, 16 * 600 * 255 * 255), rig.veb.BlockSse(tall.ptr, 16, flat.ptr, 16, 16, 600));
    try rig.deinit();
}

test "a flat difference is the DC alone; an unknown metric is ~0" {
    var rig: Rig = .{};
    try rig.init();
    const source: [64]u8 = @splat(110);
    const pred: [64]u8 = @splat(100);
    // Sixteen 10s: 160 at the DC, halved; a quarter with VEDISTF_HALVED.
    try testing.expectEqual(@as(u32, 80), rig.veb.BlockDistortion(ve.VEDIST_SATD4, &source, 4, &pred, 4, 4, 4));
    try testing.expectEqual(@as(u32, 40), rig.veb.BlockDistortion(ve.VEDIST_SATD4 | ve.VEDISTF_HALVED, &source, 4, &pred, 4, 4, 4));
    // Sixty-four 10s: 640 at the DC, a quarter; an eighth.
    try testing.expectEqual(@as(u32, 160), rig.veb.BlockDistortion(ve.VEDIST_SATD8, &source, 8, &pred, 8, 8, 8));
    try testing.expectEqual(@as(u32, 80), rig.veb.BlockDistortion(ve.VEDIST_SATD8 | ve.VEDISTF_HALVED, &source, 8, &pred, 8, 8, 8));
    try testing.expectEqual(@as(u32, 160), rig.veb.BlockDistortion(ve.VEDIST_SATD, &source, 8, &pred, 8, 8, 8));
    try testing.expectEqual(@as(u32, 640), rig.veb.BlockDistortion(ve.VEDIST_SAD, &source, 8, &pred, 8, 8, 8));
    try testing.expectEqual(@as(u64, 6400), rig.veb.BlockSse(&source, 8, &pred, 8, 8, 8));
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), rig.veb.BlockDistortion(7, &source, 8, &pred, 8, 8, 8));
    try rig.deinit();
}

test "the candidates are each measured as a block of their own, those masked out ~0" {
    var rig: Rig = .{};
    try rig.init();
    var source: [stride * 16]u8 = undefined;
    var scratch: [stride * 16]u8 = undefined;
    var random: Random = .{ .seed = 5 };
    fill(&random, &source, &scratch, 0);
    // Nine 4x4 predictions of 16 bytes, nine 8x8 ones of 64, four 16x16
    // ones of 256, and two planes' four 8x8 ones 128 apart.
    var predictions: [9 * 256]u8 = undefined;
    for (&predictions) |*sample| sample.* = random.byte();
    const shapes = [_]struct { size: u32, step: usize, count: u32, metric: u32 }{
        .{ .size = 4, .step = 16, .count = 9, .metric = ve.VEDIST_SATD4 },
        .{ .size = 8, .step = 64, .count = 9, .metric = ve.VEDIST_SATD8 },
        .{ .size = 16, .step = 256, .count = 4, .metric = ve.VEDIST_SATD4 },
        .{ .size = 8, .step = 128, .count = 4, .metric = ve.VEDIST_SATD4 },
        .{ .size = 16, .step = 256, .count = 9, .metric = ve.VEDIST_SAD },
    };
    for (shapes) |shape| {
        for ([_]u32{ 0x1FF, 0x155, 0x0F0, 0, 1 }) |mask| {
            var results: [9]u32 = @splat(7);
            rig.veb.CandidateDistortions(shape.metric, source[3..].ptr, stride, &predictions, shape.size, shape.step, shape.count, mask, shape.size, shape.size, &results);
            for (0..shape.count) |index| {
                const want = if (mask >> @intCast(index) & 1 != 0)
                    rig.veb.BlockDistortion(shape.metric, source[3..].ptr, stride, predictions[index * shape.step ..].ptr, shape.size, shape.size, shape.size)
                else
                    0xFFFF_FFFF;
                try testing.expectEqual(want, results[index]);
            }
            // Nothing past `count` is written.
            for (results[shape.count..]) |untouched| try testing.expectEqual(@as(u32, 7), untouched);
        }
    }
    try rig.deinit();
}
