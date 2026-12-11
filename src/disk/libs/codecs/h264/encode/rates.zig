// SPDX-License-Identifier: MIT
//! What the syntax of a choice costs, for the choices: the bits of an
//! mb_type, a prediction mode, a sub-macroblock's type, a vector's
//! difference, a skip - in sixteenths of a bit, which cost.zig's lambda
//! is in too.
//!
//! Under CAVLC they are the lengths of the codes. Under CABAC they are
//! what the bins cost (videoencode.library's CabacBinCosts) with the
//! contexts as the
//! last slice of the kind ended them - or as a slice starts, before there
//! was one: a picture's choices are weighed with one set of costs, made
//! before it is coded, which does not hang on the order the macroblocks
//! are coded in. Where a context's index hangs on the neighbours, the
//! costs take the middle one.
//!
//! A skip costs nothing here, under CABAC as under CAVLC: its flag's
//! context adapts within the slice to how often macroblocks are skipped,
//! and weighed with the last slice's it would hold a picture to that
//! slice's share of skips.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const cabac = @import("cabac.zig");
const cost = @import("cost.zig");

/// A bit, in the units of the costs.
pub const bit = 16;

/// The vector differences whose bits are kept in a table; larger ones are
/// worked out.
const mvd_table = 64;

pub const Rates = struct {
    /// Intra_16x16's mb_type by prediction mode, without coded levels; in
    /// a P slice with the bins that say intra.
    i16_type: [4]u32,
    /// I_NxN's mb_type, and a guess at its coded_block_pattern.
    nxn_type: u32,
    /// An Intra_4x4 or Intra_8x8 mode: the predicted one, another.
    mode_predicted: u32,
    mode_other: u32,
    /// intra_chroma_pred_mode by mode.
    chroma_mode: [4]u32,
    /// A P macroblock's mb_type by its shape - P_8x8's with four 8x8
    /// sub_mb_types.
    p_type: [4]u32,
    /// The bits of a component's vector difference (x, y) by magnitude,
    /// its sign included; beyond the table the prefix's whole and the
    /// suffix's bypass bins.
    mvd: [2][mvd_table]u32,
    mvd_prefix: [2]u32,
    cabac: bool,

    /// The costs of CAVLC's codes in a slice of `kind`.
    pub fn cavlc(intra_slice: bool) Rates {
        const first: u32 = if (intra_slice) 0 else 5;
        var rates: Rates = undefined;
        rates.cabac = false;
        for (0..4) |mode| rates.i16_type[mode] = cost.ueBits(first + 1 + @as(u32, @intCast(mode))) * bit;
        rates.nxn_type = (cost.ueBits(first) + 3) * bit;
        rates.mode_predicted = 1 * bit;
        rates.mode_other = 4 * bit;
        for (0..4) |mode| rates.chroma_mode[mode] = cost.ueBits(@intCast(mode)) * bit;
        rates.p_type = .{ cost.ueBits(0) * bit, cost.ueBits(1) * bit, cost.ueBits(2) * bit, (cost.ueBits(3) + 4 * cost.ueBits(0)) * bit };
        for (0..2) |comp| {
            for (0..mvd_table) |magnitude| rates.mvd[comp][magnitude] = cost.seBits(@intCast(magnitude)) * bit;
        }
        rates.mvd_prefix = .{ 0, 0 };
        return rates;
    }

    /// The costs of CABAC's bins in a slice of `kind` with the contexts
    /// `ctx`, a bin's by `costs` (cabac.zig's `Estimate`).
    pub fn ofContexts(ctx: *const [1024]u8, costs: *const [128]u32, intra_slice: bool) Rates {
        var rates: Rates = undefined;
        rates.cabac = true;
        const Bins = struct {
            ctx: *const [1024]u8,
            costs: *const [128]u32,
            total: u32 = 0,
            fn add(bins: *@This(), index: usize, value: u1) void {
                bins.total += bins.costs[bins.ctx[index] ^ value];
            }
            fn sixteenths(bins: *const @This()) u32 {
                return (bins.total + cabac.unit / bit / 2) / (cabac.unit / bit);
            }
        };
        for (0..4) |mode| {
            var bins: Bins = .{ .ctx = ctx, .costs = costs };
            const st: usize = if (intra_slice) 5 else 17;
            const is: usize = @intFromBool(intra_slice);
            if (intra_slice) {
                bins.add(3 + 1, 1);
            } else {
                bins.add(14, 1);
                bins.add(17, 1);
            }
            bins.add(st + 1, 0);
            bins.add(st + 2, 0);
            bins.add(st + 3 + is, @intCast(mode >> 1));
            bins.add(st + 3 + 2 * is, @intCast(mode & 1));
            rates.i16_type[mode] = bins.sixteenths();
        }
        {
            var bins: Bins = .{ .ctx = ctx, .costs = costs };
            if (intra_slice) {
                bins.add(3 + 1, 0);
            } else {
                bins.add(14, 1);
                bins.add(17, 0);
            }
            rates.nxn_type = bins.sixteenths() + 3 * bit;
        }
        {
            var predicted: Bins = .{ .ctx = ctx, .costs = costs };
            predicted.add(68, 1);
            rates.mode_predicted = predicted.sixteenths();
            var other: Bins = .{ .ctx = ctx, .costs = costs };
            other.add(68, 0);
            // Three bins of either value.
            for (0..3) |_| {
                other.add(69, 0);
                other.add(69, 1);
            }
            other.total -= (other.total - costs[ctx[68]]) / 2;
            rates.mode_other = other.sixteenths();
        }
        for (0..4) |mode| {
            var bins: Bins = .{ .ctx = ctx, .costs = costs };
            bins.add(64 + 1, @intFromBool(mode != 0));
            if (mode != 0) bins.add(67, @intFromBool(mode > 1));
            if (mode > 1) bins.add(67, @intFromBool(mode > 2));
            rates.chroma_mode[mode] = bins.sixteenths();
        }
        if (!intra_slice) {
            const shapes = [4][]const [2]u16{
                &.{ .{ 14, 0 }, .{ 15, 0 }, .{ 16, 0 } },
                &.{ .{ 14, 0 }, .{ 15, 1 }, .{ 17, 1 } },
                &.{ .{ 14, 0 }, .{ 15, 1 }, .{ 17, 0 } },
                &.{ .{ 14, 0 }, .{ 15, 0 }, .{ 16, 1 }, .{ 21, 1 }, .{ 21, 1 }, .{ 21, 1 }, .{ 21, 1 } },
            };
            for (shapes, 0..) |shape, index| {
                var bins: Bins = .{ .ctx = ctx, .costs = costs };
                for (shape) |pair| bins.add(pair[0], @intCast(pair[1]));
                rates.p_type[index] = bins.sixteenths();
            }
            for (0..2) |comp| {
                const base: usize = if (comp == 0) 40 else 47;
                // The prefix's bins by magnitude: the first in the middle
                // context, then 3 to 6.
                for (0..mvd_table) |magnitude| {
                    var bins: Bins = .{ .ctx = ctx, .costs = costs };
                    bins.add(base + 1, @intFromBool(magnitude != 0));
                    if (magnitude != 0) {
                        const prefix = @min(magnitude, 9);
                        var at: usize = base + 3;
                        for (1..prefix) |count| {
                            bins.add(at, 1);
                            if (count < 4) at += 1;
                        }
                        if (magnitude < 9) bins.add(at, 0);
                        bins.total += cabac.unit * (1 + if (magnitude >= 9) expGolombBits(@intCast(magnitude - 9), 3) else 0);
                    }
                    rates.mvd[comp][magnitude] = bins.sixteenths();
                }
                var whole: Bins = .{ .ctx = ctx, .costs = costs };
                whole.add(base + 1, 1);
                var at: usize = base + 3;
                for (1..9) |count| {
                    whole.add(at, 1);
                    if (count < 4) at += 1;
                }
                whole.total += cabac.unit;
                rates.mvd_prefix[comp] = whole.sixteenths();
            }
        } else {
            rates.p_type = @splat(0);
            rates.mvd = @splat(@splat(0));
            rates.mvd_prefix = .{ 0, 0 };
        }
        return rates;
    }

    /// What a vector costs as the motion search weighs it: lambda times
    /// the bits of its difference from `predicted`, in sixteenths - the
    /// table's, and past it CAVLC's se(v), whose length is that of
    /// ue(2 * |d| - 1) either sign, or CABAC's whole prefix and its
    /// suffix's Exp-Golomb code of order 3.
    pub fn vectorRates(rates: *const Rates, predicted: [2]i32, lambda: u32) ve.VeVectorRates {
        return .{
            .tables = .{ &rates.mvd[0], &rates.mvd[1] },
            .table_size = mvd_table,
            .escape_base = if (rates.cabac) rates.mvd_prefix else .{ 0, 0 },
            .escape_scale = if (rates.cabac) 1 else 2,
            .escape_offset = if (rates.cabac) 9 else 1,
            .escape_order = if (rates.cabac) 3 else 0,
            .escape_unit = bit,
            .predictors = .{ predicted, .{ 0, 0 } },
            .predictor_count = 1,
            .lambda = lambda,
            .shift = 4,
        };
    }

    /// The bits of a vector difference `delta`, both components.
    pub inline fn mvdBits(rates: *const Rates, delta: [2]i32) u32 {
        return rates.component(0, delta[0]) + rates.component(1, delta[1]);
    }

    inline fn component(rates: *const Rates, comp: usize, value: i32) u32 {
        const magnitude: u32 = @abs(value);
        if (magnitude < mvd_table) return rates.mvd[comp][magnitude];
        if (!rates.cabac) return cost.seBits(value) * bit;
        return rates.mvd_prefix[comp] + expGolombBits(magnitude - 9, 3) * bit;
    }
};

/// The bins of an Exp-Golomb code of order `order` of `value`.
fn expGolombBits(value: u32, order: u5) u32 {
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

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;
const videoencode = @import("videoencode");

test "CAVLC's rates are its codes' lengths; CABAC's grow with a vector's difference and beyond the table go on growing" {
    const cavlc_rates = Rates.cavlc(false);
    try testing.expectEqual(@as(u32, 9 * bit), cavlc_rates.p_type[3]);
    try testing.expectEqual(@as(u32, (3 + 3) * bit), cavlc_rates.mvdBits(.{ 1, -1 }));
    try testing.expectEqual(cost.seBits(200) * bit, cavlc_rates.mvdBits(.{ 200, 0 }) - cavlc_rates.mvdBits(.{ 0, 0 }) + bit);
    var ctx: [1024]u8 = undefined;
    cabac.initContexts(&ctx, false, 0, 26);
    var library: [videoencode.host_size]u8 align(8) = undefined;
    var costs: [128]u32 = undefined;
    videoencode.makeOnHost(&library).CabacBinCosts(ve.VECABAC_RANGE, cabac.unit, &costs);
    const cabac_rates = Rates.ofContexts(&ctx, &costs, false);
    var last: u32 = 0;
    for (0..200) |magnitude| {
        const bits = cabac_rates.mvdBits(.{ @intCast(magnitude), 0 });
        try testing.expect(bits >= last);
        last = bits;
    }
    try testing.expect(cabac_rates.mvdBits(.{ 4000, 0 }) > cabac_rates.mvdBits(.{ 400, 0 }));
    try testing.expectEqual(@as(u32, 4), expGolombBits(0, 3));
    try testing.expectEqual(@as(u32, 6), expGolombBits(8, 3));
}
