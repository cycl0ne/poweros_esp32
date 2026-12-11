// SPDX-License-Identifier: MIT
//! The motion search, videoencode.library's MotionSearch: a block's best
//! vector into the reference's brightness, first in whole samples by the
//! sum of absolute differences and the vector's bits - from a few
//! starting points, then a square of eight around the best at steps of
//! 8, 4, 2 and 1 samples, each step while it finds better - then in
//! fractions, a square of eight around the best at steps of a half, a
//! quarter and an eighth, once each, by the SATD of the decoder's own
//! interpolation (search.zig's `predict` hook) and the vector's bits.
//!
//! The reference is read with its edge repeated around it (`Padded`), as
//! the decoder reads past a reference's edge, so a vector may point
//! beyond it as far as the edge reaches.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const utility = sdk.utility;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;
const common = @import("../common.zig");
const Env = common.Env;
const Error = common.Error;

/// The samples repeated around a reference's brightness.
pub const border = 80;

/// A plane with its edge samples repeated `border` deep around it.
pub const Padded = struct {
    memory: []u8 = &.{},
    stride: usize = 0,
    width: u32 = 0,
    height: u32 = 0,

    /// Memory for a plane of `width` by `height`.
    pub fn make(p: *Padded, env: Env, width: u32, height: u32) error{NoMemory}!void {
        const stride = @as(usize, width) + 2 * border;
        const len = stride * (@as(usize, height) + 2 * border);
        if (p.memory.len != len) {
            env.freeSlice(u8, p.memory);
            p.memory = &.{};
            p.memory = env.slice(u8, len) orelse return error.NoMemory;
        }
        p.stride = stride;
        p.width = width;
        p.height = height;
    }

    pub fn free(p: *Padded, env: Env) void {
        env.freeSlice(u8, p.memory);
        p.* = .{};
    }

    /// The sample at `x`, `y`, which may lie up to `border` outside.
    pub fn at(p: *const Padded, x: i32, y: i32) [*]const u8 {
        const offset = (@as(isize, y) + border) * @as(isize, @intCast(p.stride)) + (@as(isize, x) + border);
        return p.memory.ptr + @as(usize, @intCast(offset));
    }

    /// The plane copied in from `plane` (rows of `plane_stride`), its
    /// edges repeated.
    pub fn fill(p: *Padded, plane: [*]const u8, plane_stride: usize) void {
        const w: usize = p.width;
        const h: usize = p.height;
        for (0..h) |y| {
            const line = p.memory[(y + border) * p.stride ..][0..p.stride];
            const from = plane + y * plane_stride;
            @memset(line[0..border], from[0]);
            @memcpy(line[border..][0..w], from[0..w]);
            @memset(line[border + w ..], from[w - 1]);
        }
        const first = p.memory[border * p.stride ..][0..p.stride];
        const last = p.memory[(border + h - 1) * p.stride ..][0..p.stride];
        for (0..border) |y| {
            @memcpy(p.memory[y * p.stride ..][0..p.stride], first);
            @memcpy(p.memory[(border + h + y) * p.stride ..][0..p.stride], last);
        }
    }
};

/// A block's search: where the block is, its samples, and how a vector
/// is weighed.
pub const Block = struct {
    source: [*]const u8,
    source_stride: usize,
    x: i32,
    y: i32,
    w: u32,
    h: u32,
    /// What a vector's bits cost (`VeVectorCost`): the same in whole
    /// samples and in fractions.
    rate: *utility.Hook,
    /// The block predicted at a vector by the decoder
    /// (`VePrediction`), weighed by `metric`.
    predict: *utility.Hook,
    metric: u32,
    /// The finest step in eighths - 4 a half sample, 2 a quarter, 1 an
    /// eighth - and whether vectors of eighths are coded at all.
    finest: i32,
    high_precision: bool,
};

/// The square of eight around the best, (x, y): the sides, then the
/// corners.
const around = [8][2]i8{ .{ 0, -1 }, .{ 0, 1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, -1 }, .{ 1, -1 }, .{ -1, 1 }, .{ 1, 1 } };

/// The best vector, in eighths (row, column), for `block`: from
/// `starts` (whole samples, row and column; the first no motion),
/// within `range` samples and the reference's border in whole samples,
/// then its fractions.
pub fn search(veb: *VideoEncodeBase, ref: *const Padded, block: *const Block, starts: []const [2]i32, range: i32) [2]i32 {
    const reach: i32 = border - 4;
    const x = block.x;
    const y = block.y;
    // Rows and columns: [row least, row most, column least, column most].
    const limits = [4]i32{
        @max(-range, -reach - y),
        @min(range, @as(i32, @intCast(ref.height)) + reach - @as(i32, @intCast(block.h)) - y),
        @max(-range, -reach - x),
        @min(range, @as(i32, @intCast(ref.width)) + reach - @as(i32, @intCast(block.w)) - x),
    };
    var eighths: [most_starts][2]i32 = undefined;
    for (starts, eighths[0..starts.len]) |start, *vector| vector.* = .{ start[1] * 8, start[0] * 8 };
    const stages = [4]ve.VeMotionStage{
        .{ .points = &around, .count = around.len, .scale = 64, .rounds = 16, .flags = 0 },
        .{ .points = &around, .count = around.len, .scale = 32, .rounds = 16, .flags = 0 },
        .{ .points = &around, .count = around.len, .scale = 16, .rounds = 16, .flags = 0 },
        .{ .points = &around, .count = around.len, .scale = 8, .rounds = 16, .flags = 0 },
    };
    // A half, a quarter and an eighth, as far as `finest` goes.
    var fine: [3]ve.VeMotionStage = undefined;
    var fine_count: u32 = 0;
    var step: i32 = 4;
    while (step >= block.finest) : (step = @divExact(step, 2)) {
        if (step == 1 and !block.high_precision) break;
        fine[fine_count] = .{ .points = &around, .count = around.len, .scale = step, .rounds = 1, .flags = ve.VEMSF_UNBOUNDED };
        fine_count += 1;
        if (step == 1) break;
    }
    const motion_search: ve.VeMotionSearch = .{
        .source = block.source,
        .source_stride = block.source_stride,
        .planes = .{ ref.at(x, y), null, null, null },
        .plane_stride = ref.stride,
        .starts = &eighths,
        .stages = &stages,
        .fine_stages = &fine,
        .lattice = null,
        .predict = block.predict,
        .rates = null,
        .rate_hook = block.rate,
        .work = undefined,
        .width = block.w,
        .height = block.h,
        .unit_shift = 3,
        .least = .{ limits[2] * 8, limits[0] * 8 },
        .most = .{ limits[3] * 8, limits[1] * 8 },
        .start_count = @intCast(starts.len),
        .stage_count = stages.len,
        .fine_count = fine_count,
        .fine_metric = block.metric,
        .range = 0,
        .weight = 1,
        .flags = 0,
    };
    var found: ve.VeMotionFound = .{};
    veb.MotionSearch(&motion_search, &found);
    return .{ found.mv[1], found.mv[0] };
}

/// The most vectors a search starts from: no motion, the stack's first
/// four and the larger square's.
pub const most_starts = 6;

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;
const videoencode = @import("videoencode");

/// A test's hooks: every vector free, no fraction predicted.
const Free = struct {
    fn rate(_: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        const vector_cost: *ve.VeVectorCost = @ptrCast(@alignCast(message.?));
        vector_cost.cost = 0;
        return 1;
    }
    fn predict(_: *utility.Hook, _: ?*anyopaque, _: ?*anyopaque) callconv(.c) usize {
        return 0;
    }
};

test "a block moved by whole samples is found where it moved, out past the edge too" {
    const width = 96;
    const height = 64;
    // Smooth, as pictures are: the sums fall towards the match.
    var plane: [width * height]u8 = undefined;
    for (0..height) |i| {
        for (0..width) |j| {
            const fi: f32 = @floatFromInt(i);
            const fj: f32 = @floatFromInt(j);
            plane[i * width + j] = @intFromFloat(128 + 60 * @sin(fj * 0.21 + 0.3) * @cos(fi * 0.17) + 30 * @sin(fi * 0.05 + fj * 0.02));
        }
    }
    var memory: [(width + 2 * border) * (height + 2 * border)]u8 = undefined;
    var ref: Padded = .{ .memory = &memory, .stride = width + 2 * border, .width = width, .height = height };
    ref.fill(&plane, width);
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const veb = videoencode.makeOnHost(&library);
    var rate: utility.Hook = .{ .entry = Free.rate };
    var predict: utility.Hook = .{ .entry = Free.predict };
    // The block at 32, 24 is the reference's at 37, 21: moved 3 up, 5
    // right. Whole samples alone: the finest step a whole one.
    var src: [16 * 16]u8 = undefined;
    for (0..16) |i| {
        for (0..16) |j| src[i * 16 + j] = plane[(21 + i) * width + 37 + j];
    }
    var block: Block = .{ .source = &src, .source_stride = 16, .x = 32, .y = 24, .w = 16, .h = 16, .rate = &rate, .predict = &predict, .metric = ve.VEDIST_SATD, .finest = 8, .high_precision = false };
    const found = search(veb, &ref, &block, &.{.{ 0, 0 }}, 32);
    try testing.expectEqual([2]i32{ -3 * 8, 5 * 8 }, found);
    // The top left corner repeated: what a vector up and left of the
    // frame reads.
    for (0..16) |i| {
        for (0..16) |j| src[i * 16 + j] = ref.at(@as(i32, @intCast(j)) - 6, @as(i32, @intCast(i)) - 4)[0];
    }
    block.x = 0;
    block.y = 0;
    const outside = search(veb, &ref, &block, &.{ .{ 0, 0 }, .{ -4, -6 } }, 32);
    try testing.expectEqual([2]i32{ -4 * 8, -6 * 8 }, outside);
}
