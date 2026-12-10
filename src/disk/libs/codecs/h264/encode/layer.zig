// SPDX-License-Identifier: MIT
//! The macroblock layer written with CAVLC (7.3.5) for an intra
//! macroblock of an I slice: mb_type, the prediction modes, the coded
//! block pattern, mb_qp_delta and the residual blocks.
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

/// The bits an I_PCM macroblock takes when it starts at bit `position`:
/// mb_type, the alignment, 384 samples.
pub fn pcmBits(position: usize) usize {
    const after_type = position + 9;
    return 9 + (8 - after_type % 8) % 8 + 384 * 8;
}

/// An I_PCM macroblock at `d`'s place: mb_type 25, zeros to the byte's
/// end, and its samples from `source`, luma then Cb then Cr.
pub fn writePcm(writer: *Writer, d: *const mbm.Dec, source: *const intra.Source) void {
    writer.ue(25);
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

/// The macroblock `m` at `d`'s place, with its `levels`.
pub fn write(writer: *Writer, d: *const mbm.Dec, m: *const mbm.Mb, levels: *const Levels) void {
    const luma_pattern = m.cbp & 15;
    const chroma_pattern = m.cbp >> 4;
    if (m.kind == .i16x16) {
        writer.ue(1 + @as(u32, m.i16_mode) + 4 * @as(u32, chroma_pattern) + (if (luma_pattern != 0) @as(u32, 12) else 0));
    } else {
        writer.ue(0);
        for (0..16) |block| {
            const raster = common.blk_raster[block];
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
