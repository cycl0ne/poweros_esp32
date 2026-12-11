// SPDX-License-Identifier: MIT
//! The forward transforms and the quantiser: a block's residual made
//! coefficients, the coefficients made levels.
//!
//! **The transforms** are the decoder's turned round: the same matrices
//! (../tables.zig) - the DCT of 4 to 32 points, the 4x4 DST of intra
//! luma - applied to rows and then to columns, C = T R T', where the
//! decoder computes R = T' C T. Each 1-D pass folds the block about its
//! middle first, since the DCT's even rows are even about it and its odd
//! rows odd, which halves the products. The first pass is shifted down
//! by log2(N) + depth - 9 bits and the second by log2(N) + 6, which with
//! the decoder's scaling leaves the levels at the step the QP gives.
//!
//! **The quantiser** divides by that step with a dead zone: a level is
//! rounded down unless its remainder is past `dead_zone_intra` of a
//! step (a third) for an intra block, `dead_zone_inter` (a sixth) for an
//! inter one - an inter block's residual is noise more often, and a level
//! saved is worth more there than the error it leaves. Without scaling
//! lists, so every coefficient of a block has the same step.
//!
//! Both run for every block the encoder weighs, without a safe build's
//! checks (common.checked): a block is 4 to 32 square (`log2` 2 to 5),
//! its slices N x N, and the QP 0 to 51, so the quantiser's shift is 16
//! to 28 at 8 bits.

const tables = @import("../tables.zig");
const checked = @import("../common.zig").checked;

/// The rounding of a level, in 512ths of a step.
pub const dead_zone_intra: u32 = 171;
pub const dead_zone_inter: u32 = 85;

/// The quantiser's scale by QP % 6: 2^20 over the decoder's levelScale,
/// so that the two multiply to the transform's gain.
const quant_scale: [6]i64 = blk: {
    var table: [6]i64 = undefined;
    for (&table, tables.level_scale) |*entry, scale| entry.* = @intFromFloat(@round(@as(f64, 1 << 20) / @as(f64, @floatFromInt(scale))));
    break :blk table;
};

/// One forward pass of N = 1 << `log2` points over the N samples of
/// `source`, `stride` apart, into `out`: the DST when `dst`. The folded
/// halves are N / 2 of 16, a row's weights `dct[row * 32 / N]`, below 32.
inline fn pass(source: [*]const i32, stride: usize, log2: u3, dst: bool, out: *[32]i32) void {
    @setRuntimeSafety(checked);
    if (dst) {
        for (0..4) |row| {
            var sum: i32 = 0;
            for (0..4) |column| sum += @as(i32, tables.dst4[row][column]) * source[column * stride];
            out[row] = sum;
        }
        return;
    }
    const n: usize = @as(usize, 1) << log2;
    const half = n / 2;
    const step = @as(usize, 32) >> log2;
    var even: [16]i32 = undefined;
    var odd: [16]i32 = undefined;
    for (0..half) |at| {
        const front = source[at * stride];
        const back = source[(n - 1 - at) * stride];
        even[at] = front + back;
        odd[at] = front - back;
    }
    for (0..n) |row| {
        const weights = &tables.dct[row * step];
        const folded = if (row & 1 == 0) &even else &odd;
        var sum: i32 = 0;
        for (0..half) |at| sum += @as(i32, weights[at]) * folded[at];
        out[row] = sum;
    }
}

/// The coefficients of the N x N residual `residual` (by y * N + x) into
/// `coeff`, by vertical frequency times N plus horizontal: the DST when
/// `dst` (a 4x4 intra luma block), else the DCT. `depth` is the samples'.
pub fn forward(residual: []const i32, log2: u3, dst: bool, depth: u5, coeff: []i32, work: *[32 * 32]i32) void {
    @setRuntimeSafety(checked);
    const n: usize = @as(usize, 1) << log2;
    const first: u5 = @as(u5, log2) + depth - 9;
    const second: u5 = @as(u5, log2) + 6;
    const round_first: i32 = @as(i32, 1) << (first - 1);
    const round_second: i32 = @as(i32, 1) << (second - 1);
    var line: [32]i32 = undefined;
    // Rows: work[ y ][ horizontal frequency ].
    for (0..n) |y| {
        pass(residual.ptr + y * n, 1, log2, dst, &line);
        for (0..n) |frequency| work[y * n + frequency] = (line[frequency] + round_first) >> first;
    }
    // Columns.
    for (0..n) |x| {
        pass(work.ptr + x, n, log2, dst, &line);
        for (0..n) |frequency| coeff[frequency * n + x] = (line[frequency] + round_second) >> second;
    }
}

/// What the levels of a block came to.
pub const Levels = struct {
    /// Levels that are not zero.
    count: u32 = 0,
    /// The sum of their magnitudes.
    sum: u32 = 0,
    /// The last column and row that has one.
    max_x: u32 = 0,
    max_y: u32 = 0,
};

/// The N x N coefficients `coeff` quantised at `qp` (Qp'Y or Qp'C) into
/// `levels`, rounded by `dead_zone` 512ths of a step.
pub fn quantize(coeff: []const i32, log2: u3, qp: i32, depth: u5, dead_zone: u32, levels: []i32) Levels {
    @setRuntimeSafety(checked);
    const n: usize = @as(usize, 1) << log2;
    // 14 bits of the scale, the QP's octaves, and the transform's own
    // shift (15 - depth - log2).
    const shift: u6 = @intCast(14 + @divTrunc(qp, 6) + 15 - @as(i32, depth) - @as(i32, log2));
    const scale = quant_scale[@intCast(@mod(qp, 6))];
    const rounding: i64 = @as(i64, dead_zone) << (shift - 9);
    var made: Levels = .{};
    for (0..n) |y| {
        for (0..n) |x| {
            const value = coeff[y * n + x];
            const magnitude: i64 = @abs(value);
            const level: i32 = @intCast(@min(32767, (magnitude * scale + rounding) >> shift));
            levels[y * n + x] = if (value < 0) -level else level;
            if (level != 0) {
                made.count += 1;
                made.sum += @intCast(level);
                made.max_x = @max(made.max_x, @as(u32, @intCast(x)));
                made.max_y = @max(made.max_y, @as(u32, @intCast(y)));
            }
        }
    }
    return made;
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;
const inverse = @import("../transform.zig");

/// The forward transform as the matrices write it, without the folding.
fn naive(residual: []const i32, log2: u3, dst: bool, coeff: []i32) void {
    const n: usize = @as(usize, 1) << log2;
    const step = @as(usize, 32) >> log2;
    var middle: [32 * 32]i64 = undefined;
    const first: u6 = @as(u6, log2) - 1;
    const second: u6 = @as(u6, log2) + 6;
    for (0..n) |y| {
        for (0..n) |frequency| {
            var sum: i64 = 0;
            for (0..n) |x| {
                const weight: i64 = if (dst) tables.dst4[frequency][x] else tables.dct[frequency * step][x];
                sum += weight * residual[y * n + x];
            }
            middle[y * n + frequency] = (sum + (@as(i64, 1) << (first - 1))) >> first;
        }
    }
    for (0..n) |x| {
        for (0..n) |frequency| {
            var sum: i64 = 0;
            for (0..n) |y| {
                const weight: i64 = if (dst) tables.dst4[frequency][y] else tables.dct[frequency * step][y];
                sum += weight * middle[y * n + x];
            }
            coeff[frequency * n + x] = @intCast((sum + (@as(i64, 1) << (second - 1))) >> second);
        }
    }
}

test "the folded transforms against the matrices; a residual quantised finely comes back through the decoder's scaling and inverse" {
    var prng = std.Random.DefaultPrng.init(0x4652_5744);
    const random = prng.random();
    var residual: [1024]i32 = undefined;
    var coeff: [1024]i32 = undefined;
    var want: [1024]i32 = undefined;
    var levels: [1024]i32 = undefined;
    var back: [1024]i32 = undefined;
    var work: [1024]i32 = undefined;
    var inverse_work: inverse.Work = .{};
    for (2..6) |size| {
        const log2: u3 = @intCast(size);
        const n: usize = @as(usize, 1) << log2;
        for (0..30) |round| {
            const dst = log2 == 2 and round % 2 == 1;
            for (residual[0 .. n * n]) |*sample| sample.* = random.intRangeAtMost(i32, -255, 255);
            forward(residual[0 .. n * n], log2, dst, 8, coeff[0 .. n * n], &work);
            naive(residual[0 .. n * n], log2, dst, want[0 .. n * n]);
            try testing.expectEqualSlices(i32, want[0 .. n * n], coeff[0 .. n * n]);
            // QP 4 is a step of one: rounded to the nearest, the levels
            // scaled and transformed back are the residual within the
            // transforms' own rounding.
            if (round == 0) {
                // A flat block comes back exactly.
                for (residual[0 .. n * n]) |*sample| sample.* = 37;
                forward(residual[0 .. n * n], log2, dst, 8, coeff[0 .. n * n], &work);
                _ = quantize(coeff[0 .. n * n], log2, 4, 8, 256, levels[0 .. n * n]);
                const flat = inverse.Dequant.init(4, 8, log2, 15, -32768, 32767);
                for (levels[0 .. n * n]) |*level| level.* = flat.apply(level.*, 16);
                inverse.inverse(i32, &inverse_work, levels[0 .. n * n], log2, dst, @intCast(n - 1), @intCast(n - 1), 12, -32768, 32767, back[0 .. n * n]);
                if (!dst) for (back[0 .. n * n]) |sample| try testing.expectEqual(@as(i32, 37), sample);
                for (residual[0 .. n * n]) |*sample| sample.* = random.intRangeAtMost(i32, -255, 255);
                forward(residual[0 .. n * n], log2, dst, 8, coeff[0 .. n * n], &work);
            }
            const made = quantize(coeff[0 .. n * n], log2, 4, 8, 256, levels[0 .. n * n]);
            const dequant = inverse.Dequant.init(4, 8, log2, 15, -32768, 32767);
            for (levels[0 .. n * n]) |*level| level.* = dequant.apply(level.*, 16);
            inverse.inverse(i32, &inverse_work, levels[0 .. n * n], log2, dst, @intCast(n - 1), @intCast(n - 1), 12, -32768, 32767, back[0 .. n * n]);
            // The integer matrices are orthogonal only nearly: on samples
            // of +-255 the error's mean square stays under 1.5.
            var squares: u64 = 0;
            for (residual[0 .. n * n], back[0 .. n * n]) |was, now| squares += @as(u64, @abs(was - now)) * @abs(was - now);
            try testing.expect(squares * 2 < 3 * n * n);
            try testing.expect(made.count > 0);
        }
    }
}

test "the dead zone: an intra block's coefficient is a level of 1 from two thirds of a step on" {
    var levels: [16]i32 = undefined;
    var coeff: [16]i32 = @splat(0);
    // The least coefficient that is a level of 1 rounded to the nearest:
    // half a step.
    var at_half: i32 = 0;
    while (true) : (at_half += 1) {
        coeff[0] = at_half;
        if (quantize(&coeff, 2, 4, 8, 256, &levels).count == 1) break;
    }
    var at_dead: i32 = 0;
    while (true) : (at_dead += 1) {
        coeff[0] = at_dead;
        if (quantize(&coeff, 2, 4, 8, dead_zone_intra, &levels).count == 1) break;
    }
    // The dead zone moves the threshold to two thirds of the step.
    const step = 2 * at_half;
    try testing.expect(@abs(@as(f64, @floatFromInt(at_dead)) - @as(f64, @floatFromInt(step)) * (1.0 - 171.0 / 512.0)) <= 1.0);
    coeff[0] = -at_dead;
    _ = quantize(&coeff, 2, 4, 8, dead_zone_intra, &levels);
    try testing.expectEqual(@as(i32, -1), levels[0]);
}

test "residuals of 8-bit samples at their largest, in every sign pattern of a row, through every size and kind at every QP, with either dead zone" {
    var residual: [1024]i32 = undefined;
    var coeff: [1024]i32 = undefined;
    var levels: [1024]i32 = undefined;
    var work: [1024]i32 = undefined;
    for (2..6) |size| {
        const log2: u3 = @intCast(size);
        const n: usize = @as(usize, 1) << log2;
        for (0..16) |pattern| {
            for (residual[0 .. n * n], 0..) |*sample, at| sample.* = if ((pattern >> @intCast(at % 4)) & 1 != 0) 255 else -255;
            for (0..2) |kind| {
                const dst = kind == 1;
                if (dst and log2 != 2) continue;
                forward(residual[0 .. n * n], log2, dst, 8, coeff[0 .. n * n], &work);
                for (0..52) |qp| {
                    for ([_]u32{ dead_zone_intra, dead_zone_inter }) |dead_zone| {
                        const made = quantize(coeff[0 .. n * n], log2, @intCast(qp), 8, dead_zone, levels[0 .. n * n]);
                        try testing.expect(made.max_x < n and made.max_y < n);
                        for (levels[0 .. n * n]) |level| try testing.expect(@abs(level) <= 32767);
                    }
                }
            }
        }
    }
}
