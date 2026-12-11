// SPDX-License-Identifier: MIT
//! What coding costs: the bits a symbol takes at its CDF's odds, in
//! 256ths of a bit; which of videoencode.library's Hadamard-transformed
//! differences of a block and its prediction the search weighs
//! (`satdMetric`); and a sink that counts bits where the writer would
//! write them (`Bits`), so that the same code both writes a part of the
//! syntax and tells what it costs.

const ve = @import("sdk").videoencode;
const cdf = @import("../cdf.zig");

/// The bits of a probability of i / 4096, in 256ths: -log2(i / 4096).
const bit_table: [4097]u16 = blk: {
    @setEvalBranchQuota(100_000);
    var t: [4097]u16 = undefined;
    t[0] = 15 * 256;
    for (1..4097) |i| {
        const p: f64 = @as(f64, @floatFromInt(i)) / 4096.0;
        t[i] = @intFromFloat(@round(-@log2(p) * 256.0));
    }
    break :blk t;
};

/// The bits of a probability of `p` / 32768, in 256ths.
pub fn probBits(p: u32) u32 {
    return bit_table[@max(1, @min(4096, p >> 3))];
}

/// The bits symbol `s` takes by `c` (an array of the cumulative
/// probabilities and the counter), in 256ths.
pub inline fn symbolBits(c: anytype, s: u32) u32 {
    const N = @typeInfo(@TypeOf(c.*)).array.len - 1;
    const hi: u32 = if (s == N - 1) 32768 else c[s];
    const lo: u32 = if (s == 0) 0 else c[s - 1];
    return probBits(hi - lo);
}

/// A sink that counts what a writer would write: symbols at their CDFs'
/// odds - the CDFs left as they are - and bits at one each.
pub const Bits = struct {
    total: u32 = 0,

    pub inline fn symbol(b: *Bits, c: anytype, s: u32) void {
        b.total += symbolBits(c, s);
    }

    pub fn boolean(b: *Bits, bit: u32) void {
        _ = bit;
        b.total += 256;
    }

    pub fn literal(b: *Bits, n: u32, value: u32) void {
        _ = value;
        b.total += 256 * n;
    }
};

/// The differences of a `w` by `h` block and its prediction through the
/// Hadamard transform, 8x8 at a time (4x4 where the block is narrower or
/// lower than 8), scaled to the absolute differences' size for noise: an
/// 8x8's sum an eighth, a 4x4's a quarter, each rounded.
pub fn satdMetric(w: u32, h: u32) u32 {
    return (if (w >= 8 and h >= 8) ve.VEDIST_SATD8 else ve.VEDIST_SATD4) | ve.VEDISTF_HALVED;
}

/// A vector component's difference (not 0, in eighths) as read_mv_component
/// reads it: its sign, class and the bits within the class.
pub const MvParts = struct {
    sign: u32,
    class: u32,
    /// Class 0's bit, or the integer bits of a higher class.
    int: u32,
    fr: u32,
    hp: u32,
};

pub fn mvParts(diff: i32) MvParts {
    const mag: u32 = @abs(diff) - 1;
    if (mag < 16) return .{ .sign = @intFromBool(diff < 0), .class = 0, .int = mag >> 3, .fr = (mag >> 1) & 3, .hp = mag & 1 };
    const class: u32 = 31 - @clz(mag) - 3;
    const offset = mag - (@as(u32, 2) << @intCast(class + 2));
    return .{ .sign = @intFromBool(diff < 0), .class = class, .int = offset >> 3, .fr = (offset >> 1) & 3, .hp = offset & 1 };
}

/// A vector's difference coded into `sink` by the CDFs of context 0, as
/// read_mv reads it: the joint, then the row's and the column's parts.
pub fn codeMv(sink: anytype, m: *cdf.MvCdfs, row: i32, col: i32, high_precision: bool) void {
    const joint: u32 = @as(u32, @intFromBool(row != 0)) * 2 + @intFromBool(col != 0);
    sink.symbol(&m.joint, joint);
    if (row != 0) codeMvComponent(sink, m, 0, row, high_precision);
    if (col != 0) codeMvComponent(sink, m, 1, col, high_precision);
}

fn codeMvComponent(sink: anytype, m: *cdf.MvCdfs, comp: usize, diff: i32, high_precision: bool) void {
    const parts = mvParts(diff);
    sink.symbol(&m.sign[comp], parts.sign);
    sink.symbol(&m.class[comp], parts.class);
    if (parts.class == 0) {
        sink.symbol(&m.class0_bit[comp], parts.int);
        sink.symbol(&m.class0_fr[comp][parts.int], parts.fr);
        if (high_precision) sink.symbol(&m.class0_hp[comp], parts.hp);
    } else {
        for (0..parts.class) |i| sink.symbol(&m.bit[comp][i], (parts.int >> @intCast(i)) & 1);
        sink.symbol(&m.fr[comp], parts.fr);
        if (high_precision) sink.symbol(&m.hp[comp], parts.hp);
    }
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;
const videoencode = @import("videoencode");

test "a symbol's bits follow its odds; Hadamard differences are absolute ones' size for flat noise" {
    const even = [3]u16{ 16384, 32768, 0 };
    try testing.expectEqual(@as(u32, 256), symbolBits(&even, 0));
    try testing.expectEqual(@as(u32, 256), symbolBits(&even, 1));
    const skewed = [3]u16{ 32768 - 4096, 32768, 0 };
    try testing.expectEqual(@as(u32, 3 * 256), symbolBits(&skewed, 1));
    var a: [64]u8 = undefined;
    var b: [64]u8 = undefined;
    var state: u32 = 7;
    for (&a, &b) |*x, *y| {
        state = state *% 1103515245 +% 12345;
        x.* = @intCast(100 + (state >> 16) % 50);
        y.* = 120;
    }
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const veb = videoencode.makeOnHost(&library);
    const absolute = veb.BlockDistortion(ve.VEDIST_SAD, &a, 8, &b, 8, 8, 8);
    const hadamard = veb.BlockDistortion(satdMetric(8, 8), &a, 8, &b, 8, 8, 8);
    try testing.expect(hadamard * 2 > absolute and hadamard < absolute * 2);
    const quarters = veb.BlockDistortion(satdMetric(4, 8), &a, 8, &b, 8, 4, 8) + veb.BlockDistortion(satdMetric(4, 8), a[4..].ptr, 8, b[4..].ptr, 8, 4, 8);
    try testing.expect(quarters * 2 > absolute and quarters < absolute * 2);
    // A whole vector's parts give the magnitude back.
    for ([_]i32{ 1, -2, 7, 16, 17, -100, 1023, 2048, -16383 }) |diff| {
        const parts = mvParts(diff);
        const mag: u32 = if (parts.class == 0)
            ((parts.int << 3) | (parts.fr << 1) | parts.hp) + 1
        else
            (@as(u32, 2) << @intCast(parts.class + 2)) + ((parts.int << 3) | (parts.fr << 1) | parts.hp) + 1;
        try testing.expectEqual(@abs(diff), mag);
    }
}
