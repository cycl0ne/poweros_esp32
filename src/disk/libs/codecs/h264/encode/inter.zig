// SPDX-License-Identifier: MIT
//! An inter macroblock of a P picture: its partitions and their vectors
//! chosen by cost, its prediction made by the decoder's own motion
//! compensation, its residual transformed and quantised, and its samples
//! reconstructed as the decoder will reconstruct them.
//!
//! **The choice** (`choose`). One reference picture, list 0's first.
//! The whole macroblock is searched first (motion.zig), then - where its
//! cost is at least `Coding.split_least` - its four 8x8 blocks, each
//! sub-macroblock whole; only where the four cost less than the whole
//! are 16x8 and 8x16 searched too, from the vectors found. How far this
//! goes is `Coding.shapes`, which the encoder's speed sets. Each
//! partition's vector is predicted as the decoder predicts it - the
//! neighbours' motion and the partitions before it, through ../mvpred.zig's
//! `Tab` - and a partition's cost is the SATD of its prediction plus
//! lambda times the bits of its mb_type or sub_mb_type and its vector's
//! difference (rates.zig). P_Skip's prediction is weighed beside them.
//!
//! **The coding** (`code`). The macroblock's types and vector differences
//! are put into the decoder's `Mb`, its motion derived by the decoder's
//! `mvpred.derive` and predicted into the picture as the decoder predicts
//! it (`predict`): luma from the reference's planes the search reads,
//! which hold every quarter position as the decoder's filter puts it,
//! chroma by the decoder's own filter; the residual is then coded against that prediction, as an
//! intra macroblock's is against its own, with the inter quantiser and
//! the levels not worth their bits dropped (quant.zig's `score`): an 8x8
//! block's when its four blocks score less than `keep_8x8`, all of luma
//! when the macroblock's score less than `keep_luma`. Where the picture
//! has 8x8 transforms, luma takes them when the SA8D of its residual is
//! less than the SATD, each 8x8 block's levels weighed whole. A
//! macroblock left without levels at P_Skip's vector is P_Skip; `skip`
//! makes one P_Skip whatever its residual, for a picture that must take
//! next to no bits.

const mbm = @import("../mb.zig");
const mvpred = @import("../mvpred.zig");
const recon = @import("../recon.zig");
const transform = @import("../transform.zig");
const zigzag4 = @import("../params.zig").zigzag4;
const common = @import("../common.zig");
const quant = @import("quant.zig");
const motion = @import("motion.zig");
const ve = @import("sdk").videoencode;
const intra = @import("intra.zig");
const filter = @import("../inter.zig");
const checked = common.checked;

const Samples = recon.Recon(u8);

/// What an inter macroblock is coded from and into: what an intra one is,
/// and the slice's motion and reference picture.
pub const Coding = struct {
    /// What it shares with an intra macroblock: the macroblock, the
    /// picture, the source, the levels and the QP.
    shared: *const intra.Coding,
    /// How the decoder puts the slice's macroblocks together, and derives
    /// their motion.
    rc: *const recon.Rc,
    ctx: *const mvpred.Ctx,
    /// The reference picture's luma, how hard to search it, and what the
    /// search works in.
    reference: *const motion.Reference,
    effort: *const motion.Effort,
    search: *motion.Work,
    /// The vertical range of vectors the stream's level allows, in
    /// quarter samples.
    vertical: i32,
    /// Vectors to start the searches from besides the neighbours': those
    /// of the picture before at and around the macroblock's place.
    hints: []const [2]i32,
    /// The partitions searched.
    shapes: Shapes = .all,
    /// The whole macroblock's cost under which its 8x8 blocks are not
    /// searched (0: they always are): where one vector predicts it well,
    /// the bits of four seldom pay.
    split_least: u32 = 0,
    /// Whether 8x8 transforms are weighed for its residual where the
    /// picture has them.
    eight: bool = true,
};

/// The partitions `choose` searches: the whole macroblock alone; its
/// four 8x8 blocks too, and where those are worth it its halves; or its
/// halves whatever the 8x8 blocks are worth.
pub const Shapes = enum { whole, all, every };

/// An inter macroblock's partitions and the vector of each.
pub const Choice = struct {
    shape: mbm.Shape = .p16x16,
    /// By partition: the whole's; 16x8's top and bottom; 8x16's left and
    /// right; 8x8's four in raster order.
    mv: [4][2]i32 = @splat(.{ 0, 0 }),
    /// SATD in sixteenths plus lambda times the bits of the types and the
    /// vector differences.
    cost: u32 = 0xFFFF_FFFF,
};

/// What `choose` found: the best partitions, and what P_Skip's prediction
/// costs beside them.
pub const Decision = struct {
    best: Choice,
    /// The whole macroblock's best vector, with its cost.
    whole: Choice,
    skip_mv: [2]i32,
    /// P_Skip's SATD in sixteenths: it takes no bits of its own.
    skip_cost: u32,
};

/// A partition's place and size in 4x4 blocks, and how its vector is
/// predicted: by the shape and the partition's number, as 8.4.1.3 does.
const Part = struct {
    x: u32,
    y: u32,
    w: u32,
    h: u32,
    shape: mbm.Shape,
    index: u32,
};

fn partCount(shape: mbm.Shape) usize {
    return switch (shape) {
        .p16x16 => 1,
        .p16x8, .p8x16 => 2,
        .p8x8 => 4,
    };
}

fn partOf(shape: mbm.Shape, index: u32) Part {
    const x, const y = mbm.partOrigin(shape, index);
    // A sub-macroblock of 8x8 is predicted as its first sub-partition.
    return .{ .x = x, .y = y, .w = mbm.partW(shape), .h = mbm.partH(shape), .shape = shape, .index = if (shape == .p8x8) 0 else index };
}

/// P_Skip's vector at the macroblock's place (8.4.1.1), derived by the
/// decoder. The macroblock's `Mb` is used for it.
pub fn skipVector(coding: *const Coding) [2]i32 {
    const d = coding.shared.dec;
    const m = coding.shared.mb;
    m.reset();
    m.skip = true;
    m.kind = .inter;
    m.pred = @splat(mbm.L0);
    m.ref = .{ @splat(0), @splat(-1) };
    var out: mvpred.Out = undefined;
    // P macroblocks have no direct prediction, the one way derive fails.
    mvpred.derive(coding.ctx, d, m, &out) catch unreachable;
    return out.mv[0][0];
}

/// A partition's search, with its vector predicted from `tab`.
fn searchOf(coding: *const Coding, tab: *const mvpred.Tab, part: Part) motion.Search {
    const d = coding.shared.dec;
    const source = coding.shared.source;
    const stride = source.stride[0];
    const x: i32 = @intCast(d.mb_x * 16 + part.x * 4);
    const y: i32 = @intCast(d.mb_y * 16 + part.y * 4);
    const width = part.w * 4;
    const height = part.h * 4;
    const limits = motion.bounds(x, y, width, height, coding.reference.width, coding.reference.height, coding.vertical);
    return .{
        .veb = coding.shared.veb,
        .reference = coding.reference,
        .source = source.planes[0] + @as(usize, @intCast(y)) * stride + @as(usize, @intCast(x)),
        .stride = stride,
        .x = x,
        .y = y,
        .width = width,
        .height = height,
        .predicted = tab.pred(0, 0, @intCast(part.x), @intCast(part.y), @intCast(part.w), part.shape, part.index),
        .lambda = coding.shared.lambda,
        .rates = coding.shared.rates,
        .least = limits.least,
        .most = limits.most,
        .effort = coding.effort,
        .work = coding.search,
    };
}

/// The vectors to start from: what is given, and the neighbours'.
const Candidates = struct {
    list: [16][2]i32 = undefined,
    count: usize = 0,

    fn add(candidates: *Candidates, mv: [2]i32) void {
        for (candidates.list[0..candidates.count]) |known| {
            if (known[0] == mv[0] and known[1] == mv[1]) return;
        }
        if (candidates.count == candidates.list.len) return;
        candidates.list[candidates.count] = mv;
        candidates.count += 1;
    }

    fn addCell(candidates: *Candidates, cell: mvpred.Cell) void {
        if (cell.ref >= 0) candidates.add(cell.mv);
    }

    fn slice(candidates: *const Candidates) []const [2]i32 {
        return candidates.list[0..candidates.count];
    }
};

/// The partitions of `shape` searched in order, each from `start` and
/// the vectors `extra` gives for it; the choice.
fn searchShape(coding: *const Coding, base: *const mvpred.Tab, shape: mbm.Shape, start: *const Candidates, extra: *const [4][2]i32) Choice {
    var tab = base.*;
    var choice: Choice = .{ .shape = shape, .cost = intra.weigh(coding.shared.lambda, coding.shared.rates.p_type[@intFromEnum(shape)]) };
    for (0..partCount(shape)) |index| {
        const part = partOf(shape, @intCast(index));
        const search = searchOf(coding, &tab, part);
        var candidates = start.*;
        candidates.add(extra[index]);
        const found = motion.find(&search, candidates.slice());
        choice.mv[index] = found.mv;
        choice.cost +|= found.cost;
        tab.fill(0, part.x, part.y, part.w, part.h, .{ .ref = 0, .mv = found.mv });
    }
    return choice;
}

/// The macroblock's partitions and vectors chosen by cost, with P_Skip's
/// prediction weighed.
pub fn choose(coding: *const Coding, skip_mv: [2]i32) Decision {
    const d = coding.shared.dec;
    var tab: mvpred.Tab = .{};
    mvpred.neighbourTab(d, &tab);
    var start: Candidates = .{};
    start.add(.{ 0, 0 });
    start.add(skip_mv);
    start.addCell(tab.get(0, -1, 0));
    start.addCell(tab.get(0, 0, -1));
    start.addCell(tab.get(0, 4, -1));
    start.addCell(tab.get(0, -1, -1));
    for (coding.hints) |hint| start.add(hint);

    const none: [4][2]i32 = @splat(.{ 0, 0 });
    const whole = searchShape(coding, &tab, .p16x16, &start, &none);
    const skip_search = searchOf(coding, &tab, partOf(.p16x16, 0));
    var decision: Decision = .{
        .best = whole,
        .whole = whole,
        .skip_mv = skip_mv,
        .skip_cost = motion.distortion(&skip_search, skip_mv),
    };
    // The four 8x8 blocks, from the whole's vector; and where they are
    // worth it, the halves from theirs.
    const around: [4][2]i32 = @splat(whole.mv[0]);
    if (coding.shapes == .whole or whole.cost < coding.split_least) return decision;
    const quarters = searchShape(coding, &tab, .p8x8, &start, &around);
    if (quarters.cost < whole.cost) {
        decision.best = quarters;
    } else if (coding.shapes != .every) {
        return decision;
    }
    const rows: [4][2]i32 = .{ quarters.mv[0], quarters.mv[2], .{ 0, 0 }, .{ 0, 0 } };
    const halves_across = searchShape(coding, &tab, .p16x8, &start, &rows);
    if (halves_across.cost < decision.best.cost) decision.best = halves_across;
    const columns: [4][2]i32 = .{ quarters.mv[0], quarters.mv[1], .{ 0, 0 }, .{ 0, 0 } };
    const halves_down = searchShape(coding, &tab, .p8x16, &start, &columns);
    if (halves_down.cost < decision.best.cost) decision.best = halves_down;
    return decision;
}

/// The whole macroblock at one vector: what P_Skip is coded as, and
/// tried as.
pub fn wholeAt(mv: [2]i32) Choice {
    return .{ .shape = .p16x16, .mv = .{ mv, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } } };
}

/// The macroblock coded as `choice` and reconstructed, its motion as the
/// decoder derives it into `out`. Without levels its QP is the one
/// before, which it then carries without an mb_qp_delta.
pub fn code(coding: *const Coding, choice: *const Choice, out: *mvpred.Out) void {
    const mb_coding = coding.shared;
    const d = mb_coding.dec;
    const m = mb_coding.mb;
    m.reset();
    m.kind = .inter;
    m.shape = choice.shape;
    m.pred = @splat(mbm.L0);
    m.ref = .{ @splat(0), @splat(-1) };
    m.qp = mb_coding.qp;
    m.qp_delta = intra.qpDelta(mb_coding.qp, d.qp);
    var tab: mvpred.Tab = .{};
    mvpred.neighbourTab(d, &tab);
    for (0..partCount(choice.shape)) |index| {
        const part = partOf(choice.shape, @intCast(index));
        const predicted = tab.pred(0, 0, @intCast(part.x), @intCast(part.y), @intCast(part.w), part.shape, part.index);
        const mv = choice.mv[index];
        for (part.y..part.y + part.h) |y| {
            for (part.x..part.x + part.w) |x| m.mvd[0][y * 4 + x] = .{ mv[0] - predicted[0], mv[1] - predicted[1] };
        }
        tab.fill(0, part.x, part.y, part.w, part.h, .{ .ref = 0, .mv = mv });
    }
    mvpred.derive(coding.ctx, d, m, out) catch unreachable;
    // The prediction, into the picture: the macroblock has no levels yet.
    predict(coding, out);

    const place = recon.place(d, mb_coding.store, 0, 16, 16);
    const dst = Samples.ptr(mb_coding.store.planes[0], &place, 0, 0);
    const stride = mb_coding.source.stride[0];
    const source = mb_coding.source.planes[0] + @as(usize, d.mb_y) * 16 * stride + @as(usize, d.mb_x) * 16;
    const quantiser = quant.Quant.inter(mb_coding.qp);
    const veb = mb_coding.veb;
    if (d.pps.transform_8x8 and coding.eight and veb.BlockDistortion(ve.VEDIST_SATD8, source, stride, dst, place.row, 16, 16) < veb.BlockDistortion(ve.VEDIST_SATD4, source, stride, dst, place.row, 16, 16)) {
        luma8x8(coding, &quantiser, source, stride, dst, place.row);
        return;
    }
    const levels = &mb_coding.levels.luma;
    var worth: [16]u32 = @splat(0);
    for (0..16) |raster| {
        const bx = raster & 3;
        const by = raster >> 2;
        var coefs: [16]i32 = undefined;
        intra.forward(source + by * 4 * stride + bx * 4, stride, dst + by * 4 * place.row + bx * 4, place.row, &coefs);
        const count = quant.block4(&quantiser, &coefs, 0, &levels[raster]);
        m.nnz[raster] = @intCast(count);
        if (count != 0) worth[raster] = quant.score(&levels[raster]);
    }
    var total: u32 = 0;
    var kept: [4]bool = undefined;
    for (0..4) |b8| {
        var block_worth: u32 = 0;
        for (0..4) |block| block_worth += worth[common.blk_raster[b8 * 4 + block]];
        kept[b8] = block_worth >= quant.keep_8x8;
        if (kept[b8]) total += block_worth;
    }
    var cbp: u8 = 0;
    for (0..4) |b8| {
        const keep = kept[b8] and total >= quant.keep_luma;
        for (0..4) |block| {
            const raster = common.blk_raster[b8 * 4 + block];
            if (!keep) m.nnz[raster] = 0;
            if (m.nnz[raster] != 0) cbp |= @as(u8, 1) << @intCast(b8);
        }
    }
    m.cbp = cbp | intra.chromaResidual(mb_coding) << 4;

    const scale = &mb_coding.scales.s4[mbm.list4(d, m, 0)][@intCast(@mod(mb_coding.qp, 6))];
    for (0..16) |raster| {
        if (m.nnz[raster] == 0) continue;
        var scaled: [16]i32 = @splat(0);
        for (0..16) |at| scaled[zigzag4[at]] = levels[raster][at];
        transform.scale4(&scaled, scale, mb_coding.qp, false);
        transform.idct4Add(u8, dst + (raster >> 2) * 4 * place.row + (raster & 3) * 4, place.row, &scaled, 255);
    }
    if (m.cbp == 0) {
        m.qp = d.qp;
        m.qp_delta = 0;
    }
}

/// The rest of `code` with 8x8 transforms: each 8x8 block of luma's
/// residual against the prediction at `dst` quantised and weighed whole,
/// chroma's coded, the blocks kept reconstructed. A macroblock whose
/// luma keeps no levels has no transform_size_8x8_flag, and is taken as
/// one of 4x4 transforms, as the decoder takes it.
fn luma8x8(coding: *const Coding, quantiser: *const quant.Quant, source: [*]const u8, stride: usize, dst: [*]u8, row: usize) void {
    const mb_coding = coding.shared;
    const d = mb_coding.dec;
    const m = mb_coding.mb;
    m.t8x8 = true;
    const levels = &mb_coding.levels.luma8;
    var counts: [4]u32 = undefined;
    var worth: [4]u32 = @splat(0);
    var total: u32 = 0;
    for (0..4) |b8| {
        const offset = (b8 >> 1) * 8 * stride + (b8 & 1) * 8;
        const pred_offset = (b8 >> 1) * 8 * row + (b8 & 1) * 8;
        counts[b8] = intra.quantise8x8(quantiser, source + offset, stride, dst + pred_offset, row, &levels[b8]);
        if (counts[b8] != 0) worth[b8] = quant.score(&levels[b8]);
        if (worth[b8] >= quant.keep_8x8) total += worth[b8];
    }
    var cbp: u8 = 0;
    for (0..4) |b8| {
        if (worth[b8] < quant.keep_8x8 or total < quant.keep_luma) counts[b8] = 0;
        intra.spread8x8(mb_coding, b8, counts[b8]);
        if (counts[b8] != 0) cbp |= @as(u8, 1) << @intCast(b8);
    }
    m.cbp = cbp | intra.chromaResidual(mb_coding) << 4;
    if (cbp == 0) m.t8x8 = false;
    const scale = &mb_coding.scales.s8[mbm.list8(d, m, 0)][@intCast(@mod(mb_coding.qp, 6))];
    for (0..4) |b8| {
        if (counts[b8] == 0) continue;
        intra.reconstruct8x8(&levels[b8], scale, mb_coding.qp, dst + (b8 >> 1) * 8 * row + (b8 & 1) * 8, row);
    }
    if (m.cbp == 0) {
        m.qp = d.qp;
        m.qp_delta = 0;
    }
}

/// The macroblock made P_Skip whatever its residual would be: the
/// prediction at P_Skip's vector, nothing coded. For a picture that must
/// take next to no bits.
pub fn skip(coding: *const Coding, out: *mvpred.Out) void {
    const mb_coding = coding.shared;
    const d = mb_coding.dec;
    const m = mb_coding.mb;
    m.reset();
    m.kind = .inter;
    m.shape = .p16x16;
    m.skip = true;
    m.pred = @splat(mbm.L0);
    m.ref = .{ @splat(0), @splat(-1) };
    m.qp = d.qp;
    m.qp_delta = 0;
    mvpred.derive(coding.ctx, d, m, out) catch unreachable;
    predict(coding, out);
}

/// The prediction of the macroblock moved as `motion_field` says - list
/// 0's first picture, no weighting - into the picture, as the decoder's
/// `Recon.mb` makes it: the largest blocks of one vector, the whole, each
/// 8x8 block or each 4x4 one; luma from the reference's planes
/// (`motion.predict`), chroma by the decoder's filter.
fn predict(coding: *const Coding, motion_field: *const mvpred.Out) void {
    @setRuntimeSafety(checked);
    const cells = &motion_field.mv[0];
    var whole = true;
    for (cells[1..]) |cell| whole = whole and cell[0] == cells[0][0] and cell[1] == cells[0][1];
    if (whole) return predictBlock(coding, cells[0], 0, 0, 4, 4);
    for (0..4) |b8| {
        const x: u32 = @intCast((b8 & 1) * 2);
        const y: u32 = @intCast((b8 >> 1) * 2);
        const first = cells[y * 4 + x];
        var same = true;
        for ([3]u32{ 1, 4, 5 }) |offset| {
            const cell = cells[y * 4 + x + offset];
            same = same and cell[0] == first[0] and cell[1] == first[1];
        }
        if (same) {
            predictBlock(coding, first, x, y, 2, 2);
        } else {
            for ([4]u32{ 0, 1, 4, 5 }) |offset| {
                const cell_index = y * 4 + x + offset;
                predictBlock(coding, cells[cell_index], cell_index & 3, cell_index >> 2, 1, 1);
            }
        }
    }
}

/// The prediction of the 4x4 blocks (`x`, `y`) to (`x + w`, `y + h`) of
/// the macroblock, moved by `mv`, into the picture.
fn predictBlock(coding: *const Coding, mv: [2]i32, x: u32, y: u32, w: u32, h: u32) void {
    @setRuntimeSafety(checked);
    const mb_coding = coding.shared;
    const d = mb_coding.dec;
    const store = mb_coding.store;
    const left: i32 = @intCast(16 * d.mb_x + 4 * x);
    const top: i32 = @intCast(16 * d.mb_y + 4 * y);
    const luma_place = recon.place(d, store, 0, 16, 16);
    const luma = Samples.ptr(store.planes[0], &luma_place, x * 4, y * 4);
    const samples, const stride = motion.predict(coding.reference, coding.search, left, top, mv, w * 4, h * 4);
    for (0..h * 4) |row| @memcpy(luma[row * luma_place.row ..][0 .. w * 4], samples[row * stride ..][0 .. w * 4]);
    // Chroma: an eighth of a sample's vector, half the block.
    const reference = coding.ctx.lists[0][0].store.?;
    const scratch = coding.rc.scratch;
    for (1..3) |plane_index| {
        const plane: filter.Plane(u8) = .{
            .data = reference.planes[plane_index],
            .stride = reference.stride[plane_index],
            .width = @intCast(reference.width[plane_index]),
            .height = @intCast(reference.height[plane_index]),
        };
        const buffer = &scratch.pred[0][plane_index];
        filter.chroma(u8, &scratch.inter, plane, @divTrunc(left, 2) + (mv[0] >> 3), @divTrunc(top, 2) + (mv[1] >> 3), @intCast(mv[0] & 7), @intCast(mv[1] & 7), w * 2, h * 2, buffer, 16);
        const chroma_place = recon.place(d, store, plane_index, 8, d.mbh_c);
        filter.put1(u8, Samples.ptr(store.planes[plane_index], &chroma_place, x * 2, y * 2), chroma_place.row, buffer, 16, w * 2, h * 2);
    }
}

/// Whether the macroblock just coded as `choice` is P_Skip: no levels,
/// and the whole at P_Skip's vector. It is then made one: its vector
/// differences are not sent.
pub fn becomeSkip(coding: *const Coding, choice: *const Choice, skip_mv: [2]i32) bool {
    const m = coding.shared.mb;
    if (m.cbp != 0 or choice.shape != .p16x16) return false;
    if (choice.mv[0][0] != skip_mv[0] or choice.mv[0][1] != skip_mv[1]) return false;
    m.skip = true;
    m.mvd = @splat(@splat(.{ 0, 0 }));
    return true;
}
