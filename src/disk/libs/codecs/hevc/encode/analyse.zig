// SPDX-License-Identifier: MIT
//! A CTU's coding decided and reconstructed: its quadtree, each coding
//! unit's prediction and transform tree, and the levels of its blocks.
//!
//! **Each node** of the quadtree, from the CTU's 32x32 down to 8x8, is
//! first coded whole - as each of a few candidates, the best kept - and
//! then, unless the whole is plainly good enough, as four nodes a level
//! down; the cheaper of the two stays. A candidate is coded through and
//! through: predicted, its residual transformed and quantised, the
//! levels scaled and transformed back and added - by the decoder's own
//! functions (../ctu.zig), so that the picture holds what a decoder
//! makes of it - and its records (`Info`) filled in as the decoder fills
//! them. Then its bits are counted by the CABAC estimate, with the
//! contexts as the slice's coding will have them at that point, and its
//! cost is J = SSE + lambda * bits (cost.zig). The distortions are
//! videoencode.library's. The best candidate's
//! samples, records, levels and contexts are kept aside (`Kept`) while
//! the others and the four nodes below are tried, and put back if it
//! wins.
//!
//! **The candidates.** Intra: the 35 luma modes looked at roughly - SATD
//! of the prediction plus the mode's bits, over planar, DC, every fourth
//! angle and the most probable modes, then the angles beside the best
//! two - and the best one to three coded, each with its transform tree
//! whole and, at 16x16 and up, split once; the chroma mode chosen by the
//! SATD of its prediction. An 8x8 unit is tried as four 4x4 prediction
//! blocks as well, each block's mode chosen as it is coded. Inter (P
//! slices): the merge candidates looked at by SATD and the best coded as
//! a skip - the prediction alone - and with a residual; the vector found
//! by the motion search (motion.zig), from the predictors, the merge
//! candidates and the larger unit's vector, coded with its residual;
//! but for the fast preset the unit cut in two as well, across (2NxN)
//! and down (Nx2N), each half searched from its own predictors and the
//! whole unit's vector, or merged where a merge candidate is cheaper;
//! intra too where its rough cost is below the inter one's - always for
//! the slow preset, and an 8x8 unit's four 4x4 blocks always. A merged
//! 2Nx2N unit whose residual quantises to nothing is a skip, as the
//! syntax wants.
//!
//! The levels are dead-zone rounded (transform.zig); every block is
//! coded at the CTU's QP.

const cabac = @import("../cabac.zig");
const ctu = @import("../ctu.zig");
const picture = @import("../picture.zig");
const intra = @import("../intra.zig");
const mvpred = @import("../mvpred.zig");
const syntax = @import("syntax.zig");
const encabac = @import("cabac.zig");
const transform = @import("transform.zig");
const cost = @import("cost.zig");
const motion = @import("motion.zig");
const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;

const Dec = ctu.Decode(u8);
const MvField = picture.MvField;
const Estimate = encabac.Estimate;

/// How hard the encoder looks: the intra modes coded whole, the
/// transform tree split tried, the quadtree's split tried below a skip.
pub const Preset = enum { fast, medium, slow };

/// The picture being coded, padded to its coded size.
pub const Source = struct {
    planes: [3][*]const u8,
    stride: [3]usize,
};

/// The largest coding unit's samples, levels and records.
const unit_samples = 32 * 32 + 2 * 16 * 16;

/// A coding unit as it was coded, kept while others are tried.
const Kept = struct {
    cost: f64 = 0,
    samples: [unit_samples]u8 = undefined,
    cus: [16]picture.Cu = undefined,
    modes: [64]u8 = undefined,
    mvf: [64]MvField = undefined,
    bs: [64]u8 = undefined,
    unit: syntax.Cu = undefined,
    levels: [unit_samples]i16 = undefined,
    level_len: usize = 0,
    ctx: cabac.Contexts = undefined,
    delta_coded: bool = false,
    /// The unit's inter vector, for the units inside it to start from.
    mv: ?[2]i32 = null,
};

/// What the decisions work in, made once with the encoder.
pub const Work = struct {
    entry: [4]cabac.Contexts = undefined,
    kept: [4]Kept = @splat(.{}),
    raw: intra.Line = undefined,
    prediction: [32 * 32]u8 = undefined,
    residual: [32 * 32]i32 = undefined,
    coeff: [32 * 32]i32 = undefined,
    quantised: [32 * 32]i32 = undefined,
    forward: [32 * 32]i32 = undefined,
    scratch: motion.Scratch = .{},
};

/// The coding of a picture's CTUs.
pub const Analysis = struct {
    st: *ctu.State,
    source: Source,
    /// The reference's planes for the motion search (P slices).
    reference: ?*const motion.Reference,
    units: []syntax.Cu,
    unit_count: usize = 0,
    levels: []i16,
    level_count: usize = 0,
    /// The contexts as the slice's coding has them at this point.
    ctx: cabac.Contexts = undefined,
    /// The quantization group's cu_qp_delta: written, and its value.
    delta_coded: bool = false,
    delta: i32 = 0,
    /// The CTU's QP, and what bits cost.
    qp: i32,
    lambda: f64,
    rough: u32,
    preset: Preset,
    work: *Work,
    p_slice: bool,
    /// What the distortions are measured by, and what a CABAC bin costs
    /// (cabac.zig's `Estimate`).
    veb: *VideoEncodeBase,
    bin_costs: *const [128]u32,

    /// CTU `rs` decided, reconstructed and its units appended.
    pub fn codeCtu(a: *Analysis, rs: u32) void {
        const info = a.st.info;
        const x0 = (rs % info.wctb) << info.log2_ctb;
        const y0 = (rs / info.wctb) << info.log2_ctb;
        info.ctb_slice[rs] = a.st.slice_idx;
        a.delta_coded = false;
        _ = a.decide(x0, y0, info.log2_ctb, 0, null);
        Dec.keepLastLine(a.st, rs);
    }

    // --- the quadtree --------------------------------------------------------

    /// A node of the quadtree decided and coded; its cost.
    fn decide(a: *Analysis, x0: u32, y0: u32, log2: u3, depth: u8, hint: ?[2]i32) f64 {
        const sps = a.st.sps;
        const size = @as(u32, 1) << log2;
        const inside = x0 + size <= sps.width and y0 + size <= sps.height;
        const can_split = log2 > sps.log2_min_cb;
        const flag_coded = inside and can_split;
        a.work.entry[depth] = a.ctx;
        const unit_start = a.unit_count;
        const level_start = a.level_count;
        const delta_start = a.delta_coded;
        const kept = &a.work.kept[depth];
        kept.cost = inf;
        kept.mv = null;
        if (inside) {
            var node: Node = .{ .x = x0, .y = y0, .log2 = log2, .depth = depth, .base_ctx = a.work.entry[depth], .level_start = level_start, .delta_coded = delta_start, .kept = kept };
            if (flag_coded) node.split_bits = a.flagBits(&node.base_ctx, x0, y0, depth, false);
            a.candidates(&node, hint);
        }
        if (can_split and (!inside or a.splitWorthTrying(kept))) {
            a.ctx = a.work.entry[depth];
            a.unit_count = unit_start;
            a.level_count = level_start;
            a.delta_coded = delta_start;
            var total: f64 = 0;
            if (flag_coded) total = a.bitsCost(a.flagBits(&a.ctx, x0, y0, depth, true));
            const half = size >> 1;
            const child_hint = kept.mv orelse hint;
            var abandoned = false;
            for (0..4) |k| {
                const x = x0 + @as(u32, @intCast(k & 1)) * half;
                const y = y0 + @as(u32, @intCast(k >> 1)) * half;
                if (x >= sps.width or y >= sps.height) continue;
                total += a.decide(x, y, log2 - 1, depth + 1, child_hint);
                if (total >= kept.cost) {
                    abandoned = true;
                    break;
                }
            }
            if (!abandoned and total < kept.cost) return total;
        }
        a.unit_count = unit_start;
        a.restore(kept, x0, y0, log2, level_start);
        return kept.cost;
    }

    fn splitWorthTrying(a: *const Analysis, kept: *const Kept) bool {
        if (a.preset == .slow) return true;
        return !(a.p_slice and kept.unit.kind == .skip);
    }

    /// The bits of a split_cu_flag of `split` with the contexts `ctx`,
    /// which it moves on.
    fn flagBits(a: *Analysis, ctx: *cabac.Contexts, x0: u32, y0: u32, depth: u8, split: bool) u64 {
        var estimate: Estimate = .{ .costs = a.bin_costs };
        var writer = syntax.Writer(Estimate){ .sink = &estimate, .ctx = ctx, .st = a.st, .levels = a.levels };
        writer.splitFlag(x0, y0, depth, split);
        return estimate.bits;
    }

    fn bitsCost(a: *const Analysis, bits: u64) f64 {
        return a.lambda * @as(f64, @floatFromInt(bits)) / @as(f64, @floatFromInt(encabac.one_bit));
    }

    // --- candidates ---------------------------------------------------------

    /// A node coded whole, its candidates tried and the best kept.
    fn candidates(a: *Analysis, node: *Node, hint: ?[2]i32) void {
        var inter_rough: u32 = ~@as(u32, 0);
        if (a.p_slice) {
            inter_rough = a.interCandidates(node, hint);
            if (a.preset != .fast and node.kept.unit.kind != .skip) a.halfCandidates(node, node.kept.mv.?);
        }
        const mpm = Dec.mpm(a.st, node.x, node.y);
        var modes: [3]u8 = undefined;
        const wanted: usize = switch (a.preset) {
            .fast => 1,
            .medium => 2,
            .slow => 3,
        };
        const rough = a.roughModes(node.x, node.y, node.log2, mpm, modes[0..wanted]);
        if (a.p_slice and a.preset != .slow and rough.cost >= inter_rough) return;
        for (modes[0..rough.count], 0..) |mode, index| {
            var plan: Plan = .{ .kind = .intra, .luma_modes = @splat(mode) };
            _ = a.attempt(node, &plan);
            const split_too = node.log2 >= 4 and (a.preset == .slow or (a.preset == .medium and index == 0));
            if (split_too) {
                plan.tu_split = true;
                _ = a.attempt(node, &plan);
            }
        }
        if (node.log2 == a.st.sps.log2_min_cb) {
            var plan: Plan = .{ .kind = .intra, .part = .pNxN, .search_modes = true, .tu_split = true };
            _ = a.attempt(node, &plan);
        }
    }

    /// The inter candidates of a node: merges and the searched vector;
    /// the least rough cost (SATD and bits) among them.
    fn interCandidates(a: *Analysis, node: *Node, hint: ?[2]i32) u32 {
        const st = a.st;
        const ref = a.reference.?;
        const n = @as(u32, 1) << node.log2;
        const pu: mvpred.Pu = .{ .xcb = node.x, .ycb = node.y, .ncbs = n, .x = node.x, .y = node.y, .w = n, .h = n, .part_idx = 0, .part = .p2Nx2N };
        const mc = Dec.mvContext(st);
        const ref_id = st.lists.refs[0][0].id;
        var block: motion.Block = .{
            .source = a.source.planes[0] + node.y * a.source.stride[0] + node.x,
            .source_stride = a.source.stride[0],
            .x = node.x,
            .y = node.y,
            .w = n,
            .h = n,
            .predictors = undefined,
            .lambda = a.rough,
            .exact = a.preset == .slow,
        };
        for (0..2) |flag| {
            const predictor = mvpred.amvp(&mc, &pu, 0, 0, @intCast(flag));
            block.predictors[flag] = .{ predictor[0], predictor[1] };
        }
        // The merge candidates by SATD, the same vector once.
        var starts: [motion.most_starts][2]i32 = undefined;
        var start_count: usize = 0;
        var best_merge: [2]?u8 = .{ null, null };
        var best_rough: [2]u32 = .{ ~@as(u32, 0), ~@as(u32, 0) };
        var merged: [5]MvField = undefined;
        const most = st.hdr.max_num_merge_cand;
        for (0..most) |idx| {
            var field = mvpred.merge(&mc, &pu, @intCast(idx));
            field.ref_id[0] = ref_id;
            merged[idx] = field;
            var repeated = false;
            for (merged[0..idx]) |earlier| {
                if (earlier.same(field)) repeated = true;
            }
            if (repeated or !field.uses(0)) continue;
            const mv = [2]i32{ field.mv[0][0], field.mv[0][1] };
            if (!motion.fits(ref, &block, mv)) continue;
            starts[start_count] = mv;
            start_count += 1;
            const rough = motion.distortionAt(a.veb, ref, &block, mv, &a.work.scratch) + ((a.rough * (@as(u32, @intCast(idx)) + 2)) >> 8);
            if (rough < best_rough[0]) {
                best_rough[1] = best_rough[0];
                best_merge[1] = best_merge[0];
                best_rough[0] = rough;
                best_merge[0] = @intCast(idx);
            } else if (rough < best_rough[1]) {
                best_rough[1] = rough;
                best_merge[1] = @intCast(idx);
            }
        }
        const merges: usize = if (a.preset == .slow) 2 else 1;
        for (best_merge[0..merges]) |maybe| {
            const idx = maybe orelse continue;
            var plan: Plan = .{ .kind = .skip, .fields = .{ merged[idx], .{} }, .pus = .{ .{ .merge = true, .merge_idx = idx }, .{} } };
            _ = a.attempt(node, &plan);
            plan.kind = .inter;
            _ = a.attempt(node, &plan);
        }
        // The searched vector.
        for (block.predictors) |predictor| {
            starts[start_count] = predictor;
            start_count += 1;
        }
        if (hint) |mv| {
            starts[start_count] = mv;
            start_count += 1;
        }
        const found = motion.search(a.veb, ref, &block, starts[0..start_count], 32, &a.work.scratch);
        var flag: u1 = 0;
        const bits0 = cost.mvdBits(found.mv[0] - block.predictors[0][0]) + cost.mvdBits(found.mv[1] - block.predictors[0][1]);
        const bits1 = cost.mvdBits(found.mv[0] - block.predictors[1][0]) + cost.mvdBits(found.mv[1] - block.predictors[1][1]);
        if (bits1 < bits0) flag = 1;
        const field: MvField = .{ .mv = .{ .{ @intCast(found.mv[0]), @intCast(found.mv[1]) }, .{ 0, 0 } }, .ref_idx = .{ 0, -1 }, .ref_id = .{ ref_id, 0xff } };
        const mvd = [2]i32{ found.mv[0] - block.predictors[flag][0], found.mv[1] - block.predictors[flag][1] };
        var plan: Plan = .{ .kind = .inter, .fields = .{ field, .{} }, .pus = .{ .{ .mvd = mvd, .mvp_flag = flag }, .{} } };
        _ = a.attempt(node, &plan);
        if (a.preset == .slow and node.log2 >= 4) {
            plan.tu_split = true;
            _ = a.attempt(node, &plan);
        }
        node.kept.mv = found.mv;
        return @min(found.cost, best_rough[0]);
    }

    /// The unit cut in two across and down, each half's motion searched -
    /// from its predictors and the whole unit's vector `whole` - or
    /// merged, whichever costs less by SATD and bits.
    fn halfCandidates(a: *Analysis, node: *Node, whole: [2]i32) void {
        const st = a.st;
        const info = st.info;
        const ref = a.reference.?;
        const n = @as(u32, 1) << node.log2;
        const stride = a.source.stride[0];
        const mc = Dec.mvContext(st);
        const ref_id = st.lists.refs[0][0].id;
        const most = st.hdr.max_num_merge_cand;
        // The unit recorded as an inter unit's, for the second half's
        // derivations to see the first half.
        Dec.fillCu(st, node.x, node.y, n, .{ .depth = node.depth, .flags = 0, .qp = @intCast(a.qp) });
        for ([_]syntax.Part{ .p2NxN, .pNx2N }) |part| {
            var plan: Plan = .{ .kind = .inter, .part = part };
            for (0..2) |k| {
                const pb = partBlock(node.x, node.y, n, part, k);
                const pu: mvpred.Pu = .{ .xcb = node.x, .ycb = node.y, .ncbs = n, .x = pb.x, .y = pb.y, .w = pb.w, .h = pb.h, .part_idx = @intCast(k), .part = part };
                var block: motion.Block = .{
                    .source = a.source.planes[0] + pb.y * stride + pb.x,
                    .source_stride = stride,
                    .x = pb.x,
                    .y = pb.y,
                    .w = pb.w,
                    .h = pb.h,
                    .predictors = undefined,
                    .lambda = a.rough,
                    .exact = a.preset == .slow,
                };
                for (0..2) |flag| {
                    const predictor = mvpred.amvp(&mc, &pu, 0, 0, @intCast(flag));
                    block.predictors[flag] = .{ predictor[0], predictor[1] };
                }
                const starts = [3][2]i32{ whole, block.predictors[0], block.predictors[1] };
                const found = motion.search(a.veb, ref, &block, &starts, 16, &a.work.scratch);
                const bits0 = cost.mvdBits(found.mv[0] - block.predictors[0][0]) + cost.mvdBits(found.mv[1] - block.predictors[0][1]);
                const bits1 = cost.mvdBits(found.mv[0] - block.predictors[1][0]) + cost.mvdBits(found.mv[1] - block.predictors[1][1]);
                const flag: u1 = @intFromBool(bits1 < bits0);
                var field: MvField = .{ .mv = .{ .{ @intCast(found.mv[0]), @intCast(found.mv[1]) }, .{ 0, 0 } }, .ref_idx = .{ 0, -1 }, .ref_id = .{ ref_id, 0xff } };
                var pu_syntax: syntax.Pu = .{ .mvd = .{ found.mv[0] - block.predictors[flag][0], found.mv[1] - block.predictors[flag][1] }, .mvp_flag = flag };
                var least = found.cost;
                for (0..most) |idx| {
                    var candidate = mvpred.merge(&mc, &pu, @intCast(idx));
                    if (!candidate.uses(0)) continue;
                    candidate.ref_id[0] = ref_id;
                    const mv = [2]i32{ candidate.mv[0][0], candidate.mv[0][1] };
                    if (!motion.fits(ref, &block, mv)) continue;
                    const value = motion.distortionAt(a.veb, ref, &block, mv, &a.work.scratch) + ((a.rough * (@as(u32, @intCast(idx)) + 2)) >> 8);
                    if (value < least) {
                        least = value;
                        field = candidate;
                        pu_syntax = .{ .merge = true, .merge_idx = @intCast(idx) };
                    }
                }
                plan.fields[k] = field;
                plan.pus[k] = pu_syntax;
                // The half's motion where the other half's derivations read
                // it.
                var yy = pb.y;
                while (yy < pb.y + pb.h) : (yy += 4) @memset(info.mvf[info.at4(pb.x, yy)..][0 .. pb.w >> 2], field);
            }
            _ = a.attempt(node, &plan);
        }
    }

    /// The best `out.len` luma modes of the block at (x, y) by their rough
    /// cost: how many, and the least cost.
    fn roughModes(a: *Analysis, x: u32, y: u32, log2: u3, mpm: [3]u8, out: []u8) struct { count: usize, cost: u32 } {
        const st = a.st;
        Dec.intraLine(st, 0, x, y, log2);
        a.work.raw = st.line;
        var ranked: Ranked = .{};
        const first = [_]u8{ 0, 1, 2, 6, 10, 14, 18, 22, 26, 30, 34 };
        var tried: u64 = 0;
        for (first) |mode| a.rankMode(&ranked, &tried, x, y, log2, mode, mpm);
        for (mpm) |mode| a.rankMode(&ranked, &tried, x, y, log2, mode, mpm);
        // The angles beside the best two, two apart, then one.
        for ([_]u8{ 2, 1 }) |step| {
            var around: [2]u8 = .{ 0, 0 };
            var count: usize = 0;
            for (ranked.modes[0..ranked.count]) |mode| {
                if (mode >= 2 and count < 2) {
                    around[count] = mode;
                    count += 1;
                }
            }
            for (around[0..count]) |mode| {
                if (mode >= 2 + step) a.rankMode(&ranked, &tried, x, y, log2, mode - step, mpm);
                if (mode + step <= 34) a.rankMode(&ranked, &tried, x, y, log2, mode + step, mpm);
            }
        }
        const count = @min(out.len, ranked.count);
        @memcpy(out[0..count], ranked.modes[0..count]);
        return .{ .count = count, .cost = ranked.costs[0] };
    }

    fn rankMode(a: *Analysis, ranked: *Ranked, tried: *u64, x: u32, y: u32, log2: u3, mode: u8, mpm: [3]u8) void {
        const bit = @as(u64, 1) << @intCast(mode);
        if (tried.* & bit != 0) return;
        tried.* |= bit;
        const n = @as(u32, 1) << log2;
        a.predictLuma(log2, mode, &a.work.prediction, n);
        const source = a.source.planes[0] + y * a.source.stride[0] + x;
        const bits: u32 = if (mode == mpm[0]) 2 else if (mode == mpm[1] or mode == mpm[2]) 3 else 6;
        const value = a.veb.BlockDistortion(ve.VEDIST_SATD, source, a.source.stride[0], &a.work.prediction, n, n, n) + ((a.rough * bits) >> 8);
        ranked.add(mode, value);
    }

    /// The luma prediction of `mode` from the neighbours in `work.raw`.
    fn predictLuma(a: *Analysis, log2: u3, mode: u8, dst: [*]u8, stride: usize) void {
        const sps = a.st.sps;
        var line = a.work.raw;
        if (!sps.intra_smoothing_disabled) intra.smooth(&line, log2, mode, sps.strong_intra_smoothing, 8);
        intra.predict(u8, &line, log2, mode, true, false, 8, dst, stride);
    }

    /// intra_chroma_pred_mode of a unit whose chroma block is at (xc, yc)
    /// of 1 << `log2c`, its luma mode `luma`: by the SATD of the two
    /// chroma predictions and the bits.
    fn chooseChroma(a: *Analysis, xc: u32, yc: u32, log2c: u3, luma: u8) struct { code: u8, mode: u8 } {
        if (a.preset == .fast) return .{ .code = 4, .mode = luma };
        const st = a.st;
        const n = @as(u32, 1) << log2c;
        var lines: [2]intra.Line = undefined;
        for (0..2) |k| {
            Dec.intraLine(st, k + 1, xc, yc, log2c);
            lines[k] = st.line;
        }
        const fixed = [4]u8{ 0, 26, 10, 1 };
        var best: struct { code: u8, mode: u8, cost: u32 } = .{ .code = 4, .mode = luma, .cost = ~@as(u32, 0) };
        for (0..5) |code| {
            const mode: u8 = if (code == 4) luma else if (fixed[code] == luma) 34 else fixed[code];
            var value: u32 = (a.rough * @as(u32, if (code == 4) 1 else 3)) >> 8;
            for (0..2) |k| {
                intra.predict(u8, &lines[k], log2c, mode, false, false, 8, &a.work.prediction, n);
                const source = a.source.planes[k + 1] + yc * a.source.stride[k + 1] + xc;
                value += a.veb.BlockDistortion(ve.VEDIST_SATD, source, a.source.stride[k + 1], &a.work.prediction, n, n, n);
            }
            if (value < best.cost) best = .{ .code = @intCast(code), .mode = mode, .cost = value };
        }
        return .{ .code = best.code, .mode = best.mode };
    }

    // --- a candidate coded -------------------------------------------------------

    /// `plan` coded at `node`, its cost weighed and kept when it is the
    /// best so far.
    fn attempt(a: *Analysis, node: *const Node, plan: *Plan) f64 {
        a.ctx = node.base_ctx;
        a.level_count = node.level_start;
        a.delta_coded = node.delta_coded;
        const unit = a.codeUnit(node, plan);
        var estimate: Estimate = .{ .costs = a.bin_costs };
        var writer = syntax.Writer(Estimate){ .sink = &estimate, .ctx = &a.ctx, .st = a.st, .levels = a.levels, .delta_coded = a.delta_coded, .delta = a.delta };
        writer.codingUnit(&unit);
        a.delta_coded = writer.delta_coded;
        const error_sum = a.distortion(node.x, node.y, node.log2);
        const total = @as(f64, @floatFromInt(error_sum)) + a.bitsCost(estimate.bits + node.split_bits);
        if (total < node.kept.cost) a.keep(node.kept, node.x, node.y, node.log2, &unit, node.level_start, total);
        return total;
    }

    /// The unit `plan` says coded and reconstructed at `node`, its
    /// records filled in as the decoder fills them.
    fn codeUnit(a: *Analysis, node: *const Node, plan: *Plan) syntax.Cu {
        const st = a.st;
        const x0 = node.x;
        const y0 = node.y;
        const n = @as(u32, 1) << node.log2;
        const is_intra = plan.kind == .intra;
        const intra_split = is_intra and plan.part == .pNxN;
        var unit: syntax.Cu = .{ .x = x0, .y = y0, .log2 = node.log2, .kind = plan.kind, .part = plan.part, .luma_modes = plan.luma_modes, .split = plan.tu_split or intra_split };
        var dcu: ctu.Cu = .{ .x = x0, .y = y0, .log2 = node.log2, .depth = node.depth, .intra = is_intra, .skip = plan.kind == .skip, .part = plan.part, .split = intra_split, .merge = plan.pus[0].merge, .luma_modes = plan.luma_modes };
        st.qp_y = a.qp;
        var flags: u8 = 0;
        if (plan.kind == .skip) flags |= picture.cu_skip;
        if (is_intra) flags |= picture.cu_intra;
        Dec.fillCu(st, x0, y0, n, .{ .depth = node.depth, .flags = flags, .qp = @intCast(a.qp) });
        Dec.fillModes(st, x0, y0, n, n, 1);
        @memset(&st.edges, 0);
        if (!is_intra) {
            const count: usize = if (plan.part == .p2Nx2N) 1 else 2;
            for (0..count) |k| {
                const pb = partBlock(x0, y0, n, plan.part, k);
                const info = st.info;
                var yy = pb.y;
                while (yy < pb.y + pb.h) : (yy += 4) @memset(info.mvf[info.at4(pb.x, yy)..][0 .. pb.w >> 2], plan.fields[k]);
                Dec.motion(st, plan.fields[k], pb.x, pb.y, pb.w, pb.h);
            }
            unit.pus = plan.pus;
            if (plan.kind == .skip) {
                Dec.markTu(st, &dcu, x0, y0, n);
                if (!st.hdr.deblocking_disabled) Dec.strengths(st, &dcu);
                return unit;
            }
        } else {
            // No motion, as the decoder records an intra unit.
            const info = st.info;
            var yy = y0;
            while (yy < y0 + n) : (yy += 4) @memset(info.mvf[info.at4(x0, yy)..][0 .. n >> 2], MvField{});
            if (!intra_split) Dec.fillModes(st, x0, y0, n, n, plan.luma_modes[0]);
        }
        var chroma_set = false;
        if (!unit.split) {
            a.codeTu(&unit, &dcu, plan, &chroma_set, 0, x0, y0, node.log2);
        } else {
            const half = n >> 1;
            for (0..4) |blk| a.codeTu(&unit, &dcu, plan, &chroma_set, blk, x0 + @as(u32, @intCast(blk & 1)) * half, y0 + @as(u32, @intCast(blk >> 1)) * half, node.log2 - 1);
        }
        if (!is_intra and !unit.coded()) {
            // No residual: the decoder reads no tree, and a merged 2Nx2N
            // unit is a skip.
            a.level_count = node.level_start;
            @memset(&st.edges, 0);
            Dec.markTu(st, &dcu, x0, y0, n);
            if (plan.part == .p2Nx2N and plan.pus[0].merge) {
                unit.kind = .skip;
                Dec.fillCu(st, x0, y0, n, .{ .depth = node.depth, .flags = picture.cu_skip, .qp = @intCast(a.qp) });
            }
        }
        if (!st.hdr.deblocking_disabled) Dec.strengths(st, &dcu);
        return unit;
    }

    /// Transform block `blk` of a unit's tree at (x, y), 1 << `log2` of
    /// luma: predicted when intra, its residual coded, and the chroma
    /// blocks that go with it.
    fn codeTu(a: *Analysis, unit: *syntax.Cu, dcu: *ctu.Cu, plan: *const Plan, chroma_set: *bool, blk: usize, x: u32, y: u32, log2: u3) void {
        const st = a.st;
        const n = @as(u32, 1) << log2;
        const is_intra = unit.kind == .intra;
        var tu: syntax.Tu = .{};
        Dec.markTu(st, dcu, x, y, n);
        var mode: u8 = unit.luma_modes[0];
        if (is_intra) {
            if (plan.search_modes) {
                const mpm = Dec.mpm(st, x, y);
                var best: [1]u8 = undefined;
                _ = a.roughModes(x, y, log2, mpm, &best);
                mode = best[0];
                unit.luma_modes[blk] = mode;
                dcu.luma_modes[blk] = mode;
                Dec.fillModes(st, x, y, n, n, mode);
            } else if (unit.part == .pNxN) mode = unit.luma_modes[blk];
            Dec.predictIntra(st, dcu, 0, x, y, log2, mode);
        }
        if (a.codeBlock(dcu, 0, x, y, log2, mode, is_intra)) |at| {
            tu.cbf[0] = true;
            tu.at[0] = at;
            const info = st.info;
            var yy = y;
            while (yy < y + n) : (yy += 4) {
                for (info.modes[info.at4(x, yy)..][0 .. n >> 2]) |*m| m.* |= 0x80;
            }
        }
        const small = log2 == 2;
        if (!small or blk == 3) {
            const xc = if (small) dcu.x >> 1 else x >> 1;
            const yc = if (small) dcu.y >> 1 else y >> 1;
            const log2c: u3 = if (small) 2 else log2 - 1;
            if (is_intra and !chroma_set.*) {
                const chosen = a.chooseChroma(dcu.x >> 1, dcu.y >> 1, dcu.log2 - 1, unit.luma_modes[0]);
                unit.chroma_code = chosen.code;
                unit.chroma_mode = chosen.mode;
                dcu.chroma_modes = @splat(chosen.mode);
                dcu.chroma_dm = @splat(chosen.code == 4);
                chroma_set.* = true;
            }
            for (1..3) |c| {
                if (is_intra) Dec.predictIntra(st, dcu, c, xc, yc, log2c, unit.chroma_mode);
                if (a.codeBlock(dcu, c, xc, yc, log2c, unit.chroma_mode, is_intra)) |at| {
                    tu.cbf[c] = true;
                    tu.at[c] = at;
                }
            }
        }
        unit.tus[blk] = tu;
    }

    /// The residual of the block of component `c` at (xt, yt) - the
    /// source less the prediction in the picture - transformed and
    /// quantised, and when any level is left, the levels appended and
    /// the block reconstructed: where its levels are, or null.
    fn codeBlock(a: *Analysis, dcu: *const ctu.Cu, c: usize, xt: u32, yt: u32, log2: u3, mode: u8, is_intra: bool) ?u32 {
        const st = a.st;
        const n: usize = @as(usize, 1) << log2;
        const nn = n * n;
        const work = a.work;
        const stride = st.store.stride[c];
        const pic = st.store.planes[c] + yt * stride + xt;
        const source = a.source.planes[c] + yt * a.source.stride[c] + xt;
        for (0..n) |row| {
            for (0..n) |column| work.residual[row * n + column] = @as(i32, source[row * a.source.stride[c] + column]) - pic[row * stride + column];
        }
        transform.forward(work.residual[0..nn], log2, is_intra and c == 0 and log2 == 2, 8, work.coeff[0..nn], &work.forward);
        const qp = Dec.chromaOrLumaQp(st, c);
        const made = transform.quantize(work.coeff[0..nn], log2, qp, 8, if (is_intra) transform.dead_zone_intra else transform.dead_zone_inter, work.quantised[0..nn]);
        if (made.count == 0) return null;
        const at = a.level_count;
        for (a.levels[at..][0..nn], work.quantised[0..nn]) |*level, value| level.* = @intCast(value);
        a.level_count += nn;
        @memcpy(st.coeff[0..nn], work.quantised[0..nn]);
        const r: ctu.Res = .{ .max_x = made.max_x, .max_y = made.max_y };
        Dec.reconstruct(st, dcu, &r, log2, c, mode, 8);
        Dec.addResidual(st, c, xt, yt, log2);
        return @intCast(at);
    }

    /// The SSE of the unit at (x0, y0) against the source, its chroma
    /// with it.
    fn distortion(a: *const Analysis, x0: u32, y0: u32, log2: u3) u64 {
        const store = a.st.store;
        var total: u64 = 0;
        for (0..3) |c| {
            const shift: u5 = if (c == 0) 0 else 1;
            const n = (@as(u32, 1) << log2) >> shift;
            const x = x0 >> shift;
            const y = y0 >> shift;
            total += a.veb.BlockSse(a.source.planes[c] + y * a.source.stride[c] + x, a.source.stride[c], store.planes[c] + y * store.stride[c] + x, store.stride[c], n, n);
        }
        return total;
    }

    // --- kept and put back ------------------------------------------------------

    fn keep(a: *const Analysis, kept: *Kept, x0: u32, y0: u32, log2: u3, unit: *const syntax.Cu, level_start: usize, total: f64) void {
        const st = a.st;
        const info = st.info;
        kept.cost = total;
        kept.unit = unit.*;
        kept.level_len = a.level_count - level_start;
        @memcpy(kept.levels[0..kept.level_len], a.levels[level_start..a.level_count]);
        kept.ctx = a.ctx;
        kept.delta_coded = a.delta_coded;
        var at: usize = 0;
        for (0..3) |c| {
            const shift: u5 = if (c == 0) 0 else 1;
            const n = (@as(u32, 1) << log2) >> shift;
            const stride = st.store.stride[c];
            const plane = st.store.planes[c] + (y0 >> shift) * stride + (x0 >> shift);
            for (0..n) |row| {
                @memcpy(kept.samples[at..][0..n], plane[row * stride ..][0..n]);
                at += n;
            }
        }
        const n8 = (@as(u32, 1) << log2) >> 3;
        for (0..n8) |row| @memcpy(kept.cus[row * n8 ..][0..n8], info.cus[((y0 >> 3) + row) * info.w8 + (x0 >> 3) ..][0..n8]);
        const n4 = (@as(u32, 1) << log2) >> 2;
        for (0..n4) |row| {
            const from = info.at4(x0, y0 + @as(u32, @intCast(row)) * 4);
            @memcpy(kept.modes[row * n4 ..][0..n4], info.modes[from..][0..n4]);
            @memcpy(kept.mvf[row * n4 ..][0..n4], info.mvf[from..][0..n4]);
            @memcpy(kept.bs[row * n4 ..][0..n4], info.bs[from..][0..n4]);
        }
    }

    fn restore(a: *Analysis, kept: *const Kept, x0: u32, y0: u32, log2: u3, level_start: usize) void {
        const st = a.st;
        const info = st.info;
        a.units[a.unit_count] = kept.unit;
        a.unit_count += 1;
        @memcpy(a.levels[level_start..][0..kept.level_len], kept.levels[0..kept.level_len]);
        a.level_count = level_start + kept.level_len;
        a.ctx = kept.ctx;
        a.delta_coded = kept.delta_coded;
        var at: usize = 0;
        for (0..3) |c| {
            const shift: u5 = if (c == 0) 0 else 1;
            const n = (@as(u32, 1) << log2) >> shift;
            const stride = st.store.stride[c];
            const plane = st.store.planes[c] + (y0 >> shift) * stride + (x0 >> shift);
            for (0..n) |row| {
                @memcpy(plane[row * stride ..][0..n], kept.samples[at..][0..n]);
                at += n;
            }
        }
        const n8 = (@as(u32, 1) << log2) >> 3;
        for (0..n8) |row| @memcpy(info.cus[((y0 >> 3) + row) * info.w8 + (x0 >> 3) ..][0..n8], kept.cus[row * n8 ..][0..n8]);
        const n4 = (@as(u32, 1) << log2) >> 2;
        for (0..n4) |row| {
            const to = info.at4(x0, y0 + @as(u32, @intCast(row)) * 4);
            @memcpy(info.modes[to..][0..n4], kept.modes[row * n4 ..][0..n4]);
            @memcpy(info.mvf[to..][0..n4], kept.mvf[row * n4 ..][0..n4]);
            @memcpy(info.bs[to..][0..n4], kept.bs[row * n4 ..][0..n4]);
        }
    }
};

const inf = @import("std").math.inf(f64);

/// A node being coded whole.
const Node = struct {
    x: u32,
    y: u32,
    log2: u3,
    depth: u8,
    /// The contexts after its split_cu_flag of 0, and that flag's bits.
    base_ctx: cabac.Contexts,
    split_bits: u64 = 0,
    level_start: usize,
    delta_coded: bool,
    kept: *Kept,
};

/// A coding unit to try.
const Plan = struct {
    kind: syntax.Kind,
    part: syntax.Part = .p2Nx2N,
    luma_modes: [4]u8 = .{ 1, 1, 1, 1 },
    /// An NxN unit's modes chosen block by block as they are coded.
    search_modes: bool = false,
    fields: [2]MvField = .{ .{}, .{} },
    pus: [2]syntax.Pu = .{ .{}, .{} },
    tu_split: bool = false,
};

/// The modes looked at so far, the three cheapest first.
const Ranked = struct {
    modes: [3]u8 = undefined,
    costs: [3]u32 = .{ ~@as(u32, 0), ~@as(u32, 0), ~@as(u32, 0) },
    count: usize = 0,

    fn add(ranked: *Ranked, mode: u8, value: u32) void {
        var at: usize = ranked.count;
        while (at > 0 and ranked.costs[at - 1] > value) : (at -= 1) {}
        if (at >= 3) return;
        var move: usize = @min(ranked.count, 2);
        while (move > at) : (move -= 1) {
            ranked.modes[move] = ranked.modes[move - 1];
            ranked.costs[move] = ranked.costs[move - 1];
        }
        ranked.modes[at] = mode;
        ranked.costs[at] = value;
        ranked.count = @min(3, ranked.count + 1);
    }
};

/// Prediction block `k` of a unit at (x0, y0) of `n` cut as `part`.
fn partBlock(x0: u32, y0: u32, n: u32, part: syntax.Part, k: usize) struct { x: u32, y: u32, w: u32, h: u32 } {
    const half = n >> 1;
    const second = k == 1;
    return switch (part) {
        .p2NxN => .{ .x = x0, .y = if (second) y0 + half else y0, .w = n, .h = half },
        .pNx2N => .{ .x = if (second) x0 + half else x0, .y = y0, .w = half, .h = n },
        else => .{ .x = x0, .y = y0, .w = n, .h = n },
    };
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "the cheapest three modes, in order" {
    var ranked: Ranked = .{};
    ranked.add(10, 500);
    ranked.add(26, 300);
    ranked.add(0, 900);
    ranked.add(1, 400);
    ranked.add(2, 1000);
    try testing.expectEqual(@as(usize, 3), ranked.count);
    try testing.expectEqualSlices(u8, &.{ 26, 1, 10 }, &ranked.modes);
    try testing.expectEqualSlices(u32, &.{ 300, 400, 500 }, &ranked.costs);
}
