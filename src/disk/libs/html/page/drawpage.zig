// SPDX-License-Identifier: MIT
//! DrawPage: a part of a page drawn.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const utility = sdk.utility;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");
const _media = @import("_media.zig");
const _runs = @import("_runs.zig");
const colourglyph = @import("colourglyph.zig");
const _zoom = @import("_zoom.zig");
const pixels = _page.pixels;
const rtg = sdk.rtg;
const unit = engine.page_seam.unit;
const paint = engine.page_paint;
const fx = engine.page_fx;
const space = engine.page_space;
const vector = sdk.vector;
const truetype = sdk.truetype;
const diskfont = sdk.diskfont;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const VectorBase = sdk.interface.vector.VectorBase;
const TrueTypeBase = sdk.interface.truetype.TrueTypeBase;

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
/// (`image-rendering: pixelated` or `crisp-edges`); stood up as its
/// Exif says the camera was held, as datatypes.library stands it up,
/// or as the file has it under `image-orientation: none` - a copy
/// turned back, made the first time it is drawn so; a background's and
/// a mask's pictures too (since 1.4). A background's
/// pictures are drawn as its colour is, under the borders: each copy
/// of one scaled to the size `background-size` gives it, as often as
/// `background-repeat` says, within the box `background-clip` names -
/// all of a layer's copies in one call of graphics' `TilePixelArray`,
/// so a picture of a few pixels across a window costs no more than its
/// pixels. A `border-image` is drawn in place of the borders, its
/// picture cut in nine and each part's copies laid in one such call of
/// its slice (since 1.4; a gradient's on a layer, as the effects are).
/// A background clipped to the text (`background-clip: text`) shows
/// through the glyphs and decoration lines of the box's text alone,
/// and layers that blend (`background-blend-mode`) blend with those
/// under them within the box's background, both on layers too.
/// The pictures are those the page chooses (since 1.4): of an
/// `<img>`'s `srcset` and the `<source>`s of its `<picture>`, and of an
/// `image-set()`, the one for a screen of a dot a pixel, shown its
/// file's size over its density; an `<object>`'s, an `<embed>`'s, a
/// `<video>`'s poster, `content`'s and `list-style-image`'s too, and an
/// SVG file drawn by svg.datatype.
/// Since 1.58 a `<video>`'s film, where the page was made with
/// `HPA_Media`, is drawn by its object (videocodec.datatype 1.3's
/// `DrawDTObjectA` with `VDTA_Fill`), its picture as it is up stretched
/// over the box `object-fit` and `object-position` place it in; before
/// its first picture is up, nothing. Over it, a video's and an audio
/// element's controls with `controls`, as Chrome 158 draws them: the
/// play button, the times, the timeline, the volume, full screen and
/// the menu's button, on a shade at the foot of a video and a grey pill
/// for a sound - dark where the element's `color-scheme` is -, hidden
/// as a film plays; a video with no picture to show is grey (`#333`).
/// A colour that is not opaque - `rgba()`, a `transparent` mixed in -
/// is laid over what is drawn beneath it. Text marked with `MarkPage`
/// (since 1.2) is drawn in its marked colours over its marked ground.
/// Since 1.3 a run of text that reads from right to left is drawn so,
/// through graphics' `RPTAG_TextDirection`: from its right end, its
/// mirrored characters as their mirror images.
/// Since 1.29 a text set down a column of vertical text (`writing-mode`'s
/// vertical and sideways modes) is drawn so through graphics.library
/// 0.65's `RPTAG_TextOrientation` - each character upright or turned as
/// `text-orientation` has it -, its marks, shadows, lines and stroke
/// down the column with it; graphics before 0.65 draws it across.
/// Since 1.33 a text's emphasis marks (`text-emphasis`) are drawn over
/// or under each of its characters - right or left of it down a
/// column -, each its mark's character in the text's font at half its
/// size, in `text-emphasis-color`.
/// Since 1.34 a text combined down a column (`text-combine-upright:
/// all`) is drawn across as one upright unit an em long - in the font's
/// forms half, a third or a quarter as wide where it is wider and the
/// font has them, else squeezed to the em on a layer, as a transform
/// is -, with one emphasis mark.
/// Since 1.4 a box's corners are rounded (`border-radius`), its
/// background and borders with them and what it cuts off cut off
/// round; a background's gradients are drawn - linear, radial and
/// conic, repeating, their colours mixed in the space they name -, a
/// box's shadows outside it and inset (`box-shadow`), and a stacking
/// context less opaque (`opacity`, `::first-letter`'s and
/// `::first-line`'s too) or moved, turned, scaled and skewed
/// (`transform`, `translate`, `rotate`, `scale`) is drawn as one: on a
/// layer of its own, as much of it as can show, then laid down. Since
/// 1.62 a layer is drawn at the scale its transform shows it at - an
/// `<svg>`'s `viewBox` its `<foreignObject>` is enlarged by, CSS's
/// `scale()`, nested ones multiplied -, its text through its font at
/// that size, its edges, pictures, gradients and shadows that large,
/// as sharp as Chrome draws it; one that scales more one way than the
/// other at the smaller, at least the page's pixel. A
/// picture is sized and placed in its box by `object-fit` and
/// `object-position`, cut off at its content box as `overflow` says.
/// A box's outline is drawn round it after its content (`outline`,
/// `outline-offset`, round where its corners are), a text's shadows
/// under it (`text-shadow`, blurred where they say). A stacking context
/// is drawn as one, too, where it is filtered (`filter`: `blur()`,
/// `drop-shadow()` and the colour functions), filters what is under it
/// within itself (`backdrop-filter`), blends with what is under it
/// (`mix-blend-mode` - a stacking context in which a box blends is
/// drawn on its own, as `isolation: isolate` does) or is cut to a shape
/// or a mask (`clip-path`'s basic shapes and boxes, `mask-*` of
/// gradients and pictures); a block within an inline box is drawn
/// through the inline box's opacity, filter and blend. What a box blends
/// with or filters under it is read from the page's own pixels: such a
/// page is drawn on a layer of the window's size first.
/// These are drawn by vector.library on layers of graphics.library
/// 0.63 that keep their alpha (`BMTAG_Alpha`), laid over the RastPort
/// with `BlendPixelArray`; a page without them draws as before, and
/// without the two libraries at those revisions they are not drawn - a
/// group as if it were none. A text stroked (`-webkit-text-stroke`,
/// over its fill or under it as `paint-order` says, its shadow too) is
/// its glyphs' outlines on the places `Text` puts the glyphs
/// (graphics.library 0.64's `TextGlyphs`), each font's outline opened
/// by diskfont.library - as the page is painted since 1.23, for the
/// call before - and its glyphs' segments read by truetype.library,
/// stroked by vector.library; a font of bitmaps, or graphics before
/// 0.64, draws the text without its stroke.
/// Since 1.2 the page's boxes are floated, positioned and stacked as
/// CSS has them; a box that cuts off what it holds (`overflow`) draws
/// it within itself, one that scrolls where it is scrolled to
/// (`ScrollNode`) with its scroll bars - in `scrollbar-color`, as thick
/// as `scrollbar-width` says, its thumb as long and as far along as
/// what is seen of what it holds -, and a box `fixed` to the viewport
/// where the viewport is scrolled to.
/// Since 1.14 a border, an outline, a column rule and a table's
/// collapsed border `dashed` or `dotted` is drawn in dashes or dots -
/// a dash or a dot on each corner, round ones where the corners are
/// round -, by vector.library as the other effects are; without it,
/// whole. A side of a border with rounded corners in a colour or a
/// style of its own reaches in to the middle of its corners' curves.
/// Since 1.21 a transform with depth (CSS Transforms 2: `perspective`
/// and `perspective()`, the turns about x and y, `translateZ()`,
/// `matrix3d()` ...) draws a box's layer where its plane is seen - read
/// smaller where it is farther off, cut where it would be behind the
/// eye, not at all where it is turned away with
/// `backface-visibility: hidden` -, by vector.library 1.7; before it, by
/// the transform's 2D part. The boxes of a 3D rendering context
/// (`transform-style: preserve-3d`) are drawn each on a layer of its own
/// and laid down together, back to front as the eye sees them, a plane
/// that crosses another cut where they meet. A clip path or a mask
/// under a transform with depth is not drawn (not yet).
/// Since 1.43 a box that scrolls and may be resized (`resize`, a
/// `<textarea>` by the system's sheet) draws its resizer as Blink draws
/// it: two short lines across the corner of its padding box, bottom
/// right - bottom left where its vertical bar is on the left -, dark
/// over light, over what it holds, a box of its own in it too; not
/// beside one scroll bar alone (not yet).
/// Since 1.59 an inline `<svg>`'s `<foreignObject>`s are drawn where
/// SVG's order has them, between the stretches of its graphics, each as
/// one stacking context - what is in it, whatever its `z-index`, drawn
/// with it - through the svg's `viewBox` and `preserveAspectRatio`, the
/// nested `<svg>`s' viewports and the transforms it is in and has; cut
/// off at its own box where its `overflow` says, at each nested
/// viewport that does, and at the svg's content box; the SVG groups
/// (`<g>`, a nested `<svg>`) around them less opaque, blended or
/// isolated laid down as one with them, as Chrome 158 draws them.
/// Since 1.61 so are the `clip-path` and `mask` that name an SVG
/// element by `url()` - a foreignObject's own, a group's around one,
/// a group's basic shape too - and a `filter` that names a `<filter>`:
/// drawn on all the group holds at once, its graphics and the
/// foreignObjects' content, as Chrome 158 draws them - the clip and the
/// mask, and the filter's region, by the alpha of the svg drawn again
/// with that element alone flooded white, the filter run as its
/// primitives in the element's user space. And
/// a page whose root element is SVG's `<svg>` - an SVG file read with
/// `HTMLA_XML`, as svg.datatype 1.18 hands one over to draw its
/// `<foreignObject>`s - lays no canvas under the root's background:
/// what it leaves undrawn stays as the RastPort holds it.
/// Nothing is drawn outside `area` or the RastPort's clip; the RastPort's
/// pen, mode, font, clip, spacing, smoothing, text direction,
/// `RPTAG_FractionalText` and `RPTAG_InkOverflow` are as they were after
/// the call; its point is
/// left where the last text drawn ended. A page not laid out, or whose
/// last layout ran out of memory, draws nothing.
///
/// Every edge falls on a whole pixel as a browser puts it there, and
/// text is drawn by graphics in the fonts it was measured in - since
/// 1.50 on graphics.library 0.67 from its advances in 64ths
/// (`RPTAG_FractionalText`) and from where it starts on the page, the
/// cursor at the whole pixel before it and the rest the point's fraction
/// (`RPTAG_TextFraction`): each glyph at the whole pixel its place on
/// the page rounds to, as a browser draws it. A line with text read from
/// right to left is painted in the order its pieces stand, its
/// ellipsis among them, as Blink paints it in its visual order (1.50).
///
/// CONTEXT:
/// - Waits: no, but drawing text loads the glyphs it has not drawn
///   before - for a moment, where another task loads the same. The
///   pictures were fetched and made as the page was laid out; since 1.23
///   vector.library and the outlines a stroked text or a text in colour
///   is drawn from are opened as the page is painted, before by the first
///   drawing that needed them. A picture turned back is made the first
///   time it is drawn so.
/// - Interrupts: no.
/// - Locks: none taken but for a moment, while a picture is turned back
///   (since 1.23); the caller keeps other tasks from changing the page.
///   Several may draw it at once (`DrawPageTagList`).
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None; the RastPort is the caller's. An effect's layers are taken for
/// the call and given back before it returns; the outlines a stroked
/// text is drawn from are the page's (since 1.23).
///
/// NOTES:
/// The canvas covers the page and the whole viewport: a program that
/// draws the area below a short page gets the page's canvas there - but
/// for a page whose root element is SVG's `<svg>`, which has none of
/// its own (since 1.59).
///
/// BUGS:
/// What a `<foreignObject>` holds is not filtered by a `<filter>` that
/// holds `feImage` or a lighting primitive, more than 16 primitives, or
/// takes its primitives from another by its `href` - its own or those
/// of the SVG elements it is in, a group's also where its
/// `primitiveUnits` are `objectBoundingBox` -, where Chrome filters it: the svg's
/// graphics alone are, as svg.datatype draws them (since 1.61; until
/// then no `clip-path`, `mask` nor `filter` by `url()` reached it).
/// What a transform scales up is drawn at its own size and then scaled,
/// softer than Chrome draws it, where it cannot be drawn at another: a
/// text in a font of the ROM, a box of a 3D rendering context, a group
/// that reads what is under it (`backdrop-filter`), is filtered by an
/// SVG `<filter>` or is drawn apart as it is animated, and the groups
/// it is in; and the larger way of one that scales more one way than
/// the other (`scale(2, 1)`).
///
/// SEE ALSO:
/// `LayoutPage`, `PageSize`, graphics.library/`Text`,
/// graphics.library/`ScalePixelArray`,
/// graphics.library/`TilePixelArray`, graphics.library/`RectFill`,
/// graphics.library/`BlendPixelArray`, graphics.library/`TextGlyphs`,
/// vector.library/`FillPath`, vector.library/`StrokePath`
///
/// EXAMPLES:
/// ```zig
/// // The window's inner box, the page scrolled down by `top`.
/// const area = graphics.Rect{ .min_x = 0, .min_y = top, .max_x = inner_width, .max_y = top + inner_height };
/// hb.DrawPage(page, rp, left_edge, top_edge - top, &area);
/// ```
pub fn DrawPage(hb: *HTMLBase, page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect) void {
    _ = hb;
    _ = drawPart(page, rp, x, y, area, .all);
}

/// Which of a page's parts is drawn (`DrawPageTagList`'s `HDPA_Layer`):
/// all of it; what scrolls with the page, without what is bound to the
/// viewport and the groups that move; what is bound alone, over what is
/// there; or the groups that move alone, from the layers kept of them.
pub const Part = enum { all, page, viewport, moving };

/// The part `part` of a page drawn into `rp` within `area`, as
/// `DrawPage` draws it. False, and nothing drawn, where the page's parts
/// may not be drawn apart (`paint.Layers.apart`); `all` always is.
pub fn drawPart(page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect, part: Part) bool {
    const h = _page.heldOf(page);
    if (!h.page.laid) return true;
    if (part != .all and !h.page.layers.apart) return false;
    // Nothing bound to the viewport, or drawn over what moves: nothing
    // to draw of it. The layers kept of what moved before and moves no
    // more, or was painted again, given back.
    if (part == .viewport and !h.page.layers.bound and h.page.layers.above_count == 0) return true;
    if (part == .moving) forgetKept(h, false);
    if (part == .moving and h.page.layers.moving_count == 0) return true;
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
    var style: u32 = 0;
    var orientation: u32 = graphics.TEXTORIENT_HORIZONTAL;
    var fine: u32 = 0;
    const get = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&pen) },
        .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&font) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @intFromPtr(&letter) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @intFromPtr(&word) },
        .{ .tag = graphics.RPTAG_Smooth, .data = @intFromPtr(&smooth) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = @intFromPtr(&direction) },
        .{ .tag = graphics.RPTAG_TextStyle, .data = @intFromPtr(&style) },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = @intFromPtr(&orientation) },
        .{ .tag = graphics.RPTAG_FractionalText, .data = @intFromPtr(&fine) },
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
            .{ .tag = graphics.RPTAG_TextStyle, .data = style },
            .{ .tag = graphics.RPTAG_TextOrientation, .data = orientation },
            .{ .tag = graphics.RPTAG_FractionalText, .data = fine },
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
    if (within.max_x <= within.min_x or within.max_y <= within.min_y) return true;
    // Its text along lines, but where a column's is drawn (1.29), and
    // set from its advances in 64ths, as it was measured (1.50).
    const set = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&within) },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_HORIZONTAL },
        .{ .tag = graphics.RPTAG_FractionalText, .data = 1 },
        .{},
    };
    gb.SetRPAttrs(rp, &set);
    // The ink of its glyphs above and below their lines drawn - a
    // kasra, a fallback's mark -, as a browser draws it (1.57).
    var overflow: u32 = 0;
    const overflows = _runs.inkOverflows(gb);
    if (overflows) {
        gb.GetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_InkOverflow, .data = @intFromPtr(&overflow) }, .{} });
        gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_InkOverflow, .data = 1 }, .{} });
    }
    defer if (overflows) gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_InkOverflow, .data = overflow }, .{} });

    // The clips the page's boxes set, in each other: each within the
    // one it is in, the RastPort's clip set to the innermost. Those
    // deeper than the stack is are taken as the deepest it holds. The
    // stack in the room the groups open are kept in (`Groups.room`).
    var depth: usize = 0;
    var beyond: usize = 0;
    var current = within;
    // The marked runs, in the list's order: a fragment's text found
    // (`TargetText`), and over it what is marked (`MarkPage`).
    const mark_lists = [2][]const engine.page.Mark{ h.page.target_marks.items(), h.page.marks.items() };
    var mark_at = [2]usize{ 0, 0 };
    // How far what is drawn is moved: by the boxes that scroll it, the
    // viewport for what is `fixed` to it, a box `sticky`.
    const vp = h.page.viewport orelse [2]u32{ 0, 0 };
    var shifts = paint.Shifts{ .viewport = .{ h.page.view[0], h.page.view[1], @as(i32, @intCast(@min(vp[0], 1 << 20))) * unit, @as(i32, @intCast(@min(vp[1], 1 << 20))) * unit } };
    // Where it draws: the RastPort, where the page's corner is in it, the
    // clip, and the part of the page that may show - a group's layer's
    // while one is drawn.
    var to = rp;
    var ox = x;
    var oy = y;
    var cull = area.*;
    // The pixels `to` draws on, where they are the library's own: a
    // group's layer.
    var surface: ?*rtg.Surface = null;
    // The effects, where the page has any and the libraries draw them;
    // the groups open, those past the most - or too large, or without
    // the libraries - drawn as if they were none, and those of which
    // nothing shows passed by.
    var effects: ?Effects = null;
    if (h.page.fx.effects.len > 0) {
        if (_page.vectorOf(h)) |vb| effects = .{ .gb = gb, .vb = vb };
    }
    var groups: Groups = .{};
    // Where the layer drawn on is drawn at a scale, or a fraction of a
    // pixel along (1.62): how the page's pixels land on it.
    var zoom: ?fx.Zoom = null;
    // The 3D rendering contexts open, and their planes drawn (since 1.21).
    var planes3d = Depth{ .memory = _base.memoryOf(h.hb) };
    defer {
        if (effects) |*e| for (planes3d.planesFrom(0)) |pl| if (pl.layer) |l| l.free(e);
        planes3d.deinit();
    }
    // The outlines a stroked text's glyphs are drawn from, opened as it
    // needs them.
    var strokes = Strokes{ .h = h, .memory = _base.memoryOf(h.hb) };
    defer strokes.deinit();
    defer {
        // Those a list left open: given back, drawn nowhere.
        if (groups.room) |room| {
            while (groups.count > 0) {
                groups.count -= 1;
                const o = &room.open[groups.count];
                if (o.bare) continue;
                gb.FreeRastPort(o.layer_rp);
                o.layer.free(&effects.?);
            }
            _base.memoryOf(h.hb).destroy(Room, room);
        }
        if (effects) |*e| e.deinit();
    }
    const page_width = pixels(h.page.width);
    const page_height = pixels(h.page.height);
    // A page that blends a group with what is under it, or filters
    // that, is drawn on a layer of its own first - what is under each
    // is then pixels of the library's own -, laid down at the end. Its
    // part that scrolls is drawn so as far round the piece asked for as
    // what reads there reads (`paint.Layers.reach`): near the piece's
    // edge it reads what the page drawn whole has. What blends is in no
    // other part (`paint.Layers.apart`).
    var whole: ?Whole = null;
    if (effects) |*e| if (h.page.fx.backdrops) switch (part) {
        .all => whole = Whole.make(e, current, current),
        .page => {
            // Only round a piece that something reading lands in: nothing
            // in the others reads past them.
            const piece = [4]i32{ current.min_x - x, current.min_y - y, current.max_x - x, current.max_y - y };
            const r = if (h.page.layers.readsIn(piece)) h.page.layers.reach else 0;
            whole = Whole.make(e, .{ .min_x = current.min_x - r, .min_y = current.min_y - r, .max_x = current.max_x + r, .max_y = current.max_y + r }, current);
            if (whole != null) cull = .{ .min_x = cull.min_x - r, .min_y = cull.min_y - r, .max_x = cull.max_x + r, .max_y = cull.max_y + r };
        },
        .viewport, .moving => {},
    };
    defer if (whole) |w| {
        w.layDown(&effects.?, rp);
        gb.FreeRastPort(w.rp);
        w.layer.free(&effects.?);
    };
    if (whole) |w| {
        to = w.rp;
        ox -= w.rect.min_x;
        oy -= w.rect.min_y;
        surface = w.layer.surface;
        current = .{ .min_x = 0, .min_y = 0, .max_x = w.rect.max_x - w.rect.min_x, .max_y = w.rect.max_y - w.rect.min_y };
        gb.SetRPAttrs(to, &[_]utility.TagItem{
            .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&current) },
            .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
            .{},
        });
    }

    // Which of the shifts open keep what they hold to the viewport, and
    // how many of those are open: drawn by the part `viewport`, passed by
    // in the part `page`.
    var bound_stack: [paint.most_shifts]bool = undefined;
    var bound_top: usize = 0;
    var bound_beyond: usize = 0;
    var bound_depth: usize = 0;

    // What scrolls with the page but is drawn over what is bound: in the
    // viewport's part, not the page's (`paint.Layers.above`).
    var above = paint.AboveWalk{ .layers = &h.page.layers };

    // The groups that move, drawn apart (`paint.Layers.moving`); and in
    // the moving part, where the one laid from its kept layer ends.
    var moving = paint.MovingWalk{ .layers = &h.page.layers };
    var past: usize = 0;

    // The viewport's part from its first bound shift, where nothing is
    // open before it (`paint.Layers.from`).
    const start: usize = if (part == .viewport) h.page.layers.from else 0;
    const items = h.page.display.items();
    for (items[start..], start..) |*listed, index| {
        if (index < past) continue;
        const over = part != .all and above.holds(index);
        const moves = part != .all and moving.holds(index);
        if (part != .all) switch (listed.kind) {
            .scroll, .fixed, .sticky => {
                // One past the most kept is passed by, as `Shifts` passes
                // it by, and bound to nothing.
                const bound = paint.boundToViewport(listed);
                if (bound_top < paint.most_shifts) {
                    bound_stack[bound_top] = bound;
                    bound_top += 1;
                    if (bound) bound_depth += 1;
                } else bound_beyond += 1;
            },
            .unshift => {
                if (bound_beyond > 0) {
                    bound_beyond -= 1;
                } else if (bound_top > 0) {
                    bound_top -= 1;
                    if (bound_stack[bound_top]) bound_depth -= 1;
                }
            },
            else => {},
        };
        if (shifts.take(listed)) continue;
        switch (part) {
            .all => {},
            // What is bound, groups and clips in it with it, passed by;
            // and what is drawn over it - its clips and groups in it whole.
            .page => if (bound_depth > 0 or over or moves) continue,
            // What is not bound passed by, its clips kept - what is bound
            // is cut by them as it is when the page is drawn whole - and
            // the groups it is in that are none (`fx.drawnBare`): what is
            // bound is in no other (`paint.layersOf`).
            .viewport => if (moves) {
                continue;
            } else if (bound_depth == 0 and groups.hidden == 0 and !over) {
                // With those after it up to the next that draws nothing,
                // or is drawn over what is bound.
                if (paint.draws(listed.kind)) {
                    past = drawingRun(items, index, above.next());
                    continue;
                }
                if (listed.kind == .group and !bareGroup(h, listed)) {
                    groups.hidden += 1;
                    continue;
                }
            },
            // The groups that move alone, the clips they are in kept and
            // the groups they are in, which are none.
            .moving => if (!moves and groups.hidden == 0) {
                // With those after it up to the next that draws nothing,
                // or moves.
                if (paint.draws(listed.kind)) {
                    past = drawingRun(items, index, moving.next());
                    continue;
                }
                if (listed.kind == .group and !bareGroup(h, listed)) {
                    groups.hidden += 1;
                    continue;
                }
            },
        }
        // In a group of which nothing shows: passed by, but for the
        // groups in it.
        if (groups.hidden > 0) {
            if (listed.kind == .group) groups.hidden += 1;
            if (listed.kind == .ungroup) groups.hidden -= 1;
            // With those after it up to the next that draws nothing.
            if (paint.draws(listed.kind)) past = drawingRun(items, index, items.len);
            continue;
        }
        // Beyond what is drawn: passed by before it is copied - a long
        // page's list holds tens of thousands.
        if (beyondCull(listed, shifts.x, shifts.y, cull)) continue;
        var item = listed.*;
        item.x +|= shifts.x;
        item.y +|= shifts.y;
        // A column's baseline is a line across it (1.29).
        item.baseline +|= if (item.column != 0) shifts.x else shifts.y;
        item.tile.x +|= shifts.x;
        item.tile.y +|= shifts.y;
        // On a layer drawn at a scale, or a fraction along (1.62): what
        // draws drawn there, as large as the layer is.
        if (zoom) |z| if (paint.draws(item.kind)) {
            @call(.never_inline, drawZoomed, .{ h, gb, to, z, &item, listed, index, &current, &mark_lists, &mark_at, &strokes, &effects });
            continue;
        };
        var left = pixels(item.x);
        var top = pixels(item.y);
        // Saturating, as the engine's places are: an item far down a
        // page as long as one may be ends there.
        var right = pixels(item.x +| item.width);
        var bottom = pixels(item.y +| item.height);
        // A clip's edges where they land on a layer drawn at a scale.
        if (zoom) |z| if (item.kind == .clip) {
            const edges = [4]i32{ z.whole(0, left), z.whole(1, top), z.whole(0, right), z.whole(1, bottom) };
            left = edges[0];
            top = edges[1];
            right = edges[2];
            bottom = edges[3];
        };
        switch (item.kind) {
            .rect => {
                if (right <= cull.min_x or left >= cull.max_x or bottom <= cull.min_y or top >= cull.max_y) continue;
                // A colour that lets what is beneath show through is laid
                // over it; an opaque one written, as the engine writes it.
                const see_through = !graphics.penIsOpaque(item.colour);
                const pen_tags = [_]utility.TagItem{
                    .{ .tag = graphics.RPTAG_APen, .data = item.colour },
                    .{ .tag = graphics.RPTAG_DrMd, .data = if (see_through) graphics.DRMD_JAM1 | graphics.DRMD_BLEND else graphics.DRMD_JAM1 },
                    .{},
                };
                gb.SetRPAttrs(to, &pen_tags);
                const r = graphics.Rect{ .min_x = ox + left, .min_y = oy + top, .max_x = ox + right, .max_y = oy + bottom };
                const pieces = paint.piecesOf(&h.page.fx, listed);
                if (pieces.len == 0) {
                    if (r.max_x > r.min_x and r.max_y > r.min_y) gb.RectFill(to, &r);
                } else for (pieces) |piece| {
                    // A decoration's line in the pieces its text's ink
                    // leaves (1.73), each on its pixels as a rectangle
                    // of its own.
                    var q = r;
                    if (item.vertical) {
                        q.min_y = oy + pixels(item.y +| piece[0]);
                        q.max_y = oy + pixels(item.y +| piece[1]);
                    } else {
                        q.min_x = ox + pixels(item.x +| piece[0]);
                        q.max_x = ox + pixels(item.x +| piece[1]);
                    }
                    if (q.max_x > q.min_x and q.max_y > q.min_y) gb.RectFill(to, &q);
                }
                if (see_through) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });
            },
            .text => {
                // A MathML operator's glyphs by their numbers (1.53).
                if (item.glyphs.len > 0) {
                    if (right <= cull.min_x or left >= cull.max_x or bottom <= cull.min_y or top >= cull.max_y) continue;
                    if (effects == null) {
                        if (_page.vectorOf(h)) |vb| effects = .{ .gb = gb, .vb = vb };
                    }
                    const e = if (effects) |*it| it else continue;
                    @call(.never_inline, glyphItem, .{ h, to, e, &strokes, &item, ox, oy, &current, 1 });
                    continue;
                }
                // A glyph's ink may reach past the line's room by half
                // its height either way.
                const reach = @divTrunc(bottom - top, 2) + 1;
                if (right + reach <= cull.min_x or left - reach >= cull.max_x or bottom + reach <= cull.min_y or top - reach >= cull.max_y) continue;
                const f = item.font orelse continue;
                const face: *const _page.Face = @ptrCast(@alignCast(f));
                if (face.none or item.text.len == 0) continue;
                if (item.column != 0) {
                    @call(.never_inline, columnText, .{ h, gb, to, &item, index, ox, oy, &current, &mark_lists, &mark_at, &strokes, &effects, 1 });
                    continue;
                }
                // On a line, apart from this frame as a column's is.
                @call(.never_inline, lineText, .{ h, gb, to, &item, index, ox, oy, &current, &mark_lists, &mark_at, &strokes, &effects, 1 });
            },
            // Since 1.4: a text's glyphs outlined, on graphics.library
            // 0.64 - their places as `Text` lays them down, their
            // outlines the fonts' (diskfont.library's outline of each,
            // truetype.library's segments) - stroked by vector.library on
            // a layer of its own, laid over what is there.
            .stroke => {
                const reach = @divTrunc(bottom - top, 2) + 1 + pixels(item.stroke);
                if (right + reach <= cull.min_x or left - reach >= cull.max_x or bottom + reach <= cull.min_y or top - reach >= cull.max_y) continue;
                const f = item.font orelse continue;
                const face: *const _page.Face = @ptrCast(@alignCast(f));
                if (face.none or item.text.len == 0 or item.colour >> 24 == 0) continue;
                const gfx = gb.lib();
                if (gfx.version == graphics.GRAPHICS_VERSION and gfx.revision < _page.GRAPHICS_GLYPHS_REVISION) continue;
                if (effects == null) {
                    if (_page.vectorOf(h)) |vb| effects = .{ .gb = gb, .vb = vb };
                }
                const e = if (effects) |*it| it else continue;
                if (item.column != 0) {
                    @call(.never_inline, columnStroke, .{ h, gb, to, e, &strokes, &item, ox, oy, &current });
                    continue;
                }
                // On a line, apart from this frame as a column's is.
                @call(.never_inline, lineStroke, .{ h, gb, to, e, &strokes, &item, reach, ox, oy, &current });
            },
            .clip => {
                const room = if (depth < most_clips) groups.roomOf(h) else null;
                const clips = if (room) |it| &it.clips else {
                    beyond += 1;
                    continue;
                };
                clips[depth] = current;
                depth += 1;
                current = .{
                    .min_x = @max(current.min_x, ox + left),
                    .min_y = @max(current.min_y, oy + top),
                    .max_x = @min(current.max_x, ox + right),
                    .max_y = @min(current.max_y, oy + bottom),
                };
                // Nothing at all where the clips do not meet.
                if (current.max_x < current.min_x) current.max_x = current.min_x;
                if (current.max_y < current.min_y) current.max_y = current.min_y;
                gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&current) }, .{} });
            },
            .unclip => {
                if (beyond > 0) {
                    beyond -= 1;
                    continue;
                }
                if (depth == 0) continue;
                depth -= 1;
                current = groups.room.?.clips[depth];
                gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&current) }, .{} });
            },
            // Pictures, films, a background's copies, a scroll bar's
            // parts and effects: apart from this frame.
            .picture, .film, .tiles, .thumb, .effect => {
                if (right <= cull.min_x or left >= cull.max_x or bottom <= cull.min_y or top >= cull.max_y) continue;
                @call(.never_inline, drawBoxItem, .{ h, gb, to, &item, listed, left, top, right, bottom, ox, oy, current, &effects });
            },
            // A group: what follows drawn on a layer of its own - as much
            // of it as can show within the clip -, laid down at its end.
            // Apart from this frame, as its end is.
            .group => {
                var w = Where{ .to = to, .surface = surface, .ox = ox, .oy = oy, .current = current, .cull = cull, .zoom = zoom };
                @call(.never_inline, openGroup, .{ h, gb, part, index, &item, left, top, &effects, &groups, &past, &planes3d, &w, page_width, page_height });
                w.into(&to, &surface, &ox, &oy, &current, &cull, &zoom);
            },
            .ungroup => {
                var w = Where{ .to = to, .surface = surface, .ox = ox, .oy = oy, .current = current, .cull = cull, .zoom = zoom };
                @call(.never_inline, closeGroup, .{ h, gb, &effects, &groups, &planes3d, &w });
                w.into(&to, &surface, &ox, &oy, &current, &cull, &zoom);
            },
            // Taken by the shifts.
            .scroll, .fixed, .sticky, .unshift => {},
        }
    }
    return true;
}

/// Whether an item's `source` is a part of its picture, not all of it.
fn cutOff(source: [4]f32) bool {
    return source[0] != 0 or source[1] != 0 or source[2] != 1 or source[3] != 1;
}

fn intersect(a: graphics.Rect, b: graphics.Rect) graphics.Rect {
    return .{ .min_x = @max(a.min_x, b.min_x), .min_y = @max(a.min_y, b.min_y), .max_x = @min(a.max_x, b.max_x), .max_y = @min(a.max_y, b.max_y) };
}

/// The pixels `from` of `picture` laid over `tiling`, within `painted`:
/// nothing past `from` read at its edges (graphics' own rule).
fn partInto(gb: *GraphicsBase, to: *graphics.RastPort, picture: _page.Picture.View, from_px: [4]i32, tiling: *const graphics.Tiling, painted: graphics.Rect) void {
    if (painted.max_x <= painted.min_x or painted.max_y <= painted.min_y) return;
    if (tiling.width <= 0 or tiling.height <= 0) return;
    const from = graphics.Rect{ .min_x = from_px[0], .min_y = from_px[1], .max_x = from_px[2], .max_y = from_px[3] };
    gb.TilePixelArray(to, picture.pixels, picture.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &from, tiling, &painted);
}

/// A picture, a film, a background's copies, a scroll bar's parts or an
/// effect - `item`, the list's `listed` moved as it is drawn, its box from
/// the page's (`left`, `top`) to (`right`, `bottom`) - drawn into `to`,
/// the page's corner at (`ox`, `oy`) there, within `current`, as
/// `drawPart` draws it.
fn drawBoxItem(h: *_page.Held, gb: *GraphicsBase, to: *graphics.RastPort, item: *const paint.Item, listed: *const paint.Item, left: i32, top: i32, right: i32, bottom: i32, ox: i32, oy: i32, current: graphics.Rect, effects: *?Effects) void {
    switch (item.kind) {
        .picture => {
            const handle = item.picture orelse return;
            const held: *_page.Picture = @ptrCast(@alignCast(handle));
            // As it stands up, or turned back (`image-orientation`).
            const picture = held.viewAs(h, item.turn) orelse return;
            const smooth_tags = [_]utility.TagItem{
                .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(item.smooth) },
                .{},
            };
            gb.SetRPAttrs(to, &smooth_tags);
            const from = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = @intCast(picture.width), .max_y = @intCast(picture.height) };
            const into = graphics.Rect{ .min_x = ox + left, .min_y = oy + top, .max_x = ox + right, .max_y = oy + bottom };
            // Cut off: what shows of it alone (since 1.79).
            if (cutOff(item.source)) {
                const part = paint.partOf(item.tile, item.source, picture.width, picture.height, .{ item.x, item.y, item.width, item.height }) orelse return;
                const t = part.tile;
                const tiling = graphics.Tiling{ .x = ox *| unit +| t.x, .y = oy *| unit +| t.y, .width = t.width, .height = t.height };
                partInto(gb, to, picture, part.from, &tiling, intersect(current, into));
                return;
            }
            if (into.max_x > into.min_x and into.max_y > into.min_y) {
                gb.ScalePixelArray(to, picture.pixels, picture.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &from, &into);
            }
        },
        // A film's picture as it is up (since 1.58): the object draws
        // it, stretched over the box the page placed it in.
        .film => {
            const handle = item.picture orelse return;
            _media.draw(h, to, handle, ox + left, oy + top, right - left, bottom - top);
        },
        .tiles => {
            const handle = item.picture orelse return;
            const held: *_page.Picture = @ptrCast(@alignCast(handle));
            const picture = held.viewAs(h, item.turn) orelse return;
            // Its painting area, within what is drawn.
            const painted = graphics.Rect{
                .min_x = @max(current.min_x, ox + left),
                .min_y = @max(current.min_y, oy + top),
                .max_x = @min(current.max_x, ox + right),
                .max_y = @min(current.max_y, oy + bottom),
            };
            if (painted.max_x <= painted.min_x or painted.max_y <= painted.min_y) return;
            if (item.tile.width <= 0 or item.tile.height <= 0) return;
            // The part each copy is made of: all of it, a slice of a
            // border-image, or what shows of one copy (`paint.partOf`).
            // Every copy that reaches in, in one call: the tile is in
            // the page's 64ths, from its corner at (x, y).
            const part = paint.partOf(item.tile, item.source, picture.width, picture.height, .{ item.x, item.y, item.width, item.height }) orelse return;
            const t = part.tile;
            const tiling = graphics.Tiling{ .x = ox *| unit +| t.x, .y = oy *| unit +| t.y, .width = t.width, .height = t.height, .step_x = t.step_x, .step_y = t.step_y };
            gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(item.smooth) }, .{} });
            partInto(gb, to, picture, part.from, &tiling, painted);
        },
        // A scroll bar's arrows and thumb, where its box is scrolled
        // to and as its parts are pressed (since 1.49).
        .thumb => {
            const Bar = struct {
                gb: *GraphicsBase,
                to: *graphics.RastPort,
                fn fill(b: @This(), x0: i32, y0: i32, x1: i32, y1: i32, colour: u32) void {
                    if (x1 <= x0 or y1 <= y0) return;
                    const see_through = !graphics.penIsOpaque(colour);
                    b.gb.SetRPAttrs(b.to, &[_]utility.TagItem{
                        .{ .tag = graphics.RPTAG_APen, .data = colour },
                        .{ .tag = graphics.RPTAG_DrMd, .data = if (see_through) graphics.DRMD_JAM1 | graphics.DRMD_BLEND else graphics.DRMD_JAM1 },
                        .{},
                    });
                    b.gb.RectFill(b.to, &graphics.Rect{ .min_x = x0, .min_y = y0, .max_x = x1, .max_y = y1 });
                }
            };
            paint.drawBar(listed, ox + left, oy + top, Bar{ .gb = gb, .to = to }, Bar.fill);
            gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });
        },
        // Since 1.4: an effect drawn by vector.library on a layer of
        // its own, as large as it is within the clip, laid over what
        // is there.
        .effect => {
            const e = if (effects.*) |*it| it else return;
            const dest = graphics.Rect{
                .min_x = @max(current.min_x, ox + left),
                .min_y = @max(current.min_y, oy + top),
                .max_x = @min(current.max_x, ox + right),
                .max_y = @min(current.max_y, oy + bottom),
            };
            if (dest.max_x <= dest.min_x or dest.max_y <= dest.min_y) return;
            const path = e.pathOf() orelse return;
            // A blurred one drawn as far round the piece of it that
            // shows as its blur reaches, within its own reach: a tile
            // holding a piece of a shadow draws what the blur brings in
            // from beyond it (since 1.73).
            const effect = h.page.fx.effects.items()[item.effect];
            const g = fx.blurBeyond(effect);
            const drawn = graphics.Rect{
                .min_x = @max(ox + left, dest.min_x - g),
                .min_y = @max(oy + top, dest.min_y - g),
                .max_x = @min(ox + right, dest.max_x + g),
                .max_y = @min(oy + bottom, dest.max_y + g),
            };
            const width: u32 = @intCast(drawn.max_x - drawn.min_x);
            const height: u32 = @intCast(drawn.max_y - drawn.min_y);
            const layer = Layer.make(e, width, height) orelse return;
            defer layer.free(e);
            fx.draw(e.vb, layer.canvas, path, &h.page.fx, Images{ .h = h }, effect, @floatFromInt(drawn.min_x - (ox + left)), @floatFromInt(drawn.min_y - (oy + top)), width, height);
            e.gb.BlendPixelArray(to, layer.surface.pixels.?, layer.surface.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), @intCast(dest.min_x - drawn.min_x), @intCast(dest.min_y - drawn.min_y), &dest);
        },
        else => {},
    }
}

/// What `drawPart` draws on as it walks a page's list: the RastPort,
/// its pixels where they are the library's own (a group's layer), where
/// the page's corner is on it, its clip, the part of the page that may
/// show, and how the page's pixels land on it where it is drawn at a
/// scale (since 1.62). Handed to the calls that open and close groups,
/// apart from its frame.
const Where = struct {
    to: *graphics.RastPort,
    surface: ?*rtg.Surface,
    ox: i32,
    oy: i32,
    current: graphics.Rect,
    cull: graphics.Rect,
    zoom: ?fx.Zoom,

    fn into(w: *const Where, to: **graphics.RastPort, surface: *?*rtg.Surface, ox: *i32, oy: *i32, current: *graphics.Rect, cull: *graphics.Rect, zoom: *?fx.Zoom) void {
        to.* = w.to;
        surface.* = w.surface;
        ox.* = w.ox;
        oy.* = w.oy;
        current.* = w.current;
        cull.* = w.cull;
        zoom.* = w.zoom;
    }
};

/// The groups `drawPart` has open, each drawn on a layer of its own - in
/// room made as the first group or clip is opened (`Room`, since 1.62: a
/// program's stack is not large) -; those past the most, too large, or
/// without the libraries drawn as if they were none (`beyond`); those
/// of which nothing shows passed by (`hidden`).
const Groups = struct {
    room: ?*Room = null,
    count: usize = 0,
    beyond: usize = 0,
    hidden: usize = 0,

    /// The room, made the first time; null where there is no memory for
    /// it.
    fn roomOf(groups: *Groups, h: *_page.Held) ?*Room {
        if (groups.room) |room| return room;
        groups.room = _base.memoryOf(h.hb).create(Room);
        return groups.room;
    }
};

/// What `drawPart` keeps of the groups and the clips it has open.
const Room = struct {
    open: [most_groups]Open,
    clips: [most_clips]graphics.Rect,
};

/// The group at `index` of the list - `item`, moved as it is drawn, its
/// corner at the page's (`left`, `top`) - opened as `drawPart` draws
/// it: what follows drawn on a layer of its own, `w` that layer, as much
/// of it as can show within the clip; laid down at once from the layer
/// kept of it, or drawn as if it were none.
fn openGroup(h: *_page.Held, gb: *GraphicsBase, part: Part, index: usize, item: *const paint.Item, left: i32, top: i32, effects: *?Effects, groups: *Groups, past: *usize, planes3d: *Depth, w: *Where, page_width: i32, page_height: i32) void {
    const e = if (effects.*) |*it| it else {
        groups.beyond += 1;
        return;
    };
    if (groups.count == most_groups) {
        groups.beyond += 1;
        return;
    }
    // The room for the groups open, made as the first is.
    const open = if (groups.roomOf(h)) |room| &room.open else {
        groups.beyond += 1;
        return;
    };
    var g = h.page.fx.effects.items()[item.effect].group;
    // Of a 3D rendering context: drawn unturned, whole, on a
    // layer of its own, laid down with the context's planes
    // in order at its end. A plane whose context is drawn as
    // none - too large - is a group of its own, seen flat.
    var depth_of: ?fx.Space = h.page.fx.spaceOf(g);
    if (depth_of) |sp| if (!sp.root and !planes3d.any()) {
        g = fx.ownPlane(g, sp);
        depth_of = null;
    };
    // One that moves, in the moving part: laid from the layer
    // kept of it, as it is now; where none is, what it holds
    // drawn on one, whole and unturned, kept at its end. One
    // a box that scrolls has taken where the page reaches
    // round it otherwise (`reachOf`), drawn again.
    var keep = false;
    if (part == .moving and h.page.layers.movesAt(index)) {
        if (@call(.never_inline, layKept, .{ e, h, index, item.effect, &g, left, top, w })) {
            past.* = movingEnd(h, index);
            return;
        }
        keep = true;
    }
    // One with nothing of its own to do, where nothing on the
    // page blends: what it holds drawn as it comes (row 12:
    // GitHub's page in one, drawn twice over).
    if (fx.drawnBare(g, h.page.fx.backdrops)) {
        open[groups.count] = .{ .rp = w.to, .surface = w.surface, .x = w.ox, .y = w.oy, .current = w.current, .cull = w.cull, .layer = undefined, .layer_rp = undefined, .left = left, .top = top, .source = undefined, .effect = item.effect, .bare = true, .zoom = w.zoom };
        groups.count += 1;
        return;
    }
    // One a 2D translate by whole pixels alone moves, drawn at the
    // page's scale: what it holds drawn straight on what it is in, that
    // much along, as Chrome draws it (1.72) - no layer rounding its
    // overlapping glyphs twice.
    if (w.zoom == null and !keep and depth_of == null) if (fx.drawnStraight(g, h.page.fx.backdrops)) |t| {
        open[groups.count] = .{ .rp = w.to, .surface = w.surface, .x = w.ox, .y = w.oy, .current = w.current, .cull = w.cull, .layer = undefined, .layer_rp = undefined, .left = left, .top = top, .source = undefined, .effect = item.effect, .bare = true, .moved = true, .zoom = w.zoom };
        groups.count += 1;
        w.ox +|= t[0];
        w.oy +|= t[1];
        w.cull = .{ .min_x = w.cull.min_x -| t[0], .min_y = w.cull.min_y -| t[1], .max_x = w.cull.max_x -| t[0], .max_y = w.cull.max_y -| t[1] };
        return;
    };
    // Where its corner lands on what it is drawn in - which
    // may be drawn at a scale (1.62) -, and it as laid there.
    const place = fx.seatOf(w.zoom, w.ox, w.oy, left, top);
    const laid = fx.laidOf(g, place.pre);
    const within_clip = fx.Span{ w.current.min_x - place.corner[0], w.current.min_y - place.corner[1], w.current.max_x - place.corner[0], w.current.max_y - place.corner[1] };
    // One kept: all it holds, unturned, wherever it moves.
    const source = (if (keep or depth_of != null) keptSource(h, g, left, top) else fx.groupSource(laid, within_clip, reachOf(left, top, page_width, page_height), fx.filterReach(&h.page.fx, g))) orelse {
        groups.hidden += 1;
        return;
    };
    // Its layer: drawn at its scale where that is not too
    // large (1.62), else at the page's.
    var plan = fx.planOf(laid, g.raster, source, g.fixed);
    if (plan.r != 1 and plan.pixels() > most_layer) plan = fx.planOf(laid, 1, source, g.fixed);
    const width: u32 = @intCast(plan.span[2] - plan.span[0]);
    const height: u32 = @intCast(plan.span[3] - plan.span[1]);
    // One too large for a layer is drawn as if it were none.
    if (@as(u64, width) * height > most_layer) {
        groups.beyond += 1;
        return;
    }
    const layer = Layer.make(e, width, height) orelse {
        groups.beyond += 1;
        return;
    };
    const layer_rp = gb.CreateRastPortTagList(&[_]utility.TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(layer.surface) },
        .{ .tag = graphics.RPTAG_FractionalText, .data = 1 },
        .{ .tag = graphics.RPTAG_InkOverflow, .data = @intFromBool(_runs.inkOverflows(gb)) },
        .{},
    }) orelse {
        layer.free(e);
        groups.beyond += 1;
        return;
    };
    // What is under it, filtered, the first it shows.
    if (w.surface) |under| @call(.never_inline, backdropUnder, .{ e, h, g, layer, under, w.current, w.ox, w.oy, left, top, source, open[0..groups.count] });
    open[groups.count] = .{ .rp = w.to, .surface = w.surface, .x = w.ox, .y = w.oy, .current = w.current, .cull = w.cull, .layer = layer, .layer_rp = layer_rp, .left = place.corner[0] - w.ox, .top = place.corner[1] - w.oy, .source = source, .effect = item.effect, .kept = if (keep) @intCast(index) else null, .zoom = w.zoom, .pre = place.pre, .raster = plan.r, .at = if (plan.zoomed()) plan.at() else null };
    groups.count += 1;
    if (depth_of) |sp| planes3d.open(groups.count - 1, sp, left, top);
    w.to = layer_rp;
    w.surface = layer.surface;
    w.current = .{ .min_x = 0, .min_y = 0, .max_x = @intCast(width), .max_y = @intCast(height) };
    if (plan.zoomed()) {
        // Drawn at a scale, or a fraction of a pixel along:
        // what it holds drawn there, as Chrome draws it.
        w.zoom = .{ .r = plan.r, .a = .{ left, top }, .b = .{ plan.phase[0] - @as(f32, @floatFromInt(plan.span[0])), plan.phase[1] - @as(f32, @floatFromInt(plan.span[1])) } };
        w.ox = 0;
        w.oy = 0;
        w.cull = rectOf(plan.cullOf(left, top));
    } else {
        w.zoom = null;
        w.ox = -(left + source[0]);
        w.oy = -(top + source[1]);
        w.cull = .{ .min_x = left + source[0], .min_y = top + source[1], .max_x = left + source[2], .max_y = top + source[3] };
    }
    gb.SetRPAttrs(w.to, &[_]utility.TagItem{
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&w.current) },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
        .{},
    });
}

/// The group that moves at `index` of the list - its effect `effect`, `g`,
/// its corner at the page's (`left`, `top`) - laid from the layer kept of
/// it onto `w`, where one is and holds what it holds now; false where
/// none does.
fn layKept(e: *Effects, h: *_page.Held, index: usize, effect: u32, g: *const fx.Group, left: i32, top: i32, w: *const Where) bool {
    const k = keptAt(h, index) orelse return false;
    if (!sameSpan(keptSource(h, g.*, left, top), k.source)) return false;
    const kept = Open{ .rp = w.to, .surface = w.surface, .x = w.ox, .y = w.oy, .current = w.current, .cull = w.cull, .layer = .{ .surface = k.surface.?, .canvas = k.canvas.? }, .layer_rp = undefined, .left = left, .top = top, .source = k.source, .effect = effect };
    if (e.pathOf()) |path| layGroup(e, h, kept, g.*, path, w.to, w.surface, w.ox, w.oy, w.current, &.{});
    return true;
}

/// The group open last closed as `drawPart` draws it: its layer filtered
/// and laid down on what it is in - `w` that again -, or kept for its 3D
/// rendering context's end.
fn closeGroup(h: *_page.Held, gb: *GraphicsBase, effects: *?Effects, groups: *Groups, planes3d: *Depth, w: *Where) void {
    if (groups.beyond > 0) {
        groups.beyond -= 1;
        return;
    }
    if (groups.count == 0) return;
    groups.count -= 1;
    const o = groups.room.?.open[groups.count];
    // Drawn straight, moved along (`fx.drawnStraight`): where the page
    // is drawn put back.
    if (o.moved) {
        w.ox = o.x;
        w.oy = o.y;
        w.cull = o.cull;
    }
    if (o.bare) return;
    var group = h.page.fx.effects.items()[o.effect].group;
    // A box of a 3D rendering context drawn with the others
    // at its end; else - none open, or none kept for it - one
    // of its own, seen flat.
    const in_depth = planes3d.isOpen(groups.count);
    if (!in_depth) if (h.page.fx.spaceOf(group)) |sp| {
        group = fx.ownPlane(group, sp);
    };
    const e = &effects.*.?;
    gb.FreeRastPort(o.layer_rp);
    w.to = o.rp;
    w.surface = o.surface;
    w.ox = o.x;
    w.oy = o.y;
    w.current = o.current;
    w.cull = o.cull;
    w.zoom = o.zoom;
    // As it is laid on what it is in, its layer drawn at its
    // scale (1.62).
    group = fx.laidOf(group, o.pre);
    group.raster = o.raster;
    const path = e.pathOf() orelse {
        o.layer.free(e);
        return;
    };
    const pens: [*]const graphics.Pen = @ptrCast(@alignCast(o.layer.surface.pixels.?));
    // Its filter first, run over its layer - where it shows,
    // and over one kept whole, as it is kept.
    const within_clip = fx.Span{ w.current.min_x - (w.ox + o.left), w.current.min_y - (w.oy + o.top), w.current.max_x - (w.ox + o.left), w.current.max_y - (w.oy + o.top) };
    if (o.kept != null or in_depth or fx.groupDestination(group, o.source, within_clip) != null)
        fx.filterGroup(e.vb, o.layer.canvas, path, &h.page.fx, group, pens, o.layer.surface.width, o.layer.surface.height, o.layer.surface.pitch, o.pensAt()[0], o.pensAt()[1]);
    // A plane of a 3D rendering context: kept for its end; the
    // context's end: its planes laid down in order.
    if (in_depth) {
        const inked = fx.inkedSpan(pens, o.layer.surface.width, o.layer.surface.height, o.layer.surface.pitch / 4);
        if (planes3d.close(o.layer, o.source, o.effect, inked)) |first| @call(.never_inline, layDepth, .{ planes3d, first, e, h, o, path, w.to, w.ox, w.oy, w.current });
        return;
    }
    layGroup(e, h, o, group, path, w.to, w.surface, w.ox, w.oy, w.current, groups.room.?.open[0..groups.count]);
    if (o.kept) |at| @call(.never_inline, keepLayer, .{ h, e, at, o.layer, o.source }) else o.layer.free(e);
}

/// What drawing the page takes made ready as it is painted (since 1.23),
/// on the task that paints it: vector.library opened where the page
/// draws effects, stroked text or text in colour, and the outlines of
/// the fonts the glyphs of those texts are of (`_page.Outlines`), each
/// as `Text` would draw them - in the font a glyph falls back to where
/// it does. A drawing then opens nothing - no library, no outline, no
/// part of a page's own font -, reads no file, and waits for nothing but
/// a glyph another task renders: several tasks may draw the page at
/// once, and a task that is no Process may draw it.
pub fn ready(h: *_page.Held) void {
    const gb = h.gb;
    var needs = h.page.fx.effects.len > 0;
    const gfx = gb.lib();
    const told = !(gfx.version == graphics.GRAPHICS_VERSION and gfx.revision < _page.GRAPHICS_GLYPHS_REVISION);
    var room = Strokes{ .h = h, .memory = _base.memoryOf(h.hb) };
    defer room.deinit();
    var prepare = Prepare{ .h = h, .room = &room, .told = told };
    for (h.page.display.items()) |*item| {
        const stroked = item.kind == .stroke;
        if (!stroked and item.kind != .text) continue;
        const f = item.font orelse continue;
        const face: *const _page.Face = @ptrCast(@alignCast(f));
        if (prepare.text(item, face)) needs = true;
    }
    // The scale each group's layer is drawn at, and the faces its text is
    // drawn in there (1.62).
    _zoom.begin(h);
    paint.rasterScales(h.page.display.items(), &h.page.fx, _zoom.Faces(*Prepare){ .h = h, .prepare = &prepare });
    _zoom.end(h);
    if (needs) _ = _page.vectorOf(h);
}

/// What `ready` makes ready for a text item drawn in a face: the
/// outlines its glyphs are drawn from where it is stroked, drawn by
/// number or in colour.
const Prepare = struct {
    h: *_page.Held,
    room: *Strokes,
    told: bool,
    /// Whether the face of the item before paints in colour.
    last: ?*const _page.Face = null,
    colours: bool = false,

    /// `item` drawn in `face`: whether it needs vector.library.
    fn text(p: *Prepare, item: *const paint.Item, face: *const _page.Face) bool {
        const h = p.h;
        const gb = h.gb;
        const stroked = item.kind == .stroke;
        // A MathML operator's glyphs by their numbers: its face's
        // outline (1.53).
        if (item.glyphs.len > 0 and !face.none) {
            if (h.tb != null) h.outlines.open(h, face.font, face.font);
            return true;
        }
        if (face.none or item.text.len == 0) return false;
        if (stroked) {
            if (item.colour >> 24 == 0 or !p.told) return false;
        } else {
            if (face != p.last) {
                p.last = face;
                p.colours = paintsColour(face);
            }
            if (!p.colours) return false;
        }
        if (h.tb == null or !p.told) return true;
        // On the page's own RastPort, as the drawing sets its own.
        gb.SetRPAttrs(h.rp, &[_]utility.TagItem{
            .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, item.spacing.letter)) },
            .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, item.spacing.word)) },
            .{ .tag = graphics.RPTAG_TextDirection, .data = if (item.rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
            .{},
        });
        // Its glyphs as they are drawn (1.57): shaped with the text
        // beside it, with the joiners on another side.
        const around = aroundOf(h, face, item);
        const shaped_around = around.before_len != 0 or around.after_len != 0;
        if (shaped_around) gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) }, .{} });
        defer if (shaped_around) gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = 0 }, .{} });
        var join_owned = false;
        const shown = joinedOf(h, item, around.before_len == 0, around.after_len == 0, &join_owned);
        defer if (join_owned) _base.memoryOf(h.hb).free(u8, @constCast(shown));
        var runs = _runs.runs(h, face, shown);
        while (runs.next()) |run| {
            if (!stroked and !run.colour) continue;
            gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(run.font) }, .{ .tag = graphics.RPTAG_TextStyle, .data = run.soft }, .{} });
            const glyphs = p.room.glyphsOf(gb, h.rp, run.text) orelse continue;
            for (glyphs) |g| h.outlines.open(h, g.font, run.font);
        }
        return true;
    }

    /// `item` drawn on a layer at a scale, in `face` - its own at that
    /// size (`_zoom.Faces`).
    pub fn ready(p: *Prepare, item: *const paint.Item, face: *const _page.Face) void {
        // The parts of a page's own font its text is drawn in, opened.
        if (item.text.len > 0 and (face.web != null or face.caps != null)) {
            var runs = _runs.runs(p.h, face, item.text);
            while (runs.next()) |_| {}
        }
        _ = p.text(item, face);
    }
};

/// A `text` item of glyphs by their numbers (`paint.Item.glyphs`, since
/// 1.53): a MathML operator stretched, or a radical's sign. Their
/// outlines - its face's font's, opened as it was painted (`ready`) -
/// filled by vector.library on a layer of their own, laid over what is
/// there, in the item's colour; each glyph's origin on the whole pixel
/// its place rounds to, as `Text` draws a glyph.
fn glyphItem(h: *_page.Held, to: *graphics.RastPort, e: *Effects, strokes: *Strokes, item: *const paint.Item, ox: i32, oy: i32, current: *const graphics.Rect, zoom: f32) void {
    if (item.colour >> 24 == 0) return;
    const f = item.font orelse return;
    const face: *const _page.Face = @ptrCast(@alignCast(f));
    if (face.none) return;
    const tb = h.tb orelse return;
    const o = strokes.outlineOf(face.font) orelse return;
    const outline = o.held.?.outline;
    // A pixel more about the ink's box, for the coverage of its edges.
    const dest = graphics.Rect{
        .min_x = @max(current.min_x, ox + pixels(item.x) - 1),
        .min_y = @max(current.min_y, oy + pixels(item.y) - 1),
        .max_x = @min(current.max_x, ox + pixels(item.x + item.width) + 2),
        .max_y = @min(current.max_y, oy + pixels(item.y + item.height) + 2),
    };
    if (dest.max_x <= dest.min_x or dest.max_y <= dest.min_y) return;
    const path = e.pathOf() orelse return;
    e.vb.ClearPath(path);
    var any = false;
    for (item.glyphs) |g| {
        const segments = strokes.segmentsOf(tb, outline, g.id) orelse continue;
        // On a layer drawn at a scale, its place from the origin as far
        // there (1.62).
        const at = if (zoom == 1) [2]i32{ g.x, g.y } else [2]i32{ scaledLength(g.x, zoom), scaledLength(g.y, zoom) };
        const gx: f32 = @floatFromInt(ox + pixels(item.x + item.glyph_origin[0] + at[0]) - dest.min_x);
        const gy: f32 = @floatFromInt(oy + pixels(item.y + item.glyph_origin[1] + at[1]) - dest.min_y);
        for (segments.points[0..segments.point_count]) |*q| q.* = .{ .x = gx + q.x * o.scale, .y = gy - q.y * o.scale };
        _ = e.vb.AddSegments(path, segments.verbs, segments.verb_count, segments.points, segments.point_count);
        any = true;
    }
    if (!any) return;
    const width: u32 = @intCast(dest.max_x - dest.min_x);
    const height: u32 = @intCast(dest.max_y - dest.min_y);
    const layer = Layer.make(e, width, height) orelse return;
    defer layer.free(e);
    const ink = vector.Paint{ .kind = vector.PAINT_SOLID, .colour = fx.colourOf(item.colour) };
    _ = e.vb.FillPath(layer.canvas, path, null, &ink, vector.RULE_NONZERO);
    layer.lay(e, to, &dest);
}

/// A length in 64ths `zoom` times as long, in 64ths.
fn scaledLength(v: i32, zoom: f32) i32 {
    const big: f64 = @floatFromInt(std.math.maxInt(i32));
    return @intFromFloat(std.math.clamp(@round(@as(f64, @floatFromInt(v)) * zoom), -big, big));
}

/// A mark's run of a text item drawn on a layer at `zoom` (1.62): its
/// ends from the item's start as far there.
fn scaledMark(m: engine.page.Mark, zoom: f32) engine.page.Mark {
    if (zoom == 1) return m;
    var out = m;
    out.x0 = scaledLength(m.x0, zoom);
    out.x1 = scaledLength(m.x1, zoom);
    return out;
}

/// An item that draws, on a layer drawn at a scale or a fraction of a
/// pixel along (`z`, since 1.62), as Chrome draws it through a transform:
/// a box's edges on the page's whole pixels made that much larger -
/// edges that then fall within a pixel cover it by as much of it as they
/// hold -, a picture in the box they make, rounded; a text from its point
/// as far along there, in its face at that size (`_zoom.faceAt`), its
/// glyphs each on the whole pixel its place there rounds to; what an
/// effect draws drawn that much larger by vector.library. `item` is the
/// list's `listed`, moved as it is drawn. Apart from `drawPart`, whose
/// frame does not hold this one's.
fn drawZoomed(h: *_page.Held, gb: *GraphicsBase, to: *graphics.RastPort, z: fx.Zoom, item: *const paint.Item, listed: *const paint.Item, index: usize, current: *const graphics.Rect, mark_lists: *const [2][]const engine.page.Mark, mark_at: *[2]usize, strokes: *Strokes, effects: *?Effects) void {
    // The box's edges on the page, and where they land on the layer.
    const left = pixels(item.x);
    const top = pixels(item.y);
    const right = pixels(item.x +| item.width);
    const bottom = pixels(item.y +| item.height);
    const edges = [4]f32{ z.at(0, @floatFromInt(left)), z.at(1, @floatFromInt(top)), z.at(0, @floatFromInt(right)), z.at(1, @floatFromInt(bottom)) };
    const whole = [4]i32{ roundOf(edges[0]), roundOf(edges[1]), roundOf(edges[2]), roundOf(edges[3]) };
    switch (item.kind) {
        .rect => {
            const pieces = paint.piecesOf(&h.page.fx, listed);
            if (pieces.len == 0) return coverRect(gb, to, current.*, edges, item.colour);
            // A decoration's line in its pieces (1.73), each a rectangle
            // of its own.
            for (pieces) |piece| {
                var at = edges;
                if (item.vertical) {
                    at[1] = z.at(1, @floatFromInt(pixels(item.y +| piece[0])));
                    at[3] = z.at(1, @floatFromInt(pixels(item.y +| piece[1])));
                } else {
                    at[0] = z.at(0, @floatFromInt(pixels(item.x +| piece[0])));
                    at[2] = z.at(0, @floatFromInt(pixels(item.x +| piece[1])));
                }
                coverRect(gb, to, current.*, at, item.colour);
            }
        },
        .text, .stroke => {
            const f = item.font orelse return;
            const base: *const _page.Face = @ptrCast(@alignCast(f));
            if (base.none or (item.text.len == 0 and item.glyphs.len == 0)) return;
            var zi = paint.zoomedItem(z, item);
            zi.font = @ptrCast(@constCast(_zoom.faceAt(h, base, z.r)));
            if (item.kind == .text) {
                if (item.glyphs.len > 0) {
                    if (effects.* == null) {
                        if (_page.vectorOf(h)) |vb| effects.* = .{ .gb = gb, .vb = vb };
                    }
                    const e = if (effects.*) |*it| it else return;
                    glyphItem(h, to, e, strokes, &zi, 0, 0, current, z.r);
                    return;
                }
                if (item.column != 0) return columnText(h, gb, to, &zi, index, 0, 0, current, mark_lists, mark_at, strokes, effects, z.r);
                return lineText(h, gb, to, &zi, index, 0, 0, current, mark_lists, mark_at, strokes, effects, z.r);
            }
            if (item.colour >> 24 == 0) return;
            const gfx = gb.lib();
            if (gfx.version == graphics.GRAPHICS_VERSION and gfx.revision < _page.GRAPHICS_GLYPHS_REVISION) return;
            if (effects.* == null) {
                if (_page.vectorOf(h)) |vb| effects.* = .{ .gb = gb, .vb = vb };
            }
            const e = if (effects.*) |*it| it else return;
            if (item.column != 0) return columnStroke(h, gb, to, e, strokes, &zi, 0, 0, current);
            const reach = @divTrunc(pixels(zi.y +| zi.height) - pixels(zi.y), 2) + 1 + pixels(zi.stroke);
            lineStroke(h, gb, to, e, strokes, &zi, reach, 0, 0, current);
        },
        .picture => {
            const handle = item.picture orelse return;
            const held: *_page.Picture = @ptrCast(@alignCast(handle));
            const picture = held.viewAs(h, item.turn) orelse return;
            gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(item.smooth) }, .{} });
            const from = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = @intCast(picture.width), .max_y = @intCast(picture.height) };
            const into = graphics.Rect{ .min_x = whole[0], .min_y = whole[1], .max_x = whole[2], .max_y = whole[3] };
            if (cutOff(item.source)) {
                const zi = paint.zoomedItem(z, item);
                const part = paint.partOf(zi.tile, item.source, picture.width, picture.height, .{ zi.x, zi.y, zi.width, zi.height }) orelse return;
                const t = part.tile;
                const tiling = graphics.Tiling{ .x = t.x, .y = t.y, .width = t.width, .height = t.height };
                partInto(gb, to, picture, part.from, &tiling, intersect(current.*, into));
                return;
            }
            if (into.max_x > into.min_x and into.max_y > into.min_y) {
                gb.ScalePixelArray(to, picture.pixels, picture.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &from, &into);
            }
        },
        .film => {
            const handle = item.picture orelse return;
            if (whole[2] <= whole[0] or whole[3] <= whole[1]) return;
            _media.draw(h, to, handle, whole[0], whole[1], whole[2] - whole[0], whole[3] - whole[1]);
        },
        .tiles => {
            const handle = item.picture orelse return;
            const held: *_page.Picture = @ptrCast(@alignCast(handle));
            const picture = held.viewAs(h, item.turn) orelse return;
            const painted = graphics.Rect{
                .min_x = @max(current.min_x, whole[0]),
                .min_y = @max(current.min_y, whole[1]),
                .max_x = @min(current.max_x, whole[2]),
                .max_y = @min(current.max_y, whole[3]),
            };
            if (painted.max_x <= painted.min_x or painted.max_y <= painted.min_y) return;
            const zi = paint.zoomedItem(z, item);
            if (zi.tile.width <= 0 or zi.tile.height <= 0) return;
            const part = paint.partOf(zi.tile, item.source, picture.width, picture.height, .{ zi.x, zi.y, zi.width, zi.height }) orelse return;
            const t = part.tile;
            const tiling = graphics.Tiling{ .x = t.x, .y = t.y, .width = t.width, .height = t.height, .step_x = t.step_x, .step_y = t.step_y };
            gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(item.smooth) }, .{} });
            partInto(gb, to, picture, part.from, &tiling, painted);
        },
        // A scroll bar's parts, each a box on the page's pixels from the
        // bar's corner.
        .thumb => {
            const Bar = struct {
                gb: *GraphicsBase,
                to: *graphics.RastPort,
                z: fx.Zoom,
                left: i32,
                top: i32,
                current: graphics.Rect,
                fn fill(b: @This(), x0: i32, y0: i32, x1: i32, y1: i32, colour: u32) void {
                    if (x1 <= x0 or y1 <= y0) return;
                    const at = [4]f32{ b.z.at(0, @floatFromInt(b.left + x0)), b.z.at(1, @floatFromInt(b.top + y0)), b.z.at(0, @floatFromInt(b.left + x1)), b.z.at(1, @floatFromInt(b.top + y1)) };
                    coverRect(b.gb, b.to, b.current, at, colour);
                }
            };
            paint.drawBar(listed, 0, 0, Bar{ .gb = gb, .to = to, .z = z, .left = left, .top = top, .current = current.* }, Bar.fill);
        },
        // An effect drawn by vector.library that much larger, on a layer
        // as large as it is within the clip - a pixel more round it for
        // the edges that fall within one.
        .effect => {
            const e = if (effects.*) |*it| it else return;
            const dest = graphics.Rect{
                .min_x = @max(current.min_x, floorOf(edges[0])),
                .min_y = @max(current.min_y, floorOf(edges[1])),
                .max_x = @min(current.max_x, ceilOf(edges[2])),
                .max_y = @min(current.max_y, ceilOf(edges[3])),
            };
            if (dest.max_x <= dest.min_x or dest.max_y <= dest.min_y) return;
            const path = e.pathOf() orelse return;
            const width: u32 = @intCast(dest.max_x - dest.min_x);
            const height: u32 = @intCast(dest.max_y - dest.min_y);
            const layer = Layer.make(e, width, height) orelse return;
            defer layer.free(e);
            var zoomed = fx.Zoomed(*VectorBase){ .vb = e.vb, .r = z.r };
            const across: u32 = @intFromFloat(@min(@ceil(@as(f32, @floatFromInt(width)) / z.r) + 2, 1 << 24));
            const down: u32 = @intFromFloat(@min(@ceil(@as(f32, @floatFromInt(height)) / z.r) + 2, 1 << 24));
            fx.draw(&zoomed, layer.canvas, path, &h.page.fx, Images{ .h = h }, h.page.fx.effects.items()[item.effect], (@as(f32, @floatFromInt(dest.min_x)) - edges[0]) / z.r, (@as(f32, @floatFromInt(dest.min_y)) - edges[1]) / z.r, across, down);
            layer.lay(e, to, &dest);
        },
        else => {},
    }
}

fn rectOf(s: fx.Span) graphics.Rect {
    return .{ .min_x = s[0], .min_y = s[1], .max_x = s[2], .max_y = s[3] };
}

fn roundOf(v: f32) i32 {
    return @intFromFloat(std.math.clamp(@round(v), -(1 << 24), 1 << 24));
}

fn floorOf(v: f32) i32 {
    return @intFromFloat(std.math.clamp(@floor(v), -(1 << 24), 1 << 24));
}

fn ceilOf(v: f32) i32 {
    return @intFromFloat(std.math.clamp(@ceil(v), -(1 << 24), 1 << 24));
}

/// A box from (`at[0]`, `at[1]`) to (`at[2]`, `at[3]`) - in pixels and
/// their fractions - filled with `colour` within `clip`: the pixels it
/// holds whole in it, those its edges cross in it as much as they hold
/// of each, as Skia fills a rectangle with smooth edges (since 1.62). In
/// at most nine fills, of whole pixels where its edges fall on them.
fn coverRect(gb: *GraphicsBase, to: *graphics.RastPort, clip: graphics.Rect, at: [4]f32, colour: u32) void {
    if (colour >> 24 == 0) return;
    const x0 = @max(at[0], @as(f32, @floatFromInt(clip.min_x)));
    const y0 = @max(at[1], @as(f32, @floatFromInt(clip.min_y)));
    const x1 = @min(at[2], @as(f32, @floatFromInt(clip.max_x)));
    const y1 = @min(at[3], @as(f32, @floatFromInt(clip.max_y)));
    if (!(x1 > x0) or !(y1 > y0)) return;
    var across: [3]fx.Strip = undefined;
    var down: [3]fx.Strip = undefined;
    const na = fx.strips(x0, x1, &across);
    const nd = fx.strips(y0, y1, &down);
    const alpha: f32 = @floatFromInt(colour >> 24);
    var mode: u32 = 0xFFFF_FFFF;
    defer if (mode != graphics.DRMD_JAM1) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });
    for (down[0..nd]) |d| for (across[0..na]) |a| {
        const cover = alpha * a.cover * d.cover;
        const value: u32 = @intFromFloat(@min(@round(cover), 255));
        if (value == 0) continue;
        const pen = (colour & 0x00FF_FFFF) | value << 24;
        const want: u32 = if (value == 255) graphics.DRMD_JAM1 else graphics.DRMD_JAM1 | graphics.DRMD_BLEND;
        if (want != mode) {
            mode = want;
            gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_APen, .data = pen }, .{ .tag = graphics.RPTAG_DrMd, .data = mode }, .{} });
        } else gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_APen, .data = pen }, .{} });
        gb.RectFill(to, &graphics.Rect{ .min_x = a.from, .min_y = d.from, .max_x = a.to, .max_y = d.to });
    };
}

/// Whether a face draws a run in a font of glyphs in colour: its own, a
/// part's of a page's own font, or its small capitals'.
fn paintsColour(face: *const _page.Face) bool {
    if (face.colour) return true;
    if (face.caps) |c| return paintsColour(c.base) or paintsColour(c.small);
    if (face.web) |c| {
        for (c.parts[0..c.count]) |part| {
            if (part.colour) return true;
        }
        return paintsColour(c.rest);
    }
    return false;
}

/// The 3D rendering contexts a drawing has open, their planes on
/// layers of DrawPage's (`fx.Depth`).
const Depth = fx.Depth(Layer);

/// What is under group `g` - its corner at (`left`, `top`) of the page,
/// drawn from (`ox`, `oy`) within `current`, `source` of it on `layer` -
/// filtered by its `backdrop-filter` onto the layer, the first it shows:
/// as `drawPart` opens the group, apart from its frame (1.61). Past the
/// groups it is in that only cut what they hold to a rounded box (`fx.
/// passesBackdrop`, since 1.74) - `opens` those open -, as Chrome reads it.
fn backdropUnder(e: *Effects, h: *_page.Held, g: fx.Group, layer: Layer, under: *rtg.Surface, current: graphics.Rect, ox: i32, oy: i32, left: i32, top: i32, source: fx.Span, opens: []const Open) void {
    // Under a plane with depth by vector.library 1.7, else under its 2D
    // part.
    const g_seen = asDrawn(e, g);
    const span = fx.backdropSpan(g_seen) orelse return;
    // Read within its border box past the clips it is in - what is
    // under them drawn on the same pixels -, as Chrome reads it
    // (backdrop-filter-edge-behavior, since 1.74): cut by the pixels
    // drawn on alone.
    _ = current;
    const b = graphics.Rect{
        .min_x = @max(0, ox + left + span[0]),
        .min_y = @max(0, oy + top + span[1]),
        .max_x = @min(@as(i32, @intCast(under.width)), ox + left + span[2]),
        .max_y = @min(@as(i32, @intCast(under.height)), oy + top + span[3]),
    };
    if (b.max_x <= b.min_x or b.max_y <= b.min_y) return;
    const path = e.pathOf() orelse return;
    // Round it as far as the filter reads, mirrored.
    const spread = fx.backdropReach(&h.page.fx, g);
    const across = b.max_x - b.min_x;
    const down = b.max_y - b.min_y;
    const copy = Layer.make(e, @intCast(across + 2 * spread), @intCast(down + 2 * spread)) orelse return;
    defer copy.free(e);
    if (!passedUnder(e, h, copy, path, opens, .{ b.min_x - spread, b.min_y - spread }))
        copyPixels(copy.surface, @intCast(spread), @intCast(spread), under, b);
    const pens: [*]graphics.Pen = @ptrCast(@alignCast(copy.surface.pixels.?));
    fx.mirrorEdges(pens, copy.surface.width, copy.surface.height, copy.surface.pitch, .{ spread, spread, spread + across, spread + down });
    fx.drawBackdrop(e.vb, copy.canvas, layer.canvas, path, &h.page.fx, g_seen, pens, copy.surface.width, copy.surface.height, copy.surface.pitch, @floatFromInt(b.min_x - spread - (ox + left)), @floatFromInt(b.min_y - spread - (oy + top)), @floatFromInt(source[0]), @floatFromInt(source[1]));
}

/// A group that blends (`mix-blend-mode`) blended again past the groups
/// open round it that only cut what they hold to a rounded box (`fx.
/// passesBackdrop`), as Chrome blends it - such a group is a clip there,
/// no layer, so what is under it shows through to what blends (since
/// 1.76): what the outermost is laid on with each one's layer over it,
/// the group blended onto that, to be put on the layer it is in at each
/// pixel that is opaque (`layOpaque`) - at `r` of it, `dest` of the
/// group -; null where no group open passes it.
fn blendPassed(e: *Effects, h: *_page.Held, o: Open, group: fx.Group, path: *vector.Path, r: graphics.Rect, dest: fx.Span, opens: []const Open) ?Layer {
    const width: u32 = @intCast(r.max_x - r.min_x);
    const height: u32 = @intCast(r.max_y - r.min_y);
    // No layer made where no group open passes it: most blended groups.
    const low = lowestPassed(h, opens);
    if (low == opens.len or opens[low].surface == null) return null;
    const copy = Layer.make(e, width, height) orelse return null;
    if (!passedUnder(e, h, copy, path, opens, .{ r.min_x, r.min_y })) {
        copy.free(e);
        return null;
    }
    const pens: [*]const graphics.Pen = @ptrCast(@alignCast(o.layer.surface.pixels.?));
    const pen_at = o.pensAt();
    fx.drawGroup(e.vb, copy.canvas, path, &h.page.fx, Images{ .h = h }, pens, o.layer.surface.width, o.layer.surface.height, o.layer.surface.pitch, pen_at[0], pen_at[1], asDrawn(e, group), @floatFromInt(dest[0]), @floatFromInt(dest[1]));
    return copy;
}

/// `copy`, made by `blendPassed`, put on `under` at `r` where it is
/// opaque.
fn layOpaque(copy: Layer, under: *rtg.Surface, r: graphics.Rect) void {
    const width: u32 = @intCast(r.max_x - r.min_x);
    const height: u32 = @intCast(r.max_y - r.min_y);
    var y: u32 = 0;
    while (y < height) : (y += 1) {
        const from = copy.surface.pixels.? + @as(usize, y) * copy.surface.pitch;
        const to = under.pixels.? + @as(usize, @intCast(r.min_y + @as(i32, @intCast(y)))) * under.pitch + @as(usize, @intCast(r.min_x)) * 4;
        var x: usize = 0;
        while (x < width) : (x += 1) {
            if (from[x * 4 + 3] == 255) @memcpy(to[x * 4 ..][0..4], from[x * 4 ..][0..4]);
        }
    }
}

/// The first of `opens` from which on each passes a backdrop through
/// (`passedUnder`); `opens.len` where the innermost does not.
fn lowestPassed(h: *_page.Held, opens: []const Open) usize {
    const effects = h.page.fx.effects.items();
    var low = opens.len;
    while (low > 0) : (low -= 1) {
        const o = &opens[low - 1];
        const og = effects[o.effect].group;
        if (o.bare) {
            if (og.backdrop_root) break;
            continue;
        }
        if (o.zoom != null or o.pre != null or o.at != null or o.raster != 1 or o.kept != null or !fx.passesBackdrop(og)) break;
    }
    return low;
}

/// What is under a backdrop past the groups open (`opens`) that pass it
/// (`fx.passesBackdrop`) laid onto `copy`, whose pen (0, 0) is at
/// `corner` of the layer drawn on now: what the outermost is laid on,
/// each one's layer over it. False, nothing laid, where none passes it.
fn passedUnder(e: *Effects, h: *_page.Held, copy: Layer, path: *vector.Path, opens: []const Open, corner: [2]i32) bool {
    const low = lowestPassed(h, opens);
    if (low == opens.len) return false;
    const base = opens[low].surface orelse return false;
    // Where a pixel of the layer drawn on now is on each one down to
    // what the outermost is laid on.
    var off = [2]i32{ 0, 0 };
    for (opens[low..]) |*o| {
        if (o.bare) continue;
        off[0] += o.left + o.source[0] + o.x;
        off[1] += o.top + o.source[1] + o.y;
    }
    fx.layUnder(e.vb, copy.canvas, path, @ptrCast(@alignCast(base.pixels orelse return false)), base.width, base.height, base.pitch, @floatFromInt(-off[0] - corner[0]), @floatFromInt(-off[1] - corner[1]));
    for (opens[low..]) |*o| {
        if (o.bare) continue;
        off[0] -= o.left + o.source[0] + o.x;
        off[1] -= o.top + o.source[1] + o.y;
        const s = o.layer.surface;
        fx.layUnder(e.vb, copy.canvas, path, @ptrCast(@alignCast(s.pixels orelse continue)), s.width, s.height, s.pitch, @floatFromInt(-off[0] - corner[0]), @floatFromInt(-off[1] - corner[1]));
    }
    return true;
}

/// The planes of the context whose first is `first` - closed with `root`
/// - laid down in order onto `to`, where its box is; their layers given
/// back.
fn layDepth(d: *Depth, first: usize, e: *Effects, h: *_page.Held, root: Open, path: *vector.Path, to: *graphics.RastPort, ox: i32, oy: i32, current: graphics.Rect) void {
    defer {
        for (d.planesFrom(first)) |pl| if (pl.layer) |l| l.free(e);
        d.drop(first);
    }
    if (!d.arrange(first)) return;
    const projective = canSee(e);
    const within = fx.Span{ current.min_x - (ox + root.left), current.min_y - (oy + root.top), current.max_x - (ox + root.left), current.max_y - (oy + root.top) };
    for (0..d.pieceCount()) |n| {
        const piece = d.pieceAt(first, n, within) orelse continue;
        const pl = piece.plane;
        const layer = pl.layer.?;
        const dest = piece.dest;
        const over = Layer.make(e, @intCast(dest[2] - dest[0]), @intCast(dest[3] - dest[1])) orelse continue;
        defer over.free(e);
        const g = h.page.fx.effects.items()[pl.effect].group;
        const pens: [*]const graphics.Pen = @ptrCast(@alignCast(layer.surface.pixels.?));
        const at = pl.drawn(pens, layer.surface.pitch / 4);
        fx.drawPiece(e.vb, over.canvas, path, at.pens, at.width, at.height, layer.surface.pitch, at.x, at.y, g.opacity, pl.m.flat(), piece.points, piece.split, projective, @floatFromInt(dest[0]), @floatFromInt(dest[1]));
        const r = graphics.Rect{ .min_x = ox + root.left + dest[0], .min_y = oy + root.top + dest[1], .max_x = ox + root.left + dest[2], .max_y = oy + root.top + dest[3] };
        over.lay(e, to, &r);
    }
}

/// Whether vector.library paints an image seen with depth (1.7).
fn canSee(e: *const Effects) bool {
    const lib = e.vb.lib();
    return !(lib.version == vector.VECTOR_VERSION and lib.revision < _page.VECTOR_PROJECTIVE_REVISION);
}

/// How deep the clips of a page's boxes are kept in each other.
/// Whether a drawing item, moved by (`sx`, `sy`), lies beyond `cull`, as
/// the loop finds it for each kind: false for those it does not cull
/// there.
fn beyondCull(item: *const paint.Item, sx: i32, sy: i32, cull: graphics.Rect) bool {
    const x = item.x +| sx;
    const y = item.y +| sy;
    const left = pixels(x);
    const top = pixels(y);
    const right = pixels(x +| item.width);
    const bottom = pixels(y +| item.height);
    const reach: i32 = switch (item.kind) {
        .rect, .picture, .film, .tiles, .effect => 0,
        .text => @divTrunc(bottom - top, 2) + 1,
        .stroke => @divTrunc(bottom - top, 2) + 1 + pixels(item.stroke),
        else => return false,
    };
    return right + reach <= cull.min_x or left - reach >= cull.max_x or bottom + reach <= cull.min_y or top - reach >= cull.max_y;
}

/// Where the run of drawing items from `from` ends: at the first after
/// it that draws nothing - a clip, a shift, a group's start or end -, or
/// at `stop`. They are passed by alike, none changing what the walk
/// keeps.
fn drawingRun(items: []const paint.Item, from: usize, stop: usize) usize {
    const end = @min(stop, items.len);
    var at = from + 1;
    while (at < end and paint.draws(items[at].kind)) at += 1;
    return at;
}

/// Whether a `group` item's group is drawn as if it were none
/// (`fx.drawnBare`): it does nothing to what it holds, and holds nothing
/// that blends or filters what is under it where the page does.
fn bareGroup(h: *const _page.Held, item: *const paint.Item) bool {
    return switch (h.page.fx.effects.items()[item.effect]) {
        .group => |g| fx.drawnBare(g, h.page.fx.backdrops),
        else => false,
    };
}

const most_clips = 64;

/// The most marks a run of text is drawn with; more are left out.
const most_spans = 16;

/// A text item's bytes as they are drawn: with the zero width joiners
/// its letters join the block's text beside it with
/// (`paint.Item.join_before`, `join_after`, `box.joinedText`; since
/// 1.57) on the sides `before` and `after` that are not shaped with
/// that text (`aroundOf`), in the page's memory - `owned` set -; its own
/// bytes where it joins nothing, or there is not the memory.
fn joinedOf(h: *_page.Held, item: *const paint.Item, before: bool, after: bool, owned: *bool) []const u8 {
    owned.* = false;
    const join_before = item.join_before and before;
    const join_after = item.join_after and after;
    if (!join_before and !join_after) return item.text;
    return engine.page_box.joinedText(_base.memoryOf(h.hb), item.text, join_before, join_after, &.{}, owned) orelse item.text;
}

/// The text of a text item's block before it and after it that it is
/// shaped with (`paint.Item.around_before`, `around_after`;
/// graphics.library 0.68's `RPTAG_TextContext`; since 1.57): the
/// letters of its word in the texts of its run beside it, as the
/// layout measured it - none where its face is not shaped so
/// (`_runs.aroundRun`: in a page's own font, since 1.67, where one part
/// draws it and them - fullwidth punctuation, since 1.68 any text), or
/// its bytes are not the block's.
fn aroundOf(h: *_page.Held, face: *const _page.Face, item: *const paint.Item) graphics.TextContext {
    if (item.around_before == 0 and item.around_after == 0) return .{};
    const ls = item.lines orelse return .{};
    const base = @intFromPtr(ls.text.ptr);
    const at = @intFromPtr(item.text.ptr);
    if (at < base or at + item.text.len > base + ls.text.len) return .{};
    const start = at - base;
    const end = start + item.text.len;
    var context = graphics.TextContext{};
    if (item.around_before <= start) {
        context.before = ls.text.ptr + start - item.around_before;
        context.before_len = item.around_before;
    }
    if (end + item.around_after <= ls.text.len) {
        context.after = ls.text.ptr + end;
        context.after_len = item.around_after;
    }
    const before = if (context.before_len != 0) context.before.?[0..context.before_len] else "";
    const after = if (context.after_len != 0) context.after.?[0..context.after_len] else "";
    if (_runs.aroundRun(h, face, before, item.text, after, true) == null) return .{};
    return context;
}

/// A run of text drawn at (`x`, `baseline`) within `clip` only, in the
/// pen set; the clip `current` again after.
fn clippedText(gb: anytype, to: anytype, clip: graphics.Rect, current: *const graphics.Rect, x: i32, baseline: i32, text: []const u8, in_face: InFace) void {
    if (clip.max_x <= clip.min_x or clip.max_y <= clip.min_y) return;
    gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} });
    var within = in_face;
    within.bounds = clip;
    within.text(gb, to, x, baseline, text);
    gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(current) }, .{} });
}

/// A text item on a line, `index` in the list, its font's and not
/// empty, as `drawPart` draws it: from its point - a run read from
/// right to left from its right end (graphics.library 0.61) -, in 64ths
/// of a pixel, each glyph on the pixel its place on the page rounds to
/// (1.50); shaped with the text of its run beside it, and with the zero
/// width joiners its letters join the text beside it with on another
/// side (1.57). The runs of it marked - a fragment's text found
/// (`TargetText`), and over it what is marked (`MarkPage`) - are drawn
/// in their marks' ink alone over their ground, the rest in its own
/// colour between them, as far up and down as its glyphs reach. Apart
/// from `drawPart`, whose frame does not hold this one's (1.61).
fn lineText(h: *_page.Held, gb: *GraphicsBase, to: *graphics.RastPort, item: *const paint.Item, index: usize, ox: i32, oy: i32, current: *const graphics.Rect, mark_lists: *const [2][]const engine.page.Mark, mark_at: *[2]usize, strokes: *Strokes, effects: *?Effects, zoom: f32) void {
    const face: *const _page.Face = @ptrCast(@alignCast(item.font.?));
    const top = pixels(item.y);
    const bottom = pixels(item.y +| item.height);
    const text_tags = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = item.colour },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(face.font) },
        .{ .tag = graphics.RPTAG_TextStyle, .data = face.soft },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, item.spacing.letter)) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, item.spacing.word)) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = if (item.rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
        .{},
    };
    gb.SetRPAttrs(to, &text_tags);
    const point = ox * unit + (if (item.rtl) item.x +| item.width else item.x);
    const baseline = oy + pixels(item.baseline);
    var spans: [most_spans]engine.page.Mark = undefined;
    var count: usize = 0;
    for (mark_lists, mark_at) |marks, *at| {
        while (at.* < marks.len and marks[at.*].index < index) at.* += 1;
        while (at.* < marks.len and marks[at.*].index == index) : (at.* += 1) {
            if (count == spans.len) continue;
            spans[count] = scaledMark(marks[at.*], zoom);
            count += 1;
        }
    }
    const in_face = InFace{
        .h = h,
        .face = face,
        .rtl = item.rtl,
        .spacing = item.spacing,
        .colour = item.colour,
        .strokes = strokes,
        .effects = effects,
        .bounds = current.*,
    };
    const around = aroundOf(h, face, item);
    const shaped_around = around.before_len != 0 or around.after_len != 0;
    if (shaped_around) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) }, .{} });
    defer if (shaped_around) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = 0 }, .{} });
    var join_owned = false;
    const shown = joinedOf(h, item, around.before_len == 0, around.after_len == 0, &join_owned);
    defer if (join_owned) _base.memoryOf(h.hb).free(u8, @constCast(shown));
    if (count == 0) {
        in_face.text(gb, to, point, baseline, shown);
        return;
    }
    var order: [most_spans]u8 = undefined;
    for (0..count) |i| order[i] = @intCast(i);
    std.sort.insertion(u8, order[0..count], spans[0..count], struct {
        fn less(all: []const engine.page.Mark, a: u8, b: u8) bool {
            return all[a].x0 < all[b].x0;
        }
    }.less);
    var from = current.min_x;
    for (order[0..count]) |i| {
        const x0 = ox + pixels(item.x + spans[i].x0);
        clippedText(gb, to, .{ .min_x = from, .min_y = current.min_y, .max_x = @min(current.max_x, x0), .max_y = current.max_y }, current, point, baseline, shown, in_face);
        from = @max(from, ox + pixels(item.x + spans[i].x1));
    }
    clippedText(gb, to, .{ .min_x = from, .min_y = current.min_y, .max_x = current.max_x, .max_y = current.max_y }, current, point, baseline, shown, in_face);
    // Each mark: its ground, and the text again in its ink.
    for (spans[0..count]) |m| {
        const x0 = @max(current.min_x, ox + pixels(item.x + m.x0));
        const x1 = @min(current.max_x, ox + pixels(item.x + m.x1));
        if (x1 <= x0) continue;
        const ground = graphics.Rect{ .min_x = x0, .min_y = @max(current.min_y, oy + top), .max_x = x1, .max_y = @min(current.max_y, oy + bottom) };
        if (m.ground >> 24 != 0 and ground.max_y > ground.min_y) {
            const see_through = !graphics.penIsOpaque(m.ground);
            gb.SetRPAttrs(to, &[_]utility.TagItem{
                .{ .tag = graphics.RPTAG_APen, .data = m.ground },
                .{ .tag = graphics.RPTAG_DrMd, .data = if (see_through) graphics.DRMD_JAM1 | graphics.DRMD_BLEND else graphics.DRMD_JAM1 },
                .{},
            });
            gb.RectFill(to, &ground);
            if (see_through) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });
        }
        gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_APen, .data = m.ink }, .{} });
        var inked = in_face;
        inked.colour = m.ink;
        clippedText(gb, to, .{ .min_x = x0, .min_y = current.min_y, .max_x = x1, .max_y = current.max_y }, current, point, baseline, shown, inked);
    }
}

/// A stroked text item on a line (since 1.4), its font's, not empty and
/// of a colour, as `drawPart` draws it - its ink reaching `reach` pixels
/// past its room -: its glyphs' places as `Text` lays them down - laid
/// out as its fill is (1.57), each run from where the ones before it came
/// to, in 64ths (1.50) -, their outlines the fonts' (diskfont.library's
/// outline of each, truetype.library's segments), stroked by
/// vector.library on a layer of its own, laid over what is there. Apart
/// from `drawPart`, whose frame does not hold this one's (1.61).
fn lineStroke(h: *_page.Held, gb: *GraphicsBase, to: *graphics.RastPort, e: *Effects, strokes: *Strokes, item: *const paint.Item, reach: i32, ox: i32, oy: i32, current: *const graphics.Rect) void {
    const face: *const _page.Face = @ptrCast(@alignCast(item.font.?));
    const left = pixels(item.x);
    const top = pixels(item.y);
    const right = pixels(item.x +| item.width);
    const bottom = pixels(item.y +| item.height);
    const dest = graphics.Rect{
        .min_x = @max(current.min_x, ox + left - reach),
        .min_y = @max(current.min_y, oy + top - reach),
        .max_x = @min(current.max_x, ox + right + reach),
        .max_y = @min(current.max_y, oy + bottom + reach),
    };
    if (dest.max_x <= dest.min_x or dest.max_y <= dest.min_y) return;
    gb.SetRPAttrs(to, &[_]utility.TagItem{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(face.font) },
        .{ .tag = graphics.RPTAG_TextStyle, .data = face.soft },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, item.spacing.letter)) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, item.spacing.word)) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = if (item.rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
        .{},
    });
    const path = e.pathOf() orelse return;
    e.vb.ClearPath(path);
    const around = aroundOf(h, face, item);
    const shaped_around = around.before_len != 0 or around.after_len != 0;
    if (shaped_around) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) }, .{} });
    defer if (shaped_around) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = 0 }, .{} });
    var join_owned = false;
    const shown = joinedOf(h, item, around.before_len == 0, around.after_len == 0, &join_owned);
    defer if (join_owned) _base.memoryOf(h.hb).free(u8, @constCast(shown));
    // The glyphs' origins on the layer: from the point `Text` draws
    // from, on the baseline; in a page's own font each run's from where
    // the one before it ended.
    const point = ox * unit + (if (item.rtl) item.x +| item.width else item.x);
    const base_y: f32 = @floatFromInt(oy + pixels(item.baseline) - dest.min_y);
    var any = false;
    // Its glyphs told from the cursor past which the point stands by its
    // fraction.
    var moved: i32 = 0;
    var runs = _runs.drawn(h, face, shown);
    while (runs.next()) |run| {
        gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(run.font) }, .{ .tag = graphics.RPTAG_TextStyle, .data = run.soft }, .{} });
        const from = if (item.rtl) point - moved else point + moved;
        moved += _page.lengthOf(gb, to, run.text);
        _page.placeFraction(gb, to, from);
        const glyphs = strokes.glyphsOf(gb, to, run.text) orelse continue;
        const run_x: f32 = @floatFromInt(_page.cursorOf(gb, from) - dest.min_x);
        for (glyphs) |g| {
            const o = strokes.outlineOf(g.font) orelse continue;
            const outline = o.held.?.outline;
            const number = if (g.flags & graphics.GLYPHREQ_NUMBER != 0) g.which else h.tb.?.GlyphIndex(outline, g.which);
            const segments = strokes.segmentsOf(h.tb.?, outline, number) orelse continue;
            const gx = run_x + @as(f32, @floatFromInt(g.x));
            const gy = base_y - @as(f32, @floatFromInt(g.y));
            for (segments.points[0..segments.point_count]) |*q| q.* = .{ .x = gx + q.x * o.scale, .y = gy - q.y * o.scale };
            _ = e.vb.AddSegments(path, segments.verbs, segments.verb_count, segments.points, segments.point_count);
            any = true;
        }
    }
    if (!any) return;
    const width: u32 = @intCast(dest.max_x - dest.min_x);
    const height: u32 = @intCast(dest.max_y - dest.min_y);
    const layer = Layer.make(e, width, height) orelse return;
    defer layer.free(e);
    const ink = vector.Paint{ .kind = vector.PAINT_SOLID, .colour = fx.colourOf(item.colour) };
    const how = vector.Stroke{ .width = @as(f32, @floatFromInt(item.stroke)) / unit, .join = vector.JOIN_MITER, .miter_limit = 4 };
    _ = e.vb.StrokePath(layer.canvas, path, null, &ink, &how);
    layer.lay(e, to, &dest);
}

/// A text item set down a column (`paint.Item.column`, since 1.29), as
/// graphics.library 0.65 draws one (`RPTAG_TextOrientation`): from its
/// point (`paint.columnPoint`) down the column, or up it; split run by
/// run as a line's text is, each drawn on from where the one before it
/// ended. The runs of it marked are drawn in their marks' ink alone over
/// their ground, the rest in its own colour between them, as far across
/// as its glyphs reach. A font's glyphs in colour are painted as across,
/// upright or turned as graphics.library sets them down the column
/// (`InFace.paintedColumn`, since 1.38). Shaped with the text of its run
/// beside it as across (`aroundOf`, since 1.69): `RPTAG_TextContext` with
/// `RPTAG_TextOrientation`, as the layout measured it - and with the zero
/// width joiners its letters join the text beside it with on another
/// side (`joinedOf`). The RastPort's text is set along lines again after.
fn columnText(h: *_page.Held, gb: *GraphicsBase, to: *graphics.RastPort, item: *const paint.Item, index: usize, ox: i32, oy: i32, current: *const graphics.Rect, mark_lists: *const [2][]const engine.page.Mark, mark_at: *[2]usize, strokes: *Strokes, effects: *?Effects, zoom: f32) void {
    const face: *const _page.Face = @ptrCast(@alignCast(item.font.?));
    gb.SetRPAttrs(to, &[_]utility.TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = item.colour },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(face.font) },
        .{ .tag = graphics.RPTAG_TextStyle, .data = face.soft },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, item.spacing.letter)) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, item.spacing.word)) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = if (item.rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = item.column },
        .{},
    });
    defer gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_HORIZONTAL }, .{} });
    const around = aroundOf(h, face, item);
    const shaped_around = around.before_len != 0 or around.after_len != 0;
    if (shaped_around) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) }, .{} });
    defer if (shaped_around) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = 0 }, .{} });
    var join_owned = false;
    const shown = joinedOf(h, item, around.before_len == 0, around.after_len == 0, &join_owned);
    defer if (join_owned) _base.memoryOf(h.hb).free(u8, @constCast(shown));
    const point = paint.columnPoint(item);
    const px = ox + pixels(point[0]);
    // Down the column in 64ths of a pixel (1.50).
    const py = oy * unit + point[1];
    var spans: [most_spans]engine.page.Mark = undefined;
    var count: usize = 0;
    for (mark_lists, mark_at) |marks, *at| {
        while (at.* < marks.len and marks[at.*].index < index) at.* += 1;
        while (at.* < marks.len and marks[at.*].index == index) : (at.* += 1) {
            if (count == spans.len) continue;
            spans[count] = scaledMark(marks[at.*], zoom);
            count += 1;
        }
    }
    const in_face = InFace{
        .h = h,
        .face = face,
        .rtl = item.rtl,
        .spacing = item.spacing,
        .colour = item.colour,
        .strokes = strokes,
        .effects = effects,
        .bounds = current.*,
    };
    const up = (item.column == graphics.TEXTORIENT_SIDEWAYS_LEFT) != item.rtl;
    if (count == 0) return in_face.columnText(gb, to, px, py, up, shown);
    var order: [most_spans]u8 = undefined;
    for (0..count) |i| order[i] = @intCast(i);
    std.sort.insertion(u8, order[0..count], spans[0..count], struct {
        fn less(all: []const engine.page.Mark, a: u8, b: u8) bool {
            return all[a].x0 < all[b].x0;
        }
    }.less);
    var from = current.min_y;
    for (order[0..count]) |i| {
        const y0 = oy + pixels(item.y + spans[i].x0);
        clippedColumn(gb, to, .{ .min_x = current.min_x, .min_y = from, .max_x = current.max_x, .max_y = @min(current.max_y, y0) }, current, px, py, up, shown, in_face);
        from = @max(from, oy + pixels(item.y + spans[i].x1));
    }
    clippedColumn(gb, to, .{ .min_x = current.min_x, .min_y = from, .max_x = current.max_x, .max_y = current.max_y }, current, px, py, up, shown, in_face);
    for (spans[0..count]) |m| {
        const y0 = @max(current.min_y, oy + pixels(item.y + m.x0));
        const y1 = @min(current.max_y, oy + pixels(item.y + m.x1));
        if (y1 <= y0) continue;
        const ground = graphics.Rect{ .min_x = @max(current.min_x, ox + pixels(item.x)), .min_y = y0, .max_x = @min(current.max_x, ox + pixels(item.x + item.width)), .max_y = y1 };
        if (m.ground >> 24 != 0 and ground.max_x > ground.min_x) {
            const see_through = !graphics.penIsOpaque(m.ground);
            gb.SetRPAttrs(to, &[_]utility.TagItem{
                .{ .tag = graphics.RPTAG_APen, .data = m.ground },
                .{ .tag = graphics.RPTAG_DrMd, .data = if (see_through) graphics.DRMD_JAM1 | graphics.DRMD_BLEND else graphics.DRMD_JAM1 },
                .{},
            });
            gb.RectFill(to, &ground);
            if (see_through) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });
        }
        gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_APen, .data = m.ink }, .{} });
        var inked = in_face;
        inked.colour = m.ink;
        clippedColumn(gb, to, .{ .min_x = current.min_x, .min_y = y0, .max_x = current.max_x, .max_y = y1 }, current, px, py, up, shown, inked);
    }
}

/// A run of text set down a column drawn from (`x`, `y`, in 64ths)
/// within `clip` only (`clippedText`).
fn clippedColumn(gb: *GraphicsBase, to: *graphics.RastPort, clip: graphics.Rect, current: *const graphics.Rect, x: i32, y: i32, up: bool, text: []const u8, in_face: InFace) void {
    if (clip.max_x <= clip.min_x or clip.max_y <= clip.min_y) return;
    gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} });
    var within = in_face;
    within.bounds = clip;
    within.columnText(gb, to, x, y, up, text);
    gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(current) }, .{} });
}

/// A text item set down a column stroked (`.stroke`, since 1.29), as
/// across: its glyphs' places as `Text` lays them down the column, each
/// outline standing upright or turned a quarter as `TextGlyphs` says
/// (`GLYPHREQ_TURNED_RIGHT`, `GLYPHREQ_TURNED_LEFT`), stroked on a layer
/// laid over what is there.
fn columnStroke(h: *_page.Held, gb: *GraphicsBase, to: *graphics.RastPort, e: *Effects, strokes: *Strokes, item: *const paint.Item, ox: i32, oy: i32, current: *const graphics.Rect) void {
    const face: *const _page.Face = @ptrCast(@alignCast(item.font.?));
    const left = pixels(item.x);
    const top = pixels(item.y);
    const right = pixels(item.x + item.width);
    const bottom = pixels(item.y + item.height);
    const reach = @divTrunc(right - left, 2) + 1 + pixels(item.stroke);
    const dest = graphics.Rect{
        .min_x = @max(current.min_x, ox + left - reach),
        .min_y = @max(current.min_y, oy + top - reach),
        .max_x = @min(current.max_x, ox + right + reach),
        .max_y = @min(current.max_y, oy + bottom + reach),
    };
    if (dest.max_x <= dest.min_x or dest.max_y <= dest.min_y) return;
    gb.SetRPAttrs(to, &[_]utility.TagItem{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(face.font) },
        .{ .tag = graphics.RPTAG_TextStyle, .data = face.soft },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, item.spacing.letter)) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, item.spacing.word)) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = if (item.rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = item.column },
        .{},
    });
    defer gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_HORIZONTAL }, .{} });
    // Shaped as its fill is, and joined so (since 1.69).
    const around = aroundOf(h, face, item);
    const shaped_around = around.before_len != 0 or around.after_len != 0;
    if (shaped_around) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) }, .{} });
    defer if (shaped_around) gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = 0 }, .{} });
    var join_owned = false;
    const shown = joinedOf(h, item, around.before_len == 0, around.after_len == 0, &join_owned);
    defer if (join_owned) _base.memoryOf(h.hb).free(u8, @constCast(shown));
    const path = e.pathOf() orelse return;
    e.vb.ClearPath(path);
    const point = paint.columnPoint(item);
    const point_x: f32 = @floatFromInt(ox + pixels(point[0]) - dest.min_x);
    const point_y = oy * unit + point[1];
    const up = (item.column == graphics.TEXTORIENT_SIDEWAYS_LEFT) != item.rtl;
    var any = false;
    var moved: i32 = 0;
    var runs = _runs.drawn(h, face, shown);
    while (runs.next()) |run| {
        gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(run.font) }, .{ .tag = graphics.RPTAG_TextStyle, .data = run.soft }, .{} });
        const from = if (up) point_y - moved else point_y + moved;
        moved += _page.lengthOf(gb, to, run.text);
        _page.placeFraction(gb, to, from);
        const glyphs = strokes.glyphsOf(gb, to, run.text) orelse continue;
        const run_y: f32 = @floatFromInt(_page.cursorOf(gb, from) - dest.min_y);
        for (glyphs) |g| {
            const o = strokes.outlineOf(g.font) orelse continue;
            const outline = o.held.?.outline;
            const number = if (g.flags & graphics.GLYPHREQ_NUMBER != 0) g.which else h.tb.?.GlyphIndex(outline, g.which);
            const segments = strokes.segmentsOf(h.tb.?, outline, number) orelse continue;
            // Its origin: across from the point, and down from it.
            const gx = point_x + @as(f32, @floatFromInt(g.y));
            const gy = run_y + @as(f32, @floatFromInt(g.x));
            for (segments.points[0..segments.point_count]) |*q| {
                const ax = q.x * o.scale;
                const ay = q.y * o.scale;
                q.* = if (g.flags & graphics.GLYPHREQ_TURNED_RIGHT != 0)
                    .{ .x = gx + ay, .y = gy + ax }
                else if (g.flags & graphics.GLYPHREQ_TURNED_LEFT != 0)
                    .{ .x = gx - ay, .y = gy - ax }
                else
                    .{ .x = gx + ax, .y = gy - ay };
            }
            _ = e.vb.AddSegments(path, segments.verbs, segments.verb_count, segments.points, segments.point_count);
            any = true;
        }
    }
    if (!any) return;
    const width: u32 = @intCast(dest.max_x - dest.min_x);
    const height: u32 = @intCast(dest.max_y - dest.min_y);
    const layer = Layer.make(e, width, height) orelse return;
    defer layer.free(e);
    const ink = vector.Paint{ .kind = vector.PAINT_SOLID, .colour = fx.colourOf(item.colour) };
    const how = vector.Stroke{ .width = @as(f32, @floatFromInt(item.stroke)) / unit, .join = vector.JOIN_MITER, .miter_limit = 4 };
    _ = e.vb.StrokePath(layer.canvas, path, null, &ink, &how);
    layer.lay(e, to, &dest);
}

/// A text item's face and how it is read, to draw its text in: its
/// colour, and what a font's glyphs in colour are painted with, within
/// `bounds`.
const InFace = struct {
    h: *_page.Held,
    face: *const _page.Face,
    rtl: bool,
    spacing: engine.page_seam.Spacing,
    colour: u32,
    strokes: *Strokes,
    effects: *?Effects,
    bounds: graphics.Rect,

    /// `text` drawn from `x` - in 64ths of a pixel (1.50) - on the
    /// baseline - from its right end where it is read from right to
    /// left -, in the face's font; split (1.7) run by run, each in its
    /// font, the next drawn on from where the one before it ended; a
    /// font of glyphs in colour painted.
    fn text(f: InFace, gb: anytype, to: anytype, x: i32, baseline: i32, bytes: []const u8) void {
        if (!_runs.split(f.face) and !f.face.colour) {
            _page.moveAlong(gb, to, x, baseline);
            gb.Text(to, bytes.ptr, @intCast(bytes.len));
            return;
        }
        // Each run from where the ones before it came to, in 64ths
        // (1.50), not each run's whole pixels added up.
        var moved: i32 = 0;
        var it = _runs.drawn(f.h, f.face, bytes);
        while (it.next()) |run| {
            gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(run.font) }, .{ .tag = graphics.RPTAG_TextStyle, .data = run.soft }, .{} });
            // Measured on the RastPort drawn on, which has the run's
            // font, style, spacing and direction - not on the page's
            // (1.23): several tasks may draw at once.
            const from = if (f.rtl) x - moved else x + moved;
            moved += _page.lengthOf(gb, to, run.text);
            const till = if (f.rtl) x - moved else x + moved;
            const width = if (f.rtl) pixels(from) - pixels(till) else pixels(till) - pixels(from);
            // Its glyphs told from the cursor, past which the point
            // stands by its fraction.
            _page.placeFraction(gb, to, from);
            if (!run.colour or !f.painted(gb, to, run, _page.cursorOf(gb, from), baseline, width)) {
                _page.moveAlong(gb, to, from, baseline);
                gb.Text(to, run.text.ptr, @intCast(run.text.len));
            }
        }
    }

    /// `text` set down a column from (`x`, `y`) - its point, `y` in
    /// 64ths of a pixel (1.50), the RastPort's text set in the column
    /// (`columnText`) -, split run by run as `text` splits it, each drawn
    /// on from where the one before it ended: further down, or up for
    /// one drawn `up` from its point; a font of glyphs in colour painted
    /// (`paintedColumn`, since 1.38).
    fn columnText(f: InFace, gb: anytype, to: anytype, x: i32, y: i32, up: bool, bytes: []const u8) void {
        if (!_runs.split(f.face) and !f.face.colour) {
            _page.moveDown(gb, to, x, y);
            gb.Text(to, bytes.ptr, @intCast(bytes.len));
            return;
        }
        var moved: i32 = 0;
        var it = _runs.drawn(f.h, f.face, bytes);
        while (it.next()) |run| {
            gb.SetRPAttrs(to, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(run.font) }, .{ .tag = graphics.RPTAG_TextStyle, .data = run.soft }, .{} });
            const from = if (up) y - moved else y + moved;
            moved += _page.lengthOf(gb, to, run.text);
            const till = if (up) y - moved else y + moved;
            const length = if (up) pixels(from) - pixels(till) else pixels(till) - pixels(from);
            _page.placeFraction(gb, to, from);
            if (!run.colour or !f.paintedColumn(gb, to, run, x, _page.cursorOf(gb, from), up, length)) {
                _page.moveDown(gb, to, x, from);
                gb.Text(to, run.text.ptr, @intCast(run.text.len));
            }
        }
    }

    /// A run of a font of glyphs in colour set down a column from (`x`,
    /// `at`) - `length` rows down it, or up it - painted as `painted`
    /// paints one across: each glyph where `TextGlyphs` puts it in the
    /// column, standing upright or turned a quarter with the line
    /// (`GLYPHREQ_TURNED_RIGHT`, `GLYPHREQ_TURNED_LEFT`), as
    /// graphics.library 0.65 draws it (since 1.38). False where it
    /// cannot be, for the run to be drawn as any other.
    fn paintedColumn(f: InFace, gb: anytype, to: anytype, run: _runs.Run, x: i32, at: i32, up: bool, length: i32) bool {
        const tb = f.h.tb orelse return false;
        if (f.effects.* == null) {
            if (_page.vectorOf(f.h)) |vb| f.effects.* = .{ .gb = gb, .vb = vb };
        }
        const e = if (f.effects.*) |*it| it else return false;
        // The run's room down the column, a line's height either side of
        // its middle line, and as much again around it.
        const reach: i32 = @max(@as(i32, run.font.image.height), 1);
        const first = if (up) at - length else at;
        const dest = graphics.Rect{
            .min_x = @max(f.bounds.min_x, x - 2 * reach),
            .min_y = @max(f.bounds.min_y, first - reach),
            .max_x = @min(f.bounds.max_x, x + 2 * reach),
            .max_y = @min(f.bounds.max_y, first + length + reach),
        };
        if (dest.max_x <= dest.min_x or dest.max_y <= dest.min_y) return true;
        const glyphs = f.strokes.glyphsOf(gb, to, run.text) orelse return false;
        const path = e.pathOf() orelse return false;
        const layer = Layer.make(e, @intCast(dest.max_x - dest.min_x), @intCast(dest.max_y - dest.min_y)) orelse return false;
        defer layer.free(e);
        var painter = colourglyph.Painter(VectorBase, TrueTypeBase, Adder){
            .vb = e.vb,
            .tb = tb,
            .canvas = layer.canvas,
            .path = path,
            .memory = f.strokes.memory,
            .adder = .{ .strokes = f.strokes, .vb = e.vb, .tb = tb },
            .width = @floatFromInt(dest.max_x - dest.min_x),
            .height = @floatFromInt(dest.max_y - dest.min_y),
        };
        const foreground = fx.colourOf(f.colour);
        for (glyphs) |g| {
            const o = f.strokes.outlineOf(g.font) orelse continue;
            const outline = o.held.?.outline;
            const number = if (g.flags & graphics.GLYPHREQ_NUMBER != 0) g.which else tb.GlyphIndex(outline, g.which);
            // Its origin: across from the point, and down from it.
            const gx: f32 = @floatFromInt(x + g.y - dest.min_x);
            const gy: f32 = @floatFromInt(at + g.x - dest.min_y);
            const s = o.scale;
            const placed: vector.Matrix = if (g.flags & graphics.GLYPHREQ_TURNED_RIGHT != 0)
                .{ .a = 0, .b = s, .c = s, .d = 0, .e = gx, .f = gy }
            else if (g.flags & graphics.GLYPHREQ_TURNED_LEFT != 0)
                .{ .a = 0, .b = -s, .c = -s, .d = 0, .e = gx, .f = gy }
            else
                .{ .a = s, .d = -s, .e = gx, .f = gy };
            if (o.colour and painter.paint(outline, number, placed, foreground)) continue;
            painter.fill(outline, number, placed, foreground);
        }
        e.vb.ClearPath(path);
        layer.lay(e, to, &dest);
        return true;
    }

    /// A run of a font of glyphs in colour painted by vector.library on
    /// a layer laid over what is there: each glyph by its colour layers
    /// where it has them, else its outline filled in the text's colour.
    /// False where it cannot be, for the run to be drawn as any other.
    fn painted(f: InFace, gb: anytype, to: anytype, run: _runs.Run, at: i32, baseline: i32, width: i32) bool {
        const tb = f.h.tb orelse return false;
        if (f.effects.* == null) {
            if (_page.vectorOf(f.h)) |vb| f.effects.* = .{ .gb = gb, .vb = vb };
        }
        const e = if (f.effects.*) |*it| it else return false;
        // The run's room, and as much again around it for what a glyph
        // paints past its advance.
        const image = run.font.image;
        const reach: i32 = @max(@as(i32, image.height), 1);
        const left = if (f.rtl) at - width else at;
        const dest = graphics.Rect{
            .min_x = @max(f.bounds.min_x, left - reach),
            .min_y = @max(f.bounds.min_y, baseline - @as(i32, image.baseline) - reach),
            .max_x = @min(f.bounds.max_x, left + width + reach),
            .max_y = @min(f.bounds.max_y, baseline + @as(i32, image.height) - @as(i32, image.baseline) + reach),
        };
        if (dest.max_x <= dest.min_x or dest.max_y <= dest.min_y) return true;
        const glyphs = f.strokes.glyphsOf(gb, to, run.text) orelse return false;
        const path = e.pathOf() orelse return false;
        const layer = Layer.make(e, @intCast(dest.max_x - dest.min_x), @intCast(dest.max_y - dest.min_y)) orelse return false;
        defer layer.free(e);
        var painter = colourglyph.Painter(VectorBase, TrueTypeBase, Adder){
            .vb = e.vb,
            .tb = tb,
            .canvas = layer.canvas,
            .path = path,
            .memory = f.strokes.memory,
            .adder = .{ .strokes = f.strokes, .vb = e.vb, .tb = tb },
            .width = @floatFromInt(dest.max_x - dest.min_x),
            .height = @floatFromInt(dest.max_y - dest.min_y),
        };
        const foreground = fx.colourOf(f.colour);
        const point_x: f32 = @floatFromInt(at - dest.min_x);
        const base_y: f32 = @floatFromInt(baseline - dest.min_y);
        for (glyphs) |g| {
            const o = f.strokes.outlineOf(g.font) orelse continue;
            const outline = o.held.?.outline;
            const number = if (g.flags & graphics.GLYPHREQ_NUMBER != 0) g.which else tb.GlyphIndex(outline, g.which);
            const gx = point_x + @as(f32, @floatFromInt(g.x));
            const gy = base_y - @as(f32, @floatFromInt(g.y));
            const placed = vector.Matrix.translate(gx, gy).then(vector.Matrix.scale(o.scale, -o.scale));
            if (o.colour and painter.paint(outline, number, placed, foreground)) continue;
            painter.fill(outline, number, placed, foreground);
        }
        e.vb.ClearPath(path);
        layer.lay(e, to, &dest);
        return true;
    }
};

/// A glyph's outline added to a path, in its font's units, y up.
const Adder = struct {
    strokes: *Strokes,
    vb: *VectorBase,
    tb: *sdk.interface.truetype.TrueTypeBase,

    pub fn add(a: Adder, outline: *truetype.Outline, glyph: u32, path: *vector.Path) bool {
        const segments = a.strokes.segmentsOf(a.tb, outline, glyph) orelse return false;
        return a.vb.AddSegments(path, segments.verbs, segments.verb_count, segments.points, segments.point_count) == vector.VECTOR_OK;
    }
};

/// How deep groups are drawn in each other, and the most pixels a
/// group's layer has.
const most_groups = 16;
const most_layer: u64 = 4096 * 4096;

/// What a group's layer may hold, from its corner at (`left`, `top`):
/// the page, and as much again around it.
fn reachOf(left: i32, top: i32, width: i32, height: i32) fx.Span {
    return .{ -width - left, -height - top, 2 * width - left, 2 * height - top };
}

/// A picture's pixels for vector.library - a mask's -, as
/// datatypes.library made them.
const Images = struct {
    h: *_page.Held,

    pub fn pixelsOf(i: Images, handle: *anyopaque, turn: u8) ?fx.Image {
        const held: *_page.Picture = @ptrCast(@alignCast(handle));
        const picture = held.viewAs(i.h, turn) orelse return null;
        if (picture.width == 0 or picture.height == 0) return null;
        return .{ .pens = @ptrCast(@alignCast(picture.pixels)), .width = picture.width, .height = picture.height, .bytes_per_row = picture.pitch };
    }
};

/// What a page's stroked text and its text in colour are drawn from
/// while it is drawn: the outlines of the fonts its glyphs are of, as the
/// page opened them when it was painted (`ready`, 1.23 - before, opened
/// by each drawing as it asked for them), and room of the drawing's own
/// for its glyphs and their segments.
const Strokes = struct {
    h: *_page.Held,
    memory: engine.memory.Memory,
    glyphs: []graphics.TextGlyph = &.{},
    verbs: []u8 = &.{},
    points: []vector.Point = &.{},

    fn deinit(s: *Strokes) void {
        if (s.glyphs.len > 0) s.memory.free(graphics.TextGlyph, s.glyphs);
        if (s.verbs.len > 0) s.memory.free(u8, s.verbs);
        if (s.points.len > 0) s.memory.free(vector.Point, s.points);
    }

    /// `font`'s outline, as the page opened it; none for a font of
    /// bitmaps, or one the page did not open.
    fn outlineOf(s: *Strokes, font: *const graphics.TextFont) ?_page.Outlines.Outline {
        return s.h.outlines.of(font);
    }

    /// The glyphs `text` is drawn with on `rp`, as many as it has.
    fn glyphsOf(s: *Strokes, gb: *GraphicsBase, rp: *graphics.RastPort, text: []const u8) ?[]graphics.TextGlyph {
        const count: u32 = @intCast(text.len);
        var n = gb.TextGlyphs(rp, text.ptr, count, if (s.glyphs.len > 0) s.glyphs.ptr else null, @intCast(s.glyphs.len));
        if (n > s.glyphs.len) {
            if (s.glyphs.len > 0) s.memory.free(graphics.TextGlyph, s.glyphs);
            s.glyphs = s.memory.alloc(graphics.TextGlyph, @max(n, 64)) orelse {
                s.glyphs = &.{};
                return null;
            };
            n = @min(gb.TextGlyphs(rp, text.ptr, count, s.glyphs.ptr, @intCast(s.glyphs.len)), @as(u32, @intCast(s.glyphs.len)));
        }
        return s.glyphs[0..n];
    }

    /// A glyph's outline, in its font's units, y up; room grown for it.
    fn segmentsOf(s: *Strokes, tb: *sdk.interface.truetype.TrueTypeBase, outline: *truetype.Outline, glyph: u32) ?truetype.Segments {
        var tries: u32 = 0;
        while (tries < 2) : (tries += 1) {
            var segments = truetype.Segments{
                .verbs = if (s.verbs.len > 0) s.verbs.ptr else undefined,
                .points = if (s.points.len > 0) s.points.ptr else undefined,
                .verb_room = @intCast(s.verbs.len),
                .point_room = @intCast(s.points.len),
            };
            const result = tb.GlyphSegments(outline, glyph, &segments);
            if (result == truetype.TRUETYPE_OK) return segments;
            if (result != truetype.TRUETYPEERR_ROOM) return null;
            if (segments.verb_count > s.verbs.len) {
                if (s.verbs.len > 0) s.memory.free(u8, s.verbs);
                s.verbs = s.memory.alloc(u8, @max(segments.verb_count, 256)) orelse {
                    s.verbs = &.{};
                    return null;
                };
            }
            if (segments.point_count > s.points.len) {
                if (s.points.len > 0) s.memory.free(vector.Point, s.points);
                s.points = s.memory.alloc(vector.Point, @max(segments.point_count, 512)) orelse {
                    s.points = &.{};
                    return null;
                };
            }
        }
        return null;
    }
};

/// What draws a page's effects: vector.library, on layers of
/// graphics.library's that keep their alpha.
const Effects = struct {
    gb: *GraphicsBase,
    vb: *VectorBase,
    path: ?*vector.Path = null,

    fn pathOf(e: *Effects) ?*vector.Path {
        if (e.path == null) e.path = e.vb.CreatePath();
        return e.path;
    }

    fn deinit(e: *Effects) void {
        if (e.path) |path| e.vb.DisposePath(path);
    }
};

/// A group's layer `o.layer` laid down onto `to` - what is under it
/// `surface`, where it is the library's own -, its corner at the page's
/// (`o.left`, `o.top`) and the page's corner at (`ox`, `oy`), within
/// `current`: cut, moved and faded as `group` says, its filter run.
/// `opens`: the groups open around it.
fn layGroup(e: *Effects, h: *_page.Held, o: Open, group: fx.Group, path: *vector.Path, to: *graphics.RastPort, surface: ?*rtg.Surface, ox: i32, oy: i32, current: graphics.Rect, opens: []const Open) void {
    // Where its pixels land within the clip.
    const within_clip = fx.Span{ current.min_x - (ox + o.left), current.min_y - (oy + o.top), current.max_x - (ox + o.left), current.max_y - (oy + o.top) };
    const dest = fx.groupDestination(group, o.source, within_clip) orelse return;
    const width: u32 = @intCast(dest[2] - dest[0]);
    const height: u32 = @intCast(dest[3] - dest[1]);
    const pens: [*]const graphics.Pen = @ptrCast(@alignCast(o.layer.surface.pixels.?));
    // Blended: drawn onto what is under it, in its place.
    if (group.blend != vector.BLEND_NORMAL) {
        if (surface) |under| {
            const r = graphics.Rect{ .min_x = ox + o.left + dest[0], .min_y = oy + o.top + dest[1], .max_x = ox + o.left + dest[2], .max_y = oy + o.top + dest[3] };
            const at = under.pixels.? + @as(usize, @intCast(r.min_y)) * under.pitch + @as(usize, @intCast(r.min_x)) * 4;
            const canvas = e.vb.CreateCanvasTagList(&[_]utility.TagItem{
                .{ .tag = vector.VCA_Pens, .data = @intFromPtr(at) },
                .{ .tag = vector.VCA_Width, .data = width },
                .{ .tag = vector.VCA_Height, .data = height },
                .{ .tag = vector.VCA_BytesPerRow, .data = under.pitch },
                .{},
            }) orelse return;
            defer e.vb.DisposeCanvas(canvas);
            const pen_at = o.pensAt();
            const passed: ?Layer = if (opens.len > 0) @call(.never_inline, blendPassed, .{ e, h, o, group, path, r, dest, opens }) else null;
            defer if (passed) |l| l.free(e);
            fx.drawGroup(e.vb, canvas, path, &h.page.fx, Images{ .h = h }, pens, o.layer.surface.width, o.layer.surface.height, o.layer.surface.pitch, pen_at[0], pen_at[1], asDrawn(e, group), @floatFromInt(dest[0]), @floatFromInt(dest[1]));
            if (passed) |l| layOpaque(l, under, r);
            return;
        }
    }
    // Drawn at its scale, or a fraction along, and moved by whole pixels
    // as it was drawn: laid down from its layer itself (1.62).
    if (o.pre != null or o.at != null) {
        const at = o.pensAt();
        if (fx.laidWhole(group, at[0], at[1])) |k| {
            const r = graphics.Rect{ .min_x = ox + o.left + dest[0], .min_y = oy + o.top + dest[1], .max_x = ox + o.left + dest[2], .max_y = oy + o.top + dest[3] };
            const from_x = dest[0] - k[0];
            const from_y = dest[1] - k[1];
            if (from_x >= 0 and from_y >= 0 and from_x + @as(i32, @intCast(width)) <= @as(i32, @intCast(o.layer.surface.width)) and from_y + @as(i32, @intCast(height)) <= @as(i32, @intCast(o.layer.surface.height))) {
                e.gb.BlendPixelArray(to, o.layer.surface.pixels.?, o.layer.surface.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), from_x, from_y, &r);
                return;
            }
        }
    }
    // Its pens as they are, cut to its rounded box at most: what the box
    // holds whole laid down from its layer, only its edges through a
    // canvas (row 12: GitHub's rounded boxes, each drawn over in full).
    if (fx.laidAsItIs(group)) {
        const pieces = fx.Pieces.of(group.clip, dest);
        for (pieces.whole[0..pieces.whole_count]) |s| {
            const r = graphics.Rect{ .min_x = ox + o.left + s[0], .min_y = oy + o.top + s[1], .max_x = ox + o.left + s[2], .max_y = oy + o.top + s[3] };
            e.gb.BlendPixelArray(to, o.layer.surface.pixels.?, o.layer.surface.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), s[0] - o.source[0], s[1] - o.source[1], &r);
        }
        for (pieces.edges[0..pieces.edge_count]) |s| layThrough(e, h, o, group, path, to, s);
        return;
    }
    layThrough(e, h, o, group, path, to, dest);
}

/// The layer kept of the group that moves at `index` of the display
/// list, where it is of the page as it draws now (`Page.drawing`).
fn keptAt(h: *const _page.Held, index: usize) ?_page.Kept {
    for (h.kept) |k| {
        if (k.surface != null and k.index == index and k.drawing == h.page.drawing) return k;
    }
    return null;
}

/// A group as vector.library draws it: one whose plane has depth by its
/// 2D part before 1.7.
fn asDrawn(e: *const Effects, g: fx.Group) fx.Group {
    if (g.seen == null) return g;
    const lib = e.vb.lib();
    if (lib.version == vector.VECTOR_VERSION and lib.revision < _page.VECTOR_PROJECTIVE_REVISION) return fx.flattened(g);
    return g;
}

/// What the layer kept of a group that moves holds, its corner at the
/// page's (`left`, `top`): all of it, unturned, wherever it moves - as
/// far round the page as a group is drawn (`reachOf`); null for nothing.
fn keptSource(h: *const _page.Held, g: fx.Group, left: i32, top: i32) ?fx.Span {
    var unturned = g;
    unturned.matrix = null;
    unturned.seen = null;
    unturned.turned_away = false;
    const everywhere = fx.Span{ -(1 << 24), -(1 << 24), 1 << 24, 1 << 24 };
    return fx.groupSource(unturned, everywhere, reachOf(left, top, pixels(h.page.width), pixels(h.page.height)), fx.filterReach(&h.page.fx, g));
}

fn sameSpan(a: ?fx.Span, b: fx.Span) bool {
    const s = a orelse return false;
    return std.mem.eql(i32, &s, &b);
}

/// Where the group that moves at `index` ends in the list, past its
/// ungroup.
fn movingEnd(h: *const _page.Held, index: usize) usize {
    const l = &h.page.layers;
    for (l.moving[0..l.moving_count]) |s| {
        if (s[0] == index) return s[1];
    }
    return index + 1;
}

/// `layer`, drawn of the group that moves at `index`, kept: in the place
/// of one kept of it before, or of none, or of one no longer drawn;
/// given back where there is no room.
fn keepLayer(h: *_page.Held, e: *Effects, index: u32, layer: Layer, source: fx.Span) void {
    var room: ?*_page.Kept = null;
    for (&h.kept) |*k| {
        if (k.surface != null and k.index == index) {
            room = k;
            break;
        }
        if (room == null and (k.surface == null or k.drawing != h.page.drawing)) room = k;
    }
    const k = room orelse {
        layer.free(e);
        return;
    };
    if (k.surface) |old| (Layer{ .surface = old, .canvas = k.canvas.? }).free(e);
    k.* = .{ .index = index, .drawing = h.page.drawing, .surface = layer.surface, .canvas = layer.canvas, .source = source };
}

/// The layers kept of the groups that move given back: all of them, or
/// those of a page drawn otherwise since or of a group that no longer
/// moves.
pub fn forgetKept(h: *_page.Held, all: bool) void {
    const vb = h.vb orelse return;
    var e = Effects{ .gb = h.gb, .vb = vb };
    for (&h.kept) |*k| {
        const old = k.surface orelse continue;
        if (!all and k.drawing == h.page.drawing and h.page.layers.movesAt(k.index)) continue;
        (Layer{ .surface = old, .canvas = k.canvas.? }).free(&e);
        k.* = .{};
    }
}

/// The span `s` of a group, from its corner, drawn through a canvas -
/// cut, moved, faded as it says (`fx.drawGroup`) - and laid over `to`.
fn layThrough(e: *Effects, h: *_page.Held, o: Open, group: fx.Group, path: *vector.Path, to: *graphics.RastPort, s: fx.Span) void {
    const layer = Layer.make(e, @intCast(s[2] - s[0]), @intCast(s[3] - s[1])) orelse return;
    defer layer.free(e);
    const pens: [*]const graphics.Pen = @ptrCast(@alignCast(o.layer.surface.pixels.?));
    const at = o.pensAt();
    fx.drawGroup(e.vb, layer.canvas, path, &h.page.fx, Images{ .h = h }, pens, o.layer.surface.width, o.layer.surface.height, o.layer.surface.pitch, at[0], at[1], asDrawn(e, group), @floatFromInt(s[0]), @floatFromInt(s[1]));
    const r = graphics.Rect{ .min_x = o.x + o.left + s[0], .min_y = o.y + o.top + s[1], .max_x = o.x + o.left + s[2], .max_y = o.y + o.top + s[3] };
    layer.lay(e, to, &r);
}

/// Pens of their own, clear, with a canvas over them: what an effect is
/// drawn on, or a group, before it is laid down.
const Layer = struct {
    surface: *rtg.Surface,
    canvas: *vector.Canvas,

    fn make(e: *Effects, width: u32, height: u32) ?Layer {
        const surface = e.gb.AllocBitMapTagList(&[_]utility.TagItem{
            .{ .tag = graphics.BMTAG_Width, .data = width },
            .{ .tag = graphics.BMTAG_Height, .data = height },
            .{ .tag = graphics.BMTAG_Alpha, .data = 1 },
            .{},
        }) orelse return null;
        const pens = surface.pixels orelse {
            e.gb.FreeBitMap(surface);
            return null;
        };
        const canvas = e.vb.CreateCanvasTagList(&[_]utility.TagItem{
            .{ .tag = vector.VCA_Pens, .data = @intFromPtr(pens) },
            .{ .tag = vector.VCA_Width, .data = width },
            .{ .tag = vector.VCA_Height, .data = height },
            .{ .tag = vector.VCA_BytesPerRow, .data = surface.pitch },
            .{},
        }) orelse {
            e.gb.FreeBitMap(surface);
            return null;
        };
        return .{ .surface = surface, .canvas = canvas };
    }

    fn free(l: Layer, e: *Effects) void {
        e.vb.DisposeCanvas(l.canvas);
        e.gb.FreeBitMap(l.surface);
    }

    /// Laid over what `rp` has at `dest`, each pixel by its own
    /// coverage.
    fn lay(l: Layer, e: *Effects, rp: *graphics.RastPort, dest: *const graphics.Rect) void {
        e.gb.BlendPixelArray(rp, l.surface.pixels.?, l.surface.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), 0, 0, dest);
    }
};

/// The page drawn on a layer first (`fx.Store.backdrops`): `rect` of the
/// RastPort's, of which `inner` is laid at the end.
const Whole = struct {
    layer: Layer,
    rp: *graphics.RastPort,
    rect: graphics.Rect,
    inner: graphics.Rect,

    fn layDown(w: Whole, e: *Effects, rp: *graphics.RastPort) void {
        e.gb.BlendPixelArray(rp, w.layer.surface.pixels.?, w.layer.surface.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), w.inner.min_x - w.rect.min_x, w.inner.min_y - w.rect.min_y, &w.inner);
    }

    fn make(e: *Effects, rect: graphics.Rect, inner: graphics.Rect) ?Whole {
        if (rect.max_x <= rect.min_x or rect.max_y <= rect.min_y) return null;
        const width: u32 = @intCast(rect.max_x - rect.min_x);
        const height: u32 = @intCast(rect.max_y - rect.min_y);
        if (@as(u64, width) * height > most_layer) return null;
        const layer = Layer.make(e, width, height) orelse return null;
        const rp = e.gb.CreateRastPortTagList(&[_]utility.TagItem{
            .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(layer.surface) },
            .{ .tag = graphics.RPTAG_FractionalText, .data = 1 },
            .{ .tag = graphics.RPTAG_InkOverflow, .data = @intFromBool(_runs.inkOverflows(e.gb)) },
            .{},
        }) orelse {
            layer.free(e);
            return null;
        };
        return .{ .layer = layer, .rp = rp, .rect = rect, .inner = inner };
    }
};

/// `from`'s pixels in `rect` copied to `to`'s at (`x`, `y`).
fn copyPixels(to: *rtg.Surface, x: u32, y: u32, from: *const rtg.Surface, rect: graphics.Rect) void {
    const width: usize = @intCast(rect.max_x - rect.min_x);
    var row: i32 = rect.min_y;
    while (row < rect.max_y) : (row += 1) {
        const source = from.pixels.? + @as(usize, @intCast(row)) * from.pitch + @as(usize, @intCast(rect.min_x)) * 4;
        const target = to.pixels.? + (y + @as(usize, @intCast(row - rect.min_y))) * to.pitch + x * 4;
        @memcpy(target[0 .. width * 4], source[0 .. width * 4]);
    }
}

/// A group being drawn: on `layer`, through `layer_rp`, laid onto `rp` -
/// its pixels `surface`, where they are the library's own - at its end;
/// `x`, `y`, `current` and `cull` as they were before it.
/// Its corner is at the page's pixel (`left`, `top`), and its layer
/// holds `source` from there.
const Open = struct {
    rp: *graphics.RastPort,
    surface: ?*rtg.Surface,
    x: i32,
    y: i32,
    current: graphics.Rect,
    cull: graphics.Rect,
    layer: Layer,
    layer_rp: *graphics.RastPort,
    left: i32,
    top: i32,
    source: fx.Span,
    /// Its group's entry in the page's effects: named, not copied, so
    /// the stack of them stays small.
    effect: u32,
    /// Drawn as if it were none (`fx.isBare`): no layer, nothing to put
    /// back.
    bare: bool = false,
    /// Drawn straight but moved along (`fx.drawnStraight`, 1.72): its
    /// `x`, `y` and `cull` put back as it closes.
    moved: bool = false,
    /// Of a group that moves, at this index of the list: its layer kept
    /// at its end (`keepLayer`).
    kept: ?u32 = null,
    /// Where `rp` is drawn at a scale, or a fraction of a pixel along
    /// (since 1.62): as the page's pixels are drawn there; null where
    /// they are drawn at (`x`, `y`) as they are.
    zoom: ?fx.Zoom = null,
    /// What moves and scales the group past its corner on `rp`, as that
    /// is drawn (`fx.seatOf`), before its own transform; and the scale its
    /// layer is drawn at, its pen (0, 0) at `at` of its pixels - its
    /// `source`'s corner where null (`pensAt`).
    pre: ?vector.Matrix = null,
    raster: f32 = 1,
    at: ?[2]f32 = null,

    fn pensAt(o: *const Open) [2]f32 {
        return o.at orelse .{ @floatFromInt(o.source[0]), @floatFromInt(o.source[1]) };
    }
};
