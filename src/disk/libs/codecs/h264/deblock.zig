// SPDX-License-Identifier: MIT
//! The deblocking filter (8.7), over a decoded picture once all of its
//! macroblocks are there: each macroblock in turn, its vertical edges
//! left to right, then its horizontal ones top to bottom.
//!
//! The samples on either side of an edge are found by where they are in
//! the frame, as the macroblocks' neighbours are: a field macroblock's
//! rows are every other row, and the macroblock owning a sample to the
//! left or above follows from the row. The strength of each line follows
//! from the two macroblocks and 4x4 blocks it crosses (8.7.2.1). Without
//! macroblock pairs the lines of a block share it, and every plane's
//! lines take their luma block's: it is worked out once a block.
//!
//! 8-bit samples of a picture without macroblock pairs - every picture
//! the encoder makes, and most a decoder sees - are filtered sixteen
//! lines at once on a machine with vectors of sixteen bytes
//! (`macroblockLines`, `has_lanes`): a vector a sample position across
//! the edge, p3 to q3, a lane a line, both filters worked out for every
//! lane and each kept where the lane's strength and thresholds take it.
//! Along a horizontal edge a row is a vector as it lies in memory; down a
//! vertical one sixteen rows are loaded whole and turned into columns by
//! interleaving, and back. The strengths themselves are worked out the
//! same way (`strengthsLanes`): a macroblock's sixteen 4x4 blocks a lane
//! each, against the blocks across their left edges and across their top
//! edges. Deeper samples, macroblock pairs and a machine without such
//! vectors take a line at a time (`line`), which the vectors' tests
//! check them against.
//!
//! Every edge of every picture is filtered here, without a safe build's
//! checks (common.checked). A macroblock's place is below the picture's
//! width and rows, and a neighbour's is one `owner` found inside the
//! picture; a 4x4 block's index is below 16, its 8x8 block's below 4, a
//! strength's row or column below 4 (a plane's 16 or 8 samples at one or
//! two to a luma sample); a strength is 0 to 4, and a line is filtered
//! for one of 1 to 4, `tc0` taking 1 to 3; the threshold indices are
//! clipped to 0 to 51, and `depth` is 8 to 14 (the sequence parameter
//! set's range). The sixteen lines' loads and stores reach the samples
//! the lines do and no others: four (luma) or two (chroma) on either side
//! of an edge, across the macroblock's sixteen or eight; the samples left
//! of or above the macroblock only where that edge is filtered, which its
//! neighbour being there says. What is stored back is what was loaded,
//! filtered or as it was, so macroblocks filtered side by side - one
//! once the macroblock above and the one above right of it are - never
//! write a sample the other reads.

const common = @import("common.zig");
const checked = common.checked;
const MbInfo = common.MbInfo;
const Store = common.Store;
const tables = @import("tables.zig");

/// A picture to filter.
pub const Db = struct {
    store: *Store,
    infos: []const MbInfo,
    /// Macroblocks across, and macroblock rows of the frame.
    width: u32,
    rows: u32,
    mbaff: bool,
    field_pic: bool,
    bottom: bool,
    /// The picture's first slice: a macroblock of a lower one was not
    /// decoded in it.
    first_slice: u32,
    cat: u2,
    mbh_c: u32,
    depth_y: u5,
    depth_c: u5,
};

const Cur = struct {
    xy: u32,
    mb_x: u32,
    mb_y: u32,
    field: bool,
    info: *const MbInfo,
};

const Owner = struct { xy: u32, row: u32 };

/// Whether an edge with macroblock `xy` is filtered: decoded in this
/// picture, and in the same slice when the slice says so.
fn usable(db: *const Db, cur: *const Cur, xy: u32) bool {
    @setRuntimeSafety(checked);
    const n = &db.infos[xy];
    if (n.slice < db.first_slice) return false;
    if (cur.info.filter == 2 and n.slice != cur.info.slice) return false;
    return true;
}

/// The macroblock holding the sample `dx` macroblocks across and on row
/// `y` of the current one (-1 above), in a plane `mbh` high; its row.
fn owner(db: *const Db, cur: *const Cur, dx: i32, y: i32, mbh: u32) ?Owner {
    @setRuntimeSafety(checked);
    const nx = @as(i32, @intCast(cur.mb_x)) + dx;
    if (nx < 0 or nx >= @as(i32, @intCast(db.width))) return null;
    const ux: u32 = @intCast(nx);
    const w = db.width;
    var xy: u32 = undefined;
    var row: u32 = undefined;
    if (!db.mbaff) {
        if (y < 0) {
            const step: u32 = if (db.field_pic) 2 else 1;
            if (cur.mb_y < step) return null;
            xy = (cur.mb_y - step) * w + ux;
            row = mbh - 1;
        } else {
            xy = cur.mb_y * w + ux;
            row = @intCast(y);
        }
    } else {
        const h: i32 = @intCast(mbh);
        const pair_h = 2 * h;
        const pair_y0: i32 = @as(i32, @intCast(cur.mb_y >> 1)) * pair_h;
        const bottom: i32 = @intCast(cur.mb_y & 1);
        const y0 = if (cur.field) pair_y0 + bottom else pair_y0 + bottom * h;
        const yy = y0 + (if (cur.field) @as(i32, 2) else 1) * y;
        if (yy < 0) return null;
        const pr = @divFloor(yy, pair_h);
        const o = yy - pr * pair_h;
        const top: u32 = @as(u32, @intCast(2 * pr)) * w + ux;
        if (!usable(db, cur, top)) return null;
        if (db.infos[top].flags & common.F_FIELD != 0) {
            xy = top + @as(u32, @intCast(o & 1)) * w;
            row = @intCast(o >> 1);
        } else {
            xy = top + (if (o >= h) w else 0);
            row = @intCast(@mod(o, h));
        }
    }
    if (!usable(db, cur, xy)) return null;
    return .{ .xy = xy, .row = row };
}

inline fn blkOf(x: u32, y: u32) u32 {
    @setRuntimeSafety(checked);
    return (y >> 2) * 4 + (x >> 2);
}

fn isField(db: *const Db, n: *const MbInfo) bool {
    @setRuntimeSafety(checked);
    return db.field_pic or n.flags & common.F_FIELD != 0;
}

fn intraLike(n: *const MbInfo) bool {
    @setRuntimeSafety(checked);
    return n.flags & (common.F_INTRA | common.F_SWITCH) != 0;
}

/// Whether the 4x4 luma block (or with 8x8 transforms its 8x8 block) has
/// non-zero coefficients.
fn coded(n: *const MbInfo, blk: u32) bool {
    @setRuntimeSafety(checked);
    if (n.flags & common.F_T8X8 != 0) return n.nz8 >> @intCast((blk >> 3) * 2 + ((blk & 3) >> 1)) & 1 != 0;
    return n.nnz[blk] != 0;
}

inline fn far(a: i32, b: i32, limit: i32) bool {
    @setRuntimeSafety(checked);
    return @abs(a - b) >= limit;
}

/// Whether the motion of two blocks differs as 8.7.2.1 counts it: other
/// pictures, another number of vectors, or vectors a sample apart (or
/// `limit` quarters vertically).
fn motionDiffers(p: *const MbInfo, pb: u32, q: *const MbInfo, qb: u32, limit: i32) bool {
    @setRuntimeSafety(checked);
    const p8 = (pb >> 3) * 2 + ((pb & 3) >> 1);
    const q8 = (qb >> 3) * 2 + ((qb & 3) >> 1);
    const pr = [2]u32{ p.ref_id[0][p8], p.ref_id[1][p8] };
    const qr = [2]u32{ q.ref_id[0][q8], q.ref_id[1][q8] };
    const pm = &p.mv;
    const qm = &q.mv;
    const M = struct {
        fn apart(a: [2]i16, b: [2]i16, lim: i32) bool {
            @setRuntimeSafety(checked);
            return far(a[0], b[0], 4) or far(a[1], b[1], lim);
        }
    };
    var v = pr[0] != qr[0];
    if (!v and pr[0] != 0) v = M.apart(pm[0][pb], qm[0][qb], limit);
    if (!v) v = pr[1] != qr[1] or M.apart(pm[1][pb], qm[1][qb], limit);
    if (!v) return false;
    if (pr[0] != qr[1] or pr[1] != qr[0]) return true;
    return M.apart(pm[0][pb], qm[1][qb], limit) or M.apart(pm[1][pb], qm[0][qb], limit);
}

/// bS of the line through 4x4 block `qb` of `q` and `pb` of `p`.
fn strength(db: *const Db, q: *const MbInfo, qb: u32, p: *const MbInfo, pb: u32, mb_edge: bool, vertical: bool) u8 {
    @setRuntimeSafety(checked);
    if (intraLike(p) or intraLike(q)) {
        if (mb_edge) {
            if (!isField(db, p) and !isField(db, q)) return 4;
            if ((db.mbaff or db.field_pic) and vertical) return 4;
        }
        return 3;
    }
    if (coded(q, qb) or coded(p, pb)) return 2;
    if (db.mbaff and (p.flags ^ q.flags) & common.F_FIELD != 0) return 1;
    const limit: i32 = if (isField(db, q)) 2 else 4;
    return @intFromBool(motionDiffers(p, pb, q, qb, limit));
}

/// A macroblock's bS of a picture without macroblock pairs, a 4x4 luma
/// block at a time, and its neighbours to the left and above.
const Strengths = struct {
    /// The vertical edges left to right, each block of one top to bottom;
    /// the horizontal edges top to bottom, each block across.
    v: [4][4]u8 = @splat(@splat(0)),
    h: [4][4]u8 = @splat(@splat(0)),
    left: ?u32 = null,
    top: ?u32 = null,
};

fn strengths(db: *const Db, cur: *const Cur) Strengths {
    @setRuntimeSafety(checked);
    const q = cur.info;
    var st: Strengths = .{
        .left = if (owner(db, cur, -1, 0, 16)) |o| o.xy else null,
        .top = if (owner(db, cur, 0, -1, 16)) |o| o.xy else null,
    };
    for (0..4) |e| {
        for (0..4) |b| {
            const e32: u32 = @intCast(e);
            const b32: u32 = @intCast(b);
            const qv = b32 * 4 + e32;
            if (e == 0) {
                if (st.left) |l| st.v[0][b] = strength(db, q, qv, &db.infos[l], b32 * 4 + 3, true, true);
            } else st.v[e][b] = strength(db, q, qv, q, qv - 1, false, true);
            const qh = e32 * 4 + b32;
            if (e == 0) {
                if (st.top) |t| st.h[0][b] = strength(db, q, qh, &db.infos[t], 12 + b32, true, false);
            } else st.h[e][b] = strength(db, q, qh, q, qh - 4, false, false);
        }
    }
    return st;
}

/// Each 4x4 luma block of a macroblock in a lane of its own, in raster
/// order: whether it has coefficients (a mask), and of both lists the
/// picture it refers to and its motion vector (x and y in one lane).
const Blocks = struct {
    coded: @Vector(16, u8),
    refs: [2]@Vector(16, u32),
    mvs: [2]@Vector(16, u32),
};

/// A 4x4 block's 8x8 block, and that block's bit in `nz8`.
const eight_of: @Vector(16, i32) = .{ 0, 0, 1, 1, 0, 0, 1, 1, 2, 2, 3, 3, 2, 2, 3, 3 };
const eight_bit: @Vector(16, u8) = .{ 1, 1, 2, 2, 1, 1, 2, 2, 4, 4, 8, 8, 4, 4, 8, 8 };

/// The block across each block's left edge - the one left of it, or the
/// left macroblock's (`~`) in column 0 - and across its top edge.
const left_of: @Vector(16, i32) = .{ ~@as(i32, 3), 0, 1, 2, ~@as(i32, 7), 4, 5, 6, ~@as(i32, 11), 8, 9, 10, ~@as(i32, 15), 12, 13, 14 };
const above_of: @Vector(16, i32) = .{ ~@as(i32, 12), ~@as(i32, 13), ~@as(i32, 14), ~@as(i32, 15), 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 };
/// The lanes of the macroblock's left edge, and of its top edge.
const left_column: @Vector(16, bool) = .{ true, false, false, false, true, false, false, false, true, false, false, false, true, false, false, false };
const top_row: @Vector(16, bool) = .{ true, true, true, true, false, false, false, false, false, false, false, false, false, false, false, false };
/// Raster order (a row of blocks after another) turned into columns.
const raster_turned: @Vector(16, i32) = .{ 0, 4, 8, 12, 1, 5, 9, 13, 2, 6, 10, 14, 3, 7, 11, 15 };

fn blocksOf(n: *const MbInfo) Blocks {
    @setRuntimeSafety(checked);
    const zero: @Vector(16, u8) = @splat(0);
    const with_coefficients = if (n.flags & common.F_T8X8 != 0)
        (@as(@Vector(16, u8), @splat(@as(u8, @truncate(n.nz8)))) & eight_bit) != zero
    else
        @as(@Vector(16, u8), n.nnz[0..16].*) != zero;
    var blocks: Blocks = .{ .coded = @select(u8, with_coefficients, @as(@Vector(16, u8), @splat(0xFF)), zero), .refs = undefined, .mvs = undefined };
    inline for (0..2) |list| {
        blocks.refs[list] = @shuffle(u32, @as(@Vector(4, u32), n.ref_id[list]), undefined, eight_of);
        blocks.mvs[list] = @bitCast(n.mv[list]);
    }
    return blocks;
}

/// The blocks across each of `own`'s edges on one side: its own, or
/// `other`'s (the neighbouring macroblock's) at the macroblock's edge, as
/// `across` (`left_of`, `above_of`) says.
fn blocksAcross(own: *const Blocks, other: *const Blocks, comptime across: @Vector(16, i32)) Blocks {
    @setRuntimeSafety(checked);
    var blocks: Blocks = .{ .coded = @shuffle(u8, own.coded, other.coded, across), .refs = undefined, .mvs = undefined };
    inline for (0..2) |list| {
        blocks.refs[list] = @shuffle(u32, own.refs[list], other.refs[list], across);
        blocks.mvs[list] = @shuffle(u32, own.mvs[list], other.mvs[list], across);
    }
    return blocks;
}

/// Where two vectors are a sample apart, or `limits`' quarters: each
/// component's difference (saturated, which keeps its size past the
/// limits) against its limit.
fn apart(a: @Vector(16, u32), b: @Vector(16, u32), limits: @Vector(32, u16)) @Vector(16, bool) {
    @setRuntimeSafety(checked);
    const a_parts: @Vector(32, i16) = @bitCast(a);
    const b_parts: @Vector(32, i16) = @bitCast(b);
    const beyond: @Vector(32, u16) = @select(u16, @abs(a_parts -| b_parts) >= limits, @as(@Vector(32, u16), @splat(0xFFFF)), @as(@Vector(32, u16), @splat(0)));
    return @as(@Vector(16, u32), @bitCast(beyond)) != @as(@Vector(16, u32), @splat(0));
}

/// bS of the lines between blocks `q` and blocks `p` across them, of
/// macroblocks neither of which is intra (8.7.2.1, as `strength` and
/// `motionDiffers` have it): 2 where either has coefficients, else 1
/// where their motion differs.
fn interStrengths(q: *const Blocks, p: *const Blocks, limit_y: u16) @Vector(16, u8) {
    @setRuntimeSafety(checked);
    var limits: @Vector(32, u16) = undefined;
    inline for (0..16) |k| {
        limits[2 * k] = 4;
        limits[2 * k + 1] = limit_y;
    }
    const zero: @Vector(16, u32) = @splat(0);
    const differs = (p.refs[0] != q.refs[0]) | ((p.refs[0] != zero) & apart(p.mvs[0], q.mvs[0], limits)) |
        (p.refs[1] != q.refs[1]) | apart(p.mvs[1], q.mvs[1], limits);
    const crossed = (p.refs[0] != q.refs[1]) | (p.refs[1] != q.refs[0]) |
        apart(p.mvs[0], q.mvs[1], limits) | apart(p.mvs[1], q.mvs[0], limits);
    const moved = @select(u8, differs & crossed, @as(@Vector(16, u8), @splat(1)), @as(@Vector(16, u8), @splat(0)));
    return @select(u8, (q.coded | p.coded) != @as(@Vector(16, u8), @splat(0)), @as(@Vector(16, u8), @splat(2)), moved);
}

/// `strengths` every block of an edge's direction at once, for a picture
/// without macroblock pairs.
fn strengthsLanes(db: *const Db, cur: *const Cur) Strengths {
    @setRuntimeSafety(checked);
    const q = cur.info;
    var st: Strengths = .{
        .left = if (owner(db, cur, -1, 0, 16)) |o| o.xy else null,
        .top = if (owner(db, cur, 0, -1, 16)) |o| o.xy else null,
    };
    const left = if (st.left) |l| &db.infos[l] else null;
    const top = if (st.top) |t| &db.infos[t] else null;
    // An intra macroblock edge: 4 between two frame macroblocks, and in a
    // picture of fields down a vertical one; else 3.
    const field_q = isField(db, q);
    const intra_left: u8 = if (left) |l| (if (db.field_pic or (!isField(db, l) and !field_q)) 4 else 3) else 0;
    const intra_top: u8 = if (top) |t| (if (!isField(db, t) and !field_q) 4 else 3) else 0;
    if (intraLike(q)) {
        st.v = .{ @splat(intra_left), @splat(3), @splat(3), @splat(3) };
        st.h = .{ @splat(intra_top), @splat(3), @splat(3), @splat(3) };
        return st;
    }
    const own = blocksOf(q);
    const limit_y: u16 = if (field_q) 2 else 4;
    const zero: @Vector(16, u8) = @splat(0);
    {
        const other = if (left) |l| blocksOf(l) else own;
        var bs = interStrengths(&own, &blocksAcross(&own, &other, left_of), limit_y);
        if (left == null) {
            bs = @select(u8, left_column, zero, bs);
        } else if (intraLike(left.?)) {
            bs = @select(u8, left_column, @as(@Vector(16, u8), @splat(intra_left)), bs);
        }
        st.v = @bitCast(@shuffle(u8, bs, undefined, raster_turned));
    }
    {
        const other = if (top) |t| blocksOf(t) else own;
        var bs = interStrengths(&own, &blocksAcross(&own, &other, above_of), limit_y);
        if (top == null) {
            bs = @select(u8, top_row, zero, bs);
        } else if (intraLike(top.?)) {
            bs = @select(u8, top_row, @as(@Vector(16, u8), @splat(intra_top)), bs);
        }
        st.h = @bitCast(bs);
    }
    return st;
}

inline fn clip3(lo: i32, hi: i32, v: i32) i32 {
    @setRuntimeSafety(checked);
    return if (v < lo) lo else if (v > hi) hi else v;
}

// --- sixteen lines at once: 8-bit samples --------------------------------------

/// Whether the machine works on sixteen samples at once. One that would
/// take a vector's lanes one at a time filters a line at a time, which
/// skips what a line does not need.
const has_lanes = (@import("std").simd.suggestVectorLength(u8) orelse 0) >= 16;

/// Sixteen samples, a line's each, and the same widened.
const V = @Vector(16, u8);
const W = @Vector(16, i16);
const U = @Vector(16, u16);

/// Which of an edge's four strengths each of its sixteen lanes takes:
/// four lines a block (luma, and 4:2:2 chroma down a vertical edge), or
/// two planes' eight lines, two a block (4:2:0 chroma, and 4:2:2 chroma
/// along a horizontal edge: Cb in lanes 0 to 7, Cr in 8 to 15).
const by_fours: @Vector(16, i32) = .{ 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3 };
const by_twos: @Vector(16, i32) = .{ 0, 0, 1, 1, 2, 2, 3, 3, 0, 0, 1, 1, 2, 2, 3, 3 };
/// Lanes 0 to 7.
const upper_half: @Vector(16, bool) = .{ true, true, true, true, true, true, true, true, false, false, false, false, false, false, false, false };

/// The thresholds of an edge of 8-bit samples.
const Edge8 = struct { alpha: u8, beta: u8, index_a: usize };

/// What sixteen lines of an edge are filtered with, a lane each: alpha,
/// beta and the tc0 of a bS of 1 to 3; and masks (all ones or zero) of
/// the lanes whose bS is not 0, and is 4.
const Lines = struct {
    alpha: V,
    beta: V,
    tc0: V,
    on: V,
    strong: V,
};

/// The lines of an edge whose four blocks have strengths `bs`: lane `i`
/// takes block `segments[i]`'s, lanes 0 to 7 the thresholds `upper` and
/// 8 to 15 `lower`.
fn linesOf(bs: [4]u8, comptime segments: @Vector(16, i32), upper: Edge8, lower: Edge8) Lines {
    @setRuntimeSafety(checked);
    // The four in every 32-bit lane, then each lane's picked out.
    const four: V = @bitCast(@as(@Vector(4, u32), @splat(@as(u32, @bitCast(bs)))));
    const strengths_of: V = @shuffle(u8, four, undefined, segments);
    const tc_upper = &tables.tc0[upper.index_a];
    const tc_lower = &tables.tc0[lower.index_a];
    var tc0_by_bs: [3]V = undefined;
    inline for (0..3) |k| tc0_by_bs[k] = @select(u8, upper_half, @as(V, @splat(tc_upper[k])), @as(V, @splat(tc_lower[k])));
    const tc0 = @select(u8, strengths_of == @as(V, @splat(1)), tc0_by_bs[0], @select(u8, strengths_of == @as(V, @splat(2)), tc0_by_bs[1], tc0_by_bs[2]));
    return .{
        .alpha = @select(u8, upper_half, @as(V, @splat(upper.alpha)), @as(V, @splat(lower.alpha))),
        .beta = @select(u8, upper_half, @as(V, @splat(upper.beta)), @as(V, @splat(lower.beta))),
        .tc0 = tc0,
        .on = maskOf(strengths_of != @as(V, @splat(0))),
        .strong = maskOf(strengths_of == @as(V, @splat(4))),
    };
}

inline fn maskOf(on: @Vector(16, bool)) V {
    @setRuntimeSafety(checked);
    return @select(u8, on, @as(V, @splat(0xFF)), @as(V, @splat(0)));
}

/// `a` in the lanes `mask` has, `b` in the others.
inline fn pick(mask: V, a: V, b: V) V {
    @setRuntimeSafety(checked);
    return (a & mask) | (b & ~mask);
}

inline fn absDiff(a: V, b: V) V {
    @setRuntimeSafety(checked);
    return @max(a, b) - @min(a, b);
}

inline fn widen(v: V) W {
    @setRuntimeSafety(checked);
    return @intCast(v);
}

inline fn widenU(v: V) U {
    @setRuntimeSafety(checked);
    return @intCast(v);
}

/// `v` clipped to -`limit`..`limit`.
inline fn clampTo(v: W, limit: W) W {
    @setRuntimeSafety(checked);
    return @max(@min(v, limit), -limit);
}

/// `v` clipped to a sample's 0..255.
inline fn sampleOf(v: W) V {
    @setRuntimeSafety(checked);
    return @intCast(@max(@min(v, @as(W, @splat(255))), @as(W, @splat(0))));
}

/// A filtered sample's value, which its formula keeps inside 0..255.
inline fn narrow(v: anytype) V {
    @setRuntimeSafety(checked);
    return @intCast(v);
}

/// Sixteen lines of a luma edge, p3 to q3 in `samples` (a vector each, a
/// lane a line), each filtered as `line` filters one: both filters worked
/// out for every lane, each kept where the lane's bS takes it. False when
/// no line is filtered.
fn lumaLines(samples: *[8]V, lines: Lines) bool {
    @setRuntimeSafety(checked);
    const p3 = samples[0];
    const p2 = samples[1];
    const p1 = samples[2];
    const p0 = samples[3];
    const q0 = samples[4];
    const q1 = samples[5];
    const q2 = samples[6];
    const q3 = samples[7];
    const across = absDiff(p0, q0);
    const on = lines.on & maskOf(across < lines.alpha) & maskOf(absDiff(p1, p0) < lines.beta) & maskOf(absDiff(q1, q0) < lines.beta);
    if (@reduce(.Or, on) == 0) return false;
    const ap = maskOf(absDiff(p2, p0) < lines.beta);
    const aq = maskOf(absDiff(q2, q0) < lines.beta);
    const normal = on & ~lines.strong;
    const strong = on & lines.strong;
    var out = samples.*;
    if (@reduce(.Or, normal) != 0) {
        // bS 1 to 3: tc is tc0 and one for each side whose p2 or q2 is
        // near (a mask is -1).
        const tc0 = lines.tc0;
        const tc = widen(tc0 -% ap -% aq);
        const wp0 = widen(p0);
        const wq0 = widen(q0);
        const wp1 = widen(p1);
        const wq1 = widen(q1);
        const delta = clampTo((((wq0 - wp0) << @splat(2)) + (wp1 - wq1) + @as(W, @splat(4))) >> @splat(3), tc);
        out[3] = pick(normal, sampleOf(wp0 + delta), p0);
        out[4] = pick(normal, sampleOf(wq0 - delta), q0);
        const mean = (wp0 + wq0 + @as(W, @splat(1))) >> @splat(1);
        const wtc0 = widen(tc0);
        out[2] = pick(normal & ap, narrow(wp1 + clampTo((widen(p2) + mean - (wp1 << @splat(1))) >> @splat(1), wtc0)), p1);
        out[5] = pick(normal & aq, narrow(wq1 + clampTo((widen(q2) + mean - (wq1 << @splat(1))) >> @splat(1), wtc0)), q1);
    }
    if (@reduce(.Or, strong) != 0) {
        // bS 4: three samples a side where that side is smooth and the
        // step small, else one.
        const near = maskOf(across < (lines.alpha >> @splat(2)) + @as(V, @splat(2)));
        const strong_p = strong & ap & near;
        const strong_q = strong & aq & near;
        const up3 = widenU(p3);
        const up2 = widenU(p2);
        const up1 = widenU(p1);
        const up0 = widenU(p0);
        const uq0 = widenU(q0);
        const uq1 = widenU(q1);
        const uq2 = widenU(q2);
        const uq3 = widenU(q3);
        const two: U = @splat(2);
        const four: U = @splat(4);
        const middle_p = up1 + up0 + uq0;
        const middle_q = up0 + uq0 + uq1;
        out[3] = pick(strong_p, narrow((up2 + (middle_p << @splat(1)) + uq1 + four) >> @splat(3)), pick(strong, narrow(((up1 << @splat(1)) + up0 + uq1 + two) >> @splat(2)), out[3]));
        out[2] = pick(strong_p, narrow((up2 + middle_p + two) >> @splat(2)), out[2]);
        out[1] = pick(strong_p, narrow((((up3 + up2) << @splat(1)) + up2 + middle_p + four) >> @splat(3)), out[1]);
        out[4] = pick(strong_q, narrow((up1 + (middle_q << @splat(1)) + uq2 + four) >> @splat(3)), pick(strong, narrow(((uq1 << @splat(1)) + uq0 + up1 + two) >> @splat(2)), out[4]));
        out[5] = pick(strong_q, narrow((middle_q + uq2 + two) >> @splat(2)), out[5]);
        out[6] = pick(strong_q, narrow((((uq3 + uq2) << @splat(1)) + uq2 + middle_q + four) >> @splat(3)), out[6]);
    }
    samples.* = out;
    return true;
}

/// Sixteen lines of a chroma edge, p1 to q1 in `samples`, filtered as
/// `line` filters one in chroma's way: p0 and q0 alone. False when no line
/// is.
fn chromaLines(samples: *[4]V, lines: Lines) bool {
    @setRuntimeSafety(checked);
    const p1 = samples[0];
    const p0 = samples[1];
    const q0 = samples[2];
    const q1 = samples[3];
    const on = lines.on & maskOf(absDiff(p0, q0) < lines.alpha) & maskOf(absDiff(p1, p0) < lines.beta) & maskOf(absDiff(q1, q0) < lines.beta);
    if (@reduce(.Or, on) == 0) return false;
    const normal = on & ~lines.strong;
    const strong = on & lines.strong;
    var out_p0 = p0;
    var out_q0 = q0;
    if (@reduce(.Or, normal) != 0) {
        const tc = widen(lines.tc0 + @as(V, @splat(1)));
        const wp0 = widen(p0);
        const wq0 = widen(q0);
        const delta = clampTo((((wq0 - wp0) << @splat(2)) + (widen(p1) - widen(q1)) + @as(W, @splat(4))) >> @splat(3), tc);
        out_p0 = pick(normal, sampleOf(wp0 + delta), p0);
        out_q0 = pick(normal, sampleOf(wq0 - delta), q0);
    }
    if (@reduce(.Or, strong) != 0) {
        const up1 = widenU(p1);
        const uq1 = widenU(q1);
        const two: U = @splat(2);
        out_p0 = pick(strong, narrow(((up1 << @splat(1)) + widenU(p0) + uq1 + two) >> @splat(2)), out_p0);
        out_q0 = pick(strong, narrow(((uq1 << @splat(1)) + widenU(q0) + up1 + two) >> @splat(2)), out_q0);
    }
    samples[1] = out_p0;
    samples[2] = out_q0;
    return true;
}

/// The shuffle that interleaves the first halves (or the second, `high`)
/// of two vectors of `n`: a[0], b[0], a[1], b[1] ... - one instruction
/// for vectors of 8, 16, 32 and 64 bits a lane (NEON's ZIP1 and ZIP2,
/// SSE's PUNPCKL and PUNPCKH).
fn zipMask(comptime n: usize, comptime high: bool) @Vector(n, i32) {
    var mask: [n]i32 = undefined;
    const base: i32 = if (high) n / 2 else 0;
    for (0..n / 2) |k| {
        mask[2 * k] = base + @as(i32, @intCast(k));
        mask[2 * k + 1] = ~(base + @as(i32, @intCast(k)));
    }
    return mask;
}

inline fn zip(comptime T: type, comptime n: usize, comptime high: bool, a: @Vector(n, T), b: @Vector(n, T)) @Vector(n, T) {
    return @shuffle(T, a, b, zipMask(n, high));
}

/// Two vectors of 16 bytes interleaved `T` (u16, u32, u64) at a time.
inline fn zipAs(comptime T: type, comptime high: bool, a: V, b: V) V {
    const n = 16 / @sizeOf(T);
    return @bitCast(zip(T, n, high, @as(@Vector(n, T), @bitCast(a)), @as(@Vector(n, T), @bitCast(b))));
}

/// The eight bytes of half of `v`.
inline fn halfOf(v: V, comptime high: bool) [8]u8 {
    const words: @Vector(2, u64) = @bitCast(v);
    return @bitCast(words[@intFromBool(high)]);
}

/// p3 to q3 across a vertical edge, from four samples left of it, of
/// sixteen rows: rows 0 to 7 from `upper`, 8 to 15 from `lower`, each
/// `pitch` below the one before. A vector a column, a lane a row: the
/// rows turned across in four rounds of interleaving, of single samples,
/// pairs, fours and eights.
inline fn loadColumns8(upper: [*]const u8, lower: [*]const u8, pitch: usize) [8]V {
    @setRuntimeSafety(checked);
    var rows: [16]@Vector(8, u8) = undefined;
    inline for (0..8) |r| {
        rows[r] = (upper + r * pitch)[0..8].*;
        rows[8 + r] = (lower + r * pitch)[0..8].*;
    }
    // A column's samples of rows 2i and 2i + 1 side by side.
    var pairs: [8]V = undefined;
    inline for (0..8) |i| pairs[i] = @shuffle(u8, rows[2 * i], rows[2 * i + 1], zipMask(16, false));
    // Of rows 4k to 4k + 3: columns 0 to 3, and 4 to 7.
    var fours_left: [4]V = undefined;
    var fours_right: [4]V = undefined;
    inline for (0..4) |k| {
        fours_left[k] = zipAs(u16, false, pairs[2 * k], pairs[2 * k + 1]);
        fours_right[k] = zipAs(u16, true, pairs[2 * k], pairs[2 * k + 1]);
    }
    // Of rows 0 to 7 (and 8 to 15): two columns each.
    var eights: [2][4]V = undefined;
    inline for (0..2) |h| {
        eights[h][0] = zipAs(u32, false, fours_left[2 * h], fours_left[2 * h + 1]);
        eights[h][1] = zipAs(u32, true, fours_left[2 * h], fours_left[2 * h + 1]);
        eights[h][2] = zipAs(u32, false, fours_right[2 * h], fours_right[2 * h + 1]);
        eights[h][3] = zipAs(u32, true, fours_right[2 * h], fours_right[2 * h + 1]);
    }
    var columns: [8]V = undefined;
    inline for (0..4) |m| {
        columns[2 * m] = zipAs(u64, false, eights[0][m], eights[1][m]);
        columns[2 * m + 1] = zipAs(u64, true, eights[0][m], eights[1][m]);
    }
    return columns;
}

/// `loadColumns8`'s columns back into their rows.
inline fn storeColumns8(upper: [*]u8, lower: [*]u8, pitch: usize, columns: [8]V) void {
    @setRuntimeSafety(checked);
    // Columns 2i and 2i + 1 of each row side by side: rows 0 to 7, 8 to 15.
    var pairs: [2][4]V = undefined;
    inline for (0..4) |i| {
        pairs[0][i] = zip(u8, 16, false, columns[2 * i], columns[2 * i + 1]);
        pairs[1][i] = zip(u8, 16, true, columns[2 * i], columns[2 * i + 1]);
    }
    inline for (0..2) |h| {
        const base = if (h == 0) upper else lower;
        // Columns 0 to 3 and 4 to 7 of rows 0 to 3, then 4 to 7.
        const left_first = zipAs(u16, false, pairs[h][0], pairs[h][1]);
        const left_last = zipAs(u16, true, pairs[h][0], pairs[h][1]);
        const right_first = zipAs(u16, false, pairs[h][2], pairs[h][3]);
        const right_last = zipAs(u16, true, pairs[h][2], pairs[h][3]);
        const rows = [4]V{
            zipAs(u32, false, left_first, right_first),
            zipAs(u32, true, left_first, right_first),
            zipAs(u32, false, left_last, right_last),
            zipAs(u32, true, left_last, right_last),
        };
        inline for (0..4) |j| {
            (base + (2 * j) * pitch)[0..8].* = halfOf(rows[j], false);
            (base + (2 * j + 1) * pitch)[0..8].* = halfOf(rows[j], true);
        }
    }
}

/// The four bytes at `at`, as a 32-bit word in memory's order.
inline fn word(at: [*]const u8) u32 {
    @setRuntimeSafety(checked);
    const bytes: *align(1) const u32 = @ptrCast(at);
    return bytes.*;
}

/// p1 to q1 across a vertical edge, from two samples left of it, of
/// sixteen rows: 0 to 7 from `upper`, `upper_pitch` apart, 8 to 15 from
/// `lower`, `lower_pitch` apart. Four rows a vector, each block of four
/// by four turned in one shuffle, then two rounds of interleaving.
inline fn loadColumns4(upper: [*]const u8, lower: [*]const u8, upper_pitch: usize, lower_pitch: usize) [4]V {
    @setRuntimeSafety(checked);
    const turn: @Vector(16, i32) = .{ 0, 4, 8, 12, 1, 5, 9, 13, 2, 6, 10, 14, 3, 7, 11, 15 };
    var blocks: [4]V = undefined;
    inline for (0..4) |k| {
        const base = if (k < 2) upper else lower;
        const pitch = if (k < 2) upper_pitch else lower_pitch;
        const first = (k & 1) * 4;
        var words: @Vector(4, u32) = undefined;
        inline for (0..4) |j| words[j] = word(base + (first + j) * pitch);
        blocks[k] = @shuffle(u8, @as(V, @bitCast(words)), undefined, turn);
    }
    const upper_first = zipAs(u32, false, blocks[0], blocks[1]);
    const upper_last = zipAs(u32, true, blocks[0], blocks[1]);
    const lower_first = zipAs(u32, false, blocks[2], blocks[3]);
    const lower_last = zipAs(u32, true, blocks[2], blocks[3]);
    return .{
        zipAs(u64, false, upper_first, lower_first),
        zipAs(u64, true, upper_first, lower_first),
        zipAs(u64, false, upper_last, lower_last),
        zipAs(u64, true, upper_last, lower_last),
    };
}

/// p0 and q0 of `loadColumns4`'s rows back, from `upper` and `lower` at
/// p0.
inline fn storeColumns2(upper: [*]u8, lower: [*]u8, upper_pitch: usize, lower_pitch: usize, p0: V, q0: V) void {
    @setRuntimeSafety(checked);
    const first: @Vector(8, u16) = @bitCast(zip(u8, 16, false, p0, q0));
    const last: @Vector(8, u16) = @bitCast(zip(u8, 16, true, p0, q0));
    inline for (0..8) |r| {
        @as(*align(1) u16, @ptrCast(upper + r * upper_pitch)).* = first[r];
        @as(*align(1) u16, @ptrCast(lower + r * lower_pitch)).* = last[r];
    }
}

/// Eight samples from `left` and eight from `right` as one vector.
inline fn twoHalves(left: [*]const u8, right: [*]const u8) V {
    @setRuntimeSafety(checked);
    const first: @Vector(8, u8) = left[0..8].*;
    const second: @Vector(8, u8) = right[0..8].*;
    return @shuffle(u8, first, second, @Vector(16, i32){ 0, 1, 2, 3, 4, 5, 6, 7, ~@as(i32, 0), ~@as(i32, 1), ~@as(i32, 2), ~@as(i32, 3), ~@as(i32, 4), ~@as(i32, 5), ~@as(i32, 6), ~@as(i32, 7) });
}

pub fn Deblock(comptime P: type) type {
    return struct {
        /// The thresholds of an edge, from the two macroblocks' QPs.
        const Limits = struct {
            alpha: i32,
            beta: i32,
            index_a: usize,
            scale: u5,
        };

        fn limits(cur: *const MbInfo, qp_p: i32, qp_q: i32, depth: u5) Limits {
            @setRuntimeSafety(checked);
            const av = (qp_p + qp_q + 1) >> 1;
            const ia: usize = @intCast(clip3(0, 51, av + cur.alpha_off));
            const ib: usize = @intCast(clip3(0, 51, av + cur.beta_off));
            const sc: u5 = depth - 8;
            return .{
                .alpha = @as(i32, tables.alpha[ia]) << sc,
                .beta = @as(i32, tables.beta[ib]) << sc,
                .index_a = ia,
                .scale = sc,
            };
        }

        /// One line across an edge: q0 at `q0`, the samples `d` apart.
        fn line(s: [*]P, q0: usize, d: usize, bs: u8, lim: Limits, chroma_style: bool, max: i32) void {
            @setRuntimeSafety(checked);
            const alpha = lim.alpha;
            const beta = lim.beta;
            const p0: i32 = s[q0 - d];
            const p1: i32 = s[q0 - 2 * d];
            const q0v: i32 = s[q0];
            const q1: i32 = s[q0 + d];
            if (!(@abs(p0 - q0v) < alpha and @abs(p1 - p0) < beta and @abs(q1 - q0v) < beta)) return;
            if (chroma_style) {
                if (bs < 4) {
                    const tc = (@as(i32, tables.tc0[lim.index_a][bs - 1]) << lim.scale) + 1;
                    const delta = clip3(-tc, tc, (((q0v - p0) << 2) + (p1 - q1) + 4) >> 3);
                    s[q0 - d] = @intCast(clip3(0, max, p0 + delta));
                    s[q0] = @intCast(clip3(0, max, q0v - delta));
                } else {
                    s[q0 - d] = @intCast((2 * p1 + p0 + q1 + 2) >> 2);
                    s[q0] = @intCast((2 * q1 + q0v + p1 + 2) >> 2);
                }
                return;
            }
            const p2: i32 = s[q0 - 3 * d];
            const q2: i32 = s[q0 + 2 * d];
            const ap = @abs(p2 - p0) < beta;
            const aq = @abs(q2 - q0v) < beta;
            if (bs < 4) {
                const tc0 = @as(i32, tables.tc0[lim.index_a][bs - 1]) << lim.scale;
                const tc = tc0 + @intFromBool(ap) + @intFromBool(aq);
                const delta = clip3(-tc, tc, (((q0v - p0) << 2) + (p1 - q1) + 4) >> 3);
                const avg = (p0 + q0v + 1) >> 1;
                if (ap) s[q0 - 2 * d] = @intCast(p1 + clip3(-tc0, tc0, (p2 + avg - (p1 << 1)) >> 1));
                if (aq) s[q0 + d] = @intCast(q1 + clip3(-tc0, tc0, (q2 + avg - (q1 << 1)) >> 1));
                s[q0 - d] = @intCast(clip3(0, max, p0 + delta));
                s[q0] = @intCast(clip3(0, max, q0v - delta));
                return;
            }
            const near = @abs(p0 - q0v) < ((alpha >> 2) + 2);
            if (ap and near) {
                const p3: i32 = s[q0 - 4 * d];
                s[q0 - d] = @intCast((p2 + 2 * p1 + 2 * p0 + 2 * q0v + q1 + 4) >> 3);
                s[q0 - 2 * d] = @intCast((p2 + p1 + p0 + q0v + 2) >> 2);
                s[q0 - 3 * d] = @intCast((2 * p3 + 3 * p2 + p1 + p0 + q0v + 4) >> 3);
            } else s[q0 - d] = @intCast((2 * p1 + p0 + q1 + 2) >> 2);
            if (aq and near) {
                const q3: i32 = s[q0 + 3 * d];
                s[q0] = @intCast((p1 + 2 * p0 + 2 * q0v + 2 * q1 + q2 + 4) >> 3);
                s[q0 + d] = @intCast((p0 + q0v + q1 + q2 + 2) >> 2);
                s[q0 + 2 * d] = @intCast((2 * q3 + 3 * q2 + q1 + q0v + p0 + 4) >> 3);
            } else s[q0] = @intCast((2 * q1 + q0v + p1 + 2) >> 2);
        }

        /// A plane as the edges of the current macroblock see it.
        const Plane = struct {
            s: [*]P,
            stride: usize,
            p: usize,
            /// Chroma of 4:2:0 or 4:2:2: its own filter, and its samples
            /// stand for SubWidthC x SubHeightC luma samples.
            chroma: bool,
            mbw: u32,
            mbh: u32,
            sw: u32,
            sh: u32,
            x0: usize,
            y0: usize,
            step: usize,
            depth: u5,
            max: i32,
        };

        fn qpOf(n: *const MbInfo, p: usize) i32 {
            @setRuntimeSafety(checked);
            return if (p == 0) n.qp else n.qpc[p - 1];
        }

        /// The whole picture, macroblock by macroblock.
        pub fn picture(db: *const Db) void {
            pictureWith(db, true);
        }

        /// The whole picture, sixteen lines at once where `lanes` and the
        /// samples allow (`macroblockWith`), else a line at a time.
        fn pictureWith(db: *const Db, comptime lanes: bool) void {
            @setRuntimeSafety(checked);
            const w = db.width;
            if (db.field_pic) {
                const par: u32 = @intFromBool(db.bottom);
                for (0..db.rows / 2) |fy| {
                    for (0..w) |x| macroblockWith(db, @intCast(x), @intCast(2 * fy + par), lanes);
                }
            } else if (db.mbaff) {
                for (0..db.rows / 2) |py| {
                    for (0..w) |x| {
                        macroblockWith(db, @intCast(x), @intCast(2 * py), lanes);
                        macroblockWith(db, @intCast(x), @intCast(2 * py + 1), lanes);
                    }
                }
            } else {
                for (0..db.rows) |y| {
                    for (0..w) |x| macroblockWith(db, @intCast(x), @intCast(y), lanes);
                }
            }
        }

        /// Rows `from` to `to` (not included) of a frame without field
        /// macroblock pairs, each once the row below it was decoded: its
        /// intra prediction takes this one's samples unfiltered.
        pub fn rows(db: *const Db, from: u32, to: u32) void {
            @setRuntimeSafety(checked);
            for (from..to) |y| {
                for (0..db.width) |x| macroblock(db, @intCast(x), @intCast(y));
            }
        }

        /// The edges of macroblock (`mb_x`, `mb_y`): its left and top
        /// edges and those inside it, luma and chroma. Macroblocks that
        /// share no samples may be filtered side by side: one once the
        /// macroblock above and the one above right of it are.
        pub fn macroblock(db: *const Db, mb_x: u32, mb_y: u32) void {
            macroblockWith(db, mb_x, mb_y, true);
        }

        /// A macroblock's edges: 8-bit samples of a picture without
        /// macroblock pairs sixteen lines at once where `lanes` and the
        /// machine has them (`macroblockLines`), everything else a line
        /// at a time.
        fn macroblockWith(db: *const Db, mb_x: u32, mb_y: u32, comptime lanes: bool) void {
            @setRuntimeSafety(checked);
            const xy = mb_y * db.width + mb_x;
            const info = &db.infos[xy];
            if (info.slice < db.first_slice or info.filter == 1) return;
            const cur: Cur = .{
                .xy = xy,
                .mb_x = mb_x,
                .mb_y = mb_y,
                .field = db.field_pic or (db.mbaff and info.flags & common.F_FIELD != 0),
                .info = info,
            };
            const t8 = info.flags & common.F_T8X8 != 0;
            if (P == u8 and lanes and has_lanes and !db.mbaff and db.depth_y == 8 and (db.cat == 0 or db.depth_c == 8)) {
                const known = strengthsLanes(db, &cur);
                macroblockLines(db, &cur, &known);
                return;
            }
            const st: ?Strengths = if (db.mbaff) null else strengths(db, &cur);
            const planes: usize = if (db.cat == 0) 1 else 3;
            for (0..planes) |p| {
                const chroma = p > 0 and db.cat != 3;
                const mbw: u32 = if (chroma) 8 else 16;
                const mbh: u32 = if (chroma) db.mbh_c else 16;
                const s = db.store;
                const depth = if (p == 0) db.depth_y else db.depth_c;
                var pl: Plane = .{
                    .s = @ptrCast(@alignCast(s.planes[p])),
                    .stride = s.stride[p],
                    .p = p,
                    .chroma = chroma,
                    .mbw = mbw,
                    .mbh = mbh,
                    .sw = if (chroma) 2 else 1,
                    .sh = if (chroma and db.cat == 1) 2 else 1,
                    .x0 = mb_x * mbw,
                    .y0 = undefined,
                    .step = if (cur.field) 2 else 1,
                    .depth = depth,
                    .max = (@as(i32, 1) << depth) - 1,
                };
                pl.y0 = if (cur.field) mbh * (mb_y & ~@as(u32, 1)) + (mb_y & 1) else mbh * mb_y;
                // Luma's internal edges are its transform's: every 4 or 8;
                // chroma's are always every 4.
                var e: u32 = 0;
                while (e < mbw) : (e += 4) {
                    if (!chroma and t8 and e & 4 != 0) continue;
                    if (st) |*known| verticalKnown(db, &cur, &pl, e, known) else vertical(db, &cur, &pl, e);
                }
                e = 0;
                while (e < mbh) : (e += 4) {
                    if (!chroma and t8 and e & 4 != 0) continue;
                    if (st) |*known| horizontalKnown(db, &cur, &pl, e, known) else horizontal(db, &cur, &pl, e);
                }
            }
        }

        /// An edge's thresholds of 8-bit samples of plane `p`, `pn` the
        /// macroblock on its other side.
        fn edge8(q: *const MbInfo, pn: *const MbInfo, p: usize) Edge8 {
            @setRuntimeSafety(checked);
            const lim = limits(q, qpOf(pn, p), qpOf(q, p), 8);
            return .{ .alpha = @intCast(lim.alpha), .beta = @intCast(lim.beta), .index_a = lim.index_a };
        }

        /// A macroblock of 8-bit samples whose strengths are known, every
        /// edge sixteen lines at once: luma's (and with 4:4:4 Cb's and
        /// Cr's) in `lumaLines`, a vertical edge's rows turned into
        /// columns and back (`loadColumns8`), a horizontal edge's rows
        /// loaded as they are; then chroma's (`chromaMacroblock`).
        fn macroblockLines(db: *const Db, cur: *const Cur, st: *const Strengths) void {
            @setRuntimeSafety(checked);
            const q = cur.info;
            const s = db.store;
            const t8 = q.flags & common.F_T8X8 != 0;
            // Luma's internal edges are its transform's: every 4 or 8.
            const edge_step: u32 = if (t8) 8 else 4;
            const step: usize = if (cur.field) 2 else 1;
            const y0: usize = if (cur.field) 16 * (cur.mb_y & ~@as(u32, 1)) + (cur.mb_y & 1) else 16 * cur.mb_y;
            const planes: usize = if (db.cat == 3) 3 else 1;
            for (0..planes) |p| {
                const stride = s.stride[p];
                const pitch = step * stride;
                const corner = s.planes[p] + y0 * stride + cur.mb_x * 16;
                var e: u32 = 0;
                while (e < 16) : (e += edge_step) {
                    const bs = st.v[e >> 2];
                    if (@as(u32, @bitCast(bs)) == 0) continue;
                    const pn = if (e == 0) &db.infos[st.left orelse continue] else q;
                    const edge = edge8(q, pn, p);
                    const at = corner + e - 4;
                    var samples = loadColumns8(at, at + 8 * pitch, pitch);
                    if (lumaLines(&samples, linesOf(bs, by_fours, edge, edge))) storeColumns8(at, at + 8 * pitch, pitch, samples);
                }
                e = 0;
                while (e < 16) : (e += edge_step) {
                    const bs = st.h[e >> 2];
                    if (@as(u32, @bitCast(bs)) == 0) continue;
                    const pn = if (e == 0) &db.infos[st.top orelse continue] else q;
                    const edge = edge8(q, pn, p);
                    // p3's row.
                    const at = corner + e * pitch - 4 * pitch;
                    var samples: [8]V = undefined;
                    inline for (0..8) |i| samples[i] = (at + i * pitch)[0..16].*;
                    if (lumaLines(&samples, linesOf(bs, by_fours, edge, edge))) {
                        inline for (1..7) |i| (at + i * pitch)[0..16].* = samples[i];
                    }
                }
            }
            if (db.cat == 1 or db.cat == 2) chromaMacroblock(db, cur, st);
        }

        /// Cb's and Cr's edges of a macroblock of 4:2:0 or 4:2:2, sixteen
        /// lines at once in `chromaLines`: a horizontal edge's eight
        /// columns of Cb and eight of Cr together, and a vertical edge's
        /// rows - Cb's eight and Cr's eight with 4:2:0, a plane's sixteen
        /// with 4:2:2 - turned into columns (`loadColumns4`).
        fn chromaMacroblock(db: *const Db, cur: *const Cur, st: *const Strengths) void {
            @setRuntimeSafety(checked);
            const q = cur.info;
            const s = db.store;
            const mbh = db.mbh_c;
            const step: usize = if (cur.field) 2 else 1;
            const y0: usize = if (cur.field) mbh * (cur.mb_y & ~@as(u32, 1)) + (cur.mb_y & 1) else mbh * cur.mb_y;
            const pitch_b = step * s.stride[1];
            const pitch_r = step * s.stride[2];
            const cb = s.planes[1] + y0 * s.stride[1] + cur.mb_x * 8;
            const cr = s.planes[2] + y0 * s.stride[2] + cur.mb_x * 8;
            // Vertical edges at 0 and 4: luma's at 0 and 8.
            var e: u32 = 0;
            while (e < 8) : (e += 4) {
                const bs = st.v[e >> 1];
                if (@as(u32, @bitCast(bs)) == 0) continue;
                const pn = if (e == 0) &db.infos[st.left orelse continue] else q;
                const edge_b = edge8(q, pn, 1);
                const edge_r = edge8(q, pn, 2);
                if (mbh == 8) {
                    var samples = loadColumns4(cb + e - 2, cr + e - 2, pitch_b, pitch_r);
                    if (chromaLines(&samples, linesOf(bs, by_twos, edge_b, edge_r))) storeColumns2(cb + e - 1, cr + e - 1, pitch_b, pitch_r, samples[1], samples[2]);
                } else {
                    var samples = loadColumns4(cb + e - 2, cb + 8 * pitch_b + e - 2, pitch_b, pitch_b);
                    if (chromaLines(&samples, linesOf(bs, by_fours, edge_b, edge_b))) storeColumns2(cb + e - 1, cb + 8 * pitch_b + e - 1, pitch_b, pitch_b, samples[1], samples[2]);
                    samples = loadColumns4(cr + e - 2, cr + 8 * pitch_r + e - 2, pitch_r, pitch_r);
                    if (chromaLines(&samples, linesOf(bs, by_fours, edge_r, edge_r))) storeColumns2(cr + e - 1, cr + 8 * pitch_r + e - 1, pitch_r, pitch_r, samples[1], samples[2]);
                }
            }
            // Horizontal edges every four rows: luma's every 8 with 4:2:0,
            // every 4 with 4:2:2.
            const shift: u5 = if (mbh == 8) 1 else 2;
            e = 0;
            while (e < mbh) : (e += 4) {
                const bs = st.h[e >> shift];
                if (@as(u32, @bitCast(bs)) == 0) continue;
                const pn = if (e == 0) &db.infos[st.top orelse continue] else q;
                // p1's rows.
                const at_b = cb + e * pitch_b - 2 * pitch_b;
                const at_r = cr + e * pitch_r - 2 * pitch_r;
                var samples: [4]V = undefined;
                inline for (0..4) |i| samples[i] = twoHalves(at_b + i * pitch_b, at_r + i * pitch_r);
                if (chromaLines(&samples, linesOf(bs, by_twos, edge8(q, pn, 1), edge8(q, pn, 2)))) {
                    inline for (1..3) |i| {
                        (at_b + i * pitch_b)[0..8].* = halfOf(samples[i], false);
                        (at_r + i * pitch_r)[0..8].* = halfOf(samples[i], true);
                    }
                }
            }
        }

        /// A vertical edge whose strengths are known, as Strengths has
        /// them.
        fn verticalKnown(db: *const Db, cur: *const Cur, pl: *const Plane, xe: u32, st: *const Strengths) void {
            @setRuntimeSafety(checked);
            const bs = &st.v[(xe * pl.sw) >> 2];
            if (@as(u32, @bitCast(bs.*)) == 0) return;
            const q = cur.info;
            const pn = if (xe == 0) &db.infos[st.left orelse return] else q;
            const lim = limits(q, qpOf(pn, pl.p), qpOf(q, pl.p), pl.depth);
            for (0..pl.mbh) |k| {
                const b = bs[(k * pl.sh) >> 2];
                if (b == 0) continue;
                const q0 = (pl.y0 + pl.step * k) * pl.stride + pl.x0 + xe;
                line(pl.s, q0, 1, b, lim, pl.chroma, pl.max);
            }
        }

        /// A horizontal edge whose strengths are known.
        fn horizontalKnown(db: *const Db, cur: *const Cur, pl: *const Plane, ye: u32, st: *const Strengths) void {
            @setRuntimeSafety(checked);
            const bs = &st.h[(ye * pl.sh) >> 2];
            if (@as(u32, @bitCast(bs.*)) == 0) return;
            const q = cur.info;
            const pn = if (ye == 0) &db.infos[st.top orelse return] else q;
            const lim = limits(q, qpOf(pn, pl.p), qpOf(q, pl.p), pl.depth);
            const q0row = (pl.y0 + pl.step * ye) * pl.stride + pl.x0;
            const d = pl.step * pl.stride;
            for (0..pl.mbw) |k| {
                const b = bs[(k * pl.sw) >> 2];
                if (b == 0) continue;
                line(pl.s, q0row + k, d, b, lim, pl.chroma, pl.max);
            }
        }

        fn vertical(db: *const Db, cur: *const Cur, pl: *const Plane, xe: u32) void {
            @setRuntimeSafety(checked);
            const q = cur.info;
            const qqp = qpOf(q, pl.p);
            var last_xy: u32 = cur.xy;
            var lim = limits(q, qqp, qqp, pl.depth);
            if (xe == 0) last_xy = ~@as(u32, 0);
            for (0..pl.mbh) |k| {
                const kk: u32 = @intCast(k);
                var pn = q;
                var pxy = cur.xy;
                var prow = kk;
                if (xe == 0) {
                    const o = owner(db, cur, -1, @intCast(k), pl.mbh) orelse continue;
                    pxy = o.xy;
                    pn = &db.infos[o.xy];
                    prow = o.row;
                }
                const qb = blkOf(xe * pl.sw, kk * pl.sh);
                const pb = if (xe == 0) blkOf(15, prow * pl.sh) else blkOf(xe * pl.sw - 1, kk * pl.sh);
                const bs = strength(db, q, qb, pn, pb, xe == 0, true);
                if (bs == 0) continue;
                if (pxy != last_xy) {
                    lim = limits(q, qpOf(pn, pl.p), qqp, pl.depth);
                    last_xy = pxy;
                }
                const q0 = (pl.y0 + pl.step * k) * pl.stride + pl.x0 + xe;
                line(pl.s, q0, 1, bs, lim, pl.chroma, pl.max);
            }
        }

        fn horizontal(db: *const Db, cur: *const Cur, pl: *const Plane, ye: u32) void {
            @setRuntimeSafety(checked);
            const q = cur.info;
            const qqp = qpOf(q, pl.p);
            const w = db.width;
            if (ye == 0 and db.mbaff and !cur.field and cur.mb_y & 1 == 0 and cur.mb_y >= 2) {
                // A frame macroblock under a field pair: its top edge is
                // filtered as two fields, each against the field macroblock
                // of its parity above.
                const top = (cur.mb_y - 2) * w + cur.mb_x;
                if (usable(db, cur, top) and db.infos[top].flags & common.F_FIELD != 0) {
                    for (0..2) |j| {
                        const pxy = top + @as(u32, @intCast(j)) * w;
                        if (!usable(db, cur, pxy)) continue;
                        const pn = &db.infos[pxy];
                        const lim = limits(q, qpOf(pn, pl.p), qqp, pl.depth);
                        for (0..pl.mbw) |k| {
                            const kk: u32 = @intCast(k);
                            const bs = strength(db, q, blkOf(kk * pl.sw, 0), pn, blkOf(kk * pl.sw, 15), true, false);
                            if (bs == 0) continue;
                            const q0 = (pl.y0 + j) * pl.stride + pl.x0 + k;
                            line(pl.s, q0, 2 * pl.stride, bs, lim, pl.chroma, pl.max);
                        }
                    }
                    return;
                }
            }
            var pn = q;
            var prow: u32 = ye -% 1;
            if (ye == 0) {
                const o = owner(db, cur, 0, -1, pl.mbh) orelse return;
                pn = &db.infos[o.xy];
                prow = o.row;
            }
            const lim = limits(q, qpOf(pn, pl.p), qqp, pl.depth);
            const q0row = (pl.y0 + pl.step * ye) * pl.stride + pl.x0;
            for (0..pl.mbw) |k| {
                const kk: u32 = @intCast(k);
                const bs = strength(db, q, blkOf(kk * pl.sw, ye * pl.sh), pn, blkOf(kk * pl.sw, prow * pl.sh), ye == 0, false);
                if (bs == 0) continue;
                line(pl.s, q0row + k, pl.step * pl.stride, bs, lim, pl.chroma, pl.max);
            }
        }
    };
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "an intra edge between two flat halves is smoothed, a coded inter one a little" {
    var y: [32 * 16]u8 = undefined;
    for (0..16) |r| {
        for (0..32) |c| y[r * 32 + c] = if (c < 16) 100 else 106;
    }
    var store: Store = .{};
    store.planes = .{ &y, &y, &y };
    store.stride = .{ 32, 16, 16 };
    var infos: [2]MbInfo = .{ .{ .slice = 1, .qp = 30, .flags = common.F_INTRA }, .{ .slice = 1, .qp = 30, .flags = common.F_INTRA } };
    const db: Db = .{ .store = &store, .infos = &infos, .width = 2, .rows = 1, .mbaff = false, .field_pic = false, .bottom = false, .first_slice = 1, .cat = 0, .mbh_c = 0, .depth_y = 8, .depth_c = 8 };
    Deblock(u8).picture(&db);
    // bS 4 at the macroblock edge: the step is spread over three samples.
    try testing.expect(y[15] > 100 and y[16] < 106);
    try testing.expect(y[13] > 100);
    // Rows are alike.
    try testing.expectEqual(y[15], y[5 * 32 + 15]);
    // An inter pair with the same motion and no coefficients: untouched.
    for (0..16) |r| {
        for (0..32) |c| y[r * 32 + c] = if (c < 16) 100 else 106;
    }
    infos[0].flags = 0;
    infos[1].flags = 0;
    Deblock(u8).picture(&db);
    try testing.expectEqual(@as(u8, 100), y[15]);
    infos[1].nnz[0] = 1;
    Deblock(u8).picture(&db);
    try testing.expect(y[15] > 100 and y[15] < 104);
}

fn deblockEverything(comptime P: type, depth: u5) !void {
    const width = 3;
    const rows = 4;
    const max: i32 = (@as(i32, 1) << depth) - 1;
    var seed: u32 = 99;
    const R = struct {
        fn next(at: *u32, below: u32) u32 {
            at.* = at.* *% 1103515245 +% 12345;
            return (at.* >> 8) % below;
        }
    };
    var luma: [48 * 64]P = undefined;
    var cb: [48 * 64]P = undefined;
    var cr: [48 * 64]P = undefined;
    var infos: [width * rows]MbInfo = undefined;
    // Frames, either field of a picture of fields, and macroblock pairs;
    // without colour, 4:2:0, 4:2:2 and 4:4:4.
    for (0..4) |structure| {
        for (0..4) |cat_index| {
            const cat: u2 = @intCast(cat_index);
            for (0..3) |round| {
                for ([_]*[48 * 64]P{ &luma, &cb, &cr }) |plane| {
                    for (plane) |*v| v.* = @intCast(R.next(&seed, @intCast(max + 1)));
                }
                for (&infos, 0..) |*info, xy| {
                    // A pair's macroblocks are both field or both frame.
                    const pair = (xy / width) / 2 * width + xy % width;
                    var pair_seed: u32 = @intCast(pair * 7 + round);
                    const field = R.next(&pair_seed, 2) == 1;
                    info.* = .{
                        .slice = 1 + R.next(&seed, 2),
                        .flags = (if (field) common.F_FIELD else 0) |
                            (if (R.next(&seed, 3) == 0) common.F_INTRA else 0) |
                            (if (R.next(&seed, 2) == 0) common.F_T8X8 else 0),
                        .qp = @intCast(R.next(&seed, 52)),
                        .qpc = .{ @intCast(R.next(&seed, 52)), @intCast(R.next(&seed, 52)) },
                        .nz8 = @intCast(R.next(&seed, 1 << 12)),
                        .filter = @intCast(R.next(&seed, 3)),
                        .alpha_off = @as(i8, @intCast(R.next(&seed, 25))) - 12,
                        .beta_off = @as(i8, @intCast(R.next(&seed, 25))) - 12,
                    };
                    for (&info.nnz) |*count| count.* = @intCast(R.next(&seed, 2));
                    for (0..2) |list| {
                        for (&info.ref_id[list]) |*id| id.* = R.next(&seed, 3);
                        for (&info.mv[list]) |*mv| mv.* = .{ @as(i16, @intCast(R.next(&seed, 17))) - 8, @as(i16, @intCast(R.next(&seed, 17))) - 8 };
                    }
                }
                var store: Store = .{};
                store.planes = .{ @ptrCast(&luma), @ptrCast(&cb), @ptrCast(&cr) };
                const chroma_width: usize = if (cat == 3) 48 else 24;
                store.stride = .{ 48, chroma_width, chroma_width };
                const db: Db = .{
                    .store = &store,
                    .infos = &infos,
                    .width = width,
                    .rows = rows,
                    .mbaff = structure == 3,
                    .field_pic = structure == 1 or structure == 2,
                    .bottom = structure == 2,
                    .first_slice = 1,
                    .cat = cat,
                    .mbh_c = if (cat == 1) 8 else 16,
                    .depth_y = depth,
                    .depth_c = depth,
                };
                if (structure == 0 and round == 0) Deblock(P).rows(&db, 0, rows) else Deblock(P).picture(&db);
                for ([_]*[48 * 64]P{ &luma, &cb, &cr }) |plane| {
                    for (plane) |v| try testing.expect(v <= max);
                }
            }
        }
    }
}

test "frames, fields and macroblock pairs of every colour format, every strength, QP and offset, at 8 and 14 bits: each read inside the picture" {
    try deblockEverything(u8, 8);
    try deblockEverything(u16, 14);
}

const Random = struct {
    at: u32,

    fn below(r: *Random, limit: u32) u32 {
        r.at = r.at *% 1103515245 +% 12345;
        return (r.at >> 8) % limit;
    }

    /// -`reach` to `reach`.
    fn around(r: *Random, reach: u32) i32 {
        return @as(i32, @intCast(r.below(2 * reach + 1))) - @as(i32, @intCast(reach));
    }
};

/// A sample of `level` give or take `noise`, inside 0..255.
fn sampleNear(random: *Random, level: i32, noise: u32) u8 {
    return @intCast(clip3(0, 255, level + random.around(noise)));
}

test "sixteen lines at once as a line at a time: every mix of strengths and every threshold, down a vertical edge and along a horizontal one, luma's and chroma's" {
    const D = Deblock(u8);
    const size = 32;
    var random: Random = .{ .at = 7 };
    var lanes: [size * size]u8 = undefined;
    var single: [size * size]u8 = undefined;
    for (0..6000) |round| {
        // Each quarter of the block at a level of its own, near 0 and
        // 255 too, with some noise: steps across both edges the filter
        // takes or leaves.
        var levels: [4]i32 = undefined;
        const base: i32 = @intCast(random.below(256));
        const spread: u32 = switch (random.below(4)) {
            0 => 0,
            1 => 4,
            2 => 16,
            else => 80,
        };
        for (&levels) |*level| level.* = base + random.around(spread);
        const noise: u32 = switch (random.below(5)) {
            0 => 0,
            1 => 1,
            2 => 3,
            3 => 8,
            else => 255,
        };
        for (0..size) |y| {
            for (0..size) |x| lanes[y * size + x] = sampleNear(&random, levels[(y / 16) * 2 + x / 16], noise);
        }
        single = lanes;
        var bs: [4]u8 = undefined;
        // Any of 0 to 4 a block, or one strength for the edge.
        const one: u8 = @intCast(random.below(5));
        const mixed = random.below(2) == 0;
        for (&bs) |*b| b.* = if (mixed) @intCast(random.below(5)) else one;
        var limits_of: [2]D.Limits = undefined;
        var edges: [2]Edge8 = undefined;
        for (&limits_of, &edges) |*lim, *edge| {
            const index_a = random.below(52);
            const index_b = random.below(52);
            lim.* = .{ .alpha = tables.alpha[index_a], .beta = tables.beta[index_b], .index_a = index_a, .scale = 0 };
            edge.* = .{ .alpha = tables.alpha[index_a], .beta = tables.beta[index_b], .index_a = index_a };
        }
        const samples: [*]u8 = &lanes;
        switch (round % 5) {
            // Luma down the vertical edge at column 16, rows 8 to 23.
            0 => {
                for (0..16) |k| {
                    if (bs[k >> 2] != 0) D.line(&single, (8 + k) * size + 16, 1, bs[k >> 2], limits_of[0], false, 255);
                }
                const at = samples + 8 * size + 12;
                var x = loadColumns8(at, at + 8 * size, size);
                if (lumaLines(&x, linesOf(bs, by_fours, edges[0], edges[0]))) storeColumns8(at, at + 8 * size, size, x);
            },
            // Luma along the horizontal edge at row 16, columns 8 to 23.
            1 => {
                for (0..16) |k| {
                    if (bs[k >> 2] != 0) D.line(&single, 16 * size + 8 + k, size, bs[k >> 2], limits_of[0], false, 255);
                }
                const at = samples + 12 * size + 8;
                var x: [8]V = undefined;
                inline for (0..8) |i| x[i] = (at + i * size)[0..16].*;
                if (lumaLines(&x, linesOf(bs, by_fours, edges[0], edges[0]))) {
                    inline for (1..7) |i| (at + i * size)[0..16].* = x[i];
                }
            },
            // Two planes' chroma down a vertical edge, eight rows each:
            // rows 4 to 11 at column 16, and 20 to 27 at column 18.
            2 => {
                for (0..8) |k| {
                    if (bs[k >> 1] == 0) continue;
                    D.line(&single, (4 + k) * size + 16, 1, bs[k >> 1], limits_of[0], true, 255);
                    D.line(&single, (20 + k) * size + 18, 1, bs[k >> 1], limits_of[1], true, 255);
                }
                var x = loadColumns4(samples + 4 * size + 14, samples + 20 * size + 16, size, size);
                if (chromaLines(&x, linesOf(bs, by_twos, edges[0], edges[1]))) storeColumns2(samples + 4 * size + 15, samples + 20 * size + 17, size, size, x[1], x[2]);
            },
            // One plane's chroma down a vertical edge, sixteen rows.
            3 => {
                for (0..16) |k| {
                    if (bs[k >> 2] != 0) D.line(&single, (8 + k) * size + 16, 1, bs[k >> 2], limits_of[0], true, 255);
                }
                const at = samples + 8 * size + 14;
                var x = loadColumns4(at, at + 8 * size, size, size);
                if (chromaLines(&x, linesOf(bs, by_fours, edges[0], edges[0]))) storeColumns2(at + 1, at + 8 * size + 1, size, size, x[1], x[2]);
            },
            // Two planes' chroma along a horizontal edge, eight columns
            // each: row 16 at columns 4 to 11, and 20 to 27.
            else => {
                for (0..8) |k| {
                    if (bs[k >> 1] == 0) continue;
                    D.line(&single, 16 * size + 4 + k, size, bs[k >> 1], limits_of[0], true, 255);
                    D.line(&single, 16 * size + 20 + k, size, bs[k >> 1], limits_of[1], true, 255);
                }
                const at = samples + 14 * size;
                var x: [4]V = undefined;
                inline for (0..4) |i| x[i] = twoHalves(at + i * size + 4, at + i * size + 20);
                if (chromaLines(&x, linesOf(bs, by_twos, edges[0], edges[1]))) {
                    inline for (1..3) |i| {
                        (at + i * size + 4)[0..8].* = halfOf(x[i], false);
                        (at + i * size + 20)[0..8].* = halfOf(x[i], true);
                    }
                }
            },
        }
        try testing.expectEqualSlices(u8, &single, &lanes);
    }
}

test "strengths every block of an edge at once as a block at a time: frames and fields, intra, coefficients of 4x4 and 8x8 transforms, both lists' pictures and vectors about their limits, neighbours missing" {
    const width = 4;
    const rows = 4;
    var random: Random = .{ .at = 99 };
    var infos: [width * rows]MbInfo = undefined;
    var store: Store = .{};
    for (0..3) |structure| {
        for (0..400) |round| {
            for (&infos) |*info| {
                info.* = .{
                    .slice = 1 + random.below(2),
                    .flags = (if (random.below(5) == 0) common.F_FIELD else 0) |
                        (if (random.below(5) == 0) common.F_INTRA else 0) |
                        (if (random.below(12) == 0) common.F_SWITCH else 0) |
                        (if (random.below(2) == 0) common.F_T8X8 else 0),
                    .nz8 = @intCast(random.below(1 << 16) & random.below(1 << 16)),
                    .filter = @intCast(random.below(3)),
                };
                for (&info.nnz) |*count| count.* = if (random.below(4) == 0) @intCast(random.below(17)) else 0;
                // Pictures 0 (none) to 2, the same through a macroblock
                // now and then; vectors about the limits of 4 and 2
                // quarters, some far, one for the macroblock now and then.
                const whole = random.below(3) == 0;
                for (0..2) |list| {
                    const id = random.below(3);
                    for (&info.ref_id[list]) |*ref| ref.* = if (whole) id else random.below(3);
                    const mv: [2]i16 = .{ @intCast(random.around(5)), @intCast(random.around(3)) };
                    for (&info.mv[list]) |*block| {
                        block.* = if (whole) mv else .{ @intCast(random.around(5)), @intCast(random.around(3)) };
                        if (random.below(50) == 0) block.* = .{ if (random.below(2) == 0) -32768 else 32767, if (random.below(2) == 0) -32768 else 32767 };
                    }
                }
            }
            const db: Db = .{
                .store = &store,
                .infos = &infos,
                .width = width,
                .rows = rows,
                .mbaff = false,
                .field_pic = structure != 0,
                .bottom = structure == 2,
                .first_slice = 1,
                .cat = 1,
                .mbh_c = 8,
                .depth_y = 8,
                .depth_c = 8,
            };
            _ = round;
            for (0..rows) |mb_y| {
                if (structure != 0 and mb_y & 1 != @intFromBool(structure == 2)) continue;
                for (0..width) |mb_x| {
                    const xy = mb_y * width + mb_x;
                    const cur: Cur = .{ .xy = @intCast(xy), .mb_x = @intCast(mb_x), .mb_y = @intCast(mb_y), .field = structure != 0, .info = &infos[xy] };
                    const one = strengths(&db, &cur);
                    const all = strengthsLanes(&db, &cur);
                    try testing.expectEqual(one.left, all.left);
                    try testing.expectEqual(one.top, all.top);
                    try testing.expectEqual(one.v, all.v);
                    try testing.expectEqual(one.h, all.h);
                }
            }
        }
    }
}

test "pictures filtered sixteen lines at once as a line at a time: frames, fields and macroblock pairs of every colour format, every strength, QP, offset and slice, inside the picture and at its edges" {
    const D = Deblock(u8);
    const width = 4;
    const rows = 4;
    const side = 64;
    var random: Random = .{ .at = 1234 };
    // The planes of each way, a stride wider than the picture's chroma.
    var planes: [2][3][side * side]u8 = undefined;
    var infos: [width * rows]MbInfo = undefined;
    var levels: [16 * 16]i32 = undefined;
    for (0..4) |structure| {
        for (0..4) |cat_index| {
            const cat: u2 = @intCast(cat_index);
            for (0..8) |round| {
                const noise: u32 = switch (round % 4) {
                    0 => 0,
                    1 => 2,
                    2 => 5,
                    else => 12,
                };
                for (0..3) |p| {
                    // Each 4x4 block a level near the picture's.
                    const base: i32 = @intCast(random.below(256));
                    for (&levels) |*level| level.* = base + random.around(10);
                    for (0..side) |y| {
                        for (0..side) |x| planes[0][p][y * side + x] = sampleNear(&random, levels[(y / 4) * 16 + x / 4], noise);
                    }
                }
                planes[1] = planes[0];
                for (&infos, 0..) |*info, xy| {
                    const pair = (xy / width) / 2 * width + xy % width;
                    var pair_random: Random = .{ .at = @intCast(pair * 7 + round) };
                    const field = pair_random.below(2) == 1;
                    const qp: i8 = @intCast(16 + random.below(36));
                    info.* = .{
                        .slice = 1 + random.below(2),
                        .flags = (if (field) common.F_FIELD else 0) |
                            (if (random.below(4) == 0) common.F_INTRA else 0) |
                            (if (random.below(2) == 0) common.F_T8X8 else 0),
                        .qp = qp,
                        .qpc = .{ qp - @as(i8, @intCast(random.below(4))), qp + @as(i8, @intCast(random.below(4))) - 3 },
                        .nz8 = @intCast(random.below(1 << 12) & random.below(1 << 12)),
                        .filter = switch (random.below(6)) {
                            0 => 1,
                            1, 2 => 2,
                            else => 0,
                        },
                        .alpha_off = @as(i8, @intCast(random.below(13))) * 2 - 12,
                        .beta_off = @as(i8, @intCast(random.below(13))) * 2 - 12,
                    };
                    for (&info.nnz) |*count| count.* = @intFromBool(random.below(5) == 0);
                    // One motion for the macroblock, or a block's own now
                    // and then.
                    const whole = random.below(2) == 0;
                    for (0..2) |list| {
                        const id = random.below(2);
                        for (&info.ref_id[list]) |*ref| ref.* = if (whole or random.below(4) != 0) id else random.below(3);
                        const mv: [2]i16 = .{ @intCast(random.around(8)), @intCast(random.around(8)) };
                        for (&info.mv[list]) |*block| block.* = if (whole or random.below(3) != 0) mv else .{ @intCast(random.around(8)), @intCast(random.around(8)) };
                    }
                }
                for (0..2) |way| {
                    var store: Store = .{};
                    store.planes = .{ &planes[way][0], &planes[way][1], &planes[way][2] };
                    store.stride = .{ side, side, side };
                    const db: Db = .{
                        .store = &store,
                        .infos = &infos,
                        .width = width,
                        .rows = rows,
                        .mbaff = structure == 3,
                        .field_pic = structure == 1 or structure == 2,
                        .bottom = structure == 2,
                        .first_slice = 1,
                        .cat = cat,
                        .mbh_c = if (cat == 1) 8 else 16,
                        .depth_y = 8,
                        .depth_c = 8,
                    };
                    if (way == 0) D.pictureWith(&db, true) else D.pictureWith(&db, false);
                }
                for (0..3) |p| try testing.expectEqualSlices(u8, &planes[1][p], &planes[0][p]);
            }
        }
    }
}
