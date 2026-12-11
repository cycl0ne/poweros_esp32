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
//! half-sample lattice points nearest to it on either side (`lattice`),
//! which is near the filter's sample and needs no filtering; the quarter
//! position that wins is then predicted by the decoder's filter from the
//! whole-sample plane and held against the best half position - all
//! eight of them are, when the search is asked to look hard
//! (`Block.exact`).
//!
//! **The search** is videoencode.library's MotionSearch. It starts from
//! no motion and the vectors it is given - the block's predictors, its
//! merge candidates', the larger block's around it - and takes the best
//! by SAD plus the vector's bits. From there a hexagon of six points two
//! samples apart moves until its centre is the best, then a diamond of
//! four one sample apart, by SAD; then the eight half positions around
//! the best and the eight quarter positions around that, by SATD, a
//! quarter position through `predict` where the filter is wanted. A
//! vector costs `lambda * bits`, its bits those of its difference to the
//! nearer predictor (cost.zig's `mvdBits`, `vectorRates`).

const sdk = @import("sdk");
const ve = sdk.videoencode;
const utility = sdk.utility;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;
const common = @import("../common.zig");
const inter = @import("../inter.zig");
const cost = @import("cost.zig");

/// What the search works in: a block's samples made by the filter, the
/// means of two lattice points, and the filter's rows.
pub const Scratch = struct {
    samples: [64 * 64]u8 = undefined,
    means: [ve.VEWORK_STRIDE * 64]u8 = undefined,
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
    inline fn latticePoint(ref: *const Reference, qx: i32, qy: i32) [*]const u8 {
        const p: usize = @as(usize, @intCast(qx & 2)) >> 1 | @as(usize, @intCast(qy & 2));
        const x: usize = @intCast((qx >> 2) + @as(i32, margin));
        const y: usize = @intCast((qy >> 2) + @as(i32, margin));
        return ref.planes[p] + y * ref.stride + x;
    }

    /// The block of `w` x `h` at (x, y) moved by `mv` quarter samples: where
    /// its samples are, or for a quarter position made in `scratch`
    /// (stride 64) by the decoder's filter.
    pub fn block(ref: *const Reference, x: u32, y: u32, mv: [2]i32, w: u32, h: u32, scratch: *Scratch) struct { samples: [*]const u8, stride: usize } {
        const qx = @as(i32, @intCast(x)) * 4 + mv[0];
        const qy = @as(i32, @intCast(y)) * 4 + mv[1];
        if (qx & 1 == 0 and qy & 1 == 0) return .{ .samples = ref.latticePoint(qx, qy), .stride = ref.stride };
        // The whole-sample plane with its margin is the picture as the
        // prediction reads it, edges repeated: a vector in `bounds` keeps
        // the filter's reach inside it.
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

    /// The planes at the block at (x, y), as the search reads them.
    fn planesAt(ref: *const Reference, x: u32, y: u32) [4]?[*]const u8 {
        var at: [4]?[*]const u8 = undefined;
        for (&at, ref.planes) |*plane_at, plane| plane_at.* = plane + (y + margin) * ref.stride + x + margin;
        return at;
    }
};

/// A quarter position's samples, by its fraction: a whole or half
/// position is its plane's point, a quarter one the mean of the lattice
/// points on either side - (lower x, upper y) and (upper x, lower y),
/// each axis's odd quarter between its two.
const lattice: ve.VeLattice = blk: {
    var table: ve.VeLattice = undefined;
    for (0..16) |index| {
        const fraction_x: i32 = index & 3;
        const fraction_y: i32 = index >> 2;
        if (fraction_x & 1 == 0 and fraction_y & 1 == 0) {
            table[index] = .{ latticeAt(fraction_x, fraction_y), .{} };
        } else {
            table[index] = .{
                latticeAt(fraction_x & ~@as(i32, 1), (fraction_y + 1) & ~@as(i32, 1)),
                latticeAt((fraction_x + 1) & ~@as(i32, 1), fraction_y & ~@as(i32, 1)),
            };
        }
    }
    break :blk table;
};

/// The lattice point of whole or half position (qx, qy) from a whole
/// sample's place, quarter samples, each even and 0 to 4.
fn latticeAt(qx: i32, qy: i32) ve.VeLatticePoint {
    return .{ .plane = @intCast((qx & 2) >> 1 | (qy & 2)), .x = @intCast(qx >> 2), .y = @intCast(qy >> 2), .used = 1 };
}

/// The search's stages: a hexagon two samples across, then a diamond one
/// sample across; the half positions around the best and the quarter
/// positions around that, the sides before the corners.
const hexagon = [6][2]i8{ .{ -2, 0 }, .{ 2, 0 }, .{ -1, -2 }, .{ 1, -2 }, .{ -1, 2 }, .{ 1, 2 } };
const diamond = [4][2]i8{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 } };
const around = [8][2]i8{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 }, .{ -1, -1 }, .{ 1, -1 }, .{ -1, 1 }, .{ 1, 1 } };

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

/// What the `predict` hook of a search predicts from.
const Exact = struct {
    ref: *const Reference,
    block: *const Block,
    scratch: *Scratch,
};

/// The `predict` hook: a quarter position by the decoder's filter.
fn predictExact(hook: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const exact: *const Exact = @ptrCast(@alignCast(hook.data.?));
    const prediction: *ve.VePrediction = @ptrCast(@alignCast(message.?));
    const block = exact.block;
    const at = exact.ref.block(block.x, block.y, prediction.mv, block.w, block.h, exact.scratch);
    prediction.samples = at.samples;
    prediction.stride = at.stride;
    prediction.width = block.w;
    prediction.height = block.h;
    return 1;
}

/// The search of `block` from no motion and `starts`; `range` the most
/// whole samples the hexagon moves from where it began.
pub fn search(veb: *VideoEncodeBase, ref: *const Reference, block: *const Block, starts: []const [2]i32, range: i32, scratch: *Scratch) Found {
    const limits = bounds(ref, block);
    var all_starts: [most_starts + 1][2]i32 = undefined;
    all_starts[0] = .{ 0, 0 };
    @memcpy(all_starts[1..][0..starts.len], starts);
    const stages = [2]ve.VeMotionStage{
        .{ .points = &hexagon, .count = hexagon.len, .scale = 4, .rounds = 64, .flags = ve.VEMSF_RANGE },
        .{ .points = &diamond, .count = diamond.len, .scale = 4, .rounds = 1, .flags = 0 },
    };
    // The quarter position that wins weighed again through the filter,
    // or every one of them.
    const fine = [2]ve.VeMotionStage{
        .{ .points = &around, .count = around.len, .scale = 2, .rounds = 1, .flags = 0 },
        .{ .points = &around, .count = around.len, .scale = 1, .rounds = 1, .flags = if (block.exact) ve.VEMSF_EXACT else ve.VEMSF_CONFIRM },
    };
    const rates = cost.vectorRates(block.predictors, block.lambda);
    var exact: Exact = .{ .ref = ref, .block = block, .scratch = scratch };
    var hook: utility.Hook = .{ .entry = predictExact, .data = &exact };
    const motion_search: ve.VeMotionSearch = .{
        .source = block.source,
        .source_stride = block.source_stride,
        .planes = ref.planesAt(block.x, block.y),
        .plane_stride = ref.stride,
        .starts = &all_starts,
        .stages = &stages,
        .fine_stages = &fine,
        .lattice = &lattice,
        .predict = &hook,
        .rates = &rates,
        .rate_hook = null,
        .work = &scratch.means,
        .width = block.w,
        .height = block.h,
        .unit_shift = 2,
        .least = .{ limits[0], limits[2] },
        .most = .{ limits[1], limits[3] },
        .start_count = @intCast(1 + starts.len),
        .stage_count = stages.len,
        .fine_count = fine.len,
        .fine_metric = ve.VEDIST_SATD,
        .range = range * 4,
        .weight = 1,
        .flags = ve.VEMF_SKIP_OUTSIDE,
    };
    var found: ve.VeMotionFound = .{};
    veb.MotionSearch(&motion_search, &found);
    return .{ .mv = found.mv, .cost = found.cost };
}

/// The most vectors a search starts from besides no motion: a unit's
/// merge candidates, its two predictors and the larger unit's vector.
pub const most_starts = 8;

/// The SATD of a block at `mv` alone, without the vector's bits; a
/// quarter position through the decoder's filter.
pub fn distortionAt(veb: *VideoEncodeBase, ref: *const Reference, block: *const Block, mv: [2]i32, scratch: *Scratch) u32 {
    const at = ref.block(block.x, block.y, mv, block.w, block.h, scratch);
    return veb.BlockDistortion(ve.VEDIST_SATD, block.source, block.source_stride, at.samples, at.stride, block.w, block.h);
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;
const videoencode = @import("videoencode");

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
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const veb = videoencode.makeOnHost(&library);
    // A block of the reference at (20, 12) + (3, -2) is the source of a
    // block at (20, 12): its vector is (12, -8) quarter samples.
    const moved = ref.block(20, 12, .{ 12, -8 }, 16, 16, scratch);
    var source: [16 * 16]u8 = undefined;
    for (0..16) |row| @memcpy(source[row * 16 ..][0..16], moved.samples[row * moved.stride ..][0..16]);
    var block: Block = .{ .source = &source, .source_stride = 16, .x = 20, .y = 12, .w = 16, .h = 16, .predictors = .{ .{ 0, 0 }, .{ 0, 0 } }, .lambda = 256 };
    var found = search(veb, &ref, &block, &.{}, 16, scratch);
    try testing.expectEqual([2]i32{ 12, -8 }, found.mv);
    // A half position: (6, 2) quarter samples.
    const half = ref.block(20, 12, .{ 6, 2 }, 16, 16, scratch);
    for (0..16) |row| @memcpy(source[row * 16 ..][0..16], half.samples[row * half.stride ..][0..16]);
    block.predictors = .{ .{ 4, 0 }, .{ 0, 0 } };
    found = search(veb, &ref, &block, &.{.{ 4, 4 }}, 16, scratch);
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
        const exact = ref.block(20, 12, mv, 16, 16, scratch);
        inter.luma(u8, .uni, work, plane, 20 + (mv[0] >> 2), 12 + (mv[1] >> 2), @intCast(mv[0] & 3), @intCast(mv[1] & 3), 16, 16, 8, .{ .pred = &keep, .pred_stride = 64, .pic = &predicted, .pic_stride = 16 });
        for (0..16) |row| try testing.expectEqualSlices(u8, predicted[row * 16 ..][0..16], exact.samples[row * exact.stride ..][0..16]);
    }
}
