// SPDX-License-Identifier: MIT
//! The search: how each superblock is coded - its partitions down to
//! 8x8, each block's modes, its vector and its transform blocks' levels -
//! chosen by rate and distortion, and the block put together as the
//! decoder will put it together.
//!
//! **The decoder's records are the encoder's.** A block is chosen into
//! the reading's own `Out` - the blocks, their transform blocks and their
//! dequantised coefficients, in the order the decoder reads them - with
//! the quantised levels beside the coefficients (`levels`); the reading's
//! context (`parse.Parse`) holds the neighbours' modes, the 4x4s decoded
//! and the vector candidates; and the frame is put together by the
//! decoder's own prediction and reconstruction (recon.zig's `Put`). So
//! what is chosen is what the decoder makes, sample for sample.
//!
//! **Partitions.** A square is tried whole (NONE), as two halves (HORZ,
//! VERT) where the settings say - always, or only where SPLIT codes it
//! for less than NONE - and split in four (SPLIT), down to 8x8;
//! at the frame's edge as the syntax allows. Each try starts from the
//! state the square began in: the blocks, transform blocks and
//! coefficients appended since are dropped, its 4x4s unread again
//! (`rewind`). The best try so far, unless it is the last, is kept aside
//! (`keep`) and brought back at the end (`bring`): its records, its
//! samples, the 4x4s it decoded and the transform sizes and types it
//! left. Each try's cost is its blocks' and the partition symbol's.
//!
//! **A block's cost** is J = D + lambda * R: D the squared error of the
//! samples put together against the source, R the bits, measured on the
//! CDFs the frame starts from (they adapt only as the frame is written).
//! Modes are first ranked by the SATD of their prediction and lambda's
//! square root times their bits; the best few are then coded in full,
//! their distortion measured on the transform's coefficients (the
//! decoder's inverse is orthogonal but for its rounding) and their bits
//! by coding them into a counter (`cost.Bits`). Each transform block is
//! coded or left all zero, whichever costs less; a block with no levels
//! is a skip block.
//!
//! **Intra blocks** take the luma mode first - the thirteen modes, their
//! angle deltas where the settings say - then the colour's, chroma from
//! luma among them, whose alphas follow from the prediction at alphas 0
//! and 1, which bound every other: the residual's best fit, rounded to
//! the alphas there are.
//!
//! **Inter blocks** predict from LAST_FRAME: NEARESTMV, NEARMV with each
//! candidate the stack has, GLOBALMV and NEWMV with a vector the motion
//! search found (motion.zig) and refined to quarter or eighth samples by
//! the decoder's own interpolation, which the search reaches through a
//! hook (`predictAt`). In an inter frame an intra block is
//! tried too, as the settings say: always, or where the inter block
//! leaves a residual.

const common = @import("../common.zig");
const tables = @import("../tables.zig");
const parse = @import("../parse.zig");
const recon = @import("../recon.zig");
const mvpred = @import("../mvpred.zig");
const cdf = @import("../cdf.zig");
const forward = @import("forward.zig");
const cost = @import("cost.zig");
const coeffs = @import("coeffs.zig");
const motion = @import("motion.zig");
const sdk = @import("sdk");
const ve = sdk.videoencode;
const utility = sdk.utility;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;
const Env = common.Env;
const Error = common.Error;
const Block = parse.Block;
const Txb = parse.Txb;
const Mv = common.Mv;

/// The decoder's putting together, of 8-bit samples.
pub const Put = recon.Put(u8);

/// The picture being coded, its planes padded to whole superblocks.
pub const Source = struct {
    planes: [3][*]const u8,
    stride: [3]usize,
};

/// How hard the search tries.
pub const Settings = struct {
    /// HORZ and VERT tried beside NONE and SPLIT.
    rect: bool = true,
    /// The luma modes ranked in an intra frame and in an inter frame,
    /// the colour's, and how many of the luma ones are coded in full.
    modes: []const u8 = &all_modes,
    inter_modes: []const u8 = &all_modes,
    uv_modes: []const u8 = &all_modes,
    finalists: u32 = 2,
    /// The angle deltas of the directional modes ranked too.
    angles: bool = false,
    /// Chroma from luma tried.
    cfl: bool = true,
    /// The transform types tried beside DCT_DCT: none, the four of DCT
    /// and ADST, or every one of the block's set.
    tx_types: enum { dct, adst, all } = .adst,
    /// The motion search's reach, in samples, and its finest step in
    /// eighths: 4 half samples, 2 quarter, 1 eighth (with high
    /// precision vectors).
    range: i32 = 64,
    finest: i32 = 2,
    /// Whether a square whose whole block is a skip block of an inter
    /// frame is split all the same.
    split_skipped: bool = false,
    /// HORZ and VERT tried only where SPLIT codes the square for less
    /// than NONE: where it has an edge or a motion inside.
    rect_after_split: bool = false,
    /// The intra modes tried in an inter frame where the inter prediction
    /// leaves no residual worth coding too.
    intra_after_skip: bool = true,
};

pub const all_modes = [_]u8{
    common.DC_PRED,  common.SMOOTH_PRED,   common.PAETH_PRED,    common.V_PRED,    common.H_PRED,
    common.D45_PRED, common.D135_PRED,     common.D113_PRED,     common.D157_PRED, common.D203_PRED,
    common.D67_PRED, common.SMOOTH_V_PRED, common.SMOOTH_H_PRED,
};

pub const few_modes = [_]u8{ common.DC_PRED, common.SMOOTH_PRED, common.PAETH_PRED, common.V_PRED, common.H_PRED, common.D45_PRED, common.D135_PRED };

pub const fewest_modes = [_]u8{ common.DC_PRED, common.SMOOTH_PRED, common.PAETH_PRED, common.V_PRED, common.H_PRED };

const huge: f64 = 1e300;

/// Lambda over the square of the quantiser's step in samples (the AC
/// quantiser over 8): what a bit is worth in squared error. Chosen by
/// the rate at equal PSNR over three steps of a film; 0.05 to 0.14 lie
/// within 2 % of each other.
pub const lambda_scale: f64 = 0.10;

/// The rounding of intra and of inter blocks' levels, of a step: what is
/// left of a step below which a level rounds down. Inter residuals are
/// noisier and cost more to keep, so round them down more.
pub const roundings = [2]f32{ 0.33, 0.25 };

/// The coefficients a 64x64 square holds at most: 8x8 blocks' luma and
/// 4x4 colour all coded.
const region_coefs = 64 * 64 + 2 * 32 * 32;
const block_coefs = 3 * 32 * 32;

/// Where the records stood: blocks, transform blocks, coefficients.
const Mark = struct { blocks: u32, txbs: u32, coefs: u32 };

/// A square's best try kept aside.
const Stash = struct {
    blocks: [64]Block,
    drl: [64]u8,
    txbs: [3 * 64]Txb,
    coefs: [region_coefs]i32,
    levels: [region_coefs]i32,
    mark: Mark,
    samples: [64 * 64 + 2 * 32 * 32]u8,
    decoded: [3][34][34]bool,
    lf_tx: [3][16 * 16]u8,
    inter_tx: [16 * 16]u8,
    tx_types: [16 * 16]u8,
};

/// A block's first try kept aside while another is made.
const Held = struct {
    block: Block,
    drl: u8,
    txbs: [3]Txb,
    ntxbs: u32,
    coefs: [block_coefs]i32,
    levels: [block_coefs]i32,
    ncoefs: u32,
    samples: [3][64 * 64]u8,
    luma_type: u8,
};

/// A transform block's coding as estimated: its levels and its cost.
const Estimate = struct {
    d: f64 = 0,
    /// Bits when coded, in 256ths: all_zero's, the type's, the levels'.
    bits: u32 = 0,
    eob: u32 = 0,
    tx_type: u8 = common.DCT_DCT,
};

/// A luma mode's ranking.
const Ranked = struct { j: f64 = huge, mode: u8 = 0, angle: i8 = 0 };

/// A vector tried.
const Candidate = struct { mode: u8, idx: u8, mv: Mv, bits: u32 };

pub const Search = struct {
    // What the frame's search works with: set by `begin`.
    env: Env,
    /// What the distortions are measured by and the motion searched by.
    veb: *VideoEncodeBase,
    ps: *parse.Parse,
    put: Put,
    source: Source,
    /// The levels beside `out.coefs`, at the same places.
    levels: *[]i32,
    /// Each block's ref_mv_idx, beside `out.blocks`.
    drl: *[]u8,
    bases: *const forward.Bases,
    settings: Settings,
    lambda: f64 = 0,
    /// Lambda over the square of the step (`lambda_scale`'s at first).
    lambda_scale: f64 = lambda_scale,
    sad_lambda: f64 = 0,
    steps: [3]forward.Steps = undefined,
    /// The dead zone of intra and of inter blocks, of a step.
    rounding: [2]f32 = roundings,
    high_precision: bool = false,
    /// The visible frame, in samples of the brightness.
    width: u32 = 0,
    height: u32 = 0,
    /// The reference's brightness with its edge around it, for the
    /// motion search: there in an inter frame.
    reference: ?*const motion.Padded = null,

    // Working memory.
    res: [64 * 64]i32 = undefined,
    coefs: [32 * 32]f32 = undefined,
    quant: forward.Quantised = undefined,
    /// Each plane's levels as chosen, until they are committed.
    chosen: [3]forward.Quantised = undefined,
    chosen_types: [3]u8 = .{ 0, 0, 0 },
    lv: coeffs.Levels = undefined,
    stash: [4]Stash = undefined,
    start_decoded: [4][3][34][34]bool = undefined,
    held: Held = undefined,
    /// The best vector of the square around each depth, a start for the
    /// squares inside.
    parent_mv: [5]Mv = @splat(.{}),
    /// The last block's: whether it was a skip block.
    last_skip: bool = false,

    /// The search set up for an encoder's life: what it measures with, the
    /// reading's context it works in, the levels and ref_mv_idx kept
    /// beside the records, the transform's bases and how hard it tries.
    pub fn init(s: *Search, env: Env, veb: *VideoEncodeBase, ps: *parse.Parse, levels: *[]i32, drl: *[]u8, bases: *const forward.Bases, settings: Settings) void {
        s.env = env;
        s.veb = veb;
        s.ps = ps;
        s.levels = levels;
        s.drl = drl;
        s.bases = bases;
        s.settings = settings;
        s.rounding = roundings;
        s.lambda_scale = lambda_scale;
        s.reference = null;
        s.parent_mv = @splat(.{});
        s.last_skip = false;
        s.chosen_types = .{ 0, 0, 0 };
    }

    /// A frame begun: put together by `put` from `source` (`width` by
    /// `height` shown) at `qindex`; its vectors of eighth samples where
    /// `high_precision`; the reference's brightness, edged, for the
    /// motion search of an inter frame.
    pub fn frame(s: *Search, put: Put, source: Source, qindex: u8, high_precision: bool, width: u32, height: u32, reference: ?*const motion.Padded) void {
        s.put = put;
        s.source = source;
        const plane_steps = forward.steps(qindex, 0, 0);
        s.steps = .{ plane_steps, plane_steps, plane_steps };
        const delta = @as(f64, @floatFromInt(plane_steps.ac)) / 8.0;
        s.lambda = s.lambda_scale * delta * delta;
        s.sad_lambda = @sqrt(s.lambda);
        s.high_precision = high_precision;
        s.width = width;
        s.height = height;
        s.reference = reference;
    }

    fn intraFrame(s: *const Search) bool {
        return s.ps.h.intra;
    }

    // --- the superblock -----------------------------------------------------

    /// The superblock at mi row `r`, column `c` chosen and put together.
    pub fn superblock(s: *Search, r: u32, c: u32) Error!void {
        s.parent_mv = @splat(.{});
        _ = try s.partition(r, c, common.BLOCK_64X64, 0);
    }

    fn mark(s: *const Search) Mark {
        const out = s.ps.out;
        return .{ .blocks = out.nblocks, .txbs = out.ntxbs, .coefs = out.ncoefs };
    }

    /// The partition of the square of `bsize` at `r`, `c`: each try
    /// allowed, the best kept. Its cost.
    fn partition(s: *Search, r: u32, c: u32, bsize: u8, depth: u32) Error!f64 {
        const ps = s.ps;
        const out = ps.out;
        if (r >= out.mi_rows or c >= out.mi_cols) return 0;
        const num4x4: u32 = tables.num_4x4_blocks_wide[bsize];
        const half = num4x4 >> 1;
        const has_rows = (r + half) < out.mi_rows;
        const has_cols = (c + half) < out.mi_cols;

        var tries: [4]u8 = undefined;
        var count: usize = 0;
        if (bsize == common.BLOCK_8X8) {
            tries[0] = common.PARTITION_NONE;
            count = 1;
        } else if (has_rows and has_cols) {
            tries[count] = common.PARTITION_NONE;
            count += 1;
            if (s.settings.rect_after_split) {
                tries[count] = common.PARTITION_SPLIT;
                count += 1;
            }
            if (s.settings.rect) {
                tries[count] = common.PARTITION_HORZ;
                tries[count + 1] = common.PARTITION_VERT;
                count += 2;
            }
            if (!s.settings.rect_after_split) {
                tries[count] = common.PARTITION_SPLIT;
                count += 1;
            }
        } else if (has_cols) {
            tries[0] = common.PARTITION_HORZ;
            tries[1] = common.PARTITION_SPLIT;
            count = 2;
        } else if (has_rows) {
            tries[0] = common.PARTITION_VERT;
            tries[1] = common.PARTITION_SPLIT;
            count = 2;
        } else {
            tries[0] = common.PARTITION_SPLIT;
            count = 1;
        }

        const start = s.mark();
        s.start_decoded[depth] = ps.decoded;
        var best_j = huge;
        var best: usize = 0;
        var tried: usize = 0;
        for (tries[0..count], 0..) |p, i| {
            const rect = p == common.PARTITION_HORZ or p == common.PARTITION_VERT;
            if (rect and s.settings.rect_after_split and count == 4 and tries[best] != common.PARTITION_SPLIT) continue;
            if (tried > 0) s.rewind(start, r, c, bsize, depth);
            const sub = tables.partition_subsize[p][bsize];
            var j = s.lambda * @as(f64, @floatFromInt(s.partitionBits(r, c, bsize, p, has_rows, has_cols))) / 256.0;
            switch (p) {
                common.PARTITION_NONE => j += try s.block(r, c, sub, depth),
                common.PARTITION_HORZ => {
                    j += try s.block(r, c, sub, depth);
                    if (has_rows) j += try s.block(r + half, c, sub, depth);
                },
                common.PARTITION_VERT => {
                    j += try s.block(r, c, sub, depth);
                    if (has_cols) j += try s.block(r, c + half, sub, depth);
                },
                else => {
                    j += try s.partition(r, c, sub, depth + 1);
                    j += try s.partition(r, c + half, sub, depth + 1);
                    j += try s.partition(r + half, c, sub, depth + 1);
                    j += try s.partition(r + half, c + half, sub, depth + 1);
                },
            }
            tried = i + 1;
            if (j < best_j) {
                best_j = j;
                best = i;
                if (i + 1 < count) s.keep(depth, start, r, c, bsize);
            }
            // A whole square an inter frame skips: what is still or moves
            // as one, which splitting seldom codes for less.
            if (p == common.PARTITION_NONE and s.last_skip and !s.intraFrame() and !s.settings.split_skipped) break;
        }
        if (best + 1 != tried) s.bring(depth, start, r, c, bsize);
        return best_j;
    }

    /// The bits of partition `p` of the square of `bsize` at `r`, `c`.
    fn partitionBits(s: *Search, r: u32, c: u32, bsize: u8, p: u8, has_rows: bool, has_cols: bool) u32 {
        const ps = s.ps;
        const out = ps.out;
        const bsl = tables.mi_width_log2[bsize];
        const avail_u = ps.isInside(@as(i64, r) - 1, c);
        const avail_l = ps.isInside(r, @as(i64, c) - 1);
        const above: u32 = @intFromBool(avail_u and tables.mi_width_log2[out.block(r - 1, c).size] < bsl);
        const left: u32 = @intFromBool(avail_l and tables.mi_height_log2[out.block(r, c - 1).size] < bsl);
        const ctx = left * 2 + above;
        if (has_rows and has_cols) {
            return switch (bsl) {
                1 => cost.symbolBits(&ps.c.partition_w8[ctx], p),
                2 => cost.symbolBits(&ps.c.partition_w16[ctx], p),
                3 => cost.symbolBits(&ps.c.partition_w32[ctx], p),
                else => cost.symbolBits(&ps.c.partition_w64[ctx], p),
            };
        }
        if (!has_rows and !has_cols) return 0;
        const t = edgePartitionCdf(ps, bsize, ctx, has_cols);
        return cost.symbolBits(&t, @intFromBool(p == common.PARTITION_SPLIT));
    }

    /// Back to where the square began, for its next try.
    fn rewind(s: *Search, start: Mark, r: u32, c: u32, bsize: u8, depth: u32) void {
        const ps = s.ps;
        const out = ps.out;
        out.nblocks = start.blocks;
        out.ntxbs = start.txbs;
        out.ncoefs = start.coefs;
        clearMi(out, r, c, bsize);
        ps.decoded = s.start_decoded[depth];
    }

    /// The square's try as it stands kept aside.
    fn keep(s: *Search, depth: u32, start: Mark, r: u32, c: u32, bsize: u8) void {
        const ps = s.ps;
        const out = ps.out;
        const st = &s.stash[depth];
        st.mark = s.mark();
        const nblocks = out.nblocks - start.blocks;
        const ntxbs = out.ntxbs - start.txbs;
        const ncoefs = out.ncoefs - start.coefs;
        @memcpy(st.blocks[0..nblocks], out.blocks[start.blocks..][0..nblocks]);
        @memcpy(st.drl[0..nblocks], s.drl.*[start.blocks..][0..nblocks]);
        @memcpy(st.txbs[0..ntxbs], out.txbs[start.txbs..][0..ntxbs]);
        @memcpy(st.coefs[0..ncoefs], out.coefs[start.coefs..][0..ncoefs]);
        @memcpy(st.levels[0..ncoefs], s.levels.*[start.coefs..][0..ncoefs]);
        s.samples(r, c, bsize, &st.samples, true);
        st.decoded = ps.decoded;
        s.mapsOf(r, c, bsize, st, true);
    }

    /// The square's try kept aside brought back.
    fn bring(s: *Search, depth: u32, start: Mark, r: u32, c: u32, bsize: u8) void {
        const ps = s.ps;
        const out = ps.out;
        const st = &s.stash[depth];
        clearMi(out, r, c, bsize);
        const nblocks = st.mark.blocks - start.blocks;
        const ntxbs = st.mark.txbs - start.txbs;
        const ncoefs = st.mark.coefs - start.coefs;
        // The records were there before, at the same places: the room is.
        @memcpy(out.blocks[start.blocks..][0..nblocks], st.blocks[0..nblocks]);
        @memcpy(s.drl.*[start.blocks..][0..nblocks], st.drl[0..nblocks]);
        @memcpy(out.txbs[start.txbs..][0..ntxbs], st.txbs[0..ntxbs]);
        @memcpy(out.coefs[start.coefs..][0..ncoefs], st.coefs[0..ncoefs]);
        @memcpy(s.levels.*[start.coefs..][0..ncoefs], st.levels[0..ncoefs]);
        out.nblocks = st.mark.blocks;
        out.ntxbs = st.mark.txbs;
        out.ncoefs = st.mark.coefs;
        for (start.blocks..st.mark.blocks) |i| setMi(out, &out.blocks[i], @intCast(i));
        s.samples(r, c, bsize, &st.samples, false);
        ps.decoded = st.decoded;
        s.mapsOf(r, c, bsize, st, false);
    }

    /// The square's samples, each plane's, copied out of the frame
    /// (`out`) or back into it.
    fn samples(s: *Search, r: u32, c: u32, bsize: u8, buffer: []u8, comptime out_of: bool) void {
        const f = s.put.f;
        const w: usize = parse.blockWidth(bsize);
        const h: usize = parse.blockHeight(bsize);
        var at: usize = 0;
        for (0..3) |p| {
            const sh: u5 = if (p > 0) 1 else 0;
            const pw = w >> sh;
            const ph = h >> sh;
            const x = (@as(usize, c) * 4) >> sh;
            const y = (@as(usize, r) * 4) >> sh;
            for (0..ph) |i| {
                const line = f.planes[p] + (y + i) * f.stride[p] + x;
                if (out_of) @memcpy(buffer[at..][0..pw], line[0..pw]) else @memcpy(line[0..pw], buffer[at..][0..pw]);
                at += pw;
            }
        }
    }

    /// The transform sizes and types the square left, copied out of the
    /// maps or back into them.
    fn mapsOf(s: *Search, r: u32, c: u32, bsize: u8, st: *Stash, comptime out_of: bool) void {
        const ps = s.ps;
        const out = ps.out;
        const bw4: u32 = tables.num_4x4_blocks_wide[bsize];
        const bh4: u32 = tables.num_4x4_blocks_high[bsize];
        for (0..3) |p| {
            const sh: u5 = if (p > 0) 1 else 0;
            const r0 = r >> sh;
            const c0 = c >> sh;
            const rows = @min(bh4 >> sh, out.mi_rows - @min(out.mi_rows, r0));
            const cols = @min(bw4 >> sh, out.mi_cols - @min(out.mi_cols, c0));
            for (0..rows) |i| {
                const line = out.lf_tx[p][(r0 + i) * out.mi_cols + c0 ..][0..cols];
                const kept = st.lf_tx[p][i * 16 ..][0..cols];
                if (out_of) @memcpy(kept, line) else @memcpy(line, kept);
            }
        }
        const rows = @min(bh4, out.mi_rows - r);
        const cols = @min(bw4, out.mi_cols - c);
        for (0..rows) |i| {
            const at = (r + i) * out.mi_cols + c;
            if (out_of) {
                @memcpy(st.inter_tx[i * 16 ..][0..cols], ps.inter_tx[at..][0..cols]);
                @memcpy(st.tx_types[i * 16 ..][0..cols], ps.tx_types[at..][0..cols]);
            } else {
                @memcpy(ps.inter_tx[at..][0..cols], st.inter_tx[i * 16 ..][0..cols]);
                @memcpy(ps.tx_types[at..][0..cols], st.tx_types[i * 16 ..][0..cols]);
            }
        }
    }

    // --- a block ------------------------------------------------------------

    /// The block of `size` at `r`, `c` chosen, put together and
    /// recorded. Its cost.
    fn block(s: *Search, r: u32, c: u32, size: u8, depth: u32) Error!f64 {
        const ps = s.ps;
        const out = ps.out;
        try s.room(1, 3, block_coefs);
        ps.placeBlock(r, c, size);
        const b = &ps.b;
        b.tx_size = tables.max_tx_size_rect[size];
        b.txb = out.ntxbs;
        const index = out.nblocks;
        out.nblocks += 1;
        s.drl.*[index] = 0;
        var j: f64 = undefined;
        if (s.intraFrame()) {
            j = try s.intraBlock(s.settings.modes);
        } else {
            ps.neighbourRefs();
            // The candidates as the decoder finds them: before the block
            // is known to its neighbours.
            b.ref = .{ common.LAST_FRAME, common.NONE };
            mvpred.findMvStack(ps, false);
            setMi(out, b, index);
            j = try s.interFrameBlock(index, depth);
        }
        b.ntxb = out.ntxbs - b.txb;
        out.blocks[index] = b.*;
        setMi(out, b, index);
        s.last_skip = b.skip;
        return j;
    }

    /// Room for `blocks`, `txbs` and `coefs` more records.
    fn room(s: *Search, blocks: u32, txbs: u32, coefs: u32) Error!void {
        const out = s.ps.out;
        const env = s.env;
        if (!env.grow(Block, &out.blocks, out.nblocks + blocks)) return error.NoMemory;
        if (s.drl.len < out.blocks.len) {
            if (!env.grow(u8, s.drl, out.blocks.len)) return error.NoMemory;
        }
        if (!env.grow(Txb, &out.txbs, out.ntxbs + txbs)) return error.NoMemory;
        if (!env.grow(i32, &out.coefs, out.ncoefs + coefs)) return error.NoMemory;
        if (s.levels.len < out.coefs.len) {
            if (!env.grow(i32, s.levels, out.coefs.len)) return error.NoMemory;
        }
    }

    /// A block of an inter frame: its best inter coding, and an intra
    /// one where it costs less.
    fn interFrameBlock(s: *Search, index: u32, depth: u32) Error!f64 {
        const ps = s.ps;
        const out = ps.out;
        const b = &ps.b;
        const start = s.mark();
        const placed = b.*;
        const inter_j = try s.interBlock(index, depth);
        if (s.settings.inter_modes.len == 0) return inter_j;
        if (b.skip and !s.settings.intra_after_skip) return inter_j;
        // The inter coding aside while the intra one is tried.
        s.hold(start);
        const inter_block = b.*;
        out.ntxbs = start.txbs;
        out.ncoefs = start.coefs;
        b.* = placed;
        b.is_inter = false;
        b.ref = .{ common.INTRA_FRAME, common.NONE };
        out.blocks[index] = b.*;
        const intra_j = try s.intraBlock(s.settings.inter_modes);
        if (intra_j <= inter_j) return intra_j;
        b.* = inter_block;
        out.blocks[index] = b.*;
        s.unhold(start);
        return inter_j;
    }

    fn hold(s: *Search, start: Mark) void {
        const ps = s.ps;
        const out = ps.out;
        const hd = &s.held;
        const b = &ps.b;
        hd.ntxbs = out.ntxbs - start.txbs;
        hd.ncoefs = out.ncoefs - start.coefs;
        @memcpy(hd.txbs[0..hd.ntxbs], out.txbs[start.txbs..][0..hd.ntxbs]);
        @memcpy(hd.coefs[0..hd.ncoefs], out.coefs[start.coefs..][0..hd.ncoefs]);
        @memcpy(hd.levels[0..hd.ncoefs], s.levels.*[start.coefs..][0..hd.ncoefs]);
        hd.drl = s.drl.*[out.nblocks - 1];
        hd.luma_type = ps.tx_types[b.row * out.mi_cols + b.col];
        s.blockSamples(&hd.samples, true);
    }

    fn unhold(s: *Search, start: Mark) void {
        const ps = s.ps;
        const out = ps.out;
        const hd = &s.held;
        const b = &ps.b;
        @memcpy(out.txbs[start.txbs..][0..hd.ntxbs], hd.txbs[0..hd.ntxbs]);
        @memcpy(out.coefs[start.coefs..][0..hd.ncoefs], hd.coefs[0..hd.ncoefs]);
        @memcpy(s.levels.*[start.coefs..][0..hd.ncoefs], hd.levels[0..hd.ncoefs]);
        out.ntxbs = start.txbs + hd.ntxbs;
        out.ncoefs = start.coefs + hd.ncoefs;
        s.drl.*[out.nblocks - 1] = hd.drl;
        ps.setTxTypes(b.col, b.row, b.tx_size, hd.luma_type);
        s.blockSamples(&hd.samples, false);
    }

    /// The block's samples, each plane's, out of the frame or back.
    fn blockSamples(s: *Search, buffer: *[3][64 * 64]u8, comptime out_of: bool) void {
        const b = &s.ps.b;
        const f = s.put.f;
        const w: usize = parse.blockWidth(b.size);
        const h: usize = parse.blockHeight(b.size);
        for (0..3) |p| {
            const sh: u5 = if (p > 0) 1 else 0;
            const pw = w >> sh;
            const ph = h >> sh;
            const x = (@as(usize, b.col) * 4) >> sh;
            const y = (@as(usize, b.row) * 4) >> sh;
            for (0..ph) |i| {
                const line = f.planes[p] + (y + i) * f.stride[p] + x;
                if (out_of) @memcpy(buffer[p][i * pw ..][0..pw], line[0..pw]) else @memcpy(line[0..pw], buffer[p][i * pw ..][0..pw]);
            }
        }
    }

    // --- intra blocks -------------------------------------------------------

    /// The block (placed, `b.tx_size` set) coded as an intra block, its
    /// luma mode among `modes`. Its cost.
    fn intraBlock(s: *Search, modes: []const u8) Error!f64 {
        const ps = s.ps;
        const b = &ps.b;
        b.is_inter = false;
        b.ref = .{ common.INTRA_FRAME, common.NONE };
        b.y_mode = common.DC_PRED;
        b.uv_mode = common.DC_PRED;
        var mode_bits: u32 = 0;
        if (!s.intraFrame()) mode_bits += s.isInterBits(false);
        var coef_bits: u32 = 0;
        var eobs: u32 = 0;

        // The brightness.
        const luma = s.intraLuma(modes);
        mode_bits += luma.mode_bits;
        try s.commit(0, luma.estimate.tx_type, &s.chosen[0]);
        coef_bits += luma.estimate.bits;
        eobs += luma.estimate.eob;

        // The colour.
        if (b.has_chroma) {
            mode_bits += s.intraChroma();
            for (1..3) |pu| {
                const p: u32 = @intCast(pu);
                const t = s.txbOf(p);
                s.put.predictTxb(b, &t);
                const tx_type = ps.computeTxType(p, t.txsz, t.x4, t.y4);
                const e = s.estimate(p, t, tx_type, true);
                s.chosen[p] = s.quant;
                try s.commit(p, e.tx_type, &s.chosen[p]);
                coef_bits += e.bits;
                eobs += e.eob;
            }
        }
        b.skip = eobs == 0;
        var bits = mode_bits + s.skipBits(b.skip);
        if (!b.skip) bits += coef_bits;
        return s.distortion() + s.lambda * @as(f64, @floatFromInt(bits)) / 256.0;
    }

    const Luma = struct { estimate: Estimate, mode_bits: u32 };

    /// The luma mode chosen: ranked by SATD, the best coded in full.
    /// The prediction of the chosen one in the frame, its levels in
    /// `chosen[0]`.
    fn intraLuma(s: *Search, modes: []const u8) Luma {
        const ps = s.ps;
        const b = &ps.b;
        const t = s.txbOf(0);
        const w: u32 = tables.tx_width[t.txsz];
        const h: u32 = tables.tx_height[t.txsz];
        const x = @as(u32, t.x4) * 4;
        const y = @as(u32, t.y4) * 4;
        const angled = b.size >= common.BLOCK_8X8 and s.settings.angles;
        var ranked: [4]Ranked = @splat(.{});
        const keep_count = @max(1, @min(s.settings.finalists, ranked.len));
        for (modes) |mode| {
            const directional = parse.isDirectional(mode);
            var delta: i8 = if (angled and directional) -3 else 0;
            const last: i8 = if (angled and directional) 3 else 0;
            while (delta <= last) : (delta += 1) {
                b.y_mode = mode;
                b.angle_y = delta;
                s.put.predictTxb(b, &t);
                const difference = s.satd(0, x, y, w, h);
                const j = @as(f64, @floatFromInt(difference)) + s.sad_lambda * @as(f64, @floatFromInt(s.yModeBits(mode, delta))) / 256.0;
                insertRanked(ranked[0..keep_count], .{ .j = j, .mode = mode, .angle = delta });
            }
        }
        var best_j = huge;
        var best: Luma = .{ .estimate = .{}, .mode_bits = 0 };
        var best_mode: u8 = 0;
        var best_angle: i8 = 0;
        for (ranked[0..keep_count]) |cand| {
            if (cand.j >= huge) break;
            b.y_mode = cand.mode;
            b.angle_y = cand.angle;
            s.put.predictTxb(b, &t);
            const mode_bits = s.yModeBits(cand.mode, cand.angle);
            const e = s.bestType(0, t, true);
            const j = e.d + s.lambda * @as(f64, @floatFromInt(mode_bits + e.bits)) / 256.0;
            if (j < best_j) {
                best_j = j;
                best = .{ .estimate = e, .mode_bits = mode_bits };
                best_mode = cand.mode;
                best_angle = cand.angle;
                s.chosen[0] = s.quant;
            }
        }
        b.y_mode = best_mode;
        b.angle_y = best_angle;
        // The chosen one's prediction, the last tried's in the frame.
        s.put.predictTxb(b, &t);
        return best;
    }

    /// The colour's mode chosen by SATD - chroma from luma's alphas
    /// fitted - and set in the block. Its bits.
    fn intraChroma(s: *Search) u32 {
        const ps = s.ps;
        const b = &ps.b;
        const tu = s.txbOf(1);
        const tv = s.txbOf(2);
        const w: u32 = tables.tx_width[tu.txsz];
        const h: u32 = tables.tx_height[tu.txsz];
        const x = @as(u32, tu.x4) * 4;
        const y = @as(u32, tu.y4) * 4;
        const cfl_allowed = @max(parse.blockWidth(b.size), parse.blockHeight(b.size)) <= 32;
        var best_j = huge;
        var best_mode: u8 = common.DC_PRED;
        var best_bits: u32 = 0;
        for (s.settings.uv_modes) |mode| {
            b.uv_mode = mode;
            b.angle_uv = 0;
            s.put.predictTxb(b, &tu);
            s.put.predictTxb(b, &tv);
            const difference = s.satd(1, x, y, w, h) + s.satd(2, x, y, w, h);
            const bits = s.uvModeBits(mode, cfl_allowed);
            const j = @as(f64, @floatFromInt(difference)) + s.sad_lambda * @as(f64, @floatFromInt(bits)) / 256.0;
            if (j < best_j) {
                best_j = j;
                best_mode = mode;
                best_bits = bits;
            }
        }
        if (cfl_allowed and s.settings.cfl) {
            b.uv_mode = common.UV_CFL_PRED;
            const alpha_u = s.fitAlpha(&tu);
            const alpha_v = s.fitAlpha(&tv);
            if (alpha_u != 0 or alpha_v != 0) {
                b.cfl_u = alpha_u;
                b.cfl_v = alpha_v;
                s.put.predictTxb(b, &tu);
                s.put.predictTxb(b, &tv);
                const difference = s.satd(1, x, y, w, h) + s.satd(2, x, y, w, h);
                const bits = s.uvModeBits(common.UV_CFL_PRED, true) + s.cflBits(alpha_u, alpha_v);
                const j = @as(f64, @floatFromInt(difference)) + s.sad_lambda * @as(f64, @floatFromInt(bits)) / 256.0;
                if (j < best_j) return bits;
            }
        }
        b.uv_mode = best_mode;
        b.cfl_u = 0;
        b.cfl_v = 0;
        return best_bits;
    }

    /// The alpha of chroma from luma for a colour plane's transform
    /// block: the prediction at alphas 0 and 8 (one) measured, the alpha
    /// whose straight line between them fits the source best.
    fn fitAlpha(s: *Search, t: *const Txb) i8 {
        const b = &s.ps.b;
        const p = t.plane;
        const w: u32 = tables.tx_width[t.txsz];
        const h: u32 = tables.tx_height[t.txsz];
        const x = @as(u32, t.x4) * 4;
        const y = @as(u32, t.y4) * 4;
        const f = s.put.f;
        const stride = f.stride[p];
        if (p == 1) b.cfl_u = 0 else b.cfl_v = 0;
        s.put.predictTxb(b, t);
        var flat: [32 * 32]i32 = undefined;
        for (0..h) |i| {
            for (0..w) |j| flat[i * w + j] = f.planes[p][(y + i) * stride + x + j];
        }
        if (p == 1) b.cfl_u = 8 else b.cfl_v = 8;
        s.put.predictTxb(b, t);
        // The fit, sum(d * a) / sum(a * a), d the source less the flat
        // prediction, a the step one alpha takes it.
        var num: i64 = 0;
        var den: i64 = 0;
        const src = s.source.planes[p];
        const src_stride = s.source.stride[p];
        for (0..h) |i| {
            for (0..w) |j| {
                const a: i64 = @as(i64, f.planes[p][(y + i) * stride + x + j]) - flat[i * w + j];
                const d: i64 = @as(i64, src[(y + i) * src_stride + x + j]) - flat[i * w + j];
                num += d * a;
                den += a * a;
            }
        }
        if (den == 0) return 0;
        const alpha = @round(8.0 * @as(f64, @floatFromInt(num)) / @as(f64, @floatFromInt(den)));
        return @intFromFloat(@max(-16.0, @min(16.0, alpha)));
    }

    // --- inter blocks -------------------------------------------------------

    /// The block (placed, its candidates found, known to its neighbours
    /// as block `index`) coded as an inter block from LAST_FRAME. Its
    /// cost.
    fn interBlock(s: *Search, index: u32, depth: u32) Error!f64 {
        const ps = s.ps;
        const out = ps.out;
        const b = &ps.b;
        const st = &ps.mv;
        b.is_inter = true;
        b.ref = .{ common.LAST_FRAME, common.NONE };
        b.filter = .{ common.EIGHTTAP, common.EIGHTTAP };
        b.motion_mode = common.SIMPLE;
        b.compound_type = common.COMPOUND_AVERAGE;
        b.comp_group_idx = 0;
        b.compound_idx = 1;
        const x = b.col * 4;
        const y = b.row * 4;
        const w = parse.blockWidth(b.size);
        const h = parse.blockHeight(b.size);
        const ref_bits = s.isInterBits(true) + s.refBits();

        // The candidates.
        var cands: [8]Candidate = undefined;
        var n: usize = 0;
        cands[n] = .{ .mode = common.NEARESTMV, .idx = 0, .mv = st.stack[0][0], .bits = s.modeBits(common.NEARESTMV, 0) };
        n += 1;
        var near: u8 = 1;
        while (near <= 3) : (near += 1) {
            if (near > 1 and st.num_found <= near) break;
            cands[n] = .{ .mode = common.NEARMV, .idx = near, .mv = st.stack[near][0], .bits = s.modeBits(common.NEARMV, near) };
            n += 1;
        }
        cands[n] = .{ .mode = common.GLOBALMV, .idx = 0, .mv = st.global[0], .bits = s.modeBits(common.GLOBALMV, 0) };
        n += 1;
        const found = s.newMv(index, depth);
        cands[n] = found;
        n += 1;

        // Ranked by the brightness's SATD.
        var best_j = huge;
        var best: Candidate = cands[0];
        for (cands[0..n]) |cand| {
            b.y_mode = cand.mode;
            b.mv[0] = cand.mv;
            out.blocks[index] = b.*;
            s.put.predictRegion(b, 0, x, y, w, h, b.row, b.col);
            const difference = s.satd(0, x, y, w, h);
            const j = @as(f64, @floatFromInt(difference)) + s.sad_lambda * @as(f64, @floatFromInt(cand.bits)) / 256.0;
            if (j < best_j) {
                best_j = j;
                best = cand;
            }
        }
        if (best.mode == common.NEWMV or best.mode == common.NEARMV or best.mode == common.NEARESTMV) s.parent_mv[depth + 1] = best.mv;
        b.y_mode = best.mode;
        b.mv[0] = best.mv;
        s.drl.*[index] = best.idx;
        out.blocks[index] = b.*;
        s.put.predictInter(b);

        // The residual: each plane estimated, then all coded or none.
        const mode_bits = ref_bits + best.bits;
        var coef_bits: u32 = 0;
        var eobs: u32 = 0;
        var coded_d: f64 = 0;
        var skip_d: f64 = 0;
        const planes: u32 = if (b.has_chroma) 3 else 1;
        for (0..planes) |pu| {
            const p: u32 = @intCast(pu);
            const t = s.txbOf(p);
            const e = if (p == 0) s.bestType(0, t, false) else s.estimate(p, t, ps.computeTxType(p, t.txsz, t.x4, t.y4), false);
            s.chosen[p] = s.quant;
            if (p == 0) ps.setTxTypes(t.x4, t.y4, t.txsz, if (e.eob > 0) e.tx_type else common.DCT_DCT);
            coef_bits += e.bits;
            eobs += e.eob;
            coded_d += e.d;
            skip_d += s.residualEnergy(p, t);
            s.chosen_types[p] = e.tx_type;
        }
        const coded_j = coded_d + s.lambda * @as(f64, @floatFromInt(mode_bits + s.skipBits(false) + coef_bits)) / 256.0;
        const skip_j = skip_d + s.lambda * @as(f64, @floatFromInt(mode_bits + s.skipBits(true))) / 256.0;
        b.skip = eobs == 0 or skip_j <= coded_j;
        for (0..planes) |pu| {
            const p: u32 = @intCast(pu);
            if (b.skip) {
                const t = s.txbOf(p);
                s.ps.txbDone(p, @as(u32, t.x4) * 4, @as(u32, t.y4) * 4, t.txsz);
            } else {
                try s.commit(p, s.chosen_types[p], &s.chosen[p]);
            }
        }
        var bits = mode_bits + s.skipBits(b.skip);
        if (!b.skip) bits += coef_bits;
        return s.distortion() + s.lambda * @as(f64, @floatFromInt(bits)) / 256.0;
    }

    /// NEWMV's vector: the motion search's from the candidates, the
    /// square around's best and no motion, refined to the finest step;
    /// its predictor the candidate that codes it in the fewest bits.
    fn newMv(s: *Search, index: u32, depth: u32) Candidate {
        const ps = s.ps;
        const b = &ps.b;
        const st = &ps.mv;
        const x = b.col * 4;
        const y = b.row * 4;
        const w = parse.blockWidth(b.size);
        const h = parse.blockHeight(b.size);
        const preds: u32 = if (st.num_found <= 1) 1 else @min(3, st.num_found);

        var starts: [motion.most_starts][2]i32 = undefined;
        var n: usize = 0;
        starts[n] = .{ 0, 0 };
        n += 1;
        for (0..@min(st.num_found, 4)) |i| {
            starts[n] = whole(st.stack[i][0]);
            n += 1;
        }
        starts[n] = whole(s.parent_mv[depth]);
        n += 1;
        const pred = st.stack[0][0];
        // The fractions by the decoder's own interpolation, the block
        // written into the records at each vector as it is predicted.
        b.y_mode = common.NEWMV;
        var at: Vectors = .{ .search = s, .index = index, .pred = pred };
        var rate: utility.Hook = .{ .entry = Vectors.rate, .data = &at };
        var predict: utility.Hook = .{ .entry = Vectors.predictAt, .data = &at };
        const area = s.lumaArea(x, y, w, h);
        const searched: motion.Block = .{
            .source = s.source.planes[0] + y * s.source.stride[0] + x,
            .source_stride = s.source.stride[0],
            .x = @intCast(x),
            .y = @intCast(y),
            .w = w,
            .h = h,
            .rate = &rate,
            .predict = &predict,
            .metric = cost.satdMetric(area[0], area[1]),
            .finest = s.settings.finest,
            .high_precision = s.high_precision,
        };
        // An inter block is an inter frame's, which has its reference.
        const found = motion.search(s.veb, s.reference.?, &searched, starts[0..n], s.settings.range);
        const mv: Mv = .{ .row = @intCast(found[0]), .col = @intCast(found[1]) };

        // The predictor that codes it in the fewest bits.
        var best: Candidate = .{ .mode = common.NEWMV, .idx = 0, .mv = mv, .bits = 0xFFFF_FFFF };
        for (0..preds) |i| {
            const bits = s.modeBits(common.NEWMV, @intCast(i)) + s.mvBits(st.stack[i][0], mv);
            if (bits < best.bits) best = .{ .mode = common.NEWMV, .idx = @intCast(i), .mv = mv, .bits = bits };
        }
        return best;
    }

    /// What NEWMV's motion search weighs a vector by, through its hooks:
    /// the block `index` of the records predicted at it, and its bits
    /// from `pred`.
    const Vectors = struct {
        search: *Search,
        index: u32,
        pred: Mv,

        /// The `rate_hook`: lambda's root times the vector's bits.
        fn rate(hook: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
            const vectors: *const Vectors = @ptrCast(@alignCast(hook.data.?));
            const vector_cost: *ve.VeVectorCost = @ptrCast(@alignCast(message.?));
            const s = vectors.search;
            const mv: Mv = .{ .row = @intCast(vector_cost.mv[1]), .col = @intCast(vector_cost.mv[0]) };
            vector_cost.cost = s.sad_lambda * @as(f64, @floatFromInt(s.mvBits(vectors.pred, mv))) / 256.0;
            return 1;
        }

        /// The `predict` hook: the brightness predicted at the vector by
        /// the decoder, into the frame, the block recorded with it; the
        /// part within the frame weighed. A vector a decoder cannot code
        /// is not predicted.
        fn predictAt(hook: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
            const vectors: *const Vectors = @ptrCast(@alignCast(hook.data.?));
            const prediction: *ve.VePrediction = @ptrCast(@alignCast(message.?));
            if (@abs(prediction.mv[1]) >= (1 << 14) - 8 or @abs(prediction.mv[0]) >= (1 << 14) - 8) return 0;
            const s = vectors.search;
            const ps = s.ps;
            const b = &ps.b;
            const x = b.col * 4;
            const y = b.row * 4;
            const w = parse.blockWidth(b.size);
            const h = parse.blockHeight(b.size);
            b.mv[0] = .{ .row = @intCast(prediction.mv[1]), .col = @intCast(prediction.mv[0]) };
            ps.out.blocks[vectors.index] = b.*;
            s.put.predictRegion(b, 0, x, y, w, h, b.row, b.col);
            const area = s.lumaArea(x, y, w, h);
            const f = s.put.f;
            prediction.samples = f.planes[0] + y * f.stride[0] + x;
            prediction.stride = f.stride[0];
            prediction.width = area[0];
            prediction.height = area[1];
            return 1;
        }
    };

    // --- transform blocks ---------------------------------------------------

    /// The transform block of plane `p` of the block: one a plane, the
    /// size of the block (or of its colour).
    fn txbOf(s: *const Search, p: u32) Txb {
        const ps = s.ps;
        const b = &ps.b;
        const txsz = ps.getTxSize(p, b.tx_size);
        const sh: u5 = if (p > 0) 1 else 0;
        const x = (b.col >> sh) * 4;
        const y = (b.row >> sh) * 4;
        var t: Txb = .{ .x4 = @intCast(x >> 2), .y4 = @intCast(y >> 2), .plane = @intCast(p), .txsz = txsz };
        if (!b.is_inter) t.edges = ps.txbEdges(p, x, y, txsz, false, false);
        return t;
    }

    /// The best transform type of the luma transform block `t` for the
    /// prediction in the frame: its estimate, its levels in `quant`.
    fn bestType(s: *Search, p: u32, t: Txb, intra: bool) Estimate {
        const ps = s.ps;
        const set = ps.txSet(t.txsz);
        var best = s.estimate(p, t, common.DCT_DCT, intra);
        if (set == parse.TX_SET_DCTONLY or s.settings.tx_types == .dct) return best;
        var best_j = best.d + s.lambda * @as(f64, @floatFromInt(best.bits)) / 256.0;
        var kept = s.quant;
        for (1..16) |tu| {
            const tx_type: u8 = @intCast(tu);
            if (!ps.txTypeInSet(set, tx_type)) continue;
            if (s.settings.tx_types == .adst and tx_type > common.ADST_ADST) continue;
            const e = s.estimate(p, t, tx_type, intra);
            const j = e.d + s.lambda * @as(f64, @floatFromInt(e.bits)) / 256.0;
            if (j < best_j) {
                best_j = j;
                best = e;
                kept = s.quant;
            }
        }
        s.quant = kept;
        return best;
    }

    /// Transform block `t` of plane `p` coded at `tx_type` from the
    /// prediction in the frame, estimated: its levels in `quant` (none
    /// where leaving it all zero costs less), its distortion and bits.
    fn estimate(s: *Search, p: u32, t: Txb, tx_type: u8, intra: bool) Estimate {
        const ps = s.ps;
        const txsz = t.txsz;
        const w: u32 = tables.tx_width[txsz];
        const h: u32 = tables.tx_height[txsz];
        const x = @as(u32, t.x4) * 4;
        const y = @as(u32, t.y4) * 4;
        const f = s.put.f;
        const src = s.source.planes[p];
        const src_stride = s.source.stride[p];
        const pred = f.planes[p];
        const stride = f.stride[p];
        var energy: f64 = 0;
        for (0..h) |i| {
            for (0..w) |j| {
                const d = @as(i32, src[(y + i) * src_stride + x + j]) - pred[(y + i) * stride + x + j];
                s.res[i * w + j] = d;
                energy += @floatFromInt(d * d);
            }
        }
        const zero_bits = s.allZeroBits(p, t, true);
        if (energy == 0) {
            s.quant.eob = 0;
            return .{ .d = 0, .bits = zero_bits, .eob = 0, .tx_type = common.DCT_DCT };
        }
        forward.transform(s.bases, s.res[0 .. w * h], txsz, tx_type, &s.coefs);
        const scan = parse.getScan(txsz, tx_type);
        forward.quantise(&s.coefs, txsz, scan, s.steps[p], s.rounding[@intFromBool(!intra)], &s.quant);
        const eob = s.quant.eob;
        const zero_j = energy + s.lambda * @as(f64, @floatFromInt(zero_bits)) / 256.0;
        if (eob == 0) return .{ .d = energy, .bits = zero_bits, .eob = 0, .tx_type = common.DCT_DCT };

        // The distortion, on the coefficients: what is left out of the
        // residual's energy, and each kept one's error.
        const scale: f64 = forward.energyScale(txsz);
        const shift = forward.denomShift(txsz);
        var kept: f64 = 0;
        var err: f64 = 0;
        for (scan, 0..) |pos, i| {
            const value: f64 = s.coefs[pos];
            kept += value * value;
            const level = s.quant.levels[i];
            const q = if (pos == 0) s.steps[p].dc else s.steps[p].ac;
            const dq: f64 = @floatFromInt(forward.dequantise(@abs(level), level < 0, q, shift));
            err += (value - dq) * (value - dq);
        }
        const d = @max(0, energy - scale * kept + scale * err);
        var bits = s.allZeroBits(p, t, false) + s.typeBits(p, txsz, tx_type);
        var counter: cost.Bits = .{};
        const ptype: u32 = @intFromBool(p > 0);
        const dc_ctx = s.dcSignContext(p, t);
        coeffs.code(&counter, &ps.c, txsz, tx_type, ptype, s.quant.levels[0..eob], eob, dc_ctx, &s.lv);
        bits += counter.total;
        const j = d + s.lambda * @as(f64, @floatFromInt(bits)) / 256.0;
        if (zero_j <= j) {
            s.quant.eob = 0;
            return .{ .d = energy, .bits = zero_bits, .eob = 0, .tx_type = common.DCT_DCT };
        }
        return .{ .d = d, .bits = bits, .eob = eob, .tx_type = tx_type };
    }

    /// The squared residual of transform block `t` of plane `p` against
    /// the prediction in the frame, within the frame.
    fn residualEnergy(s: *const Search, p: u32, t: Txb) f64 {
        const w: u32 = tables.tx_width[t.txsz];
        const h: u32 = tables.tx_height[t.txsz];
        const x = @as(u32, t.x4) * 4;
        const y = @as(u32, t.y4) * 4;
        const f = s.put.f;
        return @floatFromInt(s.veb.BlockSse(s.source.planes[p] + y * s.source.stride[p] + x, s.source.stride[p], f.planes[p] + y * f.stride[p] + x, f.stride[p], w, h));
    }

    /// Transform block `t` of plane `p` recorded with the levels `q` at
    /// `tx_type` (none: all zero), its residual added to the prediction
    /// in the frame, as the decoder reads and adds it.
    fn commit(s: *Search, p: u32, tx_type: u8, q: *const forward.Quantised) Error!void {
        const ps = s.ps;
        const out = ps.out;
        const b = &ps.b;
        var t = s.txbOf(p);
        const eob = q.eob;
        t.eob = @intCast(eob);
        t.coef = out.ncoefs;
        t.tx_type = if (eob > 0) tx_type else common.DCT_DCT;
        if (eob > 0) {
            try s.room(0, 1, eob);
            const scan = parse.getScan(t.txsz, t.tx_type);
            forward.dequantiseAll(q.levels[0..eob], scan, t.txsz, s.steps[p], out.coefs[out.ncoefs..][0..eob]);
            @memcpy(s.levels.*[out.ncoefs..][0..eob], q.levels[0..eob]);
            out.ncoefs += eob;
        }
        if (!b.is_inter or eob > 0) {
            try s.room(0, 1, 0);
            out.txbs[out.ntxbs] = t;
            out.ntxbs += 1;
        }
        if (eob > 0) s.put.reconstruct(b, &t);
        if (p == 0) ps.setTxTypes(t.x4, t.y4, t.txsz, t.tx_type);
        ps.txbDone(p, @as(u32, t.x4) * 4, @as(u32, t.y4) * 4, t.txsz);
        // The neighbours' contexts, near enough for the estimates.
        const leaves = coeffs.leaves(q.levels[0..eob], eob);
        const w4: u32 = tables.tx_width[t.txsz] >> 2;
        const h4: u32 = tables.tx_height[t.txsz] >> 2;
        @memset(ps.above_level[p][t.x4..][0..w4], leaves.cul_level);
        @memset(ps.above_dc[p][t.x4..][0..w4], leaves.dc_category);
        @memset(ps.left_level[p][t.y4..][0..h4], leaves.cul_level);
        @memset(ps.left_dc[p][t.y4..][0..h4], leaves.dc_category);
    }

    // --- costs ----------------------------------------------------------------

    /// The block's squared error against the source, each plane's within
    /// the frame.
    fn distortion(s: *const Search) f64 {
        const b = &s.ps.b;
        const f = s.put.f;
        var total: u64 = 0;
        const planes: u32 = if (b.has_chroma) 3 else 1;
        for (0..planes) |p| {
            const sh: u5 = if (p > 0) 1 else 0;
            const x = (b.col * 4) >> sh;
            const y = (b.row * 4) >> sh;
            const visible_w = (s.width + sh) >> sh;
            const visible_h = (s.height + sh) >> sh;
            if (x >= visible_w or y >= visible_h) continue;
            const w = @min(parse.blockWidth(b.size) >> sh, visible_w - x);
            const h = @min(parse.blockHeight(b.size) >> sh, visible_h - y);
            total += s.veb.BlockSse(s.source.planes[p] + y * s.source.stride[p] + x, s.source.stride[p], f.planes[p] + y * f.stride[p] + x, f.stride[p], w, h);
        }
        return @floatFromInt(total);
    }

    /// The SATD of the prediction in the frame against the source, of a
    /// `w` by `h` area of plane `p` at `x`, `y`, within the frame (to
    /// whole 8x8s of the brightness).
    fn satd(s: *const Search, p: u32, x: u32, y: u32, w: u32, h: u32) u32 {
        const sh: u5 = if (p > 0) 1 else 0;
        const out = s.ps.out;
        const area_w = (out.mi_cols * 4) >> sh;
        const area_h = (out.mi_rows * 4) >> sh;
        if (x >= area_w or y >= area_h) return 0;
        const cw = @min(w, area_w - x);
        const ch = @min(h, area_h - y);
        const f = s.put.f;
        return s.veb.BlockDistortion(cost.satdMetric(cw, ch), s.source.planes[p] + y * s.source.stride[p] + x, s.source.stride[p], f.planes[p] + y * f.stride[p] + x, f.stride[p], cw, ch);
    }

    /// The part of a `w` by `h` area of the brightness at `x`, `y`
    /// within the frame, as `satd` weighs it: its width and height, 0
    /// where it lies outside.
    fn lumaArea(s: *const Search, x: u32, y: u32, w: u32, h: u32) [2]u32 {
        const out = s.ps.out;
        const area_w = out.mi_cols * 4;
        const area_h = out.mi_rows * 4;
        if (x >= area_w or y >= area_h) return .{ 0, 0 };
        return .{ @min(w, area_w - x), @min(h, area_h - y) };
    }

    fn skipBits(s: *const Search, skip: bool) u32 {
        const ps = s.ps;
        const b = &ps.b;
        const out = ps.out;
        var ctx: u32 = 0;
        if (ps.avail_u and out.block(b.row - 1, b.col).skip) ctx += 1;
        if (ps.avail_l and out.block(b.row, b.col - 1).skip) ctx += 1;
        return cost.symbolBits(&ps.c.skip[ctx], @intFromBool(skip));
    }

    fn isInterBits(s: *const Search, inter: bool) u32 {
        return cost.symbolBits(&s.ps.c.is_inter[isInterContext(s.ps)], @intFromBool(inter));
    }

    /// LAST_FRAME's bits: forward, not LAST3 or GOLDEN, not LAST2.
    fn refBits(s: *const Search) u32 {
        const ps = s.ps;
        return cost.symbolBits(&ps.c.single_ref[ps.ctxSingleRefP1()][0], 0) +
            cost.symbolBits(&ps.c.single_ref[ps.ctxCompRef()][2], 0) +
            cost.symbolBits(&ps.c.single_ref[ps.ctxCompRefP1()][3], 0);
    }

    /// An inter mode's bits with its ref_mv_idx (`idx`).
    fn modeBits(s: *const Search, mode: u8, idx: u8) u32 {
        const ps = s.ps;
        const st = &ps.mv;
        const c = &ps.c;
        var bits = cost.symbolBits(&c.new_mv[st.new_mv_ctx], @intFromBool(mode != common.NEWMV));
        if (mode != common.NEWMV) {
            bits += cost.symbolBits(&c.zero_mv[st.zero_mv_ctx], @intFromBool(mode != common.GLOBALMV));
            if (mode != common.GLOBALMV) bits += cost.symbolBits(&c.ref_mv[st.ref_mv_ctx], @intFromBool(mode == common.NEARMV));
        }
        var sink: cost.Bits = .{};
        drlCode(&sink, ps, mode, idx);
        return bits + sink.total;
    }

    /// A vector's bits from its predictor.
    fn mvBits(s: *Search, pred: Mv, mv: Mv) u32 {
        var sink: cost.Bits = .{};
        cost.codeMv(&sink, &s.ps.c.mv[0], @as(i32, mv.row) - pred.row, @as(i32, mv.col) - pred.col, s.high_precision);
        return sink.total;
    }

    fn yModeBits(s: *const Search, mode: u8, angle: i8) u32 {
        const ps = s.ps;
        const b = &ps.b;
        var bits: u32 = undefined;
        if (s.intraFrame()) {
            const ctx = intraModeContexts(ps);
            bits = cost.symbolBits(&ps.c.intra_frame_y_mode[ctx[0]][ctx[1]], mode);
        } else {
            bits = cost.symbolBits(&ps.c.y_mode[tables.size_group[b.size]], mode);
        }
        if (b.size >= common.BLOCK_8X8 and parse.isDirectional(mode)) {
            bits += cost.symbolBits(&ps.c.angle_delta[mode - common.V_PRED], @intCast(angle + 3));
        }
        return bits;
    }

    fn uvModeBits(s: *const Search, mode: u8, cfl_allowed: bool) u32 {
        const ps = s.ps;
        const b = &ps.b;
        var bits = if (cfl_allowed)
            cost.symbolBits(&ps.c.uv_mode_cfl_allowed[b.y_mode], mode)
        else
            cost.symbolBits(&ps.c.uv_mode_cfl_not_allowed[b.y_mode], mode);
        if (b.size >= common.BLOCK_8X8 and parse.isDirectional(mode)) bits += cost.symbolBits(&ps.c.angle_delta[mode - common.V_PRED], 3);
        return bits;
    }

    fn cflBits(s: *const Search, alpha_u: i8, alpha_v: i8) u32 {
        var sink: cost.Bits = .{};
        cflCode(&sink, &s.ps.c, alpha_u, alpha_v);
        return sink.total;
    }

    /// all_zero's bits: 1 for `zero`.
    fn allZeroBits(s: *const Search, p: u32, t: Txb, zero: bool) u32 {
        const ps = s.ps;
        const ctx = ps.allZeroCtx(p, t.x4, t.y4, t.txsz);
        return cost.symbolBits(&ps.c.txb_skip[coeffs.sizeContext(t.txsz)][ctx], @intFromBool(zero));
    }

    fn typeBits(s: *const Search, p: u32, txsz: u8, tx_type: u8) u32 {
        if (p > 0) return 0;
        var sink: cost.Bits = .{};
        typeCode(&sink, s.ps, txsz, tx_type);
        return sink.total;
    }

    fn dcSignContext(s: *const Search, p: u32, t: Txb) u32 {
        const ps = s.ps;
        const out = ps.out;
        const sh: u5 = if (p > 0) 1 else 0;
        return ps.dcSignCtx(p, t.x4, t.y4, tables.tx_width[t.txsz] >> 2, tables.tx_height[t.txsz] >> 2, out.mi_cols >> sh, out.mi_rows >> sh);
    }
};

/// The ranked list kept sorted, its worst dropped for a better one.
fn insertRanked(list: []Ranked, cand: Ranked) void {
    if (cand.j >= list[list.len - 1].j) return;
    var i = list.len - 1;
    while (i > 0 and list[i - 1].j > cand.j) : (i -= 1) list[i] = list[i - 1];
    list[i] = cand;
}

/// A vector in whole samples, rounded.
fn whole(mv: Mv) [2]i32 {
    return .{ (@as(i32, mv.row) + 4) >> 3, (@as(i32, mv.col) + 4) >> 3 };
}

fn clearMi(out: *parse.Out, r: u32, c: u32, bsize: u8) void {
    const rows = @min(tables.num_4x4_blocks_high[bsize], out.mi_rows - r);
    const cols = @min(tables.num_4x4_blocks_wide[bsize], out.mi_cols - c);
    for (0..rows) |i| @memset(out.mi[(r + i) * out.mi_cols + c ..][0..cols], parse.NO_BLOCK);
}

fn setMi(out: *parse.Out, b: *const Block, index: u32) void {
    const rows = @min(tables.num_4x4_blocks_high[b.size], out.mi_rows - b.row);
    const cols = @min(tables.num_4x4_blocks_wide[b.size], out.mi_cols - b.col);
    for (0..rows) |i| @memset(out.mi[(b.row + i) * out.mi_cols + b.col ..][0..cols], index);
}

// --- what the search and the writer share --------------------------------------

/// The CDF of a partition at the frame's edge: SPLIT against HORZ (no
/// rows below, `has_cols`) or VERT, from the full CDF's odds.
pub fn edgePartitionCdf(ps: *parse.Parse, bsize: u8, ctx: u32, has_cols: bool) [3]u16 {
    const bsl = tables.mi_width_log2[bsize];
    const pc = ps.partitionCdf(bsl, ctx);
    var psum: u32 = undefined;
    if (has_cols) {
        psum = parse.prob(pc, common.PARTITION_VERT) + parse.prob(pc, common.PARTITION_SPLIT) +
            parse.prob(pc, common.PARTITION_HORZ_A) + parse.prob(pc, common.PARTITION_VERT_A) +
            parse.prob(pc, common.PARTITION_VERT_B);
        if (bsize != common.BLOCK_128X128) psum += parse.prob(pc, common.PARTITION_VERT_4);
    } else {
        psum = parse.prob(pc, common.PARTITION_HORZ) + parse.prob(pc, common.PARTITION_SPLIT) +
            parse.prob(pc, common.PARTITION_HORZ_A) + parse.prob(pc, common.PARTITION_HORZ_B) +
            parse.prob(pc, common.PARTITION_VERT_A);
        if (bsize != common.BLOCK_128X128) psum += parse.prob(pc, common.PARTITION_HORZ_4);
    }
    return .{ @intCast(32768 - psum), 32768, 0 };
}

/// The contexts of intra_frame_y_mode: the modes above and to the left.
pub fn intraModeContexts(ps: *const parse.Parse) [2]u8 {
    const b = &ps.b;
    const out = ps.out;
    const above: u8 = if (ps.avail_u) out.block(b.row - 1, b.col).y_mode else common.DC_PRED;
    const left: u8 = if (ps.avail_l) out.block(b.row, b.col - 1).y_mode else common.DC_PRED;
    return .{ tables.intra_mode_context[above], tables.intra_mode_context[left] };
}

/// is_inter's context.
pub fn isInterContext(ps: *const parse.Parse) u32 {
    if (ps.avail_u and ps.avail_l) return if (ps.left_intra and ps.above_intra) 3 else @intFromBool(ps.left_intra or ps.above_intra);
    if (ps.avail_u or ps.avail_l) return 2 * @as(u32, @intFromBool(if (ps.avail_u) ps.above_intra else ps.left_intra));
    return 0;
}

/// drl_mode's symbols for `mode` at ref_mv_idx `idx`, into `sink`.
pub fn drlCode(sink: anytype, ps: *parse.Parse, mode: u8, idx: u8) void {
    const st = &ps.mv;
    if (mode == common.NEWMV) {
        var i: u32 = 0;
        while (i < 2) : (i += 1) {
            if (st.num_found > i + 1) {
                const more: u32 = @intFromBool(idx != i);
                sink.symbol(&ps.c.drl_mode[st.drl_ctx[i]], more);
                if (more == 0) return;
            }
        }
    } else if (mode == common.NEARMV) {
        var i: u32 = 1;
        while (i < 3) : (i += 1) {
            if (st.num_found > i + 1) {
                const more: u32 = @intFromBool(idx != i);
                sink.symbol(&ps.c.drl_mode[st.drl_ctx[i]], more);
                if (more == 0) return;
            }
        }
    }
}

/// The transform type of a luma transform block, into `sink`, where its
/// set has more than one.
pub fn typeCode(sink: anytype, ps: *parse.Parse, txsz: u8, tx_type: u8) void {
    const set = ps.txSet(txsz);
    if (set == 0 or ps.h.base_q_idx == 0) return;
    const b = &ps.b;
    const sqr = tables.tx_size_sqr[txsz];
    if (b.is_inter) {
        switch (set) {
            parse.TX_SET_INTER_1 => sink.symbol(&ps.c.inter_tx_type_set1[sqr], symbolOf(&tables.tx_type_inter_inv_set1, tx_type)),
            parse.TX_SET_INTER_2 => sink.symbol(&ps.c.inter_tx_type_set2, symbolOf(&tables.tx_type_inter_inv_set2, tx_type)),
            else => sink.symbol(&ps.c.inter_tx_type_set3[sqr], symbolOf(&tables.tx_type_inter_inv_set3, tx_type)),
        }
    } else {
        const dir = b.y_mode;
        if (set == parse.TX_SET_INTRA_1) {
            sink.symbol(&ps.c.intra_tx_type_set1[sqr][dir], symbolOf(&tables.tx_type_intra_inv_set1, tx_type));
        } else {
            sink.symbol(&ps.c.intra_tx_type_set2[sqr][dir], symbolOf(&tables.tx_type_intra_inv_set2, tx_type));
        }
    }
}

fn symbolOf(inverse: []const u8, tx_type: u8) u32 {
    for (inverse, 0..) |t, i| {
        if (t == tx_type) return @intCast(i);
    }
    unreachable;
}

/// Chroma from luma's alphas, into `sink`: their signs together, then
/// each one's size.
pub fn cflCode(sink: anytype, c: *cdf.Cdfs, alpha_u: i8, alpha_v: i8) void {
    const sign_u: u32 = if (alpha_u == 0) 0 else if (alpha_u < 0) 1 else 2;
    const sign_v: u32 = if (alpha_v == 0) 0 else if (alpha_v < 0) 1 else 2;
    sink.symbol(&c.cfl_sign, sign_u * 3 + sign_v - 1);
    if (sign_u != 0) sink.symbol(&c.cfl_alpha[(sign_u - 1) * 3 + sign_v], @as(u32, @abs(alpha_u)) - 1);
    if (sign_v != 0) sink.symbol(&c.cfl_alpha[(sign_v - 1) * 3 + sign_u], @as(u32, @abs(alpha_v)) - 1);
}
