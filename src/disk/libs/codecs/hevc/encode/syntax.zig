// SPDX-License-Identifier: MIT
//! The slice segment data written (7.3.8): a CTU's SAO parameters, its
//! coding quadtree, and each coding unit's prediction and transform units
//! with their residuals, as bins into a sink - the arithmetic coder
//! (cabac.zig's `Coder`) when the slice is written, its estimate
//! (`Estimate`) when the encoder weighs a choice.
//!
//! Each element is written as the decoder (../ctu.zig) reads it, in its
//! order, with its contexts and the same choice of context by the
//! neighbours: those are taken from the picture's records (`Info`) as
//! the decoder keeps them, which the encoder fills in through the
//! decoder's own functions as it codes each unit. So a coding unit is
//! written - or its bits counted - after it is reconstructed, when its
//! records are in place.
//!
//! What a coding unit is, is a `Cu`: the encoder's choices, and the
//! levels of its transform blocks, each block's in raster order in a
//! buffer of levels (`Tu.at`). The transform tree is split once at most:
//! a unit of four transform blocks or of one. An 8x8 unit split into four
//! 4x4 luma blocks has its chroma blocks (4x4 each) with the fourth, as
//! the decoder reads them.

const cabac = @import("../cabac.zig");
const Ctx = cabac.Ctx;
const ctu = @import("../ctu.zig");
const picture = @import("../picture.zig");
const tables = @import("../tables.zig");
const mvpred = @import("../mvpred.zig");
pub const Part = mvpred.Part;

/// The decoder's functions over 8-bit samples.
const Dec = ctu.Decode(u8);

/// A coding unit's kind.
pub const Kind = enum(u2) { intra, inter, skip };

/// A prediction unit of an inter coding unit: merged with candidate
/// `merge_idx`, or its vector the predictor `mvp_flag` plus `mvd`.
pub const Pu = struct {
    merge: bool = false,
    merge_idx: u8 = 0,
    mvd: [2]i32 = .{ 0, 0 },
    mvp_flag: u1 = 0,
};

/// A transform block of each component: whether it has levels, and
/// where they begin in the buffer of levels.
pub const Tu = struct {
    cbf: [3]bool = .{ false, false, false },
    at: [3]u32 = .{ 0, 0, 0 },
};

/// A coding unit as the encoder chose it.
pub const Cu = struct {
    x: u32,
    y: u32,
    log2: u3,
    kind: Kind,
    part: Part = .p2Nx2N,
    /// Intra: each prediction block's luma mode; intra_chroma_pred_mode
    /// (0 to 4) and the chroma mode it gives.
    luma_modes: [4]u8 = .{ 1, 1, 1, 1 },
    chroma_code: u8 = 4,
    chroma_mode: u8 = 1,
    /// Inter: the prediction units, one or two.
    pus: [2]Pu = .{ .{}, .{} },
    /// The transform tree split at its root, and its blocks: the first
    /// alone, or four.
    split: bool = false,
    tus: [4]Tu = @splat(.{}),

    /// Whether any block has levels.
    pub fn coded(cu: *const Cu) bool {
        const count: usize = if (cu.split) 4 else 1;
        for (cu.tus[0..count]) |tu| {
            if (tu.cbf[0] or tu.cbf[1] or tu.cbf[2]) return true;
        }
        return false;
    }

    /// cbf_cb or cbf_cr of the tree's root: its own block's, the fourth's
    /// for an 8x8 unit split, any child's else.
    pub fn rootChroma(cu: *const Cu, c: usize) bool {
        if (!cu.split) return cu.tus[0].cbf[c];
        if (cu.log2 == 3) return cu.tus[3].cbf[c];
        return cu.tus[0].cbf[c] or cu.tus[1].cbf[c] or cu.tus[2].cbf[c] or cu.tus[3].cbf[c];
    }
};

/// The SAO of a CTB as written: merged with the CTB left of it or above
/// it, or its own parameters.
pub const Sao = struct {
    merge: enum(u2) { none, left, up } = .none,
    params: picture.Sao = .{},
};

/// split_cu_flag's context (9.3.4.2.2): by the depths of the coding units
/// left of and above (x0, y0).
pub fn splitContext(info: *const picture.Info, x0: u32, y0: u32, depth: u8) usize {
    var inc: usize = 0;
    const xi: i32 = @intCast(x0);
    const yi: i32 = @intCast(y0);
    if (info.available(x0, y0, xi - 1, yi) and info.cu(x0 - 1, y0).depth > depth) inc += 1;
    if (info.available(x0, y0, xi, yi - 1) and info.cu(x0, y0 - 1).depth > depth) inc += 1;
    return inc;
}

/// The writer of slice data into `Sink`.
pub fn Writer(comptime Sink: type) type {
    return struct {
        const W = @This();

        sink: *Sink,
        ctx: *cabac.Contexts,
        st: *ctu.State,
        levels: []const i16,
        /// The quantization group's cu_qp_delta: whether it was written,
        /// and the CuQpDeltaVal it says.
        delta_coded: bool = false,
        delta: i32 = 0,

        inline fn bin(w: *W, index: usize, value: bool) void {
            w.sink.decision(&w.ctx[index], @intFromBool(value));
        }

        inline fn bypass(w: *W, value: bool) void {
            w.sink.bypass(@intFromBool(value));
        }

        /// A k-th order Exp-Golomb value in bypass bins (9.3.3.3).
        fn expGolomb(w: *W, value: u32, order: u5) void {
            var rest = value;
            var k = order;
            while (rest >= (@as(u32, 1) << k)) {
                w.bypass(true);
                rest -= @as(u32, 1) << k;
                k += 1;
            }
            w.bypass(false);
            if (k > 0) w.sink.bypassBits(rest, k);
        }

        // --- SAO --------------------------------------------------------------

        /// sao( rx, ry ) (7.3.8.3) of CTB `rs`.
        pub fn sao(w: *W, rs: u32, choice: *const Sao) void {
            const st = w.st;
            const info = st.info;
            const h = st.hdr;
            const rx = rs % info.wctb;
            const ry = rs / info.wctb;
            if (rx > 0 and rs > h.slice_addr) {
                w.bin(Ctx.sao_merge, choice.merge == .left);
                if (choice.merge == .left) return;
            }
            if (ry > 0 and rs - info.wctb >= h.slice_addr) {
                w.bin(Ctx.sao_merge, choice.merge == .up);
                if (choice.merge == .up) return;
            }
            const p = &choice.params;
            for (0..3) |c| {
                if (!((h.sao_luma and c == 0) or (h.sao_chroma and c > 0))) continue;
                if (c < 2) {
                    w.bin(Ctx.sao_type, p.kind[c] != 0);
                    if (p.kind[c] != 0) w.bypass(p.kind[c] == 2);
                }
                const kind = if (c == 2) p.kind[1] else p.kind[c];
                if (kind == 0) continue;
                // Offsets of 8-bit samples: at most 7.
                for (p.offsets[c]) |offset| {
                    const magnitude: u32 = @abs(offset);
                    for (0..magnitude) |_| w.bypass(true);
                    if (magnitude < 7) w.bypass(false);
                }
                if (kind == 1) {
                    for (p.offsets[c]) |offset| {
                        if (offset != 0) w.bypass(offset < 0);
                    }
                    w.sink.bypassBits(p.class[c], 5);
                } else if (c < 2) w.sink.bypassBits(p.class[c], 2);
            }
        }

        // --- the coding quadtree ---------------------------------------------

        /// coding_quadtree( ) (7.3.8.4) of a CTU at (x0, y0): its coding
        /// units the next of `units`, from `index` on.
        pub fn quadtree(w: *W, x0: u32, y0: u32, log2: u3, depth: u8, units: []const Cu, index: *usize) void {
            const sps = w.st.sps;
            const size = @as(u32, 1) << log2;
            const next = &units[index.*];
            const whole = next.x == x0 and next.y == y0 and next.log2 == log2;
            if (x0 + size <= sps.width and y0 + size <= sps.height and log2 > sps.log2_min_cb) {
                w.splitFlag(x0, y0, depth, !whole);
            }
            if (log2 >= sps.log2_ctb - w.st.pps.diff_cu_qp_delta_depth) w.delta_coded = false;
            if (!whole) {
                const half = size >> 1;
                const x1 = x0 + half;
                const y1 = y0 + half;
                w.quadtree(x0, y0, log2 - 1, depth + 1, units, index);
                if (x1 < sps.width) w.quadtree(x1, y0, log2 - 1, depth + 1, units, index);
                if (y1 < sps.height) w.quadtree(x0, y1, log2 - 1, depth + 1, units, index);
                if (x1 < sps.width and y1 < sps.height) w.quadtree(x1, y1, log2 - 1, depth + 1, units, index);
                return;
            }
            w.codingUnit(next);
            index.* += 1;
        }

        /// split_cu_flag of the node at (x0, y0).
        pub fn splitFlag(w: *W, x0: u32, y0: u32, depth: u8, split: bool) void {
            w.bin(Ctx.split_cu + splitContext(w.st.info, x0, y0, depth), split);
        }

        // --- coding unit -------------------------------------------------------

        /// coding_unit( ) (7.3.8.5).
        pub fn codingUnit(w: *W, cu: *const Cu) void {
            const st = w.st;
            const sps = st.sps;
            const info = st.info;
            const p_slice = st.hdr.slice_type != .i;
            if (p_slice) {
                var inc: usize = 0;
                const xi: i32 = @intCast(cu.x);
                const yi: i32 = @intCast(cu.y);
                if (info.available(cu.x, cu.y, xi - 1, yi) and info.cu(cu.x - 1, cu.y).flags & picture.cu_skip != 0) inc += 1;
                if (info.available(cu.x, cu.y, xi, yi - 1) and info.cu(cu.x, cu.y - 1).flags & picture.cu_skip != 0) inc += 1;
                w.bin(Ctx.cu_skip + inc, cu.kind == .skip);
            }
            if (cu.kind == .skip) {
                w.mergeIndex(cu.pus[0].merge_idx);
                return;
            }
            const intra = cu.kind == .intra;
            if (p_slice) w.bin(Ctx.pred_mode, intra);
            if (!intra or cu.log2 == sps.log2_min_cb) w.partMode(cu);
            if (intra) {
                w.intraModes(cu);
            } else {
                const count: usize = if (cu.part == .p2Nx2N) 1 else 2;
                for (cu.pus[0..count]) |*pu| w.predictionUnit(pu);
            }
            const has_levels = cu.coded();
            if (!intra and !(cu.part == .p2Nx2N and cu.pus[0].merge)) w.bin(Ctx.rqt_root_cbf, has_levels);
            if (has_levels or intra) w.transformTree(cu);
        }

        fn partMode(w: *W, cu: *const Cu) void {
            const base = Ctx.part_mode;
            w.bin(base, cu.part == .p2Nx2N);
            if (cu.part == .p2Nx2N or cu.kind == .intra) return;
            // No asymmetric partitions: 2NxN or Nx2N.
            w.bin(base + 1, cu.part == .p2NxN);
        }

        fn intraModes(w: *W, cu: *const Cu) void {
            const count: usize = if (cu.part == .pNxN) 4 else 1;
            const n = @as(u32, 1) << cu.log2;
            const pb = if (count == 4) n >> 1 else n;
            var candidates: [4][3]u8 = undefined;
            var found: [4]?u8 = undefined;
            for (0..count) |i| {
                const x = cu.x + @as(u32, @intCast(i & 1)) * pb;
                const y = cu.y + @as(u32, @intCast(i >> 1)) * pb;
                candidates[i] = Dec.mpm(w.st, x, y);
                found[i] = null;
                for (candidates[i], 0..) |mode, idx| {
                    if (mode == cu.luma_modes[i]) found[i] = @intCast(idx);
                }
                w.bin(Ctx.prev_intra_luma_pred, found[i] != null);
            }
            for (0..count) |i| {
                if (found[i]) |idx| {
                    w.bypass(idx > 0);
                    if (idx > 0) w.bypass(idx > 1);
                } else w.sink.bypassBits(remMode(candidates[i], cu.luma_modes[i]), 5);
            }
            w.bin(Ctx.intra_chroma_pred_mode, cu.chroma_code != 4);
            if (cu.chroma_code != 4) w.sink.bypassBits(cu.chroma_code, 2);
        }

        fn predictionUnit(w: *W, pu: *const Pu) void {
            w.bin(Ctx.merge_flag, pu.merge);
            if (pu.merge) return w.mergeIndex(pu.merge_idx);
            // P slices of one reference: no inter_pred_idc, no ref_idx.
            w.mvd(pu.mvd);
            w.bin(Ctx.mvp_flag, pu.mvp_flag == 1);
        }

        fn mergeIndex(w: *W, idx: u8) void {
            const most = w.st.hdr.max_num_merge_cand;
            if (most <= 1) return;
            w.bin(Ctx.merge_idx, idx > 0);
            if (idx == 0) return;
            var at: u8 = 1;
            while (at < most - 1) : (at += 1) {
                w.bypass(idx > at);
                if (idx == at) break;
            }
        }

        /// mvd_coding( ) (7.3.8.9).
        fn mvd(w: *W, value: [2]i32) void {
            const magnitude = [2]u32{ @abs(value[0]), @abs(value[1]) };
            for (magnitude) |m| w.bin(Ctx.mvd_greater0, m > 0);
            for (magnitude) |m| {
                if (m > 0) w.bin(Ctx.mvd_greater1, m > 1);
            }
            for (0..2) |k| {
                if (magnitude[k] == 0) continue;
                if (magnitude[k] > 1) w.expGolomb(magnitude[k] - 2, 1);
                w.bypass(value[k] < 0);
            }
        }

        // --- the transform tree ------------------------------------------------

        fn transformTree(w: *W, cu: *const Cu) void {
            const sps = w.st.sps;
            const intra = cu.kind == .intra;
            const log2 = cu.log2;
            const intra_split = intra and cu.part == .pNxN;
            const max_depth: u32 = if (intra) @as(u32, sps.max_th_depth_intra) + @intFromBool(intra_split) else sps.max_th_depth_inter;
            if (log2 <= sps.log2_max_tb and log2 > sps.log2_min_tb and max_depth > 0 and !intra_split)
                w.bin(Ctx.split_transform + 5 - @as(usize, log2), cu.split);
            const cb = cu.rootChroma(1);
            const cr = cu.rootChroma(2);
            if (log2 > 2) {
                w.bin(Ctx.cbf_chroma, cb);
                w.bin(Ctx.cbf_chroma, cr);
            }
            if (!cu.split) {
                const tu = &cu.tus[0];
                if (intra or cb or cr) w.bin(Ctx.cbf_luma + 1, tu.cbf[0]);
                w.transformUnit(cu, tu, log2, 0, cb, cr, cb, cr);
                return;
            }
            const child: u3 = log2 - 1;
            for (0..4) |blk| {
                const tu = &cu.tus[blk];
                var own_cb = false;
                var own_cr = false;
                if (child > 2) {
                    if (cb) {
                        own_cb = tu.cbf[1];
                        w.bin(Ctx.cbf_chroma + 1, own_cb);
                    }
                    if (cr) {
                        own_cr = tu.cbf[2];
                        w.bin(Ctx.cbf_chroma + 1, own_cr);
                    }
                }
                w.bin(Ctx.cbf_luma, tu.cbf[0]);
                w.transformUnit(cu, tu, child, @intCast(blk), own_cb, own_cr, cb, cr);
            }
        }

        /// transform_unit( ) (7.3.8.10) of block `blk` of the tree, `log2`
        /// its luma size; `cb` and `cr` its own chroma flags, `parent_cb`
        /// and `parent_cr` the tree root's.
        fn transformUnit(w: *W, cu: *const Cu, tu: *const Tu, log2: u3, blk: u2, cb: bool, cr: bool, parent_cb: bool, parent_cr: bool) void {
            const small = log2 == 2;
            const chroma = if (small) parent_cb or parent_cr else cb or cr;
            if ((tu.cbf[0] or chroma) and w.st.pps.cu_qp_delta_enabled and !w.delta_coded) {
                w.qpDelta(w.delta);
                w.delta_coded = true;
            }
            const intra = cu.kind == .intra;
            const luma_mode = if (cu.part == .pNxN and intra) cu.luma_modes[blk] else cu.luma_modes[0];
            if (tu.cbf[0]) w.residual(intra, tu.at[0], log2, true, luma_mode);
            if (!small) {
                if (cb) w.residual(intra, tu.at[1], log2 - 1, false, cu.chroma_mode);
                if (cr) w.residual(intra, tu.at[2], log2 - 1, false, cu.chroma_mode);
            } else if (blk == 3) {
                if (parent_cb) w.residual(intra, tu.at[1], 2, false, cu.chroma_mode);
                if (parent_cr) w.residual(intra, tu.at[2], 2, false, cu.chroma_mode);
            }
        }

        /// cu_qp_delta_abs and cu_qp_delta_sign_flag.
        fn qpDelta(w: *W, value: i32) void {
            const magnitude: u32 = @abs(value);
            w.bin(Ctx.cu_qp_delta_abs, magnitude > 0);
            if (magnitude == 0) return;
            var at: u32 = 1;
            while (at < 5) : (at += 1) {
                w.bin(Ctx.cu_qp_delta_abs + 1, magnitude > at);
                if (magnitude == at) break;
            }
            if (magnitude >= 5) w.expGolomb(magnitude - 5, 0);
            w.bypass(value < 0);
        }

        // --- residual_coding ---------------------------------------------------

        /// residual_coding( ) (7.3.8.11) of the levels at `at`, a block of
        /// 1 << `log2` square in raster order, at least one of them not 0.
        pub fn residual(w: *W, intra: bool, at: u32, log2: u3, luma: bool, mode: u8) void {
            const n: usize = @as(usize, 1) << log2;
            const levels = w.levels[at..][0 .. n * n];
            const chroma_inc: usize = @intFromBool(!luma);
            var scan_idx: usize = 0;
            if (intra and (log2 == 2 or (log2 == 3 and luma))) {
                if (mode >= 6 and mode <= 14) scan_idx = 2 else if (mode >= 22 and mode <= 30) scan_idx = 1;
            }
            const sb_log2: u3 = log2 - 2;
            const side: u32 = @as(u32, 1) << sb_log2;
            const sb_scan = &tables.scan[sb_log2][scan_idx];
            const pos_scan = &tables.scan[2][scan_idx];

            // The last significant coefficient in the scan.
            var last_sb: usize = side * side;
            var last_pos: usize = 0;
            search: while (last_sb > 0) {
                last_sb -= 1;
                const key = sb_scan[last_sb];
                const base = (@as(usize, key >> 4) * 4) * n + (key & 15) * 4;
                var k: usize = 16;
                while (k > 0) {
                    k -= 1;
                    const p = pos_scan[k];
                    if (levels[base + (p >> 4) * n + (p & 15)] != 0) {
                        last_pos = k;
                        break :search;
                    }
                }
            }
            const last_key = sb_scan[last_sb];
            const last_p = pos_scan[last_pos];
            var lx: u32 = (last_key & 15) * 4 + (last_p & 15);
            var ly: u32 = (last_key >> 4) * 4 + (last_p >> 4);
            if (scan_idx == 2) {
                const t = lx;
                lx = ly;
                ly = t;
            }
            const max_prefix: u32 = (@as(u32, log2) << 1) - 1;
            var offset: usize = 15;
            var shift: u5 = log2 - 2;
            if (luma) {
                offset = 3 * @as(usize, log2 - 2) + ((log2 - 1) >> 2);
                shift = (log2 + 1) >> 2;
            }
            const prefix_x = lastPrefix(lx);
            const prefix_y = lastPrefix(ly);
            for (0..prefix_x) |i| w.bin(Ctx.last_x_prefix + offset + (i >> shift), true);
            if (prefix_x < max_prefix) w.bin(Ctx.last_x_prefix + offset + (prefix_x >> shift), false);
            for (0..prefix_y) |i| w.bin(Ctx.last_y_prefix + offset + (i >> shift), true);
            if (prefix_y < max_prefix) w.bin(Ctx.last_y_prefix + offset + (prefix_y >> shift), false);
            if (prefix_x > 3) {
                const bits: u5 = @intCast((prefix_x >> 1) - 1);
                w.sink.bypassBits(lx - ((2 + (prefix_x & 1)) << bits), bits);
            }
            if (prefix_y > 3) {
                const bits: u5 = @intCast((prefix_y >> 1) - 1);
                w.sink.bypassBits(ly - ((2 + (prefix_y & 1)) << bits), bits);
            }

            var csbf: u64 = 0;
            var first_set = true;
            var prev_g1: u32 = 1;
            var i: isize = @intCast(last_sb);
            while (i >= 0) : (i -= 1) {
                const key = sb_scan[@intCast(i)];
                const xs: u32 = key & 15;
                const ys: u32 = key >> 4;
                const base = (@as(usize, ys) * 4) * n + @as(usize, xs) * 4;
                var values: [16]i32 = undefined;
                var any = false;
                for (0..16) |k| {
                    const p = pos_scan[k];
                    values[k] = levels[base + (p >> 4) * n + (p & 15)];
                    if (values[k] != 0) any = true;
                }
                const right: u32 = if (xs + 1 < side) @intCast((csbf >> @intCast(ys * 8 + xs + 1)) & 1) else 0;
                const below: u32 = if (ys + 1 < side) @intCast((csbf >> @intCast((ys + 1) * 8 + xs)) & 1) else 0;
                var infer_dc = false;
                if (i < last_sb and i > 0) {
                    w.bin(Ctx.coded_sub_block + @as(usize, @min(right + below, 1)) + 2 * chroma_inc, any);
                    if (!any) continue;
                    infer_dc = true;
                }
                csbf |= @as(u64, 1) << @intCast(ys * 8 + xs);

                const prev_csbf = right | below << 1;
                var pattern: *const [16]u8 = &ctu.sig_by_place[prev_csbf][scan_idx];
                var sig_off: u32 = if (luma) 0 else 27;
                var dc_inc: u32 = 16;
                if (log2 == 2) {
                    pattern = &ctu.sig_4x4[scan_idx];
                } else if (luma) {
                    if (xs + ys > 0) sig_off += 3;
                    sig_off += if (log2 == 3) (if (scan_idx == 0) @as(u32, 9) else 15) else 21;
                    if (xs + ys == 0) dc_inc = 0;
                } else {
                    sig_off += if (log2 == 3) @as(u32, 9) else 12;
                    if (xs + ys == 0) dc_inc = 27;
                }
                var start: isize = 15;
                if (i == last_sb) start = @as(isize, @intCast(last_pos)) - 1;
                var k: isize = start;
                while (k >= 0) : (k -= 1) {
                    const ku: usize = @intCast(k);
                    if (k > 0 or !infer_dc) {
                        const inc = if (ku == 0 and dc_inc != 16) dc_inc else sig_off + pattern[ku];
                        const significant = values[ku] != 0;
                        w.bin(Ctx.sig_coeff + inc, significant);
                        if (significant) infer_dc = false;
                    }
                }

                // The levels, in decreasing scan order.
                var order: [16]u8 = undefined;
                var nsig: usize = 0;
                var m: usize = 16;
                while (m > 0) {
                    m -= 1;
                    if (values[m] != 0) {
                        order[nsig] = @intCast(m);
                        nsig += 1;
                    }
                }
                if (nsig == 0) continue;
                var set: usize = if (i == 0 or !luma) 0 else 2;
                if (!first_set and prev_g1 == 0) set += 1;
                first_set = false;
                var g1ctx: u32 = 1;
                var first_g1: isize = -1;
                const g1base = Ctx.greater1 + 16 * chroma_inc + set * 4;
                for (0..@min(8, nsig)) |q| {
                    const greater = @abs(values[order[q]]) > 1;
                    w.bin(g1base + @min(3, g1ctx), greater);
                    if (greater) {
                        if (first_g1 == -1) first_g1 = @intCast(q);
                        g1ctx = 0;
                    } else if (g1ctx > 0) g1ctx += 1;
                }
                prev_g1 = g1ctx;
                if (first_g1 != -1) w.bin(Ctx.greater2 + 4 * chroma_inc + set, @abs(values[order[@intCast(first_g1)]]) > 2);
                for (order[0..nsig]) |pos| w.bypass(values[pos] < 0);
                var first_rem = true;
                var last_abs: u32 = 0;
                var last_rice: u32 = 0;
                for (0..nsig) |q| {
                    const magnitude: u32 = @abs(values[order[q]]);
                    var base_level: u32 = 1;
                    var threshold: u32 = 1;
                    if (q < 8) {
                        base_level += @intFromBool(magnitude > 1);
                        threshold = 2;
                        if (q == first_g1) {
                            base_level += @intFromBool(magnitude > 2);
                            threshold = 3;
                        }
                    }
                    if (base_level != threshold) continue;
                    var rice: u32 = 0;
                    if (!first_rem) rice = @min(4, last_rice + @intFromBool(last_abs > 3 * (@as(u32, 1) << @intCast(last_rice))));
                    w.remaining(magnitude - base_level, rice);
                    first_rem = false;
                    last_abs = magnitude;
                    last_rice = rice;
                }
            }
        }

        /// coeff_abs_level_remaining (9.3.3.11) with Rice parameter `rice`.
        fn remaining(w: *W, value: u32, rice: u32) void {
            const rice5: u5 = @intCast(rice);
            if (value < (@as(u32, 4) << rice5)) {
                const prefix = value >> rice5;
                for (0..prefix) |_| w.bypass(true);
                w.bypass(false);
                if (rice > 0) w.sink.bypassBits(value & ((@as(u32, 1) << rice5) - 1), rice5);
                return;
            }
            for (0..4) |_| w.bypass(true);
            w.expGolomb(value - (@as(u32, 4) << rice5), rice5 + 1);
        }
    };
}

/// last_sig_coeff_x_prefix (or y) of a position (9.3.3.? groupIdx).
fn lastPrefix(position: u32) u32 {
    if (position < 4) return position;
    var prefix: u32 = 4;
    while (true) : (prefix += 1) {
        const bits: u5 = @intCast((prefix >> 1) - 1);
        const least = (2 + (prefix & 1)) << bits;
        const most = least + (@as(u32, 1) << bits) - 1;
        if (position <= most) return prefix;
    }
}

/// rem_intra_luma_pred_mode of `mode`, not one of `candidates`.
fn remMode(candidates: [3]u8, mode: u8) u32 {
    var below: u32 = 0;
    for (candidates) |candidate| {
        if (candidate < mode) below += 1;
    }
    return mode - below;
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "last position prefixes: each position's group, as the decoder rebuilds it" {
    for (0..32) |position| {
        const prefix = lastPrefix(@intCast(position));
        var back: u32 = prefix;
        if (prefix > 3) {
            const bits: u5 = @intCast((prefix >> 1) - 1);
            back = ((2 + (prefix & 1)) << bits) + (@as(u32, @intCast(position)) - ((2 + (prefix & 1)) << bits));
            try testing.expect(@as(u32, @intCast(position)) - ((2 + (prefix & 1)) << bits) < (@as(u32, 1) << bits));
        }
        try testing.expectEqual(@as(u32, @intCast(position)), back);
    }
    try testing.expectEqual(@as(u32, 9), lastPrefix(31));
}

test "rem_intra_luma_pred_mode: a mode counted past the candidates below it" {
    const candidates = [3]u8{ 26, 0, 1 };
    try testing.expectEqual(@as(u32, 0), remMode(candidates, 2));
    try testing.expectEqual(@as(u32, 23), remMode(candidates, 25));
    try testing.expectEqual(@as(u32, 31), remMode(candidates, 34));
}
