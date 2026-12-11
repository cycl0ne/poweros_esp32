// SPDX-License-Identifier: MIT
//! The macroblock layer written with CAVLC (7.3.5): an intra
//! macroblock's mb_type, transform_size_8x8_flag and prediction modes,
//! or a P macroblock's partitions, reference indices and motion vector
//! differences; then the coded block pattern, a P macroblock's
//! transform_size_8x8_flag, mb_qp_delta and the residual blocks. A P slice
//! numbers the intra types five on (table 7-13), and its skipped
//! macroblocks are counted in mb_skip_run, which the slice's loop writes.
//!
//! Whatever the syntax derives from the macroblocks around - the
//! predicted Intra_4x4 mode, each block's nC - is derived by the
//! decoder's own functions (../mb.zig's `predMode` and `ncOf`) from the
//! same records the decoder keeps, so that the two agree on it.

const common = @import("../common.zig");
const mbm = @import("../mb.zig");
const Writer = @import("writer.zig").Writer;
const cavlc = @import("cavlc.zig");
const intra = @import("intra.zig");
const Levels = intra.Levels;

/// coded_block_pattern to its codeNum for intra macroblocks with
/// ChromaArrayType 1 or 2: table 9-4 the other way.
const intra_code: [48]u8 = blk: {
    var table: [48]u8 = undefined;
    for (mbm.cbp_intra, 0..) |pattern, code| table[pattern] = code;
    break :blk table;
};

/// The same for inter macroblocks.
const inter_code: [48]u8 = blk: {
    var table: [48]u8 = undefined;
    for (mbm.cbp_inter, 0..) |pattern, code| table[pattern] = code;
    break :blk table;
};

/// mb_type of an intra macroblock: 0 in an I slice, 5 in a P slice.
pub const intra_in_i: u32 = 0;
pub const intra_in_p: u32 = 5;

/// The bits an I_PCM macroblock takes when it starts at bit `position`:
/// mb_type, the alignment, 384 samples.
pub fn pcmBits(position: usize) usize {
    const after_type = position + 9;
    return 9 + (8 - after_type % 8) % 8 + 384 * 8;
}

/// An I_PCM macroblock at `d`'s place: mb_type 25 (past `first_intra`),
/// zeros to the byte's end, and its samples from `source`, luma then Cb
/// then Cr.
pub fn writePcm(writer: *Writer, d: *const mbm.Dec, source: *const intra.Source, first_intra: u32) void {
    writer.ue(first_intra + 25);
    writer.put(0, @intCast((8 - writer.position() % 8) % 8));
    for (0..3) |plane| {
        const size: usize = if (plane == 0) 16 else 8;
        const stride = source.stride[plane];
        const from = source.planes[plane] + @as(usize, d.mb_y) * size * stride + @as(usize, d.mb_x) * size;
        for (0..size) |row| {
            var column: usize = 0;
            while (column < size) : (column += 4) {
                const at = from + row * stride + column;
                writer.put(@as(u32, at[0]) << 24 | @as(u32, at[1]) << 16 | @as(u32, at[2]) << 8 | at[3], 32);
            }
        }
    }
}

/// The intra macroblock `m` at `d`'s place, with its `levels`; its
/// mb_type numbered from `first_intra` (`intra_in_i`, `intra_in_p`).
pub fn write(writer: *Writer, d: *const mbm.Dec, m: *const mbm.Mb, levels: *const Levels, first_intra: u32) void {
    const luma_pattern = m.cbp & 15;
    const chroma_pattern = m.cbp >> 4;
    if (m.kind == .i16x16) {
        writer.ue(first_intra + 1 + @as(u32, m.i16_mode) + 4 * @as(u32, chroma_pattern) + (if (luma_pattern != 0) @as(u32, 12) else 0));
    } else {
        writer.ue(first_intra);
        if (d.pps.transform_8x8) writer.flag(m.t8x8);
        const blocks: usize = if (m.t8x8) 4 else 16;
        for (0..blocks) |block| {
            // An 8x8 block's mode is kept on its first 4x4 block.
            const raster: u32 = if (m.t8x8) @intCast((block >> 1) * 8 + (block & 1) * 2) else common.blk_raster[block];
            const predicted = mbm.predMode(d, m, raster & 3, raster >> 2);
            const mode = m.i_modes[raster];
            if (mode == predicted) {
                writer.flag(true);
            } else {
                writer.flag(false);
                writer.put(if (mode < predicted) mode else mode - 1, 3);
            }
        }
    }
    writer.ue(m.chroma_mode);
    if (m.kind != .i16x16) writer.ue(intra_code[m.cbp]);
    if (m.cbp == 0 and m.kind != .i16x16) return;
    writer.se(m.qp_delta);
    residual(writer, d, m, levels);
}

/// The P macroblock `m` at `d`'s place - not skipped - with its `levels`,
/// in a slice of `references` reference indices: mb_type by its
/// partitions (P_8x8 with every sub-macroblock 8x8), each partition's
/// ref_idx_l0 when there is more than one, each partition's mvd_l0, the
/// coded block pattern, and mb_qp_delta and the residual when it has any.
pub fn writeInter(writer: *Writer, d: *const mbm.Dec, m: *const mbm.Mb, levels: *const Levels, references: u32) void {
    const parts: u32 = switch (m.shape) {
        .p16x16 => 1,
        .p16x8, .p8x16 => 2,
        .p8x8 => 4,
    };
    writer.ue(@intFromEnum(m.shape));
    if (m.shape == .p8x8) {
        for (0..4) |_| writer.ue(@intFromEnum(mbm.SubShape.s8x8));
    }
    if (references > 1) {
        for (0..parts) |part| {
            const x, const y = mbm.partOrigin(m.shape, @intCast(part));
            writer.te(@intCast(m.ref[0][(y >> 1) * 2 + (x >> 1)]), references - 1);
        }
    }
    for (0..parts) |part| {
        const x, const y = mbm.partOrigin(m.shape, @intCast(part));
        const mvd = m.mvd[0][y * 4 + x];
        writer.se(mvd[0]);
        writer.se(mvd[1]);
    }
    writer.ue(inter_code[m.cbp]);
    // P_8x8 is coded with 8x8 sub-macroblocks alone here.
    if (m.cbp & 15 != 0 and d.pps.transform_8x8) writer.flag(m.t8x8);
    if (m.cbp == 0) return;
    writer.se(m.qp_delta);
    residual(writer, d, m, levels);
}

/// The residual blocks of `m` (7.3.5.3) as its coded block pattern says:
/// Intra_16x16's DCs and AC, or each 8x8 block's four 4x4 blocks whole -
/// with 8x8 transforms the four its levels are spread over; then
/// chroma's DCs and AC.
fn residual(writer: *Writer, d: *const mbm.Dec, m: *const mbm.Mb, levels: *const Levels) void {
    const luma_pattern = m.cbp & 15;
    const chroma_pattern = m.cbp >> 4;
    if (m.kind == .i16x16) _ = cavlc.residualBlock(writer, mbm.ncOf(d, m, 0, 0, 0, false), &levels.dc, 16);
    for (0..4) |b8| {
        if (luma_pattern >> @intCast(b8) & 1 == 0) continue;
        for (0..4) |block| {
            const raster = common.blk_raster[b8 * 4 + block];
            const nc = mbm.ncOf(d, m, 0, raster & 3, raster >> 2, false);
            if (m.kind == .i16x16) {
                _ = cavlc.residualBlock(writer, nc, levels.luma[raster][0..15], 15);
            } else {
                _ = cavlc.residualBlock(writer, nc, &levels.luma[raster], 16);
            }
        }
    }
    if (chroma_pattern == 0) return;
    for (0..2) |plane| _ = cavlc.residualBlock(writer, -1, &levels.chroma_dc[plane], 4);
    if (chroma_pattern != 2) return;
    for (0..2) |plane| {
        for (0..4) |block| {
            const bx: u32 = @intCast(block & 1);
            const by: u32 = @intCast(block >> 1);
            _ = cavlc.residualBlock(writer, mbm.ncOf(d, m, plane + 1, bx, by, true), levels.chroma_ac[plane][block][0..15], 15);
        }
    }
}
