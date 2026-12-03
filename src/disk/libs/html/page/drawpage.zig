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
const unit = engine.page_seam.unit;
const paint = engine.page_paint;

comptime {
    // A page's lengths go to graphics' tilings as they are.
    if (unit != 64) @compileError("a page's unit is not graphics' 64th of a pixel");
}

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
/// `background-repeat` says, within the box `background-clip` names -
/// all of a layer's copies in one call of graphics' `TilePixelArray`,
/// so a picture of a few pixels across a window costs no more than its
/// pixels. A colour that is not opaque - `rgba()`, a `transparent` mixed in -
/// is laid over what is drawn beneath it. Text marked with `MarkPage`
/// (since 1.2) is drawn in its marked colours over its marked ground.
/// Since 1.3 a run of text that reads from right to left is drawn so,
/// through graphics' `RPTAG_TextDirection`: from its right end, its
/// mirrored characters as their mirror images.
/// Since 1.2 the page's boxes are floated, positioned and stacked as
/// CSS has them; a box that cuts off what it holds (`overflow`) draws
/// it within itself, one that scrolls where it is scrolled to
/// (`ScrollNode`) with its scroll bars - in `scrollbar-color`, as thick
/// as `scrollbar-width` says, its thumb as long and as far along as
/// what is seen of what it holds -, and a box `fixed` to the viewport
/// where the viewport is scrolled to.
/// Nothing is drawn outside `area` or the RastPort's clip; the RastPort's
/// pen, mode, font, clip, spacing, smoothing and text direction are as
/// they were after the call. A page not laid out, or whose last layout ran out of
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
/// graphics.library/`ScalePixelArray`,
/// graphics.library/`TilePixelArray`, graphics.library/`RectFill`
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
    var direction: u32 = graphics.TEXTDIR_LEFT_TO_RIGHT;
    const get = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&pen) },
        .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&font) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @intFromPtr(&letter) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @intFromPtr(&word) },
        .{ .tag = graphics.RPTAG_Smooth, .data = @intFromPtr(&smooth) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = @intFromPtr(&direction) },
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
            .{ .tag = graphics.RPTAG_TextDirection, .data = direction },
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

    // The clips the page's boxes set, in each other: each within the
    // one it is in, the RastPort's clip set to the innermost. Those
    // deeper than the stack is are taken as the deepest it holds.
    var clips: [most_clips]graphics.Rect = undefined;
    var depth: usize = 0;
    var beyond: usize = 0;
    var current = within;
    // The marked runs, in the list's order (`MarkPage`).
    const marks = h.page.marks.items();
    var mark_at: usize = 0;
    // How far what is drawn is moved: by the boxes that scroll it, the
    // viewport for what is `fixed` to it, a box `sticky`.
    const vp = h.page.viewport orelse [2]u32{ 0, 0 };
    var shifts = paint.Shifts{ .viewport = .{ h.page.view[0], h.page.view[1], @as(i32, @intCast(@min(vp[0], 1 << 20))) * unit, @as(i32, @intCast(@min(vp[1], 1 << 20))) * unit } };

    for (h.page.display.items(), 0..) |*listed, index| {
        if (shifts.take(listed)) continue;
        var item = listed.*;
        item.x +|= shifts.x;
        item.y +|= shifts.y;
        item.baseline +|= shifts.y;
        item.tile.x +|= shifts.x;
        item.tile.y +|= shifts.y;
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
                    .{ .tag = graphics.RPTAG_TextDirection, .data = if (item.rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
                    .{},
                };
                gb.SetRPAttrs(rp, &text_tags);
                // A run read from right to left is drawn from its right
                // end (graphics.library 0.61).
                const point = x + (if (item.rtl) right else left);
                gb.Move(rp, point, y + pixels(item.baseline));
                gb.Text(rp, item.text.ptr, @intCast(item.text.len));
                // Marked: its ground over it, and the text again in its
                // ink, there and nowhere else.
                while (mark_at < marks.len and marks[mark_at].index < index) mark_at += 1;
                if (mark_at < marks.len and marks[mark_at].index == index) {
                    const m = marks[mark_at];
                    const r = graphics.Rect{
                        .min_x = @max(current.min_x, x + pixels(item.x + m.x0)),
                        .min_y = @max(current.min_y, y + top),
                        .max_x = @min(current.max_x, x + pixels(item.x + m.x1)),
                        .max_y = @min(current.max_y, y + bottom),
                    };
                    if (r.max_x > r.min_x and r.max_y > r.min_y) {
                        if (m.ground >> 24 != 0) {
                            const see_through = !graphics.penIsOpaque(m.ground);
                            gb.SetRPAttrs(rp, &[_]utility.TagItem{
                                .{ .tag = graphics.RPTAG_APen, .data = m.ground },
                                .{ .tag = graphics.RPTAG_DrMd, .data = if (see_through) graphics.DRMD_JAM1 | graphics.DRMD_BLEND else graphics.DRMD_JAM1 },
                                .{},
                            });
                            gb.RectFill(rp, &r);
                            if (see_through) gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });
                        }
                        gb.SetRPAttrs(rp, &[_]utility.TagItem{
                            .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&r) },
                            .{ .tag = graphics.RPTAG_APen, .data = m.ink },
                            .{},
                        });
                        gb.Move(rp, point, y + pixels(item.baseline));
                        gb.Text(rp, item.text.ptr, @intCast(item.text.len));
                        gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&current) }, .{} });
                    }
                }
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
                    .min_x = @max(current.min_x, x + left),
                    .min_y = @max(current.min_y, y + top),
                    .max_x = @min(current.max_x, x + right),
                    .max_y = @min(current.max_y, y + bottom),
                };
                if (painted.max_x <= painted.min_x or painted.max_y <= painted.min_y) continue;
                if (item.tile.width <= 0 or item.tile.height <= 0) continue;
                // Every copy that reaches in, in one call: the tile is in
                // the page's 64ths, from its corner at (x, y).
                const tiling = graphics.Tiling{
                    .x = x *| unit +| item.tile.x,
                    .y = y *| unit +| item.tile.y,
                    .width = item.tile.width,
                    .height = item.tile.height,
                    .step_x = item.tile.step_x,
                    .step_y = item.tile.step_y,
                };
                const from = graphics.Rect{ .max_x = @intCast(picture.width), .max_y = @intCast(picture.height) };
                gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(item.smooth) }, .{} });
                gb.TilePixelArray(rp, picture.pixels, picture.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &from, &tiling, &painted);
            },
            .clip => {
                if (depth == most_clips) {
                    beyond += 1;
                    continue;
                }
                clips[depth] = current;
                depth += 1;
                current = .{
                    .min_x = @max(current.min_x, x + left),
                    .min_y = @max(current.min_y, y + top),
                    .max_x = @min(current.max_x, x + right),
                    .max_y = @min(current.max_y, y + bottom),
                };
                // Nothing at all where the clips do not meet.
                if (current.max_x < current.min_x) current.max_x = current.min_x;
                if (current.max_y < current.min_y) current.max_y = current.min_y;
                gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&current) }, .{} });
            },
            .unclip => {
                if (beyond > 0) {
                    beyond -= 1;
                    continue;
                }
                if (depth == 0) continue;
                depth -= 1;
                current = clips[depth];
                gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&current) }, .{} });
            },
            // A scroll bar's thumb, where its box is scrolled to.
            .thumb => {
                const a = paint.thumbOf(listed) orelse continue;
                const r = graphics.Rect{
                    .min_x = x + pixels(a.x + shifts.x),
                    .min_y = y + pixels(a.y + shifts.y),
                    .max_x = x + pixels(a.x + shifts.x + a.width),
                    .max_y = y + pixels(a.y + shifts.y + a.height),
                };
                if (r.max_x <= x + area.min_x or r.min_x >= x + area.max_x or r.max_y <= y + area.min_y or r.min_y >= y + area.max_y) continue;
                gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_APen, .data = item.colour }, .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });
                if (r.max_x > r.min_x and r.max_y > r.min_y) gb.RectFill(rp, &r);
            },
            // Taken by the shifts.
            .scroll, .fixed, .sticky, .unshift => {},
        }
    }
}

/// How deep the clips of a page's boxes are kept in each other.
const most_clips = 64;
