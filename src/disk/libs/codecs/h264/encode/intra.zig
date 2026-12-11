// SPDX-License-Identifier: MIT
//! An intra macroblock coded: its prediction chosen by cost, its residual
//! transformed and quantised, and its samples reconstructed as the
//! decoder will reconstruct them.
//!
//! **The choice.** Intra_16x16's four modes are weighed whole; then,
//! where the picture has 8x8 transforms, Intra_8x8's nine for each 8x8
//! block in turn, over the samples around it filtered as the decoder
//! filters them; then Intra_4x4's nine for each 4x4 block. Each block is
//! reconstructed before the next is predicted from it, as a decoder does,
//! and a trial stops once its blocks so far cost more than the best kind
//! before it. Intra_8x8's reconstruction is put aside while Intra_4x4 is
//! tried and put back when it stays the best; when Intra_16x16 does, it is
//! written over the trials. Chroma's four modes are weighed over Cb and Cr
//! together. A mode the samples around the block do not allow is not
//! weighed. The cost of each is the SATD of its residual (an 8x8 block's
//! SA8D) plus lambda times the bits the mode itself takes (cost.zig,
//! rates.zig): a block's modes are all predicted first, then measured
//! in one call of videoencode.library's CandidateDistortions.
//!
//! **The reconstruction** is the decoder's own: the samples around a
//! block gathered by ../recon.zig (`Avail`, `gather`, `chromaEdge`),
//! predicted by ../intra.zig, the levels scaled and inverse transformed
//! by ../transform.zig. So the picture the encoder keeps is the one a
//! decoder makes of the stream, sample for sample, before the deblocking
//! filter, which is applied to the whole picture afterwards as the
//! decoder applies it.
//!
//! What comes out - the macroblock's kind, modes, coded block pattern and
//! TotalCoeff of each block in the decoder's `Mb`, its levels in
//! `Levels` - is what the macroblock layer writes (layer.zig,
//! cabac_layer.zig); and the cost of its luma as chosen, which a P
//! picture weighs against the macroblock's inter prediction. An 8x8
//! block's levels are kept whole for CABAC and spread over its four 4x4
//! blocks for CAVLC, which sends them so (`spread8x8`).
//!
//! Chroma's residual is coded against whatever prediction is at its
//! place in the picture (`chromaResidual`): the intra prediction chosen
//! here, or an inter macroblock's (inter.zig).
//!
//! A macroblock whose layer would take as many bits as its samples do is
//! sent as I_PCM instead (`pcm`): its samples as they are, which also
//! keeps every macroblock within the 3200 bits the levels allow (A.3.1).
//!
//! Each macroblock of a picture is weighed here, without a safe build's
//! checks (common.checked): a block, an 8x8 block, a mode and a plane are
//! loop counters below 16, 4, 9 (4 for Intra_16x16 and chroma) and 2,
//! the sizes of the arrays they index; a block's samples are at its
//! place inside the macroblock, the macroblock's inside the picture's
//! padded planes; and the QP is 0 to 51.

const common = @import("../common.zig");
const checked = common.checked;
const Store = common.Store;
const mbm = @import("../mb.zig");
const recon = @import("../recon.zig");
const prediction = @import("../intra.zig");
const transform = @import("../transform.zig");
const zigzag4 = @import("../params.zig").zigzag4;
const zigzag8 = @import("../params.zig").zigzag8;
const quant = @import("quant.zig");
const Rates = @import("rates.zig").Rates;
const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;

/// The decoder's sample access and edges, of 8-bit samples.
const Samples = recon.Recon(u8);

/// A macroblock's levels in scan order, as the macroblock layer writes
/// them.
pub const Levels = struct {
    /// Each luma 4x4 block's, by raster block: sixteen for Intra_4x4, the
    /// fifteen AC for Intra_16x16.
    luma: [16][16]i32 = undefined,
    /// Each 8x8 block's sixty-four, by 8x8 block, when the macroblock
    /// has 8x8 transforms.
    luma8: [4][64]i32 = undefined,
    /// Intra_16x16's DCs.
    dc: [16]i32 = undefined,
    /// Cb's and Cr's DCs, by block row * 2 + column.
    chroma_dc: [2][4]i32 = undefined,
    /// Cb's and Cr's blocks' fifteen AC, by block row * 2 + column.
    chroma_ac: [2][4][16]i32 = undefined,
};

/// The predictions weighed, before one is taken.
pub const Work = struct {
    pred16: [4][16 * 16]u8 = undefined,
    pred4: [9][4 * 4]u8 = undefined,
    pred8x8: [9][8 * 8]u8 = undefined,
    /// Intra_8x8's reconstruction, put aside while Intra_4x4 is tried.
    aside: [16 * 16]u8 = undefined,
    /// By intra_chroma_pred_mode, then Cb and Cr.
    pred8: [4][2][8 * 8]u8 = undefined,
};

/// The picture being coded: its three planes, each whole macroblocks
/// wide and high.
pub const Source = struct {
    planes: [3][*]const u8,
    stride: [3]usize,
};

/// What a macroblock is coded from and into.
pub const Coding = struct {
    /// Which macroblock, and its neighbours: the decoder's view of it.
    dec: *const mbm.Dec,
    /// Its kind, modes, coded block pattern and TotalCoeffs, as the
    /// decoder would read them.
    mb: *mbm.Mb,
    /// The picture reconstructed so far.
    store: *Store,
    source: *const Source,
    scales: *const transform.Scales,
    levels: *Levels,
    work: *Work,
    /// QPY of the macroblock, and lambda at it in cost.zig's sixteenths.
    qp: i32,
    lambda: u32,
    /// What the syntax of a choice costs in the slice.
    rates: *const Rates,
    /// What the predictions are measured by.
    veb: *VideoEncodeBase,
    /// Whether Intra_4x4 is weighed besides Intra_16x16 (and Intra_8x8):
    /// the most work of the three, and the least often taken in a P
    /// picture.
    nxn: bool = true,
    /// Whether Intra_8x8 is weighed where the picture has 8x8 transforms.
    eight: bool = true,
};

/// Lambda times a cost of rates.zig's, in cost.zig's sixteenths.
pub inline fn weigh(lambda: u32, rate: u32) u32 {
    @setRuntimeSafety(checked);
    return (lambda * rate) >> 4;
}

/// The macroblock at `coding.dec`'s place coded and reconstructed; the
/// cost of its luma prediction as chosen, in cost.zig's sixteenths.
/// `estimate`, when given, is `estimate16`'s of the same macroblock just
/// before: its Intra_16x16 predictions are not made again.
pub fn code(coding: *const Coding, estimate: ?*const Estimate) u32 {
    @setRuntimeSafety(checked);
    const d = coding.dec;
    const m = coding.mb;
    m.reset();
    m.kind = .i4x4;
    m.qp = coding.qp;
    m.qp_delta = qpDelta(coding.qp, d.qp);
    const lambda = coding.lambda;
    const avail = recon.Avail.of(d, m, 16);
    const place = recon.place(d, coding.store, 0, 16, 16);
    const stride = coding.source.stride[0];
    const source = coding.source.planes[0] + @as(usize, d.mb_y) * 16 * stride + @as(usize, d.mb_x) * 16;

    var edge: prediction.Edge(u8, 16) = .{};
    Samples.gather(16, coding.store.planes[0], &place, &avail, 0, 0, false, &edge);
    var mode16: u8 = 2;
    var cost16: u32 = not_weighed;
    const distortions16 = if (estimate) |made| made.distortions else predict16(coding, &edge, source, stride);
    for (0..4) |mode_index| {
        const mode: u8 = @intCast(mode_index);
        if (!allowed16(mode, &edge)) continue;
        const value = distortions16[mode] * 16 + weigh(lambda, coding.rates.i16_type[mode]);
        if (value < cost16) {
            cost16 = value;
            mode16 = mode;
        }
    }
    var best = cost16;
    var taken: common.Kind = .i16x16;
    var modes8: [4]u8 = undefined;
    var counts8: [4]u32 = undefined;
    if (d.pps.transform_8x8 and coding.eight) {
        const cost8 = try8x8(coding, &avail, &place, source, lambda, best, &modes8, &counts8);
        if (cost8 < best) {
            best = cost8;
            taken = .i8x8;
            copyBlock(Samples.ptr(coding.store.planes[0], &place, 0, 0), place.row, &coding.work.aside, 16, 16, 16);
        }
    }
    const cost4 = if (coding.nxn) try4x4(coding, &avail, &place, source, lambda, best) else 0xFFFF_FFFF;
    if (cost4 < best) {
        best = cost4;
        taken = .i4x4;
    }
    switch (taken) {
        .i4x4 => {},
        .i8x8 => {
            m.kind = .i8x8;
            m.t8x8 = true;
            copyBlock(&coding.work.aside, 16, Samples.ptr(coding.store.planes[0], &place, 0, 0), place.row, 16, 16);
            for (0..4) |b8| {
                setModes8(m, b8, modes8[b8]);
                spread8x8(coding, b8, counts8[b8]);
            }
        },
        else => code16(coding, &place, source, mode16),
    }
    var cbp: u8 = 0;
    if (m.kind == .i16x16) {
        for (m.nnz[0..16]) |count| {
            if (count != 0) cbp = 15;
        }
    } else {
        for (0..4) |b8| {
            for (0..4) |block| {
                if (m.nnz[common.blk_raster[b8 * 4 + block]] != 0) cbp |= @as(u8, 1) << @intCast(b8);
            }
        }
    }
    m.cbp = cbp | chroma(coding, lambda) << 4;
    return best;
}

/// What `estimate16` found: the cost of the best Intra_16x16 prediction
/// of the macroblock, and the SATD of each - the predictions themselves
/// in `Work.pred16`, which `code` then takes as they are.
pub const Estimate = struct {
    cost: u32,
    distortions: [4]u32,
};

/// The cost of the best Intra_16x16 prediction of the macroblock at
/// `coding.dec`'s place, in cost.zig's sixteenths, its mb_type's bits
/// included: what tells a P picture whether intra coding is worth
/// trying. Nothing is coded.
pub fn estimate16(coding: *const Coding) Estimate {
    @setRuntimeSafety(checked);
    const d = coding.dec;
    const m = coding.mb;
    m.reset();
    m.kind = .i16x16;
    const lambda = coding.lambda;
    const avail = recon.Avail.of(d, m, 16);
    const place = recon.place(d, coding.store, 0, 16, 16);
    const stride = coding.source.stride[0];
    const source = coding.source.planes[0] + @as(usize, d.mb_y) * 16 * stride + @as(usize, d.mb_x) * 16;
    var edge: prediction.Edge(u8, 16) = .{};
    Samples.gather(16, coding.store.planes[0], &place, &avail, 0, 0, false, &edge);
    var best: u32 = not_weighed;
    const distortions = predict16(coding, &edge, source, stride);
    for (0..4) |mode_index| {
        const mode: u8 = @intCast(mode_index);
        if (!allowed16(mode, &edge)) continue;
        best = @min(best, distortions[mode] * 16 + weigh(lambda, coding.rates.i16_type[mode]));
    }
    return .{ .cost = best, .distortions = distortions };
}

/// Each Intra_16x16 prediction `edge` allows, into `work.pred16`, and the
/// SATD of each against the macroblock at `source` - ~0 for one not
/// allowed.
fn predict16(coding: *const Coding, edge: *const prediction.Edge(u8, 16), source: [*]const u8, stride: usize) [4]u32 {
    var allowed: u32 = 0;
    for (0..4) |mode_index| {
        const mode: u8 = @intCast(mode_index);
        if (!allowed16(mode, edge)) continue;
        prediction.predictBlock(u8, 16, 16, &coding.work.pred16[mode], 16, mode, edge, false, 1, 8);
        allowed |= @as(u32, 1) << @intCast(mode);
    }
    var distortions: [4]u32 = undefined;
    coding.veb.CandidateDistortions(ve.VEDIST_SATD4, source, stride, &coding.work.pred16[0], 16, 16 * 16, 4, allowed, 16, 16, &distortions);
    return distortions;
}

/// The cost a choice starts from, above any it can weigh.
const not_weighed: u32 = 0xFFFF_FFFF;

/// The mb_qp_delta that takes the QP from `before` to `qp`: within
/// -26 to 25, the decoder adding it modulo 52 (7.4.5).
pub fn qpDelta(qp: i32, before: i32) i32 {
    @setRuntimeSafety(checked);
    return @mod(qp - before + 26, 52) - 26;
}

/// The macroblock at `coding.dec`'s place as I_PCM: reconstructed as its
/// source, recorded as the decoder records one.
pub fn pcm(coding: *const Coding) void {
    @setRuntimeSafety(checked);
    const d = coding.dec;
    const m = coding.mb;
    m.reset();
    m.kind = .ipcm;
    // QPY stays the one before: the next mb_qp_delta is taken from it.
    m.qp = d.qp;
    m.cbp = 0x2F;
    m.cbf_dc = 7;
    m.nnz = @splat(16);
    for (0..3) |component| {
        const size: u32 = if (component == 0) 16 else 8;
        const place = recon.place(d, coding.store, component, size, size);
        const stride = coding.source.stride[component];
        const source = coding.source.planes[component] + @as(usize, d.mb_y) * size * stride + @as(usize, d.mb_x) * size;
        copyBlock(source, stride, Samples.ptr(coding.store.planes[component], &place, 0, 0), place.row, size, size);
    }
}

/// Whether Intra_16x16's `mode` may be used with the samples `edge` has.
fn allowed16(mode: u8, edge: *const prediction.Edge(u8, 16)) bool {
    @setRuntimeSafety(checked);
    return switch (mode) {
        0 => edge.has_top,
        1 => edge.has_left,
        2 => true,
        else => edge.has_top and edge.has_left and edge.has_corner,
    };
}

/// Whether Intra_4x4's or Intra_8x8's `mode` may be used with the samples
/// `edge` has (8.3.1.2, 8.3.2.2): the ones above for vertical and the
/// diagonals down left and vertical left, the ones left for horizontal
/// and horizontal up, all three for the rest but DC.
fn allowedNxN(mode: u8, edge: anytype) bool {
    @setRuntimeSafety(checked);
    return switch (mode) {
        0, 3, 7 => edge.has_top,
        1, 8 => edge.has_left,
        2 => true,
        else => edge.has_top and edge.has_left and edge.has_corner,
    };
}

/// A 4x4 block of the residual of `source` against `pred`, through the
/// core transform.
pub fn forward(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, coefs: *[16]i32) void {
    @setRuntimeSafety(checked);
    var residual: [16]i32 = undefined;
    for (0..4) |row| {
        for (0..4) |column| {
            residual[row * 4 + column] = @as(i32, source[row * source_stride + column]) - pred[row * pred_stride + column];
        }
    }
    recon.forward4(i32, &residual, 4, coefs);
}

/// An 8x8 block of the residual of `source` against `pred`, through the
/// 8x8 transform and quantised into `levels` (scan order); how many are
/// not 0.
pub fn quantise8x8(quantiser: *const quant.Quant, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, levels: *[64]i32) u32 {
    @setRuntimeSafety(checked);
    var residual: [64]i32 = undefined;
    for (0..8) |row| {
        for (0..8) |column| {
            residual[row * 8 + column] = @as(i32, source[row * source_stride + column]) - pred[row * pred_stride + column];
        }
    }
    var coefs: [64]i32 = undefined;
    quant.forward8(&residual, &coefs);
    return quant.block8(quantiser, &coefs, levels);
}

/// An 8x8 block's `levels` (scan order) scaled and inverse transformed
/// onto the prediction at `dst`, as the decoder does it.
pub fn reconstruct8x8(levels: *const [64]i32, scale: *const [64]u32, qp: i32, dst: [*]u8, row: usize) void {
    @setRuntimeSafety(checked);
    var scaled: [64]i32 = @splat(0);
    for (0..64) |at| scaled[zigzag8[at]] = levels[at];
    transform.scale8(&scaled, scale, qp);
    transform.idct8Add(u8, dst, row, &scaled, 255);
}

/// 8x8 block `b8`'s levels (`count` of them not 0, none when 0) as the
/// syntax after it counts them: under CABAC each of its 4x4 blocks
/// counts them all; under CAVLC the block is sent as four 4x4 blocks,
/// the k-th of them every fourth level from k on, and each counts its
/// own. Its bit of the decoder's `nz8` with them.
pub fn spread8x8(coding: *const Coding, b8: usize, count: u32) void {
    @setRuntimeSafety(checked);
    const m = coding.mb;
    const bit = @as(u16, 1) << @intCast(b8);
    if (count != 0) m.nz8 |= bit else m.nz8 &= ~bit;
    const levels = coding.levels;
    for (0..4) |part| {
        const raster = common.blk_raster[b8 * 4 + part];
        if (count == 0) {
            m.nnz[raster] = 0;
        } else if (coding.dec.pps.cabac) {
            m.nnz[raster] = @intCast(count);
        } else {
            var part_count: u8 = 0;
            for (0..16) |at| {
                const value = levels.luma8[b8][4 * at + part];
                levels.luma[raster][at] = value;
                part_count += @intFromBool(value != 0);
            }
            m.nnz[raster] = part_count;
        }
    }
}

/// 8x8 block `b8`'s Intra_8x8 mode, on its four 4x4 blocks as the
/// decoder keeps it.
fn setModes8(m: *mbm.Mb, b8: usize, mode: u8) void {
    @setRuntimeSafety(checked);
    const first = (b8 >> 1) * 8 + (b8 & 1) * 2;
    for ([4]usize{ 0, 1, 4, 5 }) |offset| m.i_modes[first + offset] = mode;
}

fn copyBlock(from: [*]const u8, from_stride: usize, to: [*]u8, to_stride: usize, width: usize, height: usize) void {
    @setRuntimeSafety(checked);
    for (0..height) |row| @memcpy(to[row * to_stride ..][0..width], from[row * from_stride ..][0..width]);
}

/// Intra_8x8 tried: each 8x8 block's mode chosen, the samples around it
/// filtered (8.3.2.2.1), and the block reconstructed in place, until the
/// cost so far reaches `limit`; the cost. Each block's mode in `modes`,
/// its count of levels in `counts`.
fn try8x8(coding: *const Coding, avail: *const recon.Avail, place: *const recon.Place, source: [*]const u8, lambda: u32, limit: u32, modes: *[4]u8, counts: *[4]u32) u32 {
    @setRuntimeSafety(checked);
    const d = coding.dec;
    const m = coding.mb;
    m.kind = .i8x8;
    m.t8x8 = true;
    m.nz8 = 0;
    const stride = coding.source.stride[0];
    const base = coding.store.planes[0];
    const quantiser = quant.Quant.intra(coding.qp);
    const scale = &coding.scales.s8[mbm.list8(d, m, 0)][@intCast(@mod(coding.qp, 6))];
    // mb_type, and a guess at coded_block_pattern.
    var total: u32 = weigh(lambda, coding.rates.nxn_type);
    for (0..4) |b8| {
        const bx: u32 = @intCast((b8 & 1) * 8);
        const by: u32 = @intCast((b8 >> 1) * 8);
        var edge: prediction.Edge(u8, 8) = .{};
        // The samples above right: the macroblock above's for the first
        // block, the one above right's for the second, the second
        // block's for the third; the fourth's are not decoded yet.
        const topright = switch (b8) {
            0 => avail.top,
            1 => avail.topright,
            2 => true,
            else => false,
        };
        Samples.gather(8, base, place, avail, bx, by, topright, &edge);
        prediction.filter8x8(u8, &edge);
        const predicted = mbm.predMode(d, m, bx / 4, by / 4);
        const block_source = source + by * stride + bx;
        var best: u8 = 2;
        var best_cost: u32 = not_weighed;
        var allowed: u32 = 0;
        for (0..9) |mode_index| {
            const mode: u8 = @intCast(mode_index);
            if (!allowedNxN(mode, &edge)) continue;
            prediction.predictNxN(u8, 8, &coding.work.pred8x8[mode], 8, mode, &edge, 8);
            allowed |= @as(u32, 1) << @intCast(mode);
        }
        var distortions: [9]u32 = undefined;
        coding.veb.CandidateDistortions(ve.VEDIST_SATD8, block_source, stride, &coding.work.pred8x8[0], 8, 8 * 8, 9, allowed, 8, 8, &distortions);
        for (0..9) |mode_index| {
            const mode: u8 = @intCast(mode_index);
            if (allowed >> @intCast(mode) & 1 == 0) continue;
            const value = distortions[mode] * 16 + weigh(lambda, if (mode == predicted) coding.rates.mode_predicted else coding.rates.mode_other);
            if (value < best_cost) {
                best_cost = value;
                best = mode;
            }
        }
        total += best_cost;
        if (total >= limit) return total;
        modes[b8] = best;
        setModes8(m, b8, best);
        const dst = Samples.ptr(base, place, bx, by);
        copyBlock(&coding.work.pred8x8[best], 8, dst, place.row, 8, 8);
        const levels = &coding.levels.luma8[b8];
        counts[b8] = quantise8x8(&quantiser, block_source, stride, &coding.work.pred8x8[best], 8, levels);
        spread8x8(coding, b8, counts[b8]);
        if (counts[b8] != 0) reconstruct8x8(levels, scale, coding.qp, dst, place.row);
    }
    return total;
}

/// Intra_4x4 tried: each block's mode chosen and the block reconstructed
/// in place, until the cost so far reaches `limit`; the cost.
fn try4x4(coding: *const Coding, avail: *const recon.Avail, place: *const recon.Place, source: [*]const u8, lambda: u32, limit: u32) u32 {
    @setRuntimeSafety(checked);
    const d = coding.dec;
    const m = coding.mb;
    m.kind = .i4x4;
    m.t8x8 = false;
    m.nz8 = 0;
    const stride = coding.source.stride[0];
    const base = coding.store.planes[0];
    const quantiser = quant.Quant.intra(coding.qp);
    const scale = &coding.scales.s4[mbm.list4(d, m, 0)][@intCast(@mod(coding.qp, 6))];
    // mb_type, and a guess at coded_block_pattern.
    var total: u32 = weigh(lambda, coding.rates.nxn_type);
    for (0..16) |block| {
        const raster = common.blk_raster[block];
        const bx: u32 = raster & 3;
        const by: u32 = raster >> 2;
        var edge: prediction.Edge(u8, 4) = .{};
        Samples.gather(4, base, place, avail, bx * 4, by * 4, Samples.topRight4(avail, bx, by), &edge);
        const predicted = mbm.predMode(d, m, bx, by);
        const block_source = source + by * 4 * stride + bx * 4;
        var best: u8 = 2;
        var best_cost: u32 = not_weighed;
        var allowed: u32 = 0;
        for (0..9) |mode_index| {
            const mode: u8 = @intCast(mode_index);
            if (!allowedNxN(mode, &edge)) continue;
            prediction.predictNxN(u8, 4, &coding.work.pred4[mode], 4, mode, &edge, 8);
            allowed |= @as(u32, 1) << @intCast(mode);
        }
        var distortions: [9]u32 = undefined;
        coding.veb.CandidateDistortions(ve.VEDIST_SATD4, block_source, stride, &coding.work.pred4[0], 4, 4 * 4, 9, allowed, 4, 4, &distortions);
        for (0..9) |mode_index| {
            const mode: u8 = @intCast(mode_index);
            if (allowed >> @intCast(mode) & 1 == 0) continue;
            const value = distortions[mode] * 16 + weigh(lambda, if (mode == predicted) coding.rates.mode_predicted else coding.rates.mode_other);
            if (value < best_cost) {
                best_cost = value;
                best = mode;
            }
        }
        total += best_cost;
        if (total >= limit) return total;
        m.i_modes[raster] = best;
        const dst = Samples.ptr(base, place, bx * 4, by * 4);
        copyBlock(&coding.work.pred4[best], 4, dst, place.row, 4, 4);
        var coefs: [16]i32 = undefined;
        forward(block_source, stride, &coding.work.pred4[best], 4, &coefs);
        const levels = &coding.levels.luma[raster];
        const count = quant.block4(&quantiser, &coefs, 0, levels);
        m.nnz[raster] = @intCast(count);
        if (count == 0) continue;
        var scaled: [16]i32 = @splat(0);
        for (0..16) |at| scaled[zigzag4[at]] = levels[at];
        transform.scale4(&scaled, scale, coding.qp, false);
        transform.idct4Add(u8, dst, place.row, &scaled, 255);
    }
    return total;
}

/// Intra_16x16 with `mode` taken: the prediction written over whatever
/// the trial of Intra_4x4 left, the DCs and the AC quantised, the blocks
/// reconstructed.
fn code16(coding: *const Coding, place: *const recon.Place, source: [*]const u8, mode: u8) void {
    @setRuntimeSafety(checked);
    const d = coding.dec;
    const m = coding.mb;
    const stride = coding.source.stride[0];
    const pred = &coding.work.pred16[mode];
    m.kind = .i16x16;
    m.t8x8 = false;
    m.nz8 = 0;
    m.i16_mode = mode;
    m.i_modes = @splat(2);
    m.nnz = @splat(0);
    const dst = Samples.ptr(coding.store.planes[0], place, 0, 0);
    copyBlock(pred, 16, dst, place.row, 16, 16);
    const quantiser = quant.Quant.intra(coding.qp);
    const scale = &coding.scales.s4[mbm.list4(d, m, 0)][@intCast(@mod(coding.qp, 6))];
    var coefs: [16][16]i32 = undefined;
    var dcs: [16]i32 = undefined;
    for (0..16) |raster| {
        const bx = raster & 3;
        const by = raster >> 2;
        forward(source + by * 4 * stride + bx * 4, stride, pred[by * 4 * 16 + bx * 4 ..].ptr, 16, &coefs[raster]);
        dcs[raster] = coefs[raster][0];
    }
    const levels = coding.levels;
    const dc_count = quant.lumaDc(&quantiser, &dcs, &levels.dc);
    for (0..16) |raster| m.nnz[raster] = @intCast(quant.block4(&quantiser, &coefs[raster], 1, levels.luma[raster][0..15]));
    var dc_out: [16]i32 = @splat(0);
    if (dc_count != 0) {
        m.cbf_dc |= 1;
        var dc_levels: [16]i32 = undefined;
        for (0..16) |at| dc_levels[zigzag4[at]] = levels.dc[at];
        transform.lumaDc(&dc_levels, &dc_out, scale[0], coding.qp);
    }
    for (0..16) |raster| {
        if (m.nnz[raster] == 0 and dc_out[raster] == 0) continue;
        var scaled: [16]i32 = @splat(0);
        if (m.nnz[raster] != 0) {
            for (0..15) |at| scaled[zigzag4[at + 1]] = levels.luma[raster][at];
            transform.scale4(&scaled, scale, coding.qp, true);
        }
        scaled[0] = dc_out[raster];
        const bx = raster & 3;
        const by = raster >> 2;
        transform.idct4Add(u8, dst + by * 4 * place.row + bx * 4, place.row, &scaled, 255);
    }
}

/// intra_chroma_pred_mode by the numbering ../intra.zig predicts by.
const chroma_as_luma = [4]u8{ 2, 1, 0, 3 };

/// Chroma: its mode chosen over Cb and Cr together, each plane's DCs and
/// AC quantised and its blocks reconstructed; CodedBlockPatternChroma.
fn chroma(coding: *const Coding, lambda: u32) u8 {
    @setRuntimeSafety(checked);
    const d = coding.dec;
    const m = coding.mb;
    const avail = recon.Avail.of(d, m, d.mbh_c);
    var places: [2]recon.Place = undefined;
    var edges: [2]prediction.Edge(u8, 16) = .{ .{}, .{} };
    var sources: [2][*]const u8 = undefined;
    for (0..2) |plane| {
        const component = plane + 1;
        places[plane] = recon.place(d, coding.store, component, 8, 8);
        Samples.chromaEdge(d, &avail, &places[plane], coding.store.planes[component], &edges[plane]);
        sources[plane] = coding.source.planes[component] + @as(usize, d.mb_y) * 8 * coding.source.stride[component] + @as(usize, d.mb_x) * 8;
    }
    var best: u8 = 0;
    var best_cost: u32 = not_weighed;
    var allowed: u32 = 0;
    for (0..4) |mode_index| {
        const mode: u8 = @intCast(mode_index);
        const edge = &edges[0];
        const mode_allowed = switch (mode) {
            0 => true,
            1 => edge.has_left,
            2 => edge.has_top,
            else => edge.has_top and edge.has_left and edge.has_corner,
        };
        if (!mode_allowed) continue;
        for (0..2) |plane| prediction.predictBlock(u8, 8, 8, &coding.work.pred8[mode][plane], 8, chroma_as_luma[mode], &edges[plane], true, 1, 8);
        allowed |= @as(u32, 1) << @intCast(mode);
    }
    var distortions: [2][4]u32 = undefined;
    for (0..2) |plane| coding.veb.CandidateDistortions(ve.VEDIST_SATD4, sources[plane], coding.source.stride[plane + 1], &coding.work.pred8[0][plane], 8, 2 * 8 * 8, 4, allowed, 8, 8, &distortions[plane]);
    for (0..4) |mode_index| {
        const mode: u8 = @intCast(mode_index);
        if (allowed >> @intCast(mode) & 1 == 0) continue;
        var value: u32 = weigh(lambda, coding.rates.chroma_mode[mode]);
        for (0..2) |plane| value += distortions[plane][mode] * 16;
        if (value < best_cost) {
            best_cost = value;
            best = mode;
        }
    }
    m.chroma_mode = best;
    for (0..2) |plane| {
        const dst = Samples.ptr(coding.store.planes[plane + 1], &places[plane], 0, 0);
        copyBlock(&coding.work.pred8[best][plane], 8, dst, places[plane].row, 8, 8);
    }
    return chromaResidual(coding);
}

/// Chroma's residual against the prediction at its place in the
/// picture: each plane's DCs and AC quantised - an inter macroblock's
/// with the inter quantiser, a plane's AC dropped when `quant.score`
/// finds it not worth keeping - and its blocks reconstructed;
/// CodedBlockPatternChroma.
pub fn chromaResidual(coding: *const Coding) u8 {
    @setRuntimeSafety(checked);
    const d = coding.dec;
    const m = coding.mb;
    const inter = m.kind == .inter;
    var places: [2]recon.Place = undefined;
    var sources: [2][*]const u8 = undefined;
    for (0..2) |plane| {
        const component = plane + 1;
        places[plane] = recon.place(d, coding.store, component, 8, 8);
        sources[plane] = coding.source.planes[component] + @as(usize, d.mb_y) * 8 * coding.source.stride[component] + @as(usize, d.mb_x) * 8;
    }
    var dc_counts: [2]u32 = .{ 0, 0 };
    var ac_any = false;
    var coefs: [2][4][16]i32 = undefined;
    for (0..2) |plane| {
        const component = plane + 1;
        const qp = mbm.chromaQp(coding.qp, d.pps.chroma_qp_offset[plane], 0);
        const quantiser = if (inter) quant.Quant.inter(qp) else quant.Quant.intra(qp);
        const pred = Samples.ptr(coding.store.planes[component], &places[plane], 0, 0);
        const pred_stride = places[plane].row;
        var dcs: [4]i32 = undefined;
        for (0..4) |block| {
            const bx = block & 1;
            const by = block >> 1;
            forward(sources[plane] + by * 4 * coding.source.stride[component] + bx * 4, coding.source.stride[component], pred + by * 4 * pred_stride + bx * 4, pred_stride, &coefs[plane][block]);
            dcs[block] = coefs[plane][block][0];
        }
        dc_counts[plane] = quant.chromaDc(&quantiser, dcs, &coding.levels.chroma_dc[plane]);
        var worth: u32 = 0;
        var counts: [4]u32 = undefined;
        for (0..4) |block| {
            counts[block] = quant.block4(&quantiser, &coefs[plane][block], 1, coding.levels.chroma_ac[plane][block][0..15]);
            if (counts[block] != 0) worth += quant.score(coding.levels.chroma_ac[plane][block][0..15]);
        }
        if (inter and worth < quant.keep_chroma_ac) {
            for (0..4) |block| {
                if (counts[block] != 0) coding.levels.chroma_ac[plane][block] = @splat(0);
                counts[block] = 0;
            }
        }
        for (0..4) |block| {
            m.nnz[component * 16 + (block >> 1) * 4 + (block & 1)] = @intCast(counts[block]);
            if (counts[block] != 0) ac_any = true;
        }
    }
    const pattern: u8 = if (ac_any) 2 else if (dc_counts[0] != 0 or dc_counts[1] != 0) 1 else 0;

    for (0..2) |plane| {
        const component = plane + 1;
        const qp = mbm.chromaQp(coding.qp, d.pps.chroma_qp_offset[plane], 0);
        const scale = &coding.scales.s4[mbm.list4(d, m, component)][@intCast(@mod(qp, 6))];
        var dc = coding.levels.chroma_dc[plane];
        if (dc_counts[plane] != 0) {
            m.cbf_dc |= @as(u8, 1) << @intCast(component);
            transform.chromaDc420(&dc, scale[0], qp);
        }
        const dst = Samples.ptr(coding.store.planes[component], &places[plane], 0, 0);
        const row = places[plane].row;
        for (0..4) |block| {
            const count = m.nnz[component * 16 + (block >> 1) * 4 + (block & 1)];
            if (count == 0 and dc[block] == 0) continue;
            var scaled: [16]i32 = @splat(0);
            if (count != 0) {
                for (0..15) |at| scaled[zigzag4[at + 1]] = coding.levels.chroma_ac[plane][block][at];
                transform.scale4(&scaled, scale, qp, true);
            }
            scaled[0] = dc[block];
            transform.idct4Add(u8, dst + (block >> 1) * 4 * row + (block & 1) * 4, row, &scaled, 255);
        }
    }
    return pattern;
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "mb_qp_delta takes the QP the short way round, modulo 52" {
    try testing.expectEqual(@as(i32, 4), qpDelta(30, 26));
    try testing.expectEqual(@as(i32, -26), qpDelta(0, 26));
    try testing.expectEqual(@as(i32, 25), qpDelta(51, 26));
    try testing.expectEqual(@as(i32, -1), qpDelta(51, 0));
    try testing.expectEqual(@as(i32, 1), qpDelta(0, 51));
}
