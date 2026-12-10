// SPDX-License-Identifier: MIT
//! The motion search of one partition: the vector, in quarter samples,
//! whose prediction from the reference picture costs least - its
//! distortion plus lambda times the bits of its difference from the
//! predicted vector (cost.zig).
//!
//! **Whole samples first.** The candidates - the predicted vector, the
//! vectors of the neighbours, of the same place in the picture before,
//! of the partition's larger shape, and zero - are each rounded to a
//! whole sample and weighed by their SAD; from the best a hexagon of six
//! points two samples out is stepped while one of them is better, then
//! the four points one sample out.
//!
//! **Then the half and the quarter samples**: the eight points around
//! the best whole sample half a sample out, then the eight around the
//! best of those a quarter out, each weighed by its SATD. Their samples
//! are made by the decoder's own interpolation (../inter.zig), so the
//! prediction weighed is the prediction the decoder will make.
//!
//! A vector is kept inside `Search.least` and `Search.most`, which hold
//! a block within a macroblock of the picture's edge and the vertical
//! range of the stream's level; samples past the edge are the edge's, as
//! the decoder takes them.

const inter = @import("../inter.zig");
const cost = @import("cost.zig");
const Rates = @import("rates.zig").Rates;

/// A reference picture's plane as the search reads it.
pub const Plane = inter.Plane(u8);

/// The largest partition: 16 by 16.
const most = 16;

/// What a search works in: the samples of a block past the edge, the
/// interpolated samples and the interpolation's own work. Kept by the
/// encoder rather than on the stack.
pub const Work = struct {
    window: [most * most]u8 = undefined,
    wide: [most * most]u16 = undefined,
    narrow: [most * most]u8 = undefined,
    filter: inter.Work = .{},
};

/// One partition's search.
pub const Search = struct {
    /// The reference picture's luma.
    plane: Plane,
    /// The partition's samples in the picture being coded.
    source: [*]const u8,
    stride: usize,
    /// The partition's top left sample in the picture, and its size.
    x: i32,
    y: i32,
    width: u32,
    height: u32,
    /// The predicted vector, in quarter samples.
    predicted: [2]i32,
    lambda: u32,
    /// What a vector's difference costs.
    rates: *const Rates,
    /// The vectors allowed, in quarter samples, both ends included.
    least: [2]i32,
    most: [2]i32,
    work: *Work,
};

/// A vector found, and its cost: SATD in sixteenths plus lambda times
/// the bits of its difference.
pub const Found = struct {
    mv: [2]i32 = .{ 0, 0 },
    cost: u32 = 0xFFFF_FFFF,
};

/// How many times the hexagon may move, two samples each: a vector more
/// than this far from the best candidate is not found.
const most_steps = 24;

const hexagon = [6][2]i32{ .{ -2, 0 }, .{ 2, 0 }, .{ -1, -2 }, .{ 1, -2 }, .{ -1, 2 }, .{ 1, 2 } };
const diamond = [4][2]i32{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 } };
const square = [8][2]i32{ .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, 1 }, .{ 0, 1 }, .{ 1, 1 } };

/// The bounds of the vectors of a partition at (`x`, `y`), `width` by
/// `height`, in a picture `plane_width` by `plane_height`: its block at
/// most 16 samples past an edge, and vertically within `vertical` quarter
/// samples (the level's range, its upper end a quarter less).
pub fn bounds(x: i32, y: i32, width: u32, height: u32, plane_width: i32, plane_height: i32, vertical: i32) struct { least: [2]i32, most: [2]i32 } {
    const pad = 16;
    const right = plane_width - @as(i32, @intCast(width)) + pad - x;
    const bottom = plane_height - @as(i32, @intCast(height)) + pad - y;
    return .{
        .least = .{ (-pad - x) * 4, @max((-pad - y) * 4, -vertical) },
        .most = .{ right * 4, @min(bottom * 4, vertical - 1) },
    };
}

/// The best vector of `search`, from the `candidates` (quarter samples,
/// any number, repeats allowed).
pub fn find(search: *const Search, candidates: []const [2]i32) Found {
    // Whole samples, by SAD.
    var best: [2]i32 = whole(search, search.predicted);
    var best_cost = sadCost(search, best);
    for (candidates) |candidate| {
        const mv = whole(search, candidate);
        if (mv[0] == best[0] and mv[1] == best[1]) continue;
        const value = sadCost(search, mv);
        if (value < best_cost) {
            best_cost = value;
            best = mv;
        }
    }
    var steps: u32 = 0;
    while (steps < most_steps) : (steps += 1) {
        const moved = step(search, &hexagon, 4, &best, &best_cost);
        if (!moved) break;
    }
    while (step(search, &diamond, 4, &best, &best_cost)) {}

    // Half and quarter samples, by SATD.
    var found: Found = .{ .mv = best, .cost = satdCost(search, best) };
    for ([_]i32{ 2, 1 }) |distance| {
        const centre = found.mv;
        for (square) |offset| {
            const mv: [2]i32 = .{ centre[0] + offset[0] * distance, centre[1] + offset[1] * distance };
            if (!inside(search, mv)) continue;
            const value = satdCost(search, mv);
            if (value < found.cost) found = .{ .mv = mv, .cost = value };
        }
    }
    return found;
}

/// The distortion of the prediction of `search` at `mv` - its SATD in
/// sixteenths, without the vector's bits: what P_Skip's prediction is
/// weighed by against `find`'s.
pub fn distortion(search: *const Search, mv: [2]i32) u32 {
    return satdCost(search, mv) - mvCost(search, mv);
}

/// One round of a pattern around `best`, `scale` quarter samples a unit:
/// whether a point of it was better, and then that point.
fn step(search: *const Search, pattern: []const [2]i32, scale: i32, best: *[2]i32, best_cost: *u32) bool {
    const centre = best.*;
    var moved = false;
    for (pattern) |offset| {
        const mv: [2]i32 = .{ centre[0] + offset[0] * scale, centre[1] + offset[1] * scale };
        if (!inside(search, mv)) continue;
        const value = sadCost(search, mv);
        if (value < best_cost.*) {
            best_cost.* = value;
            best.* = mv;
            moved = true;
        }
    }
    return moved;
}

fn inside(search: *const Search, mv: [2]i32) bool {
    return mv[0] >= search.least[0] and mv[0] <= search.most[0] and mv[1] >= search.least[1] and mv[1] <= search.most[1];
}

/// `mv` rounded to the nearest whole sample within the bounds.
fn whole(search: *const Search, mv: [2]i32) [2]i32 {
    var rounded: [2]i32 = undefined;
    for (0..2) |axis| {
        const least = (search.least[axis] + 3) & ~@as(i32, 3);
        const largest = search.most[axis] & ~@as(i32, 3);
        rounded[axis] = @max(least, @min(largest, (mv[axis] + 2) & ~@as(i32, 3)));
    }
    return rounded;
}

fn mvCost(search: *const Search, mv: [2]i32) u32 {
    return (search.lambda * search.rates.mvdBits(.{ mv[0] - search.predicted[0], mv[1] - search.predicted[1] })) >> 4;
}

/// The samples of the block at whole sample (x, y): in place, or
/// gathered when some are past the edge.
pub fn block(plane: Plane, x: i32, y: i32, width: u32, height: u32, window: *[most * most]u8) struct { [*]const u8, usize } {
    if (x >= 0 and y >= 0 and x + @as(i32, @intCast(width)) <= plane.width and y + @as(i32, @intCast(height)) <= plane.height) {
        return .{ plane.data + @as(usize, @intCast(y)) * plane.stride + @as(usize, @intCast(x)), plane.stride };
    }
    for (0..height) |row| {
        const at_y: usize = @intCast(@max(0, @min(plane.height - 1, y + @as(i32, @intCast(row)))));
        for (0..width) |column| {
            const at_x: usize = @intCast(@max(0, @min(plane.width - 1, x + @as(i32, @intCast(column)))));
            window[row * most + column] = plane.data[at_y * plane.stride + at_x];
        }
    }
    return .{ window, most };
}

fn sadCost(search: *const Search, mv: [2]i32) u32 {
    const samples, const stride = block(search.plane, search.x + (mv[0] >> 2), search.y + (mv[1] >> 2), search.width, search.height, &search.work.window);
    return cost.sad(search.source, search.stride, samples, stride, search.width, search.height) * 16 + mvCost(search, mv);
}

fn satdCost(search: *const Search, mv: [2]i32) u32 {
    const samples = predict(search.plane, search.work, search.x, search.y, mv, search.width, search.height);
    return cost.satd(search.source, search.stride, samples, most, search.width, search.height) * 16 + mvCost(search, mv);
}

/// The luma prediction of the block at (`x`, `y`) by `mv`, as the decoder
/// makes it, `most` samples a row.
pub fn predict(plane: Plane, work: *Work, x: i32, y: i32, mv: [2]i32, width: u32, height: u32) [*]const u8 {
    inter.luma(u8, &work.filter, plane, x + (mv[0] >> 2), y + (mv[1] >> 2), @intCast(mv[0] & 3), @intCast(mv[1] & 3), width, height, &work.wide, most, 255);
    for (0..height) |row| {
        for (0..width) |column| work.narrow[row * most + column] = @intCast(work.wide[row * most + column]);
    }
    return &work.narrow;
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;

/// A picture of smooth detail - sums of slow waves - so that every
/// position, the half and quarter ones too, predicts differently.
fn texture(samples: []u8, width: usize, height: usize, shift_x: f64, shift_y: f64) void {
    for (0..height) |row| {
        for (0..width) |column| {
            const x = @as(f64, @floatFromInt(column)) + shift_x;
            const y = @as(f64, @floatFromInt(row)) + shift_y;
            const value = 128 + 50 * @sin(x * 0.31 + y * 0.07) + 40 * @cos(y * 0.23 - x * 0.11) + 20 * @sin((x + y) * 0.53);
            samples[row * width + column] = @intFromFloat(@round(value));
        }
    }
}

test "a block moved by whole, half and quarter samples is found where the interpolation puts it" {
    const width = 64;
    const height = 64;
    var reference: [width * height]u8 = undefined;
    texture(&reference, width, height, 0, 0);
    const plane: Plane = .{ .data = &reference, .stride = width, .width = width, .height = height };
    var work: Work = .{};
    const rates = Rates.cavlc(false);
    // Each source is the decoder's own prediction at a vector: the search
    // must come back to it, from a predicted vector elsewhere.
    for ([_][2]i32{ .{ 0, 0 }, .{ 12, -8 }, .{ 6, 2 }, .{ -5, 7 }, .{ 25, 19 }, .{ -30, -3 } }) |truth| {
        var source: [16 * 16]u8 = undefined;
        const made = predict(plane, &work, 24, 24, truth, 16, 16);
        for (0..16) |row| @memcpy(source[row * 16 ..][0..16], made[row * most ..][0..16]);
        const limits = bounds(24, 24, 16, 16, width, height, 512);
        const search: Search = .{
            .plane = plane,
            .source = &source,
            .stride = 16,
            .x = 24,
            .y = 24,
            .width = 16,
            .height = 16,
            .predicted = .{ 0, 0 },
            .lambda = cost.lambda[20],
            .rates = &rates,
            .least = limits.least,
            .most = limits.most,
            .work = &work,
        };
        const found = find(&search, &.{});
        try testing.expectEqual(truth, found.mv);
        try testing.expectEqual(mvCost(&search, truth), found.cost);
    }
}

test "bounds keep a block within a macroblock of the edge and the level's vertical range" {
    const limits = bounds(0, 0, 16, 16, 176, 144, 256);
    try testing.expectEqual([2]i32{ -64, -64 }, limits.least);
    try testing.expectEqual([2]i32{ 176 * 4, 255 }, limits.most);
    var samples: [4 * 4]u8 = undefined;
    for (&samples, 0..) |*sample, at| sample.* = @intCast(at);
    var window: [most * most]u8 = undefined;
    const outside, const stride = block(.{ .data = &samples, .stride = 4, .width = 4, .height = 4 }, -2, 3, 2, 2, &window);
    try testing.expectEqual(@as(usize, most), stride);
    try testing.expectEqual(@as(u8, 12), outside[0]);
    try testing.expectEqual(@as(u8, 12), outside[most + 1]);
}
