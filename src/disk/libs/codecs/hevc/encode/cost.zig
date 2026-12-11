// SPDX-License-Identifier: MIT
//! What the encoder's decisions weigh: the distortion of a block against
//! the source - its sum of absolute differences (SAD), of its Hadamard
//! transform's (SATD), of squared differences (SSE) - and the Lagrange
//! multipliers that turn bits into distortion.
//!
//! A decision between codings that were carried out whole - coded,
//! reconstructed, their bits counted by the CABAC estimate - weighs
//! J = SSE + lambda * bits, `lambda` growing with the quantiser's step
//! squared: 0.57 * 2^((QP - 12) / 3), a P picture's a little more, for
//! the bits saved there are spent again in the pictures predicted from
//! it less often. A rough decision - an intra mode or a motion vector
//! looked at before any of it is coded - weighs SATD + sqrt(lambda) *
//! bits, the SATD standing in for the coded residual's bits and
//! distortion both, as it does in the h264 encoder.
//!
//! The SATD of a block is the sum over its 8x8 parts (4x4 parts for a
//! block 4 wide or high) of the absolute values of their 2-D Hadamard
//! transforms, scaled to stay comparable with the SAD: halved for a 4x4,
//! divided by four for an 8x8.

/// The multiplier of bits in a full decision: SSE per bit.
pub fn lambda(qp: i32, inter: bool) f64 {
    const base = 0.57 * @exp2(@as(f64, @floatFromInt(qp - 12)) / 3.0);
    return if (inter) base * 1.15 else base;
}

/// The multiplier of bits in a rough decision, in 1/256 of SATD per bit.
pub fn lambdaRough(qp: i32, inter: bool) u32 {
    return @intFromFloat(@round(@sqrt(lambda(qp, inter)) * 256.0));
}

/// The SAD of a `w` x `h` block of `a` against one of `b`.
pub fn sad(a: [*]const u8, a_stride: usize, b: [*]const u8, b_stride: usize, w: u32, h: u32) u32 {
    var sum: u32 = 0;
    for (0..h) |y| {
        const row_a = a + y * a_stride;
        const row_b = b + y * b_stride;
        for (0..w) |x| sum += @abs(@as(i32, row_a[x]) - row_b[x]);
    }
    return sum;
}

/// The SSE of a `w` x `h` block of `a` against one of `b`.
pub fn sse(a: [*]const u8, a_stride: usize, b: [*]const u8, b_stride: usize, w: u32, h: u32) u64 {
    var sum: u64 = 0;
    for (0..h) |y| {
        const row_a = a + y * a_stride;
        const row_b = b + y * b_stride;
        var row: u32 = 0;
        for (0..w) |x| {
            const difference = @as(i32, row_a[x]) - row_b[x];
            row += @intCast(difference * difference);
        }
        sum += row;
    }
    return sum;
}

/// The Hadamard SATD of a 4x4 block of differences, halved.
fn satd4(a: [*]const u8, a_stride: usize, b: [*]const u8, b_stride: usize) u32 {
    var rows: [4][4]i32 = undefined;
    for (0..4) |y| {
        const row_a = a + y * a_stride;
        const row_b = b + y * b_stride;
        const d0 = @as(i32, row_a[0]) - row_b[0];
        const d1 = @as(i32, row_a[1]) - row_b[1];
        const d2 = @as(i32, row_a[2]) - row_b[2];
        const d3 = @as(i32, row_a[3]) - row_b[3];
        const s01 = d0 + d1;
        const d01 = d0 - d1;
        const s23 = d2 + d3;
        const d23 = d2 - d3;
        rows[y] = .{ s01 + s23, s01 - s23, d01 + d23, d01 - d23 };
    }
    var sum: u32 = 0;
    for (0..4) |x| {
        const s01 = rows[0][x] + rows[1][x];
        const d01 = rows[0][x] - rows[1][x];
        const s23 = rows[2][x] + rows[3][x];
        const d23 = rows[2][x] - rows[3][x];
        sum += @abs(s01 + s23) + @abs(s01 - s23) + @abs(d01 + d23) + @abs(d01 - d23);
    }
    return (sum + 1) >> 1;
}

/// The Hadamard SATD of an 8x8 block of differences, over four.
fn satd8(a: [*]const u8, a_stride: usize, b: [*]const u8, b_stride: usize) u32 {
    var rows: [8][8]i32 = undefined;
    for (0..8) |y| {
        const row_a = a + y * a_stride;
        const row_b = b + y * b_stride;
        var d: [8]i32 = undefined;
        for (0..8) |x| d[x] = @as(i32, row_a[x]) - row_b[x];
        hadamard8(&d);
        rows[y] = d;
    }
    var sum: u32 = 0;
    for (0..8) |x| {
        var column: [8]i32 = undefined;
        for (0..8) |y| column[y] = rows[y][x];
        hadamard8(&column);
        for (column) |value| sum += @abs(value);
    }
    return (sum + 2) >> 2;
}

inline fn hadamard8(values: *[8]i32) void {
    var step: usize = 1;
    while (step < 8) : (step <<= 1) {
        var base: usize = 0;
        while (base < 8) : (base += 2 * step) {
            for (base..base + step) |at| {
                const first = values[at];
                const second = values[at + step];
                values[at] = first + second;
                values[at + step] = first - second;
            }
        }
    }
}

/// The SATD of a `w` x `h` block, each a multiple of 4.
pub fn satd(a: [*]const u8, a_stride: usize, b: [*]const u8, b_stride: usize, w: u32, h: u32) u32 {
    var sum: u32 = 0;
    if (w % 8 == 0 and h % 8 == 0) {
        var y: usize = 0;
        while (y < h) : (y += 8) {
            var x: usize = 0;
            while (x < w) : (x += 8) sum += satd8(a + y * a_stride + x, a_stride, b + y * b_stride + x, b_stride);
        }
        return sum;
    }
    var y: usize = 0;
    while (y < h) : (y += 4) {
        var x: usize = 0;
        while (x < w) : (x += 4) sum += satd4(a + y * a_stride + x, a_stride, b + y * b_stride + x, b_stride);
    }
    return sum;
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

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "SATD: a flat difference is its DC alone; the 8x8 and the four 4x4s near each other on noise" {
    var a: [16 * 16]u8 = @splat(100);
    var b: [16 * 16]u8 = @splat(90);
    // A flat difference of 10 over 8x8: the DC is 640, over four 160;
    // over 4x4s 160 / 2 = 80 each, four of them 320.
    try testing.expectEqual(@as(u32, 160), satd(&a, 16, &b, 16, 8, 8));
    try testing.expectEqual(@as(u32, 320), satd(&a, 16, &b, 16, 4, 4) * 4);
    try testing.expectEqual(@as(u32, 640), sad(&a, 16, &b, 16, 8, 8));
    try testing.expectEqual(@as(u64, 6400), sse(&a, 16, &b, 16, 8, 8));
    var seed: u32 = 12345;
    for (&a) |*sample| {
        seed = seed *% 1103515245 +% 12345;
        sample.* = @truncate(seed >> 16);
    }
    const whole = satd(&a, 16, &b, 16, 8, 8);
    var parts: u32 = 0;
    for (0..2) |y| for (0..2) |x| {
        parts += satd(a[(y * 4) * 16 + x * 4 ..].ptr, 16, b[(y * 4) * 16 + x * 4 ..].ptr, 16, 4, 4);
    };
    try testing.expect(whole * 10 > parts * 6 and whole * 10 < parts * 14);
}

test "mvd bits: 0 one bit, 1 three, then EG1's lengths" {
    try testing.expectEqual(@as(u32, 1), mvdBits(0));
    try testing.expectEqual(@as(u32, 3), mvdBits(-1));
    // 2: g0, g1, EG1 of 0 (two bits), sign.
    try testing.expectEqual(@as(u32, 5), mvdBits(2));
    try testing.expectEqual(@as(u32, 5), mvdBits(3));
    try testing.expectEqual(@as(u32, 7), mvdBits(4));
}
