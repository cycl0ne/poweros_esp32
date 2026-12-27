// SPDX-License-Identifier: MIT
//! What a laid-out page draws, in the order CSS paints it (CSS 2's
//! appendix E, the plan's §3.5 step 4): the display list.
//!
//! **The canvas** first: the root's background - the `body`'s, where
//! the root's is transparent and has no picture, which the body then
//! does not draw itself -, over the `Canvas` colour of the root's colour
//! scheme. **Then each flow root's content** in the order
//! of appendix E: the backgrounds and borders of its blocks, in the
//! order of the tree; then its lines, line by line - the backgrounds
//! and borders of the inline boxes' parts, the text, the lines its
//! decorations draw under, over and through it -, an inline block
//! painted whole where it stands, as if it were a flow root of its own.
//! A list item's marker is drawn beside its first line. A replaced
//! box's picture is drawn where a block's lines would be (appendix E's
//! 7.2.1), over its background and borders, sized and placed in its
//! content box by `object-fit` and `object-position`.
//!
//! **A background** (CSS Backgrounds 3) is its colour, clipped as its
//! bottom layer is, then its pictures from the bottom layer up, then the
//! borders over them. Each picture is sized by `background-size` in the
//! box `background-origin` names - the viewport for one `fixed` to it -,
//! placed there by `background-position`, repeated as
//! `background-repeat` says, and drawn only within the box
//! `background-clip` names; the canvas's within the whole canvas, placed
//! as the root's would be. An inline box's parts are painted as if they
//! were one box cut up (`box-decoration-break: slice`): its pictures
//! run on from one part into the next. A picture is found as its box is
//! painted, so one that no box shows is never fetched.
//!
//! **The effects** (row 8, `fx.zig`): a box with rounded corners has
//! its background and borders rounded, and what it cuts off cut off
//! round; a background's gradient is drawn as its picture would be; a
//! box's shadows go under its background (outside it) and over it
//! (inset), a text's under it, its decorations with it; outlines are
//! drawn after a stacking context's content and before its layers of
//! `z-index` 0 and up, as Chrome draws them. A stacking context less
//! opaque, transformed, filtered, filtering what is under it
//! (`backdrop-filter`), blended, isolated, clipped to a shape
//! (`clip-path`) or masked is a group, drawn by itself and laid down as
//! one - filtered, then cut, masked and faded, then transformed. A box
//! blends with what its stacking context holds alone (Compositing 1's
//! §3.2): one in which a box blends is made a group of its own after
//! its content is painted, the root's with the root's background but
//! not the canvas's ground. A block put out of an inline box (CSS 2's
//! 9.2.1.1) is painted as a layer of its own through the inline box's
//! opacity, filter and blend, as the inline box's parts are. Each is an
//! item that names its entry in the page's effects, which say what it
//! is in pixels from the item's place.
//!
//! Each item is at its place on the page, in 64ths of a pixel; what
//! draws it is html.library's `DrawPage` through graphics and vector,
//! or a host tool. A background `fixed` to the viewport is placed in it
//! as the page is at its top, one `local` to a box as `scroll`.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("../tree.zig");
const states = @import("../states.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const frameset_mod = @import("frameset.zig");
const pictures_mod = @import("pictures.zig");
const sources = @import("sources.zig");
const position = @import("position.zig");
const fx_mod = @import("fx.zig");
const space = @import("space.zig");
const fields = @import("fields.zig");
const line = @import("line.zig");
const forms_mod = @import("forms.zig");
const shape_mod = @import("shape.zig");
const motion = @import("motion.zig");
const emphasis = @import("emphasis.zig");
const ruby = @import("ruby.zig");
const math_marks = @import("math/marks.zig");
const math_paint = @import("math/paint.zig");
const columns_mod = @import("columns.zig");
const media_mod = @import("media.zig");
const cues_mod = @import("cues.zig");
const controls = @import("controls.zig");
const permission_mod = @import("permission.zig");
const svg_space = @import("svg_space.zig");
const svg_filter = @import("svg_filter.zig");
const inline_svg = @import("inline_svg.zig");
const justify = @import("justify.zig");
const utf8 = @import("sdk").utility.utf8;

const Box = box_mod.Box;
const Error = memory_mod.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

const paint_layers = @import("paint/layers.zig");
pub const Layers = paint_layers.Layers;
pub const AboveWalk = paint_layers.AboveWalk;
pub const MovingWalk = paint_layers.MovingWalk;
pub const boundToViewport = paint_layers.boundToViewport;
pub const draws = paint_layers.draws;
pub const most_groups = paint_layers.most_groups;
pub const rasterScales = paint_layers.rasterScales;
pub const zoomedItem = paint_layers.zoomedItem;
pub const partOf = paint_layers.partOf;
const meet = paint_layers.meet;
pub const layersOf = paint_layers.layersOf;
pub const LayersRoom = paint_layers.LayersRoom;
pub const shiftOf = paint_layers.shiftOf;
const paint_widgets = @import("paint/widgets.zig");
pub const BarParts = paint_widgets.BarParts;
pub const barParts = paint_widgets.barParts;
pub const thumbOf = paint_widgets.thumbOf;
pub const BarColours = paint_widgets.BarColours;
pub const barColours = paint_widgets.barColours;
pub const pressedColour = paint_widgets.pressedColour;
pub const drawBar = paint_widgets.drawBar;
pub const thumbRows = paint_widgets.thumbRows;
pub const BarPlaces = paint_widgets.BarPlaces;
pub const barPlaces = paint_widgets.barPlaces;
pub const usedResize = paint_widgets.usedResize;
pub const colourOf = paint_widgets.colourOf;
const paint_borders = @import("paint/borders.zig");
const Outline = paint_borders.Outline;
const ruleStroke = paint_borders.ruleStroke;
const itemOf = paint_borders.itemOf;
const paint_backgrounds = @import("paint/backgrounds.zig");
const paint_text = @import("paint/text.zig");
pub const EndMark = paint_text.EndMark;
pub const endMark = paint_text.endMark;
pub const culled = paint_text.culled;
pub const most_in_order = paint_text.most_in_order;
pub const visualOrder = paint_text.visualOrder;
pub const columnOrder = paint_text.columnOrder;
pub const spacingOf = paint_text.spacingOf;
const paint_decorations = @import("paint/decorations.zig");
const ColumnRun = paint_decorations.ColumnRun;
const DecoAt = paint_decorations.DecoAt;

pub const Kind = enum(u8) {
    /// A rectangle filled with `colour`.
    rect,
    /// A run of text: `text` in `font` from (`x`, `baseline`). Or,
    /// where it has `glyphs`, those glyphs of `font` by their numbers,
    /// the box of their ink `width` by `height` from (`x`, `y`): a
    /// MathML operator drawn stretched (since 1.53).
    text,
    /// A run of text's glyphs outlined (`-webkit-text-stroke`): as a
    /// `text` item lays them down, their outlines stroked `stroke` wide,
    /// half within and half without, in `colour`, the corners mitred.
    /// Before or after the `text` item of the run, as `paint-order`
    /// says.
    stroke,
    /// A picture, the picture seam's `picture`, scaled to fill `width`
    /// by `height` from (`x`, `y`); mixed as it is scaled where it is
    /// `smooth`, else each pixel the nearest of its own
    /// (`image-rendering: pixelated`).
    picture,
    /// A film's picture as it plays now (row 21, since 1.58): `picture`
    /// the media seam's film (`seam.Media`), its picture stretched to
    /// fill `width` by `height` from (`x`, `y`); nothing where it has
    /// none up yet.
    film,
    /// A background's picture: `picture` scaled to `tile`'s size, one
    /// copy at `tile`'s place and the others every `tile.step_x` across
    /// and `tile.step_y` down - none more that way where a step is 0 -,
    /// drawn within `width` by `height` from (`x`, `y`) and nowhere
    /// else; mixed as it is scaled where it is `smooth`.
    tiles,
    /// What follows, to the `unclip` that ends it, is drawn within
    /// `width` by `height` from (`x`, `y`) and nowhere else - and within
    /// the clips it is in already. Clips are in each other as deep as
    /// a page's boxes are.
    clip,
    /// The last `clip` not ended ends.
    unclip,
    /// What follows, to the `unshift` that ends it, is drawn moved: up
    /// and to the left by as far as `box`, a scroll container, is
    /// scrolled (its `scroll`), read as it is drawn.
    scroll,
    /// Moved by as far as the viewport is scrolled: a box `fixed` to it
    /// stays where it is in it.
    fixed,
    /// Moved as `box`, positioned `sticky`, is held in its scroll
    /// container as that is scrolled (`position.stickyOffset`).
    sticky,
    /// The last `scroll`, `fixed` or `sticky` not ended ends.
    unshift,
    /// A scroll bar's arrows and thumb, in `colour` - the one pressed in
    /// its pressed colour (`pressedColour`) -: `x`, `y`, `width` and
    /// `height` the bar, `box` its scroll container, `vertical` which of
    /// its bars; the thumb put on the track as far along as the box is
    /// scrolled, as the box is when drawn (`barParts`, `drawBar`).
    thumb,
    /// What the page's effects (`fx`) hold at `effect`: a box's rounded
    /// background or border, its shadow, a background's gradient. Its
    /// places are in pixels from (`x`, `y`) - each a whole pixel -, and
    /// it draws within `width` by `height` from there and nowhere else.
    effect,
    /// What follows, to the `ungroup` that ends it, is drawn by itself,
    /// then laid down as the effects' group at `effect` says: less
    /// opaque, transformed. Its places are in pixels from (`x`, `y`),
    /// `box`'s border box's corner, a whole pixel; `width` by `height`
    /// is the border box.
    group,
    /// The last `group` not ended ends.
    ungroup,
};

/// A background picture's copies, in 64ths of a pixel.
pub const Tile = struct {
    x: i32 = 0,
    y: i32 = 0,
    width: i32 = 0,
    height: i32 = 0,
    step_x: i32 = 0,
    step_y: i32 = 0,
};

pub const Item = struct {
    kind: Kind,
    /// The box it is of.
    box: *const Box,
    x: i32,
    y: i32,
    width: i32 = 0,
    height: i32 = 0,
    /// 0xAARRGGBB.
    colour: u32 = 0,
    font: ?*anyopaque = null,
    text: []const u8 = "",
    baseline: i32 = 0,
    spacing: seam.Spacing = .{},
    picture: ?*anyopaque = null,
    smooth: bool = true,
    /// How the picture's pixels are turned as they are drawn, Exif's 1
    /// to 8 (`image-orientation: none` turning them back to the file's);
    /// 1 not at all.
    turn: u8 = 1,
    tile: Tile = .{},
    /// The part of the picture each copy of `tiles` is made of: left,
    /// top, right and bottom as shares of its width and height, as
    /// turned - a slice of a `border-image`, what shows of a background
    /// drawn once (since 1.79); the whole of it otherwise. Of a
    /// `picture`, what shows of it where it is cut off (since 1.79),
    /// drawn onto `tile` (`partOf`).
    source: [4]f32 = .{ 0, 0, 1, 1 },
    /// A run of a page's text: the lines it is on, and the fragment of
    /// them it draws - what a mark (`MarkPage`) is found in. Null for a
    /// marker's.
    lines: ?*const box_mod.Lines = null,
    fragment: u32 = 0,
    /// A thumb's bar is the vertical one; a `rect`'s `pieces` run down
    /// it.
    vertical: bool = false,
    /// A text read from right to left: drawn so, from its right end,
    /// and its places counted from there.
    rtl: bool = false,
    /// A text whose first letter joins the letter before it, whose last
    /// the one after it, in the block's text (`Fragment.join_before`):
    /// drawn with a zero width joiner on that side, which takes no room
    /// (since 1.57).
    join_before: bool = false,
    join_after: bool = false,
    /// How many bytes of the block's text (`lines`) before the text and
    /// after it it is shaped with (`Fragment.around_before`): a side
    /// shaped so needs no joiner (since 1.57).
    around_before: u8 = 0,
    around_after: u8 = 0,
    /// An `effect`'s or a `group`'s entry in the page's effects.
    effect: u32 = 0,
    /// Drawn past its box, as a shadow is: the page reaches no further
    /// for it (CSS Overflow 3's ink overflow).
    ink: bool = false,
    /// A `stroke`'s width, in 64ths of a pixel.
    stroke: i32 = 0,
    /// A `text` item's glyphs by their numbers (`Kind.text`): a MathML
    /// box's glyph marks (`math/marks.zig`, since 1.53), each glyph's
    /// origin - the left end of its baseline - its place from
    /// `glyph_origin`, which is from (`x`, `y`), in 64ths. Empty for a
    /// run of text.
    glyphs: []const math_marks.Glyph = &.{},
    glyph_origin: [2]i32 = .{ 0, 0 },
    /// A `text` or `stroke` set down a column of vertical text (row 17's
    /// part C2, since html.library 1.29): the `seam.Orientation` its
    /// glyphs stand in, as graphics.library 0.65's `TEXTORIENT_` values;
    /// 0 for one across. Its `x` and `width` are the strip it takes
    /// across the column, `y` and `height` where it runs down it, and
    /// `baseline` is the x of the line its glyphs stand on - the column's
    /// middle line, or for a sideways one the turned baseline -, moved
    /// as `x` is. It is set from its top down - from its bottom up where
    /// it is read from right to left (`rtl`), or in `sideways-lr`
    /// (`.sideways_left`) and not read from right to left
    /// (`columnPoint`).
    column: u8 = 0,
    /// A `rect` drawn only in pieces of it: a text decoration's line
    /// cut for the ink of its text (`text-decoration-skip-ink`, since
    /// 1.73) - the effects' pieces (`fx.Store.pieces`) from
    /// `pieces[0]`, `pieces[1]` of them, from `x` across - from `y`
    /// down where it is `vertical` -, in 64ths. All of it for none.
    pieces: [2]u32 = .{ 0, 0 },
};

/// The pieces a `rect` is drawn in (`Item.pieces`), from its `x` - its
/// `y` where it is `vertical` -: none where it is drawn whole.
pub fn piecesOf(store: *const fx_mod.Store, item: *const Item) []const [2]i32 {
    if (item.kind != .rect) return &.{};
    return store.piecesOf(item.pieces);
}

/// Where a text set down a column (`Item.column`) begins: the point
/// graphics.library 0.65 draws it from with `RPTAG_TextOrientation` -
/// on its middle line or turned baseline, at its top, or at its bottom
/// where it is drawn up from there.
pub fn columnPoint(item: *const Item) [2]i32 {
    const up = (item.column == @intFromEnum(seam.Orientation.sideways_left)) != item.rtl;
    return .{ item.baseline, if (up) item.y +| item.height else item.y };
}

/// Where a frame's box is painted (`Painter.frames`, since 1.75): the
/// place in the list its page's items go, the box, and its content's
/// corner on the page, in 64ths - what `nested.splice` paints its page
/// at once the page it is in is painted.
pub const FramePending = struct { at: usize, box: *const Box, x: i32, y: i32 };

/// The caret in a text field (`Painter.caret`): the field, where the
/// caret and the other end of what is marked are in what it shows, in
/// bytes, and the colour that marks.
pub const Caret = struct {
    node: *const tree.Node,
    at: u32,
    anchor: u32,
    highlight: u32,
};

/// How deep the shifts of a page's boxes are kept in each other.
pub const most_shifts = 64;

/// How far what a display list draws is moved as it is drawn, by the
/// `scroll`, `fixed` and `sticky` items open: in 64ths, down and to the
/// right. `viewport` is how far the viewport is scrolled, and how wide
/// and high it is.
pub const Shifts = struct {
    stack: [most_shifts][2]i32 = undefined,
    depth: usize = 0,
    beyond: usize = 0,
    x: i32 = 0,
    y: i32 = 0,
    viewport: [4]i32 = .{ 0, 0, 0, 0 },

    /// An item taken: true where it opens or ends a shift.
    pub fn take(s: *Shifts, item: *const Item) bool {
        switch (item.kind) {
            .scroll, .fixed, .sticky => {
                if (s.depth == most_shifts) {
                    s.beyond += 1;
                    return true;
                }
                s.stack[s.depth] = .{ s.x, s.y };
                s.depth += 1;
                const d = shiftOf(item.kind, item.box, s.viewport);
                // What is fixed to the viewport is where it is in it,
                // whatever scrolls what it is drawn in.
                if (item.kind == .fixed) {
                    s.x = d[0];
                    s.y = d[1];
                } else {
                    s.x += d[0];
                    s.y += d[1];
                }
                return true;
            },
            .unshift => {
                if (s.beyond > 0) {
                    s.beyond -= 1;
                } else if (s.depth > 0) {
                    s.depth -= 1;
                    s.x = s.stack[s.depth][0];
                    s.y = s.stack[s.depth][1];
                }
                return true;
            },
            else => return false,
        }
    }
};

/// A rectangle on the page, in 64ths.
pub const Area = struct {
    x: i32,
    y: i32,
    width: i32,
    height: i32,

    /// The box `which` names, `a` being `box`'s border box, or a part of
    /// it that has the sides `sides`: less the borders there, and less
    /// the padding too for the content box.
    pub fn inner(a: Area, box: *const Box, sides: [4]bool, which: css.VisualBox) Area {
        if (which == .border_box) return a;
        var cut: [4]i32 = box.border;
        if (which == .content_box) {
            for (&cut, box.padding) |*c, pad| c.* += pad;
        }
        for (&cut, sides) |*c, has| {
            if (!has) c.* = 0;
        }
        return .{
            .x = a.x + cut[left],
            .y = a.y + cut[top],
            .width = a.width - cut[left] - cut[right],
            .height = a.height - cut[top] - cut[bottom],
        };
    }

    /// The box `which` names in a scroll container's content, `a` being
    /// what that takes (`scrolledArea`): less its padding for the content
    /// box, as it is for the others.
    pub fn scrolledInner(a: Area, box: *const Box, which: css.VisualBox) Area {
        if (which != .content_box) return a;
        const pad = box.padding;
        return .{ .x = a.x + pad[left], .y = a.y + pad[top], .width = a.width - pad[left] - pad[right], .height = a.height - pad[top] - pad[bottom] };
    }

    /// What two areas share; null where they share nothing.
    pub fn meet(a: Area, b: Area) ?Area {
        const l = @max(a.x, b.x);
        const t = @max(a.y, b.y);
        const r = @min(a.x + a.width, b.x + b.width);
        const bt = @min(a.y + a.height, b.y + b.height);
        if (r <= l or bt <= t) return null;
        return .{ .x = l, .y = t, .width = r - l, .height = bt - t };
    }
};

pub const all_sides = [4]bool{ true, true, true, true };

/// One of what a layer is painted within, outermost first: a box's
/// clip, a scroll container's scroll, the viewport's scroll a box
/// `fixed` keeps to, the offset of a box `sticky`.
pub const Link = struct {
    box: *const Box,
    /// `round`: within the rounded box of the effects' group `effect`,
    /// its places from `area`'s corner - a box's rounded corners cutting
    /// off what it holds (since 1.4). `transform`: through the transform
    /// of the effects' group `effect` - its matrix, the plane it is seen
    /// as, its place in a 3D rendering context -, which lays down what
    /// it holds from `area`'s corner, a whole pixel: what is in it is
    /// found where it is laid out, not where it is drawn (since 1.59;
    /// never opened in the list, where the group is). `shape`: within
    /// the polygon the effects' group `effect` is cut to (its
    /// `clip_path`), its corners from `area`'s corner - a nested
    /// `<svg>`'s viewport turned, cutting a `<foreignObject>` off (since
    /// 1.59).
    kind: enum(u8) { clip, scroll, fixed, sticky, round, transform, shape },
    area: Area = .{ .x = 0, .y = 0, .width = 0, .height = 0 },
    effect: u32 = 0,
    /// A `clip` of a box positioned absolutely (`clipRectArea`, 1.72): it
    /// cuts off every box inside it, those positioned absolutely or fixed
    /// whose containing block is outside it too, as Chrome 159's does -
    /// unlike what an overflow cuts off -, and makes no stacking context.
    css_clip: bool = false,
};

/// A band of a multi-column container `m`'s flow down the page painted
/// (`Painter.span`), from `from` to `to` down the page, its flow moved
/// `dy` down there: where a box broken across the columns that clones
/// its decorations (`box-decoration-break: clone`) has them again, and
/// one broken before its block-end border and padding is not where it
/// is none of itself (`box.Gap`) - since 1.56.
const Span = struct { from: i32, to: i32, m: *const box_mod.Multicol, dy: i32 };

/// The most links a layer is painted within; past them, it is painted
/// as if there were no more.
const most_links = 64;

/// A multi-column container a walk is in (`Painter.multicols`): its box
/// and where its border box is, as the flow it is in has it.
const Flowing = struct { box: *const Box, x: i32, y: i32 };

/// The most multi-column containers in each other whose layers are
/// shown where their pieces are; past them, as their flow has them.
const most_multicols = 16;

/// A box painted in its stacking context's order, not where the flow
/// has it: one that makes a stacking context of its own, one
/// positioned, a float.
const Layer = struct {
    box: *const Box,
    /// Where its border box is on the page; for an inline box, where
    /// that of the block whose lines hold it is (`lines_of`).
    x: i32,
    y: i32,
    lines_of: ?*const Box = null,
    /// Its links: from where, how many, in the painter's `links`.
    chain: [2]usize,
    z: i32 = 0,
    /// In a block put out of an inline box that makes a stacking
    /// context (`splitZ`): its own `z-index`, among those of that one's
    /// (`z` that one's), as it would be painted in it.
    inner_z: i32 = 0,
    /// The element of that inline box - or of the one it is a part of,
    /// a part of such a box broken by a block put out of it -: the
    /// layers of one put in the order of their `inner_z` among
    /// themselves alone (`orderSplitRuns`), not among the context's
    /// others, as Chrome 159 paints them in that box's stacking context,
    /// it in its own place (since 1.78).
    split_of: ?*const tree.Node = null,
    /// Its place in the tree's order among its context's layers.
    order: usize = 0,
    /// Not a layer: a multi-column container whose floats are painted
    /// here, in the pieces of its flow (`floatsOf`, since 1.56).
    columns: bool = false,
    /// A fragment of a box transformed in a multi-column container's
    /// flow (`Fragment`), or the whole box.
    fragment: ?Fragment = null,

    fn before(_: void, a: Layer, b: Layer) bool {
        return a.z < b.z;
    }

    fn innerBefore(_: void, a: Layer, b: Layer) bool {
        return a.inner_z < b.inner_z;
    }
};

/// The layers of one inline box's stacking context put out of its
/// parts (`Layer.split_of`), together after their sort by `z`: in the
/// order of their own `z-index` among themselves - negative before its
/// parts, positive after what is positioned with none -, the order of
/// the tree for those alike (since 1.78).
fn orderSplitRuns(layers: []Layer) void {
    var i: usize = 0;
    while (i < layers.len) {
        const of = layers[i].split_of orelse {
            i += 1;
            continue;
        };
        var j = i + 1;
        while (j < layers.len and layers[j].split_of == of and layers[j].z == layers[i].z) j += 1;
        std.sort.insertion(Layer, layers[i..j], {}, Layer.innerBefore);
        i = j;
    }
}

/// The inline box with effects (`box_mod.splitEffects`) a layer is seen
/// through alone - a part of it broken by a block put out of it, such a
/// block, or a layer painted apart from such a block
/// (`seenThroughAround`) -, one with an element; null for none, or
/// where it is seen through more than one.
fn effectsOf(l: Layer) ?*const Box {
    if (l.lines_of != null) {
        const b = l.box;
        if (b.flags.split_start or b.flags.split_end) return if (b.node != null and box_mod.splitEffects(b.style)) b else null;
    }
    const from = if (l.box.split_from != null) l.box else if (l.box.out.floats() and !l.box.flags.positioned) return null else seenThroughAround(l.box) orelse return null;
    var found: ?*const Box = null;
    var at = from.split_from;
    while (at) |c| : (at = c.parent) {
        if (c.kind != .@"inline") break;
        if (box_mod.splitEffects(c.style)) {
            if (found != null) return null;
            found = c;
        }
    }
    const f = found orelse return null;
    return if (f.node != null) f else null;
}

/// Whether two layers are seen through the effects of the same inline
/// box (`effectsOf`).
fn sameEffects(a: ?*const Box, b: ?*const Box) bool {
    const x = a orelse return false;
    const y = b orelse return false;
    return x.node == y.node;
}

/// Layers painted one after the other seen through the effects of one
/// inline box (`effectsOf`), two or more - its parts, the blocks put out
/// of it, what is positioned in those -: its group opened once round
/// them all, as Blink paints that box's layer whole in its effects, what
/// overlaps in it seen through them once (since 1.78; before, each in
/// a group of its own).
const Shared = struct {
    of: ?*const Box = null,
    end: usize = 0,
    blending: u32 = 0,
    /// The first of them, whose the group is; the run it is in, if any.
    box: ?*const Box = null,
    was: ?*const Box = null,
};

/// A fragment of a box transformed, broken across the pieces of a
/// multi-column container's flow: what of the flow its piece holds - its
/// band (`bandOf`) - cut off before it is turned, the box's part in it
/// `dy` down its border box and `height` high - none past its end -
/// what its transform's origin and percentages are of, as Blink turns
/// each fragment on its own (css-break's transform-006; since 1.78:
/// turned whole and cut off by the band after).
const Fragment = struct {
    band: Area,
    dy: i32,
    height: i32,
    /// Its flow runs across: `dy` and `height` along it, across.
    across: bool = false,
};

/// The layers of an inline box's parts after a block put out of it
/// (`Box.split_from`) moved up to follow its first part's - and the
/// blocks put out of it that are layers only as they are seen through
/// the effects of the inline boxes they are put out of (`seenThrough`),
/// which Chrome paints in the flow between those parts -: the inline
/// box painted whole there, before what is positioned in those blocks
/// and a block put out of it that is positioned, as Chrome 159 paints
/// it (since 1.78: after them).
fn keepPartsTogether(layers: []Layer) void {
    for (layers, 0..) |l, i| {
        if (l.lines_of == null or !l.box.flags.split_start or l.box.node == null) continue;
        var j = i;
        while (j > 0) : (j -= 1) {
            const e = layers[j - 1];
            if (e.lines_of != null and e.box.node == l.box.node) break;
            if (e.lines_of == null and seenThrough(e.box)) if (e.box.split_from) |from| if (from.node == l.box.node) break;
        }
        if (j == 0 or j == i) continue;
        std.mem.rotate(Layer, layers[j .. i + 1], i - j);
    }
}

/// Whether `block`, put out of inline boxes (`Box.split_from`), is a
/// layer only as it is seen through their effects (`openSplitGroups`):
/// not positioned, with none of those effects of its own, one of them
/// with some. Chrome paints such a block in their flow, not as a layer
/// after them.
pub fn seenThrough(block: *const Box) bool {
    if (block.flags.positioned or box_mod.splitEffects(block.style)) return false;
    var at = block.split_from;
    while (at) |c| : (at = c.parent) {
        if (c.kind != .@"inline") return false;
        if (box_mod.splitEffects(c.style)) return true;
    }
    return false;
}

/// The block seen through the effects of the inline boxes it is put
/// out of alone (`seenThrough`) that a layer painted apart from it is
/// in - what is positioned in it, painted in their stacking context
/// (`splitZ`) -: whose groups it is painted in (`openSplitGroups`,
/// since 1.78); null for none, or where a stacking context it is in
/// is in that block too.
pub fn seenThroughAround(b: *const Box) ?*const Box {
    var at = b.parent;
    while (at) |a| : (at = a.parent) {
        if (a.kind != .@"inline" and a.split_from != null) return if (seenThrough(a)) a else null;
        if (a.flags.stacking) return null;
    }
    return null;
}

/// The `z-index` a block put out of inline boxes (`Box.split_from`) is
/// painted at, it and the layers in it, where one of those makes a
/// stacking context - the innermost -: that one's, as Chrome 159 paints
/// them in that one's stacking context, after its parts (since 1.78);
/// null where none does.
fn splitZ(block: *const Box) ?i32 {
    const c = splitContext(block) orelse return null;
    return if (!c.style.layout.z_index_auto and c.flags.positioned) c.style.layout.z_index else 0;
}

/// That inline box (`splitZ`): the innermost making a stacking context
/// that `block` is put out of; null for none.
fn splitContext(block: *const Box) ?*const Box {
    var at = block.split_from;
    while (at) |c| : (at = c.parent) {
        if (c.kind != .@"inline") return null;
        if (c.flags.stacking) return c;
    }
    return null;
}

/// Where the transform of a fragment of `box` (`Fragment`) puts what it
/// draws, from the fragment's corner: as if the box were the fragment,
/// as long along the flow as it is. None with depth: drawn unturned.
fn fragmentPlaced(p: *Painter, box: *const Box, fr: Fragment) Placed {
    var part = box.*;
    if (fr.across) part.width = fr.height else part.height = fr.height;
    const placed = p.placer().placedOf(&part);
    return .{ .matrix = placed.matrix, .turned_away = placed.turned_away };
}

/// A scroll container's resizer where it has no bars - all it shows
/// over what it holds, as Blink has its "overlay overflow controls" -,
/// painted after the layer in it that its stacking context paints last
/// (`after`, the layer's `order`), as Blink reorders them
/// (`PaintLayerStackingNode`'s `layer_to_overlay_overflow_controls_painting_after_`):
/// not under a box that makes its own layer. Where its border box is,
/// and its links, as a layer's.
const Overlay = struct {
    box: *const Box,
    after: usize,
    x: i32,
    y: i32,
    chain: [2]usize,
};

/// A part of the page painted as one, for what is at a point to be
/// found in the order it is painted (`page.hit`): the root, or a layer -
/// a box, or an inline box's part of its block's lines - within its
/// links (`chain`, in the page's `unit_links`), where its border box is
/// on the page.
pub const Unit = struct {
    box: *const Box,
    x: i32,
    y: i32,
    lines_of: ?*const Box = null,
    chain: [2]usize = .{ 0, 0 },
    /// A stacking context's with layers of negative `z-index` painted
    /// over it: one past the last of their units. What it holds is found
    /// before them, itself after them, as Blink's `HitTestLayer` finds
    /// a layer's foreground over its negative z-order list (since 1.78);
    /// 0 for none.
    under_end: u32 = 0,
    /// The last unit of such negative layers: the stacking context -
    /// its index, one up - whose content is found before it, the
    /// outermost; that one's `inner` the next whose layers end with it
    /// too, in it; 0 for none.
    content_of: u32 = 0,
    inner: u32 = 0,
    /// An inline box's (`lines_of`): what holds all of its parts and the
    /// inline blocks on them, left, top, right and bottom from the
    /// block's border box (`inlineArea`) - a point outside it not on
    /// it, but for what is put out of it (`Box.split_from`) (since
    /// 1.78).
    area: [4]i32 = .{ 0, 0, 0, 0 },
};

/// What holds an inline box's parts of `block`'s lines - those shown -
/// and the inline blocks on them, from the block's border box: the
/// `Unit.area` a point must be in to be on it.
pub fn inlineArea(block: *const Box, box: *const Box) [4]i32 {
    var a: [4]i32 = .{ std.math.maxInt(i32), std.math.maxInt(i32), std.math.minInt(i32), std.math.minInt(i32) };
    const ls = block.lines orelse return .{ 0, 0, 0, 0 };
    const first = for (ls.items, 0..) |item, i| {
        if (item.kind == .open and item.box == box) break i;
    } else return .{ 0, 0, 0, 0 };
    var last = ls.items.len - 1;
    for (ls.items[first..], first..) |item, i| {
        if (item.kind == .close and item.box == box) {
            last = i;
            break;
        }
    }
    const cx = block.border[box_mod.left] +| block.padding[box_mod.left];
    const cy = block.border[box_mod.top] +| block.padding[box_mod.top];
    const shown = ls.lines[0..@min(ls.lines.len, @as(usize, block.clamp_lines))];
    for (shown) |l| {
        for (ls.fragments[l.first..][0..l.count]) |f| {
            if (f.item < first or f.item > last) continue;
            const r: [4]i32 = switch (f.kind) {
                .box => .{ cx +| f.x, cy +| l.top +| f.y, cx +| f.x +| f.width, cy +| l.top +| f.y +| f.height },
                .atomic => blk: {
                    const b = ls.items[f.item].box;
                    break :blk .{ b.x, b.y, b.x +| b.width, b.y +| b.height };
                },
                else => continue,
            };
            a = .{ @min(a[0], r[0]), @min(a[1], r[1]), @max(a[2], r[2]), @max(a[3], r[3]) };
        }
    }
    return if (a[0] > a[2]) .{ 0, 0, 0, 0 } else a;
}

/// A flex or grid container's item, whose `z-index` counts as a
/// positioned box's does (CSS Flexbox 1's 4.3, CSS Grid 2's 6.4).
fn isItem(b: *const Box) bool {
    const parent = b.parent orelse return false;
    return b.out == .none and box_mod.holdsItems(parent);
}

/// A flex or grid item's place in the order its container paints its
/// items in (`itemsInOrder`), and what is at a point is found in.
pub fn orderOf(b: *const Box) i32 {
    return if (b.flags.anonymous) 0 else b.style.layout.order;
}

/// Whether a container's children are in an order of their own.
fn ordered(box: *const Box) bool {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (orderOf(c) != 0) return true;
    }
    return false;
}

fn orderedBefore(_: void, a: *const Box, b: *const Box) bool {
    return orderOf(a) < orderOf(b);
}

/// A box painted as a layer of its stacking context: positioned, or
/// making one of its own.
pub fn isLayer(b: *const Box) bool {
    return b.flags.positioned or b.flags.stacking;
}

/// A table's row group, row or cell: one that is a layer paints as
/// its table paints its cells (`tablePart`).
fn isTablePart(b: *const Box) bool {
    return b.part == .row_group or b.part == .row or b.part == .cell;
}

/// Which of a multi-column container's pieces the place (`x`, `y`) in
/// its flow is in, as `box.shiftOf` finds it.
fn pieceIndexAt(m: *const box_mod.Multicol, x: i32, y: i32) usize {
    const at = if (m.across) x else y;
    for (m.pieces, 0..) |piece, i| {
        if (if (m.back) at >= piece.top else at < piece.bottom) return i;
    }
    return m.pieces.len - 1;
}

/// The band piece `i` of a multi-column container's flow is shown in,
/// the container's border box at (`x`, `y`) on the page: the first
/// reaching up and the last down without end, so that what overflows
/// them shows - across the page, where its flow runs across
/// (`Multicol.across`, since 1.38).
fn bandOf(box: *const Box, m: *const box_mod.Multicol, i: usize, x: i32, y: i32) ?Link {
    const far = std.math.maxInt(i32) / 4;
    const piece = m.pieces[i];
    const first = i == 0;
    const last = i + 1 == m.pieces.len;
    const o = if (m.across) x +| piece.dx else y +| piece.dy;
    const from = if (if (m.back) last else first) -far else o +| piece.top;
    const to = if (if (m.back) first else last) far else o +| piece.bottom;
    if (to <= from) return null;
    const area: Area = if (m.across) .{ .x = from, .y = -far, .width = to -| from, .height = 2 * far } else .{ .x = -far, .y = from, .width = 2 * far, .height = to -| from };
    return .{ .box = box, .kind = .clip, .area = area };
}

/// A spanner (`column-span: all`) painted as the blocks in the flow
/// are, though it begins a formatting context: its outline over its
/// multi-column container's, as Blink paints it. Not a fieldset, which
/// is painted whole as it is out of the columns (since 1.55).
fn spanned(b: *const Box) bool {
    if (b.node) |n| {
        if (tree.isHtml(n, .fieldset)) return false;
    }
    return b.flags.spanner and b.part == .none and !b.flags.clips and !b.flags.multicol and !box_mod.holdsItems(b) and b.field == .none;
}

/// A child of a MathML box that lays its children out (`box.Math.
/// holdsMath`), painted in its parent's phases as the blocks in the flow
/// are, though it begins a formatting context: its background with its
/// siblings', its text with theirs, as Chrome paints MathML (since 1.53).
/// Not a table, a flex or grid container, a scroll container, a form
/// control.
fn inMathFlow(b: *const Box) bool {
    const parent = b.parent orelse return false;
    return parent.math.holdsMath() and b.part == .none and !b.flags.clips and !b.flags.multicol and !box_mod.holdsItems(b) and b.field == .none;
}

/// Whether a box is a fieldset's rendered legend (`Flags.legend`)
/// painted, hit and found apart from the fieldset's content, where it is
/// laid out, in the fieldset's border: where the fieldset has columns -
/// it is in none of them - or cuts its content off - it is not cut off,
/// nor scrolled -, as Chrome 158 has it (since 1.54).
pub fn apart(c: *const Box) bool {
    if (!c.flags.legend) return false;
    const f = c.parent orelse return false;
    return f.multicol != null or f.flags.clips;
}

/// A fieldset's rendered legend painted in its fieldset's phases, as
/// the blocks in the flow are, though it begins a formatting context:
/// its background under what follows it in the fieldset, as Chrome 158
/// paints it (since 1.55). Not one painted apart (`apart`), one that
/// cuts off what it holds, a flex box, a grid, a field; nor one in
/// columns, where it is shown whole, as it is not broken.
fn legendInFlow(b: *const Box) bool {
    if (!b.flags.legend or apart(b)) return false;
    if (b.flags.clips or b.flags.multicol or box_mod.holdsItems(b) or b.field != .none or b.part != .none) return false;
    var up = b.parent;
    while (up) |u| : (up = u.parent) {
        if (u.multicol != null) return false;
    }
    return true;
}

/// Whether a box is inside a multi-column container: what begins a
/// formatting context there is painted whole, in the piece of the
/// columns it is in, or in each it is broken across (`columns`).
fn inColumns(b: *const Box) bool {
    var up = b.parent;
    while (up) |u| : (up = u.parent) {
        if (u.multicol != null) return true;
    }
    return false;
}

/// A block painted whole where it stands, as Blink paints a box
/// "atomically": in the foreground of what it is in - with the lines
/// there -, its background, its blocks', its floats, its lines and its
/// outlines at once, as if it made a stacking context but for what is
/// positioned in it. A flex or grid container's item, painted as an
/// inline block is (CSS Flexbox 1's 4.4, CSS Grid 2's 6.4); a fieldset's
/// rendered legend not painted in its fieldset's phases (`legendInFlow`);
/// inside a multi-column container, a block that begins a formatting
/// context, but for a spanner (`spanned`) and a MathML box's child
/// (`inMathFlow`). Every other block that begins one - `display:
/// flow-root`, one that cuts off or scrolls what it holds, a table, a
/// fieldset, a flex or grid container, a multi-column container, a form
/// control, a picture, one whose `align-content` is not `normal` - is
/// painted in the phases of the stacking context it is in, as the blocks
/// in the flow are: its background and its scroll bars with theirs, its
/// floats with theirs, its lines with theirs, its outline with theirs,
/// as Chrome 158 paints them (CSS 2's appendix E; since 1.56).
pub fn paintedWhole(b: *const Box) bool {
    if (!b.flags.flow_root or b.kind != .block) return false;
    if (b.flags.legend) return !legendInFlow(b);
    if (inColumns(b)) return !spanned(b) and !inMathFlow(b) and !columns_mod.brokenAcross(b);
    return isItem(b);
}

fn isAncestorOrSelf(a: *const Box, b: *const Box) bool {
    var at: ?*const Box = b;
    while (at) |x| : (at = x.parent) {
        if (x == a) return true;
    }
    return false;
}

/// A background's layer `i`'s `background-attachment`.
pub fn attachmentOf(bg: *const css.Background, i: u32) css.Attachment {
    return itemOf(css.Attachment, bg.attachments, bg.attachment_count, i, .scroll);
}

/// What a scroll container's content takes - its border box's corner at
/// (`x`, `y`) -, as it is when not scrolled: its scrollport's corner, as
/// wide and as tall as that or as far as what it holds reaches; where a
/// layer `local` to it is placed and drawn.
pub fn scrolledArea(box: *const Box, x: i32, y: i32) Area {
    const port = box.scrollport();
    const s = box.scroll.?;
    return .{ .x = x +| port[0], .y = y +| port[1], .width = @max(port[2], s.width), .height = @max(port[3], s.height) };
}

/// What a box cuts what it holds off at, its border box at (`x`, `y`):
/// its scrollport - its padding box less its scroll bars -, or the box
/// `overflow-clip-margin` names, grown by it, along a side it is `clip`;
/// along a side it lets show, nothing. A fieldset's below its rendered
/// legend (`box_mod.legendCut`).
pub fn clipArea(box: *const Box, x: i32, y: i32) Area {
    const st = box.style;
    var o = box_mod.usedOverflow(st.box.overflow_x, st.box.overflow_y);
    // Paint containment cuts off at the overflow clip edge as `clip`
    // does (CSS Contain 2's 3.4).
    if (box_mod.containOf(box) & css.CSSCN_PAINT != 0) {
        for (&o) |*v| if (v.* == .visible) {
            v.* = .clip;
        };
    }
    const port = box.scrollport();
    // Saturating, as the layout's sizes are.
    var a = Area{ .x = x +| port[0], .y = y +| port[1], .width = port[2], .height = port[3] };
    if (o[0] == .clip or o[1] == .clip) {
        const lay = st.layout;
        var from = Area{ .x = x +| box.border[left], .y = y +| box.border[top], .width = box.width -| box.border[left] -| box.border[right], .height = box.height -| box.border[top] -| box.border[bottom] };
        switch (lay.overflow_clip_margin_box) {
            .border_box => from = .{ .x = x, .y = y, .width = box.width, .height = box.height },
            .content_box => {
                from.x +|= box.padding[left];
                from.y +|= box.padding[top];
                from.width -|= box.padding[left] +| box.padding[right];
                from.height -|= box.padding[top] +| box.padding[bottom];
            },
            else => {},
        }
        const grow = seam.fromPx(lay.overflow_clip_margin);
        from.x -|= grow;
        from.y -|= grow;
        from.width +|= 2 *| grow;
        from.height +|= 2 *| grow;
        if (o[0] == .clip) {
            a.x = from.x;
            a.width = from.width;
        }
        if (o[1] == .clip) {
            a.y = from.y;
            a.height = from.height;
        }
    }
    const far = std.math.maxInt(i32) / 4;
    if (o[0] == .visible) {
        a.x = -far;
        a.width = 2 * far;
    }
    if (o[1] == .visible) {
        a.y = -far;
        a.height = 2 * far;
    }
    // A fieldset's content cut off below its rendered legend, in the
    // anonymous box Chrome 158 puts it in; the legend painted apart, not
    // cut off (`apart`, since 1.54) - a scroll container's scrollport is
    // there already (`Box.scrollport`, since 1.55). Saturating, as the
    // layout's sizes are.
    if (box_mod.legendCut(box)) |cut| {
        const deep = cut.depth;
        switch (cut.side) {
            top => if (o[1] != .visible) {
                const at = @max(a.y, y +| box.border[top] +| deep);
                a.height = @max(0, a.y +| a.height -| at);
                a.y = at;
            },
            right => if (o[0] != .visible) {
                const end = @min(a.x +| a.width, x +| box.width -| box.border[right] -| deep);
                a.width = @max(0, end -| a.x);
            },
            left => if (o[0] != .visible) {
                const at = @max(a.x, x +| box.border[left] +| deep);
                a.width = @max(0, a.x +| a.width -| at);
                a.x = at;
            },
            else => {},
        }
    }
    return a;
}

/// Whether a point (`x`, `y`) - in 64ths from `box`'s border box's
/// corner - is where Blink's `NodeAtPoint` finds the box (`inner`
/// false) or what it holds where it cuts it off (`inner`): within its
/// border shape's outer edge, or inner (`ComputeBorderShapeOuterPath`,
/// `...InnerClipPath`); else within its border box, or padding box,
/// its corners rounded (`HitTestClippedOutByBorder`,
/// `PixelSnappedContouredInnerBorder`). Everywhere for a box with
/// neither (since 1.73).
pub fn inBorder(layout: *flow.Layout, memory: Memory, box: *const Box, x: i32, y: i32, inner: bool) bool {
    const st = box.style;
    var any = false;
    for (st.edges.radius) |r| any = any or !(isNothing(r.horizontal) or isNothing(r.vertical));
    const shaped = layout.border_shape and st.effects.border_shape.count > 0;
    if (!any and !shaped) return true;
    return borderHolds(layout, memory, box, x, y, inner) catch true;
}

/// `inBorder`'s shapes, laid as the painter lays them on a store of
/// their own, kept out of the frames of what calls it.
noinline fn borderHolds(layout: *flow.Layout, memory: Memory, box: *const Box, x: i32, y: i32, inner: bool) Error!bool {
    var store: fx_mod.Store = .{};
    defer store.deinit(memory);
    var list: List(Item) = .{};
    defer list.deinit(memory);
    var p = Painter{ .memory = memory, .layout = layout, .list = &list, .fx = &store };
    const own = Area{ .x = 0, .y = 0, .width = box.width, .height = box.height };
    const px = toPx(x);
    const py = toPx(y);
    if (p.borderShapeOf(box, box.style)) |bs| {
        const set = try p.shapeSet(&store, box, box.style, bs, own, 0, 0) orelse return true;
        const clip = try fx_mod.regionClip(memory, &store, if (inner) set.inner() else set.outer());
        return fx_mod.clipHolds(clip, &store, px, py);
    }
    const r = p.roundOf(box, box.style, own, all_sides, false) orelse return true;
    return fx_mod.roundHolds(r.of(if (inner) .padding_box else .border_box), px, py);
}

pub const List_ = List(Item);

/// A clip or scroll of an outline's chain (`Outline.chain`): the link,
/// and the one it is inside - its place in `outline_links`, or
/// `no_link`. Those of boxes nested shared by the outlines in them, so
/// that what is kept for them and what is drawn for them grows with
/// the boxes, not with how deep they are each (since 1.56).
const ChainLink = struct { link: Link, up: u32 };

pub const no_link = std.math.maxInt(u32);

/// A block whose lines are painted, at (`x`, `y`) (`Painter.line_block`).
const LineBlock = struct { box: *const Box, x: i32, y: i32 };

/// What a text's shadow does to what is drawn of it (`Painter.tint`).
const Tint = struct {
    dx: i32,
    dy: i32,
    colour: u32,
};

pub const Lengths = struct {
    layout: *flow.Layout,

    pub fn px(l: Lengths, value: css.LengthPercentage, basis: f32) f32 {
        return toPx(l.layout.length(value, seam.fromPx(basis)));
    }
};

/// The box round two boxes.
pub fn unite(a: Area, b: Area) Area {
    const x = @min(a.x, b.x);
    const y = @min(a.y, b.y);
    return .{ .x = x, .y = y, .width = @max(a.x +| a.width, b.x +| b.width) -| x, .height = @max(a.y +| a.height, b.y +| b.height) -| y };
}

/// 64ths in pixels.
pub fn toPx(v: i32) f32 {
    return @as(f32, @floatFromInt(v)) / seam.unit;
}

/// Where a box's transform puts what it draws (`Painter.placedOf`).
pub const Placed = struct {
    matrix: ?vector.Matrix = null,
    seen: ?vector.Projective = null,
    turned_away: bool = false,
};

/// What places a box's transform (`placedOf`): the layout its lengths
/// are worked out in, the paths it is moved along, the viewport - as the
/// painter has them (`Painter.placer`), and as what finds where a box
/// is drawn (`Page.nodeSeenBox`) and what is at a point have them (since
/// 1.59).
pub const Placer = struct {
    layout: *flow.Layout,
    /// None, and boxes are moved along a ray alone.
    paths: ?seam.Paths = null,
    /// In 64ths.
    viewport_width: i32 = 0,
    viewport_height: i32 = 0,

    /// Where a box's transform puts what it draws: a 2D transform, or
    /// where it has depth the 3 by 3 one its plane is seen through - a
    /// transform with depth that sees it with none (no perspective) is a
    /// 2D one -, and whether it is turned away with
    /// `backface-visibility: hidden`. None for none.
    pub fn placedOf(p: Placer, box: *const Box) Placed {
        // A drawn `<foreignObject>`'s is where it is in its `<svg>`,
        // its own transform in that (`box_mod.Foreign.matrix`), never
        // its style's (since 1.59).
        if (box.foreign) |f| return .{ .matrix = if (f.matrix.isIdentity()) null else f.matrix };
        // A ruby's annotation, an inline block only as it is laid out,
        // is not transformable (CSS Transforms 1's 3: not atomic), since
        // 1.39.
        if (box.flags.ruby_annotation or box.flags.ruby_inter) return .{};
        const m = p.depthOf(box, false) orelse return .{ .matrix = p.transformOf(box) };
        // One that cannot be undone - `scale3d(2, 2, 0)` - is not drawn
        // (CSS Transforms 1's 6).
        const turned_away = (box.style.effects.backface_visibility == .hidden and m.backFacing()) or @abs(m.determinant()) < 1e-12;
        if (m.affine()) |a| return .{ .matrix = if (a.isIdentity()) null else a, .turned_away = turned_away };
        return .{ .seen = m.flat(), .turned_away = turned_away };
    }

    /// A box's transform where it has depth (CSS Transforms 2, since
    /// html.library 1.21) as a 4 by 4 matrix, in pixels from its border
    /// box's corner - as `transformOf`'s, with its `translate`'s,
    /// `rotate`'s and `scale`'s depth, the functions of three dimensions,
    /// `transform-origin`'s depth, and the perspective of the box it is
    /// in about that box's `perspective-origin` -; null where it has
    /// none, and `transformOf` takes all of it - but `always`: a box of a
    /// 3D rendering context, the perspective given its planes whether it
    /// turns or not.
    pub fn depthOf(p: Placer, box: *const Box, always: bool) ?space.Mat4 {
        const st = box.style;
        if (box.part == .table) return if (always) space.Mat4{} else null;
        if (!always and !hasDepth(st)) return null;
        const b = st.box;
        const e = st.effects;
        var w = box.width;
        var h = box.height;
        var bx: i32 = 0;
        var by: i32 = 0;
        if (e.transform_box == .content_box or e.transform_box == .fill_box) {
            bx = box.border[left] + box.padding[left];
            by = box.border[top] + box.padding[top];
            w = @max(0, w - bx - box.border[right] - box.padding[right]);
            h = @max(0, h - by - box.border[bottom] - box.padding[bottom]);
        }
        const ox: f64 = toPx(bx + p.layout.length(b.transform_origin.x, w));
        const oy: f64 = toPx(by + p.layout.length(b.transform_origin.y, h));
        const oz: f64 = b.transform_origin.z;
        var m = space.Mat4.translate(ox, oy, oz);
        if (!e.translate.none) m = m.then(space.Mat4.translate(p.shift(e.translate.x, w), p.shift(e.translate.y, h), e.translate.z));
        if (!e.rotate.none) m = m.then(space.Mat4.rotate(e.rotate.axis[0], e.rotate.axis[1], e.rotate.axis[2], e.rotate.angle));
        if (!e.scale.none) m = m.then(space.Mat4.scale(e.scale.factors[0], e.scale.factors[1], e.scale.factors[2]));
        if (motion.offsetOf(p.layout, p.paths, box, .{ @floatCast(ox), @floatCast(oy) }, .{ p.viewport_width, p.viewport_height })) |offset| {
            m = m.then(space.Mat4.translate(-ox, -oy, -oz)).then(space.Mat4.fromAffine(offset)).then(space.Mat4.translate(ox, oy, oz));
        }
        if (b.transforms) |list| {
            // Each function apart: their matrices are not all kept on a
            // program's stack at once (since 1.62).
            for (list[0..b.transform_count]) |*t| m = m.then(@call(.never_inline, depthFunction, .{ p, t, w, h }));
        }
        m = m.then(space.Mat4.translate(-ox, -oy, -oz));
        // The perspective of its element's parent (CSS Transforms 2's
        // perspective matrix), about its origin there, from this box's
        // corner.
        if (holderOf(box)) |held| {
            if (!held.box.style.effects.perspective.none) return @call(.never_inline, seenFrom, .{ p, held, m });
        }
        return m;
    }

    /// `m` seen through the perspective of the box `held` is in.
    fn seenFrom(p: Placer, held: @typeInfo(@typeInfo(@TypeOf(holderOf)).@"fn".return_type.?).optional.child, m: space.Mat4) space.Mat4 {
        const parent = held.box;
        const pe = parent.style.effects;
        const px: f64 = toPx(p.layout.length(pe.perspective_origin.x, parent.width) - held.x);
        const py: f64 = toPx(p.layout.length(pe.perspective_origin.y, parent.height) - held.y);
        return space.Mat4.translate(px, py, 0).then(space.Mat4.perspective(pe.perspective.length)).then(space.Mat4.translate(-px, -py, 0)).then(m);
    }

    /// A translation's length-percentage in pixels, its percentage of
    /// `basis` (64ths): a length alone as it is, not to a 64th, as
    /// Blink keeps a transform's lengths in floating point (since 1.76:
    /// `scale(100000) translate(0.001px) scale(0.00001)` moves 100px).
    fn shift(p: Placer, value: css.LengthPercentage, basis: i32) f32 {
        if (value.kind == .length) return value.px;
        return toPx(p.layout.length(value, basis));
    }

    /// One of a `transform`'s functions as a 4 by 4 matrix, its lengths
    /// of a box `w` by `h` (64ths).
    fn depthFunction(p: Placer, t: *const css.Transform, w: i32, h: i32) space.Mat4 {
        const v = t.values;
        return switch (t.kind) {
            .matrix => space.Mat4.fromAffine(.{ .a = v[0], .b = v[1], .c = v[2], .d = v[3], .e = v[4], .f = v[5] }),
            .translate => space.Mat4.translate(p.shift(t.x, w), p.shift(t.y, h), 0),
            .scale => space.Mat4.scale(v[0], v[1], 1),
            .rotate => space.Mat4.rotate(0, 0, 1, v[0]),
            .skew => space.Mat4.skew(v[0], v[1]),
            .matrix3d => space.Mat4.fromColumns(v),
            .translate3d => space.Mat4.translate(p.shift(t.x, w), p.shift(t.y, h), v[0]),
            .scale3d => space.Mat4.scale(v[0], v[1], v[2]),
            .rotate3d => space.Mat4.rotate(v[0], v[1], v[2], v[3]),
            .perspective => space.Mat4.perspective(v[0]),
            _ => space.Mat4{},
        };
    }

    /// A box's transform (CSS Transforms 1 and 2), in pixels from its
    /// border box's corner: `translate`, `rotate` and `scale`, its offset
    /// transform (`motion`), then `transform`'s functions, about its
    /// `transform-origin`, in the box
    /// its `transform-box` names - for an HTML box its content box for
    /// `content-box` and `fill-box`, else its border box -, whose size
    /// its percentages are of. Null for none, or one that leaves it
    /// where it is. Only what is flat is taken: a rotation about another
    /// axis than z is none.
    pub fn transformOf(p: Placer, box: *const Box) ?vector.Matrix {
        const b = box.style.box;
        const e = box.style.effects;
        // A table's transform is its wrapper's, not its table box's.
        if (box.part == .table) return null;
        if (b.transform_count == 0 and e.translate.none and e.rotate.none and e.scale.none and e.offset_path.kind == .none) return null;
        var w = box.width;
        var h = box.height;
        var bx: i32 = 0;
        var by: i32 = 0;
        if (e.transform_box == .content_box or e.transform_box == .fill_box) {
            bx = box.border[left] + box.padding[left];
            by = box.border[top] + box.padding[top];
            w = @max(0, w - bx - box.border[right] - box.padding[right]);
            h = @max(0, h - by - box.border[bottom] - box.padding[bottom]);
        }
        const ox = toPx(bx + p.layout.length(b.transform_origin.x, w));
        const oy = toPx(by + p.layout.length(b.transform_origin.y, h));
        var m = vector.Matrix.translate(ox, oy);
        if (!e.translate.none) m = m.then(vector.Matrix.translate(p.shift(e.translate.x, w), p.shift(e.translate.y, h)));
        if (!e.rotate.none and e.rotate.axis[0] == 0 and e.rotate.axis[1] == 0 and e.rotate.axis[2] != 0) {
            m = m.then(vector.Matrix.rotate(if (e.rotate.axis[2] < 0) -e.rotate.angle else e.rotate.angle));
        }
        if (!e.scale.none) m = m.then(vector.Matrix.scale(e.scale.factors[0], e.scale.factors[1]));
        if (motion.offsetOf(p.layout, p.paths, box, .{ ox, oy }, .{ p.viewport_width, p.viewport_height })) |offset| {
            m = m.then(vector.Matrix.translate(-ox, -oy)).then(offset).then(vector.Matrix.translate(ox, oy));
        }
        if (b.transforms) |list| {
            for (list[0..b.transform_count]) |t| {
                const v = t.values;
                const f: vector.Matrix = switch (t.kind) {
                    .matrix => .{ .a = v[0], .b = v[1], .c = v[2], .d = v[3], .e = v[4], .f = v[5] },
                    .translate => vector.Matrix.translate(p.shift(t.x, w), p.shift(t.y, h)),
                    .scale => vector.Matrix.scale(v[0], v[1]),
                    .rotate => vector.Matrix.rotate(v[0]),
                    .skew => .{ .c = @tan(v[0] * std.math.pi / 180), .b = @tan(v[1] * std.math.pi / 180) },
                    // Those with depth are `depthOf`'s.
                    else => .{},
                };
                m = m.then(f);
            }
        }
        m = m.then(vector.Matrix.translate(-ox, -oy));
        if (m.isIdentity()) return null;
        return m;
    }
};

/// A box's part in a 3D rendering context (CSS Transforms 2's 3D
/// rendering context, since html.library 1.21).
pub const DepthRole = enum {
    none,
    /// It holds one: `transform-style: preserve-3d`, in a box that draws
    /// flat.
    root,
    /// A plane of the context of the box it is in: a stacking context -
    /// one that turns, keeps depth, hides its back, is positioned, or
    /// makes one otherwise - whose element's parent keeps depth.
    plane,
};

pub fn depthRole(box: *const Box) DepthRole {
    // A table's box is drawn on its wrapper's plane.
    if (box.part == .table) return .none;
    const in_depth = if (holderOf(box)) |held| keepsDepth(held.box) else false;
    if (in_depth) return .plane;
    if (keepsDepth(box)) return .root;
    return .none;
}

/// The box of a box's element's parent - the anonymous boxes between
/// them, another box of its own element (a table's wrapper) and the
/// elements with none (`display: contents`) passed by -, and where the
/// box's corner is in it, in 64ths: whose `perspective` and
/// `transform-style` it is under, as CSS Transforms 2 gives them to an
/// element's children. Null where there is none, or it is an inline box
/// - a block put out of one too.
pub fn holderOf(box: *const Box) ?struct { box: *const Box, x: i32, y: i32 } {
    const node = box.node orelse return null;
    if (box.split_from != null and box.pseudo == .none) return null;
    var x = box.x;
    var y = box.y;
    var at = box.parent;
    while (at) |b| : (at = b.parent) {
        const own = !b.flags.anonymous and b.node != null;
        if (own and (b.node != node or (box.pseudo != .none and b.pseudo == .none))) {
            if (b.kind == .@"inline") return null;
            return .{ .box = b, .x = x, .y = y };
        }
        x +|= b.x;
        y +|= b.y;
    }
    return null;
}

/// Whether a box draws what it holds in its 3D space with it -
/// `transform-style: preserve-3d` - or flattens it: as CSS Transforms 2
/// has it, a box that is a group anyway is flat (`overflow` other than
/// visible, `opacity` under 1, a filter, a clip path or a mask, a blend,
/// `isolation`).
pub fn keepsDepth(box: *const Box) bool {
    const st = box.style;
    if (st.effects.transform_style != .preserve_3d or box.kind == .@"inline") return false;
    if (box.flags.clips) return false;
    if (st.box.opacity < 1 or st.box.filter_count > 0 or st.box.mix_blend_mode != .normal or st.box.isolation == .isolate) return false;
    if (st.box.clip_path != null or st.box.mask_image != null or st.effects.clip_path.kind != .none) return false;
    if (st.effects.mask_image_count > 0 and st.effects.mask_images.?[0].kind != .none) return false;
    return true;
}

/// Whether a style's transform has depth (CSS Transforms 2): a function
/// of three dimensions, or a `translate`, `rotate` or `scale` that moves,
/// turns or scales in depth. One without is a 2D transform alone.
pub fn hasDepth(st: *const css.Style) bool {
    const e = st.effects;
    if (!e.translate.none and e.translate.z != 0) return true;
    if (!e.rotate.none and (e.rotate.axis[0] != 0 or e.rotate.axis[1] != 0)) return true;
    if (!e.scale.none and e.scale.factors[2] != 1) return true;
    const b = st.box;
    if (b.transforms) |list| {
        for (list[0..b.transform_count]) |t| switch (t.kind) {
            .matrix, .translate, .scale, .rotate, .skew => {},
            else => return true,
        };
    }
    return false;
}

/// Whether a length-percentage is nothing, whatever it is a percentage
/// of: no length and no percentage, not worked out.
pub fn isNothing(v: css.LengthPercentage) bool {
    return v.kind != .expression and v.px == 0 and v.percent == 0;
}

pub const Painter = struct {
    memory: Memory,
    layout: *flow.Layout,
    list: *List(Item),
    /// The page's films and sounds (`media.zig`, since 1.58): what a
    /// media element's box shows of its film and its controls; none, and
    /// it shows its poster alone. `time` the page's, in seconds: how far
    /// its controls have faded.
    media: ?*media_mod.Players = null,
    /// The cues shown over the page's videos (`cues.zig`, since 1.58):
    /// laid out as a video is painted; none, and none are shown.
    cues: ?*cues_mod.Overlays = null,
    time: f64 = 0,
    /// The page's pictures: a background's found as it is painted. None,
    /// and no background has a picture.
    pictures: ?*pictures_mod.Pictures = null,
    /// The page's index of ids, an svg's filters found by (since 1.62);
    /// none, and the tree is walked for each.
    svg_ids: ?*svg_filter.Ids = null,
    /// Whether css.library's filters are of this `css.Filter` - 1.49
    /// and later (`Options.filter_base`, since 1.79) -; an older one's
    /// end before `base` (`css_lists`).
    filter_base: bool = true,
    /// The inline `<svg>`s' `<mask>`s, whether each is styled
    /// `mask-type: luminance` (`Page.mask_types`, since 1.76): what an
    /// HTML box's `mask-image: url(#id)` takes; none, and the mask's
    /// attribute alone says.
    mask_types: ?*const memory_mod.PointerMap(bool) = null,
    /// The viewport, in 64ths: what a background `fixed` to it is placed
    /// in.
    viewport_width: i32 = 0,
    viewport_height: i32 = 0,
    /// What measures the paths boxes are moved along; none, and they
    /// are moved along a ray alone.
    paths: ?seam.Paths = null,
    /// The box whose background the canvas took: it draws none itself.
    canvas_from: ?*const Box = null,
    /// The items of the display list the canvas was painted as (`page`),
    /// from and up to: its ground and the background it took.
    canvas_items: [2]usize = .{ 0, 0 },
    /// The root's opacity is the root element group's, laid over its
    /// background and its content together: its own group then fades
    /// nothing.
    root_faded: bool = false,
    /// The layers' chains, end to end (`Layer.chain`), and the chain to
    /// where a walk has come.
    links: List(Link) = .{},
    walk: List(Link) = .{},
    /// The resizers painted after a layer in them rather than with their
    /// scroll containers (`Overlay`), of the stacking contexts being
    /// painted.
    overlays: List(Overlay) = .{},
    /// The parts painted as one, in order, and their links, for finding
    /// what is at a point; none kept where these are null.
    units: ?*List(Unit) = null,
    unit_links: ?*List(Link) = null,
    /// The chains of the stacking contexts being painted, outermost
    /// first: open in the list over what is painted in them, so a part
    /// in one is found within them before its own chain, which goes no
    /// further out than the context (since 1.55) - what is in a sticky
    /// header with a `z-index`, found where the header is held.
    context_links: List(Link) = .{},
    /// The chain of the layer being painted whole - one that makes no
    /// stacking context, its chain not among `context_links` -: what a
    /// part painted as one inside it is found within, besides those and
    /// the links open (`open_links`) - a drawn `<foreignObject>` (since
    /// 1.59).
    layer_chain: []const Link = &.{},
    /// What its effects need beyond an item: rounded boxes, gradients,
    /// shadows, groups. None, and it paints none of them - a box with
    /// rounded corners square, a gradient not at all.
    fx: ?*fx_mod.Store = null,
    /// The user prefers a dark scheme: the bars of a box whose
    /// `color-scheme` has both in the dark one's colours (`barColours`).
    dark: bool = false,
    /// While a text's shadow is drawn: how far its lines are moved, and
    /// their colour.
    tint: ?Tint = null,
    /// While a text set down a column is painted: where it is, for the
    /// lines its decorations draw beside it (`columnLines`, since 1.29).
    column_run: ?ColumnRun = null,
    /// The piece of text whose lines `decorations` is drawing, where its
    /// decorating boxes may inset them (`text-decoration-inset`, since
    /// 1.73): its block's lines and its fragment there.
    deco_at: ?DecoAt = null,
    /// Which of a text's decorations are drawn (`decorationLines`): as
    /// Blink's `TextFragmentPainter` paints them, its underlines and
    /// overlines before its glyphs and its lines through after them.
    deco_pass: enum { all, under, through } = .all,
    /// The baseline the underline of the decorating box being drawn is
    /// drawn from, where it is not the text's own
    /// (`decoratingBaseline`).
    under_baseline: ?i32 = null,
    /// The boxes with an outline painted so far in the stacking context
    /// - or box painted whole - being painted, drawn over its content
    /// (`drawOutlines`).
    outlines: List(Outline) = .{},
    /// Their chains (`Outline.chain`), each link once.
    outline_links: List(ChainLink) = .{},
    /// The clips and scrolls of the boxes open in the list as their
    /// content is painted (`openLinksOf`), outermost first: what an
    /// outline painted there is drawn within, drawn later (since 1.56).
    open_links: List(Link) = .{},
    /// Where each of them is kept in `outline_links`, once an outline
    /// inside it is: `no_link` till then.
    open_ids: List(u32) = .{},
    /// The chain opened as the outlines are drawn, past the links open
    /// (`drawOutlines`), outermost first, and that of the outline to be
    /// drawn.
    drawn_chain: List(u32) = .{},
    wanted_chain: List(u32) = .{},
    /// While a background clipped to the text is painted (`background-
    /// clip: text`): the box whose text it shows through. Only that
    /// box's text and its descendants' is kept then, opaque, and the
    /// clips and shifts round it (`textCoverage`).
    coverage: ?*const Box = null,
    /// While a text's decorations are painted as coverage: their lines
    /// are kept too.
    coverage_lines: bool = false,
    /// The block whose lines are being painted, its border box's corner:
    /// what an inline box's text is found in.
    line_block: ?LineBlock = null,
    /// While the background of a box with a border shape is painted
    /// (`shapedBox`, since 1.73): its layers all over its border box,
    /// whatever their `background-clip` - but `border-area` -, its
    /// corners' radii not drawn.
    shaped_bg: bool = false,
    /// And where it is clipped to the area its border shape draws
    /// (`border-area`): the box round that and its border box, which its
    /// layers are painted over (Blink's `PaintFillLayerBorderAreaFillBox`).
    shaped_paint: ?Area = null,
    /// The natural size a background's layer is sized by while the
    /// pictures of a `-webkit-cross-fade()` are drawn (`backgrounds.
    /// crossFade`, since 1.75): the two's, not each one's own.
    tile_natural: ?pictures_mod.Natural = null,
    /// What a box with a border shape draws of its border, kept while
    /// its background is painted: what `background-clip: border-area`
    /// clips to then (`areaCoverage`).
    shaped_border: ?ShapedBorder = null,
    /// While a box's border is painted as what `background-clip:
    /// border-area` clips to (`areaCoverage`, since 1.73): in black,
    /// whatever its colours - transparent ones too -, its picture not.
    border_mask: bool = false,
    /// The system's accent colour (`AccentColor`): what a field's marks
    /// are drawn in where its `accent-color` is `auto`.
    accent: u32 = 0xFF0075FF,
    /// The multi-column containers a walk for layers is in, innermost
    /// last, each with its border box's corner as their flow has it:
    /// where the layers in their flow are shown (`shownAt`).
    multicols: [most_multicols]Flowing = undefined,
    multicol_depth: usize = 0,
    /// As a piece of a multi-column container's flow is painted: where
    /// it is shown, down the page. A line, or a box painted whole, is
    /// painted in the piece it begins in, all of it - what overflows the
    /// column too (`columns`).
    slice: ?[2]i32 = null,
    /// The multi-column container whose piece `slice` is (since 1.38).
    slice_of: ?*const box_mod.Multicol = null,
    /// The band of that piece (`bandOf`): what a flow root the columns
    /// break is painted within, in each piece it is in (since 1.55).
    band: ?Link = null,
    /// As a piece of a multi-column container's flow down the page is
    /// painted: the band it is shown in (`Span`).
    span: ?Span = null,
    /// What was done to the page's fields; none, and they are drawn as
    /// the page was read.
    forms: ?*const forms_mod.Forms = null,
    /// The caret in the text field with the focus, and what is marked in
    /// it; none.
    caret: ?Caret = null,
    /// Where the boxes of frames are painted, their pages to be painted
    /// there once the list is made (`FramePending`, since 1.75); none,
    /// and a frame shows nothing.
    frames: ?*List(FramePending) = null,
    /// The area of an image map with the focus shown: its ring drawn on
    /// its picture (`backgrounds.areaRing`, since 1.75).
    area_focus: ?*const tree.Node = null,
    /// The boxes above a text whose decorating boxes, up to the flow
    /// root they are in, name no lines on a first formatted line or on
    /// another (`first`), as `decorations` last found them: a text in
    /// one has none drawn.
    bare: [4]?Bare = @splat(null),
    bare_next: usize = 0,
    /// The spacing of the style a text was last painted in
    /// (`spacingIn`).
    spaced: ?Spaced = null,

    /// The boxes the walk for floats (`collectFloats`) finds something
    /// in - a float, or a box whose clip it puts on the walk -, as the
    /// walks for layers (`collect`), which go everywhere it goes, came
    /// upon them: it need not look into any other.
    floating: memory_mod.PointerMap(void) = .{},
    /// The blocks whose lines hold an inline box painted as a layer of
    /// its own, as the walks for layers came upon them: the others' are
    /// painted whole (`ownersOf`).
    layered: memory_mod.PointerMap(void) = .{},
    /// A walk for layers came upon a box whose contents are skipped, and
    /// did not look into it: neither `floating` nor `layered` is known.
    met_skipped: bool = false,
    /// The `z-index` the layers a walk for layers comes upon are put
    /// at, in a block put out of an inline box that makes a stacking
    /// context (`splitZ`); null for their own.
    split_z: ?i32 = null,
    /// That inline box's element (`Layer.split_of`).
    split_owner: ?*const tree.Node = null,
    /// The inline box whose effects a run of layers is painted in once
    /// (`Shared`): its parts' groups without them (`openGroup`).
    shared_effects: ?*const Box = null,
    /// The group item of the stacking context about to be painted
    /// (`context`), where its group does nothing but cut what it holds
    /// to its `clip-path` (`paint_layers.cutsAlone`): its outlines are
    /// cut in a group of their own (`splitForOutlines`). Taken by
    /// `context` as it starts.
    outline_cut: ?Item = null,

    pub const openGroup = paint_layers.openGroup;
    pub const turnLink = paint_layers.turnLink;
    const clipLink = paint_layers.clipLink;
    pub const clipRectArea = paint_layers.clipRectArea;
    pub const ownEffect = paint_layers.ownEffect;
    pub const placer = paint_layers.placer;
    pub const placedOf = paint_layers.placedOf;
    const openSplitGroups = paint_layers.openSplitGroups;
    const splitForOutlines = paint_layers.splitForOutlines;
    pub const blending = paint_layers.blending;
    pub const isolate = paint_layers.isolate;
    pub const clipRectOf = paint_layers.clipRectOf;
    pub const masksOf = paint_layers.masksOf;
    pub const filtersOf = paint_layers.filtersOf;
    pub const openFaded = paint_layers.openFaded;

    pub const fieldFrame = paint_widgets.fieldFrame;
    pub const zoomedButton = paint_widgets.zoomedButton;
    pub const zoomedFrame = paint_widgets.zoomedFrame;
    pub const cornered = paint_widgets.cornered;
    pub const selectArrow = paint_widgets.selectArrow;
    pub const fieldWidget = paint_widgets.fieldWidget;
    pub const addRange = paint_widgets.addRange;
    pub const rangeTicks = paint_widgets.rangeTicks;
    pub const addWidget = paint_widgets.addWidget;
    pub const bars = paint_widgets.bars;
    pub const barsOf = paint_widgets.barsOf;
    pub const grip = paint_widgets.grip;
    pub const mediaContent = paint_widgets.mediaContent;
    pub const pipInterstitial = paint_widgets.pipInterstitial;
    pub const cueBoxes = paint_widgets.cueBoxes;
    pub const mediaControls = paint_widgets.mediaControls;
    pub const mediaThumb = paint_widgets.mediaThumb;
    pub const mediaShadow = paint_widgets.mediaShadow;
    pub const mediaMenu = paint_widgets.mediaMenu;
    pub const menuBar = paint_widgets.menuBar;
    pub const mediaRound = paint_widgets.mediaRound;
    pub const mediaIcon = paint_widgets.mediaIcon;
    pub const mediaText = paint_widgets.mediaText;
    pub const unshown = paint_widgets.unshown;

    pub const rule = paint_borders.rule;
    const gapRules = paint_borders.gapRules;
    pub const sideRule = paint_borders.sideRule;
    const drawOutlines = paint_borders.drawOutlines;
    pub const closeChain = paint_borders.closeChain;
    pub const drawOutline = paint_borders.drawOutline;
    pub const bandRing = paint_borders.bandRing;
    pub const focusRing = paint_borders.focusRing;
    pub const ring = paint_borders.ring;
    pub const outlineOf = paint_borders.outlineOf;
    pub const decorateBox = paint_borders.decorateBox;
    pub const borderLines = paint_borders.borderLines;
    pub const borderShapeOf = paint_borders.borderShapeOf;
    pub const shapeClip = paint_borders.shapeClip;
    pub const regionOf = paint_borders.regionOf;
    pub const shapeSet = paint_borders.shapeSet;
    pub const keepRegion = paint_borders.keepRegion;
    pub const addShaped = paint_borders.addShaped;
    pub const shapedBox = paint_borders.shapedBox;
    const shapedClip = paint_borders.shapedClip;
    pub const shapedOutline = paint_borders.shapedOutline;
    pub const shapedBand = paint_borders.shapedBand;
    pub const roundOf = paint_borders.roundOf;
    pub const roundFill = paint_borders.roundFill;
    pub const addRoundFill = paint_borders.addRoundFill;
    pub const roundBorders = paint_borders.roundBorders;
    pub const boxShadows = paint_borders.boxShadows;
    pub const table = paint_borders.table;
    pub const tableBackground = paint_borders.tableBackground;
    pub const cellContent = paint_borders.cellContent;
    pub const repeatedGroup = paint_borders.repeatedGroup;
    pub const cellBackgrounds = paint_borders.cellBackgrounds;
    pub const tablePart = paint_borders.tablePart;
    pub const behind = paint_borders.behind;
    pub const borders = paint_borders.borders;
    pub const borderImage = paint_borders.borderImage;
    pub const collapsedBorders = paint_borders.collapsedBorders;
    pub const collapsedAcross = paint_borders.collapsedAcross;
    pub const collapsedDown = paint_borders.collapsedDown;

    pub const page = paint_backgrounds.page;
    pub const background = paint_backgrounds.background;
    pub const openPlainGroup = paint_backgrounds.openPlainGroup;
    pub const textClipped = paint_backgrounds.textClipped;
    pub const layerClip = paint_backgrounds.layerClip;
    pub const bgClip = paint_backgrounds.bgClip;
    pub const openLayerClip = paint_backgrounds.openLayerClip;
    pub const areaCoverage = paint_backgrounds.areaCoverage;
    pub const openTextClip = paint_backgrounds.openTextClip;
    pub const closeTextClip = paint_backgrounds.closeTextClip;
    pub const textCoverage = paint_backgrounds.textCoverage;
    pub const gradient = paint_backgrounds.gradient;
    pub const isFixed = paint_backgrounds.isFixed;
    pub const viewportArea = paint_backgrounds.viewportArea;
    pub const openFixed = paint_backgrounds.openFixed;
    pub const openRounded = paint_backgrounds.openRounded;
    pub const closeFixed = paint_backgrounds.closeFixed;
    pub const picture = paint_backgrounds.picture;
    pub const crossFade = paint_backgrounds.crossFade;
    pub const tileSize = paint_backgrounds.tileSize;
    pub const replacedContent = paint_backgrounds.replacedContent;
    pub const svgItems = paint_backgrounds.svgItems;
    pub const openSvgGroup = paint_backgrounds.openSvgGroup;
    pub const svgFiltersOf = paint_backgrounds.svgFiltersOf;
    pub const closeSvgGroup = paint_backgrounds.closeSvgGroup;
    pub const foreignViewShape = paint_backgrounds.foreignViewShape;
    pub const foreignOf = paint_backgrounds.foreignOf;
    pub const viewportLink = paint_backgrounds.viewportLink;
    pub const pictureIn = paint_backgrounds.pictureIn;

    pub const addText = paint_text.addText;
    pub const textShadows = paint_text.textShadows;
    pub const decorate = paint_text.decorate;
    pub const decorateWithin = paint_text.decorateWithin;
    pub const fieldMarks = paint_text.fieldMarks;
    const markerOf = paint_text.markerOf;
    pub const markerRuns = paint_text.markerRuns;
    pub const columnLines = paint_text.columnLines;
    pub const columnText = paint_text.columnText;
    pub const bulletShape = paint_text.bulletShape;
    pub const columnBullet = paint_text.columnBullet;
    pub const bulletAt = paint_text.bulletAt;
    pub const columnDisclosure = paint_text.columnDisclosure;
    pub const firstLineColumn = paint_text.firstLineColumn;
    pub const emphasisMarks = paint_text.emphasisMarks;
    pub const cutColumn = paint_text.cutColumn;
    pub const columnMark = paint_text.columnMark;
    pub const decorationThickness = paint_text.decorationThickness;
    pub const underlineBelow = paint_text.underlineBelow;
    pub const columnDecorationLines = paint_text.columnDecorationLines;
    pub const lines = paint_text.lines;
    pub const lineMark = paint_text.lineMark;
    pub const cutLine = paint_text.cutLine;
    pub const cutIn = paint_text.cutIn;
    pub const addMark = paint_text.addMark;
    pub const keptOf = paint_text.keptOf;
    pub const firstLineBox = paint_text.firstLineBox;
    pub const spacingIn = paint_text.spacingIn;

    pub const decorations = paint_decorations.decorations;
    pub const decoratingBaseline = paint_decorations.decoratingBaseline;
    pub const insetsOf = paint_decorations.insetsOf;
    pub const continuesRun = paint_decorations.continuesRun;
    pub const decorationLines = paint_decorations.decorationLines;
    pub const alongDecorating = paint_decorations.alongDecorating;
    pub const skippingInk = paint_decorations.skippingInk;
    pub const keepPieces = paint_decorations.keepPieces;
    pub const wholePieces = paint_decorations.wholePieces;
    pub const rectIn = paint_decorations.rectIn;
    pub const inkCuts = paint_decorations.inkCuts;
    pub const columnSkipping = paint_decorations.columnSkipping;
    pub const columnLine = paint_decorations.columnLine;
    pub const columnPieces = paint_decorations.columnPieces;
    pub const inkKept = paint_decorations.inkKept;
    pub const decorationLine = paint_decorations.decorationLine;
    pub const decorationPieces = paint_decorations.decorationPieces;

    const Bare = struct { box: *const Box, first: bool };
    pub const ShapedBorder = struct { shaped: fx_mod.Shaped, reach: [4]f32, gx: i32, gy: i32 };
    const Spaced = struct { style: *const css.Style, spacing: seam.Spacing };

    pub fn deinit(p: *Painter) void {
        p.links.deinit(p.memory);
        p.walk.deinit(p.memory);
        p.context_links.deinit(p.memory);
        p.overlays.deinit(p.memory);
        p.outlines.deinit(p.memory);
        p.outline_links.deinit(p.memory);
        p.open_links.deinit(p.memory);
        p.open_ids.deinit(p.memory);
        p.drawn_chain.deinit(p.memory);
        p.wanted_chain.deinit(p.memory);
        p.floating.deinit(p.memory);
        p.layered.deinit(p.memory);
    }

    pub fn add(p: *Painter, item: Item) Error!void {
        if (p.coverage) |owner| {
            switch (item.kind) {
                // The text, opaque, and nothing it is found again by.
                .text => {
                    if (!isAncestorOrSelf(owner, item.box)) return;
                    var t = item;
                    t.colour = 0xFF000000;
                    t.lines = null;
                    return p.list.append(p.memory, t);
                },
                // A decoration's line, as the text's own.
                .rect => {
                    if (!p.coverage_lines) return;
                    var r = item;
                    r.colour = 0xFF000000;
                    return p.list.append(p.memory, r);
                },
                .clip, .unclip, .scroll, .fixed, .sticky, .unshift => {},
                else => return,
            }
        }
        try p.list.append(p.memory, item);
    }

    pub fn rect(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32) Error!void {
        if (p.tint) |t| {
            if (t.colour >> 24 == 0 or w <= 0 or h <= 0) return;
            return p.add(.{ .kind = .rect, .box = box, .x = x +| t.dx, .y = y +| t.dy, .width = w, .height = h, .colour = t.colour, .ink = true });
        }
        // As coverage its shape counts, not its colour.
        if (colour >> 24 == 0 and !p.coverage_lines or w <= 0 or h <= 0) return;
        try p.add(.{ .kind = .rect, .box = box, .x = x, .y = y, .width = w, .height = h, .colour = colour });
    }

    /// A stacking context (CSS 2's appendix E): its box's background and
    /// borders; the stacking contexts in it of negative `z-index`, the
    /// most negative first; the backgrounds and borders of its blocks in
    /// the flow; its floats, each painted whole; its lines; the boxes
    /// positioned in it of `z-index` `auto` or 0 - each painted whole,
    /// those that make no stacking context with what is positioned in
    /// them painted with this one - in the order of the tree; the
    /// stacking contexts of positive `z-index`, the least first. An
    /// inline box's is its part of its block's lines.
    pub fn context(p: *Painter, box: *const Box, x: i32, y: i32, lines_of: ?*const Box) Error!void {
        const mark = p.links.len;
        const overlays_from = p.overlays.len;
        defer p.overlays.len = overlays_from;
        const outlined = p.outlines.len;
        // Its group's, where it is to be split (`outline_cut`); none for
        // the contexts in it.
        const cut = p.outline_cut;
        p.outline_cut = null;
        var layers: List(Layer) = .{};
        defer layers.deinit(p.memory);
        // What is in it, its own clip over it where it has one.
        const base = p.walk.len;
        defer p.walk.len = base;
        if (lines_of == null) try p.pushLinksOf(box, x, y);
        const container = if (lines_of) |b| b else box;
        // Seen through the effects of the inline boxes it is put out of
        // alone: what is positioned in it is painted in their stacking
        // context (`splitZ`), not in it (since 1.78).
        const was_split_z = p.split_z;
        const was_owner = p.split_owner;
        p.split_z = null;
        p.split_owner = null;
        if (lines_of != null or !seenThrough(box)) try p.collect(&layers, box, container, x, y);
        p.split_z = was_split_z;
        p.split_owner = was_owner;
        p.walk.len = base;
        keepPartsTogether(layers.items());
        // In the order of their `z-index`, those alike in the order of
        // the tree.
        std.sort.insertion(Layer, layers.items(), {}, Layer.before);
        orderSplitRuns(layers.items());
        const all = layers.items();
        var shared: Shared = .{};
        if (lines_of) |block| {
            try p.paintUnder(all, &shared);
            try p.inlineLayer(block, box, x, y);
        } else {
            if (box.part == .table) {
                try p.table(box, x, y);
            } else if (isTablePart(box)) {
                // A row group, row or cell its own layer (since 1.75).
                try p.tablePart(box, x, y);
            } else {
                try p.decorate(box, box.style, x, y, box.width, box.height, all_sides, null);
            }
            const own_unit: ?usize = if (p.units) |us| (if (us.len > 0 and us.items()[us.len - 1].box == box and us.items()[us.len - 1].lines_of == null) us.len - 1 else null) else null;
            try p.paintUnder(all, &shared);
            if (own_unit) |o| p.underEnd(o);
            if (box.part != .table and !isTablePart(box)) try p.content(box, x, y);
        }
        // Cut to its `clip-path` each on its own, as Chrome cuts each
        // drawing: its outlines in a group of their own cut so, where
        // nothing of it is painted after them (since 1.74).
        if (cut) |at| {
            const after = for (all) |l| {
                if (l.z >= 0) break true;
            } else false;
            if (p.outlines.len > outlined and !after) try p.splitForOutlines(at);
        }
        try p.drawOutlines(outlined);
        // Its scroll bars over what is positioned in it, but under a box
        // positioned absolutely or `fixed` whose containing block is not
        // in it - painted as if it were its sibling (Blink's reordered
        // overflow controls; since 1.75).
        var barred = lines_of != null;
        for (all, 0..) |l, i| {
            if (l.z < 0) continue;
            if (!barred and escapes(l.box, box)) {
                try p.unshare(&shared);
                try p.bars(box, x, y);
                barred = true;
            }
            try p.share(all, i, &shared);
            try p.layerAndOverlays(l, overlays_from);
        }
        try p.unshare(&shared);
        if (!barred) try p.bars(box, x, y);
        p.links.len = mark;
    }

    /// The layers of negative `z-index` of `all`, a stacking context's,
    /// in their order (`Shared` the runs of them seen through one inline
    /// box's effects).
    fn paintUnder(p: *Painter, all: []const Layer, shared: *Shared) Error!void {
        for (all, 0..) |l, i| {
            if (l.z >= 0) continue;
            try p.share(all, i, shared);
            try p.paintLayer(l);
        }
        try p.unshare(shared);
    }

    /// Before `all[i]` is painted: the run of layers seen through one
    /// inline box's effects before it ended there - its group closed -,
    /// or one begun with it - opened (`Shared`).
    fn share(p: *Painter, all: []const Layer, i: usize, s: *Shared) Error!void {
        if (s.of != null and i >= s.end) try p.unshare(s);
        if (s.of != null or p.fx == null or p.coverage != null) return;
        const of = effectsOf(all[i]) orelse return;
        var j = i + 1;
        while (j < all.len and all[j].z == all[i].z and sameEffects(effectsOf(all[j]), of)) j += 1;
        if (j - i < 2) return;
        s.* = .{ .of = of, .end = j, .blending = p.blending(), .box = all[i].box, .was = p.shared_effects };
        try paint_layers.openSplitGroup(p, of.style, all[i].box, all[i].x, all[i].y);
        p.shared_effects = of;
    }

    /// Such a run's group closed (`share`), if one is open.
    fn unshare(p: *Painter, s: *Shared) Error!void {
        if (s.of == null) return;
        try p.add(.{ .kind = .ungroup, .box = s.box.?, .x = 0, .y = 0 });
        p.fx.?.blending = s.blending;
        p.shared_effects = s.was;
        s.* = .{};
    }

    /// The unit of a stacking context, `own`, with the units of its
    /// layers of negative `z-index` just recorded after it: where they
    /// end, for its content to be found over them (`Unit.under_end`).
    fn underEnd(p: *Painter, own: usize) void {
        const units = p.units orelse return;
        const all = units.items();
        if (all.len <= own + 1) return;
        all[own].under_end = @intCast(all.len);
        const last = &all[all.len - 1];
        all[own].inner = last.content_of;
        last.content_of = @intCast(own + 1);
    }

    /// Whether a box positioned absolutely or `fixed` has its containing
    /// block outside `scroller`, which scrolls.
    fn escapes(b: *const Box, scroller: *const Box) bool {
        if (scroller.scroll == null or !b.out.absolutely()) return false;
        const cb = position.containingBlockOf(b);
        if (cb) |c| {
            if (c == scroller) return false;
        }
        return !position.withinOf(cb, scroller);
    }

    /// A layer, then the resizers painted after it (`Overlay`), of
    /// those its context keeps from `from` on.
    fn layerAndOverlays(p: *Painter, l: Layer, from: usize) Error!void {
        try p.paintLayer(l);
        var i = from;
        while (i < p.overlays.len) : (i += 1) {
            const o = p.overlays.items()[i];
            if (o.after != l.order) continue;
            const chain = p.links.items()[o.chain[0]..][0..o.chain[1]];
            var kept: [most_links]Link = undefined;
            const n = @min(chain.len, most_links);
            @memcpy(kept[0..n], chain[0..n]);
            for (kept[0..n]) |link| try p.openLink(link);
            try p.grip(o.box, o.box.scroll.?, o.x, o.y);
            var k = n;
            while (k > 0) {
                k -= 1;
                try p.closeLink(kept[k]);
            }
        }
    }

    /// Whether a box's resizer is all it shows of its controls, over
    /// what it holds: it scrolls, shows no bars, resizes (`Overlay`).
    fn overlaid(box: *const Box) bool {
        const s = box.scroll orelse return false;
        return !box.flags.hidden and box.style.ui.resize != .none and box.pseudo == .none and s.bar_v == 0 and s.bar_h == 0;
    }

    /// The resizer of `box`, a scroll container whose walk was kept as
    /// `chain`, painted after the last of `layers` - those collected in
    /// it - its stacking context paints that is in it and not under
    /// it: of a `z-index` not below 0, its links through `box`'s.
    fn overlayAfter(p: *Painter, layers: []const Layer, box: *const Box, x: i32, y: i32, chain: [2]usize) Error!void {
        var last: ?Layer = null;
        for (layers) |l| {
            if (l.z < 0 or l.box.flags.top_layer) continue;
            const within = for (p.links.items()[l.chain[0]..][0..l.chain[1]]) |link| {
                if (link.box == box) break true;
            } else false;
            if (!within) continue;
            if (last == null or l.z >= last.?.z) last = l;
        }
        const after = last orelse return;
        try p.overlays.append(p.memory, .{ .box = box, .after = after.order, .x = x, .y = y, .chain = chain });
    }

    /// The walk so far, kept among the chains (`links`).
    fn keepWalk(p: *Painter) Error![2]usize {
        const start = p.links.len;
        try p.links.appendSlice(p.memory, p.walk.items());
        return .{ start, p.links.len - start };
    }

    /// A box painted whole, as if it made a stacking context, but for
    /// what is positioned in it: its background and borders, then its
    /// blocks, floats and lines (`content`), then its scroll bars. A
    /// float, an inline block, a block that begins a formatting context,
    /// a box positioned that makes no stacking context.
    pub fn atomically(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.part == .table) return p.table(box, x, y);
        if (isTablePart(box)) return p.tablePart(box, x, y);
        const outlined = p.outlines.len;
        try p.decorate(box, box.style, x, y, box.width, box.height, all_sides, null);
        try p.content(box, x, y);
        try p.drawOutlines(outlined);
        try p.bars(box, x, y);
    }

    /// What a box holds, within its clip and scrolled where it is cut
    /// off: the backgrounds and borders of its blocks in the flow, its
    /// floats, then its lines - or its picture -, and where it cuts them
    /// off, their outlines.
    fn content(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        // Its contents skipped (`content-visibility`): none drawn.
        if (box.flags.skipped) return;
        // A permission element's icon (since 1.77).
        if (box.pseudo == .permission_icon) return permission_mod.paintIcon(p, box, x, y);
        // A fieldset's rendered legend apart from its content, first, as
        // it comes first in the flow (`apart`).
        if (flow.legendOf(box)) |lg| {
            if (apart(lg)) try p.inlineChild(lg, x, y);
        }
        const opened = try p.openLinksOf(box, x, y);
        const outlined = p.outlines.len;
        try p.gapRules(box, x, y);
        if (box.multicol) |m| {
            try p.columns(box, m, x, y, .all);
        } else {
            try p.blocks(box, x, y);
            try p.floatsOf(box, x, y);
            try p.inlines(box, x, y);
        }
        // Those of what it holds within its clip.
        if (opened != 0) try p.drawOutlines(outlined);
        try p.closeLinks(opened);
    }

    /// A multi-column container's content (`columns.zig`): its rules,
    /// over its background and borders, then each piece of its flow - a
    /// column, a spanner - moved to where it is shown and within its
    /// band there: the first piece's reaching up and the last's down
    /// without end, what overflows them shown. A float is found within
    /// its piece's band. All of it, or for a container painted in the
    /// phases it is in (`paintedWhole`, since 1.56) what of it each
    /// phase paints: its rules and the blocks' backgrounds, its floats,
    /// its lines.
    fn columns(p: *Painter, box: *const Box, m: *const box_mod.Multicol, x: i32, y: i32, phase: enum { all, blocks, floats, inlines }) Error!void {
        if (!box.flags.hidden and (phase == .all or phase == .blocks)) {
            const c = box.style.columns;
            const colour = colourOf(box.style, c.rule_color);
            // Across the page between columns stacked down it, where its
            // flow runs across (since 1.38).
            for (m.rules) |r| {
                try p.sideRule(box, x + r.x, y + r.y, r.width, r.height, colour, ruleStroke(c.rule_style), !m.across);
            }
        }
        // Broken across the columns of a multi-column container it is in
        // (`columns.relay`): in the piece of that one painted, the pieces
        // of its own whose top is shown there alone, each in one (since
        // 1.62).
        const outer: ?Span = if (columns_mod.brokenAcross(box) and !m.across) p.span else null;
        for (m.pieces, 0..) |piece, i| {
            const band = bandOf(box, m, i, x, y) orelse continue;
            const from = if (m.across) band.area.x else band.area.y;
            const to = from +| (if (m.across) band.area.width else band.area.height);
            if (outer) |o| {
                const shown = y +| piece.dy +| piece.top;
                // A spanner's piece in each it reaches into, broken where
                // that one's column ends (`columns.relay`; since 1.74).
                const spanner_piece = piece.height == 0 and piece.bottom > piece.top;
                if (spanner_piece) {
                    if (shown >= o.to or y +| piece.dy +| piece.bottom <= o.from) continue;
                } else if (shown < o.from or shown >= o.to) continue;
            }
            const px = x +| piece.dx;
            const py = y +| piece.dy;
            const outlined = p.outlines.len;
            const was_span = p.span;
            defer p.span = was_span;
            p.span = if (m.across) null else .{ .from = from, .to = to, .m = m, .dy = py };
            if (phase == .all or phase == .blocks) {
                try p.openLink(band);
                try p.blocks(box, px, py);
                // Within the band already, what the tables' headers and
                // footers shown again hold too: no clip more to draw.
                try p.repeatsIn(box, m, piece, px, py, true);
                try p.repeatsIn(box, m, piece, px, py, false);
                try p.closeLink(band);
            }
            if (phase == .all or phase == .floats) {
                const base = p.walk.len;
                try p.walk.append(p.memory, band);
                try p.floatsOf(box, px, py);
                p.walk.len = base;
            }
            if (phase == .all or phase == .inlines) {
                const was = p.slice;
                const was_of = p.slice_of;
                const was_band = p.band;
                // In a piece of a multi-column container it is in - its
                // columns broken across that one's (`columns.relay`) -,
                // what of the piece is in that one's (since 1.62).
                var slice = [2]i32{ from, to };
                if (was) |o| {
                    if (was_of) |om| {
                        if (om.across == m.across) {
                            slice = .{ @max(from, o[0]), @min(to, o[1]) };
                        }
                    }
                }
                if (slice[1] > slice[0]) {
                    p.slice = slice;
                    p.slice_of = m;
                    p.band = band;
                    try p.inlines(box, px, py);
                    p.slice = was;
                    p.slice_of = was_of;
                    p.band = was_band;
                }
            }
            // The outlines of what is shown in the piece, round what of
            // it is: a box broken has one round each of its parts - one
            // of no height in the piece it is in (since 1.70), where a
            // column ends the one its box is found in (`box.pieceOfEmpty`,
            // `columns.emptyShown`; since 1.70's review).
            var kept = outlined;
            for (p.outlines.items()[outlined..]) |o| {
                const start = if (m.across) o.area.x else o.area.y;
                const t = @max(start, from);
                const b = @min(start +| (if (m.across) o.area.width else o.area.height), to);
                if (b < t) continue;
                if (b == t) {
                    if (start < from or start > to) continue;
                    if (m.across or (start > from and start < to)) {
                        if (start == to) continue;
                    } else {
                        const at = start -| y -| piece.dy;
                        if (box_mod.pieceOfEmpty(m, at, columns_mod.emptyShown(o.box)) != i) continue;
                    }
                }
                var part = o;
                if (m.across) {
                    part.area.x = t;
                    part.area.width = b - t;
                } else {
                    part.area.y = t;
                    part.area.height = b - t;
                }
                p.outlines.items()[kept] = part;
                kept += 1;
            }
            p.outlines.len = kept;
        }
    }

    /// Whether what is at (`x`, `y`) on the page, `width` wide, begins
    /// outside the piece of a multi-column container's flow painted
    /// (`slice`): its top - or its left, or right, where the flow runs
    /// across (`box.Multicol.startOf`, since 1.38).
    pub fn outsideSlice(p: *const Painter, x: i32, y: i32, width: i32) bool {
        const sl = p.slice orelse return false;
        const at = if (p.slice_of) |m| m.startOf(x, y, width) else y;
        return at < sl[0] or at >= sl[1];
    }

    /// Where a box whose border box is at (`x`, `y`) in the flow of the
    /// multi-column containers the walk is in is shown: moved by the
    /// piece it is in of each, the innermost first.
    fn shownAt(p: *const Painter, x: i32, y: i32) [2]i32 {
        return p.shownThrough(x, y, p.multicol_depth);
    }

    /// How far down the boxes positioned relatively in the flow of the
    /// innermost multi-column container the walk is in move `b` from
    /// where the flow put it (`box.relDown`; since 1.71's review).
    fn relDownIn(p: *const Painter, b: *const Box) i32 {
        if (p.multicol_depth == 0) return 0;
        const f = p.multicols[p.multicol_depth - 1];
        return box_mod.relDown(f.box.multicol.?, f.box, b);
    }

    /// Where a box at (`x`, `y`), `rd` down from where the innermost
    /// container's flow put it (`relDownIn`), is shown (`shownAt`): moved
    /// by the piece of that flow it is in there, as Chrome 159 shows a
    /// box positioned relatively in the column the flow puts it in.
    fn shownAtDown(p: *const Painter, x: i32, y: i32, rd: i32) [2]i32 {
        if (rd == 0) return p.shownAt(x, y);
        const depth = p.multicol_depth;
        const f = p.multicols[depth - 1];
        const d = box_mod.shiftOf(f.box.multicol.?, x -| f.x, y -| rd -| f.y);
        return p.shownThrough(x +| d[0], y +| d[1], depth - 1);
    }

    /// Where a box at (`x`, `y`) in the flow of the outermost `depth` of
    /// the multi-column containers the walk is in is shown.
    fn shownThrough(p: *const Painter, x: i32, y: i32, depth: usize) [2]i32 {
        var at = [2]i32{ x, y };
        var i = depth;
        while (i > 0) {
            i -= 1;
            const f = p.multicols[i];
            // Saturating, as the layout's sizes are.
            const d = box_mod.shiftOf(f.box.multicol.?, at[0] -| f.x, at[1] -| f.y);
            at[0] +|= d[0];
            at[1] +|= d[1];
        }
        return at;
    }

    /// The pieces of the innermost multi-column container the walk is in
    /// that a layer reaches into, its border box (`x`, `y`) in the flow
    /// and `width` by `height`: from which to which, where more than one.
    fn piecesOver(p: *const Painter, x: i32, y: i32, width: i32, height: i32) ?[2]usize {
        if (p.multicol_depth == 0) return null;
        const f = p.multicols[p.multicol_depth - 1];
        const m = f.box.multicol.?;
        const long = if (m.across) width else height;
        if (long <= 0) return null;
        const top_ = if (m.across) x -| f.x else y -| f.y;
        const end = top_ +| long;
        var first: ?usize = null;
        var last: usize = 0;
        for (m.pieces, 0..) |piece, i| {
            if (!m.bandHolds(i, top_, end) or piece.bottom <= piece.top) continue;
            if (first == null) first = i;
            last = i;
        }
        const a = first orelse return null;
        return if (last > a) .{ a, last + 1 } else null;
    }

    /// What of the flow an inline box's layer, painted on the lines of
    /// `block` - its border box at (`x`, `y`) in the flow -, reaches
    /// over: the block and its lines. Those of a multi-column container
    /// run on past its border box, its columns' height (`piecesOver`),
    /// as far as its flow goes: a box positioned relatively there is
    /// painted in every column its lines are in, as Chrome 159 paints
    /// it (css-position's position-absolute-in-inline-011).
    fn linesReach(block: *const Box, x: i32, y: i32) [4]i32 {
        var r = [4]i32{ x, y, block.width, block.height };
        const ls = block.lines orelse return r;
        if (ls.lines.len == 0) return r;
        if (ls.frame.vertical()) {
            const cx = block.border[left] +| block.padding[left];
            var lo: i32 = 0;
            var hi: i32 = block.width;
            for (ls.lines) |ln| {
                lo = @min(lo, cx +| ln.x);
                hi = @max(hi, cx +| ln.x +| ln.width);
            }
            r[0] = x +| lo;
            r[2] = hi -| lo;
        } else {
            const last = ls.lines[ls.lines.len - 1];
            r[3] = @max(block.height, block.border[top] +| block.padding[top] +| last.top +| last.height);
        }
        return r;
    }

    /// The pieces a box positioned absolutely in the innermost
    /// multi-column container the walk is in is broken across, its
    /// border box `y` down the page in the flow, and what it holds
    /// (`columns.spreadEnd`): from the column its top is in on, each
    /// as high as the columns are (`Piece.height`), in the columns of
    /// its set after it - not where the flow goes on, below what cannot
    /// break, nor past a spanner - and in more columns past the set's
    /// last, as Chrome 159 breaks what is out of the flow by its
    /// fragmentainers' height alone (`columns.Spread`; css-break's
    /// out-of-flow-in-multicolumn-*, fieldset-009; since 1.55, every
    /// container since 1.62). Into `list`, after the pieces before that
    /// column as they are, and `m`, the container's with them; from
    /// which to which. Null where it is within one column, where the
    /// flow runs across, where its top is in a spanner.
    fn spreadOver(p: *const Painter, list: *List(box_mod.Piece), m: *box_mod.Multicol, c: *const Box, y: i32) Error!?[2]usize {
        if (p.multicol_depth == 0) return null;
        const f = p.multicols[p.multicol_depth - 1];
        const own = f.box.multicol.?;
        const top_ = y -| f.y;
        var end = columns_mod.spreadEnd(f.box, c, top_);
        // A stacking context: round what is positioned in it too, which
        // it paints (`columns.positionedHeld`; since 1.74).
        var from = top_;
        if (c.flags.stacking) {
            if (columns_mod.positionedHeld(f.box, c, top_)) |held| {
                from = @min(from, held[0]);
                end = @max(end, held[1]);
            }
        }
        if (end <= top_) return null;
        var sp = columns_mod.spread(own, from) orelse return null;
        const k = sp.i;
        try list.appendSlice(p.memory, own.pieces[0..k]);
        var first: ?usize = null;
        var n: u32 = 0;
        while (n < columns_mod.most_spread) : (n += 1) {
            const piece = sp.next();
            if (first == null and from < piece.bottom) first = list.len;
            try list.append(p.memory, piece);
            if (piece.bottom >= end) break;
        }
        const a = first orelse list.len - 1;
        // Within the column its top is in: shown as the flow is there.
        if (a == k and list.len == k + 1) {
            list.clear();
            return null;
        }
        // Cut off by a box around it past its end: the last piece not
        // reaching on (`bandOf`) - one of nothing after it.
        const shown = list.len;
        if (end < columns_mod.reachOf(c, top_)) {
            var past = list.items()[shown - 1];
            past.top = past.bottom;
            try list.append(p.memory, past);
        }
        m.* = own.*;
        m.pieces = list.items();
        return .{ a, shown };
    }

    /// Whether a table's header or footer is shown again in a piece of a
    /// multi-column container's flow (`repeatsIn`).
    fn repeatsHere(m: *const box_mod.Multicol, piece: box_mod.Piece) bool {
        for (m.repeats) |r| {
            if (r.y >= piece.top and r.y < piece.bottom) return true;
        }
        return false;
    }

    /// The tables' header and footer row groups shown again in a piece
    /// of a multi-column container's flow (`box.Repeat`, since 1.74):
    /// each whose place is in it, moved there from where its table has
    /// it - `backgrounds` what it paints with the blocks' backgrounds, else the
    /// rest (`repeatedGroup`). The piece shown at (`px`, `py`).
    fn repeatsIn(p: *Painter, box: *const Box, m: *const box_mod.Multicol, piece: box_mod.Piece, px: i32, py: i32, backgrounds: bool) Error!void {
        if (!repeatsHere(m, piece)) return;
        for (m.repeats) |r| {
            if (r.y < piece.top or r.y >= piece.bottom) continue;
            const t = r.box.parent orelse continue;
            if (t.flags.hidden or r.box.flags.hidden) continue;
            const o = position.originIn(t, box);
            const dy = r.y -| (o[1] +| r.box.y);
            try p.repeatedGroup(t, r.box, px +| o[0], py +| o[1] +| dy, backgrounds);
        }
    }

    /// How far the `depth` multi-column containers around the innermost
    /// one the walk is in, `f`, move what is shown in its piece `piece`:
    /// each by the piece of its own the place that piece is shown at is
    /// in - not the one its corner is in -, as a container broken across
    /// another's columns (`columns.relay`) shows each of its rows in a
    /// column of that one (css-break's out-of-flow-in-multicolumn-016;
    /// since 1.74).
    fn movedAround(p: *const Painter, f: Flowing, piece: box_mod.Piece, across: bool, depth: usize) [2]i32 {
        const start = [2]i32{ f.x +| piece.dx +| (if (across) piece.top else 0), f.y +| piece.dy +| (if (across) 0 else piece.top) };
        var at = start;
        var i = depth;
        while (i > 0) {
            i -= 1;
            const g = p.multicols[i];
            const gm = g.box.multicol.?;
            if (gm.pieces.len == 0) continue;
            const pj = gm.pieces[pieceIndexAt(gm, at[0] -| g.x, at[1] -| g.y)];
            at[0] +|= pj.dx;
            at[1] +|= pj.dy;
        }
        return .{ at[0] -| start[0], at[1] -| start[1] };
    }

    /// The pieces of the innermost multi-column container the walk is in
    /// that a stacking context in its flow, `c` - its border box `y` down
    /// the page in the flow -, paints in where what is positioned in it
    /// reaches past its own pieces (`columns.positionedHeld`): its
    /// container's, the last column of its set going on in more columns
    /// past it as far as that reaches (`columns.Spread`), as Blink lays
    /// out the fragments of the containing block of what is out of the
    /// flow (css-break's abspos-in-opacity-002/003, out-of-flow-in-
    /// multicolumn-030; since 1.74) - an inline box's too, `y` and
    /// `height` those of the lines it is on then (`linesReach`; out-of-
    /// flow-in-multicolumn-086; since 1.78). Into `list` and `m` as
    /// `spreadOver` puts them; from which to which. Null where it is no
    /// wider than its own pieces.
    fn spreadHeld(p: *const Painter, list: *List(box_mod.Piece), m: *box_mod.Multicol, c: *const Box, y: i32, height: i32) Error!?[2]usize {
        if (p.multicol_depth == 0) return null;
        const f = p.multicols[p.multicol_depth - 1];
        const own = f.box.multicol.?;
        if (own.across or own.back or own.pieces.len == 0) return null;
        const top_ = y -| f.y;
        const held = columns_mod.positionedHeld(f.box, c, top_) orelse return null;
        const own_end = top_ +| height;
        if (held[0] >= top_ and held[1] <= own_end) return null;
        const from = @min(top_, held[0]);
        const end = @max(own_end, held[1]);
        try list.appendSlice(p.memory, own.pieces);
        const last = own.pieces.len - 1;
        if (end > own.pieces[last].bottom and own.pieces[last].height > 0) {
            var sp = columns_mod.Spread{ .pieces = own.pieces, .i = last, .at = own.pieces[last].top };
            list.items()[last] = sp.next();
            var n: u32 = 0;
            while (n < columns_mod.most_spread and list.items()[list.len - 1].bottom < end) : (n += 1) {
                try list.append(p.memory, sp.next());
            }
        }
        var first: usize = list.len - 1;
        var stop: usize = list.len;
        for (list.items(), 0..) |piece, i| {
            if (from < piece.bottom) {
                first = @min(first, i);
            }
            if (piece.top >= end and i > first) {
                stop = i;
                break;
            }
        }
        if (stop <= first + 1) {
            list.clear();
            return null;
        }
        m.* = own.*;
        m.pieces = list.items();
        return .{ first, stop };
    }

    /// How many of the multi-column containers the walk is in, from the
    /// outermost, hold `cb` in their flow: a box positioned absolutely in
    /// it is shown through their pieces, not those of the others.
    fn multicolsAround(p: *const Painter, cb: ?*const Box) usize {
        const b = cb orelse return 0;
        var n: usize = 0;
        while (n < p.multicol_depth) : (n += 1) {
            const m = p.multicols[n].box;
            if (m == b or !isAncestorOrSelf(m, b)) break;
        }
        return n;
    }

    /// The backgrounds and borders of the blocks in the flow inside
    /// `box`: not those painted whole - floats, those positioned, those
    /// `paintedWhole`. A block that begins a formatting context its own
    /// is painted here as the others are (since 1.56): its background,
    /// then its scroll bars, as Blink paints those of a box that scrolls
    /// with its background (`PaintOverflowControls`), then the blocks in
    /// it within its clip - a table's cells' backgrounds and the blocks in
    /// them, its collapsed borders (`tableBackground`), a multi-column
    /// container's column rules and the blocks in each piece of its flow
    /// (`columns`).
    pub fn blocks(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.flags.lines) return;
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != .block or isLayer(c) or c.out.floats() or paintedWhole(c) or c.flags.clamped) continue;
            const cx = x +| c.x;
            const cy = y +| c.y;
            if (c.part == .table) {
                try p.tableBackground(c, cx, cy);
                continue;
            }
            try p.decorate(c, c.style, cx, cy, c.width, c.height, all_sides, null);
            try p.bars(c, cx, cy);
            // A frameset's borders between its frames (since 1.75).
            if (frameset_mod.isFrameset(c)) try frameset_mod.paintBorders(p, c, cx, cy);
            const opened = try p.openLinksOf(c, cx, cy);
            try p.gapRules(c, cx, cy);
            if (c.multicol) |m| try p.columns(c, m, cx, cy, .blocks) else try p.blocks(c, cx, cy);
            try p.closeLinks(opened);
        }
    }

    /// The floats inside `box` that are not inside another float, a box
    /// positioned or one painted whole, each painted whole in the order
    /// of the tree, within the clips between.
    pub fn floatsOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        var floats: List(Layer) = .{};
        defer floats.deinit(p.memory);
        const mark = p.links.len;
        const base = p.walk.len;
        try p.clampLink(box, y);
        try p.collectFloats(&floats, box, x, y);
        p.walk.len = base;
        for (floats.items()) |l| {
            if (!l.columns) {
                try p.paintLayer(l);
                continue;
            }
            // A multi-column container painted in the phases it is in:
            // its floats, those in each piece of its flow (`columns`).
            // Its chain read by place, as what is kept past it grows.
            for (0..l.chain[1]) |k| try p.openLink(p.links.items()[l.chain[0] + k]);
            try p.columns(l.box, l.box.multicol.?, l.x, l.y, .floats);
            var k = l.chain[1];
            while (k > 0) {
                k -= 1;
                try p.closeLink(p.links.items()[l.chain[0] + k]);
            }
        }
        p.links.len = mark;
    }

    /// A line-clamp container cuts the floats in it off at its
    /// content's block-end edge, where its lines are clamped, and
    /// nowhere else (CSS Overflow 4's `line-clamp`): onto the walk, for
    /// one whose lines are clamped, its border box's top at `y`.
    fn clampLink(p: *Painter, box: *const Box, y: i32) Error!void {
        if (!box.flags.clamps) return;
        const far = std.math.maxInt(i32) / 4;
        const end = y + box.border[top] + box.padding[top] + box.contentHeight();
        try p.walk.append(p.memory, .{ .box = box, .kind = .clip, .area = .{ .x = -far, .y = -far, .width = 2 * far, .height = end + far } });
    }

    fn collectFloats(p: *Painter, out: *List(Layer), box: *const Box, ox: i32, oy: i32) Error!void {
        // Nothing in it to find: the walks for layers came upon nothing
        // there - but for coverage, which paints the stacking contexts
        // in the flow, perhaps before their own walk.
        if (p.coverage == null and !p.met_skipped and p.floating.get(box) == null) return;
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .text or c.kind == .line_break or isLayer(c) or c.flags.clamped) continue;
            const inline_ = c.kind == .@"inline";
            const cx = if (inline_) ox else ox +| c.x;
            const cy = if (inline_) oy else oy +| c.y;
            if (c.out.floats()) {
                const start = p.links.len;
                try p.links.appendSlice(p.memory, p.walk.items());
                try out.append(p.memory, .{ .box = c, .x = cx, .y = cy, .chain = .{ start, p.links.len - start } });
                continue;
            }
            if (c.kind == .inline_block or (c.kind == .block and paintedWhole(c))) continue;
            // A table's cell its table leaves out, or cuts off where rows
            // or columns are collapsed (`cellContent`).
            if (c.part == .cell and c.cell.gone) continue;
            const base = p.walk.len;
            if (c.part == .cell and c.cell.clipped) try p.walk.append(p.memory, .{ .box = c, .kind = .clip, .area = .{ .x = cx, .y = cy, .width = c.width, .height = c.height } });
            if (!inline_) try p.pushLinksOf(c, cx, cy);
            // A multi-column container painted in the phases it is in
            // (`paintedWhole`): its floats found in the pieces of its flow,
            // in the order of the tree.
            if (c.kind == .block and c.multicol != null) {
                if (p.coverage != null or p.met_skipped or p.floating.get(c) != null) {
                    const start = p.links.len;
                    try p.links.appendSlice(p.memory, p.walk.items());
                    try out.append(p.memory, .{ .box = c, .x = cx, .y = cy, .chain = .{ start, p.links.len - start }, .columns = true });
                }
                p.walk.len = base;
                continue;
            }
            try p.clampLink(c, cy);
            try p.collectFloats(out, c, cx, cy);
            p.walk.len = base;
        }
    }

    /// What a MathML box draws besides its text and its CSS paint
    /// (`Box.marks`, since 1.53): its rules filled, its glyphs drawn,
    /// in its colour, as Chrome's `MathMLPainter` paints them in the
    /// foreground. Nothing of a box laid out but not drawn.
    fn mathMarks(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.flags.hidden) return;
        const colour = box.style.text.color.argb;
        for (box.marks) |m| switch (m) {
            .rule => |r| {
                // Snapped to whole pixels where it is on the page, then
                // moved up by half its height so snapped, as Chrome's
                // `PaintBar` draws a bar.
                const x0 = snapped(x + r.x);
                const y0 = snapped(y + r.y);
                const w = snapped(x + r.x + r.width) - x0;
                const h = snapped(y + r.y + r.height) - y0;
                const up = @divTrunc(@divTrunc(h, seam.unit), 2) * seam.unit;
                try p.rect(box, x0, y0 - up, w, h, colour);
            },
            .glyphs => |g| {
                const d = try math_paint.drawn(p.layout, g, x, y) orelse continue;
                if (colour >> 24 == 0 and p.coverage == null) continue;
                try p.add(.{
                    .kind = .text,
                    .box = box,
                    .x = d.x,
                    .y = d.y,
                    .width = d.width,
                    .height = d.height,
                    .colour = colour,
                    .font = d.face.font,
                    .glyphs = g.glyphs,
                    .glyph_origin = .{ x - d.x, y - d.y },
                });
            },
        };
    }

    /// Its lines, its marker, its picture; the boxes in it that begin
    /// formatting contexts of their own painted whole, where they stand.
    pub fn inlines(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.marks.len > 0) try p.mathMarks(box, x, y);
        if (box.marker) |marker| {
            const shown = !p.outsideSlice(x +| marker.x, y +| marker.y, marker.width);
            if (box.flags.marker_outside and shown) try p.markerOf(box, marker, x, y);
        }
        if (box.flags.replaced) return p.replacedContent(box, x, y);
        if (box.flags.lines) return p.lines(box, x, y, null);
        if (box_mod.holdsItems(box) and ordered(box)) return p.itemsInOrder(box, x, y);
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (apart(c)) continue;
            try p.inlineChild(c, x, y);
        }
    }

    fn inlineChild(p: *Painter, c: *const Box, x: i32, y: i32) Error!void {
        if (c.kind != .block or c.out.floats() or c.flags.clamped) return;
        // As coverage, a layer in the flow too - one positioned
        // relatively, one a stacking context -, not one taken out
        // of it.
        if (isLayer(c) and (p.coverage == null or c.out.absolutely())) return;
        const cx = x +| c.x;
        const cy = y +| c.y;
        if (paintedWhole(c) or c.flags.replaced) {
            // A flow root the columns break (`columns.breakable`, as
            // Chrome 158 breaks a fieldset, `display: flow-root`):
            // painted in each piece of them it, or what overflows it,
            // reaches into, within that piece's band, what it holds by
            // the piece as the blocks in the flow are (since 1.55).
            if (p.band) |band| {
                const m = p.slice_of.?;
                const sl = p.slice.?;
                const lo = if (m.across) cx else cy;
                var hi = lo +| (if (m.across) c.width else c.height);
                const breaks = !c.flags.replaced and columns_mod.breakable(c);
                // What overflows it - its floats too (since 1.70).
                if (breaks and !m.across) hi = @max(hi, cy +| @max(columns_mod.lowestIn(c, 0), columns_mod.floatsLowIn(c, 0, false)));
                if (breaks and (lo < sl[0] or hi > sl[1])) {
                    if (hi <= sl[0] or lo >= sl[1]) return;
                    try p.openLink(band);
                    try p.atomically(c, cx, cy);
                    try p.closeLink(band);
                    return;
                }
            }
            // Else in the piece of the columns it begins in, all of it.
            if (p.outsideSlice(cx, cy, c.width)) return;
            const was = p.slice;
            const was_band = p.band;
            p.slice = null;
            p.band = null;
            defer {
                p.slice = was;
                p.band = was_band;
            }
            if (paintedWhole(c)) try p.atomically(c, cx, cy) else try p.inlines(c, cx, cy);
        } else if (c.part == .table) {
            // A table painted in the phases it is in: the rest of its
            // cells' content, their floats painted with the others.
            try p.cellContent(c, cx, cy, .foreground);
        } else {
            // A fieldset's rendered legend apart from its content, first,
            // as it comes first in the flow (`apart`).
            if (flow.legendOf(c)) |lg| {
                if (apart(lg)) try p.inlineChild(lg, cx, cy);
            }
            const opened = try p.openLinksOf(c, cx, cy);
            // As coverage, a layer's floats with it: the walk for floats
            // passes it by (`collectFloats`).
            if (p.coverage != null and isLayer(c) and c.multicol == null) try p.floatsOf(c, cx, cy);
            if (c.multicol) |m| try p.columns(c, m, cx, cy, if (p.coverage != null and isLayer(c)) .all else .inlines) else try p.inlines(c, cx, cy);
            try p.closeLinks(opened);
        }
    }

    /// A flex or grid container's items in the order `order` gives them,
    /// the tree's where it gives the same (CSS Display 3's 3.1).
    fn itemsInOrder(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        var list = List(*const Box){};
        defer list.deinit(p.memory);
        var child = box.first;
        while (child) |c| : (child = c.next) try list.append(p.memory, c);
        std.sort.insertion(*const Box, list.items(), {}, orderedBefore);
        for (list.items()) |c| try p.inlineChild(c, x, y);
    }

    /// The layers of a stacking context: the boxes inside `box` that
    /// make stacking contexts of their own - not looked into -, and
    /// those positioned that make none - looked into -, each with the
    /// clips between, but for those a box positioned absolutely escapes:
    /// those not around its containing block. `container` is the block
    /// whose border box `box`'s children are placed in, at (`ox`, `oy`).
    fn collect(p: *Painter, out: *List(Layer), box: *const Box, container: *const Box, ox: i32, oy: i32) Error!void {
        if (box.flags.skipped) {
            p.met_skipped = true;
            return;
        }
        // In a multi-column container's flow: shown where its pieces are.
        const entered = box.multicol != null and p.multicol_depth < most_multicols;
        if (entered) {
            p.multicols[p.multicol_depth] = .{ .box = box, .x = ox, .y = oy };
            p.multicol_depth += 1;
        }
        defer if (entered) {
            p.multicol_depth -= 1;
        };
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .text or c.kind == .line_break or c.flags.clamped) continue;
            // Hidden by its `position-visibility` (`anchor.zig`, 1.72).
            if (c.anchor_hidden) continue;
            // A drawn `<foreignObject>` is painted where its `<svg>` draws
            // it (`svgItems`), nowhere else (since 1.59).
            if (c.foreign != null) continue;
            if (c.out.floats() or (c.flags.clips and !c.flags.flow_root)) try p.markFloating(box);
            const inline_ = c.kind == .@"inline";
            // Put out of an inline box that makes a stacking context: it
            // and what is in it at that one's `z-index` (`splitZ`).
            const was_split_z = p.split_z;
            const was_owner = p.split_owner;
            defer p.split_z = was_split_z;
            defer p.split_owner = was_owner;
            if (!inline_ and c.split_from != null) {
                if (splitContext(c)) |sc| {
                    p.split_z = splitZ(c);
                    p.split_owner = sc.node;
                }
            }
            const cx = if (inline_) ox else ox +| c.x;
            const cy = if (inline_) oy else oy +| c.y;
            // Where it is shown, and its layers and clips: through the
            // pieces of the multi-column containers it is in - those its
            // containing block is in, for a box positioned absolutely.
            const depth = p.multicol_depth;
            defer p.multicol_depth = depth;
            if (depth > 0 and c.out.absolutely()) p.multicol_depth = p.multicolsAround(position.containingBlockOf(c));
            // A fieldset's rendered legend, and what it holds, through
            // those around the fieldset alone (`apart`).
            if (entered and apart(c)) p.multicol_depth = depth - 1;
            // Positioned relatively in the innermost one's flow, or in a
            // box that is: in the piece of it the flow puts it in, moved
            // from there (`relDownIn`; since 1.71's review).
            const rd = p.relDownIn(if (inline_) container else c);
            const at = if (p.multicol_depth > 0) p.shownAtDown(cx, cy, rd) else [2]i32{ cx, cy };
            // A fieldset's rendered legend outside what cuts its content
            // off and scrolls it (`apart`): without the fieldset's
            // links, put back after.
            const walk_len = p.walk.len;
            var hidden: [3]Link = undefined;
            var hid: usize = 0;
            if (box.flags.clips and apart(c)) {
                while (hid < hidden.len and p.walk.len > 0 and p.walk.items()[p.walk.len - 1].box == box) : (hid += 1) {
                    hidden[hid] = p.walk.items()[p.walk.len - 1];
                    p.walk.len -= 1;
                }
            }
            defer if (hid > 0) {
                p.walk.len = walk_len;
                for (hidden[0..hid], 1..) |link, k| p.walk.items()[walk_len - k] = link;
            };
            const base = p.walk.len;
            defer p.walk.len = base;
            if (isLayer(c)) {
                if (inline_) try p.layered.put(p.memory, container, {});
                // Its chain: the walk's, less what it escapes, and the
                // viewport's scroll, or the sticky offset, it keeps to.
                const start = p.links.len;
                if (c.out.absolutely()) {
                    const cb = position.containingBlockOf(c);
                    if (c.out == .fixed and cb == null) {
                        // Where the page has them: the `clip`s around it
                        // (1.72), then the viewport's place.
                        for (p.walk.items()) |link| {
                            if (link.css_clip) try p.links.append(p.memory, link);
                        }
                        try p.links.append(p.memory, .{ .box = c, .kind = .fixed });
                    } else {
                        for (p.walk.items()) |link| {
                            if (link.css_clip or (cb != null and isAncestorOrSelf(link.box, cb.?))) try p.links.append(p.memory, link);
                        }
                    }
                } else {
                    try p.links.appendSlice(p.memory, p.walk.items());
                }
                // Its own `clip`, where it makes no stacking context whose
                // group it cuts (`clipRectOf`): around it and what it holds.
                if (!c.flags.stacking) {
                    if (p.clipRectArea(c, at[0], at[1])) |area| try p.links.append(p.memory, .{ .box = c, .kind = .clip, .area = area, .css_clip = true });
                }
                if (c.style.layout.position == .sticky and c.sticky != null) try p.links.append(p.memory, .{ .box = c, .kind = .sticky });
                const chain = [2]usize{ start, p.links.len - start };
                const own_z = if (c.flags.top_layer) std.math.maxInt(i32) else if (c.flags.stacking and !c.style.layout.z_index_auto and (c.flags.positioned or isItem(c))) c.style.layout.z_index else 0;
                const z = if (c.flags.top_layer) own_z else p.split_z orelse own_z;
                const inner_z = if (p.split_z != null and !c.flags.top_layer) own_z else 0;
                // Its parts, a stacking inline box's broken by a block
                // put out of it, or one in such a block: in that one's
                // order (`orderSplitRuns`).
                const split_of: ?*const tree.Node = if (c.flags.top_layer) null else if (p.split_z != null) p.split_owner else if (inline_ and c.flags.stacking and (c.flags.split_start or c.flags.split_end)) c.node else null;
                // Broken across the pieces of the multi-column container
                // it is in: one in each, within its band there.
                var reach: [4]i32 = if (inline_) linesReach(container, ox, oy -| rd) else .{ cx, cy -| rd, c.width, c.height };
                // Transformed: a fragment in each piece what it holds
                // reaches, overflowing it too (`Fragment`) - down a page
                // yet, and not only moved: moved, its relatively placed
                // boxes moved back stay in their piece (transform-003).
                // Its flow across - `vertical-rl` - too, as Chrome 159
                // turns each fragment there.
                const turned = !inline_ and c.flags.stacking and p.multicol_depth > 0 and
                    if (p.placedOf(c).matrix) |tm| !(tm.a == 1 and tm.b == 0 and tm.c == 0 and tm.d == 1) else false;
                if (turned and !p.multicols[p.multicol_depth - 1].box.multicol.?.across) reach[3] = @max(reach[3], columns_mod.reachOf(c, reach[1]) -| reach[1]);
                // One positioned absolutely by the columns' height alone
                // (`spreadOver`, since 1.55; every one since 1.62).
                var spread: List(box_mod.Piece) = .{};
                defer spread.deinit(p.memory);
                var spread_m: box_mod.Multicol = .{};
                const spread_range = if (c.out.absolutely() and !inline_ and p.multicol_depth > 0 and columns_mod.brokenBy(p.multicols[p.multicol_depth - 1].box, c)) try p.spreadOver(&spread, &spread_m, c, reach[1]) else if (!c.out.absolutely() and c.flags.stacking and p.multicol_depth > 0) try p.spreadHeld(&spread, &spread_m, c, reach[1], reach[3]) else null;
                if (spread_range orelse p.piecesOver(reach[0], reach[1], reach[2], reach[3])) |range| {
                    const f = p.multicols[p.multicol_depth - 1];
                    const m = if (spread_range != null) &spread_m else f.box.multicol.?;
                    for (range[0]..range[1]) |k| {
                        const piece = m.pieces[k];
                        // Where the piece is shown through the
                        // containers around this one (`movedAround`).
                        const d = p.movedAround(f, piece, m.across, p.multicol_depth - 1);
                        const band = bandOf(f.box, m, k, f.x +| d[0], f.y +| d[1] +| rd) orelse continue;
                        const s0 = p.links.len;
                        try p.links.reserve(p.memory, chain[1] + 1);
                        for (0..chain[1]) |i| {
                            const link = p.links.items()[chain[0] + i];
                            if (spread_range != null) {
                                // A box around it in the flow that cuts
                                // it off: by its piece in this column
                                // alone, none where it has none, as
                                // Chrome 159 clips what is out of the
                                // flow in a fragmentainer (since 1.62).
                                if (link.kind == .clip) {
                                    if (link.box != f.box and isAncestorOrSelf(f.box, link.box)) {
                                        const ly = columns_mod.flowTop(f.box, link.box);
                                        if (ly >= piece.bottom or ly +| link.box.height <= piece.top) continue;
                                        const was = box_mod.shiftOf(f.box.multicol.?, 0, ly);
                                        var moved = link;
                                        moved.area.x +|= piece.dx -| was[0];
                                        moved.area.y +|= piece.dy -| was[1];
                                        try p.links.append(p.memory, moved);
                                        continue;
                                    }
                                }
                            }
                            try p.links.append(p.memory, link);
                        }
                        if (!turned) try p.links.append(p.memory, band);
                        const at_k = [2]i32{ cx +| piece.dx +| d[0], cy +| piece.dy +| d[1] };
                        // Its part in the piece: from where it or the
                        // piece begins to where either ends.
                        // piece's, the first and last's running on as
                        // their bands do (`bandOf`) - along the flow.
                        const top_ = if (m.across) reach[0] -| f.x else reach[1] -| f.y;
                        const long = if (m.across) c.width else c.height;
                        const lo = if (if (m.back) k + 1 == m.pieces.len else k == 0) std.math.minInt(i32) else piece.top;
                        const hi = if (if (m.back) k == 0 else k + 1 == m.pieces.len) std.math.maxInt(i32) else piece.bottom;
                        const y0 = std.math.clamp(top_, lo, @max(lo, hi));
                        const y1 = std.math.clamp(top_ +| long, y0, @max(y0, hi));
                        const lines_at = [2]i32{ ox +| piece.dx +| d[0], oy +| piece.dy +| d[1] };
                        try out.append(p.memory, .{
                            .box = c,
                            .x = if (inline_) lines_at[0] else at_k[0],
                            .y = if (inline_) lines_at[1] else at_k[1],
                            .lines_of = if (inline_) container else null,
                            .chain = .{ s0, p.links.len - s0 },
                            .z = z,
                            .inner_z = inner_z,
                            .split_of = split_of,
                            .order = out.len,
                            .fragment = if (turned) .{ .band = band.area, .dy = y0 -| top_, .height = y1 -| y0, .across = m.across } else null,
                        });
                    }
                } else try out.append(p.memory, .{
                    .box = c,
                    .x = at[0],
                    .y = at[1],
                    .lines_of = if (inline_) container else null,
                    .chain = chain,
                    .z = z,
                    .inner_z = inner_z,
                    .split_of = split_of,
                    .order = out.len,
                });
                // One seen through the effects of the inline boxes it is
                // put out of alone (`seenThrough`): what is positioned in
                // it found here, painted after their parts (since 1.78).
                if (c.flags.stacking and (inline_ or !seenThrough(c))) continue;
                // What is positioned inside one that makes no stacking
                // context: within its chain, and its clip - the walk
                // kept, and put back for what follows it, which its chain
                // would else stand in for where it escapes a clip.
                const walked = try p.keepWalk();
                p.walk.len = 0;
                try p.walk.appendSlice(p.memory, p.links.items()[chain[0]..][0..chain[1]]);
                const first = out.len;
                if (!inline_) try p.pushLinksOf(c, at[0], at[1]);
                try p.collect(out, c, if (inline_) container else c, cx, cy);
                if (!inline_ and overlaid(c)) try p.overlayAfter(out.items()[first..], c, at[0], at[1], chain);
                p.walk.len = 0;
                try p.walk.appendSlice(p.memory, p.links.items()[walked[0]..][0..walked[1]]);
                continue;
            }
            const first = out.len;
            const kept: ?[2]usize = if (!inline_ and overlaid(c)) try p.keepWalk() else null;
            if (!inline_) try p.pushLinksOf(c, at[0], at[1]);
            try p.collect(out, c, if (inline_) container else c, cx, cy);
            if (kept) |k| try p.overlayAfter(out.items()[first..], c, at[0], at[1], k);
        }
    }

    /// `from` and the boxes it is in held to have something the walk for
    /// floats finds (`floating`).
    fn markFloating(p: *Painter, from: *const Box) Error!void {
        var at: ?*const Box = from;
        while (at) |b| : (at = b.parent) {
            if (p.floating.get(b) != null) return;
            try p.floating.put(p.memory, b, {});
        }
    }

    /// A layer, within its chain: a stacking context, an inline box
    /// positioned, or a box painted whole.
    fn paintLayer(p: *Painter, l: Layer) Error!void {
        const chain = p.links.items()[l.chain[0]..][0..l.chain[1]];
        // The chain may be taken from as it is painted: kept here.
        var kept: [most_links]Link = undefined;
        const n = @min(chain.len, most_links);
        @memcpy(kept[0..n], chain[0..n]);
        for (kept[0..n]) |link| try p.openLink(link);
        if (!l.box.flags.stacking) try p.unit(l.box, l.x, l.y, l.lines_of, kept[0..n]);
        // Its chain kept for what is found as a part of its own in it:
        // among the stacking contexts' for one, else beside them.
        const was_chain = p.layer_chain;
        defer p.layer_chain = was_chain;
        p.layer_chain = if (l.box.flags.stacking) &.{} else kept[0..n];
        // Put out of inline boxes with effects, or in a block that is:
        // seen through them (`openSplitGroups`) - not a float there,
        // painted in that block's group (`floatsOf`).
        const split_from: ?*const Box = if (l.box.split_from != null) l.box else if (l.box.out.floats() and !l.box.flags.positioned) null else seenThroughAround(l.box);
        // In a run painted in those effects once (`Shared`): not again.
        const shared = if (p.shared_effects) |of| sameEffects(effectsOf(l), of) else false;
        if (l.box.flags.stacking) {
            // What is in it is found within its chain as well - and it
            // and what is in it through its transform.
            const around = p.context_links.len;
            try p.context_links.appendSlice(p.memory, kept[0..n]);
            defer p.context_links.len = around;
            const wrapped = if (shared) 0 else if (split_from) |from| try p.openSplitGroups(l.box, from, l.x, l.y) else 0;
            const mark = p.list.len;
            const before = p.blending();
            // A fragment's from its own corner (`Fragment`).
            const gx = if (l.fragment) |fr| (if (fr.across) l.x +| fr.dy else l.x) else l.x;
            const gy = if (l.fragment) |fr| (if (fr.across) l.y else l.y +| fr.dy) else l.y;
            const group = try p.openGroup(l.box, gx, gy, l.lines_of != null, if (l.fragment) |fr| @call(.never_inline, fragmentPlaced, .{ p, l.box, fr }) else null);
            const grouped = group != null;
            const was_cut = p.outline_cut;
            defer p.outline_cut = was_cut;
            p.outline_cut = null;
            if (group) |index| {
                if (paint_layers.cutsAlone(p, index)) p.outline_cut = p.list.items()[p.list.len - 1];
            }
            if (group) |index| try p.turnLink(l.box, gx, gy, index);
            // Its `clip-path`, within its turn: nothing found where that
            // cuts it and what it holds off, as Blink finds nothing
            // there (since 1.78).
            if (group) |index| if (l.lines_of == null) try p.clipPathLink(l.box, gx, gy, index);
            // A fragment's band, within its turn (`Fragment`).
            const band: ?Link = if (l.fragment) |fr| .{ .box = l.box, .kind = .clip, .area = fr.band } else null;
            if (band) |b| {
                try p.openLink(b);
                if (p.units != null and p.coverage == null) try p.context_links.append(p.memory, b);
            }
            try p.clipLink(l.box, l.x, l.y);
            try p.unit(l.box, l.x, l.y, l.lines_of, &.{});
            const own = p.blending();
            try p.context(l.box, l.x, l.y, l.lines_of);
            if (band) |b| try p.closeLink(b);
            if (grouped) try p.add(.{ .kind = .ungroup, .box = l.box, .x = 0, .y = 0 });
            // Its reflection (`-webkit-box-reflect`, since 1.74): what
            // it painted, again, mirrored, under it.
            if (l.lines_of == null) try @call(.never_inline, paint_layers.reflect, .{ p, l.box, l.x, l.y, mark });
            // Its own group bounds what blends within it, or those of
            // the inline boxes it is in.
            if (grouped or wrapped > 0 or shared) p.fx.?.blending = own else try p.isolate(l.box, l.x, l.y, mark, before, before);
            for (0..wrapped) |_| try p.add(.{ .kind = .ungroup, .box = l.box, .x = 0, .y = 0 });
        } else {
            const before = p.blending();
            const wrapped = if (shared) 0 else if (split_from) |from| try p.openSplitGroups(l.box, from, l.x, l.y) else 0;
            if (l.lines_of) |block| try p.inlineLayer(block, l.box, l.x, l.y) else try p.atomically(l.box, l.x, l.y);
            for (0..wrapped) |_| try p.add(.{ .kind = .ungroup, .box = l.box, .x = 0, .y = 0 });
            if (p.fx) |store| store.blending = before;
        }
        var i = n;
        while (i > 0) {
            i -= 1;
            try p.closeLink(kept[i]);
        }
    }

    /// The `clip-path` of a stacking context opened as the effects'
    /// group `index`, its border box at (`x`, `y`), as a `shape` link
    /// onto the chains of the stacking contexts being painted
    /// (`Page.inShape`, since 1.78).
    fn clipPathLink(p: *Painter, box: *const Box, x: i32, y: i32, index: u32) Error!void {
        if (p.units == null or p.coverage != null) return;
        const g = switch (p.fx.?.effects.items()[index]) {
            .group => |it| it,
            else => return,
        };
        if (g.clip_path == null) return;
        try p.context_links.append(p.memory, .{ .box = box, .kind = .shape, .area = .{ .x = fx_mod.pixels(x) * seam.unit, .y = fx_mod.pixels(y) * seam.unit, .width = box.width, .height = box.height }, .effect = index });
    }

    /// A part painted as one, kept for finding what is at a point:
    /// within the chains of the stacking contexts it is in, then its own.
    pub fn unit(p: *Painter, box: *const Box, x: i32, y: i32, lines_of: ?*const Box, chain: []const Link) Error!void {
        const units = p.units orelse return;
        const links = p.unit_links.?;
        const start = links.len;
        try links.appendSlice(p.memory, p.context_links.items());
        try links.appendSlice(p.memory, chain);
        try units.append(p.memory, .{ .box = box, .x = x, .y = y, .lines_of = lines_of, .chain = .{ start, links.len - start }, .area = if (lines_of) |block| inlineArea(block, box) else .{ 0, 0, 0, 0 } });
    }

    /// An inline box positioned or making a stacking context: its parts
    /// of its block's lines - the block's border box at (`x`, `y`) - and
    /// what is on them inside it.
    fn inlineLayer(p: *Painter, block: *const Box, box: *const Box, x: i32, y: i32) Error!void {
        const ls = block.lines orelse return;
        for (ls.items, 0..) |item, index| {
            if (item.kind == .open and item.box == box) return p.lines(block, x, y, @intCast(index));
        }
    }

    /// The links a box puts on what is inside it, onto the walk: its
    /// clip, and its scroll where it is a scroll container.
    fn pushLinksOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (!box.flags.clips) return;
        try p.walk.append(p.memory, .{ .box = box, .kind = .clip, .area = clipArea(box, x, y) });
        if (try p.roundClip(box, x, y)) |link| try p.walk.append(p.memory, link);
        if (box.flags.scrolls and box.scroll != null) try p.walk.append(p.memory, .{ .box = box, .kind = .scroll });
    }

    /// The links a box puts on what is inside it, opened in the list:
    /// which, `opened_*`.
    pub fn openLinksOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!u8 {
        if (!box.flags.clips) return 0;
        var opened: u8 = opened_clip;
        try p.openKept(.{ .box = box, .kind = .clip, .area = clipArea(box, x, y) });
        if (try p.roundClip(box, x, y)) |link| {
            try p.openKept(link);
            opened |= opened_round;
        }
        if (box.flags.scrolls and box.scroll != null) {
            try p.openKept(.{ .box = box, .kind = .scroll });
            opened |= opened_scroll;
        }
        return opened;
    }

    /// A link opened, and kept among those open (`open_links`).
    fn openKept(p: *Painter, link: Link) Error!void {
        try p.openLink(link);
        try p.open_links.append(p.memory, link);
        try p.open_ids.append(p.memory, no_link);
    }

    const opened_clip: u8 = 1;
    const opened_round: u8 = 2;
    const opened_scroll: u8 = 4;

    pub fn closeLinks(p: *Painter, opened: u8) Error!void {
        p.open_links.len -= @popCount(opened);
        p.open_ids.len = p.open_links.len;
        if (opened & opened_scroll != 0) try p.add(.{ .kind = .unshift, .box = undefined, .x = 0, .y = 0 });
        if (opened & opened_round != 0) try p.add(.{ .kind = .ungroup, .box = undefined, .x = 0, .y = 0 });
        if (opened & opened_clip != 0) try p.add(.{ .kind = .unclip, .box = undefined, .x = 0, .y = 0 });
    }

    /// The rounded edge a box with rounded corners cuts what it holds off
    /// at, where it cuts it off both ways (CSS Backgrounds 3 §5.3): its
    /// padding box's, or for `overflow: clip` that grown by its
    /// `overflow-clip-margin` (CSS Overflow 3's 3.2, shaped as a shadow's
    /// spread is), as a link; null for none, or no effects.
    fn roundClip(p: *Painter, box: *const Box, x: i32, y: i32) Error!?Link {
        if (box.flags.replaced) return null;
        return p.roundedClip(box, x, y, .padding_box);
    }

    /// A box's rounded clip, from `base` where `overflow-clip-margin`
    /// does not say: none where an axis is `visible`.
    pub fn roundedClip(p: *Painter, box: *const Box, x: i32, y: i32, base: css.VisualBox) Error!?Link {
        const store = p.fx orelse return null;
        const st = box.style;
        const o = box_mod.usedOverflow(st.box.overflow_x, st.box.overflow_y);
        // A border shape's inner edge instead (since 1.73), as Chrome 159
        // cuts off a box's content there where it cuts it off both ways,
        // and a replaced box's picture always (Blink's
        // `UpdateInnerBorderShapeClip`).
        if (box.flags.replaced or (o[0] != .visible and o[1] != .visible)) {
            if (p.borderShapeOf(box, st)) |bs| return p.shapedClip(box, bs, x, y);
        }
        if (o[0] == .visible or o[1] == .visible) return null;
        const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
        const r = p.roundOf(box, st, own, all_sides, false) orelse return null;
        var shape = r.of(base);
        if (o[0] == .clip and o[1] == .clip) {
            const lay = st.layout;
            const which: css.VisualBox = switch (lay.overflow_clip_margin_box) {
                .border_box => .border_box,
                .content_box => .content_box,
                else => .padding_box,
            };
            shape = r.of(which);
            const grow = lay.overflow_clip_margin;
            if (grow > 0) {
                // Its corners: within the border edge, those of the
                // border box less how far in its edge is; past it, those
                // of the box it is from, spread as a shadow's are - as
                // the browsers have them.
                var inward: f32 = 0;
                if (which != .border_box) inward += r.border[top];
                if (which == .content_box) inward += r.padding[top];
                const spread = shape.spread(grow);
                shape = if (grow < inward) (fx_mod.Round{ .x = spread.x, .y = spread.y, .width = spread.width, .height = spread.height, .radii = r.outer.spread(grow - inward).radii }).fitted() else spread.fitted();
            }
        }
        const index = try store.add(p.memory, .{ .group = .{ .clip = shape } });
        return .{ .box = box, .kind = .round, .area = .{ .x = r.left * seam.unit, .y = r.top * seam.unit, .width = box.width, .height = box.height }, .effect = index };
    }

    pub fn openLink(p: *Painter, link: Link) Error!void {
        switch (link.kind) {
            .clip => try p.pushClip(link.box, link.area),
            .scroll => try p.add(.{ .kind = .scroll, .box = link.box, .x = 0, .y = 0 }),
            .fixed => try p.add(.{ .kind = .fixed, .box = link.box, .x = 0, .y = 0 }),
            .sticky => try p.add(.{ .kind = .sticky, .box = link.box, .x = 0, .y = 0 }),
            .round, .shape => try p.add(.{ .kind = .group, .box = link.box, .x = link.area.x, .y = link.area.y, .width = link.area.width, .height = link.area.height, .effect = link.effect }),
            .transform => {},
        }
    }

    pub fn closeLink(p: *Painter, link: Link) Error!void {
        switch (link.kind) {
            .clip => try p.popClip(link.box),
            .scroll, .fixed, .sticky => try p.add(.{ .kind = .unshift, .box = link.box, .x = 0, .y = 0 }),
            .round, .shape => try p.add(.{ .kind = .ungroup, .box = link.box, .x = 0, .y = 0 }),
            .transform => {},
        }
    }

    /// What follows drawn within `area`, to `popClip`.
    pub fn pushClip(p: *Painter, box: *const Box, area: Area) Error!void {
        try p.list.append(p.memory, .{ .kind = .clip, .box = box, .x = area.x, .y = area.y, .width = area.width, .height = area.height });
    }

    pub fn popClip(p: *Painter, box: *const Box) Error!void {
        try p.list.append(p.memory, .{ .kind = .unclip, .box = box, .x = 0, .y = 0 });
    }
};

pub fn snapped(v: i32) i32 {
    return @divFloor(v + seam.unit / 2, seam.unit) * seam.unit;
}

/// `snapped`, saturating where `v` is near the end of what an i32 holds.
pub fn snappedSat(v: i32) i32 {
    return @divFloor(v +| seam.unit / 2, seam.unit) *| seam.unit;
}
