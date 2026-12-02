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
/// (`image-rendering: pixelated` or `crisp-edges`).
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
/// graphics.library/`ScalePixelArray`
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
                const pen_tags = [_]utility.TagItem{
                    .{ .tag = graphics.RPTAG_APen, .data = item.colour },
                    .{},
                };
                gb.SetRPAttrs(rp, &pen_tags);
                const r = graphics.Rect{ .min_x = x + left, .min_y = y + top, .max_x = x + right, .max_y = y + bottom };
                if (r.max_x > r.min_x and r.max_y > r.min_y) gb.RectFill(rp, &r);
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
        }
    }
}
