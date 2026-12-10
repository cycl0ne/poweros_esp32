// SPDX-License-Identifier: MIT
//! An intra macroblock coded: its prediction chosen by cost, its residual
//! transformed and quantised, and its samples reconstructed as the
//! decoder will reconstruct them.
//!
//! **The choice.** Intra_16x16's four modes are weighed whole; then
//! Intra_4x4's nine for each block in turn, each block reconstructed
//! before the next is predicted from it, as a decoder does - until the
//! blocks so far cost more than the best 16x16 mode, when the 16x16 one
//! is taken instead and written over the trial. Chroma's four modes are
//! weighed over Cb and Cr together. A mode the samples around the block
//! do not allow is not weighed. The cost of each is the SATD of its
//! residual plus lambda times the bits the mode itself takes
//! (cost.zig).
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
//! `Levels` - is what the macroblock layer writes (layer.zig); and the
//! cost of its luma as chosen, which a P picture weighs against the
//! macroblock's inter prediction.
//!
//! Chroma's residual is coded against whatever prediction is at its
//! place in the picture (`chromaResidual`): the intra prediction chosen
//! here, or an inter macroblock's (inter.zig).
//!
//! A macroblock whose layer would take as many bits as its samples do is
//! sent as I_PCM instead (`pcm`): its samples as they are, which also
//! keeps every macroblock within the 3200 bits the levels allow (A.3.1).

const common = @import("../common.zig");
const Store = common.Store;
const mbm = @import("../mb.zig");
const recon = @import("../recon.zig");
const prediction = @import("../intra.zig");
const transform = @import("../transform.zig");
const zigzag4 = @import("../params.zig").zigzag4;
const quant = @import("quant.zig");
const cost = @import("cost.zig");
const Rates = @import("rates.zig").Rates;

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
    /// QPY of the macroblock.
    qp: i32,
    /// What the syntax of a choice costs in the slice.
    rates: *const Rates,
};

/// Lambda times a cost of rates.zig's, in cost.zig's sixteenths.
pub inline fn weigh(lambda: u32, rate: u32) u32 {
    return (lambda * rate) >> 4;
}

/// The macroblock at `coding.dec`'s place coded and reconstructed; the
/// cost of its luma prediction as chosen, in cost.zig's sixteenths.
pub fn code(coding: *const Coding) u32 {
    const d = coding.dec;
    const m = coding.mb;
    m.reset();
    m.kind = .i4x4;
    m.qp = coding.qp;
    m.qp_delta = qpDelta(coding.qp, d.qp);
    const lambda = cost.lambda[@intCast(coding.qp)];
    const avail = recon.Avail.of(d, m, 16);
    const place = recon.place(d, coding.store, 0, 16, 16);
    const stride = coding.source.stride[0];
    const source = coding.source.planes[0] + @as(usize, d.mb_y) * 16 * stride + @as(usize, d.mb_x) * 16;

    var edge: prediction.Edge(u8, 16) = .{};
    Samples.gather(16, coding.store.planes[0], &place, &avail, 0, 0, false, &edge);
    var mode16: u8 = 2;
    var cost16: u32 = not_weighed;
    for (0..4) |mode_index| {
        const mode: u8 = @intCast(mode_index);
        if (!allowed16(mode, &edge)) continue;
        const pred = &coding.work.pred16[mode];
        prediction.predictBlock(u8, 16, 16, pred, 16, mode, &edge, false, 1, 8);
        const value = cost.satd(source, stride, pred, 16, 16, 16) * 16 + weigh(lambda, coding.rates.i16_type[mode]);
        if (value < cost16) {
            cost16 = value;
            mode16 = mode;
        }
    }
    const cost4 = try4x4(coding, &avail, &place, source, lambda, cost16);
    if (cost4 >= cost16) code16(coding, &place, source, mode16);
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
    return @min(cost4, cost16);
}

/// The cost of the best Intra_16x16 prediction of the macroblock at
/// `coding.dec`'s place, in cost.zig's sixteenths, its mb_type's bits
/// included: what tells a P picture whether intra coding is worth
/// trying. Nothing is coded.
pub fn estimate16(coding: *const Coding) u32 {
    const d = coding.dec;
    const m = coding.mb;
    m.reset();
    m.kind = .i16x16;
    const lambda = cost.lambda[@intCast(coding.qp)];
    const avail = recon.Avail.of(d, m, 16);
    const place = recon.place(d, coding.store, 0, 16, 16);
    const stride = coding.source.stride[0];
    const source = coding.source.planes[0] + @as(usize, d.mb_y) * 16 * stride + @as(usize, d.mb_x) * 16;
    var edge: prediction.Edge(u8, 16) = .{};
    Samples.gather(16, coding.store.planes[0], &place, &avail, 0, 0, false, &edge);
    var best: u32 = not_weighed;
    for (0..4) |mode_index| {
        const mode: u8 = @intCast(mode_index);
        if (!allowed16(mode, &edge)) continue;
        const pred = &coding.work.pred16[mode];
        prediction.predictBlock(u8, 16, 16, pred, 16, mode, &edge, false, 1, 8);
        best = @min(best, cost.satd(source, stride, pred, 16, 16, 16) * 16 + weigh(lambda, coding.rates.i16_type[mode]));
    }
    return best;
}

/// The cost a choice starts from, above any it can weigh.
const not_weighed: u32 = 0xFFFF_FFFF;

/// The mb_qp_delta that takes the QP from `before` to `qp`: within
/// -26 to 25, the decoder adding it modulo 52 (7.4.5).
pub fn qpDelta(qp: i32, before: i32) i32 {
    return @mod(qp - before + 26, 52) - 26;
}

/// The macroblock at `coding.dec`'s place as I_PCM: reconstructed as its
/// source, recorded as the decoder records one.
pub fn pcm(coding: *const Coding) void {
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
    return switch (mode) {
        0 => edge.has_top,
        1 => edge.has_left,
        2 => true,
        else => edge.has_top and edge.has_left and edge.has_corner,
    };
}

/// Whether Intra_4x4's `mode` may be used with the samples `edge` has
/// (8.3.1.2): the ones above for vertical and the diagonals down left
/// and vertical left, the ones left for horizontal and horizontal up,
/// all three for the rest but DC.
fn allowed4(mode: u8, edge: *const prediction.Edge(u8, 4)) bool {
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
    var residual: [16]i32 = undefined;
    for (0..4) |row| {
        for (0..4) |column| {
            residual[row * 4 + column] = @as(i32, source[row * source_stride + column]) - pred[row * pred_stride + column];
        }
    }
    recon.forward4(i32, &residual, 4, coefs);
}

fn copyBlock(from: [*]const u8, from_stride: usize, to: [*]u8, to_stride: usize, width: usize, height: usize) void {
    for (0..height) |row| @memcpy(to[row * to_stride ..][0..width], from[row * from_stride ..][0..width]);
}

/// Intra_4x4 tried: each block's mode chosen and the block reconstructed
/// in place, until the cost so far reaches `limit`; the cost.
fn try4x4(coding: *const Coding, avail: *const recon.Avail, place: *const recon.Place, source: [*]const u8, lambda: u32, limit: u32) u32 {
    const d = coding.dec;
    const m = coding.mb;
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
        for (0..9) |mode_index| {
            const mode: u8 = @intCast(mode_index);
            if (!allowed4(mode, &edge)) continue;
            const pred = &coding.work.pred4[mode];
            prediction.predictNxN(u8, 4, pred, 4, mode, &edge, 8);
            const value = cost.satd4(block_source, stride, pred, 4) * 16 + weigh(lambda, if (mode == predicted) coding.rates.mode_predicted else coding.rates.mode_other);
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
    const d = coding.dec;
    const m = coding.mb;
    const stride = coding.source.stride[0];
    const pred = &coding.work.pred16[mode];
    m.kind = .i16x16;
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
    for (0..4) |mode_index| {
        const mode: u8 = @intCast(mode_index);
        const edge = &edges[0];
        const allowed = switch (mode) {
            0 => true,
            1 => edge.has_left,
            2 => edge.has_top,
            else => edge.has_top and edge.has_left and edge.has_corner,
        };
        if (!allowed) continue;
        var value: u32 = weigh(lambda, coding.rates.chroma_mode[mode]);
        for (0..2) |plane| {
            const pred = &coding.work.pred8[mode][plane];
            prediction.predictBlock(u8, 8, 8, pred, 8, chroma_as_luma[mode], &edges[plane], true, 1, 8);
            value += cost.satd(sources[plane], coding.source.stride[plane + 1], pred, 8, 8, 8) * 16;
        }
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
