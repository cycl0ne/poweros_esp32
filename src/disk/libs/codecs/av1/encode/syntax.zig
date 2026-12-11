// SPDX-License-Identifier: MIT
//! Writing the frame's tile (5.11) from what the search chose: the
//! partitions, each block's mode info and its transform blocks' levels,
//! superblock by superblock, each symbol by the CDF and the context the
//! decoder reads it by - the writer mirrors parse.zig's reading, through
//! the same `parse.Parse` and its contexts.
//!
//! The blocks are the search's, in `out`, in the order the decoder reads
//! them: a partition is what the next block's size says. As the decoder
//! makes a block known to its neighbours once its mode info is read, so
//! does the writer - the frame's 4x4s start unknown - and each inter
//! block's candidates are found again, as the decoder finds them, before
//! its mode and vector are written. A chosen vector that is not the one
//! its mode names, or a colour plane's transform type that is not the
//! one the decoder derives, would make a stream the decoder reads
//! otherwise; `mismatches` counts them (none, in a stream that is right).

const common = @import("../common.zig");
const tables = @import("../tables.zig");
const parse = @import("../parse.zig");
const mvpred = @import("../mvpred.zig");
const cost = @import("cost.zig");
const coeffs = @import("coeffs.zig");
const search = @import("search.zig");
const Writer = @import("symbol.zig").Writer;
const Block = parse.Block;
const Txb = parse.Txb;

/// What writing the tile goes through.
const State = struct {
    w: *Writer,
    ps: *parse.Parse,
    levels: []const i32,
    drl: []const u8,
    lv: *coeffs.Levels,
    /// The next block to write.
    next: u32 = 0,
    /// Whether the superblock's CDEF index was written.
    cdef_done: bool = false,
    mismatches: u32 = 0,
};

/// The frame's one tile written into `w` from the blocks in `ps.out`,
/// their levels (`levels`, beside `out.coefs`) and ref_mv_idx (`drl`,
/// beside `out.blocks`); `ps.c` the CDFs the tile starts from, which
/// adapt as it is written. The mismatches found (see above).
pub fn tile(w: *Writer, ps: *parse.Parse, levels: []const i32, drl: []const u8, lv: *coeffs.Levels) u32 {
    const out = ps.out;
    var st: State = .{ .w = w, .ps = ps, .levels = levels, .drl = drl, .lv = lv };
    for (0..3) |p| {
        @memset(ps.above_level[p], 0);
        @memset(ps.above_dc[p], 0);
    }
    @memset(out.mi, parse.NO_BLOCK);
    var r: u32 = 0;
    while (r < out.mi_rows) : (r += 16) {
        for (0..3) |p| {
            @memset(ps.left_level[p], 0);
            @memset(ps.left_dc[p], 0);
        }
        var c: u32 = 0;
        while (c < out.mi_cols) : (c += 16) {
            const sb = (r >> 4) * out.sb_cols + (c >> 4);
            st.next = out.sb_first[sb];
            st.cdef_done = false;
            partition(&st, r, c, common.BLOCK_64X64);
            if (st.next != out.sb_first[sb] + out.sb_count[sb]) st.mismatches += 1;
        }
    }
    return st.mismatches;
}

fn partition(st: *State, r: u32, c: u32, bsize: u8) void {
    const ps = st.ps;
    const out = ps.out;
    const w = st.w;
    if (r >= out.mi_rows or c >= out.mi_cols) return;
    const num4x4: u32 = tables.num_4x4_blocks_wide[bsize];
    const half = num4x4 >> 1;
    const has_rows = (r + half) < out.mi_rows;
    const has_cols = (c + half) < out.mi_cols;
    const bsl = tables.mi_width_log2[bsize];
    const avail_u = ps.isInside(@as(i64, r) - 1, c);
    const avail_l = ps.isInside(r, @as(i64, c) - 1);
    const above: u32 = @intFromBool(avail_u and tables.mi_width_log2[out.block(r - 1, c).size] < bsl);
    const left: u32 = @intFromBool(avail_l and tables.mi_height_log2[out.block(r, c - 1).size] < bsl);
    const ctx = left * 2 + above;
    const next_size = out.blocks[st.next].size;
    const p: u8 = if (next_size == bsize)
        common.PARTITION_NONE
    else if (next_size == tables.partition_subsize[common.PARTITION_HORZ][bsize])
        common.PARTITION_HORZ
    else if (next_size == tables.partition_subsize[common.PARTITION_VERT][bsize])
        common.PARTITION_VERT
    else
        common.PARTITION_SPLIT;
    if (has_rows and has_cols) {
        switch (bsl) {
            1 => w.symbol(&ps.c.partition_w8[ctx], p),
            2 => w.symbol(&ps.c.partition_w16[ctx], p),
            3 => w.symbol(&ps.c.partition_w32[ctx], p),
            else => w.symbol(&ps.c.partition_w64[ctx], p),
        }
    } else if (has_cols or has_rows) {
        var t = search.edgePartitionCdf(ps, bsize, ctx, has_cols);
        w.symbol(&t, @intFromBool(p == common.PARTITION_SPLIT));
    }
    const sub = tables.partition_subsize[p][bsize];
    switch (p) {
        common.PARTITION_NONE => block(st),
        common.PARTITION_HORZ => {
            block(st);
            if (has_rows) block(st);
        },
        common.PARTITION_VERT => {
            block(st);
            if (has_cols) block(st);
        },
        else => {
            partition(st, r, c, sub);
            partition(st, r, c + half, sub);
            partition(st, r + half, c, sub);
            partition(st, r + half, c + half, sub);
        },
    }
}

/// The next block: its mode info, then its transform blocks.
fn block(st: *State) void {
    const ps = st.ps;
    const out = ps.out;
    const w = st.w;
    const h = ps.h;
    const index = st.next;
    st.next += 1;
    const chosen = out.blocks[index];
    ps.placeBlock(chosen.row, chosen.col, chosen.size);
    ps.b = chosen;
    const b = &ps.b;
    const c = &ps.c;

    if (h.intra) {
        skip(st);
        cdefIndex(st);
        const ctx = search.intraModeContexts(ps);
        w.symbol(&c.intra_frame_y_mode[ctx[0]][ctx[1]], b.y_mode);
        intraModes(st);
    } else {
        ps.neighbourRefs();
        skip(st);
        cdefIndex(st);
        w.symbol(&c.is_inter[search.isInterContext(ps)], @intFromBool(b.is_inter));
        if (b.is_inter) {
            w.symbol(&c.single_ref[ps.ctxSingleRefP1()][0], 0);
            w.symbol(&c.single_ref[ps.ctxCompRef()][2], 0);
            w.symbol(&c.single_ref[ps.ctxCompRefP1()][3], 0);
            mvpred.findMvStack(ps, false);
            interModes(st, st.drl[index]);
        } else {
            w.symbol(&c.y_mode[tables.size_group[b.size]], b.y_mode);
            intraModes(st);
        }
    }

    // Known to its neighbours from here on.
    const bw4: u32 = tables.num_4x4_blocks_wide[b.size];
    const bh4: u32 = tables.num_4x4_blocks_high[b.size];
    const rows = @min(bh4, out.mi_rows - b.row);
    const cols = @min(bw4, out.mi_cols - b.col);
    for (0..rows) |y| @memset(out.mi[(b.row + y) * out.mi_cols + b.col ..][0..cols], index);
    if (b.skip) {
        ps.resetBlockContext(bw4, bh4);
        return;
    }
    const planes: u32 = if (b.has_chroma) 3 else 1;
    for (0..planes) |pu| {
        const p: u32 = @intCast(pu);
        const sh: u5 = if (p > 0) 1 else 0;
        var found: ?*const Txb = null;
        for (out.txbs[b.txb..][0..b.ntxb]) |*t| {
            if (t.plane == p) found = t;
        }
        transformBlock(st, p, b.col >> sh, b.row >> sh, ps.getTxSize(p, b.tx_size), found);
    }
}

fn skip(st: *State) void {
    const ps = st.ps;
    const b = &ps.b;
    const out = ps.out;
    var ctx: u32 = 0;
    if (ps.avail_u and out.block(b.row - 1, b.col).skip) ctx += 1;
    if (ps.avail_l and out.block(b.row, b.col - 1).skip) ctx += 1;
    st.w.symbol(&ps.c.skip[ctx], @intFromBool(b.skip));
}

/// The superblock's CDEF index, with its first block that is not a skip
/// block.
fn cdefIndex(st: *State) void {
    const ps = st.ps;
    const b = &ps.b;
    const h = ps.h;
    if (b.skip or h.coded_lossless or !ps.seq.enable_cdef or h.allow_intrabc or st.cdef_done) return;
    st.cdef_done = true;
    const out = ps.out;
    const idx = out.cdef_idx[(b.row >> 4) * out.cdef_stride + (b.col >> 4)];
    st.w.literal(h.cdef_bits, @intCast(@max(0, idx)));
}

/// An intra block's modes after its luma mode: the luma angle, the
/// colour's mode, chroma from luma's alphas, the colour's angle.
fn intraModes(st: *State) void {
    const ps = st.ps;
    const b = &ps.b;
    const w = st.w;
    const c = &ps.c;
    if (b.size >= common.BLOCK_8X8 and parse.isDirectional(b.y_mode)) {
        w.symbol(&c.angle_delta[b.y_mode - common.V_PRED], @intCast(b.angle_y + 3));
    }
    if (!b.has_chroma) return;
    const cfl_allowed = @max(parse.blockWidth(b.size), parse.blockHeight(b.size)) <= 32;
    if (cfl_allowed) {
        w.symbol(&c.uv_mode_cfl_allowed[b.y_mode], b.uv_mode);
    } else {
        w.symbol(&c.uv_mode_cfl_not_allowed[b.y_mode], b.uv_mode);
    }
    if (b.uv_mode == common.UV_CFL_PRED) search.cflCode(w, c, b.cfl_u, b.cfl_v);
    if (b.size >= common.BLOCK_8X8 and parse.isDirectional(b.uv_mode)) {
        w.symbol(&c.angle_delta[b.uv_mode - common.V_PRED], @intCast(b.angle_uv + 3));
    }
}

/// An inter block's mode, its ref_mv_idx `idx` and its vector.
fn interModes(st: *State, idx: u8) void {
    const ps = st.ps;
    const b = &ps.b;
    const w = st.w;
    const c = &ps.c;
    const cands = &ps.mv;
    const mode = b.y_mode;
    w.symbol(&c.new_mv[cands.new_mv_ctx], @intFromBool(mode != common.NEWMV));
    if (mode != common.NEWMV) {
        w.symbol(&c.zero_mv[cands.zero_mv_ctx], @intFromBool(mode != common.GLOBALMV));
        if (mode != common.GLOBALMV) w.symbol(&c.ref_mv[cands.ref_mv_ctx], @intFromBool(mode == common.NEARMV));
    }
    search.drlCode(w, ps, mode, idx);
    switch (mode) {
        common.NEWMV => {
            const pos: u32 = if (cands.num_found <= 1) 0 else idx;
            const pred = cands.stack[pos][0];
            cost.codeMv(w, &c.mv[0], @as(i32, b.mv[0].row) - pred.row, @as(i32, b.mv[0].col) - pred.col, ps.h.allow_high_precision_mv);
        },
        common.GLOBALMV => {
            if (!b.mv[0].eql(cands.global[0])) st.mismatches += 1;
        },
        common.NEARESTMV => {
            if (!b.mv[0].eql(cands.stack[0][0])) st.mismatches += 1;
        },
        else => {
            if (!b.mv[0].eql(cands.stack[idx][0])) st.mismatches += 1;
        },
    }
}

/// A transform block of plane `p` at `x4`, `y4` (4x4s of the plane):
/// all_zero, then for a coded one its type and its levels; the levels'
/// contexts for the neighbours.
fn transformBlock(st: *State, p: u32, x4: u32, y4: u32, txsz: u8, t: ?*const Txb) void {
    const ps = st.ps;
    const out = ps.out;
    const w = st.w;
    const sh: u5 = if (p > 0) 1 else 0;
    const w4: u32 = tables.tx_width[txsz] >> 2;
    const h4: u32 = tables.tx_height[txsz] >> 2;
    const ctx = ps.allZeroCtx(p, x4, y4, txsz);
    const eob: u32 = if (t) |coded| coded.eob else 0;
    w.symbol(&ps.c.txb_skip[coeffs.sizeContext(txsz)][ctx], @intFromBool(eob == 0));
    var leaves: coeffs.Leaves = .{ .cul_level = 0, .dc_category = 0 };
    if (eob > 0) {
        const coded = t.?;
        if (p == 0) {
            search.typeCode(w, ps, txsz, coded.tx_type);
            ps.setTxTypes(x4, y4, txsz, coded.tx_type);
        } else if (ps.computeTxType(p, txsz, x4, y4) != coded.tx_type) {
            st.mismatches += 1;
        }
        const dc_ctx = ps.dcSignCtx(p, x4, y4, w4, h4, out.mi_cols >> sh, out.mi_rows >> sh);
        const levels = st.levels[coded.coef..][0..eob];
        coeffs.code(w, &ps.c, txsz, coded.tx_type, @intFromBool(p > 0), levels, eob, dc_ctx, st.lv);
        leaves = coeffs.leaves(levels, eob);
    } else if (p == 0) {
        ps.setTxTypes(x4, y4, txsz, common.DCT_DCT);
    }
    @memset(ps.above_level[p][x4..][0..w4], leaves.cul_level);
    @memset(ps.above_dc[p][x4..][0..w4], leaves.dc_category);
    @memset(ps.left_level[p][y4..][0..h4], leaves.cul_level);
    @memset(ps.left_dc[p][y4..][0..h4], leaves.dc_category);
}
