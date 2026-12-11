// SPDX-License-Identifier: MIT
//! The forward transforms and the quantiser: a transform block's residual
//! into the levels the decoder reads back, and the coefficients it
//! dequantises them to.
//!
//! **The transforms** are the inverses of the decoder's own (../itx.zig).
//! Each 1D inverse - the DCT of 4 to 64, the ADST of 4 to 16, the identity
//! of 4 to 32 - is linear and, but for its rounding, sqrt(n / 2) times an
//! orthonormal one: G, whose column k is the output for an input of 1 at
//! k. The bases are measured once (`Bases.make`) by running the decoder's
//! transform on each unit input. The decoder makes the residual of
//! coefficients DQ as R = s * G_h * DQ * G_w^T, with s the row pass's
//! scaling of a rectangle (2896 / 4096 for 2:1) over 2^(row_shift + 4);
//! so the forward transform is DQ = 4 / (s * w * h) * G_h^T * R * G_w, of
//! which the first 32 rows and columns are kept - a 64-point
//! transform's other coefficients are 0. A flipped ADST is the ADST of
//! the residual flipped, as the decoder flips what it adds.
//!
//! **The quantiser** divides by the step the decoder multiplies by: a
//! level L dequantises to (L * q & 0xFFFFFF) >> denom_shift, so L is
//! |DQ| * 2^denom_shift / q, rounded down after `rounding` (of a step) is
//! added - a dead zone. Each coefficient ends up near 8 times the
//! orthonormal transform's over q, whatever the size.
//!
//! The transform and the quantiser run for every block the encoder
//! weighs, without a safe build's checks (common.checked): a block's
//! size is one of the tables' sizes, w and h 4 to 64, its residual w x h,
//! the rows kept h of at most 32 in `rows`' 64 x 32, a basis n x n of
//! the size's own; a scan has the stored coefficients' places, at most
//! 32 x 32, each below their count; and a level is at most `mostLevel`,
//! so that it fits its integers.

const common = @import("../common.zig");
const checked = common.checked;
const tables = @import("../tables.zig");
const itx = @import("../itx.zig");
const parse = @import("../parse.zig");

/// The measured bases: for each transform and size, n * n values, the
/// sample at j of the input at k at [j * n + k].
pub const Bases = struct {
    values: [base_len]f32,

    const dct_at = [5]usize{ 0, 16, 16 + 64, 16 + 64 + 256, 16 + 64 + 256 + 1024 };
    const adst_at = 16 + 64 + 256 + 1024 + 4096;
    const identity_at = adst_at + 16 + 64 + 256;
    const base_len = identity_at + 16 + 64 + 256 + 1024;

    /// The bases measured from the decoder's transforms.
    pub fn make(b: *Bases) void {
        for (0..5) |i| b.measure(.dct, @intCast(i + 2));
        for (0..3) |i| b.measure(.adst, @intCast(i + 2));
        for (0..4) |i| b.measure(.identity, @intCast(i + 2));
    }

    fn offset(kind: itx.Kind, log2n: u5) usize {
        const sizes = [4]usize{ 0, 16, 16 + 64, 16 + 64 + 256 };
        return switch (kind) {
            .dct => dct_at[log2n - 2],
            .adst => adst_at + sizes[log2n - 2],
            .identity => identity_at + sizes[log2n - 2],
        };
    }

    pub fn of(b: *const Bases, kind: itx.Kind, log2n: u5) []const f32 {
        const n = @as(usize, 1) << log2n;
        return b.values[offset(kind, log2n)..][0 .. n * n];
    }

    fn measure(b: *Bases, kind: itx.Kind, log2n: u5) void {
        const n = @as(usize, 1) << log2n;
        const at = offset(kind, log2n);
        // A unit large enough for the rounding not to matter, small
        // enough for no clamp to reach.
        const unit: i32 = 1 << 16;
        for (0..n) |k| {
            var t: [64]i32 = @splat(0);
            t[k] = unit;
            itx.run(&t, kind, log2n, 28);
            for (0..n) |j| b.values[at + j * n + k] = @as(f32, @floatFromInt(t[j])) / @as(f32, @floatFromInt(unit));
        }
    }
};

/// The coefficients of `res` (h rows of w at the stride w), a transform
/// block of size `txsz` and type `tx_type`: the first min(h, 32) rows of
/// the first min(w, 32) at the stride min(w, 32), as the decoder's
/// dequantised ones would be.
pub fn transform(bases: *const Bases, res: []const i32, txsz: u8, tx_type: u8, out: *[32 * 32]f32) void {
    @setRuntimeSafety(checked);
    const log2w: u5 = @intCast(tables.tx_width_log2[txsz]);
    const log2h: u5 = @intCast(tables.tx_height_log2[txsz]);
    const w = @as(usize, 1) << log2w;
    const h = @as(usize, 1) << log2h;
    const tw = @min(32, w);
    const th = @min(32, h);
    const kinds = itx.kinds(tx_type);
    const flip_ud = switch (tx_type) {
        common.FLIPADST_DCT, common.FLIPADST_ADST, common.V_FLIPADST, common.FLIPADST_FLIPADST => true,
        else => false,
    };
    const flip_lr = switch (tx_type) {
        common.DCT_FLIPADST, common.ADST_FLIPADST, common.H_FLIPADST, common.FLIPADST_FLIPADST => true,
        else => false,
    };
    const across = bases.of(kinds[0], log2w);
    const down = bases.of(kinds[1], log2h);
    const rect = (log2w > log2h and log2w - log2h == 1) or (log2h > log2w and log2h - log2w == 1);
    const row_shift: u5 = @intCast(tables.transform_row_shift[txsz]);
    const gain: f32 = if (rect) 2896.0 / 4096.0 else 1.0;
    const scale = 4.0 * @as(f32, @floatFromInt(@as(u32, 1) << (row_shift + 4))) / (gain * @as(f32, @floatFromInt(w * h)));

    // The rows: T = R * G_w, the first `tw` columns.
    var rows: [64 * 32]f32 = undefined;
    for (0..h) |i| {
        const source = if (flip_ud) h - 1 - i else i;
        const acc = rows[i * tw ..][0..tw];
        @memset(acc, 0);
        for (0..w) |j| {
            const sample = res[source * w + (if (flip_lr) w - 1 - j else j)];
            if (sample == 0) continue;
            const value: f32 = @floatFromInt(sample);
            const basis = across[j * w ..][0..tw];
            for (acc, basis) |*a, g| a.* += value * g;
        }
    }
    // The columns: DQ = scale * G_h^T * T, the first `th` rows.
    for (0..th) |m| {
        const acc = out[m * tw ..][0..tw];
        @memset(acc, 0);
        for (0..h) |i| {
            const g = down[i * h + m];
            for (acc, rows[i * tw ..][0..tw]) |*a, t| a.* += g * t;
        }
        for (acc) |*a| a.* *= scale;
    }
}

/// What a coefficient's square is in the residual's squares: the
/// decoder's inverse puts s^2 * w * h / 4 of it into the samples (each
/// basis sqrt(n / 2) times an orthonormal one), so an error of e in a
/// coefficient is one of e^2 times this in the samples.
pub fn energyScale(txsz: u8) f32 {
    const log2w: u5 = @intCast(tables.tx_width_log2[txsz]);
    const log2h: u5 = @intCast(tables.tx_height_log2[txsz]);
    const rect = (log2w > log2h and log2w - log2h == 1) or (log2h > log2w and log2h - log2w == 1);
    const row_shift: u5 = @intCast(tables.transform_row_shift[txsz]);
    const gain: f32 = if (rect) 2896.0 / 4096.0 else 1.0;
    const s = gain / @as(f32, @floatFromInt(@as(u32, 1) << (row_shift + 4)));
    return s * s * @as(f32, @floatFromInt(@as(u32, 1) << (log2w + log2h))) / 4.0;
}

/// The steps of a transform block's plane: its DC's and the others'.
pub const Steps = struct {
    dc: u32,
    ac: u32,
};

/// The quantiser's steps of a plane at `qindex`, with the frame's deltas.
pub fn steps(qindex: u8, dc_delta: i32, ac_delta: i32) Steps {
    return .{
        .dc = tables.dc_qlookup[0][@intCast(common.clip3(0, 255, @as(i32, qindex) + dc_delta))],
        .ac = tables.ac_qlookup[0][@intCast(common.clip3(0, 255, @as(i32, qindex) + ac_delta))],
    };
}

/// denom_shift: what the decoder's dequantisation divides by, by size.
pub fn denomShift(txsz: u8) u5 {
    return switch (txsz) {
        common.TX_32X32, common.TX_16X32, common.TX_32X16, common.TX_16X64, common.TX_64X16 => 1,
        common.TX_64X64, common.TX_32X64, common.TX_64X32 => 2,
        else => 0,
    };
}

/// The largest level a coefficient takes: one whose dequantised value
/// stays within the decoder's 2^15 (8-bit samples) and its 24 bits.
fn mostLevel(q: u32, shift: u5) u32 {
    const most_dq: u64 = (@as(u64, 1) << 15) - 1;
    return @intCast(@min((most_dq << shift) / q, (@as(u64, 1) << 24) / q - 1));
}

/// What a level dequantises to (7.12.3), its sign given.
pub fn dequantise(level: u32, negative: bool, q: u32, shift: u5) i32 {
    @setRuntimeSafety(checked);
    const dq: i64 = @intCast(((@as(u64, level) * q) & 0xFFFFFF) >> shift);
    const lim: i64 = 1 << 15;
    const v = if (negative) -dq else dq;
    return @intCast(@max(-lim, @min(lim - 1, v)));
}

/// A transform block quantised: its levels in scan order, signed, and how
/// many there are up to the last that is not 0 (the end of block).
pub const Quantised = struct {
    levels: [32 * 32]i32,
    eob: u32,
};

/// The coefficients `coefs` (as `transform` leaves them) quantised in the
/// order of `scan`, `rounding` of a step added before rounding down.
pub fn quantise(coefs: *const [32 * 32]f32, txsz: u8, scan: []const u16, step: Steps, rounding: f32, out: *Quantised) void {
    @setRuntimeSafety(checked);
    const shift = denomShift(txsz);
    const factor: f32 = @floatFromInt(@as(u32, 1) << shift);
    const dc_inv = factor / @as(f32, @floatFromInt(step.dc));
    const ac_inv = factor / @as(f32, @floatFromInt(step.ac));
    const most_dc: f32 = @floatFromInt(mostLevel(step.dc, shift));
    const most_ac: f32 = @floatFromInt(mostLevel(step.ac, shift));
    var eob: u32 = 0;
    for (scan, 0..) |pos, i| {
        const value = coefs[pos];
        const inv = if (pos == 0) dc_inv else ac_inv;
        const most = if (pos == 0) most_dc else most_ac;
        const magnitude = @min(most, @floor(@abs(value) * inv + rounding));
        const level: i32 = @intFromFloat(magnitude);
        out.levels[i] = if (value < 0) -level else level;
        if (level != 0) eob = @intCast(i + 1);
    }
    out.eob = eob;
}

/// The coefficients the decoder makes of `levels` (the first `eob`), in
/// scan order, into `out`.
pub fn dequantiseAll(levels: []const i32, scan: []const u16, txsz: u8, step: Steps, out: []i32) void {
    @setRuntimeSafety(checked);
    const shift = denomShift(txsz);
    for (levels, 0..) |level, i| {
        const q = if (scan[i] == 0) step.dc else step.ac;
        out[i] = dequantise(@abs(level), level < 0, q, shift);
    }
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

/// A residual transformed and transformed back by the decoder's inverse,
/// unquantised (the coefficients rounded): what came back is what went
/// in, within the rounding.
fn backAgain(bases: *const Bases, txsz: u8, tx_type: u8, seed: u32) !void {
    const w: usize = tables.tx_width[txsz];
    const h: usize = tables.tx_height[txsz];
    var res: [64 * 64]i32 = undefined;
    var state = seed;
    for (0..h) |i| {
        for (0..w) |j| {
            state = state *% 1103515245 +% 12345;
            // Smooth, with a little noise: what a 64-point transform keeps
            // the low frequencies of.
            const fi: f32 = @floatFromInt(i);
            const fj: f32 = @floatFromInt(j);
            const smooth = 60 * @sin(fi * 0.11 + fj * 0.07) + 40 * @cos(fj * 0.13);
            const noise: f32 = if (w <= 32 and h <= 32) @as(f32, @floatFromInt((state >> 16) % 61)) - 30 else 0;
            res[i * w + j] = @intFromFloat(@round(smooth + noise));
        }
    }
    var coefs: [32 * 32]f32 = undefined;
    transform(bases, res[0 .. w * h], txsz, tx_type, &coefs);
    const scan = parse.getScan(txsz, tx_type);
    var in_scan: [32 * 32]i32 = undefined;
    for (scan, 0..) |pos, i| in_scan[i] = @intFromFloat(@round(coefs[pos]));
    var back: [64 * 64]i32 = undefined;
    itx.inverse(&back, in_scan[0..scan.len], scan, txsz, tx_type, false, 8);
    const flip_ud = tx_type == common.FLIPADST_DCT or tx_type == common.FLIPADST_ADST or tx_type == common.V_FLIPADST or tx_type == common.FLIPADST_FLIPADST;
    const flip_lr = tx_type == common.DCT_FLIPADST or tx_type == common.ADST_FLIPADST or tx_type == common.H_FLIPADST or tx_type == common.FLIPADST_FLIPADST;
    var worst: i32 = 0;
    for (0..h) |i| {
        for (0..w) |j| {
            const yy = if (flip_ud) h - 1 - i else i;
            const xx = if (flip_lr) w - 1 - j else j;
            worst = @max(worst, @as(i32, @intCast(@abs(back[i * w + j] - res[yy * w + xx]))));
        }
    }
    // The 64-point ones drop the high frequencies of what has none to
    // speak of.
    try testing.expect(worst <= @as(i32, if (w == 64 or h == 64) 3 else 2));
}

test "each size and type transformed forward and back by the decoder's inverse comes back within the rounding" {
    const bases = try testing.allocator.create(Bases);
    defer testing.allocator.destroy(bases);
    bases.make();
    const sizes = [_]u8{ common.TX_4X4, common.TX_8X8, common.TX_16X16, common.TX_32X32, common.TX_64X64, common.TX_8X16, common.TX_16X8, common.TX_16X32, common.TX_32X16, common.TX_32X64, common.TX_64X32, common.TX_4X8, common.TX_8X4 };
    for (sizes, 0..) |txsz, i| {
        try backAgain(bases, txsz, common.DCT_DCT, @intCast(i));
        if (tables.tx_size_sqr_up[txsz] <= common.TX_16X16) {
            for (1..16) |t| try backAgain(bases, txsz, @intCast(t), @intCast(i * 16 + t));
        } else if (tables.tx_size_sqr_up[txsz] == common.TX_32X32) {
            try backAgain(bases, txsz, common.IDTX, @intCast(i));
        }
    }
}

test "levels dequantise as the decoder does, within its limits" {
    try testing.expectEqual(@as(i32, 40), dequantise(10, false, 4, 0));
    try testing.expectEqual(@as(i32, -20), dequantise(10, true, 4, 1));
    for ([_]u32{ 4, 64, 1336 }) |q| {
        for ([_]u5{ 0, 1, 2 }) |shift| {
            const most = mostLevel(q, shift);
            // Neither clamped nor wrapped: the product itself.
            try testing.expect(most * q < 1 << 24);
            try testing.expect((most * q) >> shift <= 32767);
            try testing.expectEqual(@as(i32, @intCast((most * q) >> shift)), dequantise(most, false, q, shift));
        }
    }
    try testing.expect(mostLevel(4, 0) * 4 < 1 << 24);
}

test "residuals of 8-bit samples at their largest through every size and the types it takes, quantised at the finest and coarsest steps and dequantised" {
    const bases = try testing.allocator.create(Bases);
    defer testing.allocator.destroy(bases);
    bases.make();
    var res: [64 * 64]i32 = undefined;
    var coefs: [32 * 32]f32 = undefined;
    var quantised: Quantised = undefined;
    var dequantised: [32 * 32]i32 = undefined;
    for (0..19) |tx| {
        const txsz: u8 = @intCast(tx);
        const w: usize = tables.tx_width[txsz];
        const h: usize = tables.tx_height[txsz];
        const sqr_up = tables.tx_size_sqr_up[txsz];
        for (0..16) |type_index| {
            const tx_type: u8 = @intCast(type_index);
            if (sqr_up == common.TX_64X64 and tx_type != common.DCT_DCT) continue;
            if (sqr_up == common.TX_32X32 and tx_type != common.DCT_DCT and tx_type != common.IDTX) continue;
            for (0..4) |pattern| {
                for (res[0 .. w * h], 0..) |*sample, at| sample.* = switch (pattern) {
                    0 => 255,
                    1 => if (at & 1 == 0) 255 else -255,
                    2 => if ((at / w) & 1 == 0) -255 else 255,
                    else => if (((at / w) ^ (at % w)) & 1 == 0) 255 else -255,
                };
                transform(bases, res[0 .. w * h], txsz, tx_type, &coefs);
                const scan = parse.getScan(txsz, tx_type);
                for ([_]u8{ 1, 255 }) |qindex| {
                    const step = steps(qindex, 0, 0);
                    quantise(&coefs, txsz, scan, step, 0.5, &quantised);
                    try testing.expect(quantised.eob <= scan.len);
                    dequantiseAll(quantised.levels[0..quantised.eob], scan, txsz, step, dequantised[0..quantised.eob]);
                    for (dequantised[0..quantised.eob]) |value| try testing.expect(value >= -32768 and value <= 32767);
                }
            }
        }
    }
}
