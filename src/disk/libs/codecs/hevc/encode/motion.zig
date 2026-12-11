// SPDX-License-Identifier: MIT
//! The motion search: the vector of a prediction block into the
//! reference picture, to a quarter sample, by what its prediction leaves
//! of the block and what the vector costs to say.
//!
//! **The reference** is kept as four planes of its luma, each `margin`
//! samples wider on every side, the picture's edge repeated into them as
//! the prediction repeats it (8-222): the samples at whole positions, and
//! those half a sample across, half down, and half both ways - made by
//! the decoder's own eight-tap filter (../inter.zig), so that a vector to
//! a whole or half position finds the samples its prediction will have.
//! A quarter position is first looked at as the mean of the two
//! half-sample lattice points nearest to it on either side, which is near
//! the filter's sample and needs no filtering; the quarter position that
//! wins is then predicted by the decoder's filter from the whole-sample
//! plane and held against the best half position - all eight of them
//! are, when the search is asked to look hard (`Block.exact`).
//!
//! **The search** starts from the vectors it is given - the block's
//! predictors, its merge candidates', the larger block's around it,
//! none - and takes the best by SAD plus the vector's bits. From there a
//! hexagon of six points two samples apart moves until its centre is the
//! best, then a diamond of four one sample apart, by SAD; then the eight
//! half positions around the best and the eight quarter positions
//! around that, by SATD. A vector costs `lambda * bits`, its bits those
//! of its difference to the nearer predictor (cost.zig's `mvdBits`).

const common = @import("../common.zig");
const inter = @import("../inter.zig");
const cost = @import("cost.zig");

/// What the search works in: a block's samples made, and the filter's
/// rows.
pub const Scratch = struct {
    samples: [64 * 64]u8 = undefined,
    filter: inter.Work = undefined,
};

/// The samples the planes reach past the picture's edge on each side.
pub const margin: u32 = 80;
/// How far a vector may point past the picture's edge, in samples: the
/// margin less what the filters and the means look past a block.
const reach: i32 = margin - 8;

/// A reference picture's luma as the search reads it.
pub const Reference = struct {
    /// Whole, half across, half down, half both: (y + margin) * stride +
    /// x + margin is the sample at (x, y) of the picture.
    planes: [4][*]u8 = undefined,
    stride: usize = 0,
    width: u32 = 0,
    height: u32 = 0,

    /// The bytes four planes of a picture of `width` x `height` take.
    pub fn bytes(width: u32, height: u32) usize {
        return 4 * @as(usize, width + 2 * margin) * (height + 2 * margin);
    }

    /// The planes placed in `memory` (`bytes` of them) for a picture of
    /// `width` x `height`.
    pub fn place(ref: *Reference, memory: [*]u8, width: u32, height: u32) void {
        ref.width = width;
        ref.height = height;
        ref.stride = width + 2 * margin;
        const size = ref.stride * (height + 2 * margin);
        for (0..4) |p| ref.planes[p] = memory + p * size;
    }

    /// The planes made from `store`'s luma.
    pub fn make(ref: *Reference, store: *const common.Store, work: *inter.Work) void {
        const plane: inter.Plane(u8) = .{
            .data = store.planes[0],
            .stride = store.stride[0],
            .width = @intCast(store.width[0]),
            .height = @intCast(store.height[0]),
        };
        const total_w = ref.width + 2 * margin;
        const total_h = ref.height + 2 * margin;
        var scratch: [64 * 64]i32 = undefined;
        for (0..4) |p| {
            const fx: u32 = if (p & 1 != 0) 2 else 0;
            const fy: u32 = if (p & 2 != 0) 2 else 0;
            var ty: u32 = 0;
            while (ty < total_h) : (ty += 64) {
                const h = @min(64, total_h - ty);
                var tx: u32 = 0;
                while (tx < total_w) : (tx += 64) {
                    const w = @min(64, total_w - tx);
                    const out: inter.Out(u8) = .{ .pred = &scratch, .pred_stride = 64, .pic = ref.planes[p] + ty * ref.stride + tx, .pic_stride = ref.stride };
                    const x: i32 = @as(i32, @intCast(tx)) - @as(i32, margin);
                    const y: i32 = @as(i32, @intCast(ty)) - @as(i32, margin);
                    inter.luma(u8, .uni, work, plane, x, y, fx, fy, w, h, 8, out);
                }
            }
        }
    }

    /// The samples at whole or half lattice position (qx, qy) - quarter
    /// samples, each even - of the picture.
    inline fn lattice(ref: *const Reference, qx: i32, qy: i32) [*]const u8 {
        const p: usize = @as(usize, @intCast(qx & 2)) >> 1 | @as(usize, @intCast(qy & 2));
        const x: usize = @intCast((qx >> 2) + @as(i32, margin));
        const y: usize = @intCast((qy >> 2) + @as(i32, margin));
        return ref.planes[p] + y * ref.stride + x;
    }

    /// The block of `w` x `h` at (x, y) moved by `mv` quarter samples: where
    /// its samples are, or made in `scratch` (stride 64) for a quarter
    /// position - the mean of two lattice points, or with `exact` by the
    /// decoder's filter.
    pub fn block(ref: *const Reference, x: u32, y: u32, mv: [2]i32, w: u32, h: u32, scratch: *Scratch, exact: bool) struct { samples: [*]const u8, stride: usize } {
        const qx = @as(i32, @intCast(x)) * 4 + mv[0];
        const qy = @as(i32, @intCast(y)) * 4 + mv[1];
        if (qx & 1 == 0 and qy & 1 == 0) return .{ .samples = ref.lattice(qx, qy), .stride = ref.stride };
        if (exact) {
            // The whole-sample plane with its margin is the picture as the
            // prediction reads it, edges repeated: a vector in `bounds`
            // keeps the filter's reach inside it.
            const plane: inter.Plane(u8) = .{
                .data = ref.planes[0],
                .stride = ref.stride,
                .width = @intCast(ref.stride),
                .height = @intCast(ref.height + 2 * margin),
            };
            var unused: [1]i32 = undefined;
            const out: inter.Out(u8) = .{ .pred = &unused, .pred_stride = 0, .pic = &scratch.samples, .pic_stride = 64 };
            inter.luma(u8, .uni, &scratch.filter, plane, (qx >> 2) + @as(i32, margin), (qy >> 2) + @as(i32, margin), @intCast(qx & 3), @intCast(qy & 3), w, h, 8, out);
            return .{ .samples = &scratch.samples, .stride = 64 };
        }
        // The lattice points either side: (lower x, upper y) and (upper x,
        // lower y), each axis's odd quarter between its two.
        const lo_x = qx & ~@as(i32, 1);
        const hi_x = (qx + 1) & ~@as(i32, 1);
        const lo_y = qy & ~@as(i32, 1);
        const hi_y = (qy + 1) & ~@as(i32, 1);
        const first = ref.lattice(lo_x, hi_y);
        const second = ref.lattice(hi_x, lo_y);
        for (0..h) |row| {
            const a = first + row * ref.stride;
            const b = second + row * ref.stride;
            const out = scratch.samples[row * 64 ..];
            for (0..w) |column| out[column] = @intCast((@as(u32, a[column]) + b[column] + 1) >> 1);
        }
        return .{ .samples = &scratch.samples, .stride = 64 };
    }
};

/// What a search is about: the block, its source, and what a vector
/// costs.
pub const Block = struct {
    source: [*]const u8,
    source_stride: usize,
    x: u32,
    y: u32,
    w: u32,
    h: u32,
    /// The vector predictors, quarter samples.
    predictors: [2][2]i32,
    /// SATD per bit, in 1/256 (cost.zig's `lambdaRough`).
    lambda: u32,
    /// Every quarter position looked at through the decoder's filter,
    /// not only the one that wins.
    exact: bool = false,
};

/// A vector found, and its cost: SATD plus its bits.
pub const Found = struct { mv: [2]i32, cost: u32 };

/// The bits of `mv` against the nearer predictor.
pub fn vectorBits(block: *const Block, mv: [2]i32) u32 {
    var least: u32 = ~@as(u32, 0);
    for (block.predictors) |predictor| {
        least = @min(least, cost.mvdBits(mv[0] - predictor[0]) + cost.mvdBits(mv[1] - predictor[1]));
    }
    return least;
}

const Metric = enum { sad, satd };

/// The cost of `mv` for `block`, by `metric`.
fn costOf(ref: *const Reference, block: *const Block, mv: [2]i32, comptime metric: Metric, scratch: *Scratch, exact: bool) u32 {
    const at = ref.block(block.x, block.y, mv, block.w, block.h, scratch, exact);
    const distortion = switch (metric) {
        .sad => cost.sad(block.source, block.source_stride, at.samples, at.stride, block.w, block.h),
        .satd => cost.satd(block.source, block.source_stride, at.samples, at.stride, block.w, block.h),
    };
    return distortion + ((block.lambda * vectorBits(block, mv)) >> 8);
}

/// The vectors a block at (x, y) of `w` x `h` may have, quarter samples:
/// [x least, x most, y least, y most].
fn bounds(ref: *const Reference, block: *const Block) [4]i32 {
    const x: i32 = @intCast(block.x);
    const y: i32 = @intCast(block.y);
    return .{
        (-reach - x) * 4,
        (@as(i32, @intCast(ref.width)) + reach - @as(i32, @intCast(block.w)) - x) * 4,
        (-reach - y) * 4,
        (@as(i32, @intCast(ref.height)) + reach - @as(i32, @intCast(block.h)) - y) * 4,
    };
}

inline fn inside(limits: [4]i32, mv: [2]i32) bool {
    return mv[0] >= limits[0] and mv[0] <= limits[1] and mv[1] >= limits[2] and mv[1] <= limits[3];
}

/// Whether the planes hold what `block` at `mv` reads.
pub fn fits(ref: *const Reference, block: *const Block, mv: [2]i32) bool {
    return inside(bounds(ref, block), mv);
}

/// The search of `block` from `starts`; `range` the most whole samples
/// the hexagon moves from where it began.
pub fn search(ref: *const Reference, block: *const Block, starts: []const [2]i32, range: i32, scratch: *Scratch) Found {
    const limits = bounds(ref, block);
    var best: Found = .{ .mv = .{ 0, 0 }, .cost = costOf(ref, block, .{ 0, 0 }, .sad, scratch, false) };
    for (starts) |start| {
        // Whole samples, the nearest.
        const mv = [2]i32{ (start[0] + 2) & ~@as(i32, 3), (start[1] + 2) & ~@as(i32, 3) };
        if (!inside(limits, mv) or (mv[0] == best.mv[0] and mv[1] == best.mv[1])) continue;
        const value = costOf(ref, block, mv, .sad, scratch, false);
        if (value < best.cost) best = .{ .mv = mv, .cost = value };
    }
    // The hexagon, two samples across.
    const hexagon = [6][2]i32{ .{ -8, 0 }, .{ 8, 0 }, .{ -4, -8 }, .{ 4, -8 }, .{ -4, 8 }, .{ 4, 8 } };
    const origin = best.mv;
    var moves: u32 = 0;
    while (moves < 64) : (moves += 1) {
        var next = best;
        for (hexagon) |step| {
            const mv = [2]i32{ best.mv[0] + step[0], best.mv[1] + step[1] };
            if (!inside(limits, mv) or @abs(mv[0] - origin[0]) > range * 4 or @abs(mv[1] - origin[1]) > range * 4) continue;
            const value = costOf(ref, block, mv, .sad, scratch, false);
            if (value < next.cost) next = .{ .mv = mv, .cost = value };
        }
        if (next.mv[0] == best.mv[0] and next.mv[1] == best.mv[1]) break;
        best = next;
    }
    best = refine(ref, block, best, 4, .sad, limits, scratch, false, false);
    // Half and quarter positions by SATD; the quarter position that wins
    // weighed again through the filter.
    best.cost = costOf(ref, block, best.mv, .satd, scratch, false);
    best = refine(ref, block, best, 2, .satd, limits, scratch, true, false);
    const half = best;
    best = refine(ref, block, half, 1, .satd, limits, scratch, true, block.exact);
    if (!block.exact and (best.mv[0] != half.mv[0] or best.mv[1] != half.mv[1])) {
        best.cost = costOf(ref, block, best.mv, .satd, scratch, true);
        if (best.cost >= half.cost) best = half;
    }
    return best;
}

/// The points `step` quarter samples around `best` - four, or eight with
/// the corners - and the best of them.
fn refine(ref: *const Reference, block: *const Block, from: Found, step: i32, comptime metric: Metric, limits: [4]i32, scratch: *Scratch, corners: bool, exact: bool) Found {
    const points = [8][2]i32{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 }, .{ -1, -1 }, .{ 1, -1 }, .{ -1, 1 }, .{ 1, 1 } };
    const count: usize = if (corners) 8 else 4;
    var best = from;
    for (points[0..count]) |point| {
        const mv = [2]i32{ from.mv[0] + point[0] * step, from.mv[1] + point[1] * step };
        if (!inside(limits, mv)) continue;
        const value = costOf(ref, block, mv, metric, scratch, exact);
        if (value < best.cost) best = .{ .mv = mv, .cost = value };
    }
    return best;
}

/// The cost of a block at `mv` as `search` weighs its last steps: SATD
/// plus the vector's bits.
pub fn satdAt(ref: *const Reference, block: *const Block, mv: [2]i32, scratch: *Scratch) u32 {
    return costOf(ref, block, mv, .satd, scratch, true);
}

/// The SATD of a block at `mv` alone, without the vector's bits; a
/// quarter position through the decoder's filter.
pub fn distortionAt(ref: *const Reference, block: *const Block, mv: [2]i32, scratch: *Scratch) u32 {
    const at = ref.block(block.x, block.y, mv, block.w, block.h, scratch, true);
    return cost.satd(block.source, block.source_stride, at.samples, at.stride, block.w, block.h);
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;

test "a picture moved by a whole and by a half sample is found where it was moved to" {
    const width = 64;
    const height = 48;
    var samples: [width * height]u8 = undefined;
    for (0..height) |y| {
        for (0..width) |x| {
            const fx: f64 = @floatFromInt(x);
            const fy: f64 = @floatFromInt(y);
            samples[y * width + x] = @intFromFloat(128 + 60 * @sin(fx * 0.37) * @cos(fy * 0.23) + 30 * @sin((fx + fy) * 0.11));
        }
    }
    var store: common.Store = .{};
    store.planes = .{ &samples, &samples, &samples };
    store.stride = .{ width, width, width };
    store.width = .{ width, width, width };
    store.height = .{ height, height, height };
    const memory = try testing.allocator.alloc(u8, Reference.bytes(width, height));
    defer testing.allocator.free(memory);
    var ref: Reference = .{};
    ref.place(memory.ptr, width, height);
    const work = try testing.allocator.create(inter.Work);
    defer testing.allocator.destroy(work);
    ref.make(&store, work);
    const scratch = try testing.allocator.create(Scratch);
    defer testing.allocator.destroy(scratch);
    // A block of the reference at (20, 12) + (3, -2) is the source of a
    // block at (20, 12): its vector is (12, -8) quarter samples.
    const moved = ref.block(20, 12, .{ 12, -8 }, 16, 16, scratch, false);
    var source: [16 * 16]u8 = undefined;
    for (0..16) |row| @memcpy(source[row * 16 ..][0..16], moved.samples[row * moved.stride ..][0..16]);
    var block: Block = .{ .source = &source, .source_stride = 16, .x = 20, .y = 12, .w = 16, .h = 16, .predictors = .{ .{ 0, 0 }, .{ 0, 0 } }, .lambda = 256 };
    var found = search(&ref, &block, &.{}, 16, scratch);
    try testing.expectEqual([2]i32{ 12, -8 }, found.mv);
    // A half position: (6, 2) quarter samples.
    const half = ref.block(20, 12, .{ 6, 2 }, 16, 16, scratch, false);
    for (0..16) |row| @memcpy(source[row * 16 ..][0..16], half.samples[row * half.stride ..][0..16]);
    block.predictors = .{ .{ 4, 0 }, .{ 0, 0 } };
    found = search(&ref, &block, &.{.{ 4, 4 }}, 16, scratch);
    try testing.expectEqual([2]i32{ 6, 2 }, found.mv);
    // The half plane is the decoder's prediction at that position.
    var predicted: [16 * 16]u8 = undefined;
    var keep: [64 * 64]i32 = undefined;
    const plane: inter.Plane(u8) = .{ .data = &samples, .stride = width, .width = width, .height = height };
    inter.luma(u8, .uni, work, plane, 21, 12, 2, 2, 16, 16, 8, .{ .pred = &keep, .pred_stride = 64, .pic = &predicted, .pic_stride = 16 });
    try testing.expectEqualSlices(u8, &predicted, &source);
    // A quarter position through the filter, past the picture's edge
    // too, is the decoder's prediction there.
    for ([_][2]i32{ .{ 5, -3 }, .{ -87, 1 }, .{ 3, 150 } }) |mv| {
        const exact = ref.block(20, 12, mv, 16, 16, scratch, true);
        inter.luma(u8, .uni, work, plane, 20 + (mv[0] >> 2), 12 + (mv[1] >> 2), @intCast(mv[0] & 3), @intCast(mv[1] & 3), 16, 16, 8, .{ .pred = &keep, .pred_stride = 64, .pic = &predicted, .pic_stride = 16 });
        for (0..16) |row| try testing.expectEqualSlices(u8, predicted[row * 16 ..][0..16], exact.samples[row * exact.stride ..][0..16]);
    }
}
