// SPDX-License-Identifier: MIT
//! The macroblock layer written with CABAC (7.3.5, 9.3.2): each syntax
//! element binarised as 9.3.2 says and each bin coded with the context
//! 9.3.3.1 picks - mb_skip_flag, mb_type, sub_mb_type, ref_idx, mvd, the
//! intra prediction modes, coded_block_pattern, transform_size_8x8_flag,
//! mb_qp_delta, the residual blocks' coded_block_flag, significance map
//! and levels - and end_of_slice_flag after each macroblock.
//!
//! The contexts are picked by the decoder's own functions (../mb.zig's
//! `skipCtx`, `cbfCtx4`, `mvdCtx` and the rest) from the records the
//! decoder keeps, as the encoder keeps them too: what the encoder codes
//! with a context is what the decoder reads with it.
//!
//! The layer is written once for any `Sink` - something with
//! `decision(index, bin)`, `bypass(bin)` and `terminate(bin)`: cabac.zig's
//! `Coder`, which codes the bins, or its `Estimate`, which adds up what
//! they would cost.

const common = @import("../common.zig");
const mbm = @import("../mb.zig");
const intra = @import("intra.zig");
const Levels = intra.Levels;

pub fn Layer(comptime Sink: type) type {
    return struct {
        /// mb_skip_flag of a P slice's macroblock at `d`'s place.
        pub fn skipFlag(sink: *Sink, d: *const mbm.Dec, skipped: bool) void {
            sink.decision(11 + mbm.skipCtx(d), @intFromBool(skipped));
        }

        /// end_of_slice_flag.
        pub fn endOfSlice(sink: *Sink, last: bool) void {
            sink.terminate(@intFromBool(last));
        }

        /// mb_type of an I_PCM macroblock, which ends the arithmetic code:
        /// its samples follow on the byte.
        pub fn pcmType(sink: *Sink, d: *const mbm.Dec, intra_slice: bool) void {
            if (intra_slice) {
                sink.decision(3 + mbm.intraTypeCtx(d), 1);
            } else {
                sink.decision(14, 1);
                sink.decision(17, 1);
            }
            sink.terminate(1);
        }

        /// The macroblock `m` at `d`'s place - not skipped, not I_PCM -
        /// with its `levels`, in a slice of `references` reference
        /// indices (an intra slice when `intra_slice`).
        pub fn macroblock(sink: *Sink, d: *const mbm.Dec, m: *const mbm.Mb, levels: *const Levels, references: u32, intra_slice: bool) void {
            const transform_8x8 = d.pps.transform_8x8;
            if (m.kind == .inter) {
                interType(sink, m);
                interPrediction(sink, d, m, references);
            } else {
                intraType(sink, d, m, intra_slice);
                if (m.kind != .i16x16 and transform_8x8) sink.decision(399 + mbm.t8x8Ctx(d), @intFromBool(m.t8x8));
                intraModes(sink, d, m);
            }
            if (m.kind != .i16x16) {
                codedBlockPattern(sink, d, m.cbp);
                // P_8x8 is coded with 8x8 sub-macroblocks alone here.
                if (m.kind == .inter and m.cbp & 15 != 0 and transform_8x8) sink.decision(399 + mbm.t8x8Ctx(d), @intFromBool(m.t8x8));
                if (m.cbp == 0) return;
            }
            qpDelta(sink, d.last_dqp, m.qp_delta);
            residual(sink, d, m, levels);
        }

        /// An intra mb_type's bins (9.3.2.5, table 9-36): I_NxN, or
        /// Intra_16x16's prediction mode and coded block pattern; in a P
        /// slice after the prefix that says intra.
        fn intraType(sink: *Sink, d: *const mbm.Dec, m: *const mbm.Mb, intra_slice: bool) void {
            var base: usize = 17;
            if (intra_slice) {
                base = 3;
                sink.decision(base + mbm.intraTypeCtx(d), @intFromBool(m.kind == .i16x16));
            } else {
                sink.decision(14, 1);
                sink.decision(base, @intFromBool(m.kind == .i16x16));
            }
            if (m.kind != .i16x16) return;
            sink.terminate(0);
            // The rest of an I slice's bins two contexts on, and with a
            // context of its own for the second chroma bin.
            const is: usize = @intFromBool(intra_slice);
            const st = if (intra_slice) base + 2 else base;
            const chroma = m.cbp >> 4;
            sink.decision(st + 1, @intFromBool(m.cbp & 15 != 0));
            sink.decision(st + 2, @intFromBool(chroma != 0));
            if (chroma != 0) sink.decision(st + 2 + is, @intFromBool(chroma == 2));
            sink.decision(st + 3 + is, @intCast(m.i16_mode >> 1));
            sink.decision(st + 3 + 2 * is, @intCast(m.i16_mode & 1));
        }

        /// The prediction modes of I_NxN's blocks and of chroma.
        fn intraModes(sink: *Sink, d: *const mbm.Dec, m: *const mbm.Mb) void {
            if (m.kind == .i4x4 or m.kind == .i8x8) {
                const blocks: usize = if (m.t8x8) 4 else 16;
                for (0..blocks) |index| {
                    var bx: u32 = undefined;
                    var by: u32 = undefined;
                    if (m.t8x8) {
                        bx = @intCast((index & 1) * 2);
                        by = @intCast((index >> 1) * 2);
                    } else {
                        const raster = common.blk_raster[index];
                        bx = raster & 3;
                        by = raster >> 2;
                    }
                    const predicted = mbm.predMode(d, m, bx, by);
                    const mode = m.i_modes[by * 4 + bx];
                    sink.decision(68, @intFromBool(mode == predicted));
                    if (mode == predicted) continue;
                    const rem = if (mode < predicted) mode else mode - 1;
                    sink.decision(69, @intCast(rem & 1));
                    sink.decision(69, @intCast(rem >> 1 & 1));
                    sink.decision(69, @intCast(rem >> 2 & 1));
                }
            }
            const chroma = m.chroma_mode;
            sink.decision(64 + mbm.chromaModeCtx(d), @intFromBool(chroma != 0));
            if (chroma == 0) return;
            sink.decision(67, @intFromBool(chroma > 1));
            if (chroma > 1) sink.decision(67, @intFromBool(chroma > 2));
        }

        /// A P mb_type's bins (table 9-37), and P_8x8's sub_mb_types, each
        /// 8x8.
        fn interType(sink: *Sink, m: *const mbm.Mb) void {
            sink.decision(14, 0);
            switch (m.shape) {
                .p16x16 => {
                    sink.decision(15, 0);
                    sink.decision(16, 0);
                },
                .p8x8 => {
                    sink.decision(15, 0);
                    sink.decision(16, 1);
                    for (0..4) |_| sink.decision(21, 1);
                },
                .p16x8 => {
                    sink.decision(15, 1);
                    sink.decision(17, 1);
                },
                .p8x16 => {
                    sink.decision(15, 1);
                    sink.decision(17, 0);
                },
            }
        }

        /// Each partition's ref_idx_l0 when there is more than one
        /// reference, then each one's mvd_l0.
        fn interPrediction(sink: *Sink, d: *const mbm.Dec, m: *const mbm.Mb, references: u32) void {
            const parts: u32 = switch (m.shape) {
                .p16x16 => 1,
                .p16x8, .p8x16 => 2,
                .p8x8 => 4,
            };
            if (references > 1) {
                for (0..parts) |part| {
                    const x, const y = mbm.partOrigin(m.shape, @intCast(part));
                    var ctx = mbm.refCtx(d, m, 0, x, y);
                    const ref: u32 = @intCast(m.ref[0][(y >> 1) * 2 + (x >> 1)]);
                    for (0..ref) |_| {
                        sink.decision(54 + ctx, 1);
                        ctx = (ctx >> 2) + 4;
                    }
                    sink.decision(54 + ctx, 0);
                }
            }
            for (0..parts) |part| {
                const x, const y = mbm.partOrigin(m.shape, @intCast(part));
                const mvd = m.mvd[0][y * 4 + x];
                for (0..2) |comp| motionDifference(sink, mbm.mvdCtx(d, m, 0, x, y, comp), comp, mvd[comp]);
            }
        }

        /// mvd_lX's bins (9.3.2.3): UEG3 of its magnitude - a truncated
        /// unary prefix to 9 in contexts, an Exp-Golomb suffix of order 3
        /// in bypass bins - and its sign.
        pub fn motionDifference(sink: *Sink, inc: usize, comp: usize, value: i32) void {
            const base: usize = if (comp == 0) 40 else 47;
            const magnitude: u32 = @abs(value);
            sink.decision(base + inc, @intFromBool(magnitude != 0));
            if (magnitude == 0) return;
            const prefix = @min(magnitude, 9);
            var ctx: usize = base + 3;
            for (1..prefix) |count| {
                sink.decision(ctx, 1);
                if (count < 4) ctx += 1;
            }
            if (magnitude < 9) {
                sink.decision(ctx, 0);
            } else {
                expGolomb(sink, magnitude - 9, 3);
            }
            sink.bypass(@intFromBool(value < 0));
        }

        /// coded_block_pattern's bins (9.3.2.6): a bin for each luma 8x8
        /// block, then chroma's.
        fn codedBlockPattern(sink: *Sink, d: *const mbm.Dec, cbp: u8) void {
            for (0..4) |b8| sink.decision(73 + mbm.cbpLumaCtx(d, cbp, b8), @intCast(cbp >> @intCast(b8) & 1));
            const chroma = cbp >> 4;
            sink.decision(77 + mbm.cbpChromaCtx(d, false), @intFromBool(chroma != 0));
            if (chroma != 0) sink.decision(77 + mbm.cbpChromaCtx(d, true), @intFromBool(chroma == 2));
        }

        /// mb_qp_delta's bins (9.3.2.7): unary of its mapping to
        /// 0, 1, -1, 2, ..., the first bin's context by whether the
        /// macroblock before had one not 0.
        fn qpDelta(sink: *Sink, last_dqp: bool, delta: i32) void {
            const mapped: u32 = if (delta > 0) @intCast(2 * delta - 1) else @intCast(-2 * delta);
            sink.decision(60 + @as(usize, @intFromBool(last_dqp)), @intFromBool(mapped != 0));
            if (mapped == 0) return;
            for (1..mapped) |count| sink.decision(if (count == 1) 62 else 63, 1);
            sink.decision(if (mapped == 1) 62 else 63, 0);
        }

        /// The residual blocks of `m` as its coded block pattern says:
        /// Intra_16x16's DCs, then each 8x8 block whole or its four 4x4
        /// blocks; then chroma's DCs and AC (7.3.5.3).
        fn residual(sink: *Sink, d: *const mbm.Dec, m: *const mbm.Mb, levels: *const Levels) void {
            const Cat = mbm.Cat;
            if (m.kind == .i16x16) block(sink, &levels.dc, Cat.dc16[0], mbm.cbfDcCtx(d, m, 0));
            for (0..4) |b8| {
                if (m.cbp >> @intCast(b8) & 1 == 0) continue;
                if (m.t8x8) {
                    // 4:2:0 has no coded_block_flag for 8x8 blocks.
                    block(sink, &levels.luma8[b8], Cat.blk8[0], null);
                    continue;
                }
                for (0..4) |index| {
                    const raster = common.blk_raster[b8 * 4 + index];
                    const ctx = mbm.cbfCtx4(d, m, 0, raster & 3, raster >> 2, false, false);
                    if (m.kind == .i16x16) {
                        block(sink, levels.luma[raster][0..15], Cat.ac[0], ctx);
                    } else {
                        block(sink, &levels.luma[raster], Cat.blk4[0], ctx);
                    }
                }
            }
            const chroma = m.cbp >> 4;
            if (chroma == 0) return;
            for (0..2) |plane| block(sink, &levels.chroma_dc[plane], Cat.chroma_dc, mbm.cbfDcCtx(d, m, @intCast(plane + 1)));
            if (chroma != 2) return;
            for (0..2) |plane| {
                for (0..4) |index| {
                    const bx: u32 = @intCast(index & 1);
                    const by: u32 = @intCast(index >> 1);
                    const ctx = mbm.cbfCtx4(d, m, plane + 1, bx, by, true, false);
                    block(sink, levels.chroma_ac[plane][index][0..15], Cat.chroma_ac, ctx);
                }
            }
        }

        /// A block's levels in scan order (7.3.5.3.3, 9.3.2.7): its
        /// coded_block_flag when its kind has one (`cbf_ctx`), the map of
        /// the significant levels and of the last, then each level from
        /// the last back - its magnitude less one as UEG0 with a prefix to
        /// 14, in contexts by the levels of 1 and larger met so far, and
        /// its sign. Without a safe build's checks (common.checked): the
        /// levels are read below their length, the 8x8 maps' tables below
        /// 63 and the contexts' bases by `cat`, one of the 14 kinds.
        pub fn block(sink: *Sink, levels: []const i32, cat: u8, cbf_ctx: ?usize) void {
            @setRuntimeSafety(common.checked);
            const max: u32 = @intCast(levels.len);
            var last: u32 = 0;
            var count: u32 = 0;
            for (levels, 0..) |level, at| {
                if (level == 0) continue;
                last = @intCast(at);
                count += 1;
            }
            if (cbf_ctx) |ctx| sink.decision(mbm.cbf_base[cat] + ctx, @intFromBool(count != 0));
            if (count == 0) return;
            const significant = mbm.sig_base[0][cat];
            const last_ctx = mbm.last_base[0][cat];
            var at: u32 = 0;
            while (at + 1 < max) : (at += 1) {
                var inc_significant: usize = at;
                var inc_last: usize = at;
                if (max == 64) {
                    inc_significant = mbm.sig8[0][at];
                    inc_last = mbm.last8[at];
                } else if (cat == mbm.Cat.chroma_dc) {
                    // 4:2:0: NumC8x8 is 1.
                    inc_significant = @min(at, 2);
                    inc_last = inc_significant;
                }
                const set = levels[at] != 0;
                sink.decision(significant + inc_significant, @intFromBool(set));
                if (!set) continue;
                sink.decision(last_ctx + inc_last, @intFromBool(at == last));
                if (at == last) break;
            }
            const magnitude_ctx = mbm.abs_base[cat];
            const most_larger: u32 = if (cat == mbm.Cat.chroma_dc) 3 else 4;
            var ones: u32 = 0;
            var larger: u32 = 0;
            var index: u32 = last + 1;
            while (index > 0) {
                index -= 1;
                const level = levels[index];
                if (level == 0) continue;
                const magnitude: u32 = @abs(level);
                const value = magnitude - 1;
                const first: usize = if (larger != 0) 0 else @min(4, 1 + ones);
                sink.decision(magnitude_ctx + first, @intFromBool(value != 0));
                if (value != 0) {
                    const rest: usize = 5 + @min(most_larger, larger);
                    const prefix = @min(value, 14);
                    for (1..prefix) |_| sink.decision(magnitude_ctx + rest, 1);
                    if (value < 14) {
                        sink.decision(magnitude_ctx + rest, 0);
                    } else {
                        expGolomb(sink, value - 14, 0);
                    }
                }
                sink.bypass(@intFromBool(level < 0));
                if (magnitude == 1) ones += 1 else larger += 1;
            }
        }

        /// An Exp-Golomb code of order `order` in bypass bins (9.3.2.3's
        /// suffix).
        fn expGolomb(sink: *Sink, value: u32, order: u5) void {
            var left = value;
            var k = order;
            while (left >= @as(u32, 1) << k) {
                sink.bypass(1);
                left -= @as(u32, 1) << k;
                k += 1;
            }
            sink.bypass(0);
            while (k > 0) {
                k -= 1;
                sink.bypass(@intCast(left >> k & 1));
            }
        }
    };
}
