// SPDX-License-Identifier: MPL-2.0
//! ScalePixelArray: puts a rectangle of one's own pixels down at another
//! size.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const PixelFormat = rtg.bitmaps.PixelFormat;
const Rect = graphics.Rect;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const _blit = @import("_blit.zig");
const _scale = @import("_scale.zig");
const RastPort = _blit.RastPort;
const drawing = @import("../draw/_draw.zig");
const rastport = @import("../rastport/_rastport.zig");

/// Puts a rectangle of one's own pixels down at another size.
///
/// SYNOPSIS:
/// ```zig
/// fn ScalePixelArray(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_area: *const Rect, dest_area: *const Rect) void
/// ```
///
/// SINCE: 0.20. LVO -312.
///
/// INPUTS:
/// - `rp` - the RastPort. Its clip decides where the pixels land.
/// - `pixels` - the picture: rows of `pitch` bytes, each pixel in
///   `format`.
/// - `pitch` - bytes from one row of it to the next.
/// - `format` - a `rtg.bitmaps.PixelFormat` with colours.
/// - `src_area` - the part of the picture to take, half-open, measured
///   in the picture's own pixels.
/// - `dest_area` - where it lands and how big, half-open.
///
/// RESULT:
/// Nothing. `RPTAG_LastError` says `GERR_BAD_FORMAT` for a format with
/// no colours in it on either side, and nothing was written; an empty
/// `src_area` or `dest_area` writes nothing and is not an error.
///
/// BEHAVIOR:
/// Every pixel of the destination is the nearest pixel of the source: no
/// two are mixed, so a picture made larger has square pixels and one
/// made smaller drops rows and columns whole. That is what a picture
/// wants - a screenshot or a drawing scaled this way stays sharp and
/// stays itself - and it is what makes the work one pass with no memory
/// of its own. A RastPort that wants it smooth (`RPTAG_Smooth`) gets a
/// photograph's look instead: made larger, each pixel mixed from the four
/// of the source round its place; made smaller, each the mean of all the
/// source it covers, every pixel of it by how much of it is covered - so
/// nothing is left out, and a cover shrunk to a thumbnail keeps its fine
/// lines as their share of the colour. Each way is taken by itself: a
/// picture made narrower and taller is averaged across and mixed down.
///
/// Coverage is honoured where the format carries it, exactly as
/// `BlendPixelArray` does, so a picture with soft edges scales without
/// losing them.
///
/// A smooth scale of a `bgra32` or `rgba32` picture on to a surface of
/// either format is drawn by every core at once, on the machines whose
/// displays read their picture out of RAM.
///
/// The clip cuts the destination, and each piece of it still takes the
/// pixels that belong at that place, so a picture drawn in pieces is the
/// same picture as one drawn in a single call.
///
/// A smooth scale whose destination is one whole piece of a board's
/// buffer goes to the board's engine (`rtg.ScalePixels`) where it takes
/// the job - for an engine that scales in fixed steps, a size those steps
/// reach exactly; everything else is done here.
///
/// CONTEXT:
/// - Waits: yes, while another task holds the RastPort's lock
///   (`RPTAG_Lock`), if it has one.
/// - Interrupts: no. The work is unbounded, and it hands the rows it
///   wrote on to the display at the end.
/// - Locks: the RastPort's own, taken here; no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated. The picture stays the caller's.
///
/// NOTES:
/// `BitMapScale` does the same for a surface that is already in memory
/// as a bitmap; this is for pixels a program holds itself - a decoded
/// picture, a frame that came over the network.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WritePixelArray`, `BlendPixelArray`, `BitMapScale`
///
/// EXAMPLES:
/// ```zig
/// // A 640 by 400 picture into whatever room the gadget has.
/// gb.ScalePixelArray(rp, picture.ptr, 640 * 3, @intFromEnum(PixelFormat.rgb24),
///     &.{ .min_x = 0, .min_y = 0, .max_x = 640, .max_y = 400 }, &box);
/// ```
pub fn ScalePixelArray(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_area: *const Rect, dest_area: *const Rect) void {
    const held = rastport.hold(gb, rp);
    defer rastport.letGo(gb, held);
    rp.last_error = graphics.GERR_OK;
    const from: PixelFormat = @enumFromInt(format);
    if (rastport.packPen(from, 0) == null or rastport.packPen(rp.surface.format, 0) == null) {
        rp.last_error = graphics.GERR_BAD_FORMAT;
        return;
    }
    if (src_area.isEmpty() or dest_area.isEmpty()) return;
    var bound = Rect{};
    var any = false;
    scaleInto(gb, rp, pixels, pitch, from, src_area.*, dest_area.*, dest_area.*, &bound, &any);
    if (any) drawing.handOn(gb, rp, drawing.written(dest_area.*, bound));
}

/// A picture put down scaled into `dest_area` as `ScalePixelArray` puts
/// it down, of which only what lies in `within` is written: what
/// `TilePixelArray` draws a large copy with, cut by the rectangle it
/// covers. Nothing is handed on to the display; the rows written are
/// added to `bound`.
///
/// INPUTS:
/// - `gb` - the library, for the board's engine and exec's workers.
/// - `rp` - the RastPort, held by the caller.
/// - `pixels` - the picture.
/// - `pitch` - bytes from one of its rows to the next.
/// - `from` - its format, one with colours.
/// - `src_area` - the part of it taken, not empty.
/// - `dest_area` - where all of it lands, not empty.
/// - `within` - what of `dest_area` may be written.
/// - `bound` - the rows written so far, grown by these.
/// - `any` - whether any were; set when these are.
pub fn scaleInto(gb: *GraphicsBase, rp: *RastPort, pixels: [*]const u8, pitch: u32, from: PixelFormat, src_area: Rect, dest_area: Rect, within: Rect, bound: *Rect, any: *bool) void {
    const src_w = src_area.width();
    const src_h = src_area.height();
    const dest_w = dest_area.width();
    const dest_h = dest_area.height();
    const shown = Rect.intersect(dest_area, within);
    if (shown.isEmpty()) return;

    // The engine takes the picture only whole.
    if (shown.min_x == dest_area.min_x and shown.min_y == dest_area.min_y and
        shown.max_x == dest_area.max_x and shown.max_y == dest_area.max_y)
    {
        const described = rtg.RtgPixels{ .pixels = pixels, .pitch = pitch, .format = from, .x = src_area.min_x, .y = src_area.min_y };
        if (_blit.scaleByEngine(gb, rp, &described, src_area, dest_area)) {
            drawing.grow(bound, dest_area.min_y, any);
            drawing.grow(bound, dest_area.max_y - 1, any);
            return;
        }
    }

    const src_bytes = rastport.formatBits(from) / 8;
    const shrinks = src_w > dest_w or src_h > dest_h;
    var it = drawing.visible(rp, shown);

    while (it.next()) |r| {
        // Smooth between two surfaces of 32 bits a pixel: the columns
        // worked out once, the rows on every core.
        if (rp.smooth and _scale.smooth(gb, r, pixels, pitch, from, src_area, dest_area, .lay)) {
            drawing.grow(bound, r.rect.min_y, any);
            drawing.grow(bound, r.rect.max_y - 1, any);
            continue;
        }
        const to_format = r.surface.format;
        const to_bytes = _blit.pixelBytes(r.surface);
        const keep = drawing.keepsAlpha(r.surface);
        var y: i32 = r.rect.min_y;
        while (y < r.rect.max_y) : (y += 1) {
            // Where this row of the destination sits in the picture. The
            // sum is worked out from the destination's own corner, so a
            // piece of a clipped picture takes the same pixels it would
            // have taken whole.
            const sy = src_area.min_y + @as(i32, @intCast(@divTrunc(@as(i64, y - dest_area.min_y) * src_h, dest_h)));
            const row = pixels + @as(usize, @intCast(sy)) * pitch;
            const to = r.surface.pixels.? + @as(usize, @intCast(y + r.dy)) * r.surface.pitch +
                @as(usize, @intCast(r.rect.min_x + r.dx)) * to_bytes;
            var x: i32 = r.rect.min_x;
            if (rp.smooth) {
                // Between the pixels, for a RastPort that wants it smooth;
                // the mean of what each covers where it is made smaller.
                const fy = _blit.sourceOf(y, dest_area.min_y, dest_h, src_area.min_y, src_h);
                const down = _blit.spanOf(y, dest_area.min_y, dest_h, src_area.min_y, src_h);
                while (x < r.rect.max_x) : (x += 1) {
                    const pen = if (shrinks)
                        _blit.sampleOver(pixels, pitch, from, src_area, _blit.spanOf(x, dest_area.min_x, dest_w, src_area.min_x, src_w), down)
                    else
                        _blit.sampleBetween(pixels, pitch, from, src_area, _blit.sourceOf(x, dest_area.min_x, dest_w, src_area.min_x, src_w), fy);
                    _blit.blendPixel(to + @as(usize, @intCast(x - r.rect.min_x)) * to_bytes, to_bytes, to_format, pen, keep);
                }
                drawing.grow(bound, y, any);
                continue;
            }
            while (x < r.rect.max_x) : (x += 1) {
                const sx = src_area.min_x + @as(i32, @intCast(@divTrunc(@as(i64, x - dest_area.min_x) * src_w, dest_w)));
                const pen = rastport.unpackPen(from, drawing.getPixel(row + @as(usize, @intCast(sx)) * src_bytes, src_bytes));
                _blit.blendPixel(to + @as(usize, @intCast(x - r.rect.min_x)) * to_bytes, to_bytes, to_format, pen, keep);
            }
            drawing.grow(bound, y, any);
        }
    }
}
