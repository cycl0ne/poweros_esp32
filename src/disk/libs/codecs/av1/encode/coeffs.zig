// SPDX-License-Identifier: MIT
//! A transform block's coefficients coded (coeffs, 5.11.39) after its
//! all_zero and its transform type: the end of block, the levels from the
//! last back to the first with the contexts the decoder derives
//! (get_coeff_base_ctx, get_br_ctx), then the signs and the Golomb codes
//! of the large ones from the first on. Into a sink: the symbol writer,
//! or `cost.Bits` to know what the block takes.
//!
//! The levels' contexts come from the levels coded so far of the block
//! alone, kept as the decoder keeps them - capped at 15, at the stride of
//! the block's width and TX_PAD, 0 beyond it - so a block's bits here are
//! what they are in the stream for CDFs alike; only the DC's sign context
//! comes from outside, from the neighbours.

const common = @import("../common.zig");
const tables = @import("../tables.zig");
const parse = @import("../parse.zig");
const cdf = @import("../cdf.zig");

const TX_PAD = parse.TX_PAD;

/// The levels' working array: the decoder's `levels`.
pub const Levels = [(32 + TX_PAD) * (32 + TX_PAD)]u8;

/// tx_sz_ctx: the CDFs' size context of a transform size.
pub fn sizeContext(txsz: u8) u32 {
    return (@as(u32, tables.tx_size_sqr[txsz]) + tables.tx_size_sqr_up[txsz] + 1) >> 1;
}

/// The end of block's position class (eob_pt) and what eob_extra and the
/// bits after it say.
fn eobPt(eob: u32) u32 {
    if (eob <= 2) return eob;
    return 31 - @clz(eob - 1) + 2;
}

/// Everything of a transform block's coefficients after all_zero and the
/// transform type: `levels` the levels in scan order, signed, `eob` of
/// them up to the last that is not 0 (at least one); `dc_sign_ctx` the
/// DC's sign context. CDFs from `c`, which a writer adapts.
pub fn code(sink: anytype, c: *cdf.Cdfs, txsz: u8, tx_type: u8, ptype: u32, levels: []const i32, eob: u32, dc_sign_ctx: u32, lv: *Levels) void {
    const tx_sz_ctx = sizeContext(txsz);
    const scan = parse.getScan(txsz, tx_type);
    const tx_class = parse.txClass(tx_type);
    const adj = tables.adjusted_tx_size[txsz];
    const bwl: u5 = @intCast(tables.tx_width_log2[adj]);
    const th: u32 = tables.tx_height[adj];

    // The end of block.
    const eob_multisize = @as(u32, @min(tables.tx_width_log2[txsz], 5)) + @min(tables.tx_height_log2[txsz], 5) - 4;
    const ectx: u32 = if (tx_class == parse.TX_CLASS_2D) 0 else 1;
    const eob_pt = eobPt(eob);
    const s = eob_pt - 1;
    switch (eob_multisize) {
        0 => sink.symbol(&c.eob_pt_16[ptype][ectx], s),
        1 => sink.symbol(&c.eob_pt_32[ptype][ectx], s),
        2 => sink.symbol(&c.eob_pt_64[ptype][ectx], s),
        3 => sink.symbol(&c.eob_pt_128[ptype][ectx], s),
        4 => sink.symbol(&c.eob_pt_256[ptype][ectx], s),
        5 => sink.symbol(&c.eob_pt_512[ptype], s),
        else => sink.symbol(&c.eob_pt_1024[ptype], s),
    }
    if (eob_pt >= 3) {
        const offset = eob - ((@as(u32, 1) << @intCast(eob_pt - 2)) + 1);
        const top: u5 = @intCast(eob_pt - 3);
        sink.symbol(&c.eob_extra[tx_sz_ctx][ptype][eob_pt - 3], (offset >> top) & 1);
        var bit = top;
        while (bit > 0) {
            bit -= 1;
            sink.literal(1, (offset >> bit) & 1);
        }
    }

    // The levels, from the last back to the first.
    const stride = (@as(u32, 1) << bwl) + TX_PAD;
    @memset(lv[0 .. (th + TX_PAD) * stride], 0);
    switch (tx_class) {
        inline parse.TX_CLASS_2D, parse.TX_CLASS_HORIZ, parse.TX_CLASS_VERT => |cls| baseLevels(sink, c, cls, scan, levels, eob, txsz, tx_sz_ctx, ptype, bwl, th, lv),
        else => unreachable,
    }

    // The signs and the rest of the large ones, from the first on.
    for (levels[0..eob], 0..) |level, i| {
        if (level == 0) continue;
        const sign: u32 = @intFromBool(level < 0);
        if (i == 0) {
            sink.symbol(&c.dc_sign[ptype][dc_sign_ctx], sign);
        } else {
            sink.literal(1, sign);
        }
        const magnitude: u32 = @abs(level);
        if (magnitude > 14) golomb(sink, magnitude - 14);
    }
}

/// The levels (5.11.39's coeff_base_eob, coeff_base and coeff_br), the
/// last first.
inline fn baseLevels(sink: anytype, c: *cdf.Cdfs, comptime cls: u32, scan: []const u16, levels: []const i32, eob: u32, txsz: u8, tx_sz_ctx: u32, ptype: u32, bwl: u5, th: u32, lv: *Levels) void {
    const stride = (@as(u32, 1) << bwl) + TX_PAD;
    const base_cdfs = &c.coeff_base[tx_sz_ctx][ptype];
    const br_cdfs = &c.coeff_br[@min(tx_sz_ctx, common.TX_32X32)][ptype];
    var i = eob;
    while (i > 0) {
        i -= 1;
        const pos: u32 = scan[i];
        const row = pos >> bwl;
        const col = pos - (row << bwl);
        const at = row * stride + col;
        const level: u32 = @min(@abs(levels[i]), 15);
        if (i == eob - 1) {
            const area = th << bwl;
            const ectx: u32 = if (i == 0) 0 else if (i <= area / 8) 1 else if (i <= area / 4) 2 else 3;
            sink.symbol(&c.coeff_base_eob[tx_sz_ctx][ptype][ectx], @min(level, 3) - 1);
        } else {
            var mag: u32 = 0;
            inline for (tables.sig_ref_diff_offset[cls]) |o| mag += @min(lv[at + o[0] * stride + o[1]], 3);
            const ctx = @min((mag + 1) >> 1, 4);
            const bctx = switch (cls) {
                parse.TX_CLASS_2D => if (pos == 0) 0 else ctx + tables.coeff_base_ctx_offset[txsz][@min(row, 4)][@min(col, 4)],
                parse.TX_CLASS_VERT => ctx + tables.coeff_base_pos_ctx_offset[@min(row, 2)],
                else => ctx + tables.coeff_base_pos_ctx_offset[@min(col, 2)],
            };
            sink.symbol(&base_cdfs[bctx], @min(level, 3));
        }
        if (level > 2) {
            var mag: u32 = 0;
            inline for (tables.mag_ref_offset_with_tx_class[cls]) |o| mag += lv[at + o[0] * stride + o[1]];
            mag = @min((mag + 1) >> 1, 6);
            const brctx = if (pos == 0) mag else switch (cls) {
                parse.TX_CLASS_2D => if (row < 2 and col < 2) mag + 7 else mag + 14,
                parse.TX_CLASS_HORIZ => if (col == 0) mag + 7 else mag + 14,
                else => if (row == 0) mag + 7 else mag + 14,
            };
            const br = &br_cdfs[brctx];
            var rest = level - 3;
            for (0..4) |_| {
                const k = @min(rest, 3);
                sink.symbol(br, k);
                rest -= k;
                if (k < 3) break;
            }
        }
        lv[at] = @intCast(level);
    }
}

/// The exp-Golomb code read_golomb reads: `value` (1 or more) as zeros as
/// many as its bits less one, then its bits.
fn golomb(sink: anytype, value: u32) void {
    const length: u32 = 32 - @clz(value);
    for (0..length - 1) |_| sink.literal(1, 0);
    sink.literal(1, 1);
    var bit = length - 1;
    while (bit > 0) {
        bit -= 1;
        sink.literal(1, (value >> @intCast(bit)) & 1);
    }
}

/// What the neighbours read of a coded block: its levels' sum to 63
/// (cul_level), and 1 or 2 for a negative or a positive DC (0 without).
pub const Leaves = struct { cul_level: u8, dc_category: u8 };

pub fn leaves(levels: []const i32, eob: u32) Leaves {
    var sum: u32 = 0;
    for (levels[0..eob]) |level| sum += @min(@abs(level), 0xFFFFF);
    const dc: u8 = if (eob == 0 or levels[0] == 0) 0 else if (levels[0] < 0) 1 else 2;
    return .{ .cul_level = @intCast(@min(63, sum)), .dc_category = dc };
}
