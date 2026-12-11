// SPDX-License-Identifier: MIT
//! Host tests of CabacBinCosts through the jump table: both models' tables
//! held against the same made at compile time, entry by entry, in the
//! units the encoders weigh in and in others; and the shape any such
//! table has - a bit at the even state, the most probable symbol cheaper
//! as the state rises and the least dearer.

const std = @import("std");
const sdk = @import("sdk");
const ve = sdk.videoencode;
const Rig = @import("rig.zig").Rig;
const _cabac = @import("../cabac/_cabac.zig");

const testing = std.testing;

/// The range model's table in `unit`, made at compile time.
fn rangeTable(comptime unit: f64) [128]u32 {
    @setEvalBranchQuota(20_000);
    var table: [128]u32 = undefined;
    for (0..64) |state| {
        var least: f64 = 0;
        for (0..4) |quarter| {
            const lps: f64 = @floatFromInt(_cabac.range_lps[state][quarter]);
            least += lps / (288.0 + 64.0 * @as(f64, @floatFromInt(quarter)));
        }
        least /= 4;
        table[2 * state] = @intFromFloat(@round(-@log2(1.0 - least) * unit));
        table[2 * state + 1] = @intFromFloat(@round(-@log2(least) * unit));
    }
    return table;
}

/// The ideal model's table in `unit`, made at compile time, by
/// [byte][bin] as an encoder held it.
fn idealTable(comptime unit: f64) [128][2]u32 {
    @setEvalBranchQuota(100_000);
    var table: [128][2]u32 = undefined;
    const alpha: f64 = @exp2(@log2(0.01875 / 0.5) / 63.0);
    for (0..128) |byte| {
        const state = byte >> 1;
        const mps = byte & 1;
        var p_lps: f64 = 0.5;
        for (0..state) |_| p_lps *= alpha;
        table[byte][mps] = @intFromFloat(@round(-@log2(1.0 - p_lps) * unit));
        table[byte][mps ^ 1] = @intFromFloat(@round(-@log2(p_lps) * unit));
    }
    return table;
}

test "each model's table is the one made at compile time, entry by entry" {
    var rig: Rig = .{};
    try rig.init();
    var costs: [128]u32 = undefined;
    inline for (.{ 256.0, 1 << 15, 1000.0 }) |unit| {
        rig.veb.CabacBinCosts(ve.VECABAC_RANGE, unit, &costs);
        try testing.expectEqualSlices(u32, &comptime rangeTable(unit), &costs);
        rig.veb.CabacBinCosts(ve.VECABAC_IDEAL, unit, &costs);
        const ideal = comptime idealTable(unit);
        for (0..128) |byte| {
            for (0..2) |bin| try testing.expectEqual(ideal[byte][bin], costs[byte ^ bin]);
        }
    }
    // A model not known leaves the table alone.
    @memset(&costs, 3);
    rig.veb.CabacBinCosts(9, 256, &costs);
    for (costs) |cost| try testing.expectEqual(@as(u32, 3), cost);
    try rig.deinit();
}

test "every cost in the units the encoders weigh in is far from a halfway point: any machine's log2 rounds it alike" {
    const alpha: f64 = @exp2(@log2(0.01875 / 0.5) / 63.0);
    for ([_]f64{ 256.0, 1 << 15 }) |unit| {
        var p_lps: f64 = 0.5;
        for (0..64) |state| {
            var least: f64 = 0;
            for (0..4) |quarter| {
                const lps: f64 = @floatFromInt(_cabac.range_lps[state][quarter]);
                least += lps / (288.0 + 64.0 * @as(f64, @floatFromInt(quarter)));
            }
            least /= 4;
            for ([_]f64{ -@log2(1.0 - least), -@log2(least), -@log2(1.0 - p_lps), -@log2(p_lps) }) |bits| {
                const value = bits * unit;
                try testing.expect(@abs(value - @floor(value) - 0.5) > 1e-6);
            }
            p_lps *= alpha;
        }
    }
}

test "a bin is a bit at the even state; the likelier symbol grows cheaper with the state" {
    var rig: Rig = .{};
    try rig.init();
    var costs: [128]u32 = undefined;
    for ([_]u32{ ve.VECABAC_RANGE, ve.VECABAC_IDEAL }) |model| {
        rig.veb.CabacBinCosts(model, 256, &costs);
        try testing.expect(costs[0] > 200 and costs[0] < 300);
        try testing.expect(costs[1] > 200 and costs[1] < 300);
        for (1..63) |state| {
            try testing.expect(costs[2 * state] <= costs[2 * state - 2]);
            try testing.expect(costs[2 * state + 1] >= costs[2 * state - 1]);
        }
        try testing.expect(costs[62 << 1] < 10);
        try testing.expect(costs[(62 << 1) | 1] > 5 * 256);
    }
    try rig.deinit();
}
