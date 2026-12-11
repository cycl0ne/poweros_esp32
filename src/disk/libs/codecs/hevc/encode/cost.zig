// SPDX-License-Identifier: MIT
//! What the encoder's decisions weigh: the distortion of a block against
//! the source - its SATD, its SSE, videoencode.library's - and the
//! Lagrange multipliers that turn bits into distortion, and the bits of
//! a motion vector's difference.
//!
//! A decision between codings that were carried out whole - coded,
//! reconstructed, their bits counted by the CABAC estimate - weighs
//! J = SSE + lambda * bits, `lambda` growing with the quantiser's step
//! squared: 0.57 * 2^((QP - 12) / 3) (QpLambda), a P picture's a little
//! more, for the bits saved there are spent again in the pictures
//! predicted from it less often. A rough decision - an intra mode or a
//! motion vector looked at before any of it is coded - weighs SATD +
//! sqrt(lambda) * bits, the SATD standing in for the coded residual's
//! bits and distortion both, as it does in the h264 encoder.
//!
//! The SATD of a block is the sum over its 8x8 parts (4x4 parts for a
//! block 4 wide or high) of the absolute values of their 2-D Hadamard
//! transforms, scaled to stay comparable with the SAD: halved for a 4x4,
//! divided by four for an 8x8 (`VEDIST_SATD`).

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;

/// The multipliers by QP: of bits in a full decision, SSE per bit, and
/// in a rough one, in 1/256 of SATD per bit; an I picture's at 0, a P
/// picture's at 1.
pub const Lambdas = struct {
    full: [2][52]f64,
    rough: [2][52]u32,
};

/// The multipliers of every QP, made once.
pub fn lambdas(veb: *VideoEncodeBase) Lambdas {
    var made: Lambdas = undefined;
    for (0..52) |qp| {
        const base = veb.QpLambda(@floatFromInt(qp), 0.57);
        for (0..2) |inter| {
            const full = if (inter != 0) base * 1.15 else base;
            made.full[inter][qp] = full;
            made.rough[inter][qp] = @intFromFloat(@round(@sqrt(full) * 256.0));
        }
    }
    return made;
}

/// About the bits of an mvd component of `value` quarter samples
/// (abs_mvd_greater0_flag, abs_mvd_greater1_flag, abs_mvd_minus2 as
/// EG1, mvd_sign_flag), whole bits.
pub fn mvdBits(value: i32) u32 {
    const magnitude: u32 = @abs(value);
    if (magnitude == 0) return 1;
    if (magnitude == 1) return 3;
    // EG1 of magnitude - 2: 2 * (the order reached) + 2 bits.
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

/// `mvdBits` of the magnitudes below the table's size.
const mvd_bits: [64]u32 = blk: {
    var table: [64]u32 = undefined;
    for (&table, 0..) |*bits, magnitude| bits.* = mvdBits(magnitude);
    break :blk table;
};

/// What a vector costs the motion search: `lambda` (1/256 of SATD per
/// bit) times the bits of its difference from the nearer of
/// `predictors` - `mvdBits` of each component, from a table and past it
/// the three bits of the flags and the sign and EG1 of the magnitude
/// less 2.
pub fn vectorRates(predictors: [2][2]i32, lambda: u32) ve.VeVectorRates {
    return .{
        .tables = .{ &mvd_bits, &mvd_bits },
        .table_size = mvd_bits.len,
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
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;
const videoencode = @import("videoencode");

test "mvd bits: 0 one bit, 1 three, then EG1's lengths" {
    try testing.expectEqual(@as(u32, 1), mvdBits(0));
    try testing.expectEqual(@as(u32, 3), mvdBits(-1));
    // 2: g0, g1, EG1 of 0 (two bits), sign.
    try testing.expectEqual(@as(u32, 5), mvdBits(2));
    try testing.expectEqual(@as(u32, 5), mvdBits(3));
    try testing.expectEqual(@as(u32, 7), mvdBits(4));
}

test "lambda: 0.57 * 2^((QP - 12) / 3), a P picture's 1.15 times; the rough one its root in 1/256" {
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const made = lambdas(videoencode.makeOnHost(&library));
    for (0..52) |qp| {
        const base = 0.57 * @exp2(@as(f64, @floatFromInt(@as(i32, @intCast(qp)) - 12)) / 3.0);
        try testing.expectEqual(base, made.full[0][qp]);
        try testing.expectEqual(base * 1.15, made.full[1][qp]);
        try testing.expectEqual(@as(u32, @intFromFloat(@round(@sqrt(base * 1.15) * 256.0))), made.rough[1][qp]);
    }
    try testing.expectEqual(@as(u32, 193), made.rough[0][12]);
}

test "every rough lambda is far from a halfway point: any machine's exp2 rounds it alike" {
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const made = lambdas(videoencode.makeOnHost(&library));
    for (0..2) |inter| {
        for (0..52) |qp| {
            const value = @sqrt(made.full[inter][qp]) * 256.0;
            try testing.expect(@abs(value - @floor(value) - 0.5) > 1e-6);
        }
    }
}
