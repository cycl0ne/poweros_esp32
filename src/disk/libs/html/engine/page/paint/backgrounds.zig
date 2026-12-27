// SPDX-License-Identifier: MIT
//! Backgrounds and replaced content as the painter draws them (moved out
//! of paint.zig): the canvas, background colours, gradients and pictures
//! and how they are clipped, and what a replaced box shows - its picture,
//! inline SVG, a foreign object.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const memory_mod = @import("../../memory.zig");
const tree = @import("../../tree.zig");
const seam = @import("../seam.zig");
const box_mod = @import("../box.zig");
const pictures_mod = @import("../pictures.zig");
const sources = @import("../sources.zig");
const fx_mod = @import("../fx.zig");
const shape_mod = @import("../shape.zig");
const media_mod = @import("../media.zig");
const svg_space = @import("../svg_space.zig");
const svg_filter = @import("../svg_filter.zig");
const css_lists = @import("../css_lists.zig");
const inline_svg = @import("../inline_svg.zig");
const imagemap = @import("../imagemap.zig");
const Box = box_mod.Box;
const Error = memory_mod.Error;
const top = box_mod.top;
const left = box_mod.left;
const paint = @import("../paint.zig");
const Area = paint.Area;
const all_sides = paint.all_sides;
const Link = paint.Link;
const attachmentOf = paint.attachmentOf;
const scrolledArea = paint.scrolledArea;
const Lengths = paint.Lengths;
const unite = paint.unite;
const toPx = paint.toPx;
const Placed = paint.Placed;
const Painter = paint.Painter;
const depthRole = paint.depthRole;
const snapped = paint.snapped;
const snappedSat = paint.snappedSat;
const paint_widgets = @import("widgets.zig");
const colourOf = paint_widgets.colourOf;
const bodyOf = paint_widgets.bodyOf;
const paint_borders = @import("borders.zig");
const Rounded = paint_borders.Rounded;
const bleedShrunk = paint_borders.bleedShrunk;
const itemOf = paint_borders.itemOf;
const hasBackground = paint_borders.hasBackground;

/// The page: the canvas `width` by `height` - `ground` under the
/// root's background, the `Canvas` of its scheme -, then the root's
/// content. A page whose root element is SVG's `<svg>` - an SVG
/// picture's, as svg.datatype hands one to html.library - lays no
/// ground: what it leaves undrawn stays as it was, the root's own
/// background drawn still (since 1.59).
pub fn page(p: *Painter, root: *const Box, width: i32, height: i32, ground: u32) Error!void {
    // The body's background, where the root's is transparent and has
    // no picture (CSS Backgrounds 3 §2.11.2), as if it were the
    // root's.
    var from = root;
    if (!hasBackground(root.style) and box_mod.containmentOf(root.style) == 0) {
        if (bodyOf(root)) |body| {
            // Not from a body contained (CSS Contain 2's 3).
            if (box_mod.containmentOf(body.style) == 0) from = body;
        }
    }
    p.canvas_from = from;
    const canvas_start = p.list.len;
    const clear = if (root.node) |n| tree.isNamed(n, tree.NS_SVG, "svg") else false;
    if (!clear) try p.rect(root, 0, 0, width, height, ground);
    // The root element group (Compositing 1's §3.3) starts here: the
    // root's background in it, the canvas's own ground not.
    const mark = p.list.len;
    const unbounded = p.blending();
    // The root's opacity over its background and its content as one,
    // as Blink paints the root element group.
    const opacity = std.math.clamp(root.style.box.opacity, 0, 1);
    p.root_faded = opacity < 1 and p.fx != null;
    defer p.root_faded = false;
    if (p.root_faded) {
        const index = try p.fx.?.add(p.memory, .{ .group = .{ .opacity = opacity } });
        try p.add(.{ .kind = .group, .box = root, .x = 0, .y = 0, .width = width, .height = height, .effect = index });
    }
    const own = Area{ .x = root.x, .y = root.y, .width = root.width, .height = root.height };
    const around = p.context_links.len;
    defer p.context_links.len = around;
    // A filter or a clip path of a root that does not move: over the
    // canvas's background too, in the root element group, as Chrome
    // 159 draws it (since 1.76).
    const st = root.style;
    const early = p.fx != null and (st.box.filter_count > 0 or st.effects.clip_path.kind != .none) and p.placedOf(root).matrix == null and depthRole(root) == .none;
    const before: ?u32 = if (early) try p.openGroup(root, root.x, root.y, false, null) else null;
    try p.background(root, from.style, own, all_sides, own, .{ .x = 0, .y = 0, .width = width, .height = height });
    p.canvas_items = .{ canvas_start, p.list.len };
    // Its transform and filter over what is on the canvas, not the
    // canvas's background; it and what is in it found through its
    // transform.
    const group = if (early) before else try p.openGroup(root, root.x, root.y, false, null);
    const grouped = group != null;
    if (group) |index| try p.turnLink(root, root.x, root.y, index);
    try p.unit(root, root.x, root.y, null, &.{});
    try p.context(root, root.x, root.y, null);
    if (grouped) try p.add(.{ .kind = .ungroup, .box = root, .x = 0, .y = 0 });
    if (p.root_faded) try p.add(.{ .kind = .ungroup, .box = root, .x = 0, .y = 0 });
    try p.isolate(root, root.x, root.y, mark, unbounded, unbounded);
}

/// A background: its colour within the box its bottom layer's
/// `background-clip` names, of `own`, then its pictures from the
/// bottom layer up, each placed in the box its `background-origin`
/// names, of `whole`. The canvas's - `box` the root, `style` the one
/// it took - covers all of `canvas`.
pub fn background(p: *Painter, box: *const Box, style: *const css.Style, own: Area, sides: [4]bool, whole: Area, canvas: ?Area) Error!void {
    const bg = style.background;
    const e = style.effects;
    const layers = @max(1, bg.image_count);
    const colour = colourOf(style, bg.color);
    // No picture and a colour that does not show: nothing, but for
    // a colour clipped to the text or `local` to a scroll container.
    if (bg.image_count == 0 and colour >> 24 == 0 and p.tint == null and !p.coverage_lines and !p.textClipped(style, canvas, 0)) {
        const local = canvas == null and box.flags.clips and box.flags.scrolls and box.scroll != null and attachmentOf(bg, 0) == .local;
        if (!local) return;
    }
    const clip_box = p.bgClip(bg, layers - 1);
    const plain = p.roundOf(box, style, own, sides, false);
    // A block broken across columns is painted whole within each
    // column's piece: its parts there leave the sides broken out, as
    // Blink's fragments do, so it is not shrunk.
    const broken = if (p.span) |sp| box.kind == .block and (own.y < sp.from or own.y +| own.height > sp.to) else false;
    const rounded = if (canvas == null) (if (clip_box == .border_box and bg.image_count == 0 and !broken) bleedShrunk(box, style, plain, sides) else plain) else null;
    // Layers that blend (`background-blend-mode`) blend with those
    // under them and the colour, within a group of their own, not
    // with what is under the box (Compositing 1's §6).
    const store = p.fx;
    var blends = false;
    if (store != null and bg.image_count > 0) {
        for (0..layers) |i| {
            if (blendOf(itemOf(css.BlendMode, e.background_blend_modes, e.background_blend_mode_count, @intCast(i), .normal)) != vector.BLEND_NORMAL) blends = true;
        }
    }
    if (blends) try p.openPlainGroup(box, own, vector.BLEND_NORMAL);
    // The layers clipped to the text (`background-clip: text`), each
    // run of them one after another in one group laid over the
    // text's glyphs: the colour with them where the bottom layer is.
    // Or to the area its border paints (`border-area`, since 1.73).
    var clipped = p.layerClip(style, canvas, layers - 1);
    if (clipped != .none) try p.openLayerClip(clipped, box, style, own, sides, whole);
    // A scroll container's layers `local` to its content (CSS
    // Backgrounds 3's 3.5) are drawn as what it holds is: within its
    // scrollport and its rounded clip, moved as it is scrolled, placed
    // in and clipped to what its content takes (`scrolledArea`) - the
    // colour too where the bottom layer is, which fills its padding
    // box as it is but for the content box.
    const scroller = canvas == null and box.flags.clips and box.flags.scrolls and box.scroll != null;
    const scrolled: ?Area = if (scroller) scrolledArea(box, whole.x, whole.y) else null;
    const local_colour = scroller and attachmentOf(bg, layers - 1) == .local;
    if (local_colour and clip_box != .content_box) {
        if (rounded) |r| {
            try p.roundFill(box, r, r.of(.padding_box), null, .{ colour, colour, colour, colour }, @splat(.solid));
        } else {
            const under = own.inner(box, sides, .padding_box);
            try p.rect(box, under.x, under.y, under.width, under.height, colour);
        }
    } else if (local_colour) {
        const opened = try p.openLinksOf(box, whole.x, whole.y);
        const under = scrolled.?.scrolledInner(box, clip_box);
        try p.rect(box, under.x, under.y, under.width, under.height, colour);
        try p.closeLinks(opened);
    } else if (rounded) |r| {
        try p.roundFill(box, r, r.of(clip_box), null, .{ colour, colour, colour, colour }, @splat(.solid));
    } else {
        var under = canvas orelse own.inner(box, sides, clip_box);
        if (p.shaped_paint) |sp| under = unite(under, sp);
        try p.rect(box, under.x, under.y, under.width, under.height, colour);
    }
    var at: u32 = if (bg.image_count == 0) 0 else layers;
    while (at > 0) {
        at -= 1;
        const layer_clip = p.layerClip(style, canvas, at);
        const mode = if (blends) blendOf(itemOf(css.BlendMode, e.background_blend_modes, e.background_blend_mode_count, at, .normal)) else vector.BLEND_NORMAL;
        // A layer clipped to the area its border paints and blended:
        // clipped within its blending group, so that what it is
        // blended with is all below it, as Blink lays the clipped
        // layer down in its blend mode (`PaintFillLayerBorderAreaFillBox`).
        const own_clip = (layer_clip == .area or layer_clip == .area_text) and mode != vector.BLEND_NORMAL;
        if (layer_clip != clipped or own_clip) {
            if (clipped != .none) try p.closeTextClip(box);
            clipped = .none;
            if (!own_clip and layer_clip != .none) try p.openLayerClip(layer_clip, box, style, own, sides, whole);
            if (!own_clip) clipped = layer_clip;
        }
        if (mode != vector.BLEND_NORMAL) try p.openPlainGroup(box, p.shaped_paint orelse own, mode);
        if (own_clip) try p.openLayerClip(layer_clip, box, style, own, sides, whole);
        // The layer's picture: `image-set()`'s choice; the address
        // alone where the effects have none for it.
        var image = itemOf(css.Image, e.background_images, e.background_image_count, at, .{});
        if (image.kind == .none and bg.images != null) image = .{ .kind = .url, .url = bg.images.?[at].url, .base = bg.images.?[at].base };
        if (image.kind == .cross_fade and p.layout.cross_fade and p.fx != null) {
            // `-webkit-cross-fade()`: its two pictures blended (since
            // 1.75).
            const local = scroller and attachmentOf(bg, at) == .local;
            const opened = if (local) try p.openLinksOf(box, whole.x, whole.y) else 0;
            const in: ?Area = if (local) scrolled else null;
            try p.crossFade(box, style, &image, at, own, sides, whole, canvas, if (local) null else rounded, in, null);
            try p.closeLinks(opened);
        } else if (sources.ofImageSet(image)) |chosen| {
            const local = scroller and attachmentOf(bg, at) == .local;
            const opened = if (local) try p.openLinksOf(box, whole.x, whole.y) else 0;
            const in: ?Area = if (local) scrolled else null;
            if (chosen.image.kind == .gradient) {
                if (chosen.image.gradient) |g| try p.gradient(box, style, g, at, own, sides, whole, canvas, if (local) null else rounded, in);
            } else if (chosen.image.kind == .url) {
                if (p.pictures) |pictures| try p.picture(box, style, pictures, at, chosen, own, sides, whole, canvas, if (local) null else rounded, in);
            } else if (chosen.image.kind == .colour) {
                // `image()` of a colour (since 1.76): a picture of no
                // natural size all of it, drawn as a gradient of that
                // colour alone is - sized, placed and repeated so.
                const stop = [1]css.ColourStop{.{ .colour = chosen.image.colour }};
                const g = css.Gradient{ .stops = &stop, .stop_count = 1 };
                try p.gradient(box, style, &g, at, own, sides, whole, canvas, if (local) null else rounded, in);
            }
            try p.closeLinks(opened);
        }
        if (own_clip) try p.closeTextClip(box);
        if (mode != vector.BLEND_NORMAL) try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    }
    if (clipped != .none) try p.closeTextClip(box);
    if (blends) try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
}

/// A group of nothing but how it is laid on what is under it
/// (`blend`, one of vector's `BLEND_*`), its corner at a box's.
pub fn openPlainGroup(p: *Painter, box: *const Box, own: Area, blend: u32) Error!void {
    const store = p.fx orelse return;
    // One that blends: the group it is in a layer of its own
    // (`fx.drawnBare`), the text it clips to kept apart from the page.
    if (blend != vector.BLEND_NORMAL) store.backdrops = true;
    const index = try store.add(p.memory, .{ .group = .{ .blend = blend } });
    try p.add(.{ .kind = .group, .box = box, .x = fx_mod.pixels(own.x) * seam.unit, .y = fx_mod.pixels(own.y) * seam.unit, .width = own.width, .height = own.height, .effect = index });
}

/// Whether a background's layer `i` is clipped to the text: where
/// there are groups to do it with, not for the canvas's.
pub fn textClipped(p: *const Painter, style: *const css.Style, canvas: ?Area, i: u32) bool {
    if (p.fx == null or canvas != null) return false;
    const e = style.effects;
    return itemOf(css.BackgroundClip, e.background_clips, e.background_clip_count, i, .border_box) == .text;
}

/// What a background's layer `i` is clipped to beyond its box: its
/// text (`textClipped`), the area its border paints (`border-area`,
/// where css.library reads it), both (`border-area text`, since 1.74),
/// or nothing more.
pub fn layerClip(p: *const Painter, style: *const css.Style, canvas: ?Area, i: u32) LayerClip {
    if (p.textClipped(style, canvas, i)) return .text;
    if (p.fx == null or canvas != null or !p.layout.border_area) return .none;
    const e = style.effects;
    return switch (itemOf(css.BackgroundClip, e.background_clips, e.background_clip_count, i, .border_box)) {
        .border_area => .area,
        .border_area_text => .area_text,
        else => .none,
    };
}

pub const LayerClip = enum { none, text, area, area_text };

/// The box a background's layer `i` is clipped to: its
/// `background-clip`'s, but the border box while a border shape
/// clips it (`shaped_bg`).
pub fn bgClip(p: *const Painter, bg: anytype, i: u32) css.VisualBox {
    if (p.shaped_bg) return .border_box;
    return itemOf(css.VisualBox, bg.clips, bg.clip_count, i, .border_box);
}

pub fn openLayerClip(p: *Painter, mode: LayerClip, box: *const Box, style: *const css.Style, own: Area, sides: [4]bool, whole: Area) Error!void {
    switch (mode) {
        .none => {},
        .text => try p.openTextClip(box, own),
        .area, .area_text => {
            const room = p.shaped_paint orelse own;
            try p.openPlainGroup(box, room, vector.BLEND_NORMAL);
            try p.areaCoverage(box, style, own, sides, whole);
            // With its text's glyphs: the two as one (CSS Backgrounds
            // 4's `border-area text`, as Blink unites them).
            if (mode == .area_text) try p.textCoverage(box, own.x, own.y);
            try p.openPlainGroup(box, room, vector.BLEND_SOURCE_IN);
        },
    }
}

/// The area a box's border paints, opaque (CSS Backgrounds 4's
/// `background-clip: border-area`, as Blink's `PaintBorderArea`
/// masks it): its borders by their styles - their dashes, dots and
/// double lines, not their colours nor its border image -, or what
/// its border shape draws.
pub fn areaCoverage(p: *Painter, box: *const Box, style: *const css.Style, own: Area, sides: [4]bool, whole: Area) Error!void {
    if (p.shaped_border) |sb| {
        var sh = sb.shaped;
        sh.pen = 0xFF000000;
        return p.addShaped(p.fx.?, box, sh, sb.reach, sb.gx, sb.gy);
    }
    const was = p.border_mask;
    p.border_mask = true;
    defer p.border_mask = was;
    try p.borderLines(box, style, own, sides, whole);
}

/// What follows, to `closeTextClip`, shows only through the glyphs
/// of a box's text: a group with the text in it, opaque, and over it
/// a group laid on only where that is (`BLEND_SOURCE_IN`).
pub fn openTextClip(p: *Painter, box: *const Box, own: Area) Error!void {
    try p.openPlainGroup(box, own, vector.BLEND_NORMAL);
    try p.textCoverage(box, own.x, own.y);
    try p.openPlainGroup(box, own, vector.BLEND_SOURCE_IN);
}

pub fn closeTextClip(p: *Painter, box: *const Box) Error!void {
    try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
}

/// The text of `box` - its border box's corner at (`x`, `y`) - and of
/// what flows in it: its lines, its floats', its blocks' and inline
/// blocks', not those positioned (CSS Backgrounds 4's
/// `background-clip: text`). Its content painted with nothing kept
/// but that text, opaque, and the clips round it (`coverage`); an
/// inline box's found in the lines of the block it is in.
pub fn textCoverage(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    const was = p.coverage;
    p.coverage = box;
    defer p.coverage = was;
    // What it opens is not this stacking context's to blend with.
    const before = p.blending();
    defer if (p.fx) |store| {
        store.blending = before;
    };
    if (box.kind == .@"inline") {
        const lb = p.line_block orelse return;
        return p.lines(lb.box, lb.x, lb.y, null);
    }
    try p.floatsOf(box, x, y);
    try p.inlines(box, x, y);
}

/// A background layer's gradient, `i`: as its picture would be, the
/// size of the room it is placed in where its size is `auto`, within
/// the box its clip names - rounded where the box is (`rounded`) -,
/// or in a scroll container's content (`scrolled`) for `local`.
pub fn gradient(p: *Painter, box: *const Box, style: *const css.Style, g: *const css.Gradient, i: u32, own: Area, sides: [4]bool, whole: Area, canvas: ?Area, rounded: ?Rounded, scrolled: ?Area) Error!void {
    const store = p.fx orelse return;
    const bg = style.background;
    const clip_box = p.bgClip(bg, i);
    var clip = canvas orelse if (scrolled) |a| a.scrolledInner(box, clip_box) else own.inner(box, sides, clip_box);
    if (p.shaped_paint) |sp| clip = unite(clip, sp);
    if (clip.width <= 0 or clip.height <= 0) return;
    const fixed = p.isFixed(box, bg, i);
    const origin = itemOf(css.VisualBox, bg.origins, bg.origin_count, i, .padding_box);
    const unsnapped = if (fixed)
        p.viewportArea()
    else if (scrolled) |a| a.scrolledInner(box, origin) else whole.inner(box, all_sides, origin);
    // Sized and placed in that box snapped to whole pixels, as Blink
    // sizes a background's tiles in its snapped positioning area: a
    // gradient that fills a box of a fraction of a pixel has no edge
    // finer than one, as its box's colour has none.
    const room = snappedArea(unsnapped);
    const repeat = itemOf(css.BackgroundRepeat, bg.repeats, bg.repeat_count, i, .{});
    // None but a cross-fade's where it is one of its pictures
    // (`crossFade`).
    const size = p.tileSize(itemOf(css.BackgroundSize, bg.sizes, bg.size_count, i, .{}), p.tile_natural orelse .{}, room, repeat);
    if (size[0] <= 0 or size[1] <= 0) return;
    const initial = css.LengthPercentage{ .kind = .percentage };
    const x = p.layout.length(itemOf(css.LengthPercentage, bg.positions_x, bg.position_x_count, i, initial), room.width - size[0]);
    const y = p.layout.length(itemOf(css.LengthPercentage, bg.positions_y, bg.position_y_count, i, initial), room.height - size[1]);
    const across = along(repeat.x, room.x, room.width, size[0], x);
    const down = along(repeat.y, room.y, room.height, size[1], y);
    if (fx_mod.pixels(clip.x + clip.width) <= fx_mod.pixels(clip.x) or fx_mod.pixels(clip.y + clip.height) <= fx_mod.pixels(clip.y)) return;
    const resolved = try fx_mod.resolveGradient(p.memory, store, g, toPx(size[0]), toPx(size[1]), Lengths{ .layout = p.layout });
    // Fixed: drawn in the viewport, within its clip.
    if (fixed) {
        try p.openFixed(box, clip, own, rounded, clip_box);
        clip = p.viewportArea();
    }
    const l = fx_mod.pixels(clip.x);
    const t = fx_mod.pixels(clip.y);
    const r = fx_mod.pixels(clip.x + clip.width);
    const b = fx_mod.pixels(clip.y + clip.height);
    var tiles = fx_mod.Tiles{
        .gradient = resolved,
        .x = toPx(across[0]) - @as(f32, @floatFromInt(l)),
        .y = toPx(down[0]) - @as(f32, @floatFromInt(t)),
        .step_x = toPx(across[1]),
        .step_y = toPx(down[1]),
    };
    if (!fixed) {
        if (rounded) |rd| tiles.clip = rd.of(clip_box).moved(@floatFromInt(rd.left - l), @floatFromInt(rd.top - t));
    }
    const index = try store.add(p.memory, .{ .tiles = tiles });
    try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (r - l) * seam.unit, .height = (b - t) * seam.unit, .effect = index });
    if (fixed) try p.closeFixed(box, rounded != null);
}

/// Whether a background's layer `i` is `fixed` to the viewport: as
/// `scroll` under a transform (CSS Transforms 1's 6).
pub fn isFixed(p: *const Painter, box: *const Box, bg: *const css.Background, i: u32) bool {
    _ = p;
    return attachmentOf(bg, i) == .fixed and !underTransform(box);
}

/// The viewport, as the page is at its top: where what is fixed to it
/// is drawn, the viewport's shift (`fixed`) moving it as the page is
/// scrolled.
pub fn viewportArea(p: *const Painter) Area {
    return .{ .x = 0, .y = 0, .width = p.viewport_width, .height = p.viewport_height };
}

/// What follows, to `closeFixed`, is drawn in the viewport as it is
/// scrolled, within `clip` and the rounded edge of the box `clip_box`
/// names (`rounded`), which stay with the box: a background's layer
/// `fixed` to the viewport.
pub fn openFixed(p: *Painter, box: *const Box, clip: Area, own: Area, rounded: ?Rounded, clip_box: css.VisualBox) Error!void {
    try p.pushClip(box, clip);
    if (rounded) |rd| try p.openRounded(box, rd, own, clip_box);
    try p.add(.{ .kind = .fixed, .box = box, .x = 0, .y = 0 });
}

/// What follows, to an `ungroup`, is drawn within the rounded edge of
/// the box `clip_box` names: a group that clips it. Only where there
/// are effects.
pub fn openRounded(p: *Painter, box: *const Box, rd: Rounded, own: Area, clip_box: css.VisualBox) Error!void {
    const store = p.fx.?;
    const index = try store.add(p.memory, .{ .group = .{ .clip = rd.of(clip_box) } });
    try p.add(.{ .kind = .group, .box = box, .x = rd.left * seam.unit, .y = rd.top * seam.unit, .width = own.width, .height = own.height, .effect = index });
}

pub fn closeFixed(p: *Painter, box: *const Box, rounded: bool) Error!void {
    try p.add(.{ .kind = .unshift, .box = box, .x = 0, .y = 0 });
    if (rounded) try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    try p.popClip(box);
}

/// The picture of a background's layer `i`, where it is had: within
/// the box its clip names, rounded where the box is (`rounded`); in a
/// scroll container's content (`scrolled`) for `local`.
pub fn picture(p: *Painter, box: *const Box, style: *const css.Style, pictures: *pictures_mod.Pictures, i: u32, chosen: sources.Chosen, own: Area, sides: [4]bool, whole: Area, canvas: ?Area, rounded: ?Rounded, scrolled: ?Area) Error!void {
    const bg = style.background;
    const image = chosen.image;
    const address = mem.span(image.url orelse return);
    if (address.len == 0) return;
    const sheet: ?[]const u8 = if (image.base) |b| mem.span(b) else null;
    // As in a dark colour scheme where its used one is (1.74).
    const had = try pictures.findSchemed(address, sheet, paint_widgets.usedDark(style, p.dark)) orelse return;
    // Drawn within its clip; placed in its origin's box, or in the
    // viewport where it is fixed to it.
    const clip_box = p.bgClip(bg, i);
    var clip = canvas orelse if (scrolled) |a| a.scrolledInner(box, clip_box) else own.inner(box, sides, clip_box);
    if (p.shaped_paint) |sp| clip = unite(clip, sp);
    if (clip.width <= 0 or clip.height <= 0) return;
    const fixed = p.isFixed(box, bg, i);
    const origin = itemOf(css.VisualBox, bg.origins, bg.origin_count, i, .padding_box);
    const room = if (fixed)
        p.viewportArea()
    else if (scrolled) |a| a.scrolledInner(box, origin) else whole.inner(box, all_sides, origin);
    const repeat = itemOf(css.BackgroundRepeat, bg.repeats, bg.repeat_count, i, .{});
    const as_file = style.effects.image_orientation_none;
    // Its natural size zoomed, as the box's lengths are (since 1.62);
    // a cross-fade's where it is one of its pictures (`crossFade`).
    var size = p.tileSize(itemOf(css.BackgroundSize, bg.sizes, bg.size_count, i, .{}), p.tile_natural orelse had.naturalAt(as_file, chosen.density / box.zoom), room, repeat);
    if (size[0] <= 0 or size[1] <= 0) return;
    const initial = css.LengthPercentage{ .kind = .percentage };
    const x = p.layout.length(itemOf(css.LengthPercentage, bg.positions_x, bg.position_x_count, i, initial), room.width - size[0]);
    const y = p.layout.length(itemOf(css.LengthPercentage, bg.positions_y, bg.position_y_count, i, initial), room.height - size[1]);
    var across = along(repeat.x, room.x, room.width, size[0], x);
    var down = along(repeat.y, room.y, room.height, size[1], y);
    // A picture drawn once along a side: its rectangle snapped to
    // whole pixels there, as Blink snaps it - as it snaps an
    // `<img>`'s -, its size with it since 1.62 (Chrome 159: 33.3
    // pixels drawn 33, a box of `zoom: 80%` covered to its snapped
    // edges); a repeated side keeps its fraction of a pixel.
    if (across[1] == 0) {
        size[0] = snappedSat(across[0] +| size[0]) -| snappedSat(across[0]);
        across[0] = snapped(across[0]);
    }
    if (down[1] == 0) {
        size[1] = snappedSat(down[0] +| size[1]) -| snappedSat(down[0]);
        down[0] = snapped(down[0]);
    }
    if (size[0] <= 0 or size[1] <= 0) return;
    // Fixed: drawn in the viewport, within its clip. Rounded: in a
    // group that clips it, where there are groups.
    const shape: ?Rounded = if (p.fx != null) rounded else null;
    if (fixed) {
        try p.openFixed(box, clip, own, shape, clip_box);
        clip = p.viewportArea();
    } else if (shape) |rd| try p.openRounded(box, rd, own, clip_box);
    try p.add(.{
        .kind = .tiles,
        .box = box,
        .x = clip.x,
        .y = clip.y,
        .width = clip.width,
        .height = clip.height,
        .picture = pictures.in(had, size[0], size[1]),
        .smooth = smoothOf(style),
        .turn = had.turnAs(as_file),
        .tile = .{ .x = across[0], .y = down[0], .width = size[0], .height = size[1], .step_x = across[1], .step_y = down[1] },
    });
    if (fixed) {
        try p.closeFixed(box, shape != null);
    } else if (shape != null) try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
}

/// A background's layer of `-webkit-cross-fade()` (since 1.75), as
/// Blink's `CrossfadeGeneratedImage` draws it: sized, placed and
/// repeated as a picture whose natural size is its two's, each's share
/// of it as much as is shown of it - each's own size, a gradient's the
/// room it is placed in (`crossNatural`) -, the one the same size as
/// the other that size; each drawn at that size, the first as opaque as
/// it is not shown, the second over it as opaque as it is shown and
/// added to it (`plus-lighter`), the two in a group of their own. One
/// that is `none` or cannot be had: nothing drawn. One that is a
/// cross-fade drawn so in turn, `natural` its size.
pub fn crossFade(p: *Painter, box: *const Box, style: *const css.Style, image: *const css.Image, i: u32, own: Area, sides: [4]bool, whole: Area, canvas: ?Area, rounded: ?Rounded, scrolled: ?Area, natural: ?pictures_mod.Natural) Error!void {
    const cf = image.crossFade() orelse return;
    const bg = style.background;
    const origin = itemOf(css.VisualBox, bg.origins, bg.origin_count, i, .padding_box);
    const room = if (p.isFixed(box, bg, i))
        p.viewportArea()
    else if (scrolled) |a| a.scrolledInner(box, origin) else whole.inner(box, all_sides, origin);
    const size = natural orelse (try crossNatural(p, box, style, image, room) orelse return);
    if (try crossNatural(p, box, style, cf.from, room) == null or try crossNatural(p, box, style, cf.to, room) == null) return;
    const area = canvas orelse p.shaped_paint orelse own;
    const was = p.tile_natural;
    defer p.tile_natural = was;
    if (cf.amount <= 0 or cf.amount >= 1) {
        return crossSide(p, box, style, if (cf.amount <= 0) cf.from else cf.to, i, own, sides, whole, canvas, rounded, scrolled, size);
    }
    try p.openPlainGroup(box, area, vector.BLEND_NORMAL);
    try openFade(p, box, area, 1 - cf.amount, vector.BLEND_NORMAL);
    try crossSide(p, box, style, cf.from, i, own, sides, whole, canvas, rounded, scrolled, size);
    try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    try openFade(p, box, area, cf.amount, vector.BLEND_PLUS_LIGHTER);
    try crossSide(p, box, style, cf.to, i, own, sides, whole, canvas, rounded, scrolled, size);
    try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
}

/// One picture of a cross-fade drawn as a background's layer sized by
/// `size`, the cross-fade's natural size.
fn crossSide(p: *Painter, box: *const Box, style: *const css.Style, image: *const css.Image, i: u32, own: Area, sides: [4]bool, whole: Area, canvas: ?Area, rounded: ?Rounded, scrolled: ?Area, size: pictures_mod.Natural) Error!void {
    if (image.kind == .cross_fade) return crossFade(p, box, style, image, i, own, sides, whole, canvas, rounded, scrolled, size);
    const chosen = sources.ofImageSet(image.*) orelse return;
    p.tile_natural = size;
    switch (chosen.image.kind) {
        .gradient => if (chosen.image.gradient) |g| try p.gradient(box, style, g, i, own, sides, whole, canvas, rounded, scrolled),
        .url => if (p.pictures) |pictures| try p.picture(box, style, pictures, i, chosen, own, sides, whole, canvas, rounded, scrolled),
        else => {},
    }
}

/// A group that fades what it holds to `opacity` and lays it on what is
/// under it as `blend` says, its corner at `own`'s.
fn openFade(p: *Painter, box: *const Box, own: Area, opacity: f32, blend: u32) Error!void {
    const store = p.fx orelse return;
    if (blend != vector.BLEND_NORMAL) store.backdrops = true;
    const index = try store.add(p.memory, .{ .group = .{ .opacity = opacity, .blend = blend } });
    try p.add(.{ .kind = .group, .box = box, .x = fx_mod.pixels(own.x) * seam.unit, .y = fx_mod.pixels(own.y) * seam.unit, .width = own.width, .height = own.height, .effect = index });
}

/// The size a cross-fade's picture is drawn at where it is placed in
/// `room`, in 64ths, as Blink's `StyleCrossfadeImage::ImageSize` gives
/// it: a picture's natural size - zoomed, at its density, the room's
/// where it has none -, a gradient's the room's, a cross-fade's its
/// two's, each's share as much as is shown of it; null for `none` or a
/// picture that cannot be had.
pub fn crossNatural(p: *Painter, box: *const Box, style: *const css.Style, image: *const css.Image, room: Area) Error!?pictures_mod.Natural {
    if (image.crossFade()) |cf| {
        const a = try crossNatural(p, box, style, cf.from, room) orelse return null;
        const b = try crossNatural(p, box, style, cf.to, room) orelse return null;
        if (a.width == b.width and a.height == b.height) return a;
        const t: f64 = cf.amount;
        const mix = struct {
            fn of(x: i32, y: i32, share: f64) i32 {
                return @intFromFloat(@round(@as(f64, @floatFromInt(x)) * (1 - share) + @as(f64, @floatFromInt(y)) * share));
            }
        }.of;
        return .{ .width = mix(a.width, b.width, t), .height = mix(a.height, b.height, t) };
    }
    const chosen = sources.ofImageSet(image.*) orelse return null;
    switch (chosen.image.kind) {
        .gradient => return if (chosen.image.gradient != null) .{ .width = room.width, .height = room.height } else null,
        .url => {
            const pictures = p.pictures orelse return null;
            const address = mem.span(chosen.image.url orelse return null);
            if (address.len == 0) return null;
            const sheet: ?[]const u8 = if (chosen.image.base) |b| mem.span(b) else null;
            const had = try pictures.findSchemed(address, sheet, paint_widgets.usedDark(style, p.dark)) orelse return null;
            const n = had.naturalAt(style.effects.image_orientation_none, chosen.density / box.zoom);
            const c = pictures_mod.concrete(n, null, null, .{ room.width, room.height });
            return .{ .width = c[0], .height = c[1] };
        },
        else => return null,
    }
}

/// A picture's size, in 64ths, as `background-size` gives it in
/// `room`, and as `round` then makes a whole number of it fit; its
/// natural size and ratio `natural`, 0 for a side it has none of - a
/// gradient's two, and no ratio -, the room its default size (CSS
/// Images 4's 5.3).
pub fn tileSize(p: *Painter, size: css.BackgroundSize, natural: pictures_mod.Natural, room: Area, repeat: css.BackgroundRepeat) [2]i32 {
    const nw = natural.width;
    const nh = natural.height;
    var w: i32 = room.width;
    var h: i32 = room.height;
    // A side given a length, the other `auto`: its share by the
    // picture's ratio.
    var width_auto = true;
    var height_auto = true;
    switch (size.kind) {
        .cover, .contain => if (nw > 0 and nh > 0) {
            // The side whose scale is taken fills the room exactly.
            const sx = @as(f64, @floatFromInt(room.width)) / @as(f64, @floatFromInt(nw));
            const sy = @as(f64, @floatFromInt(room.height)) / @as(f64, @floatFromInt(nh));
            if ((size.kind == .contain) == (sx < sy)) {
                h = scaled(nh, sx);
            } else {
                w = scaled(nw, sy);
            }
        } else if (natural.ratio) |r| {
            // A ratio alone: fitted to it; with none, the room.
            const f = pictures_mod.fitted(r, .{ room.width, room.height }, size.kind == .cover);
            w = f[0];
            h = f[1];
        },
        .size => {
            width_auto = size.width.kind == .auto;
            height_auto = size.height.kind == .auto;
            if (!width_auto) w = @max(0, p.layout.length(size.width.value, room.width));
            if (!height_auto) h = @max(0, p.layout.length(size.height.value, room.height));
            if (nw > 0 and nh > 0) {
                if (width_auto and height_auto) {
                    w = nw;
                    h = nh;
                } else if (width_auto) {
                    w = byRatio(nw, h, nh);
                } else if (height_auto) {
                    h = byRatio(nh, w, nw);
                }
            } else {
                // A side or the ratio missing: CSS Images 4's default
                // sizing, the room the default size.
                const c = pictures_mod.concrete(natural, if (width_auto) null else w, if (height_auto) null else h, .{ room.width, room.height });
                w = c[0];
                h = c[1];
            }
        },
    }
    // Within a 64th of the room: the room (Blink's heuristic).
    if (@abs(w - room.width) <= 1) w = room.width;
    if (@abs(h - room.height) <= 1) h = room.height;
    if (w <= 0 or h <= 0) return .{ 0, 0 };
    if (repeat.x == .round and room.width > 0) {
        const n: i32 = @max(1, @as(i32, @intFromFloat(@round(@as(f64, @floatFromInt(room.width)) / @as(f64, @floatFromInt(w))))));
        const fitted = @divTrunc(room.width, n);
        if (height_auto and repeat.y != .round) h = byRatio(h, fitted, w);
        w = fitted;
    }
    if (repeat.y == .round and room.height > 0) {
        const n: i32 = @max(1, @as(i32, @intFromFloat(@round(@as(f64, @floatFromInt(room.height)) / @as(f64, @floatFromInt(h))))));
        const fitted = @divTrunc(room.height, n);
        if (width_auto and repeat.x != .round) w = byRatio(w, fitted, h);
        h = fitted;
    }
    return .{ w, h };
}

/// A replaced box's content: its picture, in its content box -
/// sized and placed there by `object-fit` and `object-position`
/// (CSS Images 3 §5.5, §5.6), and cut off where `overflow` says,
/// at the content box as the system's sheet has it; within the
/// content box's rounded corners where it has them (CSS Backgrounds
/// 3 §5.3).
pub fn replacedContent(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    if (box.field != .none) return p.fieldWidget(box, x, y);
    // An `<svg>` that holds drawn `<foreignObject>`s: those whether
    // it is hidden or not, each as its own `visibility` says.
    if (box.svg_items.len > 0) return p.svgItems(box, x, y);
    // A hidden inline `<svg>` drawn all the same: its elements are as
    // their own `visibility` says, a filter of a hidden one run (since
    // 1.76), as Chrome 159 paints them.
    if (box.flags.hidden and box.svg_hit == null) return;
    if (box.node) |node| if (media_mod.isMedia(node)) if (p.media) |ms| if (ms.of(node)) |player| {
        return p.mediaContent(box, node, player, x, y);
    };
    // A frame: its page painted here once the list is made (since
    // 1.75), within its content box's rounded corners where it has
    // them, as Blink clips a frame's content.
    if (box.nested != null) {
        if (p.frames) |frames| if (p.coverage == null and p.tint == null) {
            const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
            const rounded = if (p.fx != null) p.roundOf(box, box.style, own, all_sides, false) else null;
            if (rounded) |r| try p.openRounded(box, r, own, .content_box);
            try frames.append(p.memory, .{ .at = p.list.len, .box = box, .x = x +| box.border[left] +| box.padding[left], .y = y +| box.border[top] +| box.padding[top] });
            if (rounded != null) try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
        };
        return;
    }
    const shown = box.picture orelse return p.unshown(box, x, y);
    try p.pictureIn(box, shown, x, y);
    if (p.area_focus) |area| if (box.node) |n| if (imagemap.imageOf(area) == n) try areaRing(p, box, area, x, y);
}

/// The focus ring of an image map's area on its picture, its border box
/// at (`x`, `y`) (since 1.75): as Blink rings a focused element, two
/// pixels of #101010 across the edge of the box round the area's shape
/// and a pixel of white round them.
fn areaRing(p: *Painter, box: *const Box, area: *const tree.Node, x: i32, y: i32) Error!void {
    const u: f32 = @floatFromInt(seam.unit);
    const z = box.zoom;
    const b = imagemap.bounds(area, @as(f32, @floatFromInt(box.contentWidth())) / u / z, @as(f32, @floatFromInt(box.contentHeight())) / u / z) orelse return;
    const cx = x +| box.border[left] +| box.padding[left];
    const cy = y +| box.border[top] +| box.padding[top];
    const ax = cx + @as(i32, @intFromFloat(@round(std.math.clamp(b[0] * z, -1e6, 1e6)))) * seam.unit;
    const ay = cy + @as(i32, @intFromFloat(@round(std.math.clamp(b[1] * z, -1e6, 1e6)))) * seam.unit;
    const aw = @as(i32, @intFromFloat(@round(std.math.clamp((b[2] - b[0]) * z, 0, 1e6)))) * seam.unit;
    const ah = @as(i32, @intFromFloat(@round(std.math.clamp((b[3] - b[1]) * z, 0, 1e6)))) * seam.unit;
    for ([2]struct { from: i32, to: i32, colour: u32 }{
        .{ .from = seam.unit, .to = 2 * seam.unit, .colour = 0xFFFFFFFF },
        .{ .from = -seam.unit, .to = seam.unit, .colour = 0xFF101010 },
    }) |band| {
        const ox = ax - band.to;
        const oy = ay - band.to;
        const ow = aw + 2 * band.to;
        const oh = ah + 2 * band.to;
        const t = band.to - band.from;
        if (ow <= 2 * t or oh <= 2 * t) continue;
        try p.rect(box, ox, oy, ow, t, band.colour);
        try p.rect(box, ox, oy + oh - t, ow, t, band.colour);
        try p.rect(box, ox, oy + t, t, oh - 2 * t, band.colour);
        try p.rect(box, ox + ow - t, oy + t, t, oh - 2 * t, band.colour);
    }
}

/// The most groups of an `<svg>`'s elements in each other
/// (`box_mod.SvgItem.open`) drawn as groups; past them, as none.
pub const most_svg_groups = 32;

/// What an `<svg>` that holds drawn `<foreignObject>`s draws, its
/// border box at (`x`, `y`), one after the other in SVG's order
/// (`Box.svg_items`, since 1.59), as Chrome 158 paints them: each
/// stretch of its graphics where and as its picture is drawn
/// (`pictureIn`) - its elements as their own `visibility` says -, each
/// foreignObject over what is before it (`foreignOf`), and around
/// them the group effects of the elements that hold them -
/// `opacity`, `mix-blend-mode`, `isolation` -, each a group as a
/// box's is: laid down as one, what blends in it blending with what
/// it holds alone.
pub fn svgItems(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    // The groups open, the innermost last: how far blending had come
    // in each as it was opened, null where none was.
    var open: [most_svg_groups]?u32 = undefined;
    var depth: usize = 0;
    var past: usize = 0;
    for (box.svg_items) |item| switch (item) {
        .slice => |shown| try p.pictureIn(box, shown, x, y),
        .foreign => |fo| try p.foreignOf(box, fo, x, y),
        .open => |g| {
            if (depth == most_svg_groups) {
                past += 1;
                continue;
            }
            open[depth] = try p.openSvgGroup(box, g, x, y);
            depth += 1;
        },
        .close => {
            if (past > 0) {
                past -= 1;
            } else if (depth > 0) {
                depth -= 1;
                try p.closeSvgGroup(box, open[depth]);
            }
        },
    };
    while (depth > 0) {
        depth -= 1;
        try p.closeSvgGroup(box, open[depth]);
    }
}

/// A group of an `<svg>`'s element `g` around what the svg draws of
/// it (`SvgItem.open`), opened where it does something: less opaque,
/// blended, isolated - not a foreignObject's own group, whose box
/// has those -; filtered, its filter list run over all it holds as
/// Chrome 158 runs it, in the element's user space through the
/// svg's matrices (`svgFiltersOf`, since 1.61); clipped, masked, or
/// cut by its filter's region, by its coverage picture's alpha, the
/// svg's content box its place as its slices'. How far blending has
/// come within it, where it was opened; null.
pub fn openSvgGroup(p: *Painter, box: *const Box, g: box_mod.SvgGroup, x: i32, y: i32) Error!?u32 {
    if (p.coverage != null) return null;
    const store = p.fx orelse return null;
    const st = g.style;
    const own = !g.foreign_object;
    const opacity = if (own) std.math.clamp(st.box.opacity, 0, 1) else 1;
    const blend = if (own) blendOf(st.box.mix_blend_mode) else vector.BLEND_NORMAL;
    const isolated = own and st.box.isolation == .isolate;
    const gx = fx_mod.pixels(x) * seam.unit;
    const gy = fx_mod.pixels(y) * seam.unit;
    const cx = x +| box.border[left] +| box.padding[left];
    const cy = y +| box.border[top] +| box.padding[top];
    const w = box.contentWidth();
    const h = box.contentHeight();
    var masks = [2]u32{ 0, 0 };
    if (g.coverage) |cover| if (p.pictures) |pictures| {
        const start: u32 = @intCast(store.masks.len);
        var layer = fx_mod.MaskLayer{ .tiles = .{ .x = toPx(cx -| gx), .y = toPx(cy -| gy) } };
        if (w > 0 and h > 0) {
            layer.tiles.picture = pictures.in(cover, w, h);
            layer.tiles.width = toPx(w);
            layer.tiles.height = toPx(h);
        } else layer.none = true;
        try store.masks.append(p.memory, layer);
        masks = .{ start, 1 };
    };
    const filters = if (g.filter) try p.svgFiltersOf(store, box, g, cx -| gx, cy -| gy) else [2]u32{ 0, 0 };
    if (opacity >= 1 and blend == vector.BLEND_NORMAL and !isolated and masks[1] == 0 and filters[1] == 0) return null;
    if (blend != vector.BLEND_NORMAL) {
        store.backdrops = true;
        store.blending += 1;
    }
    const index = try store.add(p.memory, .{ .group = .{ .opacity = opacity, .blend = blend, .masks = masks, .filters = filters } });
    try p.add(.{ .kind = .group, .box = box, .x = gx, .y = gy, .width = box.width, .height = box.height, .effect = index });
    return store.blending;
}

/// The `filter` list of an `<svg>`'s element `g` the page runs
/// (`SvgGroup.filter`) kept in the store: where it starts, and how
/// many. A `<filter>` as its primitives (`svg_filter.build`) in the
/// element's user space - its user units into the group's pixels,
/// the svg's content box (`ox`, `oy`) from its corner -, its region
/// cut to what the svg's content box shows and what its primitives
/// read from around that (`fx.graphReach`); a function's lengths
/// stretched and turned as that space does them.
pub fn svgFiltersOf(p: *Painter, store: *fx_mod.Store, svg: *const Box, g: box_mod.SvgGroup, ox: i32, oy: i32) Error![2]u32 {
    const st = g.style;
    // As the css.library that made it lays it out (since 1.79).
    const list = css_lists.Filters.of(st.box.filters orelse return .{ 0, 0 }, st.box.filter_count, p.filter_base);
    const fo = g.foreign orelse return .{ 0, 0 };
    const f = fo.foreign orelse return .{ 0, 0 };
    const root = svg.node orelse return .{ 0, 0 };
    const fo_node = fo.node orelse return .{ 0, 0 };
    const content_size = [2]f32{ toPx(svg.contentWidth()), toPx(svg.contentHeight()) };
    const user = svg_space.userSpace(root, f.chain, g.depth, fo_node, st, content_size, svg.zoom, f.geometry);
    const at = [2]f32{ toPx(ox), toPx(oy) };
    const matrix = vector.Matrix.translate(at[0], at[1]).then(user.matrix);
    // What of the region can show: the content box, where the svg
    // cuts off what it draws.
    const o = box_mod.usedOverflow(svg.style.box.overflow_x, svg.style.box.overflow_y);
    const shown: ?[4]f32 = if (o[0] != .visible and o[1] != .visible) .{ at[0], at[1], content_size[0], content_size[1] } else null;
    const scale = @sqrt(@abs(matrix.a * matrix.d - matrix.b * matrix.c));
    const top_node = inline_svg.topOf(root);
    const start: u32 = @intCast(store.filters.len);
    // What the next `<filter>` of the list reads is tainted - made from
    // `currentcolor` - as Chrome has it (since 1.74).
    var tainted = false;
    for (0..list.len) |i| {
        const one = list.at(i);
        if (one.kind == .drop_shadow and (one.colour.current or one.colour.via_current)) tainted = true;
        if (one.kind == .url) {
            const filter = svg_filter.filterNamedAt(p.svg_ids, top_node, one.url, one.base) orelse {
                store.filters.len = start;
                return .{ 0, 0 };
            };
            var made = try svg_filter.build(p.memory, store, filter, .{
                .space = matrix,
                .viewport = user.viewport,
                .box = if (g.foreign_object) user.box else null,
                .colour = st.text.color.argb,
                .styles = g.styled,
                .tainted = tainted,
            });
            tainted = made.tainted;
            // What it reads past the box shown, clear, kept.
            if (shown) |s| {
                const r = fx_mod.graphReach(store, made);
                made.region = cutTo(made.region, .{ s[0] - r, s[1] - r, s[2] + 2 * r, s[3] + 2 * r });
            }
            try store.filters.append(p.memory, made);
            continue;
        }
        try store.filters.append(p.memory, .{
            .kind = one.kind,
            .amount = one.amount,
            .dx = matrix.a * one.x + matrix.c * one.y,
            .dy = matrix.b * one.x + matrix.d * one.y,
            .deviation = (if (one.kind == .drop_shadow) one.blur else one.amount) * (if (one.kind == .blur or one.kind == .drop_shadow) scale else 1),
            .colour = colourOf(st, one.colour),
        });
    }
    return .{ start, @intCast(list.len) };
}

/// A group `openSvgGroup` opened, ended: what blends in it has
/// blended with what it holds alone.
pub fn closeSvgGroup(p: *Painter, box: *const Box, own: ?u32) Error!void {
    const was = own orelse return;
    try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    p.fx.?.blending = was;
}

/// A drawn `<foreignObject>`'s `clip-path` shape `so` on its
/// `view-box` (`clipPathOf`), its border box's corner at (`x`, `y`):
/// laid on a box of no edges the size of its svg's viewport
/// (`foreignViewBox`); null where there is none. Apart from
/// `clipPathOf`, whose frame - `openGroup`'s, on the painter's walk -
/// does not hold its copy of the box.
pub noinline fn foreignViewShape(p: *Painter, box: *const Box, so: css.ShapeOutside, x: i32, y: i32) ?*shape_mod.Shape {
    const r = foreignViewBox(box) orelse return null;
    var ref = box.*;
    ref.width = r.width;
    ref.height = r.height;
    ref.margin = .{ 0, 0, 0, 0 };
    ref.border = .{ 0, 0, 0, 0 };
    ref.padding = .{ 0, 0, 0, 0 };
    return shape_mod.shapeOf(p.layout, &ref, so, .border_box, x +| r.x, y +| r.y);
}

/// A drawn `<foreignObject>`'s nearest viewport, from its border
/// box's corner, in 64ths of its own pixels: its user units moved by
/// its `x` and `y` (`svg_space.userSpace`); null where it is none.
/// Apart from its callers, whose frames do not hold the matrices.
pub noinline fn foreignViewBox(box: *const Box) ?Area {
    const f = box.foreign orelse return null;
    const root = f.svg.node orelse return null;
    const node = box.node orelse return null;
    const size = [2]f32{ toPx(f.svg.contentWidth()), toPx(f.svg.contentHeight()) };
    const user = svg_space.userSpace(root, f.chain, f.chain.len, node, box.style, size, f.svg.zoom, f.geometry);
    const own = user.box orelse return null;
    return .{ .x = unitsOf(-own[0]), .y = unitsOf(-own[1]), .width = unitsOf(user.viewport[0]), .height = unitsOf(user.viewport[1]) };
}

/// A rectangle - x, y, width, height - cut to another; of no size
/// where they do not meet.
pub fn cutTo(r: [4]f32, to: [4]f32) [4]f32 {
    const x0 = @max(r[0], to[0]);
    const y0 = @max(r[1], to[1]);
    const x1 = @min(r[0] + r[2], to[0] + to[2]);
    const y1 = @min(r[1] + r[3], to[1] + to[3]);
    return .{ x0, y0, @max(x1 - x0, 0), @max(y1 - y0, 0) };
}

/// The most nested `<svg>` viewports a drawn `<foreignObject>` is cut
/// off at; past them, at no more.
pub const most_foreign_clips = 16;

/// A drawn `<foreignObject>` `fo` of an `<svg>` - the svg's border
/// box at (`x`, `y`) - where SVG's order has it (`svgItems`, since
/// 1.59), as Chrome 158 paints one: as one stacking context, all it
/// holds with it whatever its `z-index`; at the svg's content box's
/// corner and from there through its matrix (`Foreign.matrix`) - a
/// matrix that moves it alone at the place it moves it to, its edges
/// on whole pixels as an HTML box's are; any other on a layer laid
/// down through it, not snapped -; within the svg's content box
/// unless the svg's `overflow` lets what it holds show past it,
/// within each nested `<svg>` viewport that cuts it off
/// (`Foreign.clips`, a turned one as a polygon), and within its own
/// box as its `overflow` says (`context`). Its group its own
/// style's - opacity, filter, blend, clip path, mask - and the
/// matrix. What is in it found at a point within all of those,
/// through the matrix (`Link.transform`).
pub fn foreignOf(p: *Painter, svg: *const Box, fo: *const Box, x: i32, y: i32) Error!void {
    const f = fo.foreign orelse return;
    // A background clipped to the text shows through a box's own
    // text, not what an svg draws.
    if (p.coverage != null) return;
    const cx = x +| fo.x;
    const cy = y +| fo.y;
    const m = f.matrix;
    const moves = m.a == 1 and m.b == 0 and m.c == 0 and m.d == 1;
    const at = if (moves) [2]i32{ cx +| unitsOf(m.e), cy +| unitsOf(m.f) } else [2]i32{ cx, cy };
    // Found within the links open where it is painted, and those of
    // the layer painted whole it is in.
    const around = p.context_links.len;
    defer p.context_links.len = around;
    try p.context_links.appendSlice(p.memory, p.layer_chain);
    try p.context_links.appendSlice(p.memory, p.open_links.items());
    var opened: [most_foreign_clips + 2]Link = undefined;
    var n: usize = 0;
    // The svg's content box, where its `overflow` cuts off what it
    // holds - rounded where its corners are.
    const o = box_mod.usedOverflow(svg.style.box.overflow_x, svg.style.box.overflow_y);
    if (o[0] != .visible or o[1] != .visible) {
        const far = std.math.maxInt(i32) / 4;
        var a = Area{ .x = cx, .y = cy, .width = svg.contentWidth(), .height = svg.contentHeight() };
        if (o[0] == .visible) {
            a.x = -far;
            a.width = 2 * far;
        }
        if (o[1] == .visible) {
            a.y = -far;
            a.height = 2 * far;
        }
        opened[n] = .{ .box = svg, .kind = .clip, .area = a };
        n += 1;
        if (try p.roundedClip(svg, x, y, .content_box)) |link| {
            opened[n] = link;
            n += 1;
        }
    }
    for (f.clips[0..@min(f.clips.len, most_foreign_clips)]) |c| {
        if (try p.viewportLink(svg, c, cx, cy)) |link| {
            opened[n] = link;
            n += 1;
        }
    }
    for (opened[0..n]) |link| try p.openLink(link);
    try p.context_links.appendSlice(p.memory, opened[0..n]);
    // Its matrix from its group's corner, a whole pixel, not its
    // own: moved by the fraction between.
    var placed = Placed{};
    if (!moves) {
        const dx = toPx(cx -| fx_mod.pixels(cx) *| seam.unit);
        const dy = toPx(cy -| fx_mod.pixels(cy) *| seam.unit);
        placed.matrix = vector.Matrix.translate(dx, dy).then(m).then(vector.Matrix.translate(-dx, -dy));
    }
    const mark = p.list.len;
    const before = p.blending();
    const group = try p.openGroup(fo, at[0], at[1], false, placed);
    if (group) |index| try p.turnLink(fo, at[0], at[1], index);
    try p.unit(fo, at[0], at[1], null, &.{});
    const own = p.blending();
    {
        const was_chain = p.layer_chain;
        defer p.layer_chain = was_chain;
        p.layer_chain = &.{};
        try p.context(fo, at[0], at[1], null);
    }
    // Its own group bounds what blends within it.
    if (group != null) {
        try p.add(.{ .kind = .ungroup, .box = fo, .x = 0, .y = 0 });
        p.fx.?.blending = own;
    } else try p.isolate(fo, at[0], at[1], mark, before, before);
    var k = n;
    while (k > 0) {
        k -= 1;
        try p.closeLink(opened[k]);
    }
}

/// A nested `<svg>`'s viewport that cuts a drawn `<foreignObject>`
/// off (`box_mod.SvgClip`), the outer svg's content box at (`cx`,
/// `cy`), as a link: a clip where its matrix keeps it square to the
/// page - turned by quarters, or not at all -, else the polygon of
/// its turned corners the effects' group it opens is cut to, from
/// that group's corner (`shape`); null for that without effects.
pub fn viewportLink(p: *Painter, svg: *const Box, c: box_mod.SvgClip, cx: i32, cy: i32) Error!?Link {
    const m = c.matrix;
    const r = c.rect;
    const corners = [4][2]f32{ .{ r[0], r[1] }, .{ r[0] + r[2], r[1] }, .{ r[0] + r[2], r[1] + r[3] }, .{ r[0], r[1] + r[3] } };
    var turned: [4][2]f32 = undefined;
    var lo = [2]f32{ std.math.inf(f32), std.math.inf(f32) };
    var hi = [2]f32{ -std.math.inf(f32), -std.math.inf(f32) };
    for (corners, &turned) |q, *t| {
        const a = m.apply(.{ .x = q[0], .y = q[1] });
        t.* = .{ a.x, a.y };
        lo = .{ @min(lo[0], a.x), @min(lo[1], a.y) };
        hi = .{ @max(hi[0], a.x), @max(hi[1], a.y) };
    }
    if ((m.b == 0 and m.c == 0) or (m.a == 0 and m.d == 0)) {
        const x0 = cx +| unitsOf(lo[0]);
        const y0 = cy +| unitsOf(lo[1]);
        return .{ .box = svg, .kind = .clip, .area = .{ .x = x0, .y = y0, .width = @max(0, (cx +| unitsOf(hi[0])) -| x0), .height = @max(0, (cy +| unitsOf(hi[1])) -| y0) } };
    }
    const store = p.fx orelse return null;
    const gx = fx_mod.pixels(cx) *| seam.unit;
    const gy = fx_mod.pixels(cy) *| seam.unit;
    const ox = toPx(cx -| gx);
    const oy = toPx(cy -| gy);
    const start: u32 = @intCast(store.points.len);
    for (turned) |t| try store.points.append(p.memory, .{ t[0] + ox, t[1] + oy });
    const index = try store.add(p.memory, .{ .group = .{ .clip_path = .{
        .kind = .polygon,
        .points = .{ start, 4 },
        .bounds = .{ lo[0] + ox, lo[1] + oy, hi[0] - lo[0], hi[1] - lo[1] },
    } } });
    return .{ .box = svg, .kind = .shape, .area = .{ .x = gx, .y = gy, .width = svg.width, .height = svg.height }, .effect = index };
}

/// A replaced box's picture `shown` in its content box, as
/// `replacedContent` places it; a film's as a `film` item.
pub fn pictureIn(p: *Painter, box: *const Box, shown: *const pictures_mod.Picture, x: i32, y: i32) Error!void {
    const w = box.contentWidth();
    const h = box.contentHeight();
    if (w <= 0 or h <= 0) return;
    const cx = x +| box.border[left] +| box.padding[left];
    const cy = y +| box.border[top] +| box.padding[top];
    const st = box.style;
    const e = st.effects;
    var size = [2]i32{ w, h };
    const as_file = e.image_orientation_none;
    const n = shown.naturalAt(as_file, box.density / box.zoom);
    // The part `object-view-box` shows fitted and placed as the whole
    // picture is without one (since 1.77).
    const view = if (box.view_box) pictures_mod.viewBox(e.object_view_box, .{ n.width, n.height }, &p.layout.styler) else null;
    const nw = if (view) |v| v[2] else n.width;
    const nh = if (view) |v| v[3] else n.height;
    if (nw > 0 and nh > 0) {
        const natural = [2]i32{ nw, nh };
        const sx = @as(f64, @floatFromInt(w)) / @as(f64, @floatFromInt(nw));
        const sy = @as(f64, @floatFromInt(h)) / @as(f64, @floatFromInt(nh));
        const contain = [2]i32{ scaled(nw, @min(sx, sy)), scaled(nh, @min(sx, sy)) };
        const cover = [2]i32{ scaled(nw, @max(sx, sy)), scaled(nh, @max(sx, sy)) };
        size = switch (e.object_fit) {
            .fill => size,
            .contain => contain,
            .cover => cover,
            .none => natural,
            // The smaller of `none` and the other.
            .scale_down => if (nw <= contain[0]) natural else contain,
            .cover_scale_down => if (nw <= cover[0]) natural else cover,
        };
    } else {
        // A side or the ratio missing (a drawn picture's): CSS Images
        // 4's default sizing, the content box the default size.
        const room = [2]i32{ w, h };
        const contain = if (n.ratio) |r| pictures_mod.fitted(r, room, false) else room;
        const cover = if (n.ratio) |r| pictures_mod.fitted(r, room, true) else room;
        const natural = pictures_mod.concrete(n, null, null, room);
        size = switch (e.object_fit) {
            .fill => size,
            .contain => contain,
            .cover => cover,
            .none => natural,
            .scale_down => if (natural[0] <= contain[0]) natural else contain,
            .cover_scale_down => if (natural[0] <= cover[0]) natural else cover,
        };
    }
    var px = cx +| p.layout.length(e.object_position.x, w -| size[0]);
    var py = cy +| p.layout.length(e.object_position.y, h -| size[1]);
    // The whole picture drawn around its view box, scaled as it is.
    if (view) |v| {
        const sx = @as(f64, @floatFromInt(size[0])) / @as(f64, @floatFromInt(v[2]));
        const sy = @as(f64, @floatFromInt(size[1])) / @as(f64, @floatFromInt(v[3]));
        px -|= signedScaled(v[0], sx);
        py -|= signedScaled(v[1], sy);
        size = .{ scaled(n.width, sx), scaled(n.height, sy) };
    }
    // Only an `<img>`, a `<video>`, a `<canvas>` and an `<svg>` let
    // `overflow` show their picture past their content box; any other
    // - an image button, an `<object>`, an `<embed>`, an element whose
    // `content` is a picture - is always cut off at it, as Chrome 159's
    // replaced elements that do not respect CSS overflow are (since
    // html.library 1.77).
    const respects = if (box.node) |node| node.space == tree.NS_SVG or tree.isHtml(node, .img) or tree.isHtml(node, .video) or tree.isHtml(node, .canvas) else false;
    const o = if (respects) box_mod.usedOverflow(st.box.overflow_x, st.box.overflow_y) else [2]css.Overflow{ .hidden, .hidden };
    const beyond = px < cx or py < cy or px +| size[0] > cx +| w or py +| size[1] > cy +| h;
    // Cut off where it reaches past what `overflow` lets it.
    var clipped = false;
    var cut: ?Area = null;
    if (beyond and (o[0] != .visible or o[1] != .visible)) {
        var from = Area{ .x = cx, .y = cy, .width = w, .height = h };
        if (o[0] == .clip and o[1] == .clip) {
            const lay = st.layout;
            const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
            from = own.inner(box, all_sides, lay.overflow_clip_margin_box);
            const grow = seam.fromPx(lay.overflow_clip_margin);
            from = .{ .x = from.x -| grow, .y = from.y -| grow, .width = from.width +| 2 *| grow, .height = from.height +| 2 *| grow };
        }
        // `hidden`, `scroll` and `auto` cut it off at its content box
        // as well, with no bars.
        const far = std.math.maxInt(i32) / 4;
        if (o[0] == .visible) {
            from.x = -far;
            from.width = 2 * far;
        }
        if (o[1] == .visible) {
            from.y = -far;
            from.height = 2 * far;
        }
        try p.pushClip(box, from);
        clipped = true;
        cut = from;
    }
    // Where it is cut off, what shows of it alone drawn, as Blink's
    // `ImagePainter` draws the part of a picture within its content
    // box: nothing past it mixed in at its edges (since 1.79).
    const shows: ?Shown = if (cut) |c| shownOf(snappedArea(.{ .x = px, .y = py, .width = size[0], .height = size[1] }), c) else null;
    // Within its rounded corners, where it is cut off at all.
    var rounded = false;
    if (try p.roundedClip(box, x, y, .content_box)) |link| {
        try p.openLink(link);
        rounded = true;
    }
    try p.add(.{
        .kind = if (shown.film) .film else .picture,
        .box = box,
        .x = px,
        .y = py,
        .width = size[0],
        .height = size[1],
        .picture = if (shown.film) shown.handle else if (p.pictures) |pictures| pictures.in(shown, size[0], size[1]) else shown.handle,
        .smooth = smoothOf(st),
        .turn = shown.turnAs(as_file),
        .source = if (shows) |s| s.source else .{ 0, 0, 1, 1 },
        .tile = if (shows) |s| s.tile else .{},
    });
    if (rounded) try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    if (clipped) try p.popClip(box);
}

/// What shows of a picture drawn onto `whole` within `within`: that
/// part as shares of it (`Item.source`), and where it is (its `tile`).
pub const Shown = struct { source: [4]f32, tile: paint.Tile };

/// What shows of a picture drawn onto `whole` within `within`; null
/// where all of it or none of it does.
pub fn shownOf(whole: Area, within: Area) ?Shown {
    if (whole.width <= 0 or whole.height <= 0) return null;
    const x0 = @max(whole.x, within.x);
    const y0 = @max(whole.y, within.y);
    const x1 = @min(whole.x +| whole.width, within.x +| within.width);
    const y1 = @min(whole.y +| whole.height, within.y +| within.height);
    if (x1 <= x0 or y1 <= y0) return null;
    if (x0 == whole.x and y0 == whole.y and x1 == whole.x +| whole.width and y1 == whole.y +| whole.height) return null;
    const w: f32 = @floatFromInt(whole.width);
    const h: f32 = @floatFromInt(whole.height);
    return .{
        .source = .{ @as(f32, @floatFromInt(x0 - whole.x)) / w, @as(f32, @floatFromInt(y0 - whole.y)) / h, @as(f32, @floatFromInt(x1 - whole.x)) / w, @as(f32, @floatFromInt(y1 - whole.y)) / h },
        .tile = .{ .x = x0, .y = y0, .width = x1 - x0, .height = y1 - y0 },
    };
}

/// Whether a picture is mixed as it is scaled, or each pixel kept whole
/// (`image-rendering`).
pub fn smoothOf(style: *const css.Style) bool {
    return switch (style.painting.image_rendering) {
        .pixelated, .crisp_edges, .optimizespeed => false,
        else => true,
    };
}

/// `v`, of either sign, scaled by `scale`, to the nearest 64th.
fn signedScaled(v: i32, scale: f64) i32 {
    const most: f64 = std.math.maxInt(i32) / 2;
    return @intFromFloat(std.math.clamp(@round(@as(f64, @floatFromInt(v)) * scale), -most, most));
}

/// `side` scaled by `scale`, to the nearest 64th.
pub fn scaled(side: i32, scale: f64) i32 {
    const v = @round(@as(f64, @floatFromInt(side)) * scale);
    return @intFromFloat(@max(0, @min(v, std.math.maxInt(i32) / 2)));
}

/// `side` scaled as `to` is to `from`: a side by the picture's ratio;
/// no less than a pixel where the side was a pixel or more (Blink's).
pub fn byRatio(side: i32, to: i32, from: i32) i32 {
    if (from <= 0) return side;
    const v: i32 = @intCast(@divTrunc(@as(i64, side) * to, from));
    return if (side >= seam.unit and v < seam.unit) seam.unit else v;
}

/// vector's `BLEND_*` for a CSS blend mode; `plus-darker`, which it has
/// none of, as normal.
pub fn blendOf(mode: css.BlendMode) u32 {
    return switch (mode) {
        .plus_darker => vector.BLEND_NORMAL,
        .plus_lighter => vector.BLEND_PLUS_LIGHTER,
        else => |m| @intFromEnum(m),
    };
}

/// Where the copies of a background's picture go along one side, the
/// room from `start` `length` long and the picture `tile` long: the
/// place of one and the step to the next, 0 where there is no other.
/// `offset` is where `background-position` puts it in the room.
/// Whether a transform is given a box or a box it is in - one that
/// changes nothing too, and one `will-change` names, as Blink has it.
pub fn underTransform(box: *const Box) bool {
    var at: ?*const Box = box;
    while (at) |b| : (at = b.parent) {
        const e = b.style.effects;
        if (b.style.box.transform_count > 0 or !e.translate.none or !e.rotate.none or !e.scale.none or e.offset_path.kind != .none) return true;
        if (b.style.layout.will_change.names) |names| {
            var words = mem.tokenizeAny(u8, mem.span(names), " ,\t\n");
            while (words.next()) |word| {
                for ([_][]const u8{ "transform", "translate", "rotate", "scale" }) |name| {
                    if (std.ascii.eqlIgnoreCase(word, name)) return true;
                }
            }
        }
    }
    return false;
}

/// `v`, in 64ths, at the nearest whole pixel, the half up.
/// Pixels in 64ths, the nearest, held within 32 bits (since 1.59).
pub fn unitsOf(px: f32) i32 {
    return seam.clampUnits(@round(@as(f64, px) * seam.unit));
}

/// An area with its edges on the whole pixels they round to.
pub fn snappedArea(a: Area) Area {
    const x = snapped(a.x);
    const y = snapped(a.y);
    return .{ .x = x, .y = y, .width = snapped(a.x + a.width) - x, .height = snapped(a.y + a.height) - y };
}

pub fn along(repeat: css.Repeat, start: i32, length: i32, tile: i32, offset: i32) [2]i32 {
    switch (repeat) {
        .repeat, .round => return .{ start + offset, tile },
        .no_repeat => return .{ start + offset, 0 },
        .space => {
            // As many as fit whole, the first at the start and the last
            // at the end, the gaps between them alike; one, placed by its
            // position, where two do not fit.
            const fit = @divTrunc(length, tile);
            if (fit < 2) return .{ start + offset, 0 };
            return .{ start, tile + @divTrunc(length - fit * tile, fit - 1) };
        },
    }
}
