// SPDX-License-Identifier: MIT
//! The forward transforms and the quantiser: a 4x4 block's coefficients
//! (the core transform, ../recon.zig's `forward4`), an 8x8 block's
//! (`forward8`), Intra_16x16's sixteen DCs through a 4x4 Hadamard
//! transform, 4:2:0 chroma's four DCs through the 2x2 one
//! (../recon.zig's `hadamard2`), each quantised to the levels the stream
//! carries, in scan order.
//!
//! A level is the coefficient times the quantiser's scale for its place
//! (LevelScale2, ../recon.zig's `level2`; for an 8x8 block `level8`),
//! shifted down by 15 + QP / 6 - a DC transform's by one more, an 8x8
//! block's by seven more - with a dead zone: a coefficient is
//! rounded up only past two thirds of a step, which leaves the many
//! small ones of a picture's detail at 0 for the bits they would cost.
//! Taking the levels back to coefficients is the decoder's scaling
//! (../transform.zig), so that what is reconstructed is what is decoded.
//!
//! An inter block's dead zone is wider - a coefficient is rounded up only
//! past five sixths of a step - and its levels are weighed before they
//! are kept (`score`): a few scattered levels of 1 left by a good
//! prediction cost more bits than the detail they bring back, so the
//! encoder drops them a block, an 8x8 block or a macroblock at a time.
//!
//! The transforms and the quantiser run for every block the encoder
//! weighs, without a safe build's checks (common.checked): their blocks
//! are arrays of 4, 16 and 64, walked by loops of those sizes and the
//! scans' places within them; `first` is 0 or 1; the QP is 0 to 51, so a
//! shift is 15 to 23 (30 for an 8x8 block); and a residual of 8-bit
//! samples keeps every product inside its integers, as `block4` and
//! `block8` say.

const recon = @import("../recon.zig");
const checked = @import("../common.zig").checked;
const transform = @import("../transform.zig");
const zigzag4 = @import("../params.zig").zigzag4;
const zigzag8 = @import("../params.zig").zigzag8;
const most_level = @import("cavlc.zig").most_level;

/// A quantiser: QP's scales and shift, and the dead zone's offset.
pub const Quant = struct {
    /// LevelScale2 of QP % 6 by the kind of place (`recon.kindOf`).
    scale: *const [3]i32,
    /// An 8x8 block's scale of QP % 6 by place (raster).
    scale8: *const [64]i32,
    /// The same in scan order, for whole blocks at a time.
    scan4: *const [16]u32,
    scan8: *const [64]u32,
    shift: u6,
    /// What is added before the shift: a third of a step.
    offset: u64,

    /// The quantiser of an intra block at `qp` (0 to 51).
    pub fn intra(qp: i32) Quant {
        const shift: u6 = @intCast(15 + @divTrunc(qp, 6));
        return .{
            .scale = &recon.level2[@intCast(@mod(qp, 6))],
            .scale8 = &level8[@intCast(@mod(qp, 6))],
            .scan4 = &scan_scale4[@intCast(@mod(qp, 6))],
            .scan8 = &scan_scale8[@intCast(@mod(qp, 6))],
            .shift = shift,
            .offset = (@as(u64, 1) << shift) / 3,
        };
    }

    /// The quantiser of an inter block at `qp` (0 to 51): a sixth of a
    /// step added, the residual of a prediction being mostly small
    /// differences the next picture's prediction will carry on.
    pub fn inter(qp: i32) Quant {
        const shift: u6 = @intCast(15 + @divTrunc(qp, 6));
        return .{
            .scale = &recon.level2[@intCast(@mod(qp, 6))],
            .scale8 = &level8[@intCast(@mod(qp, 6))],
            .scan4 = &scan_scale4[@intCast(@mod(qp, 6))],
            .scan8 = &scan_scale8[@intCast(@mod(qp, 6))],
            .shift = shift,
            .offset = (@as(u64, 1) << shift) / 6,
        };
    }
};

/// What `score` gives a block whose levels are worth keeping whatever
/// the others are: one with a level larger than 1.
pub const keep_score: u32 = 9;

/// A level of 1's worth by the run of zeros before it in scan order: the
/// longer the run, the more bits it takes for what it brings back; past
/// the table, nothing.
const run_score = [16]u8{ 3, 2, 2, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

/// What a block's levels (scan order) are worth keeping: `keep_score`
/// once a level is larger than 1, otherwise the worth of each level of 1
/// by the zeros before it, at most `keep_score`.
pub fn score(levels: []const i32) u32 {
    @setRuntimeSafety(checked);
    var total: u32 = 0;
    var run: usize = 0;
    for (levels) |value| {
        if (value == 0) {
            run += 1;
            continue;
        }
        if (@abs(value) > 1) return keep_score;
        total += run_score[@min(run, run_score.len - 1)];
        run = 0;
        if (total >= keep_score) return keep_score;
    }
    return total;
}

/// The least worth an 8x8 luma block's four blocks keep their levels
/// with, a macroblock's sixteen, and a chroma plane's four AC blocks.
pub const keep_8x8: u32 = 4;
pub const keep_luma: u32 = 6;
pub const keep_chroma_ac: u32 = 7;

/// A coefficient times `scale`, shifted down by `shift` past the dead
/// zone `offset`, its sign kept; no larger than CAVLC writes.
inline fn level(coef: i32, scale: i32, offset: u64, shift: u6) i32 {
    @setRuntimeSafety(checked);
    const magnitude: u64 = (@as(u64, @abs(coef)) * @as(u64, @intCast(scale)) + offset) >> shift;
    const kept: i32 = @intCast(@min(magnitude, most_level));
    return if (coef < 0) -kept else kept;
}

/// LevelScale2 by QP % 6 in the 4x4 scan's order.
const scan_scale4: [6][16]u32 = blk: {
    var table: [6][16]u32 = undefined;
    for (0..6) |rem| {
        for (0..16) |at| table[rem][at] = recon.level2[rem][recon.kindOf(zigzag4[at])];
    }
    break :blk table;
};

/// `level8` in the 8x8 scan's order.
const scan_scale8: [6][64]u32 = blk: {
    @setEvalBranchQuota(10000);
    var table: [6][64]u32 = undefined;
    for (0..6) |rem| {
        for (0..64) |at| table[rem][at] = level8[rem][zigzag8[at]];
    }
    break :blk table;
};

/// The 4x4 scan as a shuffle of a block's raster order.
const scan_mask4: @Vector(16, i32) = blk: {
    var mask: [16]i32 = undefined;
    for (0..16) |at| mask[at] = zigzag4[at];
    break :blk mask;
};

/// Levels of `values` (scan order) scaled by `scales`, shifted down by
/// `shift` past the dead zone `offset`, their signs kept, no larger than
/// CAVLC writes: `level` on a vector, in integers wide enough for the
/// largest product (`Wide`).
inline fn levelsOf(comptime lanes: usize, comptime Wide: type, values: @Vector(lanes, i32), scales: @Vector(lanes, Wide), offset: Wide, shift: u6) @Vector(lanes, i32) {
    @setRuntimeSafety(checked);
    const magnitudes: @Vector(lanes, Wide) = @intCast(@abs(values));
    const shifted = (magnitudes * scales + @as(@Vector(lanes, Wide), @splat(offset))) >> @splat(@intCast(shift));
    const kept: @Vector(lanes, i32) = @intCast(@min(shifted, @as(@Vector(lanes, Wide), @splat(most_level))));
    return @select(i32, values < @as(@Vector(lanes, i32), @splat(0)), -kept, kept);
}

/// A 4x4 block's coefficients (raster) as levels in scan order, from scan
/// place `first` on - 0 for a whole block, 1 for the AC of a block whose
/// DC goes on its own - into `levels[0 ..]`; how many are not 0. A
/// coefficient of a residual of 8-bit samples is under 2^14 and a scale
/// under 2^14, so the products fit 32 bits.
pub fn block4(quantiser: *const Quant, coefs: *const [16]i32, first: usize, out: []i32) u32 {
    @setRuntimeSafety(checked);
    const raster: @Vector(16, i32) = coefs.*;
    const scanned = @shuffle(i32, raster, undefined, scan_mask4);
    const made: [16]i32 = levelsOf(16, u32, scanned, quantiser.scan4.*, @intCast(quantiser.offset), quantiser.shift);
    @memcpy(out[0 .. 16 - first], made[first..]);
    const nonzero: @Vector(16, u1) = @intFromBool(@as(@Vector(16, i32), made) != @as(@Vector(16, i32), @splat(0)));
    return @reduce(.Add, @as(@Vector(16, u32), @intCast(nonzero))) - @intFromBool(first == 1 and made[0] != 0);
}

/// The squared length of the forward 8x8 transform's row `row`: 512 for
/// rows 0 and 4, 578 for the odd ones, 320 for rows 2 and 6. The rows are
/// orthogonal; these are what the quantiser divides out.
fn rowLength8(row: usize) u64 {
    if (row % 4 == 0) return 512;
    if (row % 2 == 1) return 578;
    return 320;
}

/// The quantiser's scale of an 8x8 block's place (raster) by QP % 6:
/// 2^36 over the squared lengths of the place's row and column and
/// normAdjust8x8 - what takes `forward8`'s coefficient, shifted down by
/// 22 + QP / 6, to the level the decoder's scaling (LevelScale8x8 of a
/// flat matrix) and inverse transform take back to the residual.
pub const level8: [6][64]i32 = blk: {
    @setEvalBranchQuota(20000);
    var table: [6][64]i32 = undefined;
    for (0..6) |rem| {
        for (0..64) |place| {
            const divisor = rowLength8(place >> 3) * rowLength8(place & 7) * transform.norm8At(rem, place);
            table[rem][place] = @intCast(((@as(u64, 1) << 36) + divisor / 2) / divisor);
        }
    }
    break :blk table;
};

/// One line of the forward 8x8 transform: the integer transform whose
/// inverse is 8.5.13's, eight times its rows, so that nothing is rounded.
inline fn line8(values: [8]i32) [8]i32 {
    @setRuntimeSafety(checked);
    const sum07 = values[0] + values[7];
    const sum16 = values[1] + values[6];
    const sum25 = values[2] + values[5];
    const sum34 = values[3] + values[4];
    const diff07 = values[0] - values[7];
    const diff16 = values[1] - values[6];
    const diff25 = values[2] - values[5];
    const diff34 = values[3] - values[4];
    const outer_sum = sum07 + sum34;
    const inner_sum = sum16 + sum25;
    const outer_diff = sum07 - sum34;
    const inner_diff = sum16 - sum25;
    return .{
        8 * (outer_sum + inner_sum),
        12 * diff07 + 10 * diff16 + 6 * diff25 + 3 * diff34,
        8 * outer_diff + 4 * inner_diff,
        10 * diff07 - 3 * diff16 - 12 * diff25 - 6 * diff34,
        8 * (outer_sum - inner_sum),
        6 * diff07 - 12 * diff16 + 3 * diff25 + 10 * diff34,
        4 * outer_diff - 8 * inner_diff,
        3 * diff07 - 6 * diff16 + 10 * diff25 - 12 * diff34,
    };
}

/// The forward 8x8 transform of a residual (raster, eight wide), rows
/// then columns, into `out` (raster).
pub fn forward8(residual: *const [64]i32, out: *[64]i32) void {
    @setRuntimeSafety(checked);
    var rows: [64]i32 = undefined;
    for (0..8) |row| rows[row * 8 ..][0..8].* = line8(residual[row * 8 ..][0..8].*);
    for (0..8) |column| {
        var values: [8]i32 = undefined;
        for (0..8) |row| values[row] = rows[row * 8 + column];
        const transformed = line8(values);
        for (0..8) |row| out[row * 8 + column] = transformed[row];
    }
}

/// An 8x8 block's coefficients (raster, `forward8`'s) as levels in scan
/// order into `levels`; how many are not 0.
pub fn block8(quantiser: *const Quant, coefs: *const [64]i32, out: *[64]i32) u32 {
    @setRuntimeSafety(checked);
    var scanned: [64]i32 = undefined;
    for (0..64) |at| scanned[at] = coefs[zigzag8[at]];
    var count: u32 = 0;
    inline for (0..4) |part| {
        const values: @Vector(16, i32) = scanned[part * 16 ..][0..16].*;
        const narrow: @Vector(16, u32) = quantiser.scan8[part * 16 ..][0..16].*;
        const scales: @Vector(16, u64) = @intCast(narrow);
        const made = levelsOf(16, u64, values, scales, quantiser.offset << 7, quantiser.shift + 7);
        out[part * 16 ..][0..16].* = made;
        const nonzero: @Vector(16, u1) = @intFromBool(made != @as(@Vector(16, i32), @splat(0)));
        count += @reduce(.Add, @as(@Vector(16, u32), @intCast(nonzero)));
    }
    return count;
}

/// Intra_16x16's sixteen DCs (raster by block) through the 4x4 Hadamard
/// transform, halved, and quantised into `levels` in scan order; how
/// many are not 0.
pub fn lumaDc(quantiser: *const Quant, dcs: *const [16]i32, levels: *[16]i32) u32 {
    @setRuntimeSafety(checked);
    var rows: [16]i32 = undefined;
    for (0..4) |row| {
        const a = dcs[row * 4 + 0];
        const b = dcs[row * 4 + 1];
        const c = dcs[row * 4 + 2];
        const d = dcs[row * 4 + 3];
        rows[row * 4 + 0] = a + b + c + d;
        rows[row * 4 + 1] = a + b - c - d;
        rows[row * 4 + 2] = a - b - c + d;
        rows[row * 4 + 3] = a - b + c - d;
    }
    var out: [16]i32 = undefined;
    for (0..4) |column| {
        const a = rows[0 * 4 + column];
        const b = rows[1 * 4 + column];
        const c = rows[2 * 4 + column];
        const d = rows[3 * 4 + column];
        out[0 * 4 + column] = @divTrunc(a + b + c + d, 2);
        out[1 * 4 + column] = @divTrunc(a + b - c - d, 2);
        out[2 * 4 + column] = @divTrunc(a - b - c + d, 2);
        out[3 * 4 + column] = @divTrunc(a - b + c - d, 2);
    }
    var count: u32 = 0;
    for (0..16) |at| {
        const value = level(out[zigzag4[at]], quantiser.scale[0], 2 * quantiser.offset, quantiser.shift + 1);
        levels[at] = value;
        count += @intFromBool(value != 0);
    }
    return count;
}

/// 4:2:0 chroma's four DCs (by row * 2 + column) through the 2x2
/// transform and quantised into `levels`, in the same order; how many
/// are not 0.
pub fn chromaDc(quantiser: *const Quant, dcs: [4]i32, levels: *[4]i32) u32 {
    @setRuntimeSafety(checked);
    const out = recon.hadamard2(dcs);
    var count: u32 = 0;
    for (0..4) |at| {
        const value = level(out[at], quantiser.scale[0], 2 * quantiser.offset, quantiser.shift + 1);
        levels[at] = value;
        count += @intFromBool(value != 0);
    }
    return count;
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "a flat residual through the transform, the quantiser and the decoder's scaling comes back" {
    // A block of 20s at QP 10: its DC alone, and after the decoder's
    // scaling and inverse transform every sample is 20 again.
    const residual: [16]i32 = @splat(20);
    var coefs: [16]i32 = undefined;
    recon.forward4(i32, &residual, 4, &coefs);
    const quantiser = Quant.intra(10);
    var levels: [16]i32 = undefined;
    try testing.expectEqual(@as(u32, 1), block4(&quantiser, &coefs, 0, &levels));
    var back: [16]i32 = @splat(0);
    for (0..16) |at| back[zigzag4[at]] = levels[at];
    var scales: transform.Scales = undefined;
    const flat: [6][16]u8 = @splat(@splat(16));
    const flat8: [6][64]u8 = @splat(@splat(16));
    scales.init(&flat, &flat8);
    transform.scale4(&back, &scales.s4[0][10 % 6], 10, false);
    var samples: [16]u8 = @splat(0);
    transform.idct4Add(u8, &samples, 4, &back, 255);
    for (samples) |sample| try testing.expectEqual(@as(u8, 20), sample);
}

test "an inter block's dead zone is wider than an intra block's; a block's worth" {
    // A coefficient of three quarters of a step: an intra level of 1, an
    // inter level of 0.
    const qp = 28;
    const step_coef: i32 = @intCast((@as(i64, 1) << (15 + qp / 6)) * 3 / 4 / recon.level2[qp % 6][0]);
    var coefs: [16]i32 = @splat(0);
    coefs[0] = step_coef;
    var levels: [16]i32 = undefined;
    try testing.expectEqual(@as(u32, 1), block4(&Quant.intra(qp), &coefs, 0, &levels));
    try testing.expectEqual(@as(u32, 0), block4(&Quant.inter(qp), &coefs, 0, &levels));
    try testing.expectEqual(@as(u32, 0), score(&[_]i32{ 0, 0, 0, 0, 0, 0, 0, 1, 0, 0 }));
    try testing.expectEqual(@as(u32, 3 + 2), score(&[_]i32{ -1, 0, 1, 0, 0 }));
    try testing.expectEqual(keep_score, score(&[_]i32{ 0, 2 }));
    try testing.expectEqual(keep_score, score(&[_]i32{ 1, 1, 1, 1 }));
}

test "an 8x8 residual through the forward transform, the quantiser, the decoder's scaling and inverse transform comes back" {
    var scales: transform.Scales = undefined;
    const flat: [6][16]u8 = @splat(@splat(16));
    const flat8: [6][64]u8 = @splat(@splat(16));
    scales.init(&flat, &flat8);
    var seed: u32 = 0x2545F491;
    for (0..40) |_| {
        var residual: [64]i32 = undefined;
        for (&residual) |*value| {
            seed = seed *% 1664525 +% 1013904223;
            value.* = @as(i32, @intCast(seed >> 24)) - 128;
        }
        var coefs: [64]i32 = undefined;
        forward8(&residual, &coefs);
        for ([_]i32{ 0, 4, 18 }) |qp| {
            // Rounded to the nearest level, no dead zone.
            var quantiser = Quant.intra(qp);
            quantiser.offset = @as(u64, 1) << (quantiser.shift - 1);
            var levels: [64]i32 = undefined;
            _ = block8(&quantiser, &coefs, &levels);
            var back: [64]i32 = @splat(0);
            for (0..64) |at| back[zigzag8[at]] = levels[at];
            transform.scale8(&back, &scales.s8[0][@intCast(@mod(qp, 6))], qp);
            var samples: [64]u8 = @splat(128);
            transform.idct8Add(u8, &samples, 8, &back, 255);
            // The step at QP 18 is 5; at 0 and 4 under 1.
            const most_error: u32 = if (qp == 18) 8 else 1;
            for (samples, residual) |sample, value| try testing.expect(@abs(@as(i32, sample) - (128 + value)) <= most_error);
        }
    }
    // A flat block: its DC alone.
    const level_residual: [64]i32 = @splat(20);
    var coefs: [64]i32 = undefined;
    forward8(&level_residual, &coefs);
    var levels: [64]i32 = undefined;
    try testing.expectEqual(@as(u32, 1), block8(&Quant.intra(10), &coefs, &levels));
}

test "a block's levels at once are each coefficient's level by its place, at every QP, intra and inter" {
    var random = @import("std").Random.DefaultPrng.init(0x4c45_5645);
    const draw = random.random();
    for (0..52) |qp_index| {
        const qp: i32 = @intCast(qp_index);
        for ([_]Quant{ Quant.intra(qp), Quant.inter(qp) }) |quantiser| {
            for (0..40) |_| {
                // The largest a 4x4 block's coefficient gets is 36 * 255,
                // an 8x8 block's 64 * 255; small ones are the most common.
                var coefs4: [16]i32 = undefined;
                for (&coefs4) |*coef| coef.* = if (draw.boolean()) draw.intRangeAtMost(i32, -9180, 9180) else draw.intRangeAtMost(i32, -40, 40);
                for ([_]usize{ 0, 1 }) |first| {
                    var made: [16]i32 = undefined;
                    const count = block4(&quantiser, &coefs4, first, &made);
                    var expected_count: u32 = 0;
                    for (first..16, 0..) |at, slot| {
                        const place = zigzag4[at];
                        const expected = level(coefs4[place], quantiser.scale[recon.kindOf(place)], quantiser.offset, quantiser.shift);
                        try testing.expectEqual(expected, made[slot]);
                        expected_count += @intFromBool(expected != 0);
                    }
                    try testing.expectEqual(expected_count, count);
                }
                var coefs8: [64]i32 = undefined;
                for (&coefs8) |*coef| coef.* = if (draw.boolean()) draw.intRangeAtMost(i32, -16320, 16320) else draw.intRangeAtMost(i32, -40, 40);
                var made8: [64]i32 = undefined;
                const count8 = block8(&quantiser, &coefs8, &made8);
                var expected_count8: u32 = 0;
                for (0..64) |at| {
                    const place = zigzag8[at];
                    const expected = level(coefs8[place], quantiser.scale8[place], quantiser.offset << 7, quantiser.shift + 7);
                    try testing.expectEqual(expected, made8[at]);
                    expected_count8 += @intFromBool(expected != 0);
                }
                try testing.expectEqual(expected_count8, count8);
            }
        }
    }
}

test "the DC transforms: sixteen equal DCs leave one level, four equal chroma DCs one" {
    const quantiser = Quant.intra(28);
    const dcs: [16]i32 = @splat(16 * 40);
    var levels: [16]i32 = undefined;
    try testing.expectEqual(@as(u32, 1), lumaDc(&quantiser, &dcs, &levels));
    try testing.expect(levels[0] > 0);
    var chroma: [4]i32 = undefined;
    try testing.expectEqual(@as(u32, 1), chromaDc(&quantiser, .{ -640, -640, -640, -640 }, &chroma));
    try testing.expect(chroma[0] < 0);
}

test "residuals of 8-bit samples at their largest, in every sign pattern of a row, through each transform and quantiser at QP 0 and 51" {
    for (0..256) |pattern| {
        var residual4: [16]i32 = undefined;
        var residual8: [64]i32 = undefined;
        for (&residual4, 0..) |*value, at| value.* = if ((pattern >> @intCast(at & 7)) & 1 != 0) 255 else -255;
        for (&residual8, 0..) |*value, at| value.* = if ((pattern >> @intCast(at & 7)) & 1 != 0 and at & 8 == 0) 255 else -255;
        var coefs4: [16]i32 = undefined;
        recon.forward4(i32, &residual4, 4, &coefs4);
        var coefs8: [64]i32 = undefined;
        forward8(&residual8, &coefs8);
        for ([_]i32{ 0, 51 }) |qp| {
            for ([_]Quant{ Quant.intra(qp), Quant.inter(qp) }) |quantiser| {
                var levels4: [16]i32 = undefined;
                _ = block4(&quantiser, &coefs4, 0, &levels4);
                _ = score(&levels4);
                var levels8: [64]i32 = undefined;
                _ = block8(&quantiser, &coefs8, &levels8);
                const dcs: [16]i32 = @splat(coefs4[0]);
                var dc_levels: [16]i32 = undefined;
                _ = lumaDc(&quantiser, &dcs, &dc_levels);
                var chroma_levels: [4]i32 = undefined;
                _ = chromaDc(&quantiser, .{ coefs4[0], -coefs4[0], coefs4[0], coefs4[0] }, &chroma_levels);
                for (levels4 ++ levels8 ++ dc_levels ++ chroma_levels) |value| try testing.expect(@abs(value) <= most_level);
            }
        }
    }
}
