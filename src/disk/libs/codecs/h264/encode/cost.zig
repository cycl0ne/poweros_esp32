// SPDX-License-Identifier: MIT
//! What a choice costs: the distortion of a prediction as the SATD of its
//! residual - the sum of the magnitudes of its 4x4 Hadamard transform,
//! which is closer to the bits the residual will take than the plain sum
//! of differences - plus the bits the choice itself takes, weighed by
//! lambda. An 8x8 block's distortion may be its SA8D instead, the same
//! of its 8x8 Hadamard transform.
//!
//! Costs are in sixteenths: a SATD counts 16 for each unit, a bit
//! `lambda[qp]`. Lambda is the usual one for costs measured as sums of
//! differences, the square root of the mode decision's 0.85 *
//! 2^((QP - 12) / 3): a bit is worth more of the picture's detail the
//! coarser it is quantised.
//!
//! The sums are worked out on vectors: a row of a block, or of several
//! blocks side by side, is one vector of 16-bit differences; the
//! transform down the rows is a few additions of whole vectors, the one
//! along them additions of the vector's lanes shuffled. The compiler
//! makes them the machine's own vector instructions where it has them
//! (NEON, SSE and AVX) and plain ones where not; the results are the
//! same either way.

/// Lambda by QP, in sixteenths.
pub const lambda: [52]u32 = blk: {
    var table: [52]u32 = undefined;
    for (&table, 0..) |*entry, qp| {
        const value: f64 = @sqrt(0.85 * @exp2((@as(f64, @floatFromInt(qp)) - 12.0) / 3.0));
        entry.* = @max(1, @as(u32, @intFromFloat(@round(value * 16.0))));
    }
    break :blk table;
};

/// Lane `lane` of a shuffle that repeats `pattern` in each group of
/// `pattern.len` lanes, the pattern's numbers counted within the group.
fn grouped(comptime lanes: usize, comptime pattern: []const i32) @Vector(lanes, i32) {
    var out: [lanes]i32 = undefined;
    for (0..lanes) |lane| out[lane] = @intCast(lane / pattern.len * pattern.len + @as(usize, @intCast(pattern[lane % pattern.len])));
    return out;
}

/// `pattern` repeated over `lanes` lanes.
fn repeated(comptime lanes: usize, comptime T: type, comptime pattern: []const T) @Vector(lanes, T) {
    var out: [lanes]T = undefined;
    for (0..lanes) |lane| out[lane] = pattern[lane % pattern.len];
    return out;
}

/// A row of `lanes` differences of `source` and `pred`.
inline fn differences(comptime lanes: usize, source: [*]const u8, pred: [*]const u8) @Vector(lanes, i16) {
    const from_source: @Vector(lanes, i16) = source[0..lanes].*;
    const from_pred: @Vector(lanes, i16) = pred[0..lanes].*;
    return from_source - from_pred;
}

/// The 4-point Hadamard transform within each group of four lanes.
inline fn hadamardLanes4(comptime lanes: usize, values: @Vector(lanes, i16)) @Vector(lanes, i16) {
    const pairs = @shuffle(i16, values, undefined, grouped(lanes, &.{ 0, 0, 2, 2 })) +
        @shuffle(i16, values, undefined, grouped(lanes, &.{ 1, 1, 3, 3 })) * repeated(lanes, i16, &.{ 1, -1, 1, -1 });
    return @shuffle(i16, pairs, undefined, grouped(lanes, &.{ 0, 1, 0, 1 })) +
        @shuffle(i16, pairs, undefined, grouped(lanes, &.{ 2, 3, 2, 3 })) * repeated(lanes, i16, &.{ 1, 1, -1, -1 });
}

/// The 8-point Hadamard transform within each group of eight lanes.
inline fn hadamardLanes8(comptime lanes: usize, values: @Vector(lanes, i16)) @Vector(lanes, i16) {
    const pairs = @shuffle(i16, values, undefined, grouped(lanes, &.{ 0, 0, 2, 2, 4, 4, 6, 6 })) +
        @shuffle(i16, values, undefined, grouped(lanes, &.{ 1, 1, 3, 3, 5, 5, 7, 7 })) * repeated(lanes, i16, &.{ 1, -1, 1, -1, 1, -1, 1, -1 });
    const quads = @shuffle(i16, pairs, undefined, grouped(lanes, &.{ 0, 1, 0, 1, 4, 5, 4, 5 })) +
        @shuffle(i16, pairs, undefined, grouped(lanes, &.{ 2, 3, 2, 3, 6, 7, 6, 7 })) * repeated(lanes, i16, &.{ 1, 1, -1, -1, 1, 1, -1, -1 });
    return @shuffle(i16, quads, undefined, grouped(lanes, &.{ 0, 1, 2, 3, 0, 1, 2, 3 })) +
        @shuffle(i16, quads, undefined, grouped(lanes, &.{ 4, 5, 6, 7, 4, 5, 6, 7 })) * repeated(lanes, i16, &.{ 1, 1, 1, 1, -1, -1, -1, -1 });
}

/// The SATD of the 4x4 blocks of a strip `lanes` wide and four high:
/// each block's sum of magnitudes halved (rounded up), added up.
inline fn satdStrip(comptime lanes: usize, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    const row0 = differences(lanes, source, pred);
    const row1 = differences(lanes, source + source_stride, pred + pred_stride);
    const row2 = differences(lanes, source + 2 * source_stride, pred + 2 * pred_stride);
    const row3 = differences(lanes, source + 3 * source_stride, pred + 3 * pred_stride);
    const sum01 = row0 + row1;
    const diff01 = row0 - row1;
    const sum23 = row2 + row3;
    const diff23 = row2 - row3;
    const Wide = @Vector(lanes, u32);
    const magnitudes: Wide = @as(Wide, @abs(hadamardLanes4(lanes, sum01 + sum23))) + @as(Wide, @abs(hadamardLanes4(lanes, diff01 + diff23))) +
        @as(Wide, @abs(hadamardLanes4(lanes, sum01 - sum23))) + @as(Wide, @abs(hadamardLanes4(lanes, diff01 - diff23)));
    // Each block's sum in all four of its lanes.
    const pairs = magnitudes + @shuffle(u32, magnitudes, undefined, grouped(lanes, &.{ 1, 0, 3, 2 }));
    const blocks = pairs + @shuffle(u32, pairs, undefined, grouped(lanes, &.{ 2, 3, 0, 1 }));
    const halved = (blocks + @as(Wide, @splat(1))) >> @splat(1);
    return @reduce(.Add, halved) / 4;
}

/// The SATD of the 4x4 block at `source` against the prediction at
/// `pred`: the sum of the magnitudes of the Hadamard transform of their
/// difference, halved.
pub fn satd4(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    return satdStrip(4, source, source_stride, pred, pred_stride);
}

/// The SATD of a block `width` by `height` (multiples of 4), as its 4x4
/// blocks'.
pub fn satd(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: usize, height: usize) u32 {
    var total: u32 = 0;
    var y: usize = 0;
    while (y < height) : (y += 4) {
        const source_rows = source + y * source_stride;
        const pred_rows = pred + y * pred_stride;
        switch (width) {
            16 => total += satdStrip(16, source_rows, source_stride, pred_rows, pred_stride),
            8 => total += satdStrip(8, source_rows, source_stride, pred_rows, pred_stride),
            else => {
                var x: usize = 0;
                while (x < width) : (x += 4) total += satdStrip(4, source_rows + x, source_stride, pred_rows + x, pred_stride);
            },
        }
    }
    return total;
}

/// The SA8D of the 8x8 blocks of a strip `lanes` wide and eight high:
/// each block's sum of magnitudes, a quarter of it (rounded), added up.
inline fn sa8dStrip(comptime lanes: usize, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    var rows: [8]@Vector(lanes, i16) = undefined;
    for (0..8) |row| rows[row] = differences(lanes, source + row * source_stride, pred + row * pred_stride);
    // Down the rows: three rounds of sums and differences.
    inline for (.{ 1, 2, 4 }) |width| {
        inline for (0..8) |at| {
            if (at & width == 0) {
                const first = rows[at];
                const second = rows[at + width];
                rows[at] = first + second;
                rows[at + width] = first - second;
            }
        }
    }
    const Wide = @Vector(lanes, u32);
    var magnitudes: Wide = @splat(0);
    for (rows) |row| magnitudes += @as(Wide, @abs(hadamardLanes8(lanes, row)));
    var total: u32 = 0;
    inline for (0..lanes / 8) |block| {
        const lanes8: @Vector(8, u32) = @shuffle(u32, magnitudes, undefined, grouped(8, &.{ block * 8, block * 8 + 1, block * 8 + 2, block * 8 + 3, block * 8 + 4, block * 8 + 5, block * 8 + 6, block * 8 + 7 }));
        total += (@reduce(.Add, lanes8) + 2) >> 2;
    }
    return total;
}

/// The SA8D of the 8x8 block at `source` against the prediction at
/// `pred`: the sum of the magnitudes of the 8x8 Hadamard transform of
/// their difference, a quarter of it. On a residual of detail it is
/// about the SATD of the four 4x4 blocks; on a smooth one less, as the
/// 8x8 transform takes it in fewer levels - what the choice of the
/// transform weighs.
pub fn sa8d(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    return sa8dStrip(8, source, source_stride, pred, pred_stride);
}

/// The SA8D of a block `width` by `height` (multiples of 8), as its 8x8
/// blocks'.
pub fn sa8dBlocks(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: usize, height: usize) u32 {
    var total: u32 = 0;
    var y: usize = 0;
    while (y < height) : (y += 8) {
        const source_rows = source + y * source_stride;
        const pred_rows = pred + y * pred_stride;
        if (width == 16) {
            total += sa8dStrip(16, source_rows, source_stride, pred_rows, pred_stride);
        } else {
            var x: usize = 0;
            while (x < width) : (x += 8) total += sa8dStrip(8, source_rows + x, source_stride, pred_rows + x, pred_stride);
        }
    }
    return total;
}

/// The sum of absolute differences of a block `width` by `height`: what
/// the motion search's whole-sample steps weigh, where the SATD's
/// transform would cost more than it tells.
pub fn sad(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: usize, height: usize) u32 {
    return switch (width) {
        16 => sadRows(16, source, source_stride, pred, pred_stride, height),
        8 => sadRows(8, source, source_stride, pred, pred_stride, height),
        else => sadRows(4, source, source_stride, pred, pred_stride, height),
    };
}

inline fn sadRows(comptime lanes: usize, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, height: usize) u32 {
    // A row's differences are at most 255: sixteen bits hold 257 rows.
    var sums: @Vector(lanes, u16) = @splat(0);
    for (0..height) |row| {
        const from_source: @Vector(lanes, u8) = (source + row * source_stride)[0..lanes].*;
        const from_pred: @Vector(lanes, u8) = (pred + row * pred_stride)[0..lanes].*;
        sums += @as(@Vector(lanes, u16), @max(from_source, from_pred) - @min(from_source, from_pred));
    }
    return @reduce(.Add, @as(@Vector(lanes, u32), sums));
}

/// The bits of ue(v).
pub fn ueBits(value: u32) u32 {
    const code: u64 = @as(u64, value) + 1;
    return 2 * (63 - @as(u32, @clz(code))) + 1;
}

/// The bits of se(v).
pub fn seBits(value: i32) u32 {
    const magnitude: u32 = @abs(value);
    return ueBits(if (value > 0) 2 * magnitude - 1 else 2 * magnitude);
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

/// The SATD of a 4x4 block worked out a sample at a time: what the
/// vectors must give.
fn satd4Reference(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    var rows: [16]i32 = undefined;
    for (0..4) |row| {
        var line: [4]i32 = undefined;
        for (0..4) |column| line[column] = @as(i32, source[row * source_stride + column]) - pred[row * pred_stride + column];
        hadamardReference(4, &line);
        rows[row * 4 ..][0..4].* = line;
    }
    var total: u32 = 0;
    for (0..4) |column| {
        var line: [4]i32 = undefined;
        for (0..4) |row| line[row] = rows[row * 4 + column];
        hadamardReference(4, &line);
        for (line) |value| total += @abs(value);
    }
    return (total + 1) >> 1;
}

fn sa8dReference(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    var rows: [64]i32 = undefined;
    for (0..8) |row| {
        var line: [8]i32 = undefined;
        for (0..8) |column| line[column] = @as(i32, source[row * source_stride + column]) - pred[row * pred_stride + column];
        hadamardReference(8, &line);
        rows[row * 8 ..][0..8].* = line;
    }
    var total: u32 = 0;
    for (0..8) |column| {
        var line: [8]i32 = undefined;
        for (0..8) |row| line[row] = rows[row * 8 + column];
        hadamardReference(8, &line);
        for (line) |value| total += @abs(value);
    }
    return (total + 2) >> 2;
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

test "SATD of a flat difference is its DC alone; SAD; ue's and se's bits; lambda grows with QP" {
    const source: [16]u8 = @splat(110);
    const pred: [16]u8 = @splat(100);
    // Hadamard of sixteen 10s: 160 at the DC, halved.
    try testing.expectEqual(@as(u32, 80), satd4(&source, 4, &pred, 4));
    try testing.expectEqual(@as(u32, 0), satd4(&source, 4, &source, 4));
    try testing.expectEqual(@as(u32, 1), ueBits(0));
    try testing.expectEqual(@as(u32, 3), ueBits(1));
    try testing.expectEqual(@as(u32, 3), ueBits(2));
    try testing.expectEqual(@as(u32, 5), ueBits(3));
    try testing.expectEqual(@as(u32, 1), seBits(0));
    try testing.expectEqual(@as(u32, 3), seBits(1));
    try testing.expectEqual(@as(u32, 3), seBits(-1));
    try testing.expectEqual(@as(u32, 5), seBits(-2));
    try testing.expectEqual(@as(u32, 160), sad(&source, 4, &pred, 4, 4, 4));
    try testing.expect(lambda[34] > lambda[22]);
    try testing.expectEqual(@as(u32, 15), lambda[12]);
    // An 8x8 block of 10s: 640 at the DC, a quarter.
    const source8: [64]u8 = @splat(110);
    const pred8: [64]u8 = @splat(100);
    try testing.expectEqual(@as(u32, 160), sa8d(&source8, 8, &pred8, 8));
}

test "the vectors' SAD, SATD and SA8D are those worked out a sample at a time, on random blocks of every size" {
    var source: [48 * 48]u8 = undefined;
    var pred: [48 * 48]u8 = undefined;
    var seed: u32 = 0x9E3779B9;
    for (0..400) |round| {
        for (&source, &pred) |*from_source, *from_pred| {
            seed = seed *% 1664525 +% 1013904223;
            from_source.* = @truncate(seed >> 24);
            seed = seed *% 1664525 +% 1013904223;
            // Every third round unrelated, else near: both extremes.
            from_pred.* = if (round % 3 == 0) @truncate(seed >> 24) else from_source.* +% @as(u8, @truncate(seed >> 29)) -% 3;
        }
        const offset = (round % 16) * 48 + round % 13;
        const block_source = source[offset..].ptr;
        const block_pred = pred[offset + 49 + round % 7 ..].ptr;
        for ([_][2]usize{ .{ 16, 16 }, .{ 16, 8 }, .{ 8, 16 }, .{ 8, 8 }, .{ 8, 4 }, .{ 4, 8 }, .{ 4, 4 } }) |size| {
            var sad_reference: u32 = 0;
            for (0..size[1]) |row| {
                for (0..size[0]) |column| sad_reference += @abs(@as(i32, block_source[row * 48 + column]) - block_pred[row * 48 + column]);
            }
            try testing.expectEqual(sad_reference, sad(block_source, 48, block_pred, 48, size[0], size[1]));
            var satd_reference: u32 = 0;
            var y: usize = 0;
            while (y < size[1]) : (y += 4) {
                var x: usize = 0;
                while (x < size[0]) : (x += 4) satd_reference += satd4Reference(block_source + y * 48 + x, 48, block_pred + y * 48 + x, 48);
            }
            try testing.expectEqual(satd_reference, satd(block_source, 48, block_pred, 48, size[0], size[1]));
            if (size[0] % 8 != 0 or size[1] % 8 != 0) continue;
            var sa8d_reference: u32 = 0;
            y = 0;
            while (y < size[1]) : (y += 8) {
                var x: usize = 0;
                while (x < size[0]) : (x += 8) sa8d_reference += sa8dReference(block_source + y * 48 + x, 48, block_pred + y * 48 + x, 48);
            }
            try testing.expectEqual(sa8d_reference, sa8dBlocks(block_source, 48, block_pred, 48, size[0], size[1]));
        }
        try testing.expectEqual(sa8dReference(block_source, 48, block_pred, 48), sa8d(block_source, 48, block_pred, 48));
    }
}
