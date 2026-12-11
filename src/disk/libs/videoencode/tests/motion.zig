// SPDX-License-Identifier: MIT
//! Host tests of MotionSearch through the jump table: three searches
//! written out plainly - one in quarter samples whose fractions are the
//! means of a lattice of half samples and whose vectors cost from tables
//! with an Exp-Golomb escape; one that starts from no motion, holds its
//! hexagon within a range, and weighs its quarter samples again through
//! an exact prediction; one in eighths whose fractions and rates are all
//! the codec's, as real numbers - and the library's search described to
//! do the same, held against them on random blocks of every size, at
//! random places, from random starts: the same vector, the same cost,
//! and the hooks asked the same vectors in the same order.

const std = @import("std");
const sdk = @import("sdk");
const ve = sdk.videoencode;
const utility = sdk.utility;
const rig_file = @import("rig.zig");
const Rig = rig_file.Rig;
const Random = rig_file.Random;
const _distortion = @import("../distortion/_distortion.zig");
const _motion = @import("../motion/_motion.zig");

const testing = std.testing;

// --- the reference ----------------------------------------------------------

const margin = 48;
const picture_width = 96;
const picture_height = 64;
const plane_stride = picture_width + 2 * margin;
const plane_rows = picture_height + 2 * margin;
const plane_size = plane_stride * plane_rows;

fn texture(x: f64, y: f64, phase: f64) u8 {
    const value = 128 + 50 * @sin(x * 0.31 + y * 0.07 + phase) + 40 * @cos(y * 0.23 - x * 0.11) + 20 * @sin((x + y) * 0.53);
    return @intFromFloat(@round(@max(0, @min(255, value))));
}

/// A reference's four planes - whole samples, half across, half down,
/// half both ways - reaching `margin` past every edge.
const Planes = struct {
    memory: []u8,

    fn make(phase: f64) !Planes {
        const memory = try testing.allocator.alloc(u8, 4 * plane_size);
        for (0..4) |which| {
            const half_x: f64 = if (which & 1 != 0) 0.5 else 0;
            const half_y: f64 = if (which & 2 != 0) 0.5 else 0;
            for (0..plane_rows) |row| {
                for (0..plane_stride) |column| {
                    const x = @as(f64, @floatFromInt(column)) - margin + half_x;
                    const y = @as(f64, @floatFromInt(row)) - margin + half_y;
                    memory[which * plane_size + row * plane_stride + column] = texture(x, y, phase);
                }
            }
        }
        return .{ .memory = memory };
    }

    fn free(planes: Planes) void {
        testing.allocator.free(planes.memory);
    }

    fn at(planes: *const Planes, which: usize, x: i32, y: i32) [*]const u8 {
        const offset = (@as(isize, y) + margin) * plane_stride + (@as(isize, x) + margin);
        return planes.memory.ptr + which * plane_size + @as(usize, @intCast(offset));
    }
};

/// A source block of `width` x `height` at (`x`, `y`): the picture moved
/// by `truth` quarter samples, and noise of up to `noise`.
fn sourceBlock(random: *Random, out: []u8, x: i32, y: i32, width: u32, height: u32, truth: [2]i32, noise: i32) void {
    for (0..height) |row| {
        for (0..width) |column| {
            const sample_x = @as(f64, @floatFromInt(x + @as(i32, @intCast(column)))) + @as(f64, @floatFromInt(truth[0])) / 4;
            const sample_y = @as(f64, @floatFromInt(y + @as(i32, @intCast(row)))) + @as(f64, @floatFromInt(truth[1])) / 4;
            const value = @as(i32, texture(sample_x, sample_y, 0)) + random.within(-noise, noise);
            out[row * 64 + column] = @intCast(@max(0, @min(255, value)));
        }
    }
}

// --- the first search, written out: quarter samples on a lattice ------------

const LatticeSource = struct { first: [3]i8, second: ?[3]i8 = null };
const quarters = [16]LatticeSource{
    .{ .first = .{ 0, 0, 0 } },
    .{ .first = .{ 0, 0, 0 }, .second = .{ 1, 0, 0 } },
    .{ .first = .{ 1, 0, 0 } },
    .{ .first = .{ 1, 0, 0 }, .second = .{ 0, 1, 0 } },
    .{ .first = .{ 0, 0, 0 }, .second = .{ 2, 0, 0 } },
    .{ .first = .{ 1, 0, 0 }, .second = .{ 2, 0, 0 } },
    .{ .first = .{ 1, 0, 0 }, .second = .{ 3, 0, 0 } },
    .{ .first = .{ 1, 0, 0 }, .second = .{ 2, 1, 0 } },
    .{ .first = .{ 2, 0, 0 } },
    .{ .first = .{ 2, 0, 0 }, .second = .{ 3, 0, 0 } },
    .{ .first = .{ 3, 0, 0 } },
    .{ .first = .{ 3, 0, 0 }, .second = .{ 2, 1, 0 } },
    .{ .first = .{ 0, 0, 1 }, .second = .{ 2, 0, 0 } },
    .{ .first = .{ 2, 0, 0 }, .second = .{ 1, 0, 1 } },
    .{ .first = .{ 3, 0, 0 }, .second = .{ 1, 0, 1 } },
    .{ .first = .{ 2, 1, 0 }, .second = .{ 1, 0, 1 } },
};

fn quarterLattice() ve.VeLattice {
    var lattice: ve.VeLattice = undefined;
    for (quarters, 0..) |source, index| {
        lattice[index][0] = .{ .plane = @intCast(source.first[0]), .x = source.first[1], .y = source.first[2], .used = 1 };
        lattice[index][1] = if (source.second) |second| .{ .plane = @intCast(second[0]), .x = second[1], .y = second[2], .used = 1 } else .{};
    }
    return lattice;
}

const QuarterSearch = struct {
    planes: *const Planes,
    source: [*]const u8,
    stride: usize,
    x: i32,
    y: i32,
    width: u32,
    height: u32,
    predicted: [2]i32,
    lambda: u32,
    mvd: *const [2][64]u32,
    mvd_prefix: [2]u32,
    cabac: bool,
    least: [2]i32,
    most: [2]i32,
    steps: u32,
    sub_square: bool,
    work: *[16 * 16]u8,
};

const QuarterFound = struct { mv: [2]i32, cost: u32 };

const hexagon = [6][2]i32{ .{ -2, 0 }, .{ 2, 0 }, .{ -1, -2 }, .{ 1, -2 }, .{ -1, 2 }, .{ 1, 2 } };
const diamond = [4][2]i32{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 } };
const square = [8][2]i32{ .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, 1 }, .{ 0, 1 }, .{ 1, 1 } };

fn ueBits(value: u32) u32 {
    const code: u64 = @as(u64, value) + 1;
    return 2 * (63 - @as(u32, @clz(code))) + 1;
}

fn seBits(value: i32) u32 {
    const magnitude: u32 = @abs(value);
    return ueBits(if (value > 0) 2 * magnitude - 1 else 2 * magnitude);
}

fn expGolomb(value: u32, order: u5) u32 {
    var left = value;
    var k = order;
    var count: u32 = 1;
    while (left >= @as(u32, 1) << k) {
        left -= @as(u32, 1) << k;
        k += 1;
        count += 1;
    }
    return count + k;
}

fn quarterComponent(search: *const QuarterSearch, comp: usize, value: i32) u32 {
    const magnitude: u32 = @abs(value);
    if (magnitude < 64) return search.mvd[comp][magnitude];
    if (!search.cabac) return seBits(value) * 16;
    return search.mvd_prefix[comp] + expGolomb(magnitude - 9, 3) * 16;
}

fn quarterMvCost(search: *const QuarterSearch, mv: [2]i32) u32 {
    const bits = quarterComponent(search, 0, mv[0] - search.predicted[0]) + quarterComponent(search, 1, mv[1] - search.predicted[1]);
    return (search.lambda * bits) >> 4;
}

fn quarterInside(search: *const QuarterSearch, mv: [2]i32) bool {
    return mv[0] >= search.least[0] and mv[0] <= search.most[0] and mv[1] >= search.least[1] and mv[1] <= search.most[1];
}

fn quarterWhole(search: *const QuarterSearch, mv: [2]i32) [2]i32 {
    var rounded: [2]i32 = undefined;
    for (0..2) |axis| {
        const least = (search.least[axis] + 3) & ~@as(i32, 3);
        const largest = search.most[axis] & ~@as(i32, 3);
        rounded[axis] = @max(least, @min(largest, (mv[axis] + 2) & ~@as(i32, 3)));
    }
    return rounded;
}

fn quarterSadCost(search: *const QuarterSearch, mv: [2]i32) u32 {
    const samples = search.planes.at(0, search.x + (mv[0] >> 2), search.y + (mv[1] >> 2));
    return _distortion.sad(search.source, search.stride, samples, plane_stride, search.width, search.height) * 16 + quarterMvCost(search, mv);
}

fn quarterSatdCost(search: *const QuarterSearch, mv: [2]i32) u32 {
    const source = quarters[@intCast((mv[1] & 3) * 4 + (mv[0] & 3))];
    const at_x = search.x + (mv[0] >> 2);
    const at_y = search.y + (mv[1] >> 2);
    const first = search.planes.at(@intCast(source.first[0]), at_x + source.first[1], at_y + source.first[2]);
    var samples: [*]const u8 = first;
    var stride: usize = plane_stride;
    if (source.second) |second_place| {
        const second = search.planes.at(@intCast(second_place[0]), at_x + second_place[1], at_y + second_place[2]);
        for (0..search.height) |row| {
            for (0..search.width) |column| {
                search.work[row * 16 + column] = @intCast((@as(u32, first[row * plane_stride + column]) + second[row * plane_stride + column] + 1) >> 1);
            }
        }
        samples = search.work;
        stride = 16;
    }
    return _distortion.satd4(1, search.source, search.stride, samples, stride, search.width, search.height) * 16 + quarterMvCost(search, mv);
}

fn quarterStep(search: *const QuarterSearch, pattern: []const [2]i32, scale: i32, best: *[2]i32, best_cost: *u32) bool {
    const centre = best.*;
    var moved = false;
    for (pattern) |offset| {
        const mv: [2]i32 = .{ centre[0] + offset[0] * scale, centre[1] + offset[1] * scale };
        if (!quarterInside(search, mv)) continue;
        const value = quarterSadCost(search, mv);
        if (value < best_cost.*) {
            best_cost.* = value;
            best.* = mv;
            moved = true;
        }
    }
    return moved;
}

fn quarterFind(search: *const QuarterSearch, candidates: []const [2]i32) QuarterFound {
    var best: [2]i32 = quarterWhole(search, search.predicted);
    var best_cost = quarterSadCost(search, best);
    for (candidates) |candidate| {
        const mv = quarterWhole(search, candidate);
        if (mv[0] == best[0] and mv[1] == best[1]) continue;
        const value = quarterSadCost(search, mv);
        if (value < best_cost) {
            best_cost = value;
            best = mv;
        }
    }
    var steps: u32 = 0;
    while (steps < search.steps) : (steps += 1) {
        if (!quarterStep(search, &hexagon, 4, &best, &best_cost)) break;
    }
    while (quarterStep(search, &diamond, 4, &best, &best_cost)) {}
    var found: QuarterFound = .{ .mv = best, .cost = quarterSatdCost(search, best) };
    for ([2]i32{ 2, 1 }) |distance| {
        const centre = found.mv;
        const around: []const [2]i32 = if (search.sub_square) &square else &diamond;
        for (around) |offset| {
            const mv: [2]i32 = .{ centre[0] + offset[0] * distance, centre[1] + offset[1] * distance };
            if (!quarterInside(search, mv)) continue;
            const value = quarterSatdCost(search, mv);
            if (value < found.cost) found = .{ .mv = mv, .cost = value };
        }
    }
    return found;
}

fn narrowed(comptime pattern: []const [2]i32) [pattern.len][2]i8 {
    var out: [pattern.len][2]i8 = undefined;
    for (pattern, 0..) |point, index| out[index] = .{ @intCast(point[0]), @intCast(point[1]) };
    return out;
}

const hexagon8 = narrowed(&hexagon);
const diamond8 = narrowed(&diamond);
const square8 = narrowed(&square);

test "a search on a lattice of quarter samples is the one written out: the vector and its cost" {
    var rig: Rig = .{};
    try rig.init();
    const planes = try Planes.make(0);
    var random: Random = .{ .seed = 264 };
    const lattice = quarterLattice();
    var source: [64 * 64]u8 = undefined;
    var copy_work: [16 * 16]u8 = undefined;
    var work: [ve.VEWORK_STRIDE * 16]u8 = undefined;
    var cavlc: [2][64]u32 = undefined;
    for (0..2) |comp| {
        for (0..64) |magnitude| cavlc[comp][magnitude] = seBits(@intCast(magnitude)) * 16;
    }
    var cabac: [2][64]u32 = undefined;
    for (0..2) |comp| {
        for (0..64) |magnitude| cabac[comp][magnitude] = @intCast(20 + magnitude * (11 + comp) + (magnitude * 7) % 13);
    }
    const sizes = [_][2]u32{ .{ 16, 16 }, .{ 16, 8 }, .{ 8, 16 }, .{ 8, 8 }, .{ 8, 4 }, .{ 4, 8 }, .{ 4, 4 } };
    for (0..600) |trial| {
        const size = sizes[trial % sizes.len];
        const x = random.within(0, picture_width - @as(i32, @intCast(size[0])));
        const y = random.within(0, picture_height - @as(i32, @intCast(size[1])));
        const truth: [2]i32 = .{ random.within(-60, 60), random.within(-60, 60) };
        sourceBlock(&random, &source, x, y, size[0], size[1], truth, @intCast(trial % 9));
        const on_cabac = trial % 3 == 0;
        const vertical: i32 = if (trial % 5 == 0) 40 else 512;
        const pad = 16;
        const right = picture_width - @as(i32, @intCast(size[0])) + pad - x;
        const bottom = picture_height - @as(i32, @intCast(size[1])) + pad - y;
        const copy: QuarterSearch = .{
            .planes = &planes,
            .source = &source,
            .stride = 64,
            .x = x,
            .y = y,
            .width = size[0],
            .height = size[1],
            .predicted = .{ random.within(-300, 300), random.within(-300, 300) },
            .lambda = @intCast(random.within(1, 400)),
            .mvd = if (on_cabac) &cabac else &cavlc,
            .mvd_prefix = .{ 300, 310 },
            .cabac = on_cabac,
            .least = .{ (-pad - x) * 4, @max((-pad - y) * 4, -vertical) },
            .most = .{ right * 4, @min(bottom * 4, vertical - 1) },
            .steps = @intCast(8 * (1 + trial % 4)),
            .sub_square = trial % 7 != 0,
            .work = &copy_work,
        };
        var candidates: [6][2]i32 = undefined;
        const candidate_count = trial % 7;
        for (candidates[0..candidate_count]) |*candidate| candidate.* = .{ random.within(-400, 400), random.within(-200, 200) };
        if (candidate_count > 2) candidates[1] = candidates[0];
        const want = quarterFind(&copy, candidates[0..candidate_count]);

        var starts: [7][2]i32 = undefined;
        starts[0] = copy.predicted;
        @memcpy(starts[1..][0..candidate_count], candidates[0..candidate_count]);
        const stages = [_]ve.VeMotionStage{
            .{ .points = &hexagon8, .count = 6, .scale = 4, .rounds = copy.steps, .flags = 0 },
            .{ .points = &diamond8, .count = 4, .scale = 4, .rounds = ve.VEROUNDS_UNTIL_STILL, .flags = 0 },
        };
        const around: [*]const [2]i8 = if (copy.sub_square) &square8 else &diamond8;
        const around_count: u32 = if (copy.sub_square) 8 else 4;
        const fine = [_]ve.VeMotionStage{
            .{ .points = around, .count = around_count, .scale = 2, .rounds = 1, .flags = 0 },
            .{ .points = around, .count = around_count, .scale = 1, .rounds = 1, .flags = 0 },
        };
        const rates: ve.VeVectorRates = .{
            .tables = .{ &copy.mvd[0], &copy.mvd[1] },
            .table_size = 64,
            .escape_base = if (on_cabac) copy.mvd_prefix else .{ 0, 0 },
            .escape_scale = if (on_cabac) 1 else 2,
            .escape_offset = if (on_cabac) 9 else 1,
            .escape_order = if (on_cabac) 3 else 0,
            .escape_unit = 16,
            .predictors = .{ copy.predicted, .{ 0, 0 } },
            .predictor_count = 1,
            .lambda = copy.lambda,
            .shift = 4,
        };
        var planes_at: [4]?[*]const u8 = undefined;
        for (0..4) |which| planes_at[which] = planes.at(which, x, y);
        const search: ve.VeMotionSearch = .{
            .source = &source,
            .source_stride = 64,
            .planes = planes_at,
            .plane_stride = plane_stride,
            .starts = &starts,
            .stages = &stages,
            .fine_stages = &fine,
            .lattice = &lattice,
            .predict = null,
            .rates = &rates,
            .rate_hook = null,
            .work = &work,
            .width = size[0],
            .height = size[1],
            .unit_shift = 2,
            .least = copy.least,
            .most = copy.most,
            .start_count = @intCast(1 + candidate_count),
            .stage_count = 2,
            .fine_count = 2,
            .fine_metric = ve.VEDIST_SATD4,
            .range = 0,
            .weight = 16,
            .flags = 0,
        };
        var found: ve.VeMotionFound = .{};
        rig.veb.MotionSearch(&search, &found);
        try testing.expectEqual(want.mv, found.mv);
        try testing.expectEqual(want.cost, found.cost);
    }
    planes.free();
    try rig.deinit();
}

// --- the second search, written out: from no motion, within a range --------

const reach = margin - 8;

const RangeBlock = struct {
    planes: *const Planes,
    source: [*]const u8,
    source_stride: usize,
    x: u32,
    y: u32,
    w: u32,
    h: u32,
    predictors: [2][2]i32,
    lambda: u32,
    exact: bool,
    /// The vectors the exact prediction was asked for, in order.
    asked: *Asked,
};

const Asked = struct {
    mvs: [512][2]i32 = undefined,
    count: usize = 0,

    fn add(asked: *Asked, mv: [2]i32) void {
        if (asked.count < asked.mvs.len) asked.mvs[asked.count] = mv;
        asked.count += 1;
    }
};

fn rangeMvdBits(value: i32) u32 {
    const magnitude: u32 = @abs(value);
    if (magnitude == 0) return 1;
    if (magnitude == 1) return 3;
    var rest = magnitude - 2;
    var order: u5 = 1;
    var bits: u32 = 3;
    while (rest >= (@as(u32, 1) << order)) {
        rest -= @as(u32, 1) << order;
        order += 1;
        bits += 1;
    }
    return bits + 1 + order;
}

/// The lattice point (qx, qy), quarter samples, each even.
fn latticeAt(planes: *const Planes, qx: i32, qy: i32) [*]const u8 {
    const which: usize = @as(usize, @intCast(qx & 2)) >> 1 | @as(usize, @intCast(qy & 2));
    return planes.at(which, qx >> 2, qy >> 2);
}

/// An exact prediction at quarter position (qx, qy): bilinear between
/// the whole samples, into `out` at 64 a row.
fn exactPrediction(planes: *const Planes, qx: i32, qy: i32, width: u32, height: u32, out: [*]u8) void {
    const fraction_x: u32 = @intCast(qx & 3);
    const fraction_y: u32 = @intCast(qy & 3);
    const base = planes.at(0, qx >> 2, qy >> 2);
    for (0..height) |row| {
        for (0..width) |column| {
            const top_left: u32 = base[row * plane_stride + column];
            const top_right: u32 = base[row * plane_stride + column + 1];
            const bottom_left: u32 = base[(row + 1) * plane_stride + column];
            const bottom_right: u32 = base[(row + 1) * plane_stride + column + 1];
            const sum = (4 - fraction_x) * (4 - fraction_y) * top_left + fraction_x * (4 - fraction_y) * top_right + (4 - fraction_x) * fraction_y * bottom_left + fraction_x * fraction_y * bottom_right;
            out[row * 64 + column] = @intCast((sum + 8) >> 4);
        }
    }
}

fn rangeBlockSamples(block: *const RangeBlock, mv: [2]i32, scratch: *[64 * 64]u8, exact: bool) struct { samples: [*]const u8, stride: usize } {
    const qx = @as(i32, @intCast(block.x)) * 4 + mv[0];
    const qy = @as(i32, @intCast(block.y)) * 4 + mv[1];
    if (qx & 1 == 0 and qy & 1 == 0) return .{ .samples = latticeAt(block.planes, qx, qy), .stride = plane_stride };
    if (exact) {
        block.asked.add(mv);
        exactPrediction(block.planes, qx, qy, block.w, block.h, scratch);
        return .{ .samples = scratch, .stride = 64 };
    }
    const lo_x = qx & ~@as(i32, 1);
    const hi_x = (qx + 1) & ~@as(i32, 1);
    const lo_y = qy & ~@as(i32, 1);
    const hi_y = (qy + 1) & ~@as(i32, 1);
    const first = latticeAt(block.planes, lo_x, hi_y);
    const second = latticeAt(block.planes, hi_x, lo_y);
    for (0..block.h) |row| {
        for (0..block.w) |column| scratch[row * 64 + column] = @intCast((@as(u32, first[row * plane_stride + column]) + second[row * plane_stride + column] + 1) >> 1);
    }
    return .{ .samples = scratch, .stride = 64 };
}

fn rangeVectorBits(block: *const RangeBlock, mv: [2]i32) u32 {
    var least: u32 = ~@as(u32, 0);
    for (block.predictors) |predictor| least = @min(least, rangeMvdBits(mv[0] - predictor[0]) + rangeMvdBits(mv[1] - predictor[1]));
    return least;
}

const Metric = enum { sad, satd };

fn rangeCost(block: *const RangeBlock, mv: [2]i32, comptime metric: Metric, scratch: *[64 * 64]u8, exact: bool) u32 {
    const at = rangeBlockSamples(block, mv, scratch, exact);
    const distortion = switch (metric) {
        .sad => _distortion.sad(block.source, block.source_stride, at.samples, at.stride, block.w, block.h),
        .satd => _distortion.measure(ve.VEDIST_SATD, block.source, block.source_stride, at.samples, at.stride, block.w, block.h),
    };
    return distortion + ((block.lambda * rangeVectorBits(block, mv)) >> 8);
}

fn rangeLimits(block: *const RangeBlock) [4]i32 {
    const x: i32 = @intCast(block.x);
    const y: i32 = @intCast(block.y);
    return .{
        (-reach - x) * 4,
        (picture_width + reach - @as(i32, @intCast(block.w)) - x) * 4,
        (-reach - y) * 4,
        (picture_height + reach - @as(i32, @intCast(block.h)) - y) * 4,
    };
}

fn rangeInside(limits: [4]i32, mv: [2]i32) bool {
    return mv[0] >= limits[0] and mv[0] <= limits[1] and mv[1] >= limits[2] and mv[1] <= limits[3];
}

fn rangeRefine(block: *const RangeBlock, from: QuarterFound, step: i32, comptime metric: Metric, limits: [4]i32, scratch: *[64 * 64]u8, corners: bool, exact: bool) QuarterFound {
    const points = [8][2]i32{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 }, .{ -1, -1 }, .{ 1, -1 }, .{ -1, 1 }, .{ 1, 1 } };
    const count: usize = if (corners) 8 else 4;
    var best = from;
    for (points[0..count]) |point| {
        const mv = [2]i32{ from.mv[0] + point[0] * step, from.mv[1] + point[1] * step };
        if (!rangeInside(limits, mv)) continue;
        const value = rangeCost(block, mv, metric, scratch, exact);
        if (value < best.cost) best = .{ .mv = mv, .cost = value };
    }
    return best;
}

fn rangeSearch(block: *const RangeBlock, starts: []const [2]i32, range: i32, scratch: *[64 * 64]u8) QuarterFound {
    const limits = rangeLimits(block);
    var best: QuarterFound = .{ .mv = .{ 0, 0 }, .cost = rangeCost(block, .{ 0, 0 }, .sad, scratch, false) };
    for (starts) |start| {
        const mv = [2]i32{ (start[0] + 2) & ~@as(i32, 3), (start[1] + 2) & ~@as(i32, 3) };
        if (!rangeInside(limits, mv) or (mv[0] == best.mv[0] and mv[1] == best.mv[1])) continue;
        const value = rangeCost(block, mv, .sad, scratch, false);
        if (value < best.cost) best = .{ .mv = mv, .cost = value };
    }
    const wide_hexagon = [6][2]i32{ .{ -8, 0 }, .{ 8, 0 }, .{ -4, -8 }, .{ 4, -8 }, .{ -4, 8 }, .{ 4, 8 } };
    const origin = best.mv;
    var moves: u32 = 0;
    while (moves < 64) : (moves += 1) {
        var next = best;
        for (wide_hexagon) |step| {
            const mv = [2]i32{ best.mv[0] + step[0], best.mv[1] + step[1] };
            if (!rangeInside(limits, mv) or @abs(mv[0] - origin[0]) > range * 4 or @abs(mv[1] - origin[1]) > range * 4) continue;
            const value = rangeCost(block, mv, .sad, scratch, false);
            if (value < next.cost) next = .{ .mv = mv, .cost = value };
        }
        if (next.mv[0] == best.mv[0] and next.mv[1] == best.mv[1]) break;
        best = next;
    }
    best = rangeRefine(block, best, 4, .sad, limits, scratch, false, false);
    best.cost = rangeCost(block, best.mv, .satd, scratch, false);
    best = rangeRefine(block, best, 2, .satd, limits, scratch, true, false);
    const half = best;
    best = rangeRefine(block, half, 1, .satd, limits, scratch, true, block.exact);
    if (!block.exact and (best.mv[0] != half.mv[0] or best.mv[1] != half.mv[1])) {
        best.cost = rangeCost(block, best.mv, .satd, scratch, true);
        if (best.cost >= half.cost) best = half;
    }
    return best;
}

/// The lattice of half samples as the second search reads it: a quarter
/// position the mean of the point at (lower x, upper y) and the one at
/// (upper x, lower y).
fn halfLattice() ve.VeLattice {
    var lattice: ve.VeLattice = undefined;
    for (0..16) |index| {
        const fraction_x: i32 = @intCast(index & 3);
        const fraction_y: i32 = @intCast(index >> 2);
        const point = struct {
            fn of(qx: i32, qy: i32) ve.VeLatticePoint {
                return .{ .plane = @intCast((qx & 2) >> 1 | (qy & 2)), .x = @intCast(qx >> 2), .y = @intCast(qy >> 2), .used = 1 };
            }
        };
        if (fraction_x & 1 == 0 and fraction_y & 1 == 0) {
            lattice[index] = .{ point.of(fraction_x, fraction_y), .{} };
        } else {
            lattice[index] = .{ point.of(fraction_x & ~@as(i32, 1), (fraction_y + 1) & ~@as(i32, 1)), point.of((fraction_x + 1) & ~@as(i32, 1), fraction_y & ~@as(i32, 1)) };
        }
    }
    return lattice;
}

/// The `predict` hook of the second search: the exact prediction.
const ExactContext = struct {
    block: *const RangeBlock,
    scratch: [64 * 64]u8 = undefined,
};

fn exactHook(hook: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const context: *ExactContext = @ptrCast(@alignCast(hook.data.?));
    const prediction: *ve.VePrediction = @ptrCast(@alignCast(message.?));
    const block = context.block;
    block.asked.add(prediction.mv);
    exactPrediction(block.planes, @as(i32, @intCast(block.x)) * 4 + prediction.mv[0], @as(i32, @intCast(block.y)) * 4 + prediction.mv[1], block.w, block.h, &context.scratch);
    prediction.* = .{ .mv = prediction.mv, .samples = &context.scratch, .stride = 64, .width = block.w, .height = block.h };
    return 1;
}

test "a search from no motion within a range, its quarter samples weighed again exactly, is the one written out" {
    var rig: Rig = .{};
    try rig.init();
    const planes = try Planes.make(0);
    var random: Random = .{ .seed = 265 };
    const lattice = halfLattice();
    var source: [64 * 64]u8 = undefined;
    const scratch = try testing.allocator.create([64 * 64]u8);
    const work = try testing.allocator.create([ve.VEWORK_STRIDE * 64]u8);
    const context = try testing.allocator.create(ExactContext);
    var table: [2][16]u32 = undefined;
    for (0..2) |comp| {
        for (0..16) |magnitude| table[comp][magnitude] = rangeMvdBits(@intCast(magnitude));
    }
    const sides = [_]u32{ 4, 8, 16, 32, 64 };
    const order = [8][2]i8{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 }, .{ -1, -1 }, .{ 1, -1 }, .{ -1, 1 }, .{ 1, 1 } };
    for (0..500) |trial| {
        const width = sides[trial % sides.len];
        const height = sides[(trial / sides.len) % sides.len];
        const x: u32 = @intCast(random.within(0, picture_width - @as(i32, @intCast(width))));
        const y: u32 = @intCast(random.within(0, picture_height - @as(i32, @intCast(height))));
        const truth: [2]i32 = .{ random.within(-80, 80), random.within(-80, 80) };
        sourceBlock(&random, &source, @intCast(x), @intCast(y), width, height, truth, @intCast(trial % 7));
        var copy_asked: Asked = .{};
        var library_asked: Asked = .{};
        const predictors: [2][2]i32 = .{ .{ random.within(-100, 100), random.within(-100, 100) }, .{ random.within(-100, 100), random.within(-100, 100) } };
        const lambda: u32 = @intCast(random.within(100, 4000));
        const exact = trial % 4 == 0;
        const range: i32 = if (trial % 2 == 0) 16 else 32;
        const copy: RangeBlock = .{ .planes = &planes, .source = &source, .source_stride = 64, .x = x, .y = y, .w = width, .h = height, .predictors = predictors, .lambda = lambda, .exact = exact, .asked = &copy_asked };
        var starts: [6][2]i32 = undefined;
        const start_count = trial % 6;
        for (starts[0..start_count]) |*start| start.* = .{ random.within(-500, 500), random.within(-400, 400) };
        const want = rangeSearch(&copy, starts[0..start_count], range, scratch);

        const block: RangeBlock = .{ .planes = &planes, .source = &source, .source_stride = 64, .x = x, .y = y, .w = width, .h = height, .predictors = predictors, .lambda = lambda, .exact = exact, .asked = &library_asked };
        context.* = .{ .block = &block };
        var hook: utility.Hook = .{ .entry = exactHook, .data = context };
        var all_starts: [7][2]i32 = undefined;
        all_starts[0] = .{ 0, 0 };
        @memcpy(all_starts[1..][0..start_count], starts[0..start_count]);
        const stages = [_]ve.VeMotionStage{
            .{ .points = &hexagon8, .count = 6, .scale = 4, .rounds = 64, .flags = ve.VEMSF_RANGE },
            .{ .points = &diamond8, .count = 4, .scale = 4, .rounds = 1, .flags = 0 },
        };
        const fine = [_]ve.VeMotionStage{
            .{ .points = &order, .count = 8, .scale = 2, .rounds = 1, .flags = 0 },
            .{ .points = &order, .count = 8, .scale = 1, .rounds = 1, .flags = if (exact) ve.VEMSF_EXACT else ve.VEMSF_CONFIRM },
        };
        const rates: ve.VeVectorRates = .{
            .tables = .{ &table[0], &table[1] },
            .table_size = 16,
            .escape_base = .{ 3, 3 },
            .escape_scale = 1,
            .escape_offset = 2,
            .escape_order = 1,
            .escape_unit = 1,
            .predictors = predictors,
            .predictor_count = 2,
            .lambda = lambda,
            .shift = 8,
        };
        var planes_at: [4]?[*]const u8 = undefined;
        for (0..4) |which| planes_at[which] = planes.at(which, @intCast(x), @intCast(y));
        const limits = rangeLimits(&block);
        const search: ve.VeMotionSearch = .{
            .source = &source,
            .source_stride = 64,
            .planes = planes_at,
            .plane_stride = plane_stride,
            .starts = &all_starts,
            .stages = &stages,
            .fine_stages = &fine,
            .lattice = &lattice,
            .predict = &hook,
            .rates = &rates,
            .rate_hook = null,
            .work = work,
            .width = width,
            .height = height,
            .unit_shift = 2,
            .least = .{ limits[0], limits[2] },
            .most = .{ limits[1], limits[3] },
            .start_count = @intCast(1 + start_count),
            .stage_count = 2,
            .fine_count = 2,
            .fine_metric = ve.VEDIST_SATD,
            .range = range * 4,
            .weight = 1,
            .flags = ve.VEMF_SKIP_OUTSIDE,
        };
        var found: ve.VeMotionFound = .{};
        rig.veb.MotionSearch(&search, &found);
        try testing.expectEqual(want.mv, found.mv);
        try testing.expectEqual(want.cost, found.cost);
        try testing.expectEqual(copy_asked.count, library_asked.count);
        for (0..@min(copy_asked.count, copy_asked.mvs.len)) |index| try testing.expectEqual(copy_asked.mvs[index], library_asked.mvs[index]);
    }
    testing.allocator.destroy(context);
    testing.allocator.destroy(work);
    testing.allocator.destroy(scratch);
    planes.free();
    try rig.deinit();
}

// --- the third search, written out: eighths, the codec's costs --------------

const huge: f64 = 1e300;
const border_reach = margin - 4;

const EighthBlock = struct {
    planes: *const Planes,
    source: [*]const u8,
    source_stride: usize,
    x: i32,
    y: i32,
    w: u32,
    h: u32,
    /// The predictor, (row, column) in eighths.
    pred: [2]i32,
    sad_lambda: f64,
    range: i32,
    finest: i32,
    high_precision: bool,
    /// The area the distortion is measured within.
    area: [2]u32,
    /// The vectors at or beyond which nothing is predicted.
    refuse: i32,
    frame: *[plane_size]u8,
    asked: *Asked,
};

/// A vector's bits from the predictor, in 256ths: (row, column) eighths.
fn eighthBits(pred: [2]i32, row: i32, column: i32) u32 {
    const down: u32 = @abs(row - pred[0]);
    const across: u32 = @abs(column - pred[1]);
    return 256 * (2 + (@as(u32, 32) - @clz(down)) + (@as(u32, 32) - @clz(across))) + (down & 7) * 37 + (across & 7) * 29;
}

/// The prediction at (row, column) eighths into the frame at the block's
/// place: bilinear between whole samples.
fn eighthPredict(block: *const EighthBlock, row: i32, column: i32) void {
    const qx = block.x * 8 + column;
    const qy = block.y * 8 + row;
    const fraction_x: u32 = @intCast(qx & 7);
    const fraction_y: u32 = @intCast(qy & 7);
    const base = block.planes.at(0, qx >> 3, qy >> 3);
    const out = block.frame[@as(usize, @intCast(block.y)) * plane_stride + @as(usize, @intCast(block.x)) ..];
    for (0..block.h) |line| {
        for (0..block.w) |sample| {
            const top_left: u32 = base[line * plane_stride + sample];
            const top_right: u32 = base[line * plane_stride + sample + 1];
            const bottom_left: u32 = base[(line + 1) * plane_stride + sample];
            const bottom_right: u32 = base[(line + 1) * plane_stride + sample + 1];
            const sum = (8 - fraction_x) * (8 - fraction_y) * top_left + fraction_x * (8 - fraction_y) * top_right + (8 - fraction_x) * fraction_y * bottom_left + fraction_x * fraction_y * bottom_right;
            out[line * plane_stride + sample] = @intCast((sum + 32) >> 6);
        }
    }
}

/// The SATD within the area: 8x8 parts over the block rounded up to them
/// where it is 8 or more both ways, else 4x4 parts.
fn eighthSatd(block: *const EighthBlock) u32 {
    const x: u32 = @intCast(block.x);
    const y: u32 = @intCast(block.y);
    if (x >= block.area[0] or y >= block.area[1]) return 0;
    const width = @min(block.w, block.area[0] - x);
    const height = @min(block.h, block.area[1] - y);
    const samples = block.frame[y * plane_stride + x ..].ptr;
    if (width >= 8 and height >= 8) return _distortion.satd8(3, block.source, block.source_stride, samples, plane_stride, (width + 7) & ~@as(u32, 7), (height + 7) & ~@as(u32, 7));
    return _distortion.satd4(2, block.source, block.source_stride, samples, plane_stride, width, height);
}

fn eighthSubpelCost(block: *const EighthBlock, row: i32, column: i32) f64 {
    if (@abs(row) >= block.refuse or @abs(column) >= block.refuse) return huge;
    block.asked.add(.{ column, row });
    eighthPredict(block, row, column);
    const difference = eighthSatd(block);
    return @as(f64, @floatFromInt(difference)) + block.sad_lambda * @as(f64, @floatFromInt(eighthBits(block.pred, row, column))) / 256.0;
}

fn eighthWholeCost(block: *const EighthBlock, limits: [4]i32, row: i32, column: i32) f64 {
    if (row < limits[0] or row > limits[1] or column < limits[2] or column > limits[3]) return 1e300;
    const sad = _distortion.sad(block.source, block.source_stride, block.planes.at(0, block.x + column, block.y + row), plane_stride, block.w, block.h);
    return @as(f64, @floatFromInt(sad)) + block.sad_lambda * @as(f64, @floatFromInt(eighthBits(block.pred, row * 8, column * 8))) / 256.0;
}

/// The search in whole samples, then the fractions: (row, column) eighths.
fn eighthSearch(block: *const EighthBlock, starts: []const [2]i32) [2]i32 {
    const limits = [4]i32{
        @max(-block.range, -border_reach - block.y),
        @min(block.range, picture_height + border_reach - @as(i32, @intCast(block.h)) - block.y),
        @max(-block.range, -border_reach - block.x),
        @min(block.range, picture_width + border_reach - @as(i32, @intCast(block.w)) - block.x),
    };
    var best: [2]i32 = .{ 0, 0 };
    var best_j = eighthWholeCost(block, limits, 0, 0);
    for (starts) |start| {
        const row = @max(limits[0], @min(limits[1], start[0]));
        const column = @max(limits[2], @min(limits[3], start[1]));
        if (row == best[0] and column == best[1]) continue;
        const j = eighthWholeCost(block, limits, row, column);
        if (j < best_j) {
            best_j = j;
            best = .{ row, column };
        }
    }
    const around = [8][2]i32{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 }, .{ -1, -1 }, .{ -1, 1 }, .{ 1, -1 }, .{ 1, 1 } };
    var step: i32 = 8;
    while (step >= 1) : (step = @divTrunc(step, 2)) {
        var rounds: u32 = 0;
        while (rounds < 16) : (rounds += 1) {
            const centre = best;
            for (around) |offset| {
                const row = centre[0] + offset[0] * step;
                const column = centre[1] + offset[1] * step;
                const j = eighthWholeCost(block, limits, row, column);
                if (j < best_j) {
                    best_j = j;
                    best = .{ row, column };
                }
            }
            if (best[0] == centre[0] and best[1] == centre[1]) break;
        }
    }
    var mv: [2]i32 = .{ best[0] * 8, best[1] * 8 };
    var fine_j = eighthSubpelCost(block, mv[0], mv[1]);
    var fine_step: i32 = 4;
    while (fine_step >= block.finest) {
        if (fine_step == 1 and !block.high_precision) break;
        const centre = mv;
        for (around) |offset| {
            const candidate: [2]i32 = .{ centre[0] + offset[0] * fine_step, centre[1] + offset[1] * fine_step };
            const j = eighthSubpelCost(block, candidate[0], candidate[1]);
            if (j < fine_j) {
                fine_j = j;
                mv = candidate;
            }
        }
        if (fine_step == 1) break;
        fine_step = @divExact(fine_step, 2);
    }
    return mv;
}

fn eighthPredictHook(hook: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const block: *const EighthBlock = @ptrCast(@alignCast(hook.data.?));
    const prediction: *ve.VePrediction = @ptrCast(@alignCast(message.?));
    const column = prediction.mv[0];
    const row = prediction.mv[1];
    if (@abs(row) >= block.refuse or @abs(column) >= block.refuse) return 0;
    block.asked.add(prediction.mv);
    eighthPredict(block, row, column);
    const x: u32 = @intCast(block.x);
    const y: u32 = @intCast(block.y);
    prediction.samples = block.frame[y * plane_stride + x ..].ptr;
    prediction.stride = plane_stride;
    if (x >= block.area[0] or y >= block.area[1]) {
        prediction.width = 0;
        prediction.height = 0;
        return 1;
    }
    var width = @min(block.w, block.area[0] - x);
    var height = @min(block.h, block.area[1] - y);
    if (width >= 8 and height >= 8) {
        width = (width + 7) & ~@as(u32, 7);
        height = (height + 7) & ~@as(u32, 7);
    }
    prediction.width = width;
    prediction.height = height;
    return 1;
}

fn eighthRateHook(hook: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const block: *const EighthBlock = @ptrCast(@alignCast(hook.data.?));
    const vector_cost: *ve.VeVectorCost = @ptrCast(@alignCast(message.?));
    vector_cost.cost = block.sad_lambda * @as(f64, @floatFromInt(eighthBits(block.pred, vector_cost.mv[1], vector_cost.mv[0]))) / 256.0;
    return 0;
}

test "a search in eighths whose fractions and costs are the codec's is the one written out, the hooks asked alike" {
    var rig: Rig = .{};
    try rig.init();
    const planes = try Planes.make(0);
    var random: Random = .{ .seed = 1 };
    var source: [64 * 64]u8 = undefined;
    const copy_frame = try testing.allocator.create([plane_size]u8);
    const library_frame = try testing.allocator.create([plane_size]u8);
    @memset(copy_frame, 0);
    @memset(library_frame, 0);
    var work: [8]u8 = undefined;
    const sides = [_]u32{ 4, 8, 16, 32, 64, 12 };
    // (row, column) as the copy steps; (x, y) as the library's.
    const around = [8][2]i8{ .{ 0, -1 }, .{ 0, 1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, -1 }, .{ 1, -1 }, .{ -1, 1 }, .{ 1, 1 } };
    for (0..500) |trial| {
        const width = sides[trial % sides.len];
        const height = sides[(trial / sides.len) % sides.len];
        const x = random.within(0, picture_width - @as(i32, @intCast(width)));
        const y = random.within(0, picture_height - @as(i32, @intCast(height)));
        const truth: [2]i32 = .{ random.within(-60, 60), random.within(-60, 60) };
        sourceBlock(&random, &source, x, y, width, height, truth, @intCast(trial % 5));
        var copy_asked: Asked = .{};
        var library_asked: Asked = .{};
        const area: [2]u32 = if (trial % 3 == 0) .{ @intCast(random.within(10, picture_width / 4) * 4), @intCast(random.within(8, picture_height / 4) * 4) } else .{ picture_width, picture_height };
        const settings = .{
            .pred = [2]i32{ random.within(-200, 200), random.within(-200, 200) },
            .sad_lambda = @as(f64, @floatFromInt(random.within(0, 5000))) / 64.0,
            .range = random.within(4, 64),
            .finest = @as(i32, 1) << @intCast(random.within(0, 2)),
            .high_precision = trial % 2 == 0,
            .refuse = if (trial % 5 == 0) random.within(20, 200) else (1 << 14) - 8,
        };
        const copy: EighthBlock = .{ .planes = &planes, .source = &source, .source_stride = 64, .x = x, .y = y, .w = width, .h = height, .pred = settings.pred, .sad_lambda = settings.sad_lambda, .range = settings.range, .finest = settings.finest, .high_precision = settings.high_precision, .area = area, .refuse = settings.refuse, .frame = copy_frame, .asked = &copy_asked };
        var starts: [6][2]i32 = undefined;
        starts[0] = .{ 0, 0 };
        const start_count = 1 + trial % 6;
        for (starts[1..start_count]) |*start| start.* = .{ random.within(-90, 90), random.within(-90, 90) };
        const want = eighthSearch(&copy, starts[0..start_count]);

        var block = copy;
        block.frame = library_frame;
        block.asked = &library_asked;
        var predict_hook: utility.Hook = .{ .entry = eighthPredictHook, .data = &block };
        var rate_hook: utility.Hook = .{ .entry = eighthRateHook, .data = &block };
        var eighth_starts: [6][2]i32 = undefined;
        for (starts[0..start_count], 0..) |start, index| eighth_starts[index] = .{ start[1] * 8, start[0] * 8 };
        var stages: [4]ve.VeMotionStage = undefined;
        for (&stages, 0..) |*stage, index| stage.* = .{ .points = &around, .count = 8, .scale = @as(i32, 64) >> @intCast(index), .rounds = 16, .flags = 0 };
        var fine: [3]ve.VeMotionStage = undefined;
        var fine_count: u32 = 0;
        var step: i32 = 4;
        while (step >= copy.finest) : (step = @divTrunc(step, 2)) {
            if (step == 1 and !copy.high_precision) break;
            fine[fine_count] = .{ .points = &around, .count = 8, .scale = step, .rounds = 1, .flags = ve.VEMSF_UNBOUNDED };
            fine_count += 1;
            if (step == 1) break;
        }
        const least_row = @max(-copy.range, -border_reach - y);
        const most_row = @min(copy.range, picture_height + border_reach - @as(i32, @intCast(height)) - y);
        const least_column = @max(-copy.range, -border_reach - x);
        const most_column = @min(copy.range, picture_width + border_reach - @as(i32, @intCast(width)) - x);
        const search: ve.VeMotionSearch = .{
            .source = &source,
            .source_stride = 64,
            .planes = .{ planes.at(0, x, y), null, null, null },
            .plane_stride = plane_stride,
            .starts = &eighth_starts,
            .stages = &stages,
            .fine_stages = &fine,
            .lattice = null,
            .predict = &predict_hook,
            .rates = null,
            .rate_hook = &rate_hook,
            .work = &work,
            .width = width,
            .height = height,
            .unit_shift = 3,
            .least = .{ least_column * 8, least_row * 8 },
            .most = .{ most_column * 8, most_row * 8 },
            .start_count = @intCast(start_count),
            .stage_count = 4,
            .fine_count = fine_count,
            .fine_metric = ve.VEDIST_SATD | ve.VEDISTF_HALVED,
            .range = 0,
            .weight = 1,
            .flags = 0,
        };
        var found: ve.VeMotionFound = .{};
        rig.veb.MotionSearch(&search, &found);
        try testing.expectEqual([2]i32{ want[1], want[0] }, found.mv);
        try testing.expectEqual(copy_asked.count, library_asked.count);
        for (0..@min(copy_asked.count, copy_asked.mvs.len)) |index| try testing.expectEqual(copy_asked.mvs[index], library_asked.mvs[index]);
        try testing.expectEqualSlices(u8, copy_frame, library_frame);
    }
    testing.allocator.destroy(library_frame);
    testing.allocator.destroy(copy_frame);
    planes.free();
    try rig.deinit();
}

test "a vector's rate: lambda times the bits from the nearer predictor; past the tables an Exp-Golomb code" {
    const table: [4]u32 = .{ 1, 3, 5, 5 };
    var rates: ve.VeVectorRates = .{
        .tables = .{ &table, &table },
        .table_size = 4,
        .escape_base = .{ 3, 3 },
        .escape_scale = 1,
        .escape_offset = 2,
        .escape_order = 1,
        .escape_unit = 1,
        .predictors = .{ .{ 0, 0 }, .{ 10, 10 } },
        .predictor_count = 2,
        .lambda = 256,
        .shift = 8,
    };
    try testing.expectEqual(@as(u32, 2), _motion.tableRate(&rates, .{ 0, 0 }));
    try testing.expectEqual(@as(u32, 2), _motion.tableRate(&rates, .{ 10, 10 }));
    for (0..300) |magnitude| {
        const value: i32 = @intCast(magnitude);
        try testing.expectEqual(rangeMvdBits(value) + 1, _motion.tableRate(&rates, .{ -value, 0 }));
    }
    rates.predictor_count = 0;
    try testing.expectEqual(@as(u32, 0), _motion.tableRate(&rates, .{ 7, 7 }));
    try testing.expectEqual(@as(u32, 4), _motion.expGolombBits(0, 3));
    try testing.expectEqual(@as(u32, 6), _motion.expGolombBits(8, 3));
    try testing.expectEqual(@as(u32, 1), _motion.expGolombBits(0, 0));
    try testing.expectEqual(@as(u32, 65), _motion.expGolombBits(0xFFFF_FFFF, 0));
}
