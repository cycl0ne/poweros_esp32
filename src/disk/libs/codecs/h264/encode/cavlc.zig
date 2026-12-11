// SPDX-License-Identifier: MIT
//! CAVLC written (9.2): a block's coefficients as coeff_token, the
//! trailing ones' signs, the levels, total_zeros and each run_before -
//! the counterpart of ../cavlc.zig, with the standard's tables in
//! ../tables.zig read the other way: by symbol to code.
//!
//! The levels are taken from the last coefficient in scan order back to
//! the first, as the syntax has them, and each level's prefix and suffix
//! follow the suffix length as the reader adapts it, so that the two
//! agree level by level.

const tables = @import("../tables.zig");
const Writer = @import("writer.zig").Writer;

/// The largest level magnitude written with a level_prefix of 15 or
/// less, whatever the suffix length: what every profile reads (Baseline,
/// Main and Extended allow no longer prefix).
pub const most_level: i32 = 2063;

/// coeff_token for TotalCoeff `total` and TrailingOnes `ones` with nC
/// `nc` (-1 for 4:2:0's chroma DC).
fn coeffToken(writer: *Writer, nc: i32, total: u32, ones: u32) void {
    const index = total * 4 + ones;
    if (nc == -1) return writer.put(tables.chroma_dc_coeff_token_bits[index], @intCast(tables.chroma_dc_coeff_token_len[index]));
    const table: usize = if (nc < 2) 0 else if (nc < 4) 1 else if (nc < 8) 2 else 3;
    writer.put(tables.coeff_token_bits[table][index], @intCast(tables.coeff_token_len[table][index]));
}

/// total_zeros for a block of `max_coeff` coefficients.
fn totalZeros(writer: *Writer, total: u32, zeros: u32, max_coeff: u32) void {
    if (max_coeff == 4) {
        return writer.put(tables.chroma_dc_total_zeros_bits[total - 1][zeros], @intCast(tables.chroma_dc_total_zeros_len[total - 1][zeros]));
    }
    writer.put(tables.total_zeros_bits[total - 1][zeros], @intCast(tables.total_zeros_len[total - 1][zeros]));
}

/// level_prefix and level_suffix of one level (9.2.2.1) with the suffix
/// length as it stands; `adjust` for the first level after fewer than
/// three trailing ones, which is never 1 and so is coded 1 less.
fn level(writer: *Writer, value: i32, suffix_length: u5, adjust: bool) void {
    const magnitude: u32 = @abs(value);
    var code: u32 = if (value > 0) 2 * magnitude - 2 else 2 * magnitude - 1;
    if (adjust) code -= 2;
    // Where the 12-bit escape of level_prefix 15 begins.
    const escape: u32 = if (suffix_length == 0) 30 else @as(u32, 15) << suffix_length;
    if (code < escape) {
        if (suffix_length == 0) {
            if (code < 14) return writer.put(1, @intCast(code + 1));
            writer.put(1, 15);
            return writer.put(code - 14, 4);
        }
        writer.put(1, @intCast((code >> suffix_length) + 1));
        return writer.put(code & ((@as(u32, 1) << suffix_length) - 1), suffix_length);
    }
    const rest = code - escape;
    if (rest < 4096) {
        writer.put(1, 16);
        return writer.put(rest, 12);
    }
    // level_prefix 16 and up: a suffix of level_prefix - 3 bits, whose
    // codes begin 4096 on, each prefix twice as far as the one before.
    var prefix: u6 = 16;
    while (rest + 4096 >= @as(u32, 1) << @intCast(prefix - 2)) prefix += 1;
    writer.put(0, prefix - 16);
    writer.put(1, 17);
    writer.put(rest + 4096 - (@as(u32, 1) << @intCast(prefix - 3)), prefix - 3);
}

/// residual_block_cavlc (7.3.5.3.2) written: the `levels` in scan order -
/// `max_coeff` of them, 16, 15 or 4 - with nC `nc`; TotalCoeff. A level
/// is at most `most_level` in magnitude unless the stream is for a
/// profile that reads longer level prefixes.
pub fn residualBlock(writer: *Writer, nc: i32, levels: []const i32, max_coeff: u32) u32 {
    // The coefficients from the last back to the first.
    var value: [16]i32 = undefined;
    var place: [16]u32 = undefined;
    var total: u32 = 0;
    var index: u32 = max_coeff;
    while (index > 0) {
        index -= 1;
        if (levels[index] == 0) continue;
        value[total] = levels[index];
        place[total] = index;
        total += 1;
    }
    var ones: u32 = 0;
    while (ones < total and ones < 3 and @abs(value[ones]) == 1) ones += 1;
    coeffToken(writer, nc, total, ones);
    if (total == 0) return 0;
    for (value[0..ones]) |one| writer.flag(one < 0);
    var suffix_length: u5 = if (total > 10 and ones < 3) 1 else 0;
    for (ones..total) |at| {
        const coefficient = value[at];
        level(writer, coefficient, suffix_length, at == ones and ones < 3);
        if (suffix_length == 0) suffix_length = 1;
        if (@abs(coefficient) > (@as(u32, 3) << (suffix_length - 1)) and suffix_length < 6) suffix_length += 1;
    }
    var zeros_left: u32 = place[0] + 1 - total;
    if (total < max_coeff) totalZeros(writer, total, zeros_left, max_coeff);
    for (0..total - 1) |at| {
        if (zeros_left == 0) break;
        const run = place[at] - place[at + 1] - 1;
        const table = @min(zeros_left, 7) - 1;
        writer.put(tables.run_bits[table][run], @intCast(tables.run_len[table][run]));
        zeros_left -= run;
    }
    return total;
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;
const Bits = @import("../bits.zig").Bits;
const reader = @import("../cavlc.zig");

fn roundTrip(nc: i32, levels: []const i32) !void {
    var buffer: [256]u8 = @splat(0);
    var writer = Writer.init(&buffer);
    const max: u32 = @intCast(levels.len);
    const written = residualBlock(&writer, nc, levels, max);
    const bits = writer.position();
    _ = writer.finish();
    try testing.expect(!writer.overflow);
    var bits_reader = Bits.init(&buffer);
    var back: [16]i32 = @splat(0);
    const read = try reader.residualBlock(&bits_reader, nc, back[0..levels.len], 0, max - 1, max);
    try testing.expectEqual(written, read);
    try testing.expectEqualSlices(i32, levels, back[0..levels.len]);
    try testing.expectEqual(bits, bits_reader.pos);
}

test "the first example of 9.2: 0 3 0 1 -1 -1 0 1, written as the reader's test reads it" {
    const levels = [16]i32{ 0, 3, 0, 1, -1, -1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0 };
    var buffer: [8]u8 = @splat(0);
    var writer = Writer.init(&buffer);
    try testing.expectEqual(@as(u32, 5), residualBlock(&writer, 0, &levels, 16));
    const stream = "0000100" ++ "011" ++ "1" ++ "0010" ++ "111" ++ "10" ++ "1" ++ "1" ++ "01";
    try testing.expectEqual(stream.len, writer.position());
    _ = writer.finish();
    for (stream, 0..) |c, i| {
        const bit = buffer[i >> 3] >> @intCast(7 - (i & 7)) & 1;
        try testing.expectEqual(@as(u8, if (c == '1') 1 else 0), bit);
    }
}

test "blocks written and read back by the decoder's reader: edge cases and many random ones" {
    const ncs = [_]i32{ 0, 1, 2, 3, 4, 7, 8, 16 };
    // Every coefficient there and each a trailing one; sixteen large ones;
    // levels at each escape; the last place alone; a single one first.
    var cases: [12][16]i32 = @splat(@splat(0));
    cases[0] = @splat(1);
    cases[1] = .{ -1, 1, -1, 1, -1, 1, -1, 1, -1, 1, -1, 1, -1, 1, -1, 1 };
    for (&cases[2], 0..) |*coefficient, i| coefficient.* = @as(i32, @intCast(i * 37 + 5)) * (if (i & 1 == 0) @as(i32, 1) else -1);
    cases[3][15] = 1;
    cases[4][0] = 1;
    cases[5][0] = most_level;
    cases[5][1] = -most_level;
    cases[6][0] = 15; // levelCode 28, prefix 14 with sl 0
    cases[6][1] = 16;
    cases[7][3] = 3000; // past 15 << sl + 4095 at sl 0: level_prefix 16
    cases[7][9] = -9000;
    cases[8] = .{ 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7, 1, 1, 1, 0 };
    cases[9] = .{ 30000, -30000, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1 };
    cases[10] = .{ 0, 0, 0, 0, 0, 0, 0, 1, -1, 0, 0, 0, 0, 0, 0, 0 };
    cases[11] = .{ 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1 };
    for (ncs) |nc| {
        for (&cases) |*c| {
            try roundTrip(nc, c);
            try roundTrip(nc, c[0..15]);
        }
        try roundTrip(nc, &[_]i32{0} ** 16);
    }
    for ([_][4]i32{ .{ 0, 0, 0, 0 }, .{ 1, -1, 1, -1 }, .{ 0, 0, 0, 5 }, .{ -40, 0, 2, 0 }, .{ most_level, 1, 0, -1 } }) |dc| try roundTrip(-1, &dc);

    var prng = std.Random.DefaultPrng.init(0x4832_3634);
    const random = prng.random();
    for (0..20_000) |round| {
        var levels: [16]i32 = @splat(0);
        const max: usize = switch (round % 3) {
            0 => 16,
            1 => 15,
            else => 4,
        };
        // Sparse to dense, small to the largest levels.
        const density = random.uintLessThan(u32, 17);
        const reach: i32 = switch (random.uintLessThan(u32, 6)) {
            0 => 1,
            1 => 2,
            2 => 8,
            3 => 64,
            4 => 600,
            else => most_level,
        };
        for (levels[0..max]) |*coefficient| {
            if (random.uintLessThan(u32, 16) < density) coefficient.* = random.intRangeAtMost(i32, -reach, reach);
        }
        const nc: i32 = if (max == 4) -1 else random.intRangeAtMost(i32, 0, 16);
        try roundTrip(nc, levels[0..max]);
    }
}
