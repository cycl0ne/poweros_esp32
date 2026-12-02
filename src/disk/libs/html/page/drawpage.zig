// SPDX-License-Identifier: MIT
//! DrawPage: a part of a page drawn.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const utility = sdk.utility;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");
const pixels = _page.pixels;
const rtg = sdk.rtg;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const unit = engine.page_seam.unit;

/// The part `area` of a page drawn into a RastPort.
///
/// SYNOPSIS:
/// ```zig
/// fn DrawPage(hb: *HTMLBase, page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect) void
/// ```
///
/// SINCE: 1.1. LVO -92.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `rp`: where it is drawn.
/// - `x`, `y`: where in `rp` the page's top left corner goes; the part
///   of a page scrolled down by 300 pixels is drawn at `y` -300.
/// - `area`: the part of the page drawn, in the page's pixels, from
///   `min` to `max` - the pixels of the window that are to be drawn
///   again, less `x` and `y`.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// What the page draws that reaches into `area` is drawn there, in the
/// order CSS paints it: the canvas - the root's background or the
/// body's, over the `Canvas` colour of the root's colour scheme -, then
/// each block's background and
/// borders, then the lines - the backgrounds and borders of the inline
/// boxes, the text, its decorations, the pictures -, a list's markers
/// beside them. A picture is scaled to fill its box inside its border
/// and padding, mixed over what is drawn beneath it where it is not
/// opaque; smooth, unless the page asks for its pixels kept whole
/// (`image-rendering: pixelated` or `crisp-edges`). A background's
/// pictures are drawn as its colour is, under the borders: each copy
/// of one scaled to the size `background-size` gives it, as often as
/// `background-repeat` says, within the box `background-clip` names.
/// A colour that is not opaque - `rgba()`, a `transparent` mixed in -
/// is laid over what is drawn beneath it.
/// Nothing is drawn outside `area` or the RastPort's clip; the RastPort's
/// pen, mode, font, clip, spacing and smoothing are as they were after
/// the call. A page not laid out, or whose last layout ran out of
/// memory, draws nothing.
///
/// Every edge falls on a whole pixel as a browser puts it there, and
/// text is drawn by graphics in the fonts it was measured in.
///
/// CONTEXT:
/// - Waits: no, but drawing text loads the glyphs it has not drawn
///   before. The pictures were fetched and made as the page was laid
///   out.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None; the RastPort is the caller's.
///
/// NOTES:
/// The canvas covers the page and the whole viewport: a program that
/// draws the area below a short page gets the page's canvas there.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `LayoutPage`, `PageSize`, graphics.library/`Text`,
/// graphics.library/`ScalePixelArray`, graphics.library/`RectFill`
///
/// EXAMPLES:
/// ```zig
/// // The window's inner box, the page scrolled down by `top`.
/// const area = graphics.Rect{ .min_x = 0, .min_y = top, .max_x = inner_width, .max_y = top + inner_height };
/// hb.DrawPage(page, rp, left_edge, top_edge - top, &area);
/// ```
pub fn DrawPage(hb: *HTMLBase, page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect) void {
    _ = hb;
    const h = _page.heldOf(page);
    if (!h.page.laid) return;
    const gb = h.gb;
    // What the RastPort had, to give back.
    var pen: u32 = 0;
    var mode: u32 = 0;
    var font: usize = 0;
    var clip: graphics.Rect = .{};
    var letter: i32 = 0;
    var word: i32 = 0;
    var smooth: u32 = 0;
    const get = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&pen) },
        .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&font) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @intFromPtr(&letter) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @intFromPtr(&word) },
        .{ .tag = graphics.RPTAG_Smooth, .data = @intFromPtr(&smooth) },
        .{},
    };
    gb.GetRPAttrs(rp, &get);
    defer {
        const back = [_]utility.TagItem{
            .{ .tag = graphics.RPTAG_APen, .data = pen },
            .{ .tag = graphics.RPTAG_DrMd, .data = mode },
            .{ .tag = graphics.RPTAG_Font, .data = font },
            .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) },
            .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, letter)) },
            .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, word)) },
            .{ .tag = graphics.RPTAG_Smooth, .data = smooth },
            .{},
        };
        gb.SetRPAttrs(rp, &back);
    }
    // The area in the RastPort, within its clip.
    const within = graphics.Rect{
        .min_x = @max(clip.min_x, x + area.min_x),
        .min_y = @max(clip.min_y, y + area.min_y),
        .max_x = @min(clip.max_x, x + area.max_x),
        .max_y = @min(clip.max_y, y + area.max_y),
    };
    if (within.max_x <= within.min_x or within.max_y <= within.min_y) return;
    const set = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&within) },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
        .{},
    };
    gb.SetRPAttrs(rp, &set);

    for (h.page.display.items()) |item| {
        const left = pixels(item.x);
        const top = pixels(item.y);
        const right = pixels(item.x + item.width);
        const bottom = pixels(item.y + item.height);
        switch (item.kind) {
            .rect => {
                if (right <= area.min_x or left >= area.max_x or bottom <= area.min_y or top >= area.max_y) continue;
                // A colour that lets what is beneath show through is laid
                // over it; an opaque one written, as the engine writes it.
                const see_through = !graphics.penIsOpaque(item.colour);
                const pen_tags = [_]utility.TagItem{
                    .{ .tag = graphics.RPTAG_APen, .data = item.colour },
                    .{ .tag = graphics.RPTAG_DrMd, .data = if (see_through) graphics.DRMD_JAM1 | graphics.DRMD_BLEND else graphics.DRMD_JAM1 },
                    .{},
                };
                gb.SetRPAttrs(rp, &pen_tags);
                const r = graphics.Rect{ .min_x = x + left, .min_y = y + top, .max_x = x + right, .max_y = y + bottom };
                if (r.max_x > r.min_x and r.max_y > r.min_y) gb.RectFill(rp, &r);
                if (see_through) gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });
            },
            .text => {
                // A glyph's ink may reach past the line's room by half
                // its height either way.
                const reach = @divTrunc(bottom - top, 2) + 1;
                if (right + reach <= area.min_x or left - reach >= area.max_x or bottom + reach <= area.min_y or top - reach >= area.max_y) continue;
                const f = item.font orelse continue;
                const face: *const _page.Face = @ptrCast(@alignCast(f));
                if (face.none or item.text.len == 0) continue;
                const text_tags = [_]utility.TagItem{
                    .{ .tag = graphics.RPTAG_APen, .data = item.colour },
                    .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(face.font) },
                    .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, item.spacing.letter)) },
                    .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, item.spacing.word)) },
                    .{},
                };
                gb.SetRPAttrs(rp, &text_tags);
                gb.Move(rp, x + left, y + pixels(item.baseline));
                gb.Text(rp, item.text.ptr, @intCast(item.text.len));
            },
            .picture => {
                if (right <= area.min_x or left >= area.max_x or bottom <= area.min_y or top >= area.max_y) continue;
                const handle = item.picture orelse continue;
                const picture: *const _page.Picture = @ptrCast(@alignCast(handle));
                const smooth_tags = [_]utility.TagItem{
                    .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(item.smooth) },
                    .{},
                };
                gb.SetRPAttrs(rp, &smooth_tags);
                const from = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = @intCast(picture.width), .max_y = @intCast(picture.height) };
                const into = graphics.Rect{ .min_x = x + left, .min_y = y + top, .max_x = x + right, .max_y = y + bottom };
                if (into.max_x > into.min_x and into.max_y > into.min_y) {
                    gb.ScalePixelArray(rp, picture.pixels, picture.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &from, &into);
                }
            },
            .tiles => {
                if (right <= area.min_x or left >= area.max_x or bottom <= area.min_y or top >= area.max_y) continue;
                const handle = item.picture orelse continue;
                const picture: *const _page.Picture = @ptrCast(@alignCast(handle));
                // Its painting area, within what is drawn.
                const painted = graphics.Rect{
                    .min_x = @max(within.min_x, x + left),
                    .min_y = @max(within.min_y, y + top),
                    .max_x = @min(within.max_x, x + right),
                    .max_y = @min(within.max_y, y + bottom),
                };
                if (painted.max_x <= painted.min_x or painted.max_y <= painted.min_y) continue;
                const tile_tags = [_]utility.TagItem{
                    .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&painted) },
                    .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(item.smooth) },
                    .{},
                };
                gb.SetRPAttrs(rp, &tile_tags);
                drawTiles(gb, rp, picture, item.tile, x, y, painted);
                gb.SetRPAttrs(rp, &set);
            },
        }
    }
}

/// The copies of a background's picture that reach into `painted`, the
/// page's top left corner at (`x`, `y`): each scaled to the tile's size,
/// its edges on whole pixels, so that copies side by side meet.
fn drawTiles(gb: *GraphicsBase, rp: *graphics.RastPort, picture: *const _page.Picture, tile: engine.page_paint.Tile, x: i32, y: i32, painted: graphics.Rect) void {
    const from = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = @intCast(picture.width), .max_y = @intCast(picture.height) };
    const columns = copiesAlong(tile.x, tile.width, tile.step_x, (painted.min_x - x) * unit, (painted.max_x - x) * unit);
    const rows = copiesAlong(tile.y, tile.height, tile.step_y, (painted.min_y - y) * unit, (painted.max_y - y) * unit);
    var row = rows[0];
    while (row < rows[1]) : (row += 1) {
        const ty = tile.y + row * tile.step_y;
        var column = columns[0];
        while (column < columns[1]) : (column += 1) {
            const tx = tile.x + column * tile.step_x;
            const into = graphics.Rect{
                .min_x = x + pixels(tx),
                .min_y = y + pixels(ty),
                .max_x = x + pixels(tx + tile.width),
                .max_y = y + pixels(ty + tile.height),
            };
            if (into.max_x > into.min_x and into.max_y > into.min_y) {
                gb.ScalePixelArray(rp, picture.pixels, picture.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &from, &into);
            }
        }
    }
}

/// The copies along one side that reach into `min` to `max`, the copy at
/// `at` being the 0th: the first of them and the one after the last.
fn copiesAlong(at: i32, length: i32, step: i32, min: i32, max: i32) [2]i32 {
    if (step <= 0) return .{ 0, if (at < max and at + length > min) 1 else 0 };
    const first = @divFloor(min - at - length, step) + 1;
    const end = @divFloor(max - at - 1, step) + 1;
    return .{ first, @max(first, end) };
}
