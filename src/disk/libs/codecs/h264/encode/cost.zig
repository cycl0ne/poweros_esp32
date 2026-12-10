// SPDX-License-Identifier: MIT
//! What a choice costs: the distortion of a prediction as the SATD of its
//! residual - the sum of the magnitudes of its 4x4 Hadamard transform,
//! which is closer to the bits the residual will take than the plain sum
//! of differences - plus the bits the choice itself takes, weighed by
//! lambda.
//!
//! Costs are in sixteenths: a SATD counts 16 for each unit, a bit
//! `lambda[qp]`. Lambda is the usual one for costs measured as sums of
//! differences, the square root of the mode decision's 0.85 *
//! 2^((QP - 12) / 3): a bit is worth more of the picture's detail the
//! coarser it is quantised.

/// Lambda by QP, in sixteenths.
pub const lambda: [52]u32 = blk: {
    var table: [52]u32 = undefined;
    for (&table, 0..) |*entry, qp| {
        const value: f64 = @sqrt(0.85 * @exp2((@as(f64, @floatFromInt(qp)) - 12.0) / 3.0));
        entry.* = @max(1, @as(u32, @intFromFloat(@round(value * 16.0))));
    }
    break :blk table;
};

/// The SATD of the 4x4 block at `source` against the prediction at
/// `pred`: the sum of the magnitudes of the Hadamard transform of their
/// difference, halved.
pub fn satd4(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    var rows: [16]i32 = undefined;
    for (0..4) |row| {
        const source_row = source + row * source_stride;
        const pred_row = pred + row * pred_stride;
        const d0 = @as(i32, source_row[0]) - pred_row[0];
        const d1 = @as(i32, source_row[1]) - pred_row[1];
        const d2 = @as(i32, source_row[2]) - pred_row[2];
        const d3 = @as(i32, source_row[3]) - pred_row[3];
        const sum01 = d0 + d1;
        const diff01 = d0 - d1;
        const sum23 = d2 + d3;
        const diff23 = d2 - d3;
        rows[row * 4 + 0] = sum01 + sum23;
        rows[row * 4 + 1] = diff01 + diff23;
        rows[row * 4 + 2] = sum01 - sum23;
        rows[row * 4 + 3] = diff01 - diff23;
    }
    var total: u32 = 0;
    for (0..4) |column| {
        const t0 = rows[0 * 4 + column];
        const t1 = rows[1 * 4 + column];
        const t2 = rows[2 * 4 + column];
        const t3 = rows[3 * 4 + column];
        const sum01 = t0 + t1;
        const diff01 = t0 - t1;
        const sum23 = t2 + t3;
        const diff23 = t2 - t3;
        total += @abs(sum01 + sum23) + @abs(diff01 + diff23) + @abs(sum01 - sum23) + @abs(diff01 - diff23);
    }
    return (total + 1) >> 1;
}

/// The SATD of a block `width` by `height` (multiples of 4), as its 4x4
/// blocks'.
pub fn satd(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: usize, height: usize) u32 {
    var total: u32 = 0;
    var y: usize = 0;
    while (y < height) : (y += 4) {
        var x: usize = 0;
        while (x < width) : (x += 4) total += satd4(source + y * source_stride + x, source_stride, pred + y * pred_stride + x, pred_stride);
    }
    return total;
}

/// One line of the 8x8 Hadamard transform, in place.
inline fn hadamard8(line: *[8]i32) void {
    var width: usize = 1;
    while (width < 8) : (width *= 2) {
        var start: usize = 0;
        while (start < 8) : (start += 2 * width) {
            for (start..start + width) |at| {
                const first = line[at];
                const second = line[at + width];
                line[at] = first + second;
                line[at + width] = first - second;
            }
        }
    }
}

/// The SA8D of the 8x8 block at `source` against the prediction at
/// `pred`: the sum of the magnitudes of the 8x8 Hadamard transform of
/// their difference, a quarter of it. On a residual of detail it is
/// about the SATD of the four 4x4 blocks; on a smooth one less, as the
/// 8x8 transform takes it in fewer levels - what the choice of the
/// transform weighs.
pub fn sa8d(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    var rows: [64]i32 = undefined;
    for (0..8) |row| {
        var line: [8]i32 = undefined;
        for (0..8) |column| line[column] = @as(i32, source[row * source_stride + column]) - pred[row * pred_stride + column];
        hadamard8(&line);
        rows[row * 8 ..][0..8].* = line;
    }
    var total: u32 = 0;
    for (0..8) |column| {
        var line: [8]i32 = undefined;
        for (0..8) |row| line[row] = rows[row * 8 + column];
        hadamard8(&line);
        for (line) |value| total += @abs(value);
    }
    return (total + 2) >> 2;
}

/// The SA8D of a block `width` by `height` (multiples of 8), as its 8x8
/// blocks'.
pub fn sa8dBlocks(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: usize, height: usize) u32 {
    var total: u32 = 0;
    var y: usize = 0;
    while (y < height) : (y += 8) {
        var x: usize = 0;
        while (x < width) : (x += 8) total += sa8d(source + y * source_stride + x, source_stride, pred + y * pred_stride + x, pred_stride);
    }
    return total;
}

/// The sum of absolute differences of a block `width` by `height`: what
/// the motion search's whole-sample steps weigh, where the SATD's
/// transform would cost more than it tells.
pub fn sad(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: usize, height: usize) u32 {
    var total: u32 = 0;
    for (0..height) |row| {
        const source_row = source + row * source_stride;
        const pred_row = pred + row * pred_stride;
        for (0..width) |column| total += @abs(@as(i32, source_row[column]) - pred_row[column]);
    }
    return total;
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

/// The bits of a motion vector difference: se(v) of each component.
pub fn mvdBits(mv: [2]i32, predicted: [2]i32) u32 {
    return seBits(mv[0] - predicted[0]) + seBits(mv[1] - predicted[1]);
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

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
    // An 8x8 block of 10s: 640 at the DC, a quarter.
    const source8: [64]u8 = @splat(110);
    const pred8: [64]u8 = @splat(100);
    try testing.expectEqual(@as(u32, 160), sa8d(&source8, 8, &pred8, 8));
    try testing.expect(lambda[34] > lambda[22]);
    try testing.expectEqual(@as(u32, 15), lambda[12]);
}
