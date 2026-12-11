// SPDX-License-Identifier: MIT
//! The motion search in whole samples: a block's best vector into the
//! reference's brightness by the sum of absolute differences and the
//! vector's bits - from a few starting points, then a square of eight
//! around the best at steps of 8, 4, 2 and 1 samples, each step while it
//! finds better. The fractions are the search's (search.zig), by the
//! decoder's own interpolation.
//!
//! The reference is read with its edge repeated around it (`Padded`), as
//! the decoder reads past a reference's edge, so a vector may point
//! beyond it as far as the edge reaches.

const common = @import("../common.zig");
const cost = @import("cost.zig");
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

/// The best vector, in whole samples (row, column), for the `w` by `h`
/// block of `src` at `x`, `y`: from `starts`, within `range` samples
/// and the reference's border; each vector weighed by
/// `coster.bits(row, column)`, in 256ths of a bit, times `sad_lambda`.
pub fn search(ref: *const Padded, src: [*]const u8, src_stride: usize, x: i32, y: i32, w: u32, h: u32, starts: []const [2]i32, coster: anytype, sad_lambda: f64, range: i32) [2]i32 {
    const reach: i32 = border - 4;
    const limits = [4]i32{
        @max(-range, -reach - y),
        @min(range, @as(i32, @intCast(ref.height)) + reach - @as(i32, @intCast(h)) - y),
        @max(-range, -reach - x),
        @min(range, @as(i32, @intCast(ref.width)) + reach - @as(i32, @intCast(w)) - x),
    };
    const Probe = struct {
        ref: *const Padded,
        src: [*]const u8,
        src_stride: usize,
        x: i32,
        y: i32,
        w: u32,
        h: u32,
        limits: [4]i32,
        lambda: f64,

        fn cost_of(probe: @This(), c: anytype, row: i32, col: i32) f64 {
            if (row < probe.limits[0] or row > probe.limits[1] or col < probe.limits[2] or col > probe.limits[3]) return 1e300;
            const sad = cost.sad(probe.src, probe.src_stride, probe.ref.at(probe.x + col, probe.y + row), probe.ref.stride, probe.w, probe.h);
            return @as(f64, @floatFromInt(sad)) + probe.lambda * @as(f64, @floatFromInt(c.bits(row, col))) / 256.0;
        }
    };
    const probe: Probe = .{ .ref = ref, .src = src, .src_stride = src_stride, .x = x, .y = y, .w = w, .h = h, .limits = limits, .lambda = sad_lambda };
    var best: [2]i32 = .{ 0, 0 };
    var best_j = probe.cost_of(coster, 0, 0);
    for (starts) |start| {
        const row = @max(limits[0], @min(limits[1], start[0]));
        const col = @max(limits[2], @min(limits[3], start[1]));
        if (row == best[0] and col == best[1]) continue;
        const j = probe.cost_of(coster, row, col);
        if (j < best_j) {
            best_j = j;
            best = .{ row, col };
        }
    }
    const around = [8][2]i32{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 }, .{ -1, -1 }, .{ -1, 1 }, .{ 1, -1 }, .{ 1, 1 } };
    var step: i32 = 8;
    while (step >= 1) : (step = @divTrunc(step, 2)) {
        var rounds: u32 = 0;
        while (rounds < 16) : (rounds += 1) {
            const centre = best;
            for (around) |d| {
                const row = centre[0] + d[0] * step;
                const col = centre[1] + d[1] * step;
                const j = probe.cost_of(coster, row, col);
                if (j < best_j) {
                    best_j = j;
                    best = .{ row, col };
                }
            }
            if (best[0] == centre[0] and best[1] == centre[1]) break;
        }
    }
    return best;
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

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
    const Free = struct {
        pub fn bits(_: @This(), _: i32, _: i32) u32 {
            return 0;
        }
    };
    // The block at 32, 24 is the reference's at 37, 21: moved 3 up, 5 right.
    var src: [16 * 16]u8 = undefined;
    for (0..16) |i| {
        for (0..16) |j| src[i * 16 + j] = plane[(21 + i) * width + 37 + j];
    }
    const found = search(&ref, &src, 16, 32, 24, 16, 16, &.{}, Free{}, 0, 32);
    try testing.expectEqual([2]i32{ -3, 5 }, found);
    // The top left corner repeated: what a vector up and left of the
    // frame reads.
    for (0..16) |i| {
        for (0..16) |j| src[i * 16 + j] = ref.at(@as(i32, @intCast(j)) - 6, @as(i32, @intCast(i)) - 4)[0];
    }
    const outside = search(&ref, &src, 16, 0, 0, 16, 16, &.{.{ -4, -6 }}, Free{}, 0, 32);
    try testing.expectEqual([2]i32{ -4, -6 }, outside);
}
