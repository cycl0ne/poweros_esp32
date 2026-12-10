// SPDX-License-Identifier: MIT
//! The forward transforms and the quantiser: a 4x4 block's coefficients
//! (the core transform, ../recon.zig's `forward4`), Intra_16x16's sixteen
//! DCs through a 4x4 Hadamard transform, 4:2:0 chroma's four DCs through
//! the 2x2 one (../recon.zig's `hadamard2`), each quantised to the levels
//! the stream carries, in scan order.
//!
//! A level is the coefficient times the quantiser's scale for its place
//! (LevelScale2, ../recon.zig's `level2`), shifted down by 15 + QP / 6 -
//! a DC transform's by one more - with a dead zone: a coefficient is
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

const recon = @import("../recon.zig");
const zigzag4 = @import("../params.zig").zigzag4;
const most_level = @import("cavlc.zig").most_level;

/// A quantiser: QP's scales and shift, and the dead zone's offset.
pub const Quant = struct {
    /// LevelScale2 of QP % 6 by the kind of place (`recon.kindOf`).
    scale: *const [3]i32,
    shift: u6,
    /// What is added before the shift: a third of a step.
    offset: u64,

    /// The quantiser of an intra block at `qp` (0 to 51).
    pub fn intra(qp: i32) Quant {
        const shift: u6 = @intCast(15 + @divTrunc(qp, 6));
        return .{
            .scale = &recon.level2[@intCast(@mod(qp, 6))],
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
            .shift = shift,
            .offset = (@as(u64, 1) << shift) / 6,
        };
    }
};

/// What `score` gives a block whose levels are worth keeping whatever
/// the others are: one with a level larger than 1.
pub const keep_score: u32 = 9;

/// A level of 1's worth by the run of zeros before it in scan order: the
/// longer the run, the more bits it takes for what it brings back.
const run_score = [16]u8{ 3, 2, 2, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

/// What a block's levels (scan order) are worth keeping: `keep_score`
/// once a level is larger than 1, otherwise the worth of each level of 1
/// by the zeros before it, at most `keep_score`.
pub fn score(levels: []const i32) u32 {
    var total: u32 = 0;
    var run: usize = 0;
    for (levels) |value| {
        if (value == 0) {
            run += 1;
            continue;
        }
        if (@abs(value) > 1) return keep_score;
        total += run_score[run];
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
    const magnitude: u64 = (@as(u64, @abs(coef)) * @as(u64, @intCast(scale)) + offset) >> shift;
    const kept: i32 = @intCast(@min(magnitude, most_level));
    return if (coef < 0) -kept else kept;
}

/// A 4x4 block's coefficients (raster) as levels in scan order, from scan
/// place `first` on - 0 for a whole block, 1 for the AC of a block whose
/// DC goes on its own - into `levels[0 ..]`; how many are not 0.
pub fn block4(quantiser: *const Quant, coefs: *const [16]i32, first: usize, levels: []i32) u32 {
    var count: u32 = 0;
    for (first..16, 0..) |at, slot| {
        const place = zigzag4[at];
        const value = level(coefs[place], quantiser.scale[recon.kindOf(place)], quantiser.offset, quantiser.shift);
        levels[slot] = value;
        count += @intFromBool(value != 0);
    }
    return count;
}

/// Intra_16x16's sixteen DCs (raster by block) through the 4x4 Hadamard
/// transform, halved, and quantised into `levels` in scan order; how
/// many are not 0.
pub fn lumaDc(quantiser: *const Quant, dcs: *const [16]i32, levels: *[16]i32) u32 {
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
const transform = @import("../transform.zig");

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
