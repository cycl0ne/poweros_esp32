// SPDX-License-Identifier: MIT
//! What a choice costs: the distortion of a prediction as the SATD of its
//! residual - the sum of the magnitudes of its 4x4 Hadamard transform,
//! which is closer to the bits the residual will take than the plain sum
//! of differences - plus the bits the choice itself takes, weighed by
//! lambda. An 8x8 block's distortion may be its SA8D instead, the same
//! of its 8x8 Hadamard transform. The distortions are
//! videoencode.library's (`VEDIST_SATD4`, `VEDIST_SATD8`).
//!
//! Costs are in sixteenths: a SATD counts 16 for each unit, a bit
//! `lambda` (`lambdas`). Lambda is the usual one for costs measured as
//! sums of differences, the square root of the mode decision's 0.85 *
//! 2^((QP - 12) / 3) (QpLambda): a bit is worth more of the picture's
//! detail the coarser it is quantised.

const VideoEncodeBase = @import("sdk").interface.videoencode.VideoEncodeBase;

/// Lambda by QP, in sixteenths, at least 1.
pub fn lambdas(veb: *VideoEncodeBase) [52]u32 {
    var table: [52]u32 = undefined;
    for (&table, 0..) |*entry, qp| {
        const value = @sqrt(veb.QpLambda(@floatFromInt(qp), 0.85));
        entry.* = @max(1, @as(u32, @intFromFloat(@round(value * 16.0))));
    }
    return table;
}

/// The bits of ue(v).
pub fn ueBits(value: u32) u32 {
    const code: u64 = @as(u64, value) + 1;
    return 2 * (63 - @as(u32, @clz(code))) + 1;
}

/// The bits of se(v).
pub fn seBits(value: i32) u32 {
    const magnitude: u32 = @abs(value);
    return ueBits(if (value > 0) 2 * magnitude - 1 else 2 * magnitude);
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;
const videoencode = @import("videoencode");

test "ue's and se's bits; lambda grows with QP, the table it was at compile time" {
    try testing.expectEqual(@as(u32, 1), ueBits(0));
    try testing.expectEqual(@as(u32, 3), ueBits(1));
    try testing.expectEqual(@as(u32, 3), ueBits(2));
    try testing.expectEqual(@as(u32, 5), ueBits(3));
    try testing.expectEqual(@as(u32, 1), seBits(0));
    try testing.expectEqual(@as(u32, 3), seBits(1));
    try testing.expectEqual(@as(u32, 3), seBits(-1));
    try testing.expectEqual(@as(u32, 5), seBits(-2));
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const lambda = lambdas(videoencode.makeOnHost(&library));
    try testing.expect(lambda[34] > lambda[22]);
    try testing.expectEqual(@as(u32, 15), lambda[12]);
    const compiled: [52]u32 = comptime blk: {
        var table: [52]u32 = undefined;
        for (&table, 0..) |*entry, qp| {
            const value: f64 = @sqrt(0.85 * @exp2((@as(f64, @floatFromInt(qp)) - 12.0) / 3.0));
            entry.* = @max(1, @as(u32, @intFromFloat(@round(value * 16.0))));
        }
        break :blk table;
    };
    try testing.expectEqualSlices(u32, &compiled, &lambda);
}

test "every lambda in sixteenths is far from a halfway point: any machine's exp2 rounds it alike" {
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const veb = videoencode.makeOnHost(&library);
    for (0..52) |qp| {
        const value = @sqrt(veb.QpLambda(@floatFromInt(qp), 0.85)) * 16.0;
        try testing.expect(@abs(value - @floor(value) - 0.5) > 1e-6);
    }
}
