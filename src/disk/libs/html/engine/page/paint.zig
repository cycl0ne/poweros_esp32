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
    /// turned - a slice of a `border-image`; the whole of it otherwise.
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

/// What a display list draws bound to the viewport, and whether that may
/// be drawn apart from the rest (`DrawPageTagList`'s layers).
pub const Layers = struct {
    /// Anything at all: a `fixed` shift, or a `sticky` one whose box
    /// keeps to the viewport rather than to a box that scrolls.
    bound: bool = false,
    /// The page may be drawn in parts, each on its own: what scrolls
    /// with it in pieces as small as the caller likes, and over them the
    /// viewport's part - what is bound, and what scrolls but is drawn
    /// over it (`above`), in the list's order. What is drawn after what
    /// is bound is either nowhere it may be, at any scroll, or drawn with
    /// it; what is bound is in no group of the page's part but a bare one
    /// (`fx.drawnBare`) - on a page that blends or reads what is under a
    /// box (`fx.Store.backdrops`), not one that holds what does, a layer
    /// of its own there -;
    /// and what blends or reads what is under it is in the page's part:
    /// in the viewport's it would read a layer of its own, not the pieces
    /// under it.
    apart: bool = true,
    /// How far round itself what reads what is under it reads, in pixels,
    /// at most (`fx.backdropReach`): the page's part is drawn as far round
    /// each piece where that lands (`readers`), so that near the piece's
    /// edge it reads what the page drawn whole has there.
    reach: i32 = 0,
    /// Where what reads what is under it may land, at any scroll, in
    /// 64ths: a piece of the page's part none of them lands in draws
    /// nothing that reads past it, and is drawn as far as itself alone
    /// (`readsIn`).
    readers: Rects = .{},
    /// Where the viewport's part may start in the list: its first bound
    /// shift, where nothing is open before it - no shift, clip or group;
    /// 0 else.
    from: u32 = 0,
    /// The stretches of the list - from, to - that scroll with the page
    /// but are drawn after what is bound where that may be, or after what
    /// is so: drawn in the viewport's part, not the page's. In order;
    /// a group is in one whole.
    above: [most_above][2]u32 = undefined,
    above_count: u32 = 0,
    /// The stretches of the list - from, to - that are groups that move
    /// (`fx.Group.moving`), each whole: drawn apart from both parts, in
    /// the moving part (`DrawPageTagList`'s `HDPL_MOVING`), over the
    /// page's and under the viewport's. In order. Each is in no shift
    /// bound to the viewport and no group that does something, where
    /// nothing bound, or drawn over it, may be - in a box that scrolls,
    /// anywhere in its clip -; what is drawn after it where it may be is
    /// drawn over it, in the viewport's part (`above`): in the box that
    /// scrolls it, where it is there, which moves with it.
    moving: [most_moving][2]u32 = undefined,
    moving_count: u32 = 0,

    pub const most_above = 64;
    pub const most_moving = 16;
    /// The most pixels the groups that move hold in all.
    pub const most_moving_pixels: u64 = 4 << 20;

    /// Whether `l` draws the same in each of its parts as `other`: the
    /// same stretches above what is bound and moving, from the same
    /// place.
    pub fn sameParts(l: *const Layers, other: *const Layers) bool {
        return l.bound == other.bound and l.apart == other.apart and l.from == other.from and
            l.above_count == other.above_count and l.moving_count == other.moving_count and
            std.mem.eql([2]u32, l.above[0..l.above_count], other.above[0..other.above_count]) and
            std.mem.eql([2]u32, l.moving[0..l.moving_count], other.moving[0..other.moving_count]);
    }

    /// Whether `l` draws what scrolls with the page as `other` does: the
    /// same stretches above what is bound, in a page drawn in parts the
    /// same way.
    pub fn sameAbove(l: *const Layers, other: *const Layers) bool {
        return l.bound == other.bound and l.apart == other.apart and l.above_count == other.above_count and
            std.mem.eql([2]u32, l.above[0..l.above_count], other.above[0..other.above_count]);
    }

    /// Whether what reads what is under it may land in `piece` - left,
    /// top, right and bottom, in the page's pixels.
    pub fn readsIn(l: *const Layers, piece: [4]i32) bool {
        return l.readers.meets(.{ piece[0] *| seam.unit, piece[1] *| seam.unit, piece[2] *| seam.unit, piece[3] *| seam.unit });
    }

    /// Whether a group that moves starts at `index`.
    pub fn movesAt(l: *const Layers, index: usize) bool {
        for (l.moving[0..l.moving_count]) |s| {
            if (s[0] == index) return true;
        }
        return false;
    }

    /// Whether a stretch from `from` goes on from the last.
    fn joins(l: *const Layers, from: usize) bool {
        return l.above_count > 0 and l.above[l.above_count - 1][1] == from;
    }

    fn addAbove(l: *Layers, from: usize, to: usize) bool {
        if (l.above_count > 0 and l.above[l.above_count - 1][1] == from) {
            l.above[l.above_count - 1][1] = @intCast(to);
            return true;
        }
        if (l.above_count == most_above) return false;
        l.above[l.above_count] = .{ @intCast(from), @intCast(to) };
        l.above_count += 1;
        return true;
    }
};

/// The stretches above what is bound, `Layers.above`, taken in order of
/// the list: whether each item is in one.
pub const AboveWalk = struct {
    layers: *const Layers,
    at: u32 = 0,

    pub fn holds(w: *AboveWalk, index: usize) bool {
        while (w.at < w.layers.above_count and w.layers.above[w.at][1] <= index) w.at += 1;
        return w.at < w.layers.above_count and w.layers.above[w.at][0] <= index;
    }

    /// Where the stretch the last `holds` was in, or the next, starts;
    /// past the list's end where none is left.
    pub fn next(w: *const AboveWalk) usize {
        return if (w.at < w.layers.above_count) w.layers.above[w.at][0] else std.math.maxInt(usize);
    }
};

/// The groups that move, `Layers.moving`, taken in order of the list:
/// whether each item is in one.
pub const MovingWalk = struct {
    layers: *const Layers,
    at: u32 = 0,

    pub fn holds(w: *MovingWalk, index: usize) bool {
        while (w.at < w.layers.moving_count and w.layers.moving[w.at][1] <= index) w.at += 1;
        return w.at < w.layers.moving_count and w.layers.moving[w.at][0] <= index;
    }

    /// Where the group the last `holds` was in, or the next, starts;
    /// past the list's end where none is left.
    pub fn next(w: *const MovingWalk) usize {
        return if (w.at < w.layers.moving_count) w.layers.moving[w.at][0] else std.math.maxInt(usize);
    }
};

/// Whether a shift's item keeps what it holds to the viewport: `fixed`,
/// or `sticky` in no box that scrolls.
pub fn boundToViewport(item: *const Item) bool {
    return switch (item.kind) {
        .fixed => true,
        .sticky => if (item.box.sticky) |s| s.scroller == null else false,
        else => false,
    };
}

/// Whether an item draws: not a clip, a shift or a group's start or end.
pub fn draws(kind: Kind) bool {
    return switch (kind) {
        .clip, .unclip, .scroll, .fixed, .sticky, .unshift, .group, .ungroup => false,
        else => true,
    };
}

/// How deep a drawing opens groups in each other (DrawPage's, and
/// htmlcompare's): one past is drawn as if it were none.
pub const most_groups = 16;

/// The scale each group of a display list has its layer drawn at
/// (`fx.Group.raster`, since html.library 1.62), as the page is painted:
/// its transform's (`fx.rasterOf`) times the scale of the layer it is
/// laid on - nested transforms multiply. A group is drawn at no scale of
/// its own - at 1, laid down as before - where it holds what cannot be
/// drawn at another: a text whose font cannot be opened at another size
/// (`faces.scalable(item)`), a box of a 3D rendering context, a group
/// that reads what is under it (`backdrop-filter`), one filtered by an
/// SVG `<filter>`, or one that moves apart (`moving`).
/// `faces.need(item, zoom)` is told of each `text` and `stroke` item
/// drawn at a scale, for its font at `zoom` times its size to be made
/// ready; where it cannot be - false -, the groups the item is in are
/// drawn at no scale of their own, and the list is read again; a few
/// times, then none is. A page without a transform has none to do.
pub fn rasterScales(items: []const Item, store: *fx_mod.Store, faces: anytype) void {
    const effects = store.effects.items();
    var any = false;
    for (effects) |*e| switch (e.*) {
        .group => |*g| {
            g.raster = 1;
            g.fixed = false;
            // A plane of a 3D rendering context has its transform from
            // the context's (`fx.ownPlane`).
            if (g.matrix != null or g.seen != null or g.space != 0) any = true;
        },
        else => {},
    };
    if (!any) return;
    var tries: usize = 0;
    while (true) : (tries += 1) {
        blockRasters(items, store, faces);
        if (zoomRasters(items, store, faces)) return;
        // Those it marked (`fixed`) at no scale of their own: again,
        // or, past a few times, all of them.
        const again = tries < 3;
        for (effects) |*e| switch (e.*) {
            .group => |*g| {
                g.raster = if (again and g.fixed) 0 else 1;
                g.fixed = !again;
            },
            else => {},
        };
        if (!again) return;
    }
}

/// `rasterScales`' first reading: the groups that may not be drawn at a
/// scale - and those they are in - marked (`raster` 0): the layer each
/// item lands on - a group's that is none, or one past the most, is the
/// one it is in.
fn blockRasters(items: []const Item, store: *fx_mod.Store, faces: anytype) void {
    const effects = store.effects.items();
    var owners: [most_groups]?u32 = undefined;
    var depth: usize = 0;
    var beyond: usize = 0;
    var owner: ?u32 = null;
    for (items) |*item| switch (item.kind) {
        .group => {
            if (depth == most_groups) {
                beyond += 1;
                continue;
            }
            owners[depth] = owner;
            depth += 1;
            const g = &effects[item.effect].group;
            if (fx_mod.drawnBare(g.*, store.backdrops)) continue;
            // What it does lays it down as it is drawn: it, and the
            // layers it is laid on, at the page's scale.
            if (!fx_mod.scalesWithin(store, g.*)) {
                g.raster = 0;
                if (owner) |o| effects[o].group.raster = 0;
                for (owners[0..depth]) |up| if (up) |o| {
                    effects[o].group.raster = 0;
                };
            }
            owner = item.effect;
        },
        .ungroup => {
            if (beyond > 0) {
                beyond -= 1;
            } else if (depth > 0) {
                depth -= 1;
                owner = owners[depth];
            }
        },
        .text, .stroke => if (owner) |o| {
            if (!faces.scalable(item)) effects[o].group.raster = 0;
        },
        else => {},
    };
}

/// `rasterScales`' second: each group's scale, from the page's down;
/// false where a text's font could not be made ready at its, the groups
/// it is in marked (`fixed`).
fn zoomRasters(items: []const Item, store: *fx_mod.Store, faces: anytype) bool {
    const effects = store.effects.items();
    var zooms: [most_groups]f32 = undefined;
    var open: [most_groups]u32 = undefined;
    var depth: usize = 0;
    var beyond: usize = 0;
    var zoom: f32 = 1;
    var made = true;
    for (items) |*item| switch (item.kind) {
        .group => {
            if (depth == most_groups) {
                beyond += 1;
                continue;
            }
            zooms[depth] = zoom;
            open[depth] = item.effect;
            depth += 1;
            const g = &effects[item.effect].group;
            // One drawn as it comes is at the scale of what it is in.
            if (fx_mod.drawnBare(g.*, store.backdrops)) {
                g.raster = zoom;
                continue;
            }
            g.fixed = g.raster == 0;
            g.raster = if (g.fixed) 1 else fx_mod.rasterOf(zoom, g.*);
            zoom = g.raster;
        },
        .ungroup => {
            if (beyond > 0) {
                beyond -= 1;
            } else if (depth > 0) {
                depth -= 1;
                zoom = zooms[depth];
            }
        },
        .text, .stroke => if (zoom != 1 and !faces.need(item, zoom)) {
            made = false;
            for (open[0..depth]) |o| effects[o].group.fixed = true;
        },
        else => {},
    };
    return made;
}

/// An item of the page - its places in 64ths, moved as it is drawn - as
/// it is drawn on a layer drawn at a scale (`fx.Zoom`, since
/// html.library 1.62): its places and lengths there, in 64ths; a text's
/// spacing and a stroke's width as long there too.
pub fn zoomedItem(z: fx_mod.Zoom, item: *const Item) Item {
    var out = item.*;
    out.x = z.at64(0, item.x);
    out.y = z.at64(1, item.y);
    out.width = z.len64(item.width);
    out.height = z.len64(item.height);
    out.baseline = z.at64(if (item.column != 0) 0 else 1, item.baseline);
    out.tile = .{
        .x = z.at64(0, item.tile.x),
        .y = z.at64(1, item.tile.y),
        .width = z.len64(item.tile.width),
        .height = z.len64(item.tile.height),
        .step_x = z.len64(item.tile.step_x),
        .step_y = z.len64(item.tile.step_y),
    };
    out.spacing = .{ .letter = z.len64(item.spacing.letter), .word = z.len64(item.spacing.word) };
    out.stroke = z.len64(item.stroke);
    out.glyph_origin = .{ z.len64(item.glyph_origin[0]), z.len64(item.glyph_origin[1]) };
    return out;
}

/// A rectangle of the page in 64ths - left, top, right, bottom -; null
/// for one with no bounds.
const Reach = ?[4]i32;

/// Where a drawing item draws, at its place in the list, in 64ths: its
/// box, and a glyph's ink past its line, as `DrawPage` finds it.
fn inkOf(item: *const Item) [4]i32 {
    const past: i32 = switch (item.kind) {
        .text => @divTrunc(item.height, 2) +| 2 * seam.unit,
        .stroke => (@divTrunc(item.height, 2) +| 2 * seam.unit) +| item.stroke,
        else => 0,
    };
    return .{ item.x -| past, item.y -| past, (item.x +| item.width) +| past, (item.y +| item.height) +| past };
}

/// `r` wherever a move within `range` - least and most across, least
/// and most down - takes it.
fn movedBy(r: [4]i32, range: ?[4]i32) Reach {
    const m = range orelse return null;
    return .{ r[0] +| m[0], r[1] +| m[1], r[2] +| m[2], r[3] +| m[3] };
}

fn meet(a: Reach, b: Reach) Reach {
    const x = a orelse return b;
    const y = b orelse return a;
    return .{ @max(x[0], y[0]), @max(x[1], y[1]), @min(x[2], y[2]), @min(x[3], y[3]) };
}

/// How far a sticky box moves, either way, as what it keeps to scrolls:
/// within its containing block.
fn stickyRange(box: *const Box) [4]i32 {
    const s = box.sticky orelse return .{ 0, 0, 0, 0 };
    return .{
        @min(0, s.cb_x -| s.x),
        @min(0, s.cb_y -| s.y),
        @max(0, (s.cb_x +| s.cb_width) -| (s.x +| s.width)),
        @max(0, (s.cb_y +| s.cb_height) -| (s.y +| s.height)),
    };
}

/// Where several things may be: a rectangle for each, in 64ths; past
/// the most kept, the last grows to hold what comes.
const Rects = struct {
    at: [most_rects][4]i32 = undefined,
    count: usize = 0,
    /// Anywhere at all.
    anywhere: bool = false,

    const most_rects = 32;

    /// A new thing, from now on what is added.
    fn begin(r: *Rects) void {
        if (r.count > 0 and r.count < most_rects and r.at[r.count - 1][2] > r.at[r.count - 1][0]) {
            r.at[r.count] = .{ 0, 0, 0, 0 };
            r.count += 1;
        }
    }

    fn add(r: *Rects, reach: Reach) void {
        const b = reach orelse {
            r.anywhere = true;
            return;
        };
        if (b[2] <= b[0] or b[3] <= b[1]) return;
        if (r.count == 0) {
            r.at[0] = b;
            r.count = 1;
            return;
        }
        const last = &r.at[r.count - 1];
        if (last[2] <= last[0]) {
            last.* = b;
            return;
        }
        last.* = .{ @min(last[0], b[0]), @min(last[1], b[1]), @max(last[2], b[2]), @max(last[3], b[3]) };
    }

    fn meets(r: *const Rects, reach: Reach) bool {
        if (r.anywhere) return true;
        if (r.count == 0) return false;
        const b = reach orelse return true;
        for (r.at[0..r.count]) |a| {
            if (a[2] > a[0] and b[0] < a[2] and a[0] < b[2] and b[1] < a[3] and a[1] < b[3]) return true;
        }
        return false;
    }
};

/// Where a group lands, at `item`, moved within `range` and within
/// `clip`: what it holds from its corner (`fx.Group.ink`), transformed -
/// and as far as it landed before, where it moves (`fx.Group.swept`);
/// null where not known.
fn landingOf(g: *const fx_mod.Group, item: *const Item, range: ?[4]i32, clip: Reach) Reach {
    var at = fx_mod.landed(g.*) orelse return null;
    if (g.swept) |s| at = .{ @min(at[0], s[0]), @min(at[1], s[1]), @max(at[2], s[2]), @max(at[3], s[3]) };
    const cx = fx_mod.pixels(item.x);
    const cy = fx_mod.pixels(item.y);
    const r = [4]i32{ (cx +| at[0]) *| seam.unit, (cy +| at[1]) *| seam.unit, (cx +| at[2]) *| seam.unit, (cy +| at[3]) *| seam.unit };
    return meet(movedBy(r, range), clip);
}

/// A shift open as `layersOf` reads a list: whether what it holds is
/// bound, how far it may move from where the list has it - null for as
/// far as a box that scrolls takes it -, and the item's box and kind,
/// which say how far it moves what it holds: the shifts open as a box's
/// are opened again around what is drawn of it later - what is
/// positioned in a box that scrolls - move it as far.
const Level = struct {
    bound: bool,
    range: ?[4]i32,
    kind: Kind = .scroll,
    box: ?*const Box = null,

    /// How far it may move what it holds within the shift it is in: as
    /// far as its box keeps to what it is sticky in; as far as a box
    /// that scrolls takes it, null.
    fn local(l: Level) ?[4]i32 {
        return if (l.kind == .sticky) stickyRange(l.box.?) else null;
    }
};

/// How far what is in the shift `levels[to]` may move within the one
/// `levels[from]` it is in: null for as far as a box that scrolls
/// between them takes it.
fn rangeWithin(levels: []const Level, from: usize, to: usize) ?[4]i32 {
    var r = [4]i32{ 0, 0, 0, 0 };
    for (levels[from + 1 .. to + 1]) |l| {
        const m = l.local() orelse return null;
        r = .{ r[0] +| m[0], r[1] +| m[1], r[2] +| m[2], r[3] +| m[3] };
    }
    return r;
}

/// Whether two rectangles meet, as `Rects.meets` has it: anywhere for
/// null, nowhere for an empty `a`.
fn reachesMeet(a: Reach, b: Reach) bool {
    const x = a orelse return true;
    const y = b orelse return true;
    return x[2] > x[0] and y[0] < x[2] and x[0] < y[2] and y[1] < x[3] and x[1] < y[3];
}

/// The groups that move, as `layersOf` finds them: where each may land
/// on the page, at any scroll; and, for one in a box that scrolls, where
/// it lands in the shifts it is in (`local`, the boxes of `depth` of
/// them in `shifts`) - what is drawn later in the same shifts scrolls
/// with it, and is over it only where it is drawn there, wherever the
/// box is scrolled.
const Movers = struct {
    at: [Layers.most_moving]Mover = undefined,
    count: usize = 0,

    /// How deep in shifts a group that moves is followed as it is in
    /// them; deeper, what is drawn later is taken as anywhere in the
    /// clip it is in.
    const most_followed = 4;

    const Mover = struct {
        lands: Reach,
        local: Reach,
        depth: usize,
        shifts: [most_followed]?*const Box,

        fn of(lands: Reach, local: Reach, levels: []const Level, depth: usize) Mover {
            var m = Mover{ .lands = lands, .local = local, .depth = depth, .shifts = @splat(null) };
            if (depth > most_followed) m.depth = 0;
            for (1..m.depth + 1) |k| m.shifts[k - 1] = levels[k].box;
            return m;
        }

        /// Whether what is at `depth` of `levels` is in the shifts it is
        /// in: those of the same boxes - a box is a shift of one kind at
        /// a depth, sticky in what holds it, scrolling what it holds -
        /// move what they hold alike.
        fn with(m: *const Mover, levels: []const Level, depth: usize) bool {
            if (m.depth == 0 or depth < m.depth) return false;
            for (m.shifts[0..m.depth], levels[1 .. m.depth + 1]) |b, l| {
                if (b != l.box) return false;
            }
            return true;
        }
    };

    /// Whether what is drawn at `depth` of `levels` - none past the most
    /// kept beyond them - may be where a group that moves is: what is on
    /// the page at any scroll `page`, and `own` - where it is in the
    /// list, not moved by the shifts it is in, unclipped; null for not
    /// known.
    fn meets(m: *const Movers, levels: []const Level, depth: usize, beyond: usize, page: Reach, own: Reach) bool {
        for (m.at[0..m.count]) |*g| {
            if (beyond > 0 or !g.with(levels, depth)) {
                if (reachesMeet(g.lands, page)) return true;
                continue;
            }
            const r = own orelse return true;
            if (reachesMeet(g.local, movedBy(r, rangeWithin(levels, g.depth, depth)))) return true;
        }
        return false;
    }

    /// What is drawn over what is bound or moves at `depth` of `levels`
    /// - on the page at any scroll `page`, `own` in the list -, kept as
    /// it is in the shifts of a group of `movers` that moves in a box
    /// that scrolls, with what is kept before it in the same shifts:
    /// what is drawn later there is over it only where it meets it there.
    /// False where it is in no such shifts, or there is no room.
    fn keep(f: *Movers, movers: *const Movers, levels: []const Level, depth: usize, beyond: usize, page: Reach, own: Reach) bool {
        if (beyond > 0) return false;
        const r = own orelse return false;
        for (movers.at[0..movers.count]) |*m| {
            if (!m.with(levels, depth)) continue;
            const local = movedBy(r, rangeWithin(levels, m.depth, depth)) orelse return false;
            if (f.count > 0) {
                const last = &f.at[f.count - 1];
                if (last.depth == m.depth and std.mem.eql(?*const Box, &last.shifts, &m.shifts)) {
                    last.lands = joinedReach(last.lands, page);
                    last.local = joinedReach(last.local, local);
                    return true;
                }
            }
            if (f.count == f.at.len) return false;
            f.at[f.count] = .{ .lands = page, .local = local, .depth = m.depth, .shifts = m.shifts };
            f.count += 1;
            return true;
        }
        return false;
    }
};

/// Both `a` and `b`: null for anywhere; an empty one adds nothing.
fn joinedReach(a: Reach, b: Reach) Reach {
    const x = a orelse return null;
    const y = b orelse return null;
    if (y[2] <= y[0] or y[3] <= y[1]) return x;
    if (x[2] <= x[0] or x[3] <= x[1]) return y;
    return .{ @min(x[0], y[0]), @min(x[1], y[1]), @max(x[2], y[2]), @max(x[3], y[3]) };
}

/// A display list's `Layers`: read through once as it is made, for a
/// page `size` large in 64ths and a viewport `port` large. A group that
/// moves in a box that scrolls may be anywhere in its clip as the box is
/// scrolled, and what is drawn after it there - but for what scrolls
/// with it - is drawn over it: where that is more than the viewport's
/// part holds, read again without them, so that the page is drawn in
/// parts still.
pub fn layersOf(items: []const Item, fx: *const fx_mod.Store, size: [2]i32, port: [2]i32, room: *LayersRoom) Layers {
    var scrolled = false;
    layersWith(items, fx, size, port, true, &scrolled, room);
    if (!room.layers.apart and scrolled) layersWith(items, fx, size, port, false, &scrolled, room);
    return room.layers;
}

/// What `layersOf` reads a list with, kept where its caller keeps it
/// (`Page.layers_room`): some 10 KB, which a frame on the stack of the
/// task that lays a page out - a program's - is not to hold (since
/// 1.61). What one reading leaves in it the next does not read.
pub const LayersRoom = struct {
    /// The shifts open, as deep as they are kept (`Level`).
    levels: [most_shifts + 1]Level = undefined,
    /// The clips open: what each lets through at most.
    clips: [most_shifts + 1]Reach = undefined,
    /// The page's groups open around what comes, outside what is bound
    /// (`OpenGroup`).
    group_stack: [most_shifts]OpenGroup = undefined,
    /// Where what is bound may be, at any scroll - a rectangle for each
    /// box bound -; and what is drawn above it: what is drawn in the
    /// shifts of a group that moves in a box that scrolls where it is in
    /// them (`Movers.keep`).
    bound: Rects = .{},
    above: Rects = .{},
    framed: Movers = .{},
    /// The groups that move: where each may be.
    moving: Movers = .{},
    /// What is read, as it is (since 1.62: not on a program's stack).
    layers: Layers = .{},
};

/// A group of the page's open around what comes as `layersOf` reads a
/// list, outside what is bound: whether it does something to what it
/// holds - a bare one (`fx.isBare`) is drawn as if it were none on a page
/// drawn in parts, which blends nothing -, and whether it is drawn above
/// what is bound, whole, and where it lands; whether it moves what it
/// holds or draws it past itself (a transform, a filter).
const OpenGroup = struct { doing: bool, above: bool, lands: Reach, spreads: bool = false };

/// `layersOf`, the groups that move in boxes that scroll drawn apart
/// with `in_scrolls`, and whether any is put in `scrolled`; read with
/// `room`.
fn layersWith(items: []const Item, fx: *const fx_mod.Store, size: [2]i32, port: [2]i32, in_scrolls: bool, scrolled: *bool, room: *LayersRoom) void {
    const layers = &room.layers;
    layers.* = .{};
    const levels = &room.levels;
    levels[0] = .{ .bound = false, .range = .{ 0, 0, 0, 0 } };
    var depth: usize = 0;
    var beyond: usize = 0;
    const clips = &room.clips;
    clips[0] = null;
    var clip_depth: usize = 0;
    var clip_beyond: usize = 0;
    // Of the groups open (`OpenGroup`) that do something, how many are
    // open in the page's part; how deep in one above.
    const Open = OpenGroup;
    const group_stack = &room.group_stack;
    var group_depth: usize = 0;
    var group_beyond: usize = 0;
    var held: usize = 0;
    var above_depth: usize = 0;
    var above_from: usize = 0;
    const bound = &room.bound;
    const above = &room.above;
    const framed = &room.framed;
    bound.* = .{};
    above.* = .{};
    framed.* = .{};
    var first_bound = true;
    // How deep in a group that moves the list is - what it holds goes
    // with it, whole -, where it began.
    const moving = &room.moving;
    moving.* = .{};
    var moving_depth: usize = 0;
    var moving_from: usize = 0;
    var mover: Movers.Mover = undefined;
    var moving_pixels: u64 = 0;
    for (items, 0..) |*item, index| {
        const level = levels[depth];
        switch (item.kind) {
            .scroll, .fixed, .sticky => {
                const binds = boundToViewport(item);
                if (binds and !level.bound) {
                    // In a group of the page's part: its opacity, filter
                    // or blend is of the whole group.
                    if (held > 0) layers.apart = false;
                    layers.bound = true;
                    bound.begin();
                    if (first_bound) {
                        first_bound = false;
                        // What is drawn over a group that moves before it
                        // is in the viewport's part too: from the start.
                        if (depth == 0 and beyond == 0 and clip_depth == 0 and clip_beyond == 0 and group_depth == 0 and group_beyond == 0 and layers.moving_count == 0)
                            layers.from = @intCast(index);
                    }
                }
                if (depth == most_shifts) {
                    beyond += 1;
                    continue;
                }
                depth += 1;
                levels[depth] = .{
                    .bound = level.bound or binds,
                    .range = switch (item.kind) {
                        .fixed => .{ 0, 0, @max(0, size[0] -| port[0]), @max(0, size[1] -| port[1]) },
                        .sticky => if (level.range) |r| sticky: {
                            const m = stickyRange(item.box);
                            break :sticky .{ r[0] +| m[0], r[1] +| m[1], r[2] +| m[2], r[3] +| m[3] };
                        } else null,
                        else => null,
                    },
                    .kind = item.kind,
                    .box = item.box,
                };
            },
            .unshift => {
                if (beyond > 0) {
                    beyond -= 1;
                } else if (depth > 0) depth -= 1;
            },
            .clip => {
                if (clip_depth == most_shifts) {
                    clip_beyond += 1;
                    continue;
                }
                const r = [4]i32{ item.x, item.y, item.x +| item.width, item.y +| item.height };
                clip_depth += 1;
                clips[clip_depth] = meet(clips[clip_depth - 1], movedBy(r, level.range));
            },
            .unclip => {
                if (clip_beyond > 0) {
                    clip_beyond -= 1;
                } else if (clip_depth > 0) clip_depth -= 1;
            },
            .group => {
                // Read where it is kept: a copy of a group would grow
                // this frame past 4 KB.
                const none = fx_mod.Group{ .ink = null, .opacity = 0 };
                const g: *const fx_mod.Group = switch (fx.effects.items()[item.effect]) {
                    .group => |*it| it,
                    else => &none,
                };
                const spreading = g.matrix != null or g.seen != null or g.space != 0 or g.filters[1] > 0;
                // One that blends with what is under it, or filters that:
                // in the page's part alone, as far round as it reads.
                const reads = g.blend != vector.BLEND_NORMAL or g.backdrop[1] > 0;
                if (reads) {
                    layers.reach = @max(layers.reach, fx_mod.backdropReach(fx, g.*));
                    // Where it lands: anywhere in a group that moves, or
                    // moves or spreads what it holds.
                    const spread = group_beyond > 0 or moving_depth > 0 or for (group_stack[0..group_depth]) |o| {
                        if (o.spreads) break true;
                    } else false;
                    layers.readers.begin();
                    // A plane of a 3D context lands where the context's
                    // order puts it: anywhere.
                    layers.readers.add(if (spread or g.space != 0) null else landingOf(g, item, level.range, clips[clip_depth]));
                }
                // In what is bound, a group that moves or filters what it
                // holds - the bound box's own transform, a blurred
                // shadow - draws past the items in it: what is bound may
                // then be anywhere.
                if (level.bound) {
                    if (spreading) bound.anywhere = true;
                    if (reads) layers.apart = false;
                    continue;
                }
                if (group_depth == most_shifts) {
                    // Too deep to follow.
                    layers.apart = false;
                    group_beyond += 1;
                    continue;
                }
                // On a page that blends, a group that holds what blends
                // is a layer of its own: that blends with what it holds
                // alone.
                const doing = !fx_mod.drawnBare(g.*, fx.backdrops);
                var open = Open{ .doing = doing, .above = false, .lands = null, .spreads = spreading };
                // In one that moves: with it.
                if (moving_depth > 0) {
                    group_stack[group_depth] = open;
                    group_depth += 1;
                    moving_depth += 1;
                    continue;
                }
                // After what is bound, or what moves, one that does
                // something is above it whole where it lands where that,
                // or what is above it, may be.
                if (above_depth == 0 and held == 0 and doing and (!first_bound or layers.moving_count > 0)) {
                    open.lands = landingOf(g, item, level.range, clips[clip_depth]);
                    const own = landingOf(g, item, .{ 0, 0, 0, 0 }, null);
                    open.above = bound.meets(open.lands) or above.meets(open.lands) or
                        framed.meets(levels, depth, beyond, open.lands, own) or moving.meets(levels, depth, beyond, open.lands, own);
                }
                // One that reads what is under it, drawn over what is
                // bound: in the viewport's part, it would read that alone.
                if (reads and (open.above or above_depth > 0)) layers.apart = false;
                // One that moves, where nothing it would be drawn under
                // is in another part: drawn apart, whole. In a box that
                // scrolls - which is in no shift bound to the viewport -
                // it may be anywhere in its clip, as the box is scrolled,
                // and moves with what is drawn in it.
                if (g.moving and !reads and !open.above and above_depth == 0 and held == 0 and (depth == 0 or in_scrolls) and beyond == 0 and layers.moving_count < Layers.most_moving) moves: {
                    const lands = landingOf(g, item, level.range, clips[clip_depth]) orelse break :moves;
                    const own = landingOf(g, item, .{ 0, 0, 0, 0 }, null);
                    if (bound.meets(lands) or above.meets(lands) or framed.meets(levels, depth, beyond, lands, own)) break :moves;
                    const ink = g.ink orelse break :moves;
                    const area = @as(u64, @intCast(ink[2] - ink[0])) * @as(u64, @intCast(ink[3] - ink[1]));
                    if (moving_pixels + area > Layers.most_moving_pixels) break :moves;
                    moving_pixels += area;
                    group_stack[group_depth] = open;
                    group_depth += 1;
                    moving_depth = 1;
                    moving_from = index;
                    mover = Movers.Mover.of(lands, own, levels, depth);
                    if (depth > 0) scrolled.* = true;
                    continue;
                }
                group_stack[group_depth] = open;
                group_depth += 1;
                if (open.above) {
                    above_from = index;
                    above_depth = 1;
                } else if (above_depth > 0) {
                    above_depth += 1;
                } else if (doing) held += 1;
            },
            .ungroup => if (!level.bound) {
                if (group_beyond > 0) {
                    group_beyond -= 1;
                    continue;
                }
                if (group_depth == 0) continue;
                group_depth -= 1;
                const open = group_stack[group_depth];
                if (moving_depth > 0) {
                    moving_depth -= 1;
                    if (moving_depth == 0) {
                        moving.at[moving.count] = mover;
                        moving.count += 1;
                        layers.moving[layers.moving_count] = .{ @intCast(moving_from), @intCast(index + 1) };
                        layers.moving_count += 1;
                    }
                } else if (above_depth > 0) {
                    above_depth -= 1;
                    if (above_depth == 0) {
                        if (!layers.joins(above_from)) above.begin();
                        above.add(open.lands);
                        if (!layers.addAbove(above_from, index + 1)) layers.apart = false;
                    }
                } else if (open.doing) held -= 1;
            },
            else => {
                if (!draws(item.kind)) continue;
                // Before what is bound or moves, in a group above it, in
                // one of the page's part that lands nowhere it may be, or
                // in one that moves.
                if (!level.bound and ((first_bound and layers.moving_count == 0) or above_depth > 0 or held > 0 or moving_depth > 0)) continue;
                const reach = meet(movedBy(inkOf(item), level.range), clips[clip_depth]);
                if (level.bound) {
                    bound.add(reach);
                    continue;
                }
                // Drawn after what is bound or moves and where it, or
                // what is drawn over it, may be: over it too.
                const own = inkOf(item);
                if (bound.meets(reach) or above.meets(reach) or framed.meets(levels, depth, beyond, reach, own) or moving.meets(levels, depth, beyond, reach, own)) {
                    if (!framed.keep(moving, levels, depth, beyond, reach, own)) {
                        if (!layers.joins(index)) above.begin();
                        above.add(reach);
                    }
                    if (!layers.addAbove(index, index + 1)) layers.apart = false;
                }
            },
        }
    }
    if (!layers.apart) {
        layers.from = 0;
        layers.above_count = 0;
        layers.moving_count = 0;
    }
}

/// How far a shift moves what it holds as the page is now scrolled.
pub fn shiftOf(kind: Kind, box: *const Box, viewport: [4]i32) [2]i32 {
    return switch (kind) {
        .scroll => if (box.scroll) |s| .{ -s.x, -s.y } else .{ 0, 0 },
        .fixed => .{ viewport[0], viewport[1] },
        .sticky => position.stickyOffset(box, viewport),
        else => .{ 0, 0 },
    };
}

/// A scroll bar's parts, as Chrome draws its own (Blink's
/// `ScrollbarThemeFluent`, html.library 1.49), in 64ths from the bar's
/// start: an arrow button at each end, 18 pixels long - 12 on a thin
/// bar -, each half the bar where it is shorter than two; the track
/// between them; on it the thumb, as long of the track as what is seen
/// is of all the box holds, rounded, but no shorter than 17 pixels - 11
/// thin - nor longer than the track, and as far along it as the box is
/// scrolled of the most it may be, a pixel at least once it is
/// scrolled at all (cc's `CalculateScrollbarThumbLength`, Blink's
/// `ThumbPosition`). `thumb` 0 where the box holds no more than is seen:
/// Blink's bar disabled, its arrows and no thumb. Across the bar the
/// thumb is drawn 9 pixels thick in its middle - 6 on a thin one -,
/// but found under the pointer the whole bar across, as in Chrome.
pub const BarParts = struct {
    button: i32 = 0,
    track_at: i32 = 0,
    track: i32 = 0,
    thumb_at: i32 = 0,
    thumb: i32 = 0,
    /// Where the thumb is drawn across the bar, and how thick.
    across_at: i32 = 0,
    across: i32 = 0,
};

/// The parts of `box`'s vertical bar (`vertical`) or horizontal one,
/// `length` long and `thickness` thick, in 64ths, as it is scrolled now.
pub fn barParts(box: *const Box, vertical: bool, length: i32, thickness: i32) BarParts {
    const u = seam.unit;
    // Blink's `Proportion`: a thin bar two thirds of one's size.
    const proportion: f32 = if (box.style.layout.scrollbar_width == .thin) 2.0 / 3.0 else 1.0;
    const long = @divTrunc(length, u);
    const thick = @divTrunc(thickness, u);
    const wanted: i32 = @intFromFloat(@round(18 * proportion));
    const button = if (long < 2 * wanted) @divTrunc(long, 2) else wanted;
    const track = if (long <= 2 * button) 0 else long - 2 * button;
    // `ThumbThickness`: as much thinner than the bar on either side.
    const thumb_wanted: i32 = @intFromFloat(@round(9 * proportion));
    const across = thumb_wanted - @rem(thick - thumb_wanted, 2);
    var out = BarParts{
        .button = button * u,
        .track_at = button * u,
        .track = track * u,
        .across_at = @divTrunc(thick - across, 2) * u,
        .across = across * u,
    };
    const s = box.scroll orelse return out;
    const port = box.scrollport();
    const seen: f32 = @floatFromInt(if (vertical) port[3] else port[2]);
    const whole: f32 = @floatFromInt(if (vertical) s.height else s.width);
    const at: f32 = @floatFromInt(if (vertical) s.y else s.x);
    const most = whole - seen;
    if (most <= 0 or whole <= 0 or track <= 0) return out;
    const least: i32 = @intFromFloat(17 * proportion);
    const proportional: i32 = @intFromFloat(@round(seen / whole * @as(f32, @floatFromInt(track))));
    const length_of = @min(@max(proportional, least), track);
    const place = @max(0, at) * @as(f32, @floatFromInt(track - length_of)) / most;
    const moved: i32 = if (place > 0 and place < 1) 1 else @intFromFloat(@min(place, @as(f32, @floatFromInt(track))));
    out.thumb_at = (button + moved) * u;
    out.thumb = length_of * u;
    return out;
}

/// Where a scroll bar's thumb is, `item` a `thumb` - its bar -, the bar
/// across: what a press finds it at. Null where the content fits: no
/// thumb.
pub fn thumbOf(item: *const Item) ?Area {
    const parts = barParts(item.box, item.vertical, if (item.vertical) item.height else item.width, if (item.vertical) item.width else item.height);
    if (parts.thumb <= 0) return null;
    if (item.vertical) return .{ .x = item.x, .y = item.y + parts.thumb_at, .width = item.width, .height = parts.thumb };
    return .{ .x = item.x + parts.thumb_at, .y = item.y, .width = parts.thumb, .height = item.height };
}

/// A scroll bar's colours (`scrollbar-color`): its track's - its arrow
/// buttons' and its corner's too - and its thumb's - its arrows' too -;
/// Chrome's own where it is `auto`, the light scheme's or the dark's.
pub const BarColours = struct { track: u32, thumb: u32 };

pub fn barColours(box: *const Box, prefers_dark: bool) BarColours {
    const st = box.style.layout;
    if (!st.scrollbar_color_auto) return .{ .track = colourOf(box.style, st.scrollbar_track), .thumb = colourOf(box.style, st.scrollbar_thumb) };
    // css.library's used scheme: dark where only dark is named, or both
    // are and the user prefers it.
    const scheme = box.style.text.color_scheme;
    const dark = scheme.dark and (!scheme.light or prefers_dark);
    if (dark) return .{ .track = bar_dark_track, .thumb = bar_dark_thumb };
    return .{ .track = bar_light_track, .thumb = bar_light_thumb };
}

/// Chrome's own bars' colours, as its headless shell draws them.
const bar_light_track: u32 = 0xFFFCFCFC;
const bar_light_thumb: u32 = 0xFF8B8B8B;
const bar_light_pressed: u32 = 0xFF636363;
const bar_dark_track: u32 = 0xFF2C2C2C;
const bar_dark_thumb: u32 = 0xFF9F9F9F;
const bar_dark_pressed: u32 = 0xFFD1D1D1;

/// A bar's thumb's or arrow's colour while it is pressed
/// (`SetBarState`): Chrome's own darker - lighter in the dark scheme -;
/// a page's own `scrollbar-color` blended towards white where it is
/// dark, towards Chrome's darkest grey (#202124) where not, until the
/// two stand 1.8 to 1 apart in contrast (ui's `BlendForMinContrast`).
pub fn pressedColour(box: *const Box, colour: u32) u32 {
    if (box.style.layout.scrollbar_color_auto) {
        if (colour == bar_light_thumb) return bar_light_pressed;
        if (colour == bar_dark_thumb) return bar_dark_pressed;
    }
    const dark = luminance(colour) < 0.211692036;
    const target: u32 = if (dark) 0xFFFFFF else 0x202124;
    // The least share of the target, of 255, that stands far enough
    // apart, as ui's search for it finds it.
    var low: u32 = 0;
    var high: u32 = 256;
    var best: u32 = target;
    while (low < high) {
        const share = (low + high) / 2;
        const mixed = mixedBy(target, colour, share);
        if (contrast(mixed, colour) < 1.8) {
            low = share + 1;
        } else {
            best = mixed;
            high = share;
        }
    }
    return (colour & 0xFF000000) | (best & 0xFFFFFF);
}

/// `share` of 255 of `over` laid on `under`, each channel rounded.
fn mixedBy(over: u32, under: u32, share: u32) u32 {
    const a: f32 = @as(f32, @floatFromInt(share)) / 255;
    var out: u32 = 0;
    var shift: u5 = 0;
    while (shift < 24) : (shift += 8) {
        const f: f32 = @floatFromInt((over >> shift) & 0xFF);
        const b: f32 = @floatFromInt((under >> shift) & 0xFF);
        out |= @as(u32, @intFromFloat(f * a + b * (1 - a) + 0.5)) << shift;
    }
    return out;
}

/// A colour's relative luminance (WCAG 2's).
fn luminance(colour: u32) f32 {
    const Channel = struct {
        fn linear(v: u32) f32 {
            const c: f32 = @as(f32, @floatFromInt(v & 0xFF)) / 255;
            return if (c <= 0.04045) c / 12.92 else std.math.pow(f32, (c + 0.055) / 1.055, 2.4);
        }
    };
    return 0.2126 * Channel.linear(colour >> 16) + 0.7152 * Channel.linear(colour >> 8) + 0.0722 * Channel.linear(colour);
}

/// How far apart two colours stand in contrast (WCAG 2's ratio).
fn contrast(a: u32, b: u32) f32 {
    const la = luminance(a);
    const lb = luminance(b);
    return (@max(la, lb) + 0.05) / (@min(la, lb) + 0.05);
}

/// The coverage of a thumb's rounded ends, of 255, as Skia smooths the
/// 9-pixel thumb of a 15-pixel bar and the 6 of a thin one, measured on
/// Chrome's headless shell: by row from the end - the top's and the
/// bottom's of a vertical thumb, the left's and the right's of a
/// horizontal one -, each across the thumb.
const Ends = struct { rows: usize, across: usize, first: [5][9]u8, last: [5][9]u8 };
const ends_v = Ends{ .rows = 5, .across = 9, .first = .{
    .{ 0, 9, 144, 219, 248, 219, 142, 9, 0 },
    .{ 56, 217, 255, 255, 255, 255, 255, 214, 50 },
    .{ 129, 255, 255, 255, 255, 255, 255, 255, 129 },
    .{ 217, 255, 255, 255, 255, 255, 255, 255, 199 },
    .{ 248, 255, 255, 255, 255, 255, 255, 255, 241 },
}, .last = .{
    .{ 0, 9, 142, 219, 248, 219, 142, 9, 0 },
    .{ 7, 205, 255, 255, 255, 255, 255, 208, 7 },
    .{ 129, 255, 255, 255, 255, 255, 255, 255, 126 },
    .{ 217, 255, 255, 255, 255, 255, 255, 255, 199 },
    .{ 255, 255, 255, 255, 255, 255, 255, 255, 255 },
} };
const ends_h = Ends{ .rows = 5, .across = 9, .first = .{
    .{ 0, 56, 129, 217, 248, 217, 129, 7, 0 },
    .{ 9, 217, 255, 255, 255, 255, 255, 205, 9 },
    .{ 144, 255, 255, 255, 255, 255, 255, 255, 142 },
    .{ 219, 255, 255, 255, 255, 255, 255, 255, 219 },
    .{ 255, 255, 255, 255, 255, 255, 255, 255, 255 },
}, .last = .{
    .{ 0, 50, 129, 199, 241, 199, 126, 7, 0 },
    .{ 9, 214, 255, 255, 255, 255, 255, 208, 9 },
    .{ 142, 255, 255, 255, 255, 255, 255, 255, 142 },
    .{ 219, 255, 255, 255, 255, 255, 255, 255, 219 },
    .{ 255, 255, 255, 255, 255, 255, 255, 255, 255 },
} };
const ends_thin_v = Ends{ .rows = 3, .across = 6, .first = .{
    .{ 25, 162, 232, 232, 162, 25, 0, 0, 0 },
    .{ 167, 255, 255, 255, 255, 167, 0, 0, 0 },
    .{ 241, 255, 255, 255, 255, 241, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
}, .last = .{
    .{ 25, 162, 232, 232, 162, 25, 0, 0, 0 },
    .{ 167, 255, 255, 255, 255, 167, 0, 0, 0 },
    .{ 241, 255, 255, 255, 255, 241, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
} };
const ends_thin_h = Ends{ .rows = 3, .across = 6, .first = .{
    .{ 25, 167, 241, 241, 167, 25, 0, 0, 0 },
    .{ 162, 255, 255, 255, 255, 162, 0, 0, 0 },
    .{ 232, 255, 255, 255, 255, 232, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
}, .last = .{
    .{ 25, 167, 241, 241, 167, 25, 0, 0, 0 },
    .{ 162, 255, 255, 255, 255, 162, 0, 0, 0 },
    .{ 232, 255, 255, 255, 255, 232, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    .{ 0, 0, 0, 0, 0, 0, 0, 0, 0 },
} };

/// A bar item (`thumb`) drawn as Chrome draws its bar over the track
/// painted under it: its two arrows and its thumb, each in its pressed
/// colour where it is the part pressed (`SetBarState`); in whole
/// pixels, (`bar_x`, `bar_y`) the bar's top left, by `fill(context, x0,
/// y0, x1, y1, colour)` - a colour with less than full alpha laid over
/// what is there.
pub fn drawBar(item: *const Item, bar_x: i32, bar_y: i32, context: anytype, comptime fill: fn (@TypeOf(context), i32, i32, i32, i32, u32) void) void {
    const u = seam.unit;
    const box = item.box;
    const vertical = item.vertical;
    const long = @divTrunc(if (vertical) item.height else item.width, u);
    const thick = @divTrunc(if (vertical) item.width else item.height, u);
    const parts = barParts(box, vertical, if (vertical) item.height else item.width, if (vertical) item.width else item.height);
    const pressed: u32 = if (box.scroll) |s| s.pressed else 0;
    const button = @divTrunc(parts.button, u);
    if (button > 0) {
        const back: u32 = if (vertical) sdk_html.HTMLHP_ARROW_UP else sdk_html.HTMLHP_ARROW_LEFT;
        const forth: u32 = if (vertical) sdk_html.HTMLHP_ARROW_DOWN else sdk_html.HTMLHP_ARROW_RIGHT;
        for ([2]u32{ back, forth }) |part| {
            const start = if (part == back) 0 else long - button;
            const x0 = if (vertical) bar_x else bar_x + start;
            const y0 = if (vertical) bar_y + start else bar_y;
            const w = if (vertical) thick else button;
            const h = if (vertical) button else thick;
            const down = pressed == part;
            drawArrow(x0, y0, w, h, part, down, if (down) pressedColour(box, item.colour) else item.colour, context, fill);
        }
    }
    if (parts.thumb <= 0) return;
    const thumb_pressed = pressed == (if (vertical) sdk_html.HTMLHP_THUMB_V else sdk_html.HTMLHP_THUMB_H);
    const colour = if (thumb_pressed) pressedColour(box, item.colour) else item.colour;
    const thumb_from = @divTrunc(parts.thumb_at, u);
    const length = @divTrunc(parts.thumb, u);
    const across_at = @divTrunc(parts.across_at, u);
    const across = @divTrunc(parts.across, u);
    const ends: ?*const Ends = if (across == 9 and length >= 10)
        (if (vertical) &ends_v else &ends_h)
    else if (across == 6 and length >= 6)
        (if (vertical) &ends_thin_v else &ends_thin_h)
    else
        null;
    // In the thumb's own frame: `a` along the bar, `c` across it.
    const Thumb = struct {
        x: i32,
        y: i32,
        vertical: bool,
        fn put(t: @This(), ctx: @TypeOf(context), a0: i32, c0: i32, a1: i32, c1: i32, col: u32) void {
            if (t.vertical) fill(ctx, t.x + c0, t.y + a0, t.x + c1, t.y + a1, col) else fill(ctx, t.x + a0, t.y + c0, t.x + a1, t.y + c1, col);
        }
    };
    const t = Thumb{ .x = if (vertical) bar_x + across_at else bar_x + thumb_from, .y = if (vertical) bar_y + thumb_from else bar_y + across_at, .vertical = vertical };
    if (ends) |e| {
        const rows: i32 = @intCast(e.rows);
        t.put(context, rows, 0, length - rows, across, colour);
        for (0..e.rows) |r| {
            const ri: i32 = @intCast(r);
            putRow(t, context, ri, &e.first[r], e.across, colour);
            putRow(t, context, length - 1 - ri, &e.last[r], e.across, colour);
        }
        return;
    }
    // Short of its ends' rows - a track shorter than the least thumb -:
    // a rounded rectangle as round as it is thin, each pixel covered as
    // much as 16 points in it are.
    const radius: f32 = @as(f32, @floatFromInt(@min(length, across))) / 2;
    var a: i32 = 0;
    while (a < length) : (a += 1) {
        var c: i32 = 0;
        while (c < across) : (c += 1) {
            var count: u32 = 0;
            for (0..4) |i| {
                for (0..4) |j| {
                    const pa = @as(f32, @floatFromInt(a)) + (@as(f32, @floatFromInt(i)) + 0.5) / 4;
                    const pc = @as(f32, @floatFromInt(c)) + (@as(f32, @floatFromInt(j)) + 0.5) / 4;
                    if (inRounded(pa, pc, @floatFromInt(length), @floatFromInt(across), radius)) count += 1;
                }
            }
            if (count > 0) t.put(context, a, c, a + 1, c + 1, shareOf(colour, @intCast(count * 255 / 16)));
        }
    }
}

/// A vertical thumb of a bar 15 wide, 9 across from (`x`, `y`) and
/// `length` long, its ends rounded as `drawBar` rounds them (since 1.64:
/// a media list's bar).
pub fn thumbRows(x: i32, y: i32, length: i32, colour: u32, context: anytype, comptime fill: fn (@TypeOf(context), i32, i32, i32, i32, u32) void) void {
    const Thumb = struct {
        x: i32,
        y: i32,
        fn put(t: @This(), ctx: @TypeOf(context), a0: i32, c0: i32, a1: i32, c1: i32, col: u32) void {
            fill(ctx, t.x + c0, t.y + a0, t.x + c1, t.y + a1, col);
        }
    };
    const t = Thumb{ .x = x, .y = y };
    if (length < 10) {
        t.put(context, 0, 0, length, 9, colour);
        return;
    }
    const e = &ends_v;
    const rows: i32 = @intCast(e.rows);
    t.put(context, rows, 0, length - rows, 9, colour);
    for (0..e.rows) |r| {
        const ri: i32 = @intCast(r);
        putRow(t, context, ri, &e.first[r], e.across, colour);
        putRow(t, context, length - 1 - ri, &e.last[r], e.across, colour);
    }
}

/// One row of a thumb's end across it, from `table`'s shares, each run
/// of one share as one rectangle.
fn putRow(t: anytype, context: anytype, a: i32, row: *const [9]u8, across: usize, colour: u32) void {
    var c: usize = 0;
    while (c < across) {
        var end = c + 1;
        while (end < across and row[end] == row[c]) end += 1;
        if (row[c] > 0) t.put(context, a, @intCast(c), a + 1, @intCast(end), if (row[c] == 255) colour else shareOf(colour, row[c]));
        c = end;
    }
}

/// Whether a point is in a `w` by `h` rectangle at 0, 0 with every
/// corner rounded by `r`.
fn inRounded(x: f32, y: f32, w: f32, h: f32, r: f32) bool {
    const cx = std.math.clamp(x, r, w - r);
    const cy = std.math.clamp(y, r, h - r);
    const dx = x - cx;
    const dy = y - cy;
    return dx * dx + dy * dy <= r * r;
}

/// A bar's arrow, in its button `w` by `h` at (`x0`, `y0`), as Chrome
/// draws one where it has no font of arrows (Fluent's `GetArrowRect`,
/// the base theme's `PathForArrow`): a triangle 9 pixels on its side -
/// 7 while pressed - as the button is to 18 pixels, centred in it and a
/// pixel towards its end, filled unsmoothed - each pixel whose middle it
/// holds.
fn drawArrow(x0: i32, y0: i32, w: i32, h: i32, part: u32, pressed: bool, colour: u32, context: anytype, comptime fill: fn (@TypeOf(context), i32, i32, i32, i32, u32) void) void {
    if (w <= 0 or h <= 0) return;
    const least = @min(w, h);
    const scale: f32 = @as(f32, @floatFromInt(@max(w, h))) / 18;
    const unscaled: f32 = if (pressed) 7 else 9;
    var side: i32 = @intFromFloat(@ceil(unscaled * scale));
    side += @rem(least - side, 2);
    const aw: f32 = @floatFromInt(@min(w, side));
    const ah: f32 = @floatFromInt(@min(h, side));
    var ax: f32 = @floor((@as(f32, @floatFromInt(w)) - aw) / 2);
    var ay: f32 = @floor((@as(f32, @floatFromInt(h)) - ah) / 2);
    const back = part == sdk_html.HTMLHP_ARROW_UP or part == sdk_html.HTMLHP_ARROW_LEFT;
    const offset = @round((if (back) @as(f32, -1) else 1) * scale);
    const up_down = part == sdk_html.HTMLHP_ARROW_UP or part == sdk_html.HTMLHP_ARROW_DOWN;
    if (up_down) ay += offset else ax += offset;
    var pts: [3][2]f32 = undefined;
    if (up_down) {
        const rise: i32 = @divTrunc(@as(i32, @intFromFloat(@round(ah))), 2) + 1;
        const base_y = ay + ah - @as(f32, @floatFromInt(@divTrunc(rise, 2))) + 1;
        pts = .{ .{ ax, base_y }, .{ ax + aw, base_y }, .{ ax + aw / 2, base_y - @as(f32, @floatFromInt(rise)) } };
        if (part == sdk_html.HTMLHP_ARROW_DOWN) {
            const cy = ay + ah / 2;
            for (&pts) |*q| q[1] = 2 * cy - q[1];
        }
    } else {
        const run: i32 = @divTrunc(@as(i32, @intFromFloat(@round(aw))), 2) + 1;
        const base_x = ax + @as(f32, @floatFromInt(@divTrunc(run, 2)));
        pts = .{ .{ base_x, ay }, .{ base_x, ay + ah }, .{ base_x + @as(f32, @floatFromInt(run)), ay + ah / 2 } };
        if (part == sdk_html.HTMLHP_ARROW_LEFT) {
            const cx = ax + aw / 2;
            for (&pts) |*q| q[0] = 2 * cx - q[0];
        }
    }
    var y: i32 = 0;
    while (y < h) : (y += 1) {
        var x: i32 = 0;
        while (x < w) {
            if (!inTriangle(pts, @as(f32, @floatFromInt(x)) + 0.5, @as(f32, @floatFromInt(y)) + 0.5)) {
                x += 1;
                continue;
            }
            var end = x + 1;
            while (end < w and inTriangle(pts, @as(f32, @floatFromInt(end)) + 0.5, @as(f32, @floatFromInt(y)) + 0.5)) end += 1;
            fill(context, x0 + x, y0 + y, x0 + end, y0 + y + 1, colour);
            x = end;
        }
    }
}

/// Whether a point is in a triangle or on its edge.
fn inTriangle(pts: [3][2]f32, x: f32, y: f32) bool {
    const Side = struct {
        fn of(a: [2]f32, b: [2]f32, px: f32, py: f32) f32 {
            return (px - b[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (py - b[1]);
        }
    };
    const d1 = Side.of(pts[0], pts[1], x, y);
    const d2 = Side.of(pts[1], pts[2], x, y);
    const d3 = Side.of(pts[2], pts[0], x, y);
    const negative = d1 < 0 or d2 < 0 or d3 < 0;
    const positive = d1 > 0 or d2 > 0 or d3 > 0;
    return !(negative and positive);
}

/// Where a scroll container's bars are, from its border box's corner,
/// in 64ths (`barPlaces`): each bar's track, its corner, null for what
/// it has not.
pub const BarPlaces = struct {
    v: ?Area = null,
    h: ?Area = null,
    /// The corner where its two bars meet; or, where it resizes, its
    /// resizer's (`resizer`) - where they would meet, as thick as the
    /// bar it has, 15 pixels square with none.
    corner: ?Area = null,
    resizer: bool = false,
};

/// Where a scroll container's bars and its corner are, as Blink places
/// them (its `CornerRect`, `HorizontalScrollbarStart`): the vertical bar
/// down its right side - its left, right to left - and the horizontal
/// one along its bottom, within its border; where it resizes (`resize`)
/// and is shown, its resizer's corner at their end, the bottom right of
/// its padding box - its bottom left right to left -, which a bar alone
/// is shortened by (since 1.44). Not a `::before`'s or an `::after`'s,
/// which `resize` does not apply to (CSS UI 4's 5.1; as Chrome 158 has
/// it, since 1.56).
pub fn barPlaces(box: *const Box) BarPlaces {
    const s = box.scroll orelse return .{};
    const port = box.scrollport();
    const resizes = box.style.ui.resize != .none and !box.flags.hidden and box.pseudo == .none;
    // Saturating, as the layout's sizes are: a fieldset's scrollport is
    // below its legend (`Box.scrollport`), however far down that reaches.
    const pad_left = port[0] -| (if (s.bar_left) s.bar_v else 0);
    const pad_right = port[0] +| port[2] +| (if (s.bar_left) 0 else s.bar_v);
    const pad_bottom = port[1] +| port[3] +| s.bar_h;
    var out = BarPlaces{ .resizer = resizes };
    if (resizes or (s.bar_v > 0 and s.bar_h > 0)) {
        const w = if (s.bar_v > 0) s.bar_v else if (s.bar_h > 0) s.bar_h else 15 * seam.unit;
        const h = if (s.bar_h > 0) s.bar_h else if (s.bar_v > 0) s.bar_v else 15 * seam.unit;
        out.corner = .{ .x = if (s.bar_left) pad_left else pad_right -| w, .y = pad_bottom -| h, .width = w, .height = h };
    }
    if (s.bar_v > 0) {
        const short = if (resizes and s.bar_h == 0) out.corner.?.height else 0;
        out.v = .{ .x = if (s.bar_left) pad_left else pad_right -| s.bar_v, .y = port[1], .width = s.bar_v, .height = @max(0, port[3] -| short) };
    }
    if (s.bar_h > 0) {
        const short = if (resizes and s.bar_v == 0) out.corner.?.width else 0;
        out.h = .{ .x = port[0] +| (if (s.bar_left) short else 0), .y = port[1] +| port[3], .width = @max(0, port[2] -| short), .height = s.bar_h };
    }
    return out;
}

/// Which way a box resizes (`resize`; Blink's `UsedResize`): `block` and
/// `inline` as its writing mode turns them; null for none.
pub fn usedResize(box: *const Box) ?enum { both, horizontal, vertical } {
    const across = !box_mod.Frame.of(box.style.text.writing_mode).vertical();
    return switch (box.style.ui.resize) {
        .none => null,
        .both => .both,
        .horizontal => .horizontal,
        .vertical => .vertical,
        .block => if (across) .vertical else .horizontal,
        .@"inline" => if (across) .horizontal else .vertical,
    };
}

/// A rectangle on the page, in 64ths.
pub const Area = struct {
    x: i32,
    y: i32,
    width: i32,
    height: i32,

    /// The box `which` names, `a` being `box`'s border box, or a part of
    /// it that has the sides `sides`: less the borders there, and less
    /// the padding too for the content box.
    fn inner(a: Area, box: *const Box, sides: [4]bool, which: css.VisualBox) Area {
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
    fn scrolledInner(a: Area, box: *const Box, which: css.VisualBox) Area {
        if (which != .content_box) return a;
        const pad = box.padding;
        return .{ .x = a.x + pad[left], .y = a.y + pad[top], .width = a.width - pad[left] - pad[right], .height = a.height - pad[top] - pad[bottom] };
    }

    /// What two areas share; null where they share nothing.
    fn meet(a: Area, b: Area) ?Area {
        const l = @max(a.x, b.x);
        const t = @max(a.y, b.y);
        const r = @min(a.x + a.width, b.x + b.width);
        const bt = @min(a.y + a.height, b.y + b.height);
        if (r <= l or bt <= t) return null;
        return .{ .x = l, .y = t, .width = r - l, .height = bt - t };
    }
};

const all_sides = [4]bool{ true, true, true, true };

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
    /// Its place in the tree's order among its context's layers.
    order: usize = 0,
    /// Not a layer: a multi-column container whose floats are painted
    /// here, in the pieces of its flow (`floatsOf`, since 1.56).
    columns: bool = false,

    fn before(_: void, a: Layer, b: Layer) bool {
        return a.z < b.z;
    }
};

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
};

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
fn attachmentOf(bg: *const css.Background, i: u32) css.Attachment {
    return itemOf(css.Attachment, bg.attachments, bg.attachment_count, i, .scroll);
}

/// What a scroll container's content takes - its border box's corner at
/// (`x`, `y`) -, as it is when not scrolled: its scrollport's corner, as
/// wide and as tall as that or as far as what it holds reaches; where a
/// layer `local` to it is placed and drawn.
fn scrolledArea(box: *const Box, x: i32, y: i32) Area {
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

/// What paints a page into a list.
/// A box's border box rounded, in pixels from its corner (`left`,
/// `top`), a whole pixel of the page; its borders' and paddings'
/// widths, top, right, bottom, left.
const Rounded = struct {
    left: i32,
    top: i32,
    outer: fx_mod.Round,
    border: [4]f32,
    padding: [4]f32,

    /// The box `which` names, its corners as rounded as is left of them.
    fn of(r: Rounded, which: css.VisualBox) fx_mod.Round {
        return switch (which) {
            .border_box => r.outer,
            .padding_box => r.outer.inner(r.border),
            .content_box => r.outer.inner(.{ r.border[0] + r.padding[0], r.border[1] + r.padding[1], r.border[2] + r.padding[2], r.border[3] + r.padding[3] }),
        };
    }
};

/// A length-percentage in pixels, its percentage of `basis` pixels: as
/// the effects ask for one.
/// A box whose outline is still to be drawn: its style, and its border
/// box - or its part's, for an inline box's -; and the clips and scrolls
/// of the boxes it is in that were open where it was painted, which it
/// is drawn within (since 1.56): the innermost of them in the painter's
/// `outline_links` (`chain`, `no_link` for none), and how many they are.
const Outline = struct {
    box: *const Box,
    style: *const css.Style,
    area: Area,
    chain: u32 = no_link,
    depth: u32 = 0,
};

/// A clip or scroll of an outline's chain (`Outline.chain`): the link,
/// and the one it is inside - its place in `outline_links`, or
/// `no_link`. Those of boxes nested shared by the outlines in them, so
/// that what is kept for them and what is drawn for them grows with
/// the boxes, not with how deep they are each (since 1.56).
const ChainLink = struct { link: Link, up: u32 };

const no_link = std.math.maxInt(u32);

/// A block whose lines are painted, at (`x`, `y`) (`Painter.line_block`).
const LineBlock = struct { box: *const Box, x: i32, y: i32 };

/// What a text's shadow does to what is drawn of it (`Painter.tint`).
const Tint = struct {
    dx: i32,
    dy: i32,
    colour: u32,
};

const Lengths = struct {
    layout: *flow.Layout,

    pub fn px(l: Lengths, value: css.LengthPercentage, basis: f32) f32 {
        return toPx(l.layout.length(value, seam.fromPx(basis)));
    }
};

/// The box round two boxes.
fn unite(a: Area, b: Area) Area {
    const x = @min(a.x, b.x);
    const y = @min(a.y, b.y);
    return .{ .x = x, .y = y, .width = @max(a.x +| a.width, b.x +| b.width) -| x, .height = @max(a.y +| a.height, b.y +| b.height) -| y };
}

/// 64ths in pixels.
fn toPx(v: i32) f32 {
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
        if (!e.translate.none) m = m.then(space.Mat4.translate(toPx(p.layout.length(e.translate.x, w)), toPx(p.layout.length(e.translate.y, h)), e.translate.z));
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

    /// One of a `transform`'s functions as a 4 by 4 matrix, its lengths
    /// of a box `w` by `h` (64ths).
    fn depthFunction(p: Placer, t: *const css.Transform, w: i32, h: i32) space.Mat4 {
        const v = t.values;
        return switch (t.kind) {
            .matrix => space.Mat4.fromAffine(.{ .a = v[0], .b = v[1], .c = v[2], .d = v[3], .e = v[4], .f = v[5] }),
            .translate => space.Mat4.translate(toPx(p.layout.length(t.x, w)), toPx(p.layout.length(t.y, h)), 0),
            .scale => space.Mat4.scale(v[0], v[1], 1),
            .rotate => space.Mat4.rotate(0, 0, 1, v[0]),
            .skew => space.Mat4.skew(v[0], v[1]),
            .matrix3d => space.Mat4.fromColumns(v),
            .translate3d => space.Mat4.translate(toPx(p.layout.length(t.x, w)), toPx(p.layout.length(t.y, h)), v[0]),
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
        if (!e.translate.none) m = m.then(vector.Matrix.translate(toPx(p.layout.length(e.translate.x, w)), toPx(p.layout.length(e.translate.y, h))));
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
                    .translate => vector.Matrix.translate(toPx(p.layout.length(t.x, w)), toPx(p.layout.length(t.y, h))),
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
fn isNothing(v: css.LengthPercentage) bool {
    return v.kind != .expression and v.px == 0 and v.percent == 0;
}

/// Where a fieldset's ground and border are drawn under its rendered
/// legend (`flow.legendOf`), its border box `own` (Blink's
/// `FieldsetPaintInfo`, Chrome 158; since 1.54): its border box less
/// half of what the legend's border box is deeper than the border at its
/// block-start side - the top, the right in `vertical-rl` and
/// `sideways-rl`, the left in `vertical-lr` and `sideways-lr` -; and the
/// part of that side its border is not drawn in, as long as the legend's
/// border box along it and as deep as the deeper of the two from the
/// border box's edge - where the legend stands, not moved where it is
/// positioned relatively, as Blink keeps it. Its border box alone, and
/// no part left out, for any other box. Saturating, as the layout's
/// sizes are.
const LegendCut = struct { area: Area, hole: ?Area = null };

fn legendCut(l: *flow.Layout, box: *const Box, own: Area) LegendCut {
    var out = LegendCut{ .area = own };
    const n = box.node orelse return out;
    if (!tree.isHtml(n, .fieldset)) return out;
    const lg = flow.legendOf(box) orelse return out;
    var lx = own.x +| lg.x;
    var ly = own.y +| lg.y;
    // Where it stands: its relative offset, in the fieldset's content
    // box, taken back.
    if (lg.flags.positioned and lg.style.layout.position == .relative) {
        const cw = @max(0, box.width -| box.border[left] -| box.border[right] -| box.padding[left] -| box.padding[right]);
        const ch = @max(0, box.height -| box.border[top] -| box.border[bottom] -| box.padding[top] -| box.padding[bottom]);
        const d = position.relative(l, lg, cw, ch, box.style.text.direction == .rtl);
        lx -|= d[0];
        ly -|= d[1];
    }
    switch (box.style.text.writing_mode) {
        .horizontal_tb => {
            const b = box.border[top];
            const half = @divTrunc(@max(0, lg.height -| b), 2);
            out.area.y +|= half;
            out.area.height -|= half;
            out.hole = .{ .x = lx, .y = own.y, .width = lg.width, .height = @max(lg.height, b) };
        },
        .vertical_rl, .sideways_rl => {
            const b = box.border[right];
            const deep = @max(lg.width, b);
            out.area.width -|= @divTrunc(@max(0, lg.width -| b), 2);
            out.hole = .{ .x = own.x +| own.width -| deep, .y = ly, .width = deep, .height = lg.height };
        },
        .vertical_lr, .sideways_lr => {
            const b = box.border[left];
            const half = @divTrunc(@max(0, lg.width -| b), 2);
            out.area.x +|= half;
            out.area.width -|= half;
            out.hole = .{ .x = own.x, .y = ly, .width = @max(lg.width, b), .height = lg.height };
        },
    }
    return out;
}

/// How a border, an outline or a rule of `style` is drawn: in dashes,
/// in dots (since html.library 1.14), as two lines, in its colour's
/// shades (since 1.55), else whole.
fn lineStroke(style: anytype) fx_mod.Stroke {
    return switch (style) {
        .dashed => .dashed,
        .dotted => .dotted,
        .double => .double,
        .groove => .groove,
        .ridge => .ridge,
        .inset => .inset,
        .outset => .outset,
        else => .solid,
    };
}

/// A column rule's or a collapsed border's style as Blink draws it
/// (since 1.55): `inset` as `ridge`, `outset` as `groove`.
fn ruleStroke(style: css.BorderStyle) fx_mod.Stroke {
    return switch (style) {
        .inset => .ridge,
        .outset => .groove,
        else => lineStroke(style),
    };
}

/// The colour side `side` of a box's border is drawn in (since 1.55):
/// its own - but `currentcolor` in a style Blink shades, `inset`,
/// `outset`, `groove` or `ridge`, #EEEEEE whatever the text's colour,
/// as Chrome 158 has it, on any box but a table, a table's cell and its
/// caption. Since 1.56 so too a colour made from `currentcolor`
/// (`via_current`): the colour css.library works out with #EEEEEE put
/// in for `currentcolor` (`border_three_d`), as Chrome does for these
/// styles.
fn borderPen(box: *const Box, st: *const css.Style, side: usize) u32 {
    const c = st.edges.border_color[side];
    if (c.current or c.via_current) {
        switch (st.edges.border_style[side]) {
            .inset, .outset, .groove, .ridge => switch (box.part) {
                .table, .cell, .caption => {},
                else => return st.edges.border_three_d[side],
            },
            else => {},
        }
    }
    return colourOf(st, c);
}

/// A width in 64ths as whole pixels, the half up.
fn wholePx(v: i32) i32 {
    return @divFloor(v +| seam.unit / 2, seam.unit);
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

    const Bare = struct { box: *const Box, first: bool };
    const ShapedBorder = struct { shaped: fx_mod.Shaped, reach: [4]f32, gx: i32, gy: i32 };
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

    fn add(p: *Painter, item: Item) Error!void {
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

    fn rect(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32) Error!void {
        if (p.tint) |t| {
            if (t.colour >> 24 == 0 or w <= 0 or h <= 0) return;
            return p.add(.{ .kind = .rect, .box = box, .x = x +| t.dx, .y = y +| t.dy, .width = w, .height = h, .colour = t.colour, .ink = true });
        }
        // As coverage its shape counts, not its colour.
        if (colour >> 24 == 0 and !p.coverage_lines or w <= 0 or h <= 0) return;
        try p.add(.{ .kind = .rect, .box = box, .x = x, .y = y, .width = w, .height = h, .colour = colour });
    }

    /// A rule `w` by `h` - a table's collapsed border, a column rule -
    /// along its length, down for `down`: whole, or in dashes or dots
    /// (`fx.Line`) where the painter draws effects.
    fn rule(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32, stroke: fx_mod.Stroke, down: bool) Error!void {
        const store = p.fx orelse return p.rect(box, x, y, w, h, colour);
        if (stroke == .solid or colour >> 24 == 0 or w <= 0 or h <= 0) return p.rect(box, x, y, w, h, colour);
        // The item on whole pixels, the line within it where it is.
        const l = @divFloor(x, seam.unit);
        const t = @divFloor(y, seam.unit);
        // Saturating, as the layout's sizes are.
        const r = @divFloor(x +| w +| (seam.unit - 1), seam.unit);
        const b = @divFloor(y +| h +| (seam.unit - 1), seam.unit);
        const index = try store.add(p.memory, .{ .line = .{
            .x = toPx(x -| l *| seam.unit),
            .y = toPx(y -| t *| seam.unit),
            .length = toPx(if (down) h else w),
            .width = toPx(if (down) w else h),
            .down = down,
            .stroke = stroke,
            .colour = colour,
        } });
        try p.add(.{ .kind = .effect, .box = box, .x = l *| seam.unit, .y = t *| seam.unit, .width = (r -| l) *| seam.unit, .height = (b -| t) *| seam.unit, .effect = index });
    }

    /// A container's gap decorations (`gaps.zig`, since 1.72), over its
    /// background and borders, within its clip and scrolled with what it
    /// holds, as column rules are drawn.
    fn gapRules(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.flags.hidden) return;
        for (box.gap_rules) |r| {
            try p.sideRule(box, x +| r.x, y +| r.y, r.width, r.height, colourOf(box.style, r.colour), ruleStroke(r.style), r.down);
        }
    }

    /// A column rule or a table's collapsed border `w` by `h` in
    /// `stroke` (since 1.55): a line of dashes or dots (`rule`), else in
    /// bands across it as Blink draws the left side of a border where it
    /// runs `down` the page, the top side where it runs across it
    /// (`fx.bandsOf`) - `double` two lines, `groove` and `ridge` two
    /// halves in their shades, the first the larger.
    fn sideRule(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32, stroke: fx_mod.Stroke, down: bool) Error!void {
        if (stroke == .dashed or stroke == .dotted) return p.rule(box, x, y, w, h, colour, stroke, down);
        const thick = if (down) w else h;
        if (thick <= 0) return;
        const bands = fx_mod.bandsOf(stroke, colour, if (down) left else top, @max(1, wholePx(thick)), false);
        for (bands.items(), 0..) |band, k| {
            const from = band.from * seam.unit;
            // The last reaching the rule's edge, whatever its width in
            // 64ths.
            const t = if (k + 1 == bands.count) thick -| from else (band.to - band.from) * seam.unit;
            if (down) try p.rect(box, x +| from, y, t, h, band.pen) else try p.rect(box, x, y +| from, w, t, band.pen);
        }
    }

    /// The outlines of the boxes painted since `mark` (CSS UI 4's §4),
    /// over what they hold: round the border box, `outline-offset` out
    /// from it, its corners rounded as the box's are spread so far.
    /// `double` is two lines `(width + 1) / 3` wide each, `dashed` and
    /// `dotted` dashes and dots, `groove`, `ridge`, `inset` and
    /// `outset` the outline's colour's shades with corners as Blink's
    /// border painter draws them (`fx.drawBorder`, since 1.55) - square
    /// bands of them where there are no effects -, `auto` as Blink
    /// draws a focus ring (`focusRing`).
    fn drawOutlines(p: *Painter, mark: usize) Error!void {
        defer p.outlines.len = mark;
        // The links opened for the outline drawn last, past those open
        // still, kept open for the next as far as its chain is the same:
        // the outlines of boxes nested drawn within a clip each, not
        // within all those around them again for each (since 1.56).
        p.drawn_chain.clear();
        var i = mark;
        while (i < p.outlines.len) : (i += 1) {
            const o = p.outlines.items()[i];
            // Within the clips and scrolls of the boxes it is in that are
            // shut by now: those open where it was painted, past those
            // open still.
            const from = @min(p.open_links.len, o.depth);
            p.wanted_chain.clear();
            try p.wanted_chain.reserve(p.memory, o.depth - from);
            p.wanted_chain.len = o.depth - from;
            var at = o.chain;
            var k = o.depth;
            while (k > from) {
                k -= 1;
                p.wanted_chain.items()[k - from] = at;
                at = p.outline_links.items()[at].up;
            }
            const drawn = p.drawn_chain.items();
            const wanted = p.wanted_chain.items();
            var same: usize = 0;
            while (same < drawn.len and same < wanted.len and drawn[same] == wanted[same]) same += 1;
            try p.closeChain(same);
            for (wanted[same..]) |id| {
                try p.openLink(p.outline_links.items()[id].link);
                try p.drawn_chain.append(p.memory, id);
            }
            try p.drawOutline(o);
        }
        try p.closeChain(0);
    }

    /// The links opened as outlines are drawn (`drawn_chain`) shut,
    /// the innermost first, but for the first `keep`.
    fn closeChain(p: *Painter, keep: usize) Error!void {
        while (p.drawn_chain.len > keep) {
            const id = p.drawn_chain.pop().?;
            try p.closeLink(p.outline_links.items()[id].link);
        }
    }

    /// One outline (`drawOutlines`).
    fn drawOutline(p: *Painter, o: Outline) Error!void {
        if (o.style.effects.outline_style == .auto) {
            try p.focusRing(o);
            return;
        }
        const e = o.style.effects;
        const colour = if (e.outline_color_auto) colourOf(o.style, .{ .current = true }) else colourOf(o.style, e.outline_color);
        if (colour >> 24 == 0) return;
        const width = seam.fromPx(e.outline_width);
        // `inset`: inside the border box by its width.
        const offset = if (e.outline_offset_inset) -width else seam.fromPx(e.outline_offset);
        const kind = fx_mod.effective(lineStroke(e.outline_style), wholePx(width));
        // Along a border shape where it is solid or double, as Chrome 159
        // draws it; its other styles around the border box as ever.
        if (e.outline_style == .solid or e.outline_style == .double) {
            if (p.borderShapeOf(o.box, o.style)) |bs| return p.shapedOutline(o, bs, colour, @round(toPx(width)), @round(toPx(offset)), e.outline_style == .double);
        }
        const plain = kind == .solid or kind == .double;
        if (p.roundOf(o.box, o.style, o.area, all_sides, !plain)) |r| {
            const outer = r.outer.spread(toPx(offset +| width));
            const inner = r.outer.spread(toPx(offset));
            // Rounded dashes and dots as before Blink's painter; the
            // rest - square ones too, since 1.55 - as it draws a
            // border, which it draws an outline as.
            const dashes = kind == .dashed or kind == .dotted;
            try p.ring(o.box, r, outer, inner, colour, kind, kind != .solid and (!dashes or (outer.isSquare() and inner.isSquare())));
            return;
        }
        // Square: each band a ring of squares.
        const a = o.area;
        const out = offset +| width;
        const ox = a.x -| out;
        const oy = a.y -| out;
        const ow = a.width +| 2 *| out;
        const oh = a.height +| 2 *| out;
        if (ow <= 0 or oh <= 0) return;
        const bands = fx_mod.bandsOf(kind, colour, top, wholePx(width), false);
        for (0..bands.count) |k| {
            var pens: [4]u32 = undefined;
            var from: [4]i32 = undefined;
            var thick: [4]i32 = undefined;
            for (0..4) |side| {
                const b = fx_mod.bandsOf(kind, colour, side, wholePx(width), false).bands[k];
                pens[side] = b.pen;
                from[side] = b.from * seam.unit;
                thick[side] = (b.to - b.from) * seam.unit;
            }
            // The last band reaching the outline's edge, whatever
            // its width in 64ths.
            if (k + 1 == bands.count) {
                for (&thick, from) |*t, f| t.* = width -| f;
            }
            try p.bandRing(o.box, ox, oy, ow, oh, from, thick, pens);
        }
    }

    /// A ring of squares `ow` by `oh` from (`ox`, `oy`), each side's
    /// `from[side]` in from the edge and `thick[side]` wide, in its pen:
    /// the top and the bottom across, the left and the right between.
    fn bandRing(p: *Painter, box: *const Box, ox: i32, oy: i32, ow: i32, oh: i32, from: [4]i32, thick: [4]i32, pens: [4]u32) Error!void {
        const l = ox +| from[left];
        const r = ox +| ow -| from[right];
        const t = oy +| from[top];
        const b = oy +| oh -| from[bottom];
        if (r <= l or b <= t) return;
        const between = b -| t -| thick[top] -| thick[bottom];
        try p.rect(box, l, t, r -| l, thick[top], pens[top]);
        try p.rect(box, l, b -| thick[bottom], r -| l, thick[bottom], pens[bottom]);
        try p.rect(box, l, t +| thick[top], thick[left], between, pens[left]);
        try p.rect(box, r -| thick[right], t +| thick[top], thick[right], between, pens[right]);
    }

    /// An outline `auto` drawn as Blink draws a focus ring (since 1.42),
    /// whatever its width: two pixels of the outline's colour across the
    /// edge `outline-offset` out from the border box - a pixel further in
    /// where the box has a border all round, all of it within the border
    /// box for `inset` -, and a pixel of white round
    /// them - of #101010 round a light ring, as in a dark scheme. Its
    /// corners are the border box's grown as far where it has radii, a
    /// circle round a radio button, 2 pixels round a checkbox, a colour
    /// and a field drawn as the system draws it (`nativeLook`), else 3.
    fn focusRing(p: *Painter, o: Outline) Error!void {
        const st = o.style;
        const e = st.effects;
        const colour = if (e.outline_color_auto) colourOf(st, .{ .current = true }) else colourOf(st, e.outline_color);
        if (colour >> 24 == 0) return;
        var offset: f32 = e.outline_offset;
        var thinnest = o.box.border[0];
        for (o.box.border[1..]) |b| thinnest = @min(thinnest, b);
        if (thinnest >= seam.unit) offset -= 1;
        // `inset`: all of it, the white too, within the border box.
        if (e.outline_offset_inset) offset = -2;
        const halo: u32 = if (lightColour(colour)) 0xFF101010 else 0xFFFFFFFF;
        // Along a border shape's outer edge, as Chrome 159 draws it
        // (since 1.73).
        if (p.borderShapeOf(o.box, st)) |bs| {
            const set = try p.shapeSet(p.fx.?, o.box, st, bs, o.area, fx_mod.pixels(o.area.x) * seam.unit, fx_mod.pixels(o.area.y) * seam.unit) orelse return;
            try p.shapedBand(o, set, offset + 2, offset + 1, halo);
            try p.shapedBand(o, set, offset + 1, offset - 1, colour);
            return;
        }
        const r = p.roundOf(o.box, st, o.area, all_sides, true) orelse {
            // No effects: the two bands square.
            const at = seam.fromPx(offset);
            for ([2]struct { from: i32, to: i32, colour: u32 }{
                .{ .from = at + seam.unit, .to = at + 2 * seam.unit, .colour = halo },
                .{ .from = at - seam.unit, .to = at + seam.unit, .colour = colour },
            }) |band| {
                const a = o.area;
                const ox = a.x - band.to;
                const oy = a.y - band.to;
                const ow = a.width + 2 * band.to;
                const oh = a.height + 2 * band.to;
                const t = band.to - band.from;
                if (ow <= 0 or oh <= 0) continue;
                try p.rect(o.box, ox, oy, ow, t, band.colour);
                try p.rect(o.box, ox, oy + oh - t, ow, t, band.colour);
                try p.rect(o.box, ox, oy + t, t, oh - 2 * t, band.colour);
                try p.rect(o.box, ox + ow - t, oy + t, t, oh - 2 * t, band.colour);
            }
            return;
        };
        var path = r.outer;
        if (path.isSquare()) {
            path = path.spread(offset);
            const radius: f32 = switch (o.box.field) {
                .radio => if (st.ui.appearance != .none) @min(path.width, path.height) / 2 else 3,
                .checkbox, .color => if (st.ui.appearance != .none) 2 else 3,
                .text, .button, .textarea => if (nativeLook(o.box, st)) 2 else 3,
                else => 3,
            };
            path.radii = @splat(.{ radius, radius });
            path = path.fitted();
        } else path = grown(path, offset);
        try p.ring(o.box, r, grown(path, 2), path, halo, .solid, false);
        try p.ring(o.box, r, grown(path, 1), grown(path, -1), colour, .solid, false);
    }

    /// What is between two rounded shapes, `r`'s box's corner their
    /// (0, 0), in one colour, whole or in dashes or dots - or as Blink
    /// draws a border (`border`, since 1.55): an item as large as the
    /// outer one.
    fn ring(p: *Painter, box: *const Box, r: Rounded, outer: fx_mod.Round, inner: fx_mod.Round, colour: u32, stroke: fx_mod.Stroke, border: bool) Error!void {
        const store = p.fx orelse return;
        if (outer.width <= 0 or outer.height <= 0) return;
        const dx = @floor(outer.x);
        const dy = @floor(outer.y);
        const index = try store.add(p.memory, .{ .round = .{
            .outer = outer.moved(-dx, -dy).fitted(),
            .inner = if (inner.width > 0 and inner.height > 0) inner.moved(-dx, -dy).fitted() else null,
            .colours = @splat(colour),
            .strokes = @splat(stroke),
            .border = border,
        } });
        try p.add(.{
            .kind = .effect,
            .box = box,
            // Saturating, as the layout's sizes are.
            .x = (r.left +| @as(i32, @intFromFloat(dx))) *| seam.unit,
            .y = (r.top +| @as(i32, @intFromFloat(dy))) *| seam.unit,
            .width = @as(i32, @intFromFloat(@ceil(outer.width + outer.x - dx))) *| seam.unit,
            .height = @as(i32, @intFromFloat(@ceil(outer.height + outer.y - dy))) *| seam.unit,
            .effect = index,
            .ink = true,
        });
    }

    /// A text's shadows (`text-shadow`, CSS Text Decoration 3's §4),
    /// the last listed lowest, under it: `text` - unless it is room
    /// alone (`glyphs` false) - and its lines moved and in each shadow's
    /// colour, blurred where it says.
    /// A run of text: its glyphs filled, and stroked where its style
    /// says (`-webkit-text-stroke`), the stroke under the fill where
    /// `paint-order` puts it first. As coverage, the glyphs alone.
    fn addText(p: *Painter, st: *const css.Style, text: Item) Error!void {
        const stroke = (if (p.coverage == null) strokeOf(st, text) else null) orelse return p.add(text);
        const first = strokeFirst(st);
        if (first) try p.add(stroke);
        try p.add(text);
        if (!first) try p.add(stroke);
    }

    fn textShadows(p: *Painter, b: *const Box, st: *const css.Style, text: Item, glyphs: bool, face: *const box_mod.Face, x: i32, baseline: i32, w: i32, first: bool) Error!void {
        const e = st.effects;
        const list = (e.text_shadows orelse return)[0..e.text_shadow_count];
        var i = list.len;
        while (i > 0) {
            i -= 1;
            const sh = list[i];
            const colour = colourOf(st, sh.colour);
            if (colour >> 24 == 0) continue;
            const dx = seam.fromPx(sh.x);
            const dy = seam.fromPx(sh.y);
            var grouped = false;
            if (sh.blur > 0) {
                if (p.fx) |store| {
                    const start: u32 = @intCast(store.filters.len);
                    try store.filters.append(p.memory, .{ .kind = .blur, .deviation = sh.blur / 2 });
                    const index = try store.add(p.memory, .{ .group = .{ .filters = .{ start, 1 } } });
                    try p.add(.{ .kind = .group, .box = b, .x = fx_mod.pixels(text.x +| dx) * seam.unit, .y = fx_mod.pixels(text.y +| dy) * seam.unit, .effect = index });
                    grouped = true;
                }
            }
            if (glyphs) {
                var shadow = text;
                shadow.x +|= dx;
                shadow.y +|= dy;
                // Down a column its baseline is a line across.
                shadow.baseline +|= if (text.column != 0) dx else dy;
                shadow.colour = colour;
                shadow.lines = null;
                shadow.ink = true;
                try p.add(shadow);
                // A stroked text's shadow is of its stroke too.
                if (strokeOf(st, shadow)) |s| {
                    var stroke = s;
                    stroke.colour = colour;
                    try p.add(stroke);
                }
            }
            p.tint = .{ .dx = dx, .dy = dy, .colour = colour };
            defer p.tint = null;
            try p.decorations(b, face, x, baseline, w, first);
            p.tint = null;
            if (grouped) try p.add(.{ .kind = .ungroup, .box = b, .x = 0, .y = 0 });
        }
    }

    /// A box's background and borders in `st`, its style, its border box
    /// at (`x`, `y`) - a part of it, for an inline box, with the sides
    /// `sides` -, its pictures placed in `whole`, the border box its parts
    /// make put end to end, where it is given.
    fn decorate(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: ?Area) Error!void {
        if (box.flags.anonymous or box.flags.hidden or p.coverage != null) return;
        // A block broken across columns that clones its decorations: in
        // the piece of the columns painted, the part of it there, with
        // every side, as Chrome 158 paints each of its fragments (since
        // 1.56).
        if (box.kind == .block and whole == null) {
            if (p.span) |sp| {
                if (st.columns.decoration_clone and (y < sp.from or y +| h > sp.to)) {
                    const t = @max(y, sp.from);
                    const b = @min(y +| h, sp.to);
                    if (b > t) try p.decorateBox(box, st, x, t, w, b - t, sides, null);
                    return;
                }
                // What of a box broken before its block-end border and
                // padding is none of it, or where a box around it clones
                // its decorations (`box.Gap`), left out: the parts of it
                // between, each within its own clip - its gaps in the
                // order they are down the flow.
                var at = sp.from;
                var gapped = false;
                for (sp.m.gaps) |g| {
                    if (g.box != box) continue;
                    const g0 = sp.dy +| g.top;
                    const g1 = sp.dy +| g.bottom;
                    if (g1 <= sp.from or g0 >= sp.to) continue;
                    gapped = true;
                    if (g0 > at) try p.decorateWithin(box, st, x, y, w, h, sides, whole, at, g0);
                    at = @max(at, g1);
                }
                if (gapped) {
                    if (sp.to > at) try p.decorateWithin(box, st, x, y, w, h, sides, whole, at, sp.to);
                    return;
                }
            }
        }
        try p.decorateBox(box, st, x, y, w, h, sides, whole);
        // A select's arrow, over its ground, at its end.
        if (box.field == .menu and st.ui.appearance != .none) try p.selectArrow(box, st, x, y);
    }

    /// A box's background and borders (`decorateBox`) drawn from `from`
    /// to `to` down the page alone.
    fn decorateWithin(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: ?Area, from: i32, to: i32) Error!void {
        const far = std.math.maxInt(i32) / 4;
        const link = Link{ .box = box, .kind = .clip, .area = .{ .x = -far, .y = from, .width = 2 * far, .height = to -| from } };
        try p.openLink(link);
        try p.decorateBox(box, st, x, y, w, h, sides, whole);
        try p.closeLink(link);
    }

    /// A field's frame as the system draws it (`nativeLook`): its ground
    /// within a line of its border's colour, the corners rounded, as
    /// Chrome draws them:
    /// - a line of text, a search field, a textarea, a select's button
    ///   as its theme's `NativeThemeBase::PaintTextField` (since 1.45):
    ///   a rectangle 2 pixels round half a pixel in, stroked a pixel
    ///   wide without smoothing - each corner's pixel left out, the
    ///   ground square within it;
    /// - a button and a colour's as its `PaintButton` (since 1.47): the
    ///   same rectangle filled and stroked smoothed, the line - a pixel
    ///   wide - as Skia's hairline: at whole pixels a line along each
    ///   edge, the ground within and each corner as Chrome covers it
    ///   (`button_corner`); a ground alone, square, for one less than 5
    ///   pixels across or down, as `PaintButton` has it, and for one of
    ///   5 the rectangle's line 2.5 round at the box's edge and 1.5 a
    ///   pixel in;
    /// - a list as its sheet's border 2 pixels round: the same, its
    ///   corners as Chrome's (`list_corner`), 2 round and 1 within one
    ///   less than 6 pixels.
    fn fieldFrame(p: *Painter, box: *const Box, st: *const css.Style, own: Area) Error!void {
        var ground = colourOf(st, st.background.color);
        var frame = colourOf(st, st.edges.border_color[top]);
        // Disabled: in Chrome's own colours, not the sheet's (since
        // 1.57) - a field's ground its lighter layer under its white, a
        // button's under its fill, their lines faded; in the dark scheme
        // grey -; a list in the sheet's, its faded line over its ground.
        if (box.node) |node| if (fields.isDisabled(node)) {
            if (box.field == .list) {
                frame = laidOver(frame, ground);
            } else {
                const dark = ground == 0xFF3B3B3B or ground == 0x4D3B3B3B or ground == 0x4D130101;
                const field = box.field == .text or box.field == .textarea or box.field == .menu;
                ground = if (dark) (if (field) 0xFF3B3B3B else 0xFF363636) else (if (field) 0xADF5F5F5 else 0x70D8D8D8);
                frame = if (dark) (if (field) 0xFF626262 else 0xFF363636) else (if (field) 0x5E7F7F7F else 0x75999999);
            }
        };
        if (box.field == .text or box.field == .textarea or box.field == .menu) {
            const u = seam.unit;
            const x0 = snapped(own.x);
            const y0 = snapped(own.y);
            const w = snapped(own.x + own.width) - x0;
            const h = snapped(own.y + own.height) - y0;
            if (w < 2 * u or h < 2 * u) return;
            if (box.zoom != 1) return p.zoomedFrame(box, x0, y0, w, h, ground, frame);
            try p.rect(box, x0 + u, y0 + u, w - 2 * u, h - 2 * u, ground);
            try p.rect(box, x0 + u, y0, w - 2 * u, u, frame);
            try p.rect(box, x0 + u, y0 + h - u, w - 2 * u, u, frame);
            try p.rect(box, x0, y0 + u, u, h - 2 * u, frame);
            try p.rect(box, x0 + w - u, y0 + u, u, h - 2 * u, frame);
            return;
        }
        const u = seam.unit;
        const x0 = snapped(own.x);
        const y0 = snapped(own.y);
        const w = snapped(own.x + own.width) - x0;
        const h = snapped(own.y + own.height) - y0;
        const list = box.field == .list;
        if (!list and (w < 5 * u or h < 5 * u)) return p.rect(box, x0, y0, w, h, ground);
        if (box.zoom != 1) return p.zoomedButton(box, st, own, ground, frame, list);
        if (w >= 6 * u and h >= 6 * u) return p.cornered(box, x0, y0, w, h, ground, frame, if (list) &list_corner else &button_corner);
        var r = p.roundOf(box, st, own, all_sides, true) orelse return;
        const grounds = [4]u32{ ground, ground, ground, ground };
        const frames = [4]u32{ frame, frame, frame, frame };
        if (list) {
            r.outer.radii = @splat(.{ 2, 2 });
            r.outer = r.outer.fitted();
            try p.roundFill(box, r, r.outer, null, grounds, @splat(.solid));
            const inner = insetRound(r.outer, 1, 1);
            if (inner.width > 0 and inner.height > 0) try p.roundFill(box, r, r.outer, inner, frames, @splat(.solid));
            return;
        }
        r.outer.radii = @splat(.{ 2.5, 2.5 });
        r.outer = r.outer.fitted();
        try p.roundFill(box, r, insetRound(r.outer, 0.5, 2), null, grounds, @splat(.solid));
        try p.roundFill(box, r, r.outer, insetRound(r.outer, 1, 1.5), frames, @splat(.solid));
    }

    /// A button's, a colour's or a list's frame at a zoom (since 1.67):
    /// a button's and a colour's as Chrome 159 zooms `PaintButton` - its
    /// line the zoom wide and its rectangle half the line in, twice the
    /// zoom round, each to a whole pixel down and at least one, filled
    /// and stroked smoothed; a list's as CSS zooms its sheet's border,
    /// as wide as its border and twice the zoom round.
    fn zoomedButton(p: *Painter, box: *const Box, st: *const css.Style, own: Area, ground: u32, frame: u32, list: bool) Error!void {
        const z: f32 = box.zoom;
        var r = p.roundOf(box, st, own, all_sides, true) orelse return;
        const grounds = [4]u32{ ground, ground, ground, ground };
        const frames = [4]u32{ frame, frame, frame, frame };
        if (list) {
            const width: f32 = @as(f32, @floatFromInt(box.border[top])) / seam.unit;
            const radius = 2 * z;
            r.outer.radii = @splat(.{ radius, radius });
            r.outer = r.outer.fitted();
            try p.roundFill(box, r, r.outer, null, grounds, @splat(.solid));
            const inner = insetRound(r.outer, width, @max(radius - width, 0));
            if (inner.width > 0 and inner.height > 0) try p.roundFill(box, r, r.outer, inner, frames, @splat(.solid));
            return;
        }
        const stroke = @max(@floor(z), 1);
        const radius = @max(@floor(2 * z), 1);
        r.outer.radii = @splat(.{ radius + stroke / 2, radius + stroke / 2 });
        r.outer = r.outer.fitted();
        try p.roundFill(box, r, insetRound(r.outer, stroke / 2, radius), null, grounds, @splat(.solid));
        const inner = insetRound(r.outer, stroke, @max(radius - stroke / 2, 0));
        if (inner.width > 0 and inner.height > 0) try p.roundFill(box, r, r.outer, inner, frames, @splat(.solid));
    }

    /// A line of text's, a textarea's or a select's frame at a zoom
    /// (since 1.62), as Chrome zooms `PaintTextField`'s: its rectangle
    /// half the line in, 2 × zoom round, stroked `zoom` wide without
    /// smoothing - a pixel of the line where its centre is -, the ground
    /// square within the line's whole pixels. `w` by `h` whole pixels at
    /// (`x0`, `y0`).
    fn zoomedFrame(p: *Painter, box: *const Box, x0: i32, y0: i32, w: i32, h: i32, ground: u32, frame: u32) Error!void {
        const u = seam.unit;
        const z: f64 = box.zoom;
        const wp = @divTrunc(w, u);
        const hp = @divTrunc(h, u);
        // The line's whole pixels along a straight side.
        const thick: i32 = @max(1, @as(i32, @intFromFloat(@ceil(z - 0.5))));
        if (wp <= 2 * thick or hp <= 2 * thick) return p.rect(box, x0, y0, w, h, frame);
        try p.rect(box, x0 + thick * u, y0 + thick * u, w - 2 * thick * u, h - 2 * thick * u, ground);
        // The corners' centres from the edges, the line's outer and
        // inner edges round them.
        const centre = 2.5 * z;
        const outer = 2.5 * z;
        const inner = 1.5 * z;
        // The rows by a corner, at the top and at the bottom.
        const rows: i32 = @min(@divTrunc(hp, 2), @as(i32, @intFromFloat(@ceil(centre - 0.5))));
        var j: i32 = 0;
        while (j < hp) : (j += 1) {
            if (j == rows and hp - rows > rows) {
                // Between the corners: the straight sides.
                try p.rect(box, x0, y0 + rows * u, thick * u, (hp - 2 * rows) * u, frame);
                try p.rect(box, x0 + w - thick * u, y0 + rows * u, thick * u, (hp - 2 * rows) * u, frame);
                j = hp - rows - 1;
                continue;
            }
            const cy = @as(f64, @floatFromInt(@min(j, hp - 1 - j))) + 0.5;
            const dy = centre - cy;
            if (dy >= outer) continue;
            const xo: f64 = if (dy > 0) centre - @sqrt(outer * outer - dy * dy) else 0;
            const start: i32 = @intFromFloat(@ceil(xo - 0.5));
            // A row the inner edge does not reach: the line all along.
            var end: i32 = wp - start;
            if (dy <= 0) {
                end = thick;
            } else if (dy < inner) {
                end = @intFromFloat(@ceil(centre - @sqrt(inner * inner - dy * dy) - 0.5));
            }
            const y = y0 + j * u;
            if (end >= wp - start) {
                try p.rect(box, x0 + start * u, y, (wp - 2 * start) * u, u, frame);
            } else if (end > start) {
                try p.rect(box, x0 + start * u, y, (end - start) * u, u, frame);
                try p.rect(box, x0 + w - end * u, y, (end - start) * u, u, frame);
            }
        }
    }

    /// A field's frame of whole pixels `w` by `h` at (`x0`, `y0`), at
    /// least 6 each: a line of `frame` along each edge between its
    /// corners, `ground` within, each corner's three by three pixels as
    /// `corner` covers them - the ground's share under the line's.
    fn cornered(p: *Painter, box: *const Box, x0: i32, y0: i32, w: i32, h: i32, ground: u32, frame: u32, corner: *const Corner) Error!void {
        const u = seam.unit;
        try p.rect(box, x0 + u, y0 + u, w - 2 * u, h - 2 * u, ground);
        try p.rect(box, x0 + 3 * u, y0, w - 6 * u, u, frame);
        try p.rect(box, x0 + 3 * u, y0 + h - u, w - 6 * u, u, frame);
        try p.rect(box, x0, y0 + 3 * u, u, h - 6 * u, frame);
        try p.rect(box, x0 + w - u, y0 + 3 * u, u, h - 6 * u, frame);
        for ([_][2]bool{ .{ false, false }, .{ true, false }, .{ false, true }, .{ true, true } }) |at| {
            for (corner, 0..) |row, down| {
                for (row, 0..) |cover, across| {
                    const i: i32 = @intCast(across);
                    const j: i32 = @intCast(down);
                    const x = if (at[0]) x0 + w - u - i * u else x0 + i * u;
                    const y = if (at[1]) y0 + h - u - j * u else y0 + j * u;
                    // Within, the ground is there already.
                    if ((i == 0 or j == 0) and cover[1] > 0) try p.rect(box, x, y, u, u, shareOf(ground, cover[1]));
                    if (cover[0] > 0) try p.rect(box, x, y, u, u, shareOf(frame, cover[0]));
                }
            }
        }
    }

    /// A select's arrow, in the room its inner block keeps at its end
    /// (`fields.arrowRoom`), in its text's colour: at the end of its
    /// column in a vertical writing mode (since 1.32).
    fn selectArrow(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32) Error!void {
        const room = fields.menuRoom(box.zoom).end;
        const inner_top = y + box.border[top] + box.padding[top];
        const inner_h = box.height - box.border[top] - box.padding[top] - box.border[bottom] - box.padding[bottom];
        const arrow = fx_mod.Widget{ .kind = .arrow, .x = 0, .y = 0, .width = 0, .height = 0, .accent = st.text.color.argb, .zoom = box.zoom };
        const f = box_mod.Frame.of(st.text.writing_mode);
        if (f.vertical()) {
            const inner_left = x + box.border[left] + box.padding[left];
            const inner_w = box.width - box.border[left] - box.padding[left] - box.border[right] - box.padding[right];
            var down = arrow;
            down.column = columnOf(f);
            const at_top = (f == .lr_up) != (st.text.direction == .rtl);
            return p.addWidget(box, inner_left, if (at_top) inner_top else inner_top + inner_h - room, inner_w, room, down);
        }
        const ax = if (st.text.direction == .rtl)
            x + box.border[left] + box.padding[left]
        else
            x + box.width - box.border[right] - box.padding[right] - room;
        try p.addWidget(box, ax, inner_top, room, inner_h, arrow);
    }

    /// A field drawn whole in its content box (`fx.Widget`): a checkbox,
    /// a radio button, a range, a meter, a progress bar, a colour's
    /// swatch; under `appearance: none` nothing but a progress bar's and
    /// a range's parts as Blink draws them unstyled (since 1.35).
    fn fieldWidget(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.flags.hidden) return;
        const st = box.style;
        const plain = st.ui.appearance == .none;
        if (plain and box.field != .progress and box.field != .range) return;
        const node = box.node orelse return;
        const cx = x +| box.border[left] +| box.padding[left];
        const cy = y +| box.border[top] +| box.padding[top];
        const accent = if (st.ui.accent_color_auto) p.accent else colourOf(st, st.ui.accent_color);
        var w = fx_mod.Widget{ .kind = .checkbox, .x = 0, .y = 0, .width = 0, .height = 0, .accent = accent, .on_accent = onAccent(accent), .plain = plain };
        switch (box.field) {
            .checkbox, .radio, .range => {
                w.kind = switch (box.field) {
                    .checkbox => .checkbox,
                    .radio => .radio,
                    else => .range,
                };
                if (box.field == .range) {
                    w.value = fields.rangePosition(p.forms, node);
                } else w.checked = fields.isChecked(p.forms, node);
                const disabled = fields.isDisabled(node);
                const n = nativeColours(box, p.dark, if (st.ui.accent_color_auto) null else accent, disabled);
                w.lighten = n.lighten;
                w.ground = n.ground;
                w.frame = if (box.field == .range) n.slider_border else n.border;
                w.accent = if (box.field == .range) n.slider else n.accent;
                w.on_accent = n.ground;
                w.track = n.fill;
                // The system's accent in the light scheme where it is
                // `auto`.
                if (st.ui.accent_color_auto and !disabled and n.accent == 0xFF0075FF) {
                    w.accent = p.accent;
                    w.on_accent = onAccent(p.accent);
                }
            },
            .meter => {
                w.kind = .meter;
                const g = fields.meterGauge(node);
                w.value = g.at;
                // Blink's green, yellow and red.
                w.accent = switch (g.region) {
                    .optimum => 0xFF107C10,
                    .suboptimal => 0xFFFFB900,
                    .even_less_good => 0xFFD13438,
                };
            },
            .progress => {
                w.kind = .progress;
                w.value = fields.progressPosition(node);
            },
            .color => {
                w.kind = .colour;
                w.accent = fields.colourValue(p.forms, node);
                w.frame = 0xFF777777;
                w.zoom = box.zoom;
            },
            else => return,
        }
        // A colour's swatch disabled: framed faded.
        if (w.kind == .colour and fields.isDisabled(node)) w.frame = (w.frame & 0x00FFFFFF) | 0x4D000000;
        w.rtl = st.text.direction == .rtl;
        // Down a column in a vertical writing mode (since 1.32), from its
        // inline-start side: its bottom read up, or right to left.
        const f = box_mod.Frame.of(st.text.writing_mode);
        if (f.vertical()) {
            w.column = columnOf(f);
            w.rtl = (f == .lr_up) != w.rtl;
        }
        // A range's tick marks under it (since 1.57).
        if (w.kind == .range and !plain) try p.rangeTicks(box, node, st, x, y, w.column != .across, w.rtl);
        if (w.kind == .range) return p.addRange(box, x, y, cx, cy, w);
        try p.addWidget(box, cx, cy, box.contentWidth(), box.contentHeight(), w);
    }

    /// A range's drawing put in the list (since 1.57): its track over its
    /// border box at (`x`, `y`), as Chrome draws it, its thumb in its
    /// content box at (`cx`, `cy`) (`fx.Widget.inner`) - over the whole
    /// pixels round both, and round the thumb's 16 pixel square where
    /// that reaches past them, as it does across a range less high.
    fn addRange(p: *Painter, box: *const Box, x: i32, y: i32, cx: i32, cy: i32, w: fx_mod.Widget) Error!void {
        const store = p.fx orelse return;
        const bl = fx_mod.pixels(x);
        const bt = fx_mod.pixels(y);
        const br = bl + fx_mod.pixels(box.width);
        const bb = bt + fx_mod.pixels(box.height);
        if (br <= bl or bb <= bt) return;
        const il = fx_mod.pixels(cx);
        const it = fx_mod.pixels(cy);
        const ir = il + @max(0, fx_mod.pixels(box.contentWidth()));
        const ib = it + @max(0, fx_mod.pixels(box.contentHeight()));
        const thumb: i32 = 16;
        var l = @min(bl, il);
        var t = @min(bt, it);
        var r = @max(br, ir);
        var b = @max(bb, ib);
        if (w.column != .across) {
            l = @min(l, @divFloor(il + ir - thumb, 2));
            r = @max(r, @divFloor(il + ir + thumb + 1, 2));
            b = @max(b, it + thumb);
        } else {
            t = @min(t, @divFloor(it + ib - thumb, 2));
            b = @max(b, @divFloor(it + ib + thumb + 1, 2));
            r = @max(r, il + thumb);
        }
        var placed = w;
        placed.x = @floatFromInt(bl - l);
        placed.y = @floatFromInt(bt - t);
        placed.width = @floatFromInt(br - bl);
        placed.height = @floatFromInt(bb - bt);
        placed.inner = .{ .x = @floatFromInt(il - l), .y = @floatFromInt(it - t), .width = @floatFromInt(ir - il), .height = @floatFromInt(ib - it) };
        const index = try store.add(p.memory, .{ .widget = placed });
        try p.add(.{
            .kind = .effect,
            .box = box,
            .x = l * seam.unit,
            .y = t * seam.unit,
            .width = (r - l) * seam.unit,
            .height = (b - t) * seam.unit,
            .effect = index,
        });
    }

    /// A range's tick marks, where it has a `<datalist>` (`fields.Ticks`),
    /// as Blink's `PaintSliderTicks` places them (since 1.57): 1 by 4
    /// pixels in its colour; across it 7 past the middle of its border
    /// box on whole pixels - before it in `sideways-rl`, its lines' under
    /// side to the left -; along it where the middle of its 16 pixel
    /// thumb is at that value on its track (its content box, its start
    /// ceiled and its length floored to whole pixels), rounded - from
    /// its end where it runs from there (`flip`).
    fn rangeTicks(p: *Painter, box: *const Box, node: *const tree.Node, st: *const css.Style, x: i32, y: i32, down: bool, flip: bool) Error!void {
        var ticks = fields.rangeTicks(node) orelse return;
        const px: f64 = @floatFromInt(seam.unit);
        const thumb: f64 = 16;
        const near: i32 = if (down) x else y;
        const from = @round(@as(f64, @floatFromInt(near)) / px);
        const length = @round(@as(f64, @floatFromInt(near +| (if (down) box.width else box.height))) / px) - from;
        const offset: f64 = @floatFromInt(fields.tick_offset);
        const long: f64 = @floatFromInt(fields.tick_length);
        const middle = from + length / 2;
        const across = @floor(if (down and st.text.writing_mode == .sideways_rl) middle - offset - long else middle + offset);
        const start: i32 = if (down) y +| box.border[top] +| box.padding[top] else x +| box.border[left] +| box.padding[left];
        const track = @floor(@as(f64, @floatFromInt(if (down) box.contentHeight() else box.contentWidth())) / px);
        const margin = @trunc(@ceil(@as(f64, @floatFromInt(start)) / px) + (thumb - 1) / 2);
        const c: i32 = @intFromFloat(std.math.clamp(across, -1e6, 1e6));
        while (ticks.next()) |at| {
            const place = @round(margin + (track - thumb) * (if (flip) 1 - at else at));
            const a: i32 = @intFromFloat(std.math.clamp(place, -1e6, 1e6));
            if (down) {
                try p.rect(box, c * seam.unit, a * seam.unit, fields.tick_length * seam.unit, seam.unit, st.text.color.argb);
            } else try p.rect(box, a * seam.unit, c * seam.unit, seam.unit, fields.tick_length * seam.unit, st.text.color.argb);
        }
    }

    /// A field's drawing put in the list: over the whole pixels around
    /// (`x`, `y`, `width`, `height`), in 64ths, `w` placed in them.
    fn addWidget(p: *Painter, box: *const Box, x: i32, y: i32, width: i32, height: i32, w: fx_mod.Widget) Error!void {
        const store = p.fx orelse return;
        if (width <= 0 or height <= 0) return;
        // As large wherever it is on the pixels.
        const l = fx_mod.pixels(x);
        const t = fx_mod.pixels(y);
        const r = l + fx_mod.pixels(width);
        const b = t + fx_mod.pixels(height);
        if (r <= l or b <= t) return;
        var placed = w;
        placed.x = 0;
        placed.y = 0;
        placed.width = @floatFromInt(r - l);
        placed.height = @floatFromInt(b - t);
        const index = try store.add(p.memory, .{ .widget = placed });
        try p.add(.{
            .kind = .effect,
            .box = box,
            .x = l * seam.unit,
            .y = t * seam.unit,
            .width = (r - l) * seam.unit,
            .height = (b - t) * seam.unit,
            .effect = index,
        });
    }

    /// A box's outline, where its style gives it one, kept to be drawn
    /// over the content of the stacking context it is in, within the
    /// clips and scrolls open as it is painted (`drawOutlines`).
    fn outlineOf(p: *Painter, box: *const Box, st: *const css.Style, area: Area) Error!void {
        const e = st.effects;
        if (e.outline_style != .auto and (e.outline_style == .none or e.outline_width <= 0)) return;
        // The links open kept as its chain, each once: those kept for
        // an outline before it shared.
        var up: u32 = no_link;
        for (p.open_links.items(), p.open_ids.items()) |link, *id| {
            if (id.* == no_link) {
                id.* = @intCast(p.outline_links.len);
                try p.outline_links.append(p.memory, .{ .link = link, .up = up });
            }
            up = id.*;
        }
        try p.outlines.append(p.memory, .{ .box = box, .style = st, .area = area, .chain = up, .depth = @intCast(p.open_links.len) });
    }

    fn decorateBox(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: ?Area) Error!void {
        const border_box = Area{ .x = x, .y = y, .width = w, .height = h };
        // A table's outline round its wrapper, its captions too, as
        // Chrome 158 draws it (since 1.56).
        if (box.part == .none or box.part == .caption or box.part == .wrapper) try p.outlineOf(box, st, border_box);
        // A table's wrapper draws nothing else of the table's style; its
        // parts are drawn by the table (`table`).
        if (box.part != .none and box.part != .caption) return;
        // A fieldset's under its rendered legend (`legendCut`).
        const cut = legendCut(p.layout, box, border_box);
        const own = cut.area;
        // Its shadows: those outside under all, those inset over its
        // background (CSS Backgrounds 3 §7.1).
        // A border shape (since 1.73): all of it along the shape, but on
        // a box broken across lines or columns.
        if (p.borderShapeOf(box, st)) |bs| {
            if (sides[top] and sides[right] and sides[bottom] and sides[left] and cut.hole == null) return p.shapedBox(box, st, bs, own, whole orelse own);
        }
        const shadows = p.fx != null and st.effects.box_shadow_count > 0;
        if (shadows) try p.boxShadows(box, st, own, sides, false);
        // A checkbox, a radio button and a range drawn as the system
        // draws them: in place of their background and their border, as
        // Blink's theme painter draws them whatever the page gives them
        // - their shadows drawn (since 1.57).
        if (themed(box, st)) {
            if (shadows) try p.boxShadows(box, st, own, sides, true);
            return;
        }
        // A field the page leaves as the system sheet has it is drawn as
        // the system draws it.
        if (box.field != .none and p.fx != null and nativeLook(box, st)) return p.fieldFrame(box, st, own);
        if (p.canvas_from != box) try p.background(box, st, own, sides, whole orelse own, null);
        if (shadows) try p.boxShadows(box, st, own, sides, true);
        const hole = cut.hole orelse return p.borderLines(box, st, own, sides, whole);
        // Around the legend: the border drawn in each part of its box
        // the legend's leaves.
        const hole_end = [2]i32{ hole.x +| hole.width, hole.y +| hole.height };
        const parts = [4]Area{
            .{ .x = own.x, .y = own.y, .width = own.width, .height = hole.y -| own.y },
            .{ .x = own.x, .y = hole_end[1], .width = own.width, .height = (own.y +| own.height) -| hole_end[1] },
            .{ .x = own.x, .y = hole.y, .width = hole.x -| own.x, .height = hole.height },
            .{ .x = hole_end[0], .y = hole.y, .width = (own.x +| own.width) -| hole_end[0], .height = hole.height },
        };
        for (parts) |part| {
            if (part.width <= 0 or part.height <= 0) continue;
            try p.pushClip(box, part);
            try p.borderLines(box, st, own, sides, whole);
            try p.popClip(box);
        }
    }

    /// A box's border lines in its border box `own`: its border image,
    /// else its borders - square where they are solid in one colour,
    /// else as Blink's border painter draws them (`fx.drawBorder`, since
    /// 1.55), or in square bands of their shades where there are no
    /// effects.
    fn borderLines(p: *Painter, box: *const Box, st: *const css.Style, own: Area, sides: [4]bool, whole: ?Area) Error!void {
        const x = own.x;
        const y = own.y;
        const w = own.width;
        const h = own.height;
        if (!p.border_mask and try p.borderImage(box, st, own, sides, whole orelse own)) return;
        // No border on any side: none to draw, square or round.
        const b = box.border;
        if (b[top] == 0 and b[right] == 0 and b[bottom] == 0 and b[left] == 0) return;
        const e = st.edges;
        var pens: [4]u32 = undefined;
        var plain = true;
        var first: ?u32 = null;
        for (0..4) |side| {
            pens[side] = if (p.border_mask) 0xFF000000 else borderPen(box, st, side);
            if (!sides[side] or b[side] == 0) continue;
            if (lineStroke(e.border_style[side]) != .solid) plain = false;
            if (first) |f| {
                if (f != pens[side]) plain = false;
            } else first = pens[side];
        }
        if (p.roundOf(box, st, own, sides, !plain)) |r| return p.roundBorders(box, st, r);
        // Each side's bands, the top's and the bottom's across, the
        // left's and the right's between them - the whole of it where a
        // fragment of a column has no top or bottom (since 1.29).
        const over = if (sides[top]) b[top] else 0;
        const under = if (sides[bottom]) b[bottom] else 0;
        for ([_]usize{ top, bottom, left, right }) |side| {
            if (!sides[side] or b[side] == 0) continue;
            const bands = fx_mod.bandsOf(lineStroke(e.border_style[side]), pens[side], side, wholePx(b[side]), false);
            for (bands.items(), 0..) |band, k| {
                const from = band.from * seam.unit;
                // The last reaching the side's edge, whatever its width
                // in 64ths.
                const t = if (k + 1 == bands.count) b[side] -| from else (band.to - band.from) * seam.unit;
                switch (side) {
                    top => try p.rect(box, x, y +| from, w, t, band.pen),
                    bottom => try p.rect(box, x, y +| h -| from -| t, w, t, band.pen),
                    left => try p.rect(box, x +| from, y +| over, t, h -| over -| under, band.pen),
                    else => try p.rect(box, x +| w -| from -| t, y +| over, t, h -| over -| under, band.pen),
                }
            }
        }
    }

    /// A box's rounded border box as its background is clipped to it:
    /// where its border hides the background's edge all round - each
    /// side there, opaque, neither dotted nor dashed -, in from its edge by
    /// half the borders' widths, a sixth where one is double, as Blink
    /// shrinks it so that the two edges' antialiasing does not show
    /// through (`kBackgroundBleedShrinkBackground`; since 1.73). Only a
    /// box with rounded corners, as Blink's, and none with a border
    /// image, which Blink's `BorderObscuresBackgroundEdge` takes as
    /// hiding nothing.
    fn bleedShrunk(box: *const Box, st: *const css.Style, rounded: ?Rounded, sides: [4]bool) ?Rounded {
        var r = rounded orelse return null;
        if (r.outer.isSquare()) return r;
        if (st.effects.border_image.source.kind != .none) return r;
        const e = st.edges;
        var fraction: f32 = 0.5;
        for (0..4) |side| {
            // A side a fragment leaves out has no edge, as Blink's.
            if (r.border[side] <= 0 or !sides[side]) return r;
            switch (e.border_style[side]) {
                .none, .hidden, .dotted, .dashed => return r,
                .double => fraction = 1.0 / 6.0,
                else => {},
            }
            if (borderPen(box, st, side) >> 24 != 0xFF) return r;
        }
        var inset: [4]f32 = undefined;
        for (&inset, r.border) |*v, b| v.* = b * fraction;
        r.outer = r.outer.inner(inset);
        for (&r.border, inset) |*b, v| b.* -= v;
        return r;
    }

    // --- border shapes (CSS Borders 4's `border-shape`, since 1.73) ---

    /// A box's `border-shape` where css.library keeps it, the painter
    /// draws effects and the box is no inline box's part nor anonymous;
    /// null where it has none.
    fn borderShapeOf(p: *const Painter, box: *const Box, st: *const css.Style) ?*const css.BorderShape {
        if (p.fx == null or !p.layout.border_shape) return null;
        if (box.flags.anonymous or box.kind == .@"inline") return null;
        const bs = &st.effects.border_shape;
        if (bs.count == 0 or bs.count > 2 or bs.shapes[0].kind != .shape) return null;
        if (bs.count == 2 and bs.shapes[1].kind != .shape) return null;
        return bs;
    }

    /// The box shape `i` of a border shape is on, of the border box
    /// `own`: the one written after it, else - as Chrome 159 has it - for
    /// one shape the box halfway between the border box and the padding
    /// box (`half-border-box`), for two the border box and the padding
    /// box.
    fn shapeArea(box: *const Box, bs: *const css.BorderShape, i: usize, own: Area) Area {
        const c = bs.shapes[i];
        var a = own;
        var inset = [4]i32{ 0, 0, 0, 0 };
        if (!c.box_given and bs.count == 1) {
            for (&inset, box.border) |*v, b| v.* = @divTrunc(b, 2);
        } else {
            const g: css.GeometryBox = if (c.box_given) c.box else if (i == 1) .padding_box else .border_box;
            switch (g) {
                .margin_box => for (&inset, box.margin) |*v, m| {
                    v.* = -m;
                },
                .padding_box => inset = box.border,
                .content_box, .fill_box => for (&inset, box.border, box.padding) |*v, b, pd| {
                    v.* = b +| pd;
                },
                else => {},
            }
        }
        a.x +|= inset[left];
        a.y +|= inset[top];
        a.width = @max(0, a.width -| inset[left] -| inset[right]);
        a.height = @max(0, a.height -| inset[top] -| inset[bottom]);
        return a;
    }

    /// A basic shape laid on `a`, from (`gx`, `gy`), in pixels, as a
    /// clip-path's is (`clipPathOf`); null for one not taken.
    fn shapeClip(p: *Painter, store: *fx_mod.Store, box: *const Box, so: css.ShapeOutside, a: Area, gx: i32, gy: i32) Error!?fx_mod.ClipShape {
        const px = struct {
            fn of(v: i32, from: i32) f32 {
                return toPx(v - from);
            }
        }.of;
        if (so.kind == .path or so.kind == .shape) {
            const start: u32 = @intCast(store.texts.len);
            var scale: f32 = box.zoom;
            if (so.kind == .path) {
                try store.texts.appendSlice(p.memory, mem.span(so.path orelse return null));
            } else {
                const room = p.memory.alloc(u8, 8192) orelse return error.OutOfMemory;
                defer p.memory.free(u8, room);
                const data = motion.commandsOutline(p.layout, so, .{ .x = 0, .y = 0, .width = toPx(a.width), .height = toPx(a.height) }, room) orelse return null;
                try store.texts.appendSlice(p.memory, data.text);
                scale = 1;
            }
            const length: u32 = @intCast(store.texts.len - start);
            const x0 = px(a.x, gx);
            const y0 = px(a.y, gy);
            const w = toPx(a.width);
            const h = toPx(a.height);
            // Its reach unknown till it is drawn: its box's thrice over.
            return .{ .kind = .path, .text = .{ start, length }, .scale = scale, .cx = x0, .cy = y0, .evenodd = so.fill_rule == .evenodd, .bounds = .{ x0 - w, y0 - h, 3 * w, 3 * h } };
        }
        const ref = [4]i32{ a.x, a.y, a.x +| a.width, a.y +| a.height };
        const s = shape_mod.shapeIn(p.layout, box, so, .border_box, ref, ref) orelse return null;
        switch (s.kind) {
            .rect => {
                var radii: fx_mod.Corners = undefined;
                for (&radii, s.radii) |*r, given| r.* = .{ toPx(given[0]), toPx(given[1]) };
                const round = (fx_mod.Round{ .x = px(s.rect[0], gx), .y = px(s.rect[1], gy), .width = @max(0, toPx(s.rect[2] - s.rect[0])), .height = @max(0, toPx(s.rect[3] - s.rect[1])), .radii = radii }).fitted();
                return .{ .kind = .round, .round = round, .bounds = .{ round.x, round.y, round.width, round.height } };
            },
            .ellipse => {
                const cx = px(s.cx, gx);
                const cy = px(s.cy, gy);
                const rx = toPx(s.rx);
                const ry = toPx(s.ry);
                return .{ .kind = .ellipse, .cx = cx, .cy = cy, .rx = rx, .ry = ry, .bounds = .{ cx - rx, cy - ry, 2 * rx, 2 * ry } };
            },
            .polygon => {
                const start: u32 = @intCast(store.points.len);
                var lo = [2]f32{ 0, 0 };
                var hi = [2]f32{ 0, 0 };
                for (s.points, 0..) |q, k| {
                    const at = [2]f32{ px(q[0], gx), px(q[1], gy) };
                    try store.points.append(p.memory, at);
                    lo = if (k == 0) at else .{ @min(lo[0], at[0]), @min(lo[1], at[1]) };
                    hi = if (k == 0) at else .{ @max(hi[0], at[0]), @max(hi[1], at[1]) };
                }
                return .{ .kind = .polygon, .points = .{ start, @intCast(s.points.len) }, .evenodd = so.fill_rule == .evenodd, .bounds = .{ lo[0], lo[1], hi[0] - lo[0], hi[1] - lo[1] } };
            },
        }
    }

    /// The border side a border shape takes its stroke from, as Blink's
    /// `RelevantSideForBorderShape`: the first of block-start,
    /// inline-start, block-end and inline-end whose style is not `none`,
    /// else block-start.
    fn shapeSide(st: *const css.Style) usize {
        const t = st.text;
        const rtl = t.direction == .rtl;
        const order: [4]usize = switch (t.writing_mode) {
            .horizontal_tb => .{ top, if (rtl) right else left, bottom, if (rtl) left else right },
            .vertical_rl, .sideways_rl => .{ right, if (rtl) bottom else top, left, if (rtl) top else bottom },
            .vertical_lr => .{ left, if (rtl) bottom else top, right, if (rtl) top else bottom },
            .sideways_lr => .{ left, if (rtl) top else bottom, right, if (rtl) bottom else top },
        };
        for (order) |side| if (st.edges.border_style[side] != .none) return side;
        return order[0];
    }

    /// A border shape's regions (`fx.Region`): its first shape as it is,
    /// and its second where it has one; the stroke the first is drawn
    /// with where it has not, its width and colour those of the side
    /// `shapeSide` names.
    const ShapeSet = struct {
        base: fx_mod.Region,
        second: ?fx_mod.Region,
        stroke: f32,
        pen: u32,
        style: css.BorderStyle,

        /// Blink's `OuterPathWithOffset`: the outer edge grown by `e`.
        fn offset(set: ShapeSet, e: f32) fx_mod.Region {
            var r = set.base;
            r.extent = e + if (set.second == null) set.stroke / 2 else 0;
            return r;
        }

        /// The border's outer edge (Blink's `OuterPath`).
        fn outer(set: ShapeSet) fx_mod.Region {
            return set.offset(0);
        }

        /// Its inner edge (`InnerPath`).
        fn inner(set: ShapeSet) fx_mod.Region {
            if (set.second) |r| return r;
            var r = set.base;
            r.extent = -set.stroke / 2;
            return r;
        }
    };

    fn regionOf(so: css.ShapeOutside, shape: fx_mod.ClipShape, store: *const fx_mod.Store) fx_mod.Region {
        var r = fx_mod.Region{ .shape = shape };
        // Lines alone: miters as long as they come (Blink's
        // `kBorderShapePolygonMiterLimit`); a polygon rounded, round
        // joins.
        const straight = switch (shape.kind) {
            .polygon => true,
            .round => shape.round.isSquare(),
            .ellipse => false,
            .path => fx_mod.linesOnly(store.texts.items()[shape.text[0]..][0..shape.text[1]]),
        };
        if (straight) r.miter = 1e10;
        if (so.kind == .polygon and (so.lengths[0].px != 0 or so.lengths[0].percent != 0)) r.round_join = true;
        return r;
    }

    fn shapeSet(p: *Painter, store: *fx_mod.Store, box: *const Box, st: *const css.Style, bs: *const css.BorderShape, own: Area, gx: i32, gy: i32) Error!?ShapeSet {
        const first = bs.shapes[0].shape;
        const a0 = shapeArea(box, bs, 0, own);
        const s0 = try p.shapeClip(store, box, first, a0, gx, gy) orelse return null;
        var second: ?fx_mod.Region = null;
        if (bs.count == 2) {
            const so = bs.shapes[1].shape;
            const s1 = try p.shapeClip(store, box, so, shapeArea(box, bs, 1, own), gx, gy) orelse return null;
            second = regionOf(so, s1, store);
        }
        const side = shapeSide(st);
        return .{
            .base = regionOf(first, s0, store),
            .second = second,
            .stroke = @round(toPx(box.border[side])),
            .pen = borderPen(box, st, side),
            .style = st.edges.border_style[side],
        };
    }

    /// A region kept: its index in the store.
    fn keepRegion(p: *Painter, store: *fx_mod.Store, r: fx_mod.Region) Error!u32 {
        try store.regions.append(p.memory, r);
        return @intCast(store.regions.len - 1);
    }

    /// What a border shape draws (`fx.Shaped`) as an item of `box`, its
    /// regions from (`gx`, `gy`), as far as `reach` (from there, in
    /// pixels: left, top, right, bottom) and the blur reach.
    fn addShaped(p: *Painter, store: *fx_mod.Store, box: *const Box, sh: fx_mod.Shaped, reach: [4]f32, gx: i32, gy: i32) Error!void {
        var shaped = sh;
        const grow = fx_mod.blurReach(sh.blur) + 1;
        const lo = [2]f32{ @min(reach[0], reach[0] + sh.dx) - grow, @min(reach[1], reach[1] + sh.dy) - grow };
        const hi = [2]f32{ @max(reach[2], reach[2] + sh.dx) + grow, @max(reach[3], reach[3] + sh.dy) + grow };
        const l: i32 = @intFromFloat(@floor(std.math.clamp(lo[0], -1e5, 1e5)));
        const t: i32 = @intFromFloat(@floor(std.math.clamp(lo[1], -1e5, 1e5)));
        const r: i32 = @intFromFloat(@ceil(std.math.clamp(hi[0], -1e5, 1e5)));
        const b: i32 = @intFromFloat(@ceil(std.math.clamp(hi[1], -1e5, 1e5)));
        if (r <= l or b <= t) return;
        shaped.at = .{ @floatFromInt(-l), @floatFromInt(-t) };
        const index = try store.add(p.memory, .{ .shaped = shaped });
        try p.add(.{ .kind = .effect, .box = box, .x = gx +| l *| seam.unit, .y = gy +| t *| seam.unit, .width = (r - l) *| seam.unit, .height = (b - t) *| seam.unit, .effect = index, .ink = true });
    }

    /// A box with a border shape decorated (CSS Borders 4's 3.4, as
    /// Chrome 159 paints it, Blink's `BorderShapePainter`): its shadows
    /// outside along the outer edge, its background within it - within
    /// the inner edge for `padding-box` and `content-box` -, its inset
    /// shadows within the inner edge, and its border: the room between
    /// its two shapes, or its one shape stroked as wide as its border.
    /// Its corners' radii and shapes and its border image are not drawn.
    fn shapedBox(p: *Painter, box: *const Box, st: *const css.Style, bs: *const css.BorderShape, own: Area, whole: Area) Error!void {
        const store = p.fx.?;
        const gx = fx_mod.pixels(own.x) * seam.unit;
        const gy = fx_mod.pixels(own.y) * seam.unit;
        const set = try p.shapeSet(store, box, st, bs, own, gx, gy) orelse return;
        const outer = set.outer();
        const inner = set.inner();
        const outer_at = try p.keepRegion(store, outer);
        const inner_at = try p.keepRegion(store, inner);
        // What its border draws: the room between its two shapes, or its
        // one stroked.
        var border: ?ShapedBorder = null;
        if (set.second != null) {
            border = .{ .shaped = .{ .plus = try p.keepRegion(store, set.base), .minus = inner_at, .pen = set.pen }, .reach = set.base.reach(), .gx = gx, .gy = gy };
        } else if (set.stroke > 0) {
            border = .{ .shaped = .{ .plus = try p.keepRegion(store, set.base), .stroke = set.stroke, .pen = set.pen }, .reach = outer.reach(), .gx = gx, .gy = gy };
        }
        // Its shadows outside, the last under the others.
        if (st.effects.box_shadows) |list| {
            var i = st.effects.box_shadow_count;
            while (i > 0) {
                i -= 1;
                const sd = list[i];
                if (sd.inset) continue;
                const colour = colourOf(st, sd.colour);
                if (colour >> 24 == 0) continue;
                const spread = set.offset(sd.spread);
                const at = try p.keepRegion(store, spread);
                try p.addShaped(store, box, .{ .plus = at, .outside = outer_at, .pen = colour, .blur = @max(0, sd.blur), .dx = sd.x, .dy = sd.y }, spread.reach(), gx, gy);
            }
        }
        // The background within its shape - its second where it has two
        // -, as Chrome 159 clips it, whatever its `background-clip`
        // names (Blink's background painting with
        // `BorderShapeRenderingAdjustments` off); a layer clipped to
        // the area its border draws (`border-area`) by that alone.
        if (p.canvas_from != box and hasBackground(st)) {
            const layers = @max(1, st.background.image_count);
            const area = p.layerClip(st, null, layers - 1) == .area;
            const edge = if (set.second) |r| r else set.base;
            if (!area) {
                try p.openPlainGroup(box, own, vector.BLEND_NORMAL);
                try p.addShaped(store, box, .{ .plus = try p.keepRegion(store, edge), .pen = 0xFF000000 }, edge.reach(), gx, gy);
                try p.openPlainGroup(box, own, vector.BLEND_SOURCE_IN);
            }
            const was_border = p.shaped_border;
            p.shaped_border = border;
            defer p.shaped_border = was_border;
            const was_bg = p.shaped_bg;
            p.shaped_bg = true;
            defer p.shaped_bg = was_bg;
            const was_paint = p.shaped_paint;
            p.shaped_paint = null;
            defer p.shaped_paint = was_paint;
            if (border) |b| if (area) {
                p.shaped_paint = unite(own, .{
                    .x = gx +| seam.fromPx(@floor(b.reach[0])),
                    .y = gy +| seam.fromPx(@floor(b.reach[1])),
                    .width = seam.fromPx(@ceil(b.reach[2]) - @floor(b.reach[0])),
                    .height = seam.fromPx(@ceil(b.reach[3]) - @floor(b.reach[1])),
                });
            };
            try p.background(box, st, own, all_sides, whole, null);
            if (!area) {
                try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
                try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
            }
        }
        // Its inset shadows within the inner edge: everything but that
        // edge grown in by the spread.
        if (st.effects.box_shadows) |list| {
            var i = st.effects.box_shadow_count;
            while (i > 0) {
                i -= 1;
                const sd = list[i];
                if (!sd.inset) continue;
                const colour = colourOf(st, sd.colour);
                if (colour >> 24 == 0) continue;
                var hole = inner;
                hole.extent -= sd.spread;
                const at = try p.keepRegion(store, hole);
                try p.addShaped(store, box, .{ .plus = at, .invert = true, .within = inner_at, .pen = colour, .blur = @max(0, sd.blur), .dx = sd.x, .dy = sd.y }, inner.reach(), gx, gy);
            }
        }
        // The border.
        const b = border orelse return;
        if (set.pen >> 24 == 0) return;
        try p.addShaped(store, box, b.shaped, b.reach, gx, gy);
    }

    /// What a box with a border shape cuts off what it holds at: the
    /// inner edge of its border (`ShapeSet.inner`), as a link.
    fn shapedClip(p: *Painter, box: *const Box, bs: *const css.BorderShape, x: i32, y: i32) Error!?Link {
        const store = p.fx.?;
        const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
        const gx = fx_mod.pixels(x) * seam.unit;
        const gy = fx_mod.pixels(y) * seam.unit;
        const set = try p.shapeSet(store, box, box.style, bs, own, gx, gy) orelse return null;
        const clip = try fx_mod.regionClip(p.memory, store, set.inner());
        const index = try store.add(p.memory, .{ .group = .{ .clip_path = clip } });
        const b = clip.bounds;
        const reach = unite(.{ .x = gx, .y = gy, .width = box.width, .height = box.height }, .{
            .x = gx +| seam.fromPx(@floor(@max(-1e5, b[0]))),
            .y = gy +| seam.fromPx(@floor(@max(-1e5, b[1]))),
            .width = seam.fromPx(@ceil(@min(1e5, b[2] + 1))),
            .height = seam.fromPx(@ceil(@min(1e5, b[3] + 1))),
        });
        return .{ .box = box, .kind = .shape, .area = reach, .effect = index };
    }

    /// A box's outline along its border shape (Blink's
    /// `BorderShapePainter::PaintOutline`): the band from `offset` to
    /// `offset` and its width out from the outer edge; for `double` its
    /// outer third and its inner one (`PaintDoubleShapeBand`), where
    /// they are a pixel wide.
    fn shapedOutline(p: *Painter, o: Outline, bs: *const css.BorderShape, colour: u32, width: f32, offset: f32, double: bool) Error!void {
        const store = p.fx.?;
        const own = o.area;
        const gx = fx_mod.pixels(own.x) * seam.unit;
        const gy = fx_mod.pixels(own.y) * seam.unit;
        const set = try p.shapeSet(store, o.box, o.style, bs, own, gx, gy) orelse return;
        const w: i32 = @intFromFloat(width);
        // Blink's `BorderEdge::GetDoubleBorderStripeWidth`.
        const outer_stripe: f32 = @floatFromInt(@divTrunc(w, 3));
        const inner_stripe: f32 = @floatFromInt(@divTrunc(w * 2, 3));
        const bands: [2][2]f32 = .{ .{ offset + width, offset + width - outer_stripe }, .{ offset + width - inner_stripe, offset } };
        const two = double and outer_stripe > 0 and inner_stripe < width;
        for (if (two) bands[0..2] else &[1][2]f32{.{ offset + width, offset }}) |band| try p.shapedBand(o, set, band[0], band[1], colour);
    }

    /// The band of a border shape `set` between `far` and `near` out
    /// from its outer edge, in `colour` (`focusRing`, since 1.73).
    fn shapedBand(p: *Painter, o: Outline, set: ShapeSet, far: f32, near: f32, colour: u32) Error!void {
        const store = p.fx.?;
        const gx = fx_mod.pixels(o.area.x) * seam.unit;
        const gy = fx_mod.pixels(o.area.y) * seam.unit;
        const out = set.offset(far);
        const far_at = try p.keepRegion(store, out);
        const near_at = try p.keepRegion(store, set.offset(near));
        try p.addShaped(store, o.box, .{ .plus = far_at, .minus = near_at, .pen = colour }, out.reach(), gx, gy);
    }

    /// A box's border box with its corners rounded (CSS Backgrounds 3
    /// §5): where it has radii, or for `always`; null where it has none,
    /// or there are no effects. The corners of a part of an inline box
    /// at the sides it lacks are square.
    fn roundOf(p: *Painter, box: *const Box, st: *const css.Style, own: Area, sides: [4]bool, always: bool) ?Rounded {
        if (p.fx == null or p.shaped_bg) return null;
        var radii: fx_mod.Corners = undefined;
        var any = false;
        // The two sides each corner is between.
        const at = [4][2]usize{ .{ top, left }, .{ top, right }, .{ bottom, right }, .{ bottom, left } };
        for (&st.edges.radius, at, 0..) |*r, between, i| {
            radii[i] = .{ 0, 0 };
            if (!sides[between[0]] or !sides[between[1]]) continue;
            // A corner with a radius of nothing either way is square
            // whatever the box's size.
            if (isNothing(r.horizontal) or isNothing(r.vertical)) continue;
            const across = toPx(p.layout.length(r.horizontal, own.width));
            const down = toPx(p.layout.length(r.vertical, own.height));
            if (across <= 0 or down <= 0) continue;
            radii[i] = .{ across, down };
            any = true;
        }
        if (!any and !always) return null;
        const l = fx_mod.pixels(own.x);
        const t = fx_mod.pixels(own.y);
        // Saturating, as the layout's sizes are.
        const w = fx_mod.pixels(own.x +| own.width) -| l;
        const h = fx_mod.pixels(own.y +| own.height) -| t;
        var out = Rounded{
            .left = l,
            .top = t,
            // Its corners' shapes where css.library keeps them (since
            // 1.73).
            .outer = (fx_mod.Round{ .x = 0, .y = 0, .width = @floatFromInt(@max(0, w)), .height = @floatFromInt(@max(0, h)), .radii = radii, .shape = if (p.layout.corner_shape) st.edges.corner_shape else .{ 1, 1, 1, 1 } }).fitted(),
            .border = .{ 0, 0, 0, 0 },
            .padding = .{ 0, 0, 0, 0 },
        };
        // The borders' and the paddings' widths as the squares of colour
        // put their edges.
        const near = [4]i32{ own.y, own.x +| own.width, own.y +| own.height, own.x };
        const inward = [4]i32{ 1, -1, -1, 1 };
        for (0..4) |side| {
            if (!sides[side]) continue;
            const b = box.border[side];
            const pad = box.padding[side];
            const edge = fx_mod.pixels(near[side]);
            const border_edge = fx_mod.pixels(near[side] +| inward[side] *| b);
            const padding_edge = fx_mod.pixels(near[side] +| inward[side] *| (b +| pad));
            out.border[side] = @floatFromInt(@abs(border_edge -| edge));
            out.padding[side] = @floatFromInt(@abs(padding_edge -| border_edge));
        }
        return out;
    }

    /// A rounded box filled, less `hole` where there is one: each side in
    /// its own colour of `colours`, top, right, bottom, left.
    fn roundFill(p: *Painter, box: *const Box, r: Rounded, shape: fx_mod.Round, hole: ?fx_mod.Round, colours: [4]u32, strokes: [4]fx_mod.Stroke) Error!void {
        return p.addRoundFill(box, r, .{ .outer = shape, .inner = hole, .colours = colours, .strokes = strokes });
    }

    /// A rounded fill as `roundFill` adds one, as it is given.
    fn addRoundFill(p: *Painter, box: *const Box, r: Rounded, f: fx_mod.RoundFill) Error!void {
        const store = p.fx orelse return;
        const seen = for (f.colours) |c| {
            if (c >> 24 != 0) break true;
        } else false;
        if (!seen or f.outer.width <= 0 or f.outer.height <= 0) return;
        const index = try store.add(p.memory, .{ .round = f });
        try p.add(.{
            .kind = .effect,
            .box = box,
            // Saturating, as the layout's sizes are.
            .x = r.left *| seam.unit,
            .y = r.top *| seam.unit,
            .width = @as(i32, @intFromFloat(r.outer.width)) *| seam.unit,
            .height = @as(i32, @intFromFloat(r.outer.height)) *| seam.unit,
            .effect = index,
        });
    }

    /// A box's borders, rounded or as Blink draws them: the ring between
    /// its border box and its padding box, each side in its colour
    /// (`borderPen`) and style, as Blink's border painter draws them
    /// (`fx.drawBorder`, since 1.55).
    fn roundBorders(p: *Painter, box: *const Box, st: *const css.Style, r: Rounded) Error!void {
        if (r.border[0] == 0 and r.border[1] == 0 and r.border[2] == 0 and r.border[3] == 0) return;
        const e = st.edges;
        var colours: [4]u32 = undefined;
        var strokes: [4]fx_mod.Stroke = undefined;
        for (&colours, &strokes, 0..) |*c, *k, side| {
            c.* = if (r.border[side] == 0) 0 else if (p.border_mask) 0xFF000000 else borderPen(box, st, side);
            k.* = lineStroke(e.border_style[side]);
        }
        try p.addRoundFill(box, r, .{ .outer = r.outer, .inner = r.of(.padding_box), .colours = colours, .strokes = strokes, .border = true });
    }

    /// A box's shadows (`box-shadow`), those `inset` or those not: the
    /// first listed on top.
    fn boxShadows(p: *Painter, box: *const Box, st: *const css.Style, own: Area, sides: [4]bool, inset: bool) Error!void {
        const store = p.fx orelse return;
        const list = st.effects.box_shadows orelse return;
        const r = p.roundOf(box, st, own, sides, true) orelse return;
        var i = st.effects.box_shadow_count;
        while (i > 0) {
            i -= 1;
            const s = list[i];
            if (s.inset != inset) continue;
            const colour = colourOf(st, s.colour);
            if (colour >> 24 == 0) continue;
            const shape = if (inset) r.of(.padding_box) else r.outer;
            if (shape.width <= 0 or shape.height <= 0) continue;
            // Where it may draw, from the border box's corner: inside
            // the padding box, or as far as the shadow's blur reaches.
            var ink = [4]f32{ shape.x, shape.y, shape.x + shape.width, shape.y + shape.height };
            if (!inset) {
                const reach = fx_mod.blurReach(@max(0, s.blur)) + @max(0, s.spread) + 1;
                ink = .{
                    @min(ink[0], ink[0] + s.x - reach),
                    @min(ink[1], ink[1] + s.y - reach),
                    @max(ink[2], ink[2] + s.x + reach),
                    @max(ink[3], ink[3] + s.y + reach),
                };
            }
            const l: i32 = @intFromFloat(@floor(std.math.clamp(ink[0], -1e6, 1e6)));
            const t: i32 = @intFromFloat(@floor(std.math.clamp(ink[1], -1e6, 1e6)));
            const w: i32 = @as(i32, @intFromFloat(@ceil(std.math.clamp(ink[2], -1e6, 1e6)))) - l;
            const h: i32 = @as(i32, @intFromFloat(@ceil(std.math.clamp(ink[3], -1e6, 1e6)))) - t;
            const index = try store.add(p.memory, .{ .shadow = .{
                .box = shape.moved(@floatFromInt(-l), @floatFromInt(-t)),
                .inset = inset,
                .x = s.x,
                .y = s.y,
                .blur = @max(0, s.blur),
                .spread = s.spread,
                .colour = colour,
            } });
            try p.add(.{
                .kind = .effect,
                .box = box,
                // Saturating, as the layout's sizes are.
                .x = (r.left +| l) *| seam.unit,
                .y = (r.top +| t) *| seam.unit,
                .width = w *| seam.unit,
                .height = h *| seam.unit,
                .effect = index,
                .ink = true,
            });
        }
    }

    /// A stacking context opened as a group, where it is one: less
    /// opaque, transformed - not an inline box's parts (`inline`), which
    /// no transform moves -, filtered, blended, filtering what is under
    /// it, or isolated. Its place in the effects where it is; null.
    /// Placed as `given` says where it says - a drawn `<foreignObject>`,
    /// where its `<svg>` puts it (since 1.59) -, else by its transform.
    fn openGroup(p: *Painter, box: *const Box, x: i32, y: i32, @"inline": bool, given: ?Placed) Error!?u32 {
        const store = p.fx orelse return null;
        const st = box.style;
        const opacity = if (box.parent == null and p.root_faded) 1 else std.math.clamp(st.box.opacity, 0, 1);
        // A box of a 3D rendering context, or one that holds one: its
        // transform its place there, drawn unturned, laid down with the
        // context's other planes in order (drawpage's `Depth`).
        const role: DepthRole = if (@"inline" or given != null) .none else depthRole(box);
        const placed = if (given) |g| g else if (@"inline") Placed{} else if (role != .none) Placed{} else p.placedOf(box);
        const matrix = placed.matrix;
        var space_at: u32 = 0;
        if (role != .none) {
            // With the perspective of the box it is in, a turn of its
            // own or none: the context's planes are seen through it.
            const m = p.placer().depthOf(box, true).?;
            try store.spaces.append(p.memory, .{ .m = m.m, .root = role == .root, .hidden_back = st.effects.backface_visibility == .hidden });
            space_at = @intCast(store.spaces.len);
        }
        const filters = try p.filtersOf(store, st.box.filters, st.box.filter_count, st);
        // The root's has nothing under it within the root element group.
        const backdrop: [2]u32 = if (box.parent == null) .{ 0, 0 } else try p.filtersOf(store, st.effects.backdrop_filters, st.effects.backdrop_filter_count, st);
        const blend = blendOf(st.box.mix_blend_mode);
        // `clip` where no `clip-path` cuts it (1.72).
        // Not inlined: its path data's room and an SVG clipPath's
        // outline would grow this frame past 4 KB.
        const clip_path = try @call(.never_inline, clipPathOf, .{ p, store, box, x, y }) orelse p.clipRectOf(box, x, y);
        const masks = try p.masksOf(store, box, x, y);
        if (opacity >= 1 and matrix == null and placed.seen == null and !placed.turned_away and space_at == 0 and filters[1] == 0 and backdrop[1] == 0 and blend == vector.BLEND_NORMAL and st.box.isolation != .isolate and clip_path == null and masks[1] == 0 and !backdropRoot(st)) return null;
        // What is under it filtered within its border box.
        var shape: ?fx_mod.Round = null;
        if (backdrop[1] > 0) {
            const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
            if (p.roundOf(box, st, own, all_sides, true)) |r| shape = r.outer;
        }
        if (backdrop[1] > 0 or blend != vector.BLEND_NORMAL) store.backdrops = true;
        if (blend != vector.BLEND_NORMAL) store.blending += 1;
        const index = try store.add(p.memory, .{ .group = .{ .opacity = opacity, .matrix = matrix, .seen = placed.seen, .turned_away = placed.turned_away, .space = space_at, .filters = filters, .blend = blend, .backdrop = if (shape != null) backdrop else .{ 0, 0 }, .shape = shape, .clip_path = clip_path, .masks = masks, .own = !@"inline", .backdrop_root = backdropRoot(st) } });
        try p.add(.{
            .kind = .group,
            .box = box,
            .x = fx_mod.pixels(x) * seam.unit,
            .y = fx_mod.pixels(y) * seam.unit,
            .width = box.width,
            .height = box.height,
            .effect = index,
        });
        return index;
    }

    /// What is in a stacking context opened as the effects' group
    /// `index`, its border box at (`x`, `y`), found through its
    /// transform, where it has one: a `transform` link onto the chains
    /// of the stacking contexts being painted (since 1.59; before, what
    /// a transform moved was found where it was laid out).
    fn turnLink(p: *Painter, box: *const Box, x: i32, y: i32, index: u32) Error!void {
        if (p.units == null or p.coverage != null) return;
        const g = switch (p.fx.?.effects.items()[index]) {
            .group => |it| it,
            else => return,
        };
        if (g.matrix == null and g.seen == null and g.space == 0 and !g.turned_away) return;
        try p.context_links.append(p.memory, .{ .box = box, .kind = .transform, .area = .{ .x = fx_mod.pixels(x) * seam.unit, .y = fx_mod.pixels(y) * seam.unit, .width = box.width, .height = box.height }, .effect = index });
    }

    /// A box's `clip` (`clipRectOf`) as a link of what is in it, where
    /// it is laid out - after its transform's, which takes a point back
    /// there -: nothing is found outside it (1.72).
    fn clipLink(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (p.units == null or p.coverage != null) return;
        const area = p.clipRectArea(box, x, y) orelse return;
        try p.context_links.append(p.memory, .{ .box = box, .kind = .clip, .area = area });
    }

    /// The rectangle a box's `clip` cuts it and what it holds to, its
    /// border box at (`x`, `y`) - an `auto` edge the border box's own -;
    /// none where its `clip` is `auto`, or the box is not positioned
    /// absolutely (1.72).
    fn clipRectArea(p: *const Painter, box: *const Box, x: i32, y: i32) ?Area {
        if (!p.layout.clip_rect or !box.out.absolutely()) return null;
        const c = box.style.effects.clip;
        if (c.auto) return null;
        const t = if (c.edge_auto[0]) y else y +| seam.fromPx(c.edges[0]);
        const r = if (c.edge_auto[1]) x +| box.width else x +| seam.fromPx(c.edges[1]);
        const b = if (c.edge_auto[2]) y +| box.height else y +| seam.fromPx(c.edges[2]);
        const l = if (c.edge_auto[3]) x else x +| seam.fromPx(c.edges[3]);
        return .{ .x = l, .y = t, .width = @max(0, r -| l), .height = @max(0, b -| t) };
    }

    /// What a block's own group does as its style is now (`fx.Group.own`):
    /// its opacity and its transform.
    pub fn ownEffect(p: *Painter, box: *const Box) struct { opacity: f32, matrix: ?vector.Matrix, seen: ?vector.Projective, turned_away: bool } {
        const placed = p.placedOf(box);
        return .{ .opacity = std.math.clamp(box.style.box.opacity, 0, 1), .matrix = placed.matrix, .seen = placed.seen, .turned_away = placed.turned_away };
    }

    /// What places its boxes' transforms (`Placer`).
    pub fn placer(p: *const Painter) Placer {
        return .{ .layout = p.layout, .paths = p.paths, .viewport_width = p.viewport_width, .viewport_height = p.viewport_height };
    }

    /// Where a box's transform puts what it draws (`Placer.placedOf`).
    pub fn placedOf(p: *Painter, box: *const Box) Placed {
        return p.placer().placedOf(box);
    }

    /// A block put out of inline boxes (CSS 2's 9.2.1.1) seen through
    /// their effects, as their parts on either side of it are: a group
    /// for each of them that has some - `opacity`, `filter`,
    /// `mix-blend-mode` -, the outermost first, over the block at
    /// (`x`, `y`). How many.
    fn openSplitGroups(p: *Painter, box: *const Box, x: i32, y: i32) Error!usize {
        const store = p.fx orelse return 0;
        var chain: [16]*const Box = undefined;
        var n: usize = 0;
        var at = box.split_from;
        while (at) |c| : (at = c.parent) {
            if (c.kind != .@"inline" or n == chain.len) break;
            if (box_mod.splitEffects(c.style)) {
                chain[n] = c;
                n += 1;
            }
        }
        var i = n;
        while (i > 0) {
            i -= 1;
            const st = chain[i].style;
            const blend = blendOf(st.box.mix_blend_mode);
            if (blend != vector.BLEND_NORMAL) {
                store.backdrops = true;
                store.blending += 1;
            }
            const filters = try p.filtersOf(store, st.box.filters, st.box.filter_count, st);
            const index = try store.add(p.memory, .{ .group = .{ .opacity = std.math.clamp(st.box.opacity, 0, 1), .filters = filters, .blend = blend } });
            try p.add(.{ .kind = .group, .box = box, .x = fx_mod.pixels(x) * seam.unit, .y = fx_mod.pixels(y) * seam.unit, .width = box.width, .height = box.height, .effect = index });
        }
        return n;
    }

    /// How many groups blend and are not yet within their stacking
    /// context's group.
    fn blending(p: *const Painter) u32 {
        return if (p.fx) |store| store.blending else 0;
    }

    /// A stacking context's items from `mark` on, where a group within it
    /// blends with what is under it - more blend than `before` -, made a
    /// group of their own (Compositing 1's §3.2: a box blends with what
    /// its stacking context holds, nothing beyond it); `after` blend
    /// still.
    fn isolate(p: *Painter, box: *const Box, x: i32, y: i32, mark: usize, before: u32, after: u32) Error!void {
        if (p.coverage != null) return;
        const store = p.fx orelse return;
        if (store.blending <= before) return;
        const index = try store.add(p.memory, .{ .group = .{} });
        try p.list.insert(p.memory, mark, .{ .kind = .group, .box = box, .x = fx_mod.pixels(x) * seam.unit, .y = fx_mod.pixels(y) * seam.unit, .width = box.width, .height = box.height, .effect = index });
        try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
        store.blending = after;
    }

    /// A box's `clip-path` - a basic shape, or a box alone - in pixels
    /// from its group's corner, its border box's at (`x`, `y`). None for
    /// one that names a clip path by its address, which a page has none
    /// of, or a shape not taken yet (`path()`, `shape()`).
    fn clipPathOf(p: *Painter, store: *fx_mod.Store, box: *const Box, x: i32, y: i32) Error!?fx_mod.ClipShape {
        const cp = box.style.effects.clip_path;
        // An SVG `<clipPath>` of one shape (`motion.clipPathData`; since
        // 1.73): its path data from the border box's corner, by the
        // box's zoom.
        if (cp.kind == .url) {
            var room: [512]u8 = undefined;
            const data = @call(.never_inline, motion.clipPathData, .{ box, &room }) orelse return null;
            const start: u32 = @intCast(store.texts.len);
            try store.texts.appendSlice(p.memory, data.text);
            const fx0 = toPx(x - fx_mod.pixels(x) * seam.unit);
            const fy0 = toPx(y - fx_mod.pixels(y) * seam.unit);
            return .{ .kind = .path, .text = .{ start, @intCast(data.text.len) }, .scale = box.zoom, .cx = fx0, .cy = fy0, .evenodd = data.evenodd, .bounds = .{ -1e5, -1e5, 2e5, 2e5 } };
        }
        if (cp.kind != .shape and cp.kind != .box) return null;
        const which: css.ShapeBox = switch (cp.box) {
            .margin_box => .margin_box,
            .padding_box => .padding_box,
            .content_box => .content_box,
            else => .border_box,
        };
        var so = cp.shape;
        if (cp.kind == .box) so = .{ .kind = .box };
        // `path()` and `shape()` (since 1.73): path data drawn from the
        // reference box's corner - the border box's but where another is
        // named -, as Chrome 159 clips to it; path()'s in CSS pixels, by
        // the box's zoom.
        if (so.kind == .path or so.kind == .shape) {
            var at = [2]i32{ x, y };
            var size = [2]i32{ box.width, box.height };
            switch (which) {
                .margin_box => {
                    at = .{ x -| box.margin[left], y -| box.margin[top] };
                    size = .{ size[0] +| box.margin[left] +| box.margin[right], size[1] +| box.margin[top] +| box.margin[bottom] };
                },
                .padding_box, .content_box => {
                    at = .{ x +| box.border[left], y +| box.border[top] };
                    size = .{ size[0] -| box.border[left] -| box.border[right], size[1] -| box.border[top] -| box.border[bottom] };
                    if (which == .content_box) {
                        at = .{ at[0] +| box.padding[left], at[1] +| box.padding[top] };
                        size = .{ size[0] -| box.padding[left] -| box.padding[right], size[1] -| box.padding[top] -| box.padding[bottom] };
                    }
                },
                else => {},
            }
            const start: u32 = @intCast(store.texts.len);
            var scale: f32 = box.zoom;
            if (so.kind == .path) {
                try store.texts.appendSlice(p.memory, mem.span(so.path orelse return null));
            } else {
                // In memory, not on the stack.
                const room = p.memory.alloc(u8, 8192) orelse return error.OutOfMemory;
                defer p.memory.free(u8, room);
                const data = motion.commandsOutline(p.layout, so, .{ .x = 0, .y = 0, .width = toPx(size[0]), .height = toPx(size[1]) }, room) orelse return null;
                try store.texts.appendSlice(p.memory, data.text);
                scale = 1;
            }
            const length: u32 = @intCast(store.texts.len - start);
            const fx0 = toPx(at[0] - fx_mod.pixels(x) * seam.unit);
            const fy0 = toPx(at[1] - fx_mod.pixels(y) * seam.unit);
            return .{ .kind = .path, .text = .{ start, length }, .scale = scale, .cx = fx0, .cy = fy0, .evenodd = so.fill_rule == .evenodd, .bounds = .{ -1e5, -1e5, 2e5, 2e5 } };
        }
        // A drawn foreignObject's `view-box`: its svg's viewport (since
        // 1.61), a box of no edges of that size.
        const s = if (box.foreign != null and cp.box == .view_box)
            p.foreignViewShape(box, so, x, y) orelse return null
        else
            shape_mod.shapeOf(p.layout, box, so, which, x - box.margin[left], y - box.margin[top]) orelse return null;
        // From the group's corner, in pixels.
        const gx = fx_mod.pixels(x) * seam.unit;
        const gy = fx_mod.pixels(y) * seam.unit;
        const px = struct {
            fn of(v: i32, from: i32) f32 {
                return toPx(v - from);
            }
        }.of;
        switch (s.kind) {
            .rect => {
                var radii: fx_mod.Corners = undefined;
                for (&radii, s.radii) |*r, given| r.* = .{ toPx(given[0]), toPx(given[1]) };
                var round = (fx_mod.Round{ .x = px(s.rect[0], gx), .y = px(s.rect[1], gy), .width = @max(0, toPx(s.rect[2] - s.rect[0])), .height = @max(0, toPx(s.rect[3] - s.rect[1])), .radii = radii }).fitted();
                // A box's own border, padding or content box with its
                // corners' shapes (`corner-shape`; since 1.73), as its
                // background is clipped to it.
                if (so.kind == .box and which != .margin_box) {
                    const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
                    if (p.roundOf(box, box.style, own, .{ true, true, true, true }, false)) |r| {
                        if (r.outer.isShaped()) {
                            const visual: css.VisualBox = switch (which) {
                                .padding_box => .padding_box,
                                .content_box => .content_box,
                                else => .border_box,
                            };
                            round = r.of(visual).moved(px(x, gx), px(y, gy));
                        }
                    }
                }
                return .{ .kind = .round, .round = round, .bounds = .{ round.x, round.y, round.width, round.height } };
            },
            .ellipse => {
                const cx = px(s.cx, gx);
                const cy = px(s.cy, gy);
                const rx = toPx(s.rx);
                const ry = toPx(s.ry);
                return .{ .kind = .ellipse, .cx = cx, .cy = cy, .rx = rx, .ry = ry, .bounds = .{ cx - rx, cy - ry, 2 * rx, 2 * ry } };
            },
            .polygon => {
                const start: u32 = @intCast(store.points.len);
                var lo = [2]f32{ std.math.inf(f32), std.math.inf(f32) };
                var hi = [2]f32{ -std.math.inf(f32), -std.math.inf(f32) };
                for (s.points) |q| {
                    const at = [2]f32{ px(q[0], gx), px(q[1], gy) };
                    try store.points.append(p.memory, at);
                    lo = .{ @min(lo[0], at[0]), @min(lo[1], at[1]) };
                    hi = .{ @max(hi[0], at[0]), @max(hi[1], at[1]) };
                }
                if (s.points.len == 0) lo = .{ 0, 0 };
                if (s.points.len == 0) hi = .{ 0, 0 };
                return .{ .kind = .polygon, .points = .{ start, @intCast(s.points.len) }, .evenodd = so.fill_rule == .evenodd, .bounds = .{ lo[0], lo[1], hi[0] - lo[0], hi[1] - lo[1] } };
            },
        }
    }

    /// A box's `clip` (CSS 2's 11.1.2, CSS Masking 1's 8; 1.72): the
    /// rectangle of an absolutely positioned box's - its edges from its
    /// border box's top and left, an `auto` one the border box's own -
    /// in pixels from its group's corner, its border box's at (`x`, `y`);
    /// none where its `clip` is `auto`, or the box is not positioned so.
    fn clipRectOf(p: *const Painter, box: *const Box, x: i32, y: i32) ?fx_mod.ClipShape {
        if (!p.layout.clip_rect or !box.out.absolutely()) return null;
        const c = box.style.effects.clip;
        if (c.auto) return null;
        const w = toPx(box.width);
        const h = toPx(box.height);
        // From the group's corner, as `clipPathOf`'s.
        const ox = toPx(x - fx_mod.pixels(x) * seam.unit);
        const oy = toPx(y - fx_mod.pixels(y) * seam.unit);
        const t = oy + if (c.edge_auto[0]) 0 else c.edges[0];
        const r = ox + if (c.edge_auto[1]) w else c.edges[1];
        const b = oy + if (c.edge_auto[2]) h else c.edges[2];
        const l = ox + if (c.edge_auto[3]) 0 else c.edges[3];
        const round = fx_mod.Round{ .x = l, .y = t, .width = @max(0, r - l), .height = @max(0, b - t) };
        return .{ .kind = .round, .round = round, .bounds = .{ round.x, round.y, round.width, round.height } };
    }

    /// A box's mask's layers (CSS Masking 1's §6) kept in the store, its
    /// border box at (`x`, `y`): each a picture or a gradient placed in
    /// its origin's box as a background's is - sized, positioned and
    /// repeated -, shown within its clip's box, from the group's corner.
    /// A picture that cannot be had is a layer of nothing. None at all
    /// where a layer names a mask in the page (`url(#id)`), which is
    /// not drawn: the box is then shown whole.
    fn masksOf(p: *Painter, store: *fx_mod.Store, box: *const Box, x: i32, y: i32) Error![2]u32 {
        const e = box.style.effects;
        const list = (e.mask_images orelse return .{ 0, 0 })[0..e.mask_image_count];
        var any = false;
        for (list) |image| {
            if (image.kind == .url) {
                const address = mem.span(image.url orelse "");
                if (address.len > 0 and address[0] == '#') return .{ 0, 0 };
            }
            if (image.kind != .none) any = true;
        }
        if (!any) return .{ 0, 0 };
        const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
        const gx = fx_mod.pixels(x) * seam.unit;
        const gy = fx_mod.pixels(y) * seam.unit;
        const start: u32 = @intCast(store.masks.len);
        const visual = struct {
            fn of(g: css.GeometryBox) css.VisualBox {
                // An HTML box's fill box is its content box, its stroke
                // and view boxes its border box (CSS Masking 1's 7.1).
                return switch (g) {
                    .padding_box => .padding_box,
                    .content_box, .fill_box => .content_box,
                    else => .border_box,
                };
            }
        }.of;
        for (list, 0..) |given, i| {
            const at: u32 = @intCast(i);
            // `image-set()`'s choice, at its density.
            const chosen = sources.ofImageSet(given) orelse sources.Chosen{ .image = .{} };
            const image = chosen.image;
            var layer = fx_mod.MaskLayer{
                .tiles = .{ .x = 0, .y = 0 },
                .composite = itemOf(css.MaskComposite, e.mask_composites, e.mask_composite_count, at, .add),
                .luminance = itemOf(css.MaskMode, e.mask_modes, e.mask_mode_count, at, .match_source) == .luminance,
            };
            // The size it is had at, where it is a picture.
            var natural = pictures_mod.Natural{};
            var had_picture: ?*const pictures_mod.Picture = null;
            switch (image.kind) {
                .url => {
                    const address = mem.span(image.url orelse "");
                    const sheet: ?[]const u8 = if (image.base) |b| mem.span(b) else null;
                    const pictures = p.pictures orelse return .{ 0, 0 };
                    if (address.len == 0) {
                        layer.none = true;
                    } else if (try pictures.find(address, sheet)) |had| {
                        const as_file = box.style.effects.image_orientation_none;
                        layer.tiles.picture = had.handle;
                        layer.tiles.turn = had.turnAs(as_file);
                        // Zoomed, as the box's lengths are (since 1.62).
                        natural = had.naturalAt(as_file, chosen.density / box.zoom);
                        had_picture = had;
                    } else layer.none = true;
                },
                .gradient => if (image.gradient == null) {
                    layer.none = true;
                },
                else => layer.none = true,
            }
            if (!layer.none) {
                const origin = itemOf(css.GeometryBox, e.mask_origins, e.mask_origin_count, at, .border_box);
                const room = viewBoxIn(box, x, y, origin) orelse own.inner(box, all_sides, visual(origin));
                const repeat = itemOf(css.BackgroundRepeat, e.mask_repeats, e.mask_repeat_count, at, .{});
                const size = p.tileSize(itemOf(css.BackgroundSize, e.mask_sizes, e.mask_size_count, at, .{}), natural, room, repeat);
                if (size[0] <= 0 or size[1] <= 0) {
                    layer.none = true;
                } else {
                    const place = itemOf(css.LengthPair, e.mask_positions, e.mask_position_count, at, .{});
                    const across = along(repeat.x, room.x, room.width, size[0], p.layout.length(place.x, room.width - size[0]));
                    const down = along(repeat.y, room.y, room.height, size[1], p.layout.length(place.y, room.height - size[1]));
                    layer.tiles.x = toPx(across[0] - gx);
                    layer.tiles.y = toPx(down[0] - gy);
                    layer.tiles.step_x = toPx(across[1]);
                    layer.tiles.step_y = toPx(down[1]);
                    if (layer.tiles.picture != null) {
                        layer.tiles.width = toPx(size[0]);
                        layer.tiles.height = toPx(size[1]);
                        // A drawn picture made at that size.
                        if (had_picture) |had| layer.tiles.picture = p.pictures.?.in(had, size[0], size[1]);
                    } else {
                        layer.tiles.gradient = try fx_mod.resolveGradient(p.memory, store, image.gradient.?, toPx(size[0]), toPx(size[1]), Lengths{ .layout = p.layout });
                    }
                    const clip_box = itemOf(css.GeometryBox, e.mask_clips, e.mask_clip_count, at, .border_box);
                    if (clip_box != .no_clip) {
                        const c = viewBoxIn(box, x, y, clip_box) orelse own.inner(box, all_sides, visual(clip_box));
                        layer.tiles.clip = .{ .x = toPx(c.x - gx), .y = toPx(c.y - gy), .width = toPx(c.width), .height = toPx(c.height) };
                    }
                }
            }
            try store.masks.append(p.memory, layer);
        }
        return .{ start, @intCast(list.len) };
    }

    /// A drawn `<foreignObject>`'s `view-box` (CSS Masking 1's
    /// geometry box, since 1.61): the viewport of the nearest `<svg>` it
    /// is in, from its border box's corner at (`x`, `y`), in its own
    /// space - its user units, moved by its `x` and `y` -; null for
    /// another box or another geometry box.
    fn viewBoxIn(box: *const Box, x: i32, y: i32, which: css.GeometryBox) ?Area {
        if (which != .view_box or box.foreign == null) return null;
        const r = foreignViewBox(box) orelse return null;
        return .{ .x = x +| r.x, .y = y +| r.y, .width = r.width, .height = r.height };
    }

    /// A list of filter functions - `filter`'s, `backdrop-filter`'s -
    /// kept in the store: where they start, and how many. None for a list
    /// that names a filter by its address, which a page has none of - the
    /// whole list is then not run.
    fn filtersOf(p: *Painter, store: *fx_mod.Store, given: ?[*]const css.Filter, count: u32, st: *const css.Style) Error![2]u32 {
        const list = (given orelse return .{ 0, 0 })[0..count];
        for (list) |f| if (f.kind == .url) return .{ 0, 0 };
        const start: u32 = @intCast(store.filters.len);
        for (list) |f| {
            try store.filters.append(p.memory, .{
                .kind = f.kind,
                .amount = f.amount,
                .dx = f.x,
                .dy = f.y,
                // A shadow's blur is its deviation, as `blur()`'s is.
                .deviation = if (f.kind == .drop_shadow) f.blur else f.amount,
                .colour = colourOf(st, f.colour),
            });
        }
        return .{ start, @intCast(list.len) };
    }

    /// A line laid down as one, less opaque, where its style says so:
    /// `::first-line`'s `opacity`. Whether it is.
    fn openFaded(p: *Painter, block: *const Box, st: *const css.Style, x: i32, y: i32) Error!bool {
        const store = p.fx orelse return false;
        const opacity = std.math.clamp(st.box.opacity, 0, 1);
        if (opacity >= 1) return false;
        const index = try store.add(p.memory, .{ .group = .{ .opacity = opacity } });
        try p.add(.{ .kind = .group, .box = block, .x = fx_mod.pixels(x) * seam.unit, .y = fx_mod.pixels(y) * seam.unit, .effect = index });
        return true;
    }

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
        try p.background(root, from.style, own, all_sides, own, .{ .x = 0, .y = 0, .width = width, .height = height });
        p.canvas_items = .{ canvas_start, p.list.len };
        // Its transform and filter over what is on the canvas, not the
        // canvas's background; it and what is in it found through its
        // transform.
        const around = p.context_links.len;
        defer p.context_links.len = around;
        const group = try p.openGroup(root, root.x, root.y, false, null);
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
    fn background(p: *Painter, box: *const Box, style: *const css.Style, own: Area, sides: [4]bool, whole: Area, canvas: ?Area) Error!void {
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
            const own_clip = layer_clip == .area and mode != vector.BLEND_NORMAL;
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
            if (sources.ofImageSet(image)) |chosen| {
                const local = scroller and attachmentOf(bg, at) == .local;
                const opened = if (local) try p.openLinksOf(box, whole.x, whole.y) else 0;
                const in: ?Area = if (local) scrolled else null;
                if (chosen.image.kind == .gradient) {
                    if (chosen.image.gradient) |g| try p.gradient(box, style, g, at, own, sides, whole, canvas, if (local) null else rounded, in);
                } else if (chosen.image.kind == .url) {
                    if (p.pictures) |pictures| try p.picture(box, style, pictures, at, chosen, own, sides, whole, canvas, if (local) null else rounded, in);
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
    fn openPlainGroup(p: *Painter, box: *const Box, own: Area, blend: u32) Error!void {
        const store = p.fx orelse return;
        // One that blends: the group it is in a layer of its own
        // (`fx.drawnBare`), the text it clips to kept apart from the page.
        if (blend != vector.BLEND_NORMAL) store.backdrops = true;
        const index = try store.add(p.memory, .{ .group = .{ .blend = blend } });
        try p.add(.{ .kind = .group, .box = box, .x = fx_mod.pixels(own.x) * seam.unit, .y = fx_mod.pixels(own.y) * seam.unit, .width = own.width, .height = own.height, .effect = index });
    }

    /// Whether a background's layer `i` is clipped to the text: where
    /// there are groups to do it with, not for the canvas's.
    fn textClipped(p: *const Painter, style: *const css.Style, canvas: ?Area, i: u32) bool {
        if (p.fx == null or canvas != null) return false;
        const e = style.effects;
        return itemOf(css.BackgroundClip, e.background_clips, e.background_clip_count, i, .border_box) == .text;
    }

    /// What a background's layer `i` is clipped to beyond its box: its
    /// text (`textClipped`), the area its border paints (`border-area`,
    /// where css.library reads it), or nothing more.
    fn layerClip(p: *const Painter, style: *const css.Style, canvas: ?Area, i: u32) LayerClip {
        if (p.textClipped(style, canvas, i)) return .text;
        if (p.fx == null or canvas != null or !p.layout.border_area) return .none;
        const e = style.effects;
        return if (itemOf(css.BackgroundClip, e.background_clips, e.background_clip_count, i, .border_box) == .border_area) .area else .none;
    }

    const LayerClip = enum { none, text, area };

    /// The box a background's layer `i` is clipped to: its
    /// `background-clip`'s, but the border box while a border shape
    /// clips it (`shaped_bg`).
    fn bgClip(p: *const Painter, bg: anytype, i: u32) css.VisualBox {
        if (p.shaped_bg) return .border_box;
        return itemOf(css.VisualBox, bg.clips, bg.clip_count, i, .border_box);
    }

    fn openLayerClip(p: *Painter, mode: LayerClip, box: *const Box, style: *const css.Style, own: Area, sides: [4]bool, whole: Area) Error!void {
        switch (mode) {
            .none => {},
            .text => try p.openTextClip(box, own),
            .area => {
                const room = p.shaped_paint orelse own;
                try p.openPlainGroup(box, room, vector.BLEND_NORMAL);
                try p.areaCoverage(box, style, own, sides, whole);
                try p.openPlainGroup(box, room, vector.BLEND_SOURCE_IN);
            },
        }
    }

    /// The area a box's border paints, opaque (CSS Backgrounds 4's
    /// `background-clip: border-area`, as Blink's `PaintBorderArea`
    /// masks it): its borders by their styles - their dashes, dots and
    /// double lines, not their colours nor its border image -, or what
    /// its border shape draws.
    fn areaCoverage(p: *Painter, box: *const Box, style: *const css.Style, own: Area, sides: [4]bool, whole: Area) Error!void {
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
    fn openTextClip(p: *Painter, box: *const Box, own: Area) Error!void {
        try p.openPlainGroup(box, own, vector.BLEND_NORMAL);
        try p.textCoverage(box, own.x, own.y);
        try p.openPlainGroup(box, own, vector.BLEND_SOURCE_IN);
    }

    fn closeTextClip(p: *Painter, box: *const Box) Error!void {
        try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
        try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    }

    /// The text of `box` - its border box's corner at (`x`, `y`) - and of
    /// what flows in it: its lines, its floats', its blocks' and inline
    /// blocks', not those positioned (CSS Backgrounds 4's
    /// `background-clip: text`). Its content painted with nothing kept
    /// but that text, opaque, and the clips round it (`coverage`); an
    /// inline box's found in the lines of the block it is in.
    fn textCoverage(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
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
    fn gradient(p: *Painter, box: *const Box, style: *const css.Style, g: *const css.Gradient, i: u32, own: Area, sides: [4]bool, whole: Area, canvas: ?Area, rounded: ?Rounded, scrolled: ?Area) Error!void {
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
        const size = p.tileSize(itemOf(css.BackgroundSize, bg.sizes, bg.size_count, i, .{}), .{}, room, repeat);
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
    fn isFixed(p: *const Painter, box: *const Box, bg: *const css.Background, i: u32) bool {
        _ = p;
        return attachmentOf(bg, i) == .fixed and !underTransform(box);
    }

    /// The viewport, as the page is at its top: where what is fixed to it
    /// is drawn, the viewport's shift (`fixed`) moving it as the page is
    /// scrolled.
    fn viewportArea(p: *const Painter) Area {
        return .{ .x = 0, .y = 0, .width = p.viewport_width, .height = p.viewport_height };
    }

    /// What follows, to `closeFixed`, is drawn in the viewport as it is
    /// scrolled, within `clip` and the rounded edge of the box `clip_box`
    /// names (`rounded`), which stay with the box: a background's layer
    /// `fixed` to the viewport.
    fn openFixed(p: *Painter, box: *const Box, clip: Area, own: Area, rounded: ?Rounded, clip_box: css.VisualBox) Error!void {
        try p.pushClip(box, clip);
        if (rounded) |rd| try p.openRounded(box, rd, own, clip_box);
        try p.add(.{ .kind = .fixed, .box = box, .x = 0, .y = 0 });
    }

    /// What follows, to an `ungroup`, is drawn within the rounded edge of
    /// the box `clip_box` names: a group that clips it. Only where there
    /// are effects.
    fn openRounded(p: *Painter, box: *const Box, rd: Rounded, own: Area, clip_box: css.VisualBox) Error!void {
        const store = p.fx.?;
        const index = try store.add(p.memory, .{ .group = .{ .clip = rd.of(clip_box) } });
        try p.add(.{ .kind = .group, .box = box, .x = rd.left * seam.unit, .y = rd.top * seam.unit, .width = own.width, .height = own.height, .effect = index });
    }

    fn closeFixed(p: *Painter, box: *const Box, rounded: bool) Error!void {
        try p.add(.{ .kind = .unshift, .box = box, .x = 0, .y = 0 });
        if (rounded) try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
        try p.popClip(box);
    }

    /// The picture of a background's layer `i`, where it is had: within
    /// the box its clip names, rounded where the box is (`rounded`); in a
    /// scroll container's content (`scrolled`) for `local`.
    fn picture(p: *Painter, box: *const Box, style: *const css.Style, pictures: *pictures_mod.Pictures, i: u32, chosen: sources.Chosen, own: Area, sides: [4]bool, whole: Area, canvas: ?Area, rounded: ?Rounded, scrolled: ?Area) Error!void {
        const bg = style.background;
        const image = chosen.image;
        const address = mem.span(image.url orelse return);
        if (address.len == 0) return;
        const sheet: ?[]const u8 = if (image.base) |b| mem.span(b) else null;
        const had = try pictures.find(address, sheet) orelse return;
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
        // Its natural size zoomed, as the box's lengths are (since 1.62).
        var size = p.tileSize(itemOf(css.BackgroundSize, bg.sizes, bg.size_count, i, .{}), had.naturalAt(as_file, chosen.density / box.zoom), room, repeat);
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

    /// A picture's size, in 64ths, as `background-size` gives it in
    /// `room`, and as `round` then makes a whole number of it fit; its
    /// natural size and ratio `natural`, 0 for a side it has none of - a
    /// gradient's two, and no ratio -, the room its default size (CSS
    /// Images 4's 5.3).
    fn tileSize(p: *Painter, size: css.BackgroundSize, natural: pictures_mod.Natural, room: Area, repeat: css.BackgroundRepeat) [2]i32 {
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

    /// A stacking context (CSS 2's appendix E): its box's background and
    /// borders; the stacking contexts in it of negative `z-index`, the
    /// most negative first; the backgrounds and borders of its blocks in
    /// the flow; its floats, each painted whole; its lines; the boxes
    /// positioned in it of `z-index` `auto` or 0 - each painted whole,
    /// those that make no stacking context with what is positioned in
    /// them painted with this one - in the order of the tree; the
    /// stacking contexts of positive `z-index`, the least first. An
    /// inline box's is its part of its block's lines.
    fn context(p: *Painter, box: *const Box, x: i32, y: i32, lines_of: ?*const Box) Error!void {
        const mark = p.links.len;
        const overlays_from = p.overlays.len;
        defer p.overlays.len = overlays_from;
        const outlined = p.outlines.len;
        var layers: List(Layer) = .{};
        defer layers.deinit(p.memory);
        // What is in it, its own clip over it where it has one.
        const base = p.walk.len;
        defer p.walk.len = base;
        if (lines_of == null) try p.pushLinksOf(box, x, y);
        const container = if (lines_of) |b| b else box;
        try p.collect(&layers, box, container, x, y);
        p.walk.len = base;
        // In the order of their `z-index`, those alike in the order of
        // the tree.
        std.sort.insertion(Layer, layers.items(), {}, Layer.before);
        const all = layers.items();
        if (lines_of) |block| {
            for (all) |l| if (l.z < 0) try p.paintLayer(l);
            try p.inlineLayer(block, box, x, y);
        } else {
            if (box.part == .table) {
                try p.table(box, x, y);
            } else {
                try p.decorate(box, box.style, x, y, box.width, box.height, all_sides, null);
            }
            for (all) |l| if (l.z < 0) try p.paintLayer(l);
            if (box.part != .table) try p.content(box, x, y);
        }
        try p.drawOutlines(outlined);
        for (all) |l| if (l.z == 0) try p.layerAndOverlays(l, overlays_from);
        for (all) |l| if (l.z > 0) try p.layerAndOverlays(l, overlays_from);
        if (lines_of == null) try p.bars(box, x, y);
        p.links.len = mark;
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
    fn atomically(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.part == .table) return p.table(box, x, y);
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
                if (shown < o.from or shown >= o.to) continue;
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
    fn outsideSlice(p: *const Painter, x: i32, y: i32, width: i32) bool {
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
        const end = columns_mod.spreadEnd(f.box, c, top_);
        if (end <= top_) return null;
        var sp = columns_mod.spread(own, top_) orelse return null;
        const k = sp.i;
        try list.appendSlice(p.memory, own.pieces[0..k]);
        var first: ?usize = null;
        var n: u32 = 0;
        while (n < columns_mod.most_spread) : (n += 1) {
            const piece = sp.next();
            if (first == null and top_ < piece.bottom) first = list.len;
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
    fn blocks(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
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
            const opened = try p.openLinksOf(c, cx, cy);
            try p.gapRules(c, cx, cy);
            if (c.multicol) |m| try p.columns(c, m, cx, cy, .blocks) else try p.blocks(c, cx, cy);
            try p.closeLinks(opened);
        }
    }

    /// The floats inside `box` that are not inside another float, a box
    /// positioned or one painted whole, each painted whole in the order
    /// of the tree, within the clips between.
    fn floatsOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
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
    fn inlines(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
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
                const z = if (c.flags.top_layer) std.math.maxInt(i32) else if (c.flags.stacking and !c.style.layout.z_index_auto and (c.flags.positioned or isItem(c))) c.style.layout.z_index else 0;
                // Broken across the pieces of the multi-column container
                // it is in: one in each, within its band there.
                const reach: [4]i32 = if (inline_) .{ ox, oy -| rd, container.width, container.height } else .{ cx, cy -| rd, c.width, c.height };
                // One positioned absolutely by the columns' height alone
                // (`spreadOver`, since 1.55; every one since 1.62).
                var spread: List(box_mod.Piece) = .{};
                defer spread.deinit(p.memory);
                var spread_m: box_mod.Multicol = .{};
                const spread_range = if (c.out.absolutely() and !inline_ and p.multicol_depth > 0 and columns_mod.brokenBy(p.multicols[p.multicol_depth - 1].box, c)) try p.spreadOver(&spread, &spread_m, c, reach[1]) else null;
                if (spread_range orelse p.piecesOver(reach[0], reach[1], reach[2], reach[3])) |range| {
                    const f = p.multicols[p.multicol_depth - 1];
                    const m = if (spread_range != null) &spread_m else f.box.multicol.?;
                    const shown_m = p.shownThrough(f.x, f.y, p.multicol_depth - 1);
                    for (range[0]..range[1]) |k| {
                        const band = bandOf(f.box, m, k, shown_m[0], shown_m[1] +| rd) orelse continue;
                        const piece = m.pieces[k];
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
                        try p.links.append(p.memory, band);
                        const at_k = p.shownThrough(cx +| piece.dx, cy +| piece.dy, p.multicol_depth - 1);
                        const lines_at = p.shownThrough(ox +| piece.dx, oy +| piece.dy, p.multicol_depth - 1);
                        try out.append(p.memory, .{
                            .box = c,
                            .x = if (inline_) lines_at[0] else at_k[0],
                            .y = if (inline_) lines_at[1] else at_k[1],
                            .lines_of = if (inline_) container else null,
                            .chain = .{ s0, p.links.len - s0 },
                            .z = z,
                            .order = out.len,
                        });
                    }
                } else try out.append(p.memory, .{
                    .box = c,
                    .x = at[0],
                    .y = at[1],
                    .lines_of = if (inline_) container else null,
                    .chain = chain,
                    .z = z,
                    .order = out.len,
                });
                if (c.flags.stacking) continue;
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
        if (l.box.flags.stacking) {
            // What is in it is found within its chain as well - and it
            // and what is in it through its transform.
            const around = p.context_links.len;
            try p.context_links.appendSlice(p.memory, kept[0..n]);
            defer p.context_links.len = around;
            const wrapped = try p.openSplitGroups(l.box, l.x, l.y);
            const mark = p.list.len;
            const before = p.blending();
            const group = try p.openGroup(l.box, l.x, l.y, l.lines_of != null, null);
            const grouped = group != null;
            if (group) |index| try p.turnLink(l.box, l.x, l.y, index);
            try p.clipLink(l.box, l.x, l.y);
            try p.unit(l.box, l.x, l.y, l.lines_of, &.{});
            const own = p.blending();
            try p.context(l.box, l.x, l.y, l.lines_of);
            if (grouped) try p.add(.{ .kind = .ungroup, .box = l.box, .x = 0, .y = 0 });
            // Its own group bounds what blends within it, or those of
            // the inline boxes it is in.
            if (grouped or wrapped > 0) p.fx.?.blending = own else try p.isolate(l.box, l.x, l.y, mark, before, before);
            for (0..wrapped) |_| try p.add(.{ .kind = .ungroup, .box = l.box, .x = 0, .y = 0 });
        } else if (l.lines_of) |block| {
            try p.inlineLayer(block, l.box, l.x, l.y);
        } else {
            try p.atomically(l.box, l.x, l.y);
        }
        var i = n;
        while (i > 0) {
            i -= 1;
            try p.closeLink(kept[i]);
        }
    }

    /// A part painted as one, kept for finding what is at a point:
    /// within the chains of the stacking contexts it is in, then its own.
    fn unit(p: *Painter, box: *const Box, x: i32, y: i32, lines_of: ?*const Box, chain: []const Link) Error!void {
        const units = p.units orelse return;
        const links = p.unit_links.?;
        const start = links.len;
        try links.appendSlice(p.memory, p.context_links.items());
        try links.appendSlice(p.memory, chain);
        try units.append(p.memory, .{ .box = box, .x = x, .y = y, .lines_of = lines_of, .chain = .{ start, links.len - start } });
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
    fn openLinksOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!u8 {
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

    fn closeLinks(p: *Painter, opened: u8) Error!void {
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
    fn roundedClip(p: *Painter, box: *const Box, x: i32, y: i32, base: css.VisualBox) Error!?Link {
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

    fn openLink(p: *Painter, link: Link) Error!void {
        switch (link.kind) {
            .clip => try p.pushClip(link.box, link.area),
            .scroll => try p.add(.{ .kind = .scroll, .box = link.box, .x = 0, .y = 0 }),
            .fixed => try p.add(.{ .kind = .fixed, .box = link.box, .x = 0, .y = 0 }),
            .sticky => try p.add(.{ .kind = .sticky, .box = link.box, .x = 0, .y = 0 }),
            .round, .shape => try p.add(.{ .kind = .group, .box = link.box, .x = link.area.x, .y = link.area.y, .width = link.area.width, .height = link.area.height, .effect = link.effect }),
            .transform => {},
        }
    }

    fn closeLink(p: *Painter, link: Link) Error!void {
        switch (link.kind) {
            .clip => try p.popClip(link.box),
            .scroll, .fixed, .sticky => try p.add(.{ .kind = .unshift, .box = link.box, .x = 0, .y = 0 }),
            .round, .shape => try p.add(.{ .kind = .ungroup, .box = link.box, .x = 0, .y = 0 }),
            .transform => {},
        }
    }

    /// A scroll container's bars, where it shows them: each its track -
    /// its arrow buttons' ground -, then its arrows and its thumb as it
    /// is scrolled when drawn (`thumb`), in `scrollbar-color`'s or
    /// Chrome's colours (`barColours`), and the corner where the two
    /// meet; then its resizer (`grip`).
    fn bars(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        const s = box.scroll orelse return;
        if (box.flags.hidden) return;
        if (s.bar_v > 0 or s.bar_h > 0) try p.barsOf(box, x, y);
        for (p.overlays.items()) |o| if (o.box == box) return;
        try p.grip(box, s, x, y);
    }

    fn barsOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        const colours = barColours(box, p.dark);
        const track = colours.track;
        const thumb = colours.thumb;
        const places = barPlaces(box);
        if (places.v) |v| {
            try p.rect(box, x +| v.x, y +| v.y, v.width, v.height, track);
            try p.add(.{ .kind = .thumb, .box = box, .x = x +| v.x, .y = y +| v.y, .width = v.width, .height = v.height, .colour = thumb, .vertical = true });
        }
        if (places.h) |h| {
            try p.rect(box, x +| h.x, y +| h.y, h.width, h.height, track);
            try p.add(.{ .kind = .thumb, .box = box, .x = x +| h.x, .y = y +| h.y, .width = h.width, .height = h.height, .colour = thumb });
        }
        // The corner where they meet, or beside one alone its resizer's.
        if (places.corner) |c| try p.rect(box, x +| c.x, y +| c.y, c.width, c.height, track);
    }

    /// A scroll container's resizer, where its `resize` gives it one
    /// (CSS UI 4's 5.1), drawn as Blink draws its own (its
    /// `DrawPlatformResizerImage`, as Chrome draws it at one pixel to
    /// the pixel): two lines across the corner of its padding box where
    /// its bars meet - bottom right; bottom left where its vertical bar
    /// is on the left -, from 3 pixels in, 7 and 3 pixels long, of black
    /// at 60%, each with a line of white at 60% under it, to be seen on
    /// a dark ground as on a light one; whichever way it resizes. Beside
    /// one bar alone, in the corner that bar is shortened by (since
    /// 1.44, `barPlaces`).
    fn grip(p: *Painter, box: *const Box, s: *const box_mod.Scroll, x: i32, y: i32) Error!void {
        const places = barPlaces(box);
        if (!places.resizer) return;
        const c = places.corner.?;
        const u = seam.unit;
        const foot = snapped(y + c.y + c.height);
        const edge = if (s.bar_left) snapped(x + c.x) else snapped(x + c.x + c.width);
        // Each from its end at the corner's side, `up` pixels up from its
        // bottom, down a pixel for each across.
        const Line = struct { up: i32, length: i32, colour: u32 };
        const strokes = [_]Line{
            .{ .up = 9, .length = 7, .colour = 0x99000000 },
            .{ .up = 5, .length = 3, .colour = 0x99000000 },
            .{ .up = 8, .length = 6, .colour = 0x99FFFFFF },
            .{ .up = 4, .length = 2, .colour = 0x99FFFFFF },
        };
        for (strokes) |l| {
            var i: i32 = 0;
            while (i < l.length) : (i += 1) {
                const at = if (s.bar_left) edge + (2 + i) * u else edge - (3 + i) * u;
                try p.rect(box, at, foot - (l.up - i) * u, u, u, l.colour);
            }
        }
    }

    /// What follows drawn within `area`, to `popClip`.
    fn pushClip(p: *Painter, box: *const Box, area: Area) Error!void {
        try p.list.append(p.memory, .{ .kind = .clip, .box = box, .x = area.x, .y = area.y, .width = area.width, .height = area.height });
    }

    fn popClip(p: *Painter, box: *const Box) Error!void {
        try p.list.append(p.memory, .{ .kind = .unclip, .box = box, .x = 0, .y = 0 });
    }

    /// A table box (CSS 2's 17.5.1): its background and borders; then,
    /// cell by cell, the backgrounds of its column group, its column,
    /// its row group and its row behind it, and its own background and
    /// borders; the backgrounds and borders of the blocks in the cells;
    /// the collapsed borders over them all; then the rest of the cells'
    /// content (Blink's order).
    fn table(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        try p.tableBackground(box, x, y);
        try p.cellContent(box, x, y, .inlines);
    }

    /// What a table paints with the backgrounds of the blocks in the
    /// flow (`table`): its background and borders, its parts' and cells'
    /// backgrounds, the blocks' in its cells, its collapsed borders.
    fn tableBackground(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        const g = box.grid orelse return;
        if (!box.flags.anonymous and !box.flags.hidden) {
            const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
            if (g.collapsed) {
                try p.background(box, box.style, own, all_sides, own, null);
            } else {
                try p.borders(box, box.style, x, y, box.width, box.height, all_sides, own);
            }
        }
        var group = box.first;
        while (group) |gb| : (group = gb.next) {
            if (gb.part != .row_group) continue;
            const ga = Area{ .x = x +| gb.x, .y = y +| gb.y, .width = gb.width, .height = gb.height };
            var row = gb.first;
            while (row) |rb| : (row = rb.next) {
                const ra = Area{ .x = ga.x + rb.x, .y = ga.y + rb.y, .width = rb.width, .height = rb.height };
                var cell = rb.first;
                while (cell) |cb| : (cell = cb.next) {
                    if (cb.cell.gone) continue;
                    const ca = Area{ .x = ra.x + cb.x, .y = ra.y + cb.y, .width = cb.width, .height = cb.height };
                    try p.cellBackgrounds(box, g, x, y, gb, ga, rb, ra, cb, ca);
                }
            }
        }
        try p.cellContent(box, x, y, .blocks);
        // A table not shown shows none of its collapsed borders.
        if (g.collapsed and !box.flags.hidden) try p.collapsedBorders(box, g, x, y);
    }

    /// The backgrounds and borders of the blocks in a table's cells, or
    /// the rest of what is in them - without their floats, `foreground`,
    /// where the stacking context the table is painted in the phases of
    /// paints them (since 1.56) -; a cell over collapsed rows or columns
    /// cut to what is left of it.
    fn cellContent(p: *Painter, box: *const Box, x: i32, y: i32, phase: enum { blocks, inlines, foreground }) Error!void {
        var group = box.first;
        while (group) |gb| : (group = gb.next) {
            if (gb.part != .row_group) continue;
            var row = gb.first;
            while (row) |rb| : (row = rb.next) {
                var cell = rb.first;
                while (cell) |cb| : (cell = cb.next) {
                    // One positioned paints what is in it as a layer of
                    // its own.
                    if (cb.cell.gone or isLayer(cb)) continue;
                    const cx = x +| gb.x +| rb.x +| cb.x;
                    const cy = y +| gb.y +| rb.y +| cb.y;
                    if (cb.cell.clipped) try p.pushClip(cb, .{ .x = cx, .y = cy, .width = cb.width, .height = cb.height });
                    // Within its clip, scrolled where it scrolls.
                    const opened = try p.openLinksOf(cb, cx, cy);
                    switch (phase) {
                        .blocks => try p.blocks(cb, cx, cy),
                        .inlines => {
                            try p.floatsOf(cb, cx, cy);
                            try p.inlines(cb, cx, cy);
                        },
                        .foreground => try p.inlines(cb, cx, cy),
                    }
                    try p.closeLinks(opened);
                    if (phase != .blocks) try p.bars(cb, cx, cy);
                    if (cb.cell.clipped) try p.popClip(cb);
                }
            }
        }
    }

    /// What is drawn behind a cell's content: the backgrounds of its
    /// column group, column, row group and row within it, then its own
    /// background and borders. Nothing for an empty cell whose
    /// `empty-cells` hides it, borders separated.
    fn cellBackgrounds(p: *Painter, table_box: *const Box, g: *const box_mod.Grid, tx: i32, ty: i32, gb: *const Box, ga: Area, rb: *const Box, ra: Area, cell: *const Box, ca: Area) Error!void {
        _ = table_box;
        if (!g.collapsed and cell.style.layout.empty_cells == .hide and emptyCell(cell)) return;
        const c = cell.cell.column;
        if (c < g.columns) {
            if (g.column_group[c]) |cg| {
                const area = Area{ .x = tx + cg.x, .y = ty + cg.y, .width = cg.width, .height = cg.height };
                try p.behind(cg, area, ca);
                if (g.column_box[c]) |col| {
                    if (col.parent == cg) try p.behind(col, .{ .x = area.x + col.x, .y = area.y + col.y, .width = col.width, .height = col.height }, ca);
                }
            } else if (g.column_box[c]) |col| {
                try p.behind(col, .{ .x = tx + col.x, .y = ty + col.y, .width = col.width, .height = col.height }, ca);
            }
        }
        try p.behind(gb, ga, ca);
        try p.behind(rb, ra, ca);
        if (cell.flags.anonymous or cell.flags.hidden) return;
        // Its outline, over its stacking context's content (since 1.56).
        if (p.coverage == null) try p.outlineOf(cell, cell.style, ca);
        if (g.collapsed) {
            if (p.canvas_from != cell) try p.background(cell, cell.style, ca, all_sides, ca, null);
        } else {
            try p.borders(cell, cell.style, ca.x, ca.y, ca.width, ca.height, all_sides, ca);
        }
    }

    /// The background of a part of a table, `whole` its own area, drawn
    /// within a cell's.
    fn behind(p: *Painter, part: *const Box, whole: Area, cell: Area) Error!void {
        if (part.flags.anonymous or part.flags.hidden) return;
        if (!hasBackground(part.style)) return;
        try p.background(part, part.style, cell, all_sides, whole, null);
    }

    /// A box's background and its borders, as `decorate` draws them, for
    /// the parts of a table it passes over.
    fn borders(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: Area) Error!void {
        if (p.coverage != null) return;
        const own = Area{ .x = x, .y = y, .width = w, .height = h };
        if (p.canvas_from != box) try p.background(box, st, own, sides, whole, null);
        // Its border lines as any box's are drawn (since 1.55: its
        // styles, its corners rounded).
        try p.borderLines(box, st, own, sides, whole);
    }

    /// A box's `border-image` (CSS Backgrounds 3 §6), drawn in place of
    /// its borders: its picture or gradient cut in nine by
    /// `border-image-slice`, the corners and sides laid in the widths
    /// `border-image-width` gives round its border box grown by
    /// `border-image-outset`, the sides - and the middle, for `fill` -
    /// stretched, repeated, rounded or spaced as `border-image-repeat`
    /// says. A part of an inline box draws its share of the whole's
    /// (`whole`, `box-decoration-break: slice`). False where it has
    /// none, or its picture cannot be had: its borders are drawn then.
    fn borderImage(p: *Painter, box: *const Box, st: *const css.Style, own: Area, sides: [4]bool, whole: Area) Error!bool {
        const bi = &st.effects.border_image;
        // `image-set()`'s choice, at its density.
        const chosen = sources.ofImageSet(bi.source) orelse return false;
        const image = chosen.image;
        var had: ?*const pictures_mod.Picture = null;
        var g: ?*const css.Gradient = null;
        switch (image.kind) {
            .url => {
                const pictures = p.pictures orelse return false;
                const address = mem.span(image.url orelse return false);
                if (address.len == 0) return false;
                const sheet: ?[]const u8 = if (image.base) |b| mem.span(b) else null;
                had = try pictures.find(address, sheet) orelse return false;
            },
            .gradient => {
                if (p.fx == null) return false;
                g = image.gradient orelse return false;
            },
            else => return false,
        }
        // The area: the border box, all of it for a part of an inline
        // box, grown by the outsets - numbers of the border's widths, or
        // lengths.
        const b = box.border;
        var grow: [4]i32 = undefined;
        for (0..4) |i| {
            const o = bi.outset[i];
            grow[i] = if (o.length) seam.fromPx(o.value) else scaled(b[i], o.value);
        }
        const area = Area{
            .x = whole.x - grow[left],
            .y = whole.y - grow[top],
            .width = whole.width + grow[left] + grow[right],
            .height = whole.height + grow[top] + grow[bottom],
        };
        if (area.width <= 0 or area.height <= 0) return true;
        // What is drawn of it: the part's own box, grown at the sides it
        // has.
        const shown = Area{
            .x = if (sides[left]) own.x - grow[left] else own.x,
            .y = if (sides[top]) own.y - grow[top] else own.y,
            .width = own.width + (if (sides[left]) grow[left] else 0) + (if (sides[right]) grow[right] else 0),
            .height = own.height + (if (sides[top]) grow[top] else 0) + (if (sides[bottom]) grow[bottom] else 0),
        };
        // The picture's size, its natural one; a gradient's the area's.
        const as_file = st.effects.image_orientation_none;
        var size = [2]i32{ area.width, area.height };
        if (had) |h| size = pictures_mod.concrete(h.naturalAt(as_file, chosen.density / box.zoom), null, null, size);
        // The slices, in the picture's pixels (64ths), none past its side.
        var slice: [4]i32 = undefined;
        for (0..4) |i| {
            const side = if (i == top or i == bottom) size[1] else size[0];
            const s = bi.slice[i];
            const v = if (s.percent) scaled(side, s.value / 100) else seam.fromPx(s.value);
            slice[i] = std.math.clamp(v, 0, side);
        }
        // The widths: numbers of the border's, lengths, shares of the
        // area, or the slice's own size (`auto`; a gradient's too, cut
        // from it at the area's size, as the browsers cut it).
        var width: [4]i32 = undefined;
        for (0..4) |i| {
            const wi = bi.width[i];
            const side = if (i == top or i == bottom) area.height else area.width;
            width[i] = @max(0, switch (wi.kind) {
                .number => scaled(b[i], wi.number),
                .length_percentage => p.layout.length(wi.value, side),
                .auto => slice[i],
            });
        }
        // All scaled down alike where two opposite ones would overlap.
        const across_sum = width[left] + width[right];
        const down_sum = width[top] + width[bottom];
        var f: f64 = 1;
        if (across_sum > area.width) f = @min(f, @as(f64, @floatFromInt(area.width)) / @as(f64, @floatFromInt(across_sum)));
        if (down_sum > area.height) f = @min(f, @as(f64, @floatFromInt(area.height)) / @as(f64, @floatFromInt(down_sum)));
        if (f < 1) {
            for (&width) |*w| w.* = scaled(w.*, f);
        }
        // The nine parts' edges, in the area and in the picture.
        const xs = [4]i32{ area.x, area.x + width[left], area.x + area.width - width[right], area.x + area.width };
        const ys = [4]i32{ area.y, area.y + width[top], area.y + area.height - width[bottom], area.y + area.height };
        const sx = [4]i32{ 0, slice[left], size[0] - slice[right], size[0] };
        const sy = [4]i32{ 0, slice[top], size[1] - slice[bottom], size[1] };
        // How the sides' copies are scaled across them: the middle by
        // the top's and the left's, or the bottom's and the right's where
        // those have none, or not at all.
        const middle_x = factorOf(width[top], slice[top]) orelse factorOf(width[bottom], slice[bottom]) orelse 1;
        const middle_y = factorOf(width[left], slice[left]) orelse factorOf(width[right], slice[right]) orelse 1;
        var resolved: ?fx_mod.Gradient = null;
        if (g) |source| resolved = try fx_mod.resolveGradient(p.memory, p.fx.?, source, toPx(size[0]), toPx(size[1]), Lengths{ .layout = p.layout });
        for (0..3) |row| {
            for (0..3) |column| {
                if (row == 1 and column == 1 and !bi.fill) continue;
                const into = Area{ .x = xs[column], .y = ys[row], .width = xs[column + 1] - xs[column], .height = ys[row + 1] - ys[row] };
                const from = [4]i32{ sx[column], sy[row], sx[column + 1], sy[row + 1] };
                if (into.width <= 0 or into.height <= 0 or from[2] <= from[0] or from[3] <= from[1]) continue;
                const from_w: f64 = @floatFromInt(from[2] - from[0]);
                const from_h: f64 = @floatFromInt(from[3] - from[1]);
                // A copy's size before it is repeated: a corner fills its
                // part; a side keeps the slice's shape at the side's
                // width; the middle is scaled as the sides are.
                var copy_w = into.width;
                var copy_h = into.height;
                if (column == 1 and row != 1) copy_w = scaled(from[2] - from[0], @as(f64, @floatFromInt(into.height)) / from_h);
                if (row == 1 and column != 1) copy_h = scaled(from[3] - from[1], @as(f64, @floatFromInt(into.width)) / from_w);
                if (row == 1 and column == 1) {
                    copy_w = scaled(from[2] - from[0], middle_x);
                    copy_h = scaled(from[3] - from[1], middle_y);
                }
                const across = if (column == 1) laidAlong(bi.repeat[0], into.x, into.width, copy_w) else Laid{ .start = into.x, .size = into.width };
                const down = if (row == 1) laidAlong(bi.repeat[1], into.y, into.height, copy_h) else Laid{ .start = into.y, .size = into.height };
                if (across.size <= 0 or down.size <= 0) continue;
                const clip = into.meet(shown) orelse continue;
                if (had) |h| {
                    const w: f32 = @floatFromInt(size[0]);
                    const ht: f32 = @floatFromInt(size[1]);
                    try p.add(.{
                        .kind = .tiles,
                        .box = box,
                        .x = clip.x,
                        .y = clip.y,
                        .width = clip.width,
                        .height = clip.height,
                        .picture = if (p.pictures) |pictures| pictures.in(h, size[0], size[1]) else h.handle,
                        .smooth = smoothOf(st),
                        .turn = h.turnAs(as_file),
                        .tile = .{ .x = across.start, .y = down.start, .width = across.size, .height = down.size, .step_x = across.step, .step_y = down.step },
                        .source = .{ @as(f32, @floatFromInt(from[0])) / w, @as(f32, @floatFromInt(from[1])) / ht, @as(f32, @floatFromInt(from[2])) / w, @as(f32, @floatFromInt(from[3])) / ht },
                    });
                } else if (resolved) |made| {
                    const l = fx_mod.pixels(clip.x);
                    const t = fx_mod.pixels(clip.y);
                    const r = fx_mod.pixels(clip.x + clip.width);
                    const bt = fx_mod.pixels(clip.y + clip.height);
                    if (r <= l or bt <= t) continue;
                    const index = try p.fx.?.add(p.memory, .{ .tiles = .{
                        .gradient = made,
                        .x = toPx(across.start) - @as(f32, @floatFromInt(l)),
                        .y = toPx(down.start) - @as(f32, @floatFromInt(t)),
                        .width = toPx(across.size),
                        .height = toPx(down.size),
                        .step_x = toPx(across.step),
                        .step_y = toPx(down.step),
                        .source = .{ toPx(from[0]), toPx(from[1]), toPx(from[2]), toPx(from[3]) },
                    } });
                    try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (r - l) * seam.unit, .height = (bt - t) * seam.unit, .effect = index });
                }
            }
        }
        return true;
    }

    /// A table's collapsed borders (CSS 2's 17.6.2), each edge on its
    /// line of the grid in bands across it as Blink draws the top side of
    /// a border where it runs across and the left side where it runs down
    /// (`sideRule`), as Blink paints them (since 1.55): over the square
    /// the edges that meet at a joint make there where none of them beats
    /// it - wider, of a style that wins, or from a box that came first as
    /// they were collapsed (`Border.order`) -, else up to that square; in
    /// the order Blink paints them.
    ///
    /// A table the columns break between two rows (`columns.zig`) is
    /// painted in its pieces, as Chrome 158 paints a table's fragments
    /// (Blink's `TablePainter::PaintCollapsedBorders`; since 1.57): the
    /// edge across where it breaks drawn twice, its half above its line
    /// at the foot of the piece above and its half below at the top of
    /// the piece below - each a pixel at least -, the edges down each
    /// piece's rows ending there, no edge beyond the break meeting them.
    fn collapsedBorders(p: *Painter, box: *const Box, g: *const box_mod.Grid, x: i32, y: i32) Error!void {
        const cols = g.columns;
        const rows = g.rows;
        if (cols == 0 or rows == 0) return;
        if (g.across.len != (rows + 1) * cols or g.down.len != rows * (cols + 1)) return;
        var grid_lines = GridLines.of(box, g);
        // In the order Blink paints them: row by row, each
        // column's edge down before its edge across, the row's last edge
        // down after them; the edges across the table's foot last - in
        // that order already, not sorted, nothing held for it as a page
        // is painted. Piece by piece where the columns break it.
        var first: u32 = 0;
        while (first < rows) {
            var end: u32 = first + 1;
            while (end < rows and !grid_lines.parted(end)) end += 1;
            grid_lines.start = first;
            grid_lines.end = end;
            var r = first;
            while (r <= end) : (r += 1) {
                for (0..cols + 1) |c| {
                    if (r < end) try p.collapsedDown(box, g, grid_lines, r, @intCast(c), x, y);
                    if (c < cols) try p.collapsedAcross(box, g, grid_lines, r, @intCast(c), x, y);
                }
            }
            first = end;
        }
    }

    /// A table's collapsed edge across on line `r`, in column `c`
    /// (`collapsedBorders`).
    fn collapsedAcross(p: *Painter, box: *const Box, g: *const box_mod.Grid, grid_lines: GridLines, r: u32, c: u32, x: i32, y: i32) Error!void {
        const e = g.across[r * g.columns + c];
        if (e.width <= 0) return;
        const ly = grid_lines.y(r);
        const ends = [2]u32{ c, c + 1 };
        var span: [2]i32 = undefined;
        for (ends, &span) |at, *v| v.* = grid_lines.x(at);
        // Its ends, left and right.
        const low: usize = if (span[0] <= span[1]) 0 else 1;
        const j0 = grid_lines.joint(g, r, ends[low]);
        const j1 = grid_lines.joint(g, r, ends[1 - low]);
        const x0 = if (grid_lines.covers(r, ends[low], e)) j0.x0 else j0.x1;
        const x1 = if (grid_lines.covers(r, ends[1 - low], e)) j1.x1 else j1.x0;
        if (x1 <= x0) return;
        // Where a break parts it, its half on this side of its line, as
        // Blink snaps that to the pixels: from the pixel its start
        // rounds to, as many as its end rounds to past it, one at least
        // (`SnapSizeToPixel`).
        const side = grid_lines.boundary(r);
        if (side == .hidden) return;
        if (side != .none) {
            const u = seam.unit;
            const half = @divTrunc(e.width, 2);
            const from = if (side == .start) y +| ly else y +| ly -| half;
            const at = snapped(from);
            const frac = from -| @divFloor(from, u) *| u;
            const size = @max(u, snapped(frac +| half) -| snapped(frac));
            return p.sideRule(box, x +| x0, at, x1 -| x0, size, e.colour, ruleStroke(e.style), false);
        }
        try p.sideRule(box, x +| x0, y +| ly -| grid_lines.beforeY(e.width), x1 -| x0, e.width, e.colour, ruleStroke(e.style), false);
    }

    /// A table's collapsed edge down on line `c`, in row `r`
    /// (`collapsedBorders`).
    fn collapsedDown(p: *Painter, box: *const Box, g: *const box_mod.Grid, grid_lines: GridLines, r: u32, c: u32, x: i32, y: i32) Error!void {
        const e = g.down[r * (g.columns + 1) + c];
        if (e.width <= 0) return;
        const lx = grid_lines.x(c);
        const ends = [2]u32{ r, r + 1 };
        var span: [2]i32 = undefined;
        for (ends, &span) |at, *v| v.* = grid_lines.y(at);
        const low: usize = if (span[0] <= span[1]) 0 else 1;
        const j0 = grid_lines.joint(g, ends[low], c);
        const j1 = grid_lines.joint(g, ends[1 - low], c);
        const y0 = if (grid_lines.covers(ends[low], c, e)) j0.y0 else j0.y1;
        const y1 = if (grid_lines.covers(ends[1 - low], c, e)) j1.y1 else j1.y0;
        if (y1 <= y0) return;
        try p.sideRule(box, x +| lx -| grid_lines.beforeX(e.width), y +| y0, e.width, y1 -| y0, e.colour, ruleStroke(e.style), true);
    }

    /// A replaced box's content: its picture, in its content box -
    /// sized and placed there by `object-fit` and `object-position`
    /// (CSS Images 3 §5.5, §5.6), and cut off where `overflow` says,
    /// at the content box as the system's sheet has it; within the
    /// content box's rounded corners where it has them (CSS Backgrounds
    /// 3 §5.3).
    fn replacedContent(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.field != .none) return p.fieldWidget(box, x, y);
        // An `<svg>` that holds drawn `<foreignObject>`s: those whether
        // it is hidden or not, each as its own `visibility` says.
        if (box.svg_items.len > 0) return p.svgItems(box, x, y);
        if (box.flags.hidden) return;
        if (box.node) |node| if (media_mod.isMedia(node)) if (p.media) |ms| if (ms.of(node)) |player| {
            return p.mediaContent(box, node, player, x, y);
        };
        const shown = box.picture orelse return p.unshown(box, x, y);
        return p.pictureIn(box, shown, x, y);
    }

    /// The most groups of an `<svg>`'s elements in each other
    /// (`box_mod.SvgItem.open`) drawn as groups; past them, as none.
    const most_svg_groups = 32;

    /// What an `<svg>` that holds drawn `<foreignObject>`s draws, its
    /// border box at (`x`, `y`), one after the other in SVG's order
    /// (`Box.svg_items`, since 1.59), as Chrome 158 paints them: each
    /// stretch of its graphics where and as its picture is drawn
    /// (`pictureIn`) - not where the svg is hidden -, each
    /// foreignObject over what is before it (`foreignOf`), and around
    /// them the group effects of the elements that hold them -
    /// `opacity`, `mix-blend-mode`, `isolation` -, each a group as a
    /// box's is: laid down as one, what blends in it blending with what
    /// it holds alone.
    fn svgItems(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        // The groups open, the innermost last: how far blending had come
        // in each as it was opened, null where none was.
        var open: [most_svg_groups]?u32 = undefined;
        var depth: usize = 0;
        var past: usize = 0;
        for (box.svg_items) |item| switch (item) {
            .slice => |shown| if (!box.flags.hidden) try p.pictureIn(box, shown, x, y),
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
    fn openSvgGroup(p: *Painter, box: *const Box, g: box_mod.SvgGroup, x: i32, y: i32) Error!?u32 {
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
    fn svgFiltersOf(p: *Painter, store: *fx_mod.Store, svg: *const Box, g: box_mod.SvgGroup, ox: i32, oy: i32) Error![2]u32 {
        const st = g.style;
        const list = (st.box.filters orelse return .{ 0, 0 })[0..st.box.filter_count];
        const fo = g.foreign orelse return .{ 0, 0 };
        const f = fo.foreign orelse return .{ 0, 0 };
        const root = svg.node orelse return .{ 0, 0 };
        const fo_node = fo.node orelse return .{ 0, 0 };
        const content_size = [2]f32{ toPx(svg.contentWidth()), toPx(svg.contentHeight()) };
        const user = svg_space.userSpace(root, f.chain, g.depth, fo_node, st, content_size, svg.zoom);
        const at = [2]f32{ toPx(ox), toPx(oy) };
        const matrix = vector.Matrix.translate(at[0], at[1]).then(user.matrix);
        // What of the region can show: the content box, where the svg
        // cuts off what it draws.
        const o = box_mod.usedOverflow(svg.style.box.overflow_x, svg.style.box.overflow_y);
        const shown: ?[4]f32 = if (o[0] != .visible and o[1] != .visible) .{ at[0], at[1], content_size[0], content_size[1] } else null;
        const scale = @sqrt(@abs(matrix.a * matrix.d - matrix.b * matrix.c));
        const top_node = inline_svg.topOf(root);
        const start: u32 = @intCast(store.filters.len);
        for (list) |one| {
            if (one.kind == .url) {
                const filter = svg_filter.filterNamed(p.svg_ids, top_node, one.url) orelse {
                    store.filters.len = start;
                    return .{ 0, 0 };
                };
                var made = try svg_filter.build(p.memory, store, filter, .{
                    .space = matrix,
                    .viewport = user.viewport,
                    .box = if (g.foreign_object) user.box else null,
                    .colour = st.text.color.argb,
                    .styles = g.styled,
                });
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
    fn closeSvgGroup(p: *Painter, box: *const Box, own: ?u32) Error!void {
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
    noinline fn foreignViewShape(p: *Painter, box: *const Box, so: css.ShapeOutside, x: i32, y: i32) ?*shape_mod.Shape {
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
    noinline fn foreignViewBox(box: *const Box) ?Area {
        const f = box.foreign orelse return null;
        const root = f.svg.node orelse return null;
        const node = box.node orelse return null;
        const size = [2]f32{ toPx(f.svg.contentWidth()), toPx(f.svg.contentHeight()) };
        const user = svg_space.userSpace(root, f.chain, f.chain.len, node, box.style, size, f.svg.zoom);
        const own = user.box orelse return null;
        return .{ .x = unitsOf(-own[0]), .y = unitsOf(-own[1]), .width = unitsOf(user.viewport[0]), .height = unitsOf(user.viewport[1]) };
    }

    /// A rectangle - x, y, width, height - cut to another; of no size
    /// where they do not meet.
    fn cutTo(r: [4]f32, to: [4]f32) [4]f32 {
        const x0 = @max(r[0], to[0]);
        const y0 = @max(r[1], to[1]);
        const x1 = @min(r[0] + r[2], to[0] + to[2]);
        const y1 = @min(r[1] + r[3], to[1] + to[3]);
        return .{ x0, y0, @max(x1 - x0, 0), @max(y1 - y0, 0) };
    }

    /// The most nested `<svg>` viewports a drawn `<foreignObject>` is cut
    /// off at; past them, at no more.
    const most_foreign_clips = 16;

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
    fn foreignOf(p: *Painter, svg: *const Box, fo: *const Box, x: i32, y: i32) Error!void {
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
    fn viewportLink(p: *Painter, svg: *const Box, c: box_mod.SvgClip, cx: i32, cy: i32) Error!?Link {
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
    fn pictureIn(p: *Painter, box: *const Box, shown: *const pictures_mod.Picture, x: i32, y: i32) Error!void {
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
        const nw = n.width;
        const nh = n.height;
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
        const px = cx +| p.layout.length(e.object_position.x, w -| size[0]);
        const py = cy +| p.layout.length(e.object_position.y, h -| size[1]);
        const o = box_mod.usedOverflow(st.box.overflow_x, st.box.overflow_y);
        const beyond = px < cx or py < cy or px +| size[0] > cx +| w or py +| size[1] > cy +| h;
        // Cut off where it reaches past what `overflow` lets it.
        var clipped = false;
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
        }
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
        });
        if (rounded) try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
        if (clipped) try p.popClip(box);
    }

    /// A `<video>`'s or an `<audio>`'s content (row 21, since 1.58): a
    /// video's poster or film's picture as `pictureIn` places it - grey
    /// where it has controls and neither (`media.defaultPoster`) -, its
    /// cues, and its controls over them.
    fn mediaContent(p: *Painter, box: *const Box, node: *const tree.Node, player: *media_mod.Player, x: i32, y: i32) Error!void {
        const w = box.contentWidth();
        const h = box.contentHeight();
        const cx = x +| box.border[left] +| box.padding[left];
        const cy = y +| box.border[top] +| box.padding[top];
        player.content = .{ cx, cy, w, h };
        if (player.pip) {
            try p.pipInterstitial(box, player, cx, cy, w, h);
        } else if (box.picture) |shown| {
            try p.pictureIn(box, shown, x, y);
        } else if (media_mod.defaultPoster(player, node) and w > 0 and h > 0) {
            try p.add(.{ .kind = .rect, .box = box, .x = cx, .y = cy, .width = w, .height = h, .colour = 0xFF333333 });
        }
        // Its cues over the picture, under the controls - under the
        // interstitial of one in picture in picture, which hides them.
        if (p.cues) |c| {
            const cues = try c.laidOut(node, player, box.style, w, h);
            if (!player.pip) try p.cueBoxes(box, cues, cx, cy, w, h);
        }
        if (media_mod.hasControls(node)) try p.mediaControls(box, player, cx, cy, w, h);
    }

    /// A video in picture in picture (since 1.65), its content box at
    /// (`cx`, `cy`), `w` by `h`, as Chrome 159 draws its interstitial:
    /// black; over it its poster stretched over the box - or, where it
    /// names none, the grey line Blink draws round a picture it has not
    /// got - grey, blurred 5 pixels and at 40% (`grayscale(100%)
    /// blur(5px) opacity(40%)`), cut to the box; and "Playing in
    /// picture-in-picture" at its top left, white at 0.8, wrapped after
    /// a space or a hyphen within its margins (`controls.pip_message`).
    fn pipInterstitial(p: *Painter, box: *const Box, player: *const media_mod.Player, cx: i32, cy: i32, w: i32, h: i32) Error!void {
        if (w <= 0 or h <= 0) return;
        try p.add(.{ .kind = .rect, .box = box, .x = cx, .y = cy, .width = w, .height = h, .colour = 0xFF000000 });
        if (p.fx) |store| {
            try p.pushClip(box, .{ .x = cx, .y = cy, .width = w, .height = h });
            const start: u32 = @intCast(store.filters.len);
            try store.filters.append(p.memory, .{ .kind = .grayscale, .amount = 1 });
            try store.filters.append(p.memory, .{ .kind = .blur, .deviation = 5 });
            try store.filters.append(p.memory, .{ .kind = .opacity, .amount = 0.4 });
            const index = try store.add(p.memory, .{ .group = .{ .filters = .{ start, 3 } } });
            try p.add(.{ .kind = .group, .box = box, .x = fx_mod.pixels(cx) * seam.unit, .y = fx_mod.pixels(cy) * seam.unit, .width = w, .height = h, .effect = index });
            if (player.backdrop) |poster| {
                try p.add(.{ .kind = .picture, .box = box, .x = cx, .y = cy, .width = w, .height = h, .picture = if (p.pictures) |pictures| pictures.in(poster, w, h) else poster.handle });
            } else {
                const x0 = snappedSat(cx);
                const y0 = snappedSat(cy);
                const cw = snappedSat(cx +| w) -| x0;
                const ch = snappedSat(cy +| h) -| y0;
                const one = seam.unit;
                if (cw > 2 * one and ch > 2 * one) {
                    const edges = [4]Area{
                        .{ .x = x0, .y = y0, .width = cw, .height = one },
                        .{ .x = x0, .y = y0 +| ch -| one, .width = cw, .height = one },
                        .{ .x = x0, .y = y0 +| one, .width = one, .height = ch -| 2 * one },
                        .{ .x = x0 +| cw -| one, .y = y0 +| one, .width = one, .height = ch -| 2 * one },
                    };
                    for (edges) |a| try p.add(.{ .kind = .rect, .box = box, .x = a.x, .y = a.y, .width = a.width, .height = a.height, .colour = 0xFFC0C0C0 });
                }
            }
            try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
            try p.popClip(box);
        }
        // The message, at its size for the box's width.
        const px_unit: f32 = @floatFromInt(seam.unit);
        const wp = @as(f32, @floatFromInt(w)) / px_unit;
        const look = controls.pipMessage(wp);
        const face = try p.layout.face(look.font);
        const asc = @as(f32, @floatFromInt(face.metrics.ascent)) / px_unit;
        const desc = @as(f32, @floatFromInt(face.metrics.descent)) / px_unit;
        const room = @max(0, wp - 2 * look.margin[0]);
        const ox = @as(f32, @floatFromInt(cx)) / px_unit + look.margin[0];
        var top_y = @as(f32, @floatFromInt(cy)) / px_unit + look.margin[1];
        const text = controls.pip_message;
        var at: usize = 0;
        while (at < text.len) {
            // As many pieces - each up to a space or a hyphen and after
            // it - as fit, one at least.
            var end = at;
            var fits = at;
            while (end < text.len) {
                var next = end;
                while (next < text.len and text[next] != ' ' and text[next] != '-') next += 1;
                if (next < text.len) next += 1;
                const shown = std.mem.trimEnd(u8, text[at..next], " ");
                const width = @as(f32, @floatFromInt(p.layout.fonts.width(face.font, shown, .{}))) / px_unit;
                if (fits > at and width > room) break;
                fits = next;
                end = next;
            }
            const line_text = std.mem.trimEnd(u8, text[at..fits], " ");
            const line_width = @as(f32, @floatFromInt(p.layout.fonts.width(face.font, line_text, .{}))) / px_unit;
            try p.mediaText(box, face, line_text, ox, top_y + (look.line - (asc + desc)) / 2 + asc, line_width + 1, 0xCCFFFFFF);
            top_y += look.line;
            at = fits;
        }
    }

    /// A video's cues laid out (`cues.zig`), cut off at its content box
    /// at (`cx`, `cy`), `w` by `h`: each display box painted whole, as
    /// Chrome paints a box positioned absolutely in it.
    fn cueBoxes(p: *Painter, box: *const Box, shown: []const cues_mod.Shown, cx: i32, cy: i32, w: i32, h: i32) Error!void {
        if (shown.len == 0) return;
        try p.pushClip(box, .{ .x = cx, .y = cy, .width = w, .height = h });
        for (shown) |s| try p.context(s.box, cx +| s.x, cy +| s.y, null);
        try p.popClip(box);
    }

    /// A media element's controls as Chrome 158 draws them
    /// (`controls.zig`): in its content box at (`cx`, `cy`), `w` by `h`,
    /// as opaque as they are at the page's time; the part under the
    /// pointer and the volume slider open as Chrome 159 draws them (since
    /// 1.62).
    fn mediaControls(p: *Painter, box: *const Box, player: *media_mod.Player, cx: i32, cy: i32, w: i32, h: i32) Error!void {
        if (w <= 0 or h <= 0) return;
        const px_unit: f32 = @floatFromInt(seam.unit);
        const wp = @as(f32, @floatFromInt(w)) / px_unit;
        const hp = @as(f32, @floatFromInt(h)) / px_unit;
        const ox = @as(f32, @floatFromInt(cx)) / px_unit;
        const oy = @as(f32, @floatFromInt(cy)) / px_unit;
        var look = player.look(wp, hp);
        const ms = p.media.?;
        const face = try p.layout.face(&controls.time_font);
        // The time played, and the length after a slash.
        const current = controls.formatTime(player.time, player.textRoom(ms.paints, 0));
        var duration: []const u8 = "";
        if (controls.showsDuration(look)) {
            const room = player.textRoom(ms.paints, 1);
            room[0] = '/';
            room[1] = ' ';
            duration = room[0 .. 2 + controls.formatTime(look.duration, room[2..]).len];
        }
        const cw = @as(f32, @floatFromInt(p.layout.fonts.width(face.font, current, .{}))) / px_unit;
        const dw = if (duration.len > 0) @as(f32, @floatFromInt(p.layout.fonts.width(face.font, duration, .{}))) / px_unit else 0;
        // The length alone: what its text wraps to where an open volume
        // slider squeezes it.
        const length = if (duration.len > 2) duration[2..] else duration;
        const lw = if (length.len > 0) @as(f32, @floatFromInt(p.layout.fonts.width(face.font, length, .{}))) / px_unit else 0;
        player.widths = .{ cw, dw, lw };
        look.length_width = lw;
        player.drawn_second = @intFromFloat(@floor(@max(0, @min(player.time, 3.6e9))));
        const bar = controls.layout(look, cw, dw);
        // The parts an open slider pushes past the box's edge cut there.
        const beyond = if (bar.overflow) |r| r.x + r.width > wp + 0.01 else false;
        if (beyond) try p.pushClip(box, .{ .x = cx, .y = cy, .width = w, .height = h });
        const scheme = box.style.text.color_scheme;
        const dark = scheme.dark and (!scheme.light or p.dark);
        const o = player.opacity(p.time);
        const panel = o[0];
        const parts = o[1];
        // A video's: its gradient, white icons and text; an audio's: its
        // pill, black ones (white in the dark).
        const ink: u32 = if (look.audio and !dark) 0xFF000000 else 0xFFFFFFFF;
        if (bar.gradient) |g| if (panel > 0) {
            const top_row = hp - controls.gradient_height;
            var row: f32 = @max(0, @floor(top_row));
            while (row < hp) : (row += 1) {
                const t = (row - top_row + 0.5) / controls.gradient_height;
                const a = gradientAlpha(t) * panel;
                if (a <= 0) continue;
                _ = g;
                try p.add(.{ .kind = .rect, .box = box, .x = cx, .y = cy +| seam.fromPx(row), .width = w, .height = seam.unit, .colour = fadedPen(0xFF000000, a) });
            }
        };
        if (bar.pill) |pill| {
            const ground: u32 = if (dark) 0xE63B3B3B else 0xFFF1F3F4;
            try p.mediaRound(box, ox + pill.x, oy + pill.y, pill.width, pill.height, pill.height / 2, ground);
        }
        if (parts > 0) {
            const off: f32 = 0.3;
            const ready = look.source == .ready;
            const on: f32 = if (look.source == .none) off else 1;
            const icon_size: f32 = 20;
            // Under the pointer (Chrome 159): a circle behind a button
            // that does something - a video's 36 across in the middle of
            // its 48, an audio's its whole 32 -, and the open volume
            // slider's pill under it and the mute button, as dark.
            const hover_ground: u32 = if (look.audio) 0x0F202124 else 0xB5202124;
            const hovered: ?controls.Rect = if (!controls.enabled(look, look.hover)) null else switch (look.hover) {
                .play => bar.play,
                .fullscreen => bar.fullscreen,
                .overflow => bar.overflow,
                else => null,
            };
            if (hovered) |r| {
                const inset: f32 = if (look.audio) 0 else 6;
                try p.mediaRound(box, ox + r.x + inset, oy + r.y + inset, r.width - 2 * inset, r.height - 2 * inset, (r.height - 2 * inset) / 2, fadedPen(hover_ground, parts));
            }
            if (bar.volume_ground) |g| try p.mediaRound(box, ox + g.x, oy + g.y, g.width, g.height, g.height / 2, fadedPen(hover_ground, parts));
            if (bar.play) |r| try p.mediaIcon(box, if (look.playing) controls.icons.pause else controls.icons.play, ox + r.x + (r.width - icon_size) / 2, oy + r.y + (r.height - icon_size) / 2, icon_size, fadedPen(ink, parts * on));
            // Muted, or the volume at 0: the speaker crossed out.
            if (bar.mute) |r| try p.mediaIcon(box, if (look.muted or look.volume <= 0) controls.icons.volume_off else controls.icons.volume_up, ox + r.x + (r.width - icon_size) / 2, oy + r.y + (r.height - icon_size) / 2, icon_size, fadedPen(ink, parts * (if (controls.muteEnabled(look)) @as(f32, 1) else off)));
            if (bar.fullscreen) |r| try p.mediaIcon(box, controls.icons.fullscreen, ox + r.x + (r.width - icon_size) / 2, oy + r.y + (r.height - icon_size) / 2, icon_size, fadedPen(ink, parts * (if (ready) @as(f32, 1) else off)));
            if (bar.overflow) |r| try p.mediaIcon(box, controls.icons.menu, ox + r.x + (r.width - icon_size) / 2, oy + r.y + (r.height - icon_size) / 2, icon_size, fadedPen(ink, parts * on));
            // The times, on the panel's middle line (a video's 48 high,
            // an audio's 16).
            const text_ink: u32 = if (look.audio) (if (dark) 0xDEFFFFFF else 0xDE000000) else 0xFFFFFFFF;
            const m = face.metrics;
            const asc = @as(f32, @floatFromInt(m.ascent)) / px_unit;
            const desc = @as(f32, @floatFromInt(m.descent)) / px_unit;
            if (bar.current) |r| try p.mediaText(box, face, current, ox + r.x, oy + r.y + (r.height - (asc + desc)) / 2 + asc, r.width, fadedPen(text_ink, parts));
            // Squeezed by an open slider, the length's text is wrapped:
            // its last line, the length alone, shown.
            if (bar.duration) |r| try p.mediaText(box, face, if (bar.duration_cut) length else duration, ox + r.x, oy + r.y + (r.height - (asc + desc)) / 2 + asc, r.width, fadedPen(text_ink, parts));
            // The timeline: its track - a video's with a shadow under
            // it -, what is had of the film over it, and what is played;
            // its thumb where the pointer is over it.
            const video = !look.audio;
            const track: u32 = if (video) 0x4DFFFFFF else if (dark) 0x33FFFFFF else 0x33000000;
            const had: u32 = if (video) 0x8AFFFFFF else if (dark) 0x8AFFFFFF else 0x8A000000;
            const played: u32 = if (video) 0xFFFFFFFF else if (dark) 0xDEFFFFFF else 0xDE000000;
            if (bar.track) |t| if (t.width > 0) {
                if (video) try p.mediaShadow(box, ox + t.x, oy + t.y, t.width, t.height, 2, 0, 2, 10, fadedPen(0x80000000, parts));
                try p.mediaRound(box, ox + t.x, oy + t.y, t.width, t.height, 2, fadedPen(track, parts));
                if (ready) try p.mediaRound(box, ox + t.x, oy + t.y, t.width, t.height, 2, fadedPen(had, parts));
                const d = look.duration;
                if (ready and std.math.isFinite(d) and d > 0) {
                    const share: f32 = @floatCast(std.math.clamp(look.time / d, 0, 1));
                    const pw = share * t.width;
                    if (pw > 0) try p.mediaRound(box, ox + t.x, oy + t.y, pw, t.height, @min(t.height / 2, pw / 2), fadedPen(played, parts));
                }
                if (look.hover == .timeline) if (controls.timelineThumb(bar, look)) |r| try p.mediaThumb(box, ox + r.x, oy + r.y, look.audio, dark, parts);
            };
            // The volume slider, open: its track, the volume over it -
            // as a timeline's had part is drawn -, its thumb where the
            // pointer is on it.
            if (bar.volume_track) |t| {
                if (video) try p.mediaShadow(box, ox + t.x, oy + t.y, t.width, t.height, 2, 0, 2, 10, fadedPen(0x80000000, parts));
                try p.mediaRound(box, ox + t.x, oy + t.y, t.width, t.height, 2, fadedPen(track, parts));
                const vw = std.math.clamp(look.volume, 0, 1) * t.width;
                if (vw > 0) try p.mediaRound(box, ox + t.x, oy + t.y, vw, t.height, @min(t.height / 2, vw / 2), fadedPen(had, parts));
                if (look.hover == .volume) if (controls.volumeThumb(bar, look)) |r| try p.mediaThumb(box, ox + r.x, oy + r.y, look.audio, dark, parts);
            }
        }
        if (beyond) try p.popClip(box);
        if (player.menu != .closed) try p.mediaMenu(box, player, ox, oy, wp, hp, dark);
    }

    /// A thumb of the timeline or the volume slider at (`x`, `y`), 12
    /// across: a video's white; an audio's black at 0.87 - white in the
    /// dark - glowing white - black - 10 pixels around (Chrome 159's
    /// `box-shadow: 0 0 10px`; since 1.62).
    fn mediaThumb(p: *Painter, box: *const Box, x: f32, y: f32, audio: bool, dark: bool, parts: f32) Error!void {
        const size = controls.thumb_size;
        if (audio) {
            try p.mediaShadow(box, x, y, size, size, size / 2, 0, 0, 10, fadedPen(if (dark) 0xFF000000 else 0xFFFFFFFF, parts));
            try p.mediaRound(box, x, y, size, size, size / 2, fadedPen(if (dark) 0xDEFFFFFF else 0xDE000000, parts));
        } else {
            try p.mediaRound(box, x, y, size, size, size / 2, fadedPen(0xFFFFFFFF, parts));
        }
    }

    /// The shadow of a rounded rectangle in the page's pixels, as
    /// `box-shadow` draws it - outside the rectangle alone -: moved by
    /// (`dx`, `dy`), blurred by `blur` (since 1.62).
    fn mediaShadow(p: *Painter, box: *const Box, x: f32, y: f32, w: f32, h: f32, r: f32, dx: f32, dy: f32, blur: f32, pen: u32) Error!void {
        const store = p.fx orelse return;
        if (w <= 0 or h <= 0 or pen >> 24 == 0) return;
        const reach = fx_mod.blurReach(blur) + 1;
        const l: i32 = @intFromFloat(@floor(@min(x, x + dx) - reach));
        const t: i32 = @intFromFloat(@floor(@min(y, y + dy) - reach));
        const rr: i32 = @intFromFloat(@ceil(@max(x + w, x + w + dx) + reach));
        const b: i32 = @intFromFloat(@ceil(@max(y + h, y + h + dy) + reach));
        const c = @min(r, @min(w, h) / 2);
        const shape = fx_mod.Round{ .x = x - @as(f32, @floatFromInt(l)), .y = y - @as(f32, @floatFromInt(t)), .width = w, .height = h, .radii = .{ .{ c, c }, .{ c, c }, .{ c, c }, .{ c, c } } };
        const index = try store.add(p.memory, .{ .shadow = .{ .box = shape, .inset = false, .x = dx, .y = dy, .blur = blur, .spread = 0, .colour = pen } });
        try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (rr - l) * seam.unit, .height = (b - t) * seam.unit, .effect = index, .ink = true });
    }

    /// The overflow menu open over a media element's controls, or a list
    /// it opened, as Chrome 159 draws them (since 1.64): on a ground with
    /// Chrome's shadow, cut to it where it scrolls - its scroll bar at its
    /// right -; the row with the focus marked (`Player.menu_row`). The
    /// menu's rows an icon 24 square and their names, the Captions row
    /// the track shown under its own; a list's header a back arrow and
    /// "Options", the Caption settings row a gear, its name and an arrow
    /// out of a box over a line, the items their names and the one chosen
    /// a check.
    fn mediaMenu(p: *Painter, box: *const Box, player: *const media_mod.Player, ox: f32, oy: f32, wp: f32, hp: f32, dark: bool) Error!void {
        const open = media_mod.openOf(player, wp, hp) orelse return;
        const m = open.menu;
        const rows = open.rows;
        const ground: u32 = if (dark) 0xFF3B3B3B else 0xFFFFFFFF;
        const text: u32 = if (dark) 0xDEFFFFFF else 0xDE000000;
        const quiet: u32 = if (dark) 0x8AFFFFFF else 0x8A000000;
        const ink: u32 = if (dark) 0xFFFFFFFF else 0xFF000000;
        const divider: u32 = if (dark) 0x1FFFFFFF else 0x1F000000;
        const mx = ox + m.x;
        const my = oy + m.y;
        // `box-shadow: rgba(0, 0, 0, 0.4) 0 1px 9px`.
        try p.mediaShadow(box, mx, my, m.width, m.height, 2, 0, 1, 9, 0x66000000);
        try p.mediaRound(box, mx, my, m.width, m.height, 2, ground);
        const scrolls = m.scrolls();
        if (scrolls) try p.pushClip(box, .{ .x = seam.fromPx(mx), .y = seam.fromPx(my), .width = seam.fromPx(m.width), .height = seam.fromPx(m.height) });
        const face = try p.layout.face(&controls.menu_font);
        const px_unit: f32 = @floatFromInt(seam.unit);
        const asc = @as(f32, @floatFromInt(face.metrics.ascent)) / px_unit;
        const desc = @as(f32, @floatFromInt(face.metrics.descent)) / px_unit;
        const line_height = @as(f32, @floatFromInt(face.metrics.normalLineHeight())) / px_unit;
        const rw = m.rowsWidth();
        var i: u32 = 0;
        while (i < rows.count) : (i += 1) {
            const rh = rows.height(i);
            const from = rows.top(i) - m.scroll;
            if (from + rh <= 0 or from >= m.height) continue;
            const ry = my + from;
            if (i == player.menu_row) try p.mediaRound(box, mx, ry, rw, rh, 0, if (dark) 0xFF545454 else 0xFFE0E0E0);
            // The row with the focus from a key in Chrome's border of its
            // text's colour, what it holds moved in by it (since 1.66).
            const keyed = rows.keyed == i;
            const kb: f32 = if (keyed) media_mod.keyed_border else 0;
            if (keyed) {
                try p.mediaRound(box, mx, ry, rw, kb, 0, text);
                try p.mediaRound(box, mx, ry + rh - kb, rw, kb, 0, text);
                try p.mediaRound(box, mx, ry + kb, kb, rh - 2 * kb, 0, text);
                try p.mediaRound(box, mx + rw - kb, ry + kb, kb, rh - 2 * kb, 0, text);
            }
            const row_x = mx + kb;
            const row_w = rw - 2 * kb;
            const base = ry + (rh - (asc + desc)) / 2 + asc;
            switch (player.menu) {
                .closed => {},
                .main => {
                    const row = rows.main[i];
                    const icon: []const u8 = switch (row) {
                        .play => if (player.paused) controls.icons.play else controls.icons.pause,
                        .fullscreen => controls.icons.fullscreen,
                        .download => controls.icons.download,
                        .mute => if (player.muted) controls.icons.volume_off else controls.icons.volume_up,
                        .captions => controls.icons.closed_caption,
                        .speed => controls.icons.playback_speed,
                        .picture => controls.icons.picture_in_picture,
                    };
                    if (row == .picture and player.pip) {
                        // Chrome 159's own icon for leaving it, 22 by 18,
                        // drawn 24 wide in the middle of the 24 square,
                        // at 0.87 (since 1.65).
                        const box_size = controls.icons.picture_in_picture_exit_box;
                        const k = 24 / box_size[0];
                        try p.mediaIcon(box, controls.icons.picture_in_picture_exit, row_x + 16, ry + (rh - 24) / 2 + (24 - box_size[1] * k) / 2, 24 * k, ink & 0x00FFFFFF | 0xDE000000);
                    } else try p.mediaIcon(box, icon, row_x + 16, ry + (rh - 24) / 2, 24, ink);
                    const name: []const u8 = switch (row) {
                        .play => if (player.paused) "Play" else "Pause",
                        .fullscreen => "Fullscreen",
                        .download => "Download",
                        .mute => if (player.muted) "Unmute" else "Mute",
                        .captions => "Captions",
                        .speed => "Playback speed",
                        .picture => if (player.pip) "Exit picture-in-picture" else "Picture in picture",
                    };
                    if (row == .captions) {
                        // Its name and the track shown, two lines in the
                        // middle of the row.
                        const top_line = ry + (rh - 2 * line_height) / 2 + (line_height - (asc + desc)) / 2 + asc;
                        try p.mediaText(box, face, name, row_x + 56, top_line, row_w - 72, text);
                        const shown = if (player.captions) |n| trackLabel(player, n) else "Off";
                        try p.mediaText(box, face, shown, row_x + 56, top_line + line_height, row_w - 72, quiet);
                    } else try p.mediaText(box, face, name, row_x + 56, base, row_w - 72, text);
                },
                .captions, .speed => {
                    const inner = if (player.menu == .captions and i == 1) rh - 1 else rh;
                    const icon_y = ry + (inner - 18) / 2;
                    if (i == 0) {
                        try p.mediaIcon(box, controls.icons.arrow_back, row_x + 20, icon_y, 18, ink);
                        try p.mediaText(box, face, "Options", row_x + 58, base, row_w - 74, text);
                        continue;
                    }
                    if (player.menu == .captions and i == 1) {
                        try p.mediaIcon(box, controls.icons.settings, row_x + 20, icon_y, 18, ink);
                        try p.mediaText(box, face, "Caption settings", row_x + 58, ry + (inner - (asc + desc)) / 2 + asc, row_w - 74 - 18, text);
                        try p.mediaIcon(box, controls.icons.open_in_new, row_x + row_w - 16 - 18, icon_y, 18, ink);
                        try p.mediaRound(box, mx, ry + inner, rw, 1, 0, divider);
                        continue;
                    }
                    const label: []const u8 = if (player.menu == .speed) controls.speed_names[i - 1] else if (i == 2) "Off" else trackLabel(player, i - 3);
                    try p.mediaText(box, face, label, row_x + 58, base, row_w - 58 - 16 - 48, text);
                    const chosen = if (player.menu == .speed) controls.speeds[i - 1] == player.rate else if (i == 2) player.captions == null else player.captions == i - 3;
                    // The check, 18 square 15 in from the row's right
                    // padding: Chrome's checkbox's margins.
                    if (chosen) try p.mediaIcon(box, controls.icons.check, row_x + row_w - 16 - 15 - 18, icon_y, 18, 0xFF4285F4);
                },
            }
        }
        if (scrolls) {
            try p.popClip(box);
            try p.menuBar(box, m, mx, my, dark);
        }
    }

    /// A scroll bar drawn by `drawArrow` and `thumbRows` into the list.
    const MenuFill = struct {
        p: *Painter,
        box: *const Box,
        failed: bool = false,

        fn fill(f: *MenuFill, x0: i32, y0: i32, x1: i32, y1: i32, colour: u32) void {
            if (x1 <= x0 or y1 <= y0) return;
            f.p.add(.{ .kind = .rect, .box = f.box, .x = x0 * seam.unit, .y = y0 * seam.unit, .width = (x1 - x0) * seam.unit, .height = (y1 - y0) * seam.unit, .colour = colour }) catch {
                f.failed = true;
            };
        }
    };

    /// A list's scroll bar, as Chrome draws a box's own (since 1.64): 15
    /// wide at its right, its track, its two arrows and its thumb in the
    /// scheme's colours.
    fn menuBar(p: *Painter, box: *const Box, m: controls.Menu, mx: f32, my: f32, dark: bool) Error!void {
        const track: u32 = if (dark) bar_dark_track else bar_light_track;
        const thumb: u32 = if (dark) bar_dark_thumb else bar_light_thumb;
        const x: i32 = @intFromFloat(@round(mx + m.rowsWidth()));
        const y: i32 = @intFromFloat(@round(my));
        const long: i32 = @intFromFloat(@round(m.height));
        const thick: i32 = @intFromFloat(controls.menu_bar);
        var f = MenuFill{ .p = p, .box = box };
        MenuFill.fill(&f, x, y, x + thick, y + long, track);
        const button: i32 = if (long < 36) @divTrunc(long, 2) else 18;
        drawArrow(x, y, thick, button, sdk_html.HTMLHP_ARROW_UP, false, thumb, &f, MenuFill.fill);
        drawArrow(x, y + long - button, thick, button, sdk_html.HTMLHP_ARROW_DOWN, false, thumb, &f, MenuFill.fill);
        const at = controls.menuThumb(m);
        const length: i32 = @intFromFloat(at[1]);
        if (length > 0) thumbRows(x + 3, y + @as(i32, @intFromFloat(at[0])), length, thumb, &f, MenuFill.fill);
        if (f.failed) return error.OutOfMemory;
    }

    /// A filled rectangle with round corners, in the page's pixels.
    fn mediaRound(p: *Painter, box: *const Box, x: f32, y: f32, w: f32, h: f32, r: f32, pen: u32) Error!void {
        const store = p.fx orelse return;
        if (w <= 0 or h <= 0 or pen >> 24 == 0) return;
        const l: i32 = @intFromFloat(@floor(x));
        const t: i32 = @intFromFloat(@floor(y));
        const rr: i32 = @intFromFloat(@ceil(x + w));
        const b: i32 = @intFromFloat(@ceil(y + h));
        const c = @min(r, @min(w, h) / 2);
        const outer = fx_mod.Round{ .x = x - @as(f32, @floatFromInt(l)), .y = y - @as(f32, @floatFromInt(t)), .width = w, .height = h, .radii = .{ .{ c, c }, .{ c, c }, .{ c, c }, .{ c, c } } };
        const index = try store.add(p.memory, .{ .round = .{ .outer = outer, .colours = .{ pen, pen, pen, pen } } });
        try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (rr - l) * seam.unit, .height = (b - t) * seam.unit, .effect = index });
    }

    /// An icon `size` pixels square from (`x`, `y`), in the page's
    /// pixels.
    fn mediaIcon(p: *Painter, box: *const Box, data: []const u8, x: f32, y: f32, size: f32, pen: u32) Error!void {
        const store = p.fx orelse return;
        if (pen >> 24 == 0) return;
        const l: i32 = @intFromFloat(@floor(x));
        const t: i32 = @intFromFloat(@floor(y));
        const r: i32 = @intFromFloat(@ceil(x + size));
        const b: i32 = @intFromFloat(@ceil(y + size));
        const index = try store.add(p.memory, .{ .icon = .{ .data = data, .x = x - @as(f32, @floatFromInt(l)), .y = y - @as(f32, @floatFromInt(t)), .size = size, .pen = pen } });
        try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (r - l) * seam.unit, .height = (b - t) * seam.unit, .effect = index });
    }

    /// A text from (`x`, `baseline`), in the page's pixels, `width` wide.
    fn mediaText(p: *Painter, box: *const Box, face: *const box_mod.Face, text: []const u8, x: f32, baseline: f32, width: f32, pen: u32) Error!void {
        if (text.len == 0 or pen >> 24 == 0) return;
        const m = face.metrics;
        const base = seam.fromPx(baseline);
        try p.add(.{
            .kind = .text,
            .box = box,
            .x = seam.fromPx(x),
            .y = base -| m.ascent,
            .width = seam.fromPx(@max(0, width)),
            .height = m.ascent +| m.descent,
            .colour = pen,
            .font = face.font,
            .text = text,
            .baseline = base,
        });
    }

    /// An `<img>` that names no picture and says nothing in its place
    /// (`build.Missing`): a light grey line a pixel wide within its
    /// content box, where that is more than 2 pixels each way, as
    /// Blink's `ImagePainter` draws an image it has not got (since
    /// 1.56).
    fn unshown(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        const node = box.node orelse return;
        if (node.space != tree.NS_HTML or tree.tagIn(node) != .img) return;
        const w = box.contentWidth();
        const h = box.contentHeight();
        if (w <= 2 * seam.unit or h <= 2 * seam.unit) return;
        // Snapped saturating, as the layout's sizes are: a picture as
        // large as a box may be, far down the page, has its edges past
        // what an i32 holds.
        const cx = x +| box.border[left] +| box.padding[left];
        const cy = y +| box.border[top] +| box.padding[top];
        const x0 = snappedSat(cx);
        const y0 = snappedSat(cy);
        const cw = snappedSat(cx +| w) -| x0;
        const ch = snappedSat(cy +| h) -| y0;
        const one = seam.unit;
        if (cw <= 2 * one or ch <= 2 * one) return;
        const grey: u32 = 0xFFC0C0C0;
        const edges = [4]Area{
            .{ .x = x0, .y = y0, .width = cw, .height = one },
            .{ .x = x0, .y = y0 +| ch -| one, .width = cw, .height = one },
            .{ .x = x0, .y = y0 +| one, .width = one, .height = ch -| 2 * one },
            .{ .x = x0 +| cw -| one, .y = y0 +| one, .width = one, .height = ch -| 2 * one },
        };
        for (edges) |a| try p.add(.{ .kind = .rect, .box = box, .x = a.x, .y = a.y, .width = a.width, .height = a.height, .colour = grey });
    }

    /// What is marked in a text field's run (`after` false: under its
    /// text), or its caret (`after`): a line a pixel wide in
    /// `caret-color`, its text's colour for `auto`. Down a column (since
    /// 1.32), along it: the caret a line across it.
    fn fieldMarks(p: *Painter, b: *const Box, ls: *const box_mod.Lines, f: box_mod.Fragment, text: Item, c: Caret, after: bool) Error!void {
        const it = &ls.items[f.item];
        const font = text.font orelse return;
        // The run's place in what the field shows: from where to where.
        var from: ?u32 = null;
        var to: u32 = 0;
        var w = line.Walk.of(ls.anchors, it);
        while (w.next()) |step| {
            if (step.end <= step.start or step.start < f.start) continue;
            if (step.end > f.end) break;
            if (from == null) from = @intCast(step.from);
            to = @intCast(step.to);
        }
        const low = from orelse return;
        const placeholder = b.pseudo == .placeholder;
        const column: ?seam.Orientation = if (text.column != 0) @enumFromInt(text.column) else null;
        // Read back from its end: right to left, or up a column.
        const back = if (column) |o| (o == .sideways_left) != text.rtl else text.rtl;
        const start = if (column != null) text.y else text.x;
        const length = if (column != null) text.height else text.width;
        // How far into the run a place of what the field shows is.
        const reach = struct {
            fn of(pp: *Painter, lss: *const box_mod.Lines, ff: box_mod.Fragment, item: *const box_mod.Item, t: Item, fnt: *anyopaque, at: u32, o: ?seam.Orientation, from_end: bool, long: i32) i32 {
                var walk = line.Walk.of(lss.anchors, item);
                var pos: u32 = ff.start;
                while (walk.next()) |step| {
                    if (step.end <= step.start or step.start < ff.start) continue;
                    if (step.end > ff.end) break;
                    if (step.from >= at) break;
                    pos = step.end;
                }
                const width = if (pos > ff.start) pp.layout.fonts.lengthIn(fnt, lss.text[ff.start..pos], t.spacing, o, t.rtl) else 0;
                return if (from_end) long - width else width;
            }
        }.of;
        if (!after) {
            if (placeholder or c.at == c.anchor) return;
            const lo = @min(c.at, c.anchor);
            const hi = @max(c.at, c.anchor);
            // The line break that ends the run marked: a space's width
            // past its end, as Blink draws it (since 1.36).
            const src = it.box.text;
            if (lo <= to and hi > to and to < src.len and src[to] == '\n') {
                const blank = p.layout.fonts.lengthIn(font, " ", text.spacing, column, text.rtl);
                const edge = if (back) start - blank else start + length;
                if (column != null) {
                    try p.add(.{ .kind = .rect, .box = b, .x = text.x, .y = edge, .width = text.width, .height = blank, .colour = c.highlight });
                } else try p.add(.{ .kind = .rect, .box = b, .x = edge, .y = text.y, .width = blank, .height = text.height, .colour = c.highlight });
            }
            const a = @max(lo, low);
            const z = @min(hi, to);
            if (z <= a) return;
            const x0 = reach(p, ls, f, it, text, font, a, column, back, length);
            const x1 = reach(p, ls, f, it, text, font, z, column, back, length);
            const near = start + @min(x0, x1);
            const span = @max(seam.unit, @as(i32, @intCast(@abs(x1 - x0))));
            if (column != null) return p.add(.{ .kind = .rect, .box = b, .x = text.x, .y = near, .width = text.width, .height = span, .colour = c.highlight });
            try p.add(.{ .kind = .rect, .box = b, .x = near, .y = text.y, .width = span, .height = text.height, .colour = c.highlight });
            return;
        }
        // With text marked no caret is drawn, as Blink has it (since
        // 1.36).
        if (!placeholder and c.at != c.anchor) return;
        const at: u32 = if (placeholder) low else c.at;
        if (at < low or at > to) return;
        const st = b.style;
        const colour = if (st.ui.caret_color_auto) textColourOf(st) else colourOf(st, st.ui.caret_color);
        const x = start + (if (placeholder) (if (back) length else 0) else reach(p, ls, f, it, text, font, at, column, back, length));
        const placed = @min(x, start + length) - (if (back) seam.unit else 0);
        if (column != null) return p.add(.{ .kind = .rect, .box = b, .x = text.x, .y = placed, .width = text.width, .height = seam.unit, .colour = colour });
        try p.add(.{ .kind = .rect, .box = b, .x = placed, .y = text.y, .width = seam.unit, .height = text.height, .colour = colour });
    }

    fn markerOf(p: *Painter, item: *const Box, marker: *const Box, x: i32, y: i32) Error!void {
        if (item.flags.hidden) return;
        const run = marker.first orelse return;
        // `list-style-image`'s picture.
        if (run.picture != null) return p.replacedContent(run, x + marker.x + run.x, y + marker.y + run.y);
        const f = try p.layout.face(marker.style.font);
        if (item.frame.vertical()) {
            // Beside a column's first line, set down it (since 1.29): its
            // baseline as far from its block-start side - its right in
            // `vertical-rl` - as `line.placeMarker` put it.
            const o = line.orientationIn(item.style.text.writing_mode, marker.style);
            const from = marker.first_baseline orelse 0;
            const point = x + marker.x + (if (item.frame == .rl) marker.width - from else from);
            var down = Item{
                .kind = .text,
                .box = marker,
                .x = x + marker.x,
                .y = y + marker.y,
                .width = marker.width,
                .height = marker.height,
                .colour = textColourOf(marker.style),
                .font = f.font,
                .text = run.text,
                .baseline = point,
                .column = @intFromEnum(o),
            };
            // A disclosure style's triangle, as across (since 1.71); a
            // disc, a circle or a square drawn as Blink draws it down a
            // column, not the font's character, the suffix's space after
            // it not drawn (since 1.71).
            if (p.coverage == null and p.fx != null) {
                const back = (item.frame == .lr_up) != (marker.style.text.direction == .rtl);
                if (disclosureOf(run.text)) |towards| try p.columnDisclosure(&down, f, o, towards, back, symbolMarker(marker));
                if (bulletOf(marker.style, run.text)) |bullet| {
                    try p.columnBullet(marker, bullet, f, o, point, item.frame != .lr_up, down.y, down.y +| down.height, back, down.colour);
                    if (mem.trim(u8, run.text[std.unicode.utf8ByteSequenceLength(run.text[0]) catch 1 ..], " ").len == 0) return;
                }
            }
            if (down.text.len == 0) return;
            return p.addText(marker.style, down);
        }
        const item_at = Item{
            .kind = .text,
            .box = marker,
            .x = x + marker.x,
            .y = y +| marker.y,
            .width = marker.width,
            .height = marker.height,
            .colour = textColourOf(marker.style),
            .font = f.font,
            .text = run.text,
            .baseline = y +| marker.y +| (marker.first_baseline orelse 0),
        };
        // A disclosure style's triangle, a disc, a circle or a square
        // drawn as Blink paints a symbol marker, not the font's
        // character (since 1.71): at the marker's start, the rest of its
        // text after it.
        if (p.coverage == null and p.fx != null) {
            const rtl = marker.style.text.direction == .rtl;
            const towards = disclosureOf(run.text);
            const bullet = bulletOf(marker.style, run.text);
            if (towards != null or bullet != null) {
                const length: usize = if (towards != null) 3 else std.unicode.utf8ByteSequenceLength(run.text[0]) catch 1;
                const advance = p.layout.fonts.width(f.font, run.text[0..length], .{});
                if (towards) |t| {
                    const side = disclosureSide(f);
                    const gx = if (rtl) item_at.x +| item_at.width -| side else item_at.x;
                    try p.addWidget(marker, gx, item_at.baseline -| side, side, side, disclosureWidget(t, item_at.colour));
                } else try p.bulletShape(marker, bullet.?, f, item_at.x, item_at.x +| item_at.width, item_at.baseline, rtl, item_at.colour);
                var rest = item_at;
                rest.text = run.text[length..];
                // The symbol as wide as the marker (`line.symbolWidth`,
                // since 1.71): the rest of no width.
                const used = @min(advance, item_at.width);
                if (!rtl) rest.x +|= used;
                rest.width = @max(rest.width -| used, 0);
                rest.rtl = rtl;
                if (rest.text.len > 0) try p.addText(marker.style, rest);
                return;
            }
        }
        if (try p.markerRuns(marker, item_at)) return;
        try p.addText(marker.style, item_at);
    }

    /// An outside marker's text drawn in the order the bidirectional
    /// algorithm puts it, at the marker's direction - isolated, as CSS
    /// Lists 3 makes a marker (since 1.71): its stretches of one level
    /// from the left, those of an odd level read from right to left, the
    /// white space that ends it at the marker's own level (UAX #9's L1
    /// and L2). False where it is all of one level from left to right,
    /// or its levels cannot be had: drawn as it is.
    fn markerRuns(p: *Painter, marker: *const Box, whole: Item) Error!bool {
        const text = whole.text;
        const rtl = marker.style.text.direction == .rtl;
        if (text.len == 0 or text.len > 256) return false;
        if (!rtl) {
            for (text) |c| {
                if (c >= 0x80) break;
            } else return false;
        }
        var levels: [256]u8 = undefined;
        if (!p.layout.fonts.levels(text, if (rtl) .right_to_left else .left_to_right, levels[0..text.len])) return false;
        const para: u8 = @intFromBool(rtl);
        // L1.
        var end = text.len;
        while (end > 0 and (text[end - 1] == ' ' or text[end - 1] == '\t')) : (end -= 1) levels[end - 1] = para;
        // The stretches of one level, in the order of the text.
        const Stretch = struct { from: u16, to: u16, level: u8 };
        var stretches: [64]Stretch = undefined;
        var n: usize = 0;
        var at: usize = 0;
        while (at < text.len) {
            var e = at + 1;
            while (e < text.len and levels[e] == levels[at]) e += 1;
            if (n == stretches.len) return false;
            stretches[n] = .{ .from = @intCast(at), .to = @intCast(e), .level = levels[at] };
            n += 1;
            at = e;
        }
        if (n == 1 and stretches[0].level == 0) return false;
        // L2.
        var highest: u8 = 0;
        var least: u8 = 0xFF;
        for (stretches[0..n]) |st| {
            highest = @max(highest, st.level);
            least = @min(least, st.level);
        }
        var level = highest;
        while (level >= (least | 1)) : (level -= 1) {
            var k: usize = 0;
            while (k < n) {
                if (stretches[k].level < level) {
                    k += 1;
                    continue;
                }
                var e = k;
                while (e < n and stretches[e].level >= level) e += 1;
                mem.reverse(Stretch, stretches[k..e]);
                k = e;
            }
        }
        var x = whole.x;
        for (stretches[0..n]) |st| {
            const piece = text[st.from..st.to];
            const odd = st.level & 1 != 0;
            const width = p.layout.fonts.widthRead(whole.font.?, piece, .{}, odd);
            var item = whole;
            item.x = x;
            item.width = width;
            item.text = piece;
            item.rtl = odd;
            try p.addText(marker.style, item);
            x +|= width;
        }
        return true;
    }

    /// A block's lines set down columns (row 17's part C2, since 1.29),
    /// as `lines` paints lines across: each line's inline boxes - their
    /// line-left side at the top of the column, at its bottom in
    /// `sideways-lr` -, its text set down its column with the lines its
    /// decorations draw beside it, its inline blocks; a `line-clamp`'s
    /// last line, and a line `text-overflow` cuts, end with their mark at
    /// the end of the column; a `::first-line`'s background, a summary's
    /// triangle, a field's caret and what is marked in it (since 1.32).
    fn columnLines(p: *Painter, block: *const Box, ls: *const box_mod.Lines, x: i32, y: i32, only: ?u32) Error!void {
        const cx = x +| block.border[left] +| block.padding[left];
        const cy = y +| block.border[top] +| block.padding[top];
        const was_block = p.line_block;
        p.line_block = .{ .box = block, .x = x, .y = y };
        defer p.line_block = was_block;
        const whole = only == null and p.coverage == null and !p.met_skipped and
            (block.marker == null or block.flags.marker_outside) and p.layered.get(block) == null;
        const owners = if (whole) null else try ownersOf(p.memory, ls);
        defer if (owners) |o| p.memory.free(u32, o);
        if (only == null) {
            if (block.line) |line_style| {
                if (hasBackground(line_style)) try p.firstLineColumn(block, line_style, ls, cx, cy);
            }
        }
        const want: u32 = only orelse no_owner;
        const up = ls.frame == .lr_up;
        const high = block.contentHeight();
        const shown = @min(ls.lines.len, @as(usize, block.clamp_lines));
        const overflow_mark = textOverflowOf(block);
        for (ls.lines[0..shown], 0..) |ln, line_index| {
            // In the piece of the columns it begins in (since 1.38).
            if (p.outsideSlice(cx +| ln.x, cy, ln.width)) continue;
            const frags = ls.fragments[ln.first..][0..ln.count];
            const line_style = if (line_index == 0 and frags.len > 0 and frags[0].first_line) block.line orelse block.style else block.style;
            const mark_column = line.orientationIn(block.style.text.writing_mode, line_style);
            var cut: ?Cut = null;
            if ((line_index + 1 == shown and block.clamp_lines != std.math.maxInt(u32)) or line_index + 1 == block.clamp_mark) {
                if (block.clamp_ellipsis) |mark| cut = try p.cutColumn(block, line_style, ls, frags, mark, false, ln.rtl, mark_column, up);
            } else if (overflow_mark) |mark| {
                cut = try p.cutColumn(block, line_style, ls, frags, mark, true, ln.rtl, mark_column, up);
            }
            const faded = only == null and line_index == 0 and frags.len > 0 and frags[0].first_line and block.line != null and
                try p.openFaded(block, block.line.?, cx, cy);
            for (frags, ln.first..) |g, index| {
                const own = if (owners) |o| o[g.item] else no_owner;
                if (own != want and p.coverage == null) continue;
                const item = ls.items[g.item];
                const b = item.box;
                // Along the line from its line-left end: what the mark
                // takes the place of is not shown, as across.
                const from = alongOf(g, high, up);
                var at = from;
                var length = g.height;
                var start = g.start;
                var end = g.end;
                if (cut) |c| if (g.kind != .out) {
                    if (if (c.rtl) at +| length <= c.at else at >= c.at) continue;
                    if (if (c.rtl) at < c.at else at +| length > c.at) {
                        const room = if (c.rtl) at +| length -| c.at else c.at -| at;
                        switch (g.kind) {
                            .atomic => continue,
                            .box => length = room,
                            .text => {
                                const kept = p.keptOf(ls, g, room, false, c.rtl) orelse continue;
                                start = kept.start;
                                end = kept.end;
                                length = kept.width;
                            },
                            .out => {},
                        }
                        if (c.rtl) at = from +| g.height -| length;
                    }
                };
                const gy = cy +| (if (up) high -| at -| length else at);
                switch (g.kind) {
                    .box => {
                        // Its line-left side at the column's top, at its
                        // bottom read up; the sides along it whole.
                        const first = g.left_edge and at == from;
                        const last = g.right_edge and at +| length == from +| g.height;
                        const sides = if (up) [4]bool{ last, true, first, true } else [4]bool{ first, true, last, true };
                        try p.decorate(b, fragmentStyle(b, g), cx +| g.x, gy, g.width, length, sides, wholeDownOf(ls, index, cx +| g.x, cy +| (if (up) high -| from -| g.height else from)));
                    },
                    .atomic => if (!isLayer(b) or p.coverage != null) try p.atomically(b, x +| b.x, y +| b.y),
                    .out => {},
                    .text => try p.columnText(ls, g, @intCast(index), cx, gy, length, ls.text[start..end]),
                }
            }
            if (faded) try p.add(.{ .kind = .ungroup, .box = block, .x = 0, .y = 0 });
            if (want != no_owner) continue;
            if (cut) |c| {
                if (block.flags.hidden or textHidden(line_style)) continue;
                try p.columnMark(c, block, line_style, mark_column, cx +| ln.baseline, cy +| (if (up) high -| c.x -| c.width else c.x), up);
            }
        }
    }

    /// A text fragment set down its column (`columnLines`): `text` of
    /// it, `length` long from `y` down the column, with its shadows and
    /// the lines its decorations draw beside it (`column_run`); a text
    /// combined set across in it (`combinedText`).
    fn columnText(p: *Painter, ls: *const box_mod.Lines, g: box_mod.Fragment, index: u32, cx: i32, y: i32, length: i32, text: []const u8) Error!void {
        const item = ls.items[g.item];
        const b = item.box;
        const st = item.style;
        if (b.flags.hidden or textHidden(st)) return;
        const face = item.face orelse return;
        const o = g.orientation() orelse return;
        var spacing = p.spacingIn(st);
        spacing.word += g.word_spacing;
        const sides = o.sides(&face.metrics);
        const strip = cx +| g.x;
        const right_over = ls.frame != .lr_up;
        const point = strip +| (if (right_over) sides[1] else sides[0]);
        const was = p.column_run;
        p.column_run = .{ .point = point, .y = y, .length = length, .over = sides[0], .under = sides[1], .right = right_over, .orientation = o, .text = text, .start = y, .whole = length };
        defer p.column_run = was;
        const deco_was = p.deco_at;
        p.deco_at = .{ .ls = ls, .index = index };
        defer p.deco_at = deco_was;
        // Its own frame, not the lines': a text combined is rare.
        if (line.combinedFragment(&item, g)) return @call(.never_inline, combinedText, .{ p, ls, g, index, strip, point, y, length, text });
        // Where it is the fragment's whole end, shaped with the text
        // beside it as the fragment was (`Fragment.around_before`), or
        // joined to it (`join_before`), as across (since 1.69).
        const start: usize = @intFromPtr(text.ptr) -| @intFromPtr(ls.text.ptr);
        var run = Item{
            .kind = .text,
            .box = b,
            .x = strip,
            .y = y,
            .width = g.width,
            .height = length,
            .colour = textColourOf(st),
            .font = face.font,
            .text = text,
            .baseline = point,
            .spacing = spacing,
            .lines = ls,
            .fragment = index,
            .rtl = g.rtl(),
            .column = g.column,
            .join_before = g.join_before and start == g.start,
            .join_after = g.join_after and start + text.len == g.end,
            .around_before = if (start == g.start) g.around_before else 0,
            .around_after = if (start + text.len == g.end) g.around_after else 0,
        };
        // A summary's marker: its triangle drawn, as across (since 1.32);
        // a counter's in a disclosure style too (since 1.71).
        if (b.parent != null and (b.parent.?.pseudo == .marker or counterSymbol(b, text)) and p.coverage == null and p.fx != null) {
            if (disclosureOf(text)) |towards| try p.columnDisclosure(&run, face, o, towards, (o == .sideways_left) != run.rtl, symbolMarker(b.parent.?));
            // A marker's disc, circle or square as across, set as Blink
            // sets it down a column (since 1.71).
            if (b.parent.?.pseudo == .marker) {
                if (bulletOf(b.parent.?.style, text)) |bullet| {
                    const bytes = std.unicode.utf8ByteSequenceLength(text[0]) catch 1;
                    const back = (o == .sideways_left) != run.rtl;
                    try p.columnBullet(b, bullet, face, o, point, right_over, y, y +| length, back, run.colour);
                    run.text = text[bytes..];
                    run.around_before = 0;
                    run.join_before = false;
                }
            }
        }
        if (p.coverage == null) try p.textShadows(b, st, run, !g.tab, face, strip, point, length, g.first_line);
        // A field's selection and caret along it (since 1.32).
        const caret = if (p.caret) |c| (if (b.node == c.node and p.coverage == null and (b.pseudo == .value or b.pseudo == .placeholder)) c else null) else null;
        if (caret) |c| try p.fieldMarks(b, ls, g, run, c, false);
        // Its underlines and overlines under its glyphs, its lines
        // through over them (since 1.73).
        p.coverage_lines = p.coverage != null;
        defer p.coverage_lines = false;
        p.deco_pass = .under;
        try p.decorations(b, face, strip, point, length, g.first_line);
        p.deco_pass = .all;
        p.coverage_lines = false;
        if (!g.tab and text.len > 0) try p.addText(st, run);
        if (!g.tab) try p.emphasisMarks(b, st, face, text, spacing, g.rtl(), 0, 0, 0, false, index);
        if (caret) |c| try p.fieldMarks(b, ls, g, run, c, true);
        p.coverage_lines = p.coverage != null;
        p.deco_pass = .through;
        defer p.deco_pass = .all;
        try p.decorations(b, face, strip, point, length, g.first_line);
    }

    /// A text combined (`line.combinedFragment`, since 1.34) down its
    /// column, `length` long from `y`: set across as one upright unit,
    /// its middle on the column's middle line `point`, its font's line
    /// centred along it, as Blink sets it. Wider than an em, it is set in
    /// the font's forms half, a third or a quarter as wide, the first
    /// that fits where the font has them (`flow.Layout.Variant`), else
    /// squeezed across to an em on a layer, as a transform is drawn - as
    /// wide as it is where effects are not drawn. Its letter and word
    /// spacing are none; its shadows are squeezed with it, its
    /// decorations and its emphasis mark drawn down the column, as one
    /// glyph's are.
    fn combinedText(p: *Painter, ls: *const box_mod.Lines, g: box_mod.Fragment, index: u32, strip: i32, point: i32, y: i32, length: i32, text: []const u8) Error!void {
        const item = ls.items[g.item];
        const b = item.box;
        const st = item.style;
        const face = item.face.?;
        const fonts = p.layout.fonts;
        const rtl = g.rtl();
        const em = face.size;
        var drawn = face;
        var w = fonts.widthRead(face.font, text, .{}, rtl);
        if (w > em) {
            for ([_]flow.Layout.Variant{ .half_width, .third_width, .quarter_width }) |v| {
                const narrow = try p.layout.variant(st.font, v);
                const narrow_w = fonts.widthRead(narrow.font, text, .{}, rtl);
                if (narrow_w <= em) {
                    drawn = narrow;
                    w = narrow_w;
                    break;
                }
            }
        }
        const m = drawn.metrics;
        const baseline = y + seam.roundPixels(@divTrunc(length + m.ascent - m.descent, 2));
        const run = Item{
            .kind = .text,
            .box = b,
            .x = point - @divTrunc(w, 2),
            .y = baseline - m.ascent,
            .width = w,
            .height = m.ascent + m.descent,
            .colour = textColourOf(st),
            .font = drawn.font,
            .text = text,
            .baseline = baseline,
            .lines = ls,
            .fragment = index,
            .rtl = rtl,
        };
        // Squeezed about the column's middle line.
        const squeezed = w > em and p.coverage == null and p.fx != null;
        if (squeezed) {
            const store = p.fx.?;
            const gx = fx_mod.pixels(run.x) * seam.unit;
            const gy = fx_mod.pixels(run.y) * seam.unit;
            const ox = toPx(point - gx);
            const scale = @as(f32, @floatFromInt(em)) / @as(f32, @floatFromInt(w));
            const matrix = vector.Matrix.translate(ox, 0).then(vector.Matrix.scale(scale, 1)).then(vector.Matrix.translate(-ox, 0));
            const at = try store.add(p.memory, .{ .group = .{ .matrix = matrix } });
            try p.add(.{ .kind = .group, .box = b, .x = gx, .y = gy, .width = run.x + w - gx, .height = run.y + run.height - gy, .effect = at });
        }
        if (p.coverage == null) try p.textShadows(b, st, run, true, drawn, strip, point, length, g.first_line);
        if (text.len > 0) try p.addText(st, run);
        if (squeezed) try p.add(.{ .kind = .ungroup, .box = b, .x = 0, .y = 0 });
        try p.emphasisMarks(b, st, face, text, .{}, rtl, 0, 0, 0, true, null);
        p.coverage_lines = p.coverage != null;
        defer p.coverage_lines = false;
        try p.decorations(b, face, strip, point, length, g.first_line);
    }

    /// A summary's marker set down a column (`columnText`, since 1.32):
    /// its triangle drawn in place of the font's character in the
    /// middle of the room that takes, `run` left the rest of its text.
    /// A marker's disc, circle or square as Blink paints it
    /// (`ListMarker::RelativeSymbolMarkerRect`, `PaintSymbol`, since
    /// 1.71): a square (⌊2/3 ascent⌋ + 1) / 2 pixels wide, 1 pixel in
    /// from the marker's start - its left, its right from right to left
    /// -, 3 (ascent - ⌊2/3 ascent⌋) / 2 pixels below the top of its font
    /// (ascent in whole pixels); the disc filled, the circle stroked 1
    /// pixel wide, the square filled. `from`, `to` - the marker's text
    /// across - and `baseline` in 64ths.
    fn bulletShape(p: *Painter, box: *const Box, bullet: Bullet, face: *const box_mod.Face, from: i32, to: i32, baseline: i32, rtl: bool, colour: u32) Error!void {
        const px: f32 = @floatFromInt(seam.unit);
        const ascent = @divTrunc(face.metrics.ascent, seam.unit);
        const two_thirds = @divTrunc(ascent * 2, 3);
        const side: f32 = @floatFromInt(@divTrunc(two_thirds + 1, 2));
        if (side <= 0) return;
        const above = @as(f32, @floatFromInt(baseline -| face.metrics.ascent)) / px + @as(f32, @floatFromInt(@divTrunc(3 * (ascent - two_thirds), 2)));
        const x = if (rtl) @as(f32, @floatFromInt(to)) / px - 1 - side else @as(f32, @floatFromInt(from)) / px + 1;
        return p.bulletAt(box, bullet, x, above, side, colour);
    }

    /// A marker's disc, circle or square down a column (since 1.71), as
    /// Blink turns its square (`RelativeSymbolMarkerRect`'s transposed
    /// one): a pixel from the start of the room `from` to `to` along it,
    /// as far from the over side of the font's box about the baseline at
    /// `point` as across it from the top of the line - the over side on
    /// the right but in `sideways-lr` (`over_right`).
    fn columnBullet(p: *Painter, box: *const Box, bullet: Bullet, face: *const box_mod.Face, o: seam.Orientation, point: i32, over_right: bool, from: i32, to: i32, back: bool, colour: u32) Error!void {
        const px: f32 = @floatFromInt(seam.unit);
        const ascent = @divTrunc(face.metrics.ascent, seam.unit);
        const two_thirds = @divTrunc(ascent * 2, 3);
        const side: f32 = @floatFromInt(@divTrunc(two_thirds + 1, 2));
        if (side <= 0) return;
        const in: f32 = @floatFromInt(@divTrunc(3 * (ascent - two_thirds), 2));
        const over: f32 = @as(f32, @floatFromInt(o.sides(&face.metrics)[0])) / px;
        const base: f32 = @as(f32, @floatFromInt(point)) / px;
        const x = if (over_right) base + over - in - side else base - over + in;
        const y = if (back) @as(f32, @floatFromInt(to)) / px - 1 - side else @as(f32, @floatFromInt(from)) / px + 1;
        return p.bulletAt(box, bullet, x, y, side, colour);
    }

    /// A bullet's shape, `side` pixels square at `x`, `above` in pixels.
    fn bulletAt(p: *Painter, box: *const Box, bullet: Bullet, x: f32, above: f32, side: f32, colour: u32) Error!void {
        switch (bullet) {
            .disc => try p.mediaRound(box, x, above, side, side, side / 2, colour),
            .square => try p.mediaRound(box, x, above, side, side, 0, colour),
            .circle => {
                // Stroked along its edge: half a pixel out, half in.
                const store = p.fx orelse return;
                if (colour >> 24 == 0) return;
                const l: i32 = @intFromFloat(@floor(x - 0.5));
                const t: i32 = @intFromFloat(@floor(above - 0.5));
                const r: i32 = @intFromFloat(@ceil(x + side + 0.5));
                const b: i32 = @intFromFloat(@ceil(above + side + 0.5));
                const ox = x - @as(f32, @floatFromInt(l));
                const oy = above - @as(f32, @floatFromInt(t));
                const out = (side + 1) / 2;
                const in = @max(side - 1, 0) / 2;
                const outer = fx_mod.Round{ .x = ox - 0.5, .y = oy - 0.5, .width = side + 1, .height = side + 1, .radii = .{ .{ out, out }, .{ out, out }, .{ out, out }, .{ out, out } } };
                const inner = fx_mod.Round{ .x = ox + 0.5, .y = oy + 0.5, .width = @max(side - 1, 0), .height = @max(side - 1, 0), .radii = .{ .{ in, in }, .{ in, in }, .{ in, in }, .{ in, in } } };
                const index = try store.add(p.memory, .{ .round = .{ .outer = outer, .inner = inner, .colours = .{ colour, colour, colour, colour } } });
                try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (r - l) * seam.unit, .height = (b - t) * seam.unit, .effect = index });
            },
        }
    }

    /// A disclosure triangle down a column, at the start of `run` - its
    /// end where it reads `back`, up or from right to left -: a marker's
    /// Blink sets as a symbol (`symbol`, `line.symbolOf`) as long as its
    /// square, at its start (since 1.71); a counter's in generated
    /// content centred on its character's advance.
    fn columnDisclosure(p: *Painter, run: *Item, face: *const box_mod.Face, o: seam.Orientation, towards: Pointing, back: bool, symbol: bool) Error!void {
        const side = disclosureSide(face);
        const advance = if (symbol) side else p.layout.fonts.lengthIn(face.font, run.text[0..3], .{}, o, run.rtl);
        const gx = run.x + @divTrunc(run.width - side, 2);
        const gy = (if (back) run.y + run.height - advance else run.y) + @divTrunc(advance - side, 2);
        try p.addWidget(run.box, gx, gy, side, side, disclosureWidget(towards, run.colour));
        run.text = run.text[3..];
        run.around_before = 0;
        run.join_before = false;
        if (!back) run.y += advance;
        run.height -= advance;
    }

    /// A block's first formatted line's own box (`::first-line`) down a
    /// column (`firstLineBox`, since 1.32): its background behind the
    /// line's content, as wide as its font's line about the baseline.
    fn firstLineColumn(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, cx: i32, cy: i32) Error!void {
        if (ls.lines.len == 0) return;
        const ln = ls.lines[0];
        const frags = ls.fragments[ln.first..][0..ln.count];
        if (frags.len == 0 or !frags[0].first_line) return;
        const high = block.contentHeight();
        const up = ls.frame == .lr_up;
        var from: i32 = std.math.maxInt(i32);
        var to: i32 = std.math.minInt(i32);
        for (frags) |g| {
            const at = alongOf(g, high, up);
            from = @min(from, at);
            to = @max(to, at + g.height);
        }
        const face = try p.layout.face(st.font);
        const sides = line.orientationIn(block.style.text.writing_mode, st).sides(&face.metrics);
        const point = cx + ln.baseline;
        const area = Area{ .x = point - (if (up) sides[0] else sides[1]), .y = cy + (if (up) high - to else from), .width = sides[0] + sides[1], .height = to - from };
        try p.background(block, st, area, all_sides, area, null);
    }

    /// A text's emphasis marks (`emphasis.zig`, since 1.33): `text` in
    /// `face`, set from `x` across, `width` wide, on the baseline at
    /// `baseline` - or down its column as `column_run` has it -, read
    /// from right to left where `rtl`. A mark centred on each cluster
    /// that gets one, in the band on the side `text-emphasis-position`
    /// names - centred on its glyphs, the letter spacing after them
    /// left out -; standing upright in a column, beside a sideways text
    /// turned with it as Blink draws them (since 1.39). Beside a ruby's
    /// base, past its annotations on that side (`index` the text's
    /// fragment of its block's lines, `ruby.reach`, since 1.39). A text
    /// combined (`whole`, since 1.34) gets one, on its middle, as one
    /// glyph does.
    fn emphasisMarks(p: *Painter, b: *const Box, st: *const css.Style, face: *const box_mod.Face, text: []const u8, spacing: seam.Spacing, rtl: bool, x: i32, baseline: i32, width: i32, whole: bool, index: ?u32) Error!void {
        const mark = emphasis.markOf(p.layout.unicode_base, st) orelse return;
        const colour = colourOf(st, st.text.text_emphasis_colour);
        if (colour >> 24 == 0 and p.coverage == null) return;
        const lb = p.line_block orelse return;
        const block = lb.box;
        const fonts = p.layout.fonts;
        const mf = try p.layout.variant(st.font, .mark);
        const over = emphasis.overSide(st, block.style.text.writing_mode, b.node);
        const run = p.column_run;
        const turned: ?seam.Orientation = if (run) |r| (if (r.orientation.central()) .upright else r.orientation) else null;
        const ms = if (turned) |o| o.sides(&mf.metrics) else [2]i32{ mf.metrics.ascent, mf.metrics.descent };
        // Blink's: past the em boxes of the text's fonts by the em box
        // of the mark's, out to a whole pixel (`TextPainter::SetEmphasisMark`).
        const em = line.emSides(fonts, face, text, if (run) |r| r.orientation else null);
        const mark_em = line.markEm(fonts, mf, mark, if (turned) |o| o.central() else false);
        const long = fonts.lengthIn(mf.font, mark, .{}, turned, false);
        const toward_right = if (run) |r| over == r.right else false;
        const beyond = if (index) |i| (if (block.lines) |ls| ruby.reach(ls, i, over, toward_right) else null) else null;
        var item = Item{ .kind = .text, .box = b, .x = 0, .y = 0, .colour = colour, .font = mf.font, .text = mark };
        // The line the marks stand on: across, a baseline; down a
        // column, the middle line of their strip - a sideways one's
        // turned baseline.
        if (run) |r| {
            const s: i32 = if (r.right) 1 else -1;
            var reach_over = em[0];
            var reach_under = em[1];
            if (beyond) |e| {
                const d = s * (lb.x + block.border[left] + block.padding[left] + e - r.point);
                if (over) reach_over = @max(reach_over, d) else reach_under = @max(reach_under, -d);
            }
            item.baseline = if (over) r.point + s * line.wholeUp(reach_over + mark_em[1]) else r.point - s * line.wholeUp(reach_under + mark_em[0]);
            item.x = item.baseline - (if (r.right) ms[1] else ms[0]);
            item.width = ms[0] + ms[1];
            item.height = long;
            item.column = @intFromEnum(turned.?);
        } else {
            var over_edge = baseline - em[0];
            var under_edge = baseline + em[1];
            if (beyond) |e| {
                const at = lb.y + block.border[top] + block.padding[top] + e;
                if (over) over_edge = @min(over_edge, at) else under_edge = @max(under_edge, at);
            }
            item.baseline = if (over) baseline - line.wholeUp(baseline - over_edge + mark_em[1]) else baseline + line.wholeUp(under_edge - baseline + mark_em[0]);
            item.y = item.baseline - ms[0];
            item.width = long;
            item.height = ms[0] + ms[1];
        }
        const up = if (run) |r| (r.orientation == .sideways_left) != rtl else false;
        var at: usize = 0;
        var from: i32 = 0;
        while (at < text.len) {
            const next = p.layout.unicode_base.ClusterEnd(text.ptr, text.len, at);
            const to = if (whole) 0 else fonts.lengthIn(face.font, text[0..next], spacing, if (run) |r| r.orientation else null, rtl);
            defer {
                from = to;
                at = next;
            }
            if (!emphasis.marked(p.layout.unicode_base, text[at..next])) continue;
            if (whole) {
                const r = run orelse return;
                item.y = r.y + @divTrunc(r.length - long, 2);
                return p.add(item);
            }
            // On the cluster's glyphs, not the letter spacing after them.
            const mid = @divTrunc(from + to - spacing.letter, 2);
            if (run) |r| {
                item.y = (if (up) r.y + r.length - mid else r.y + mid) - @divTrunc(long, 2);
            } else {
                item.x = (if (rtl) x + width - mid else x + mid) - @divTrunc(long, 2);
            }
            try p.add(item);
        }
    }

    /// Where a line set down a column is cut for `mark` (`cutLine`):
    /// its fragments seen along it from its line-left end, the mark set
    /// as `column` says.
    fn cutColumn(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, frags: []const box_mod.Fragment, mark: []const u8, overflows: bool, rtl: bool, column: seam.Orientation, up: bool) Error!?Cut {
        const high = block.contentHeight();
        const seen = p.memory.alloc(box_mod.Fragment, frags.len) orelse return error.OutOfMemory;
        defer p.memory.free(box_mod.Fragment, seen);
        for (frags, seen) |g, *a| {
            a.* = g;
            a.x = alongOf(g, high, up);
            a.width = g.height;
        }
        return p.cutLine(block, st, ls, seen, null, mark, overflows, rtl, column);
    }

    /// The mark a line set down a column is cut for (`cutColumn`), from
    /// `y` down it - from its line-left end, up from its bottom in
    /// `sideways-lr` -, on the line's baseline at `point`: in the block's
    /// font and colour, one run.
    fn columnMark(p: *Painter, c: Cut, block: *const Box, st: *const css.Style, o: seam.Orientation, point: i32, y: i32, up: bool) Error!void {
        const sides = o.sides(&c.face.metrics);
        try p.addText(st, .{
            .kind = .text,
            .box = block,
            .x = point - (if (up) sides[0] else sides[1]),
            .y = y,
            .width = sides[0] + sides[1],
            .height = c.width,
            .colour = textColourOf(st),
            .font = c.face.font,
            .text = c.text,
            .baseline = point,
            .spacing = spacingOf(p.layout, st),
            .rtl = c.rtl,
            .column = @intFromEnum(o),
        });
    }

    /// How thick the lines of a text decoration are, in 64ths of a pixel,
    /// as Blink has them (1.72): `auto` a tenth of the font size, a
    /// pixel at least, unrounded; `from-font` the font's underline
    /// thickness, unrounded; a length - a percentage of the font size -
    /// rounded to whole pixels, a pixel at least. Drawn as many whole
    /// pixels as it covers, one at least.
    fn decorationThickness(p: *Painter, deco: *const css.Style, m: seam.Metrics, em: i32) i32 {
        const given = deco.box.text_decoration_thickness;
        const auto_thickness = @max(seam.unit, @divTrunc(em, 10));
        return switch (given.kind) {
            .auto => auto_thickness,
            .from_font => if (m.underline_thickness > 0) @max(seam.unit, m.underline_thickness) else auto_thickness,
            .length => @max(seam.unit, seam.roundPixels(p.layout.length(given.value, em))),
        };
    }

    /// How far below the baseline an underline `thickness` thick begins,
    /// in whole pixels, as Blink puts it (1.72): `text-underline-offset`
    /// `auto` half its thickness rounded up, a pixel at least; one given
    /// that far, rounded; with `text-underline-position: from-font`
    /// from the font's underline position.
    fn underlineBelow(p: *Painter, deco: *const css.Style, m: seam.Metrics, em: i32, thickness: i32) i32 {
        const offset = deco.text.text_underline_offset;
        const from_font = deco.text.text_underline_position.from_font;
        const gap = @max(seam.unit, @divFloor(@divTrunc(thickness, 2) + seam.unit - 1, seam.unit) * seam.unit);
        const base: i32 = if (from_font) m.underline_offset else if (offset.auto) gap else 0;
        const by: i32 = if (offset.auto) 0 else p.layout.length(offset.value, em);
        return seam.roundPixels(base + by);
    }

    /// The lines `lines_` names beside a text set down a column, in
    /// `colour` (CSS Text Decoration 3's 2.2 and 2.6): an underline as
    /// `text-underline-position` puts it - beside a mixed or upright
    /// text at its right in Japanese and Korean, at its left in the
    /// other languages, unless it says
    /// `left` or `right`; a sideways one's as across, by the font -, an
    /// overline at the over
    /// side of the font's line, a line through its middle - a sideways
    /// one's by the font -, as Blink draws them.
    /// As thick as across (`decorationThickness`, 1.72); a sideways
    /// text's underline `below` its baseline as across
    /// (`underlineBelow`).
    ///
    /// Beside a mixed or upright text as Blink's
    /// `ComputeUnderlineOffsetForUnder` puts them about the central
    /// baseline (since 1.73), its font `em` large: an underline on the
    /// under side a pixel past its em box's edge, its
    /// `text-underline-offset` further, growing away from the text; an
    /// overline growing over from the top of the font's line. Where the
    /// underline goes to the over side (`right`, or Japanese and Korean)
    /// the two change places, as Blink flips them: the underline a pixel
    /// past the em box's over edge, its offset further, the overline on
    /// the under side with no offset.
    fn columnDecorationLines(p: *Painter, b: *const Box, deco: *const css.Style, lines_: css.DecorationLine, colour: u32, face: *const box_mod.Face, run: ColumnRun, thickness: i32, below: i32, em: i32) Error!void {
        const m = face.metrics;
        const t = @max(seam.unit, @divFloor(thickness, seam.unit) * seam.unit);
        const pos = deco.text.text_underline_position;
        if (run.orientation.central()) {
            const flip = if (underlineRight(b)) !pos.left else pos.right;
            const offset = deco.text.text_underline_offset;
            const by: i32 = if (offset.auto) 0 else seam.roundPixels(p.layout.length(offset.value, em));
            const half = @divTrunc(em, 2);
            // The line on the under side, `off` past the em box.
            const under_from = struct {
                fn of(e: i32, off: i32, thick: i32) i32 {
                    return -(@divFloor(e + off, seam.unit) * seam.unit + seam.unit) - thick;
                }
            }.of;
            if (lines_.underline) {
                const from = if (flip) -@divFloor(-(half + by), seam.unit) * seam.unit + seam.unit else under_from(half, by, t);
                try p.columnSkipping(b, deco, face, run, from, t, thickness, colour, if (flip) .over else .under);
            }
            if (lines_.overline) {
                const from = if (flip) under_from(half, 0, t) else run.over;
                try p.columnSkipping(b, deco, face, run, from, t, thickness, colour, if (flip) .under else .over);
            }
        } else {
            if (lines_.underline) {
                const from = if (pos.under) -run.under else -(below + t);
                try p.columnSkipping(b, deco, face, run, from, t, thickness, colour, .under);
            }
            if (lines_.overline) try p.columnSkipping(b, deco, face, run, run.over - t, t, thickness, colour, .over);
        }
        if (lines_.line_through) {
            const from = if (run.orientation.central()) -@divTrunc(t, 2 * seam.unit) * seam.unit else seam.roundPixels(m.strikeout_offset);
            try p.columnLine(b, deco, run, from, t, thickness, colour, .through, run.y, run.length);
        }
    }

    /// A block's lines: each line's inline boxes, text and inline
    /// blocks, in order - in the order they stand where a line holds
    /// text read from right to left (`visualOrder`) -, but what is inside
    /// an inline box painted as a layer of its own; with `only`, the
    /// `open` item of such a box, what is inside it alone (`ownersOf`).
    fn lines(p: *Painter, block: *const Box, x: i32, y: i32, only: ?u32) Error!void {
        const ls = block.lines orelse return;
        // An operator drawn as glyphs of its own: they stand for its
        // text (since 1.53).
        if (block.marks.len > 0 or block.node == null) {
            if (math_paint.hidesText(block)) return;
        }
        if (ls.frame.vertical()) return p.columnLines(block, ls, x, y, only);
        const cx = x +| block.border[left] +| block.padding[left];
        const cy = y +| block.border[top] +| block.padding[top];
        const was_block = p.line_block;
        p.line_block = .{ .box = block, .x = x, .y = y };
        defer p.line_block = was_block;
        // Lines with no layer in them, as the walk for layers of the
        // stacking context they are painted in found them - an inside
        // marker is no box of theirs it walks -, are painted whole.
        const whole = only == null and p.coverage == null and !p.met_skipped and
            (block.marker == null or block.flags.marker_outside) and p.layered.get(block) == null;
        const owners = if (whole) null else try ownersOf(p.memory, ls);
        defer if (owners) |o| p.memory.free(u32, o);
        if (only == null) {
            if (block.line) |line_style| {
                if (hasBackground(line_style)) try p.firstLineBox(block, line_style, ls, cx, cy);
            }
        }
        const want: u32 = only orelse no_owner;
        // A `line-clamp` shows its first lines only, an ellipsis ending
        // the last; `text-overflow` one where a line reaches past the
        // block's end edge.
        const shown = @min(ls.lines.len, @as(usize, block.clamp_lines));
        const overflow_mark = textOverflowOf(block);
        for (ls.lines[0..shown], 0..) |ln, line_index| {
            // Saturating, as the layout's sizes are.
            const ly = cy +| ln.top;
            // In the piece of the columns it begins in.
            if (p.outsideSlice(cx, ly, 0)) continue;
            const frags = ls.fragments[ln.first..][0..ln.count];
            var cut: ?Cut = null;
            // The mark in the line's style: `::first-line`'s on the first.
            const line_style = if (line_index == 0 and frags.len > 0 and frags[0].first_line) block.line orelse block.style else block.style;
            if ((line_index + 1 == shown and block.clamp_lines != std.math.maxInt(u32)) or line_index + 1 == block.clamp_mark) {
                if (block.clamp_ellipsis) |mark| cut = try p.cutLine(block, line_style, ls, frags, breakEnding(ls, line_index), mark, false, ln.rtl, null);
            } else if (overflow_mark) |mark| {
                cut = try p.cutLine(block, line_style, ls, frags, null, mark, true, ln.rtl, null);
            }
            // `::first-line`'s opacity: the line laid down as one.
            const faded = only == null and line_index == 0 and frags.len > 0 and frags[0].first_line and block.line != null and
                try p.openFaded(block, block.line.?, cx, ly);
            // A line with text read from right to left painted in the
            // order its fragments stand, as Blink paints a line in its
            // visual order: where two meet, what is painted later lies
            // over the other as it does in a line of the same text not
            // reordered.
            var order: [most_in_order]u16 = undefined;
            const in_order = visualOrder(frags, &order);
            // The mark where the line is cut goes with it in that order,
            // before what stands right of it; else after the line.
            var marked = false;
            for (0..frags.len) |k| {
                const at: usize = if (in_order) |o| o[k] else k;
                const f = frags[at];
                const index = ln.first + at;
                if (in_order != null and !marked and !faded and want == no_owner) {
                    if (cut) |c| {
                        if (c.x < f.x) {
                            marked = true;
                            try p.lineMark(c, block, line_style, cx, ly +| ln.baseline);
                        }
                    }
                }
                // The box of a fragment a few on asked of memory now, so
                // that it is at hand when its turn comes: what a line
                // does for one is more than the processor looks ahead.
                if (index + ahead < ls.fragments.len) fetchAhead(ls.items[ls.fragments[index + ahead].item].box);
                const own = if (owners) |o| o[f.item] else no_owner;
                // As coverage, what is in an inline box painted as a
                // layer of its own too: its glyphs are the block's.
                if (own != want and p.coverage == null) continue;
                const item = ls.items[f.item];
                const b = item.box;
                // What the ellipsis takes the place of is not shown: on
                // the line's end side of where it cuts, its right where
                // the line reads from left to right, its left where from
                // right to left.
                var fx = f.x;
                var width = f.width;
                var start = f.start;
                var end = f.end;
                if (cut) |c| {
                    if (f.kind != .out) {
                        const gone = if (c.rtl) f.x + f.width <= c.at else f.x >= c.at;
                        if (gone) continue;
                        const across = if (c.rtl) f.x < c.at else f.x + f.width > c.at;
                        if (across) {
                            const room = if (c.rtl) f.x + f.width - c.at else c.at - f.x;
                            switch (f.kind) {
                                .atomic => continue,
                                .box => width = room,
                                .text => {
                                    const kept = p.keptOf(ls, f, room, false, c.rtl) orelse continue;
                                    start = kept.start;
                                    end = kept.end;
                                    width = kept.width;
                                },
                                .out => {},
                            }
                            if (c.rtl) fx = f.x + f.width - width;
                        }
                    }
                }
                switch (f.kind) {
                    .box => try p.decorate(b, fragmentStyle(b, f), cx +| fx, ly +| f.y, width, f.height, .{ true, f.right_edge and fx +| width == f.x +| f.width, true, f.left_edge and fx == f.x }, wholeOf(ls, index, cx +| f.x, ly +| f.y)),
                    .atomic => if (!isLayer(b) or p.coverage != null) try p.atomically(b, x +| b.x, y +| b.y),
                    .out => {},
                    .text => {
                        const st = item.style;
                        if (b.flags.hidden or textHidden(st)) continue;
                        const face = item.face.?;
                        const colour = textColourOf(st);
                        // Its decorations' insets from the run it is in.
                        const deco_was = p.deco_at;
                        p.deco_at = .{ .ls = ls, .index = @intCast(index), .cx = cx };
                        defer p.deco_at = deco_was;
                        var spacing = p.spacingIn(st);
                        spacing.word += f.word_spacing;
                        const text = Item{
                            .kind = .text,
                            .box = b,
                            .x = cx +| fx,
                            .y = ly +| f.y -| face.metrics.ascent,
                            .width = width,
                            .height = face.metrics.ascent + face.metrics.descent,
                            .colour = colour,
                            .font = face.font,
                            .text = ls.text[start..end],
                            .baseline = ly +| f.y,
                            .spacing = spacing,
                            .lines = ls,
                            .fragment = @intCast(index),
                            .rtl = f.rtl(),
                            .join_before = f.join_before and start == f.start,
                            .join_after = f.join_after and end == f.end,
                            .around_before = if (start == f.start) f.around_before else 0,
                            .around_after = if (end == f.end) f.around_after else 0,
                        };
                        // A summary's marker: its triangle drawn, as Blink
                        // draws it, the font's character or none; a
                        // counter's in a disclosure style too, as Blink
                        // paints a counter that is a symbol (since 1.71).
                        var drawn = text;
                        if (b.parent != null and (b.parent.?.pseudo == .marker or counterSymbol(b, text.text)) and p.coverage == null and p.fx != null) {
                            // Its square as Blink sizes it: 0.66 of the
                            // font's size, its bottom on the baseline, at
                            // the marker's start (since 1.71).
                            if (disclosureOf(text.text)) |towards| {
                                const advance = p.layout.fonts.width(face.font, text.text[0..3], .{});
                                const side = disclosureSide(face);
                                const gx = if (f.rtl()) cx +| fx +| width -| side else cx +| fx;
                                try p.addWidget(b, gx, ly +| f.y -| side, side, side, disclosureWidget(towards, colour));
                                drawn.text = text.text[3..];
                                drawn.around_before = 0;
                                // A marker's square as wide as all of it
                                // (`line.symbolWidth`): the rest of no
                                // width (since 1.71).
                                const used = if (symbolMarker(b.parent.?)) @min(advance, width) else advance;
                                if (!f.rtl()) drawn.x += used;
                                drawn.width = @max(drawn.width - used, 0);
                            }
                        }
                        // A marker's disc, circle or square, as Blink
                        // paints it (since 1.71).
                        if (b.parent != null and b.parent.?.pseudo == .marker and p.coverage == null and p.fx != null) {
                            if (bulletOf(b.parent.?.style, text.text)) |bullet| {
                                const length = std.unicode.utf8ByteSequenceLength(text.text[0]) catch 1;
                                const advance = p.layout.fonts.width(face.font, text.text[0..length], .{});
                                try p.bulletShape(b, bullet, face, cx +| fx, cx +| fx +| width, ly +| f.y, f.rtl(), colour);
                                drawn.text = text.text[length..];
                                drawn.around_before = 0;
                                const used = @min(advance, width);
                                if (!f.rtl()) drawn.x += used;
                                drawn.width = @max(drawn.width - used, 0);
                            }
                        }
                        // As coverage the glyphs and their lines, no shadow.
                        if (p.coverage == null) try p.textShadows(b, st, drawn, !f.tab, face, cx +| fx, ly +| f.y, width, f.first_line);
                        const caret = if (p.caret) |c| (if (b.node == c.node and p.coverage == null and (b.pseudo == .value or b.pseudo == .placeholder)) c else null) else null;
                        if (caret) |c| try p.fieldMarks(b, ls, f, text, c, false);
                        // Its underlines and overlines under its glyphs,
                        // its lines through over them (since 1.73).
                        p.coverage_lines = p.coverage != null;
                        defer p.coverage_lines = false;
                        p.deco_pass = .under;
                        try p.decorations(b, face, cx +| fx, ly +| f.y, width, f.first_line);
                        p.deco_pass = .all;
                        p.coverage_lines = false;
                        // A tab is room, with the text's lines across it.
                        if (!f.tab and drawn.text.len > 0) try p.addText(st, drawn);
                        if (!f.tab) try p.emphasisMarks(b, st, face, text.text, spacing, f.rtl(), cx +| fx, ly +| f.y, width, false, @intCast(index));
                        if (caret) |c| try p.fieldMarks(b, ls, f, text, c, true);
                        p.coverage_lines = p.coverage != null;
                        p.deco_pass = .through;
                        defer p.deco_pass = .all;
                        try p.decorations(b, face, cx +| fx, ly +| f.y, width, f.first_line);
                    },
                }
            }
            if (faded) try p.add(.{ .kind = .ungroup, .box = block, .x = 0, .y = 0 });
            if (want != no_owner or marked) continue;
            if (cut) |c| try p.lineMark(c, block, line_style, cx, ly +| ln.baseline);
        }
    }

    /// The mark a line is cut for (`cutLine`), in the block's font and
    /// colour on the line's baseline, the line's content box's left at
    /// `cx`.
    fn lineMark(p: *Painter, c: Cut, block: *const Box, line_style: *const css.Style, cx: i32, baseline: i32) Error!void {
        if (block.flags.hidden or textHidden(line_style)) return;
        try p.addMark(c, block, line_style, cx +| c.x, baseline);
    }

    /// Where a line is cut for `mark` - `block-ellipsis` or
    /// `text-overflow`'s - at the block's end edge: where what is shown
    /// of it ends and the mark goes. For `text-overflow` (`overflows`),
    /// only a line that reaches past the edge is; a clamp's last line
    /// has the mark after its content where that leaves room for it.
    /// Characters and atomic boxes go whole, as many as the mark needs
    /// (CSS Overflow 3's 3.1). The end is the line's: its left where it
    /// reads from right to left (`rtl`), as Blink's `NGLineTruncator`
    /// takes it - each paragraph's own under `unicode-bidi: plaintext`.
    ///
    /// Down columns (`column`, since 1.29) `frags` are the line's along
    /// it - `x` and `width` where each runs from the line-left end -, the
    /// mark set as `column` says, and the edge the block's content box's
    /// end down the column.
    ///
    /// A clamp's mark that fits goes where what it is put after ends, as
    /// Blink's `NGLineTruncator` places it next to that child (since
    /// 1.56): the `<br>` the line ends with (`ending`) - past the inline
    /// boxes ended before it, with their end margins -, else the text or
    /// atomic box reaching furthest, an inline box's end padding,
    /// border and margin after that under the mark.
    fn cutLine(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, frags: []const box_mod.Fragment, ending: ?*const Box, mark: []const u8, overflows: bool, rtl: bool, column: ?seam.Orientation) Error!?Cut {
        return cutIn(p.layout, block, st, ls, frags, ending, mark, overflows, rtl, column);
    }

    /// `cutLine` measured in `layout`'s fonts, for `endMark` as well
    /// (since 1.56): with the fragment the mark is put after - the one
    /// shown furthest towards the line's end -, or whether it follows
    /// the `<br>` the line ends with.
    fn cutIn(layout: *flow.Layout, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, frags: []const box_mod.Fragment, ending: ?*const Box, mark: []const u8, overflows: bool, rtl: bool, column: ?seam.Orientation) Error!?Cut {
        const face = try layout.face(st.font);
        const spacing = spacingOf(layout, st);
        const mark_width = layout.fonts.lengthIn(face.font, mark, spacing, column, false);
        const edge = if (column != null) block.contentHeight() else block.contentWidth();
        const far = std.math.maxInt(i32) / 4;
        // Its lines moved right by as far as they reach left past its
        // scrollport, for it to be scrolled back to (`Scroll.lead`,
        // since 1.49): measured from where they were.
        const shift: i32 = if (column == null) (if (block.scroll) |s| s.lead else 0) else 0;
        const cut = Cut{ .at = 0, .x = 0, .text = mark, .face = face, .width = mark_width, .rtl = rtl, .shift = shift };
        // Each fragment measured from the line's start side's edge - the
        // left, or the right where the line reads from right to left -:
        // how far the content reaches.
        var reach: i32 = 0;
        // The text or atomic box reaching furthest, the last of those as
        // far: what the mark follows, as Blink's `NGLineTruncator` puts
        // it after the last child it can.
        var last = Furthest{ .rtl = rtl };
        for (frags, 0..) |f, i| {
            if (f.kind == .out or f.hangs) continue;
            const r = if (rtl) edge - (f.x - shift) else (f.x - shift) + f.width;
            reach = @max(reach, r);
            if (f.kind == .atomic or (f.kind == .text and f.end > f.start)) last.offer(i, r);
        }
        if (overflows and reach <= edge) return null;
        const limit = edge - mark_width;
        if (!overflows) {
            // Where what it is put after ends: the `<br>`, else the text
            // or atomic box reaching furthest - else the line's end.
            const after_end = if (ending) |br| breakReach(ls, frags, br, edge, shift, rtl) else if (last.index != null) last.reach else reach;
            if (after_end <= limit) {
                var placed = cut.place(far, after_end, edge);
                if (ending == null) placed.after = last.index;
                placed.after_break = ending != null;
                return placed;
            }
        }
        // What fits before the mark.
        var shown = Furthest{ .rtl = rtl };
        for (frags, 0..) |f, i| {
            const near = if (rtl) edge - ((f.x - shift) + f.width) else (f.x - shift);
            const far_end = near + f.width;
            switch (f.kind) {
                .out, .box => {},
                .atomic => if (far_end <= limit) {
                    shown.offer(i, far_end);
                },
                .text => {
                    if (near >= limit) continue;
                    if (far_end <= limit) {
                        shown.offer(i, far_end);
                        continue;
                    }
                    const kept = keptIn(layout, ls, f, limit - near, false, rtl) orelse continue;
                    shown.offer(i, near + kept.width);
                },
            }
        }
        if (shown.reach > 0) {
            var placed = cut.place(limit, shown.reach, edge);
            placed.after = shown.index;
            return placed;
        }
        // The first character or atomic box of a line is cut off, not
        // taken away: the mark after it. The first is the one nearest
        // the line's start side.
        var first: ?usize = null;
        var first_near: i32 = far;
        for (frags, 0..) |f, i| {
            switch (f.kind) {
                .out, .box => {},
                .atomic, .text => {
                    if (f.kind == .text and f.end == f.start) continue;
                    const near = if (rtl) edge - ((f.x - shift) + f.width) else (f.x - shift);
                    if (near < first_near) {
                        first = i;
                        first_near = near;
                    }
                },
            }
        }
        if (first) |i| {
            const f = frags[i];
            const wide = if (f.kind == .atomic) f.width else if (keptIn(layout, ls, f, far, true, rtl)) |kept| kept.width else 0;
            var placed = cut.place(first_near + wide, first_near + wide, edge);
            placed.after = i;
            return placed;
        }
        return cut.place(limit, 0, edge);
    }

    /// The fragment of a line reaching furthest from its start side
    /// (`cutIn`): of those as far, the last towards its end - the
    /// right, the left where it reads from right to left -, offered in
    /// the order they stand from the left.
    const Furthest = struct {
        rtl: bool,
        index: ?usize = null,
        reach: i32 = 0,

        fn offer(f: *Furthest, i: usize, reach: i32) void {
            if (f.index != null and (reach < f.reach or (reach == f.reach and f.rtl))) return;
            f.index = i;
            f.reach = reach;
        }
    };

    /// The mark a line is cut for (`cutLine`) from `x` on the baseline
    /// at `baseline`: in runs of one level each, as the bidirectional
    /// algorithm finds them in it with the line's direction its
    /// paragraph's, put in the order they are drawn in (L2), each read
    /// in its direction - as Blink shapes a line's ellipsis in the
    /// line's direction.
    fn addMark(p: *Painter, c: Cut, block: *const Box, st: *const css.Style, x: i32, baseline: i32) Error!void {
        const fonts = p.layout.fonts;
        const spacing = spacingOf(p.layout, st);
        var one = Item{
            .kind = .text,
            .box = block,
            .x = x,
            .y = baseline - c.face.metrics.ascent,
            .width = c.width,
            .height = c.face.metrics.ascent + c.face.metrics.descent,
            .colour = textColourOf(st),
            .font = c.face.font,
            .text = c.text,
            .baseline = baseline,
            .spacing = spacing,
            .rtl = c.rtl,
        };
        // Only a mark with a letter that may read from right to left, or
        // in a line that does, has levels to find.
        var bidi = c.rtl;
        for (c.text) |byte| bidi = bidi or byte >= 0xD6;
        if (!bidi or c.text.len == 0) {
            one.rtl = false;
            return p.addText(st, one);
        }
        const levels = p.memory.alloc(u8, c.text.len) orelse return error.OutOfMemory;
        defer p.memory.free(u8, levels);
        if (!fonts.levels(c.text, if (c.rtl) .right_to_left else .left_to_right, levels)) @memset(levels, @intFromBool(c.rtl));
        // Its runs, in the order of the text.
        var runs: List(struct { start: u32, end: u32, level: u8 }) = .{};
        defer runs.deinit(p.memory);
        var start: u32 = 0;
        for (1..c.text.len + 1) |at| {
            if (at < c.text.len and levels[at] == levels[start]) continue;
            try runs.append(p.memory, .{ .start = start, .end = @intCast(at), .level = levels[start] });
            start = @intCast(at);
        }
        // L2: from the highest level down to the lowest odd one, each
        // stretch at that level or above reversed.
        const rs = runs.items();
        var highest: u8 = 0;
        var least: u8 = 0xFF;
        for (rs) |r| {
            highest = @max(highest, r.level);
            least = @min(least, r.level);
        }
        var level = highest;
        while (level >= (least | 1)) : (level -= 1) {
            var k: usize = 0;
            while (k < rs.len) {
                if (rs[k].level < level) {
                    k += 1;
                    continue;
                }
                var e = k;
                while (e < rs.len and rs[e].level >= level) e += 1;
                mem.reverse(@TypeOf(rs[0]), rs[k..e]);
                k = e;
            }
        }
        var at = x;
        for (rs) |r| {
            one.x = at;
            one.text = c.text[r.start..r.end];
            one.rtl = r.level & 1 != 0;
            one.width = fonts.widthRead(c.face.font, one.text, spacing, one.rtl);
            try p.addText(st, one);
            at += one.width;
        }
    }

    /// The part of text fragment `f` that shows in `room` from the side
    /// of the line a mark leaves - its left where the line reads from
    /// left to right (`rtl` false), its right where from right to left:
    /// the start of its text where it reads as the line does, its end
    /// where it reads the other way; whole characters, the first alone
    /// where `one`. Null for none.
    fn keptOf(p: *Painter, ls: *const box_mod.Lines, f: box_mod.Fragment, room: i32, one: bool, rtl: bool) ?Kept {
        return keptIn(p.layout, ls, f, room, one, rtl);
    }

    /// `keptOf` measured in `layout`'s fonts (since 1.56).
    fn keptIn(layout: *flow.Layout, ls: *const box_mod.Lines, f: box_mod.Fragment, room: i32, one: bool, rtl: bool) ?Kept {
        const item = ls.items[f.item];
        const face = item.face orelse return null;
        var spacing = spacingOf(layout, item.style);
        spacing.word += f.word_spacing;
        const text = ls.text[f.start..f.end];
        if (f.rtl() == rtl) {
            const fit = fitText(layout.fonts, face.font, text, spacing, room, one, f.rtl(), f.orientation());
            if (fit.len == 0) return null;
            return .{ .start = f.start, .end = f.start + @as(u32, @intCast(fit.len)), .width = fit.width };
        }
        const tail = fitTail(layout.fonts, face.font, text, spacing, room, one, f.rtl(), f.orientation());
        if (tail.start == text.len) return null;
        return .{ .start = f.start + @as(u32, @intCast(tail.start)), .end = f.end, .width = tail.width };
    }

    /// A block's first formatted line's own box (`::first-line`): its
    /// background behind the line's content, as high as its font.
    fn firstLineBox(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, cx: i32, cy: i32) Error!void {
        if (ls.lines.len == 0) return;
        const ln = ls.lines[0];
        const frags = ls.fragments[ln.first..][0..ln.count];
        if (frags.len == 0 or !frags[0].first_line) return;
        var from: i32 = std.math.maxInt(i32);
        var to: i32 = std.math.minInt(i32);
        for (frags) |f| {
            from = @min(from, f.x);
            to = @max(to, f.x + f.width);
        }
        const m = (try p.layout.face(st.font)).metrics;
        const area = Area{ .x = cx + from, .y = cy + ln.top + ln.baseline - m.ascent, .width = to - from, .height = m.ascent + m.descent };
        try p.background(block, st, area, all_sides, area, null);
    }

    /// The letter and word spacing of a text in `style` (`spacingOf`).
    fn spacingIn(p: *Painter, style: *const css.Style) seam.Spacing {
        if (p.spaced) |s| if (s.style == style) return s.spacing;
        const spacing = spacingOf(p.layout, style);
        p.spaced = .{ .style = style, .spacing = spacing };
        return spacing;
    }

    /// The lines its decorating boxes draw on a piece of text: each of
    /// its ancestors' `text-decoration-line` up to the flow root it is
    /// in, in that box's colour, at the place the text's font gives. On
    /// a block's first formatted line (`first`), as Blink has it: its
    /// inline boxes in their styles there; the blocks whose first line
    /// it is with the lines of their `::first-line` rules, all in the
    /// colour of the line's own box - the innermost block's `line` -
    /// where theirs is `currentcolor`.
    fn decorations(p: *Painter, text_box: *const Box, face: *const box_mod.Face, x: i32, baseline: i32, w: i32, first: bool) Error!void {
        const from = text_box.parent orelse return;
        for (p.bare) |kept| {
            const k = kept orelse continue;
            if (k.box == from and k.first == first) return;
        }
        var keys: [max_decorations]DecoKey = undefined;
        const n = decorationKeys(text_box, first, &keys);
        if (n == 0) {
            p.bare[p.bare_next] = .{ .box = from, .first = first };
            p.bare_next = (p.bare_next + 1) % p.bare.len;
            return;
        }
        // A line `text-fit` scaled (`line.Fit`, since 1.73): a block's
        // lines measured by its font at the scale, as Blink measures
        // them by the line's used font; an inline box's by its own.
        if (p.layout.fitted_fonts.len > 0) if (p.deco_at) |at| if (at.index < at.ls.fragments.len) {
            const scale = p.layout.fitOf(at.ls.items[at.ls.fragments[at.index].item].style.font);
            if (scale != 1) for (keys[0..n]) |*key| {
                if (key.box.kind != .@"inline") key.font = try p.layout.fittedFont(key.font, scale);
            };
        };
        // From the outermost decorating box in, each drawn over those
        // outside it, as Blink paints a text's applied decorations in
        // their order (since 1.73).
        var k = n;
        while (k > 0) {
            k -= 1;
            const key = keys[k];
            const i = k;
            var at_x = x;
            var long = w;
            const was = p.column_run;
            defer p.column_run = was;
            // A piece of no length - a space collapsed - draws none.
            if (p.layout.decoration_inset and p.deco_at != null and w > 0 and insetGiven(key.style.box.text_decoration_inset)) {
                const ends = p.insetsOf(key, n - 1 - i, w);
                if (p.column_run) |*run| {
                    // Down a column its line-left end is its top, its
                    // bottom read up (`sideways-lr`).
                    const up = p.deco_at.?.ls.frame == .lr_up;
                    run.y += if (up) ends[1] else ends[0];
                    run.length = @max(0, run.length - ends[0] - ends[1]);
                } else {
                    at_x += ends[0];
                    long = @max(0, long - ends[0] - ends[1]);
                }
            }
            p.under_baseline = if (p.column_run == null) p.decoratingBaseline(key, baseline) else null;
            defer p.under_baseline = null;
            _ = try p.decorationLines(key.box, key.style, key.font, key.style.box.text_decoration_line, key.colour, face, at_x, baseline, long);
        }
    }

    /// The baseline an underline of decorating box `key` is drawn from,
    /// on the line of the piece of text (`deco_at`) whose baseline is
    /// `baseline`: as Blink's `OffsetFromDecoratingBox` takes it - one
    /// line for all the text the box decorates, raised or lowered as it
    /// may be (since 1.73) -, an inline box's own baseline, its font's
    /// ascent below its content box's top; a block's, its line's.
    /// Null where the piece's line is not known.
    fn decoratingBaseline(p: *Painter, key: DecoKey, baseline: i32) ?i32 {
        const at = p.deco_at orelse return null;
        const ls = at.ls;
        if (at.index >= ls.fragments.len) return null;
        const row = lineOf(ls, at.index);
        if (row >= ls.lines.len) return null;
        const ln = ls.lines[row];
        // The line's top on the page.
        const top_y = baseline -| ls.fragments[at.index].y;
        const b = key.box;
        if (b.kind != .@"inline") return top_y +| ln.baseline;
        // The piece's own baseline where the boxes between it and the
        // decorating box are set on their parents' baselines; else its
        // own text's on the line; else where its content box puts it.
        const own = ls.items[ls.fragments[at.index].item].box;
        var up: ?*const Box = own.parent;
        while (up) |u| : (up = u.parent) {
            if (u == b) return null;
            if (u.kind != .@"inline" or u.style.box.vertical_align.kind != .baseline) break;
        }
        var boxed: ?i32 = null;
        for (ls.fragments[ln.first..][0..ln.count]) |g| {
            const item = ls.items[g.item];
            if (g.kind == .text and item.box.parent == b and item.box.kind == .text) return top_y +| g.y;
            if (g.kind == .box and item.box == b and boxed == null) {
                const ascent = (p.layout.face(key.font) catch return null).metrics.ascent;
                boxed = top_y +| g.y +| b.border[top] +| b.padding[top] +| ascent;
            }
        }
        return boxed;
    }

    /// The decorating boxes of a piece of text in `text_box` that name a
    /// line, into `out` from the innermost out, each with the style it
    /// decorates in, the font its lines are measured by and their colour
    /// (`decorations`): its ancestors up to the flow root it is in. On a
    /// block's first formatted line (`first`), as Blink has it: its
    /// inline boxes in their styles there; the blocks whose first line
    /// it is with the lines of their `::first-line` rules, all in the
    /// colour of the line's own box - the innermost block's `line` -
    /// where theirs is `currentcolor`. How many.
    fn decorationKeys(text_box: *const Box, first: bool, out: *[max_decorations]DecoKey) usize {
        var n: usize = 0;
        const from = text_box.parent orelse return 0;
        var at: ?*const Box = from;
        // The blocks walked are those whose first line this is.
        var chain = first;
        var line_style: ?*const css.Style = null;
        // The root inline box of the block whose line this is: what a
        // block's lines are drawn by, as Blink propagates them to it
        // (its font the lines' measures, 1.72).
        var root_style: ?*const css.Style = null;
        while (at) |b| : (at = b.parent) {
            if (b.kind == .@"inline") {
                if (!b.flags.anonymous) {
                    const st = if (first) b.line orelse b.style else b.style;
                    addKey(out, &n, .{ .box = b, .style = st, .font = st.font, .colour = colourOf(st, st.box.text_decoration_color) });
                }
            } else {
                if (chain and line_style == null) line_style = b.line;
                const colours = if (chain) line_style orelse b.style else b.style;
                if (root_style == null) root_style = if (first) b.line orelse b.style else b.style;
                const root_font = root_style.?.font;
                if (!b.flags.anonymous) addKey(out, &n, .{ .box = b, .style = b.style, .font = root_font, .colour = colourOf(colours, b.style.box.text_decoration_color) });
                if (chain and b.flags.first_line_rules) {
                    if (b.line) |ln| addKey(out, &n, .{ .box = b, .style = ln, .font = root_font, .colour = colourOf(colours, ln.box.text_decoration_color) });
                }
                chain = chain and (b.flags.continues_line or (b.flags.anonymous and b.line != null));
            }
            if (stopsDecorations(b)) break;
        }
        return n;
    }

    fn addKey(out: *[max_decorations]DecoKey, n: *usize, key: DecoKey) void {
        const l = key.style.box.text_decoration_line;
        if (!(l.underline or l.overline or l.line_through) or n.* == out.len) return;
        out[n.*] = key;
        n.* += 1;
    }

    /// How far in from its line-left and its line-right end the lines of
    /// decoration `key` - the `outer`th of the text's from the outermost
    /// - start and end on the piece of text `deco_at` names, `w` long,
    /// in 64ths, as Chrome 159 insets them (Blink's
    /// `TextDecorationInfo::ResolveDecorationInsets`, since 1.73):
    /// `auto` half the lines' thickness, 1 to 2 pixels, at both ends of
    /// every piece; else, where the decorating box's
    /// `box-decoration-break` is `slice`, its insets - a percentage of
    /// the run its lines go on unbroken, the pieces beside it in the
    /// order they stand, on its line and on into the lines before and
    /// after, that are decorated alike, and at least all of its text
    /// node - from the run's ends: a positive
    /// one what of it reaches past the pieces before, a negative one on
    /// the first piece alone; where it is `clone`, a percentage of the
    /// piece, at an end where the piece beside it is not a text decorated
    /// alike. Swapped where the text reads from right to left.
    fn insetsOf(p: *Painter, key: DecoKey, outer: usize, w: i32) [2]i32 {
        const at = p.deco_at.?;
        const ls = at.ls;
        const given = key.style.box.text_decoration_inset;
        const f = ls.fragments[at.index];
        const item = ls.items[f.item];
        var ends: [2]i32 = .{ 0, 0 };
        if (given.auto) {
            const m = (p.layout.face(key.font) catch return ends).metrics;
            const thickness = p.decorationThickness(key.style, m, seam.fromPx(key.font.size));
            const auto = std.math.clamp(@divTrunc(thickness, 2), seam.unit, 2 * seam.unit);
            return .{ auto, auto };
        }
        const vertical = ls.frame.vertical();
        const slice = !key.style.columns.decoration_clone;
        // The leaves before the piece and after it, nearest first - its
        // line's texts and atomic boxes in the order they stand, and for
        // `slice` on into the lines before and after, as Blink's
        // `MoveToPreviousInlineLeaf` walks them -, while they carry the
        // decoration on.
        var before: i32 = 0;
        var after: i32 = 0;
        var prev_alike = false;
        var next_alike = false;
        for ([2]bool{ false, true }) |forward| {
            var k = at.index;
            var nearest = true;
            while (leafBeside(ls, k, forward, slice)) |next| : (k = next) {
                const alike = p.continuesRun(ls, next, key, outer);
                if (nearest) {
                    nearest = false;
                    // Beside it on its line, a text with some length.
                    const on_line = alike and lengthOf(ls.fragments[next], vertical) > 0 and lineOf(ls, next) == lineOf(ls, at.index);
                    if (forward) next_alike = on_line else prev_alike = on_line;
                }
                if (!alike or !slice) break;
                if (forward) after += lengthOf(ls.fragments[next], vertical) else before += lengthOf(ls.fragments[next], vertical);
            }
        }
        if (slice) {
            // At least the rest of its text node, on every line.
            var node_before: i32 = 0;
            var node_after: i32 = 0;
            for (ls.fragments, 0..) |g, k| {
                if (g.kind != .text or ls.items[g.item].box != item.box or k == at.index) continue;
                if (k < at.index) node_before += lengthOf(g, vertical) else node_after += lengthOf(g, vertical);
            }
            before = @max(before, node_before);
            after = @max(after, node_after);
            const total = before + w + after;
            ends[0] = insetForPiece(p.layout.length(given.start, total), before);
            ends[1] = insetForPiece(p.layout.length(given.end, total), after);
        } else {
            if (prev_alike and next_alike) return ends;
            if (!prev_alike) ends[0] = p.layout.length(given.start, w);
            if (!next_alike) ends[1] = p.layout.length(given.end, w);
        }
        if (item.style.text.direction == .rtl) std.mem.swap(i32, &ends[0], &ends[1]);
        return ends;
    }

    /// Whether leaf `k` of a line is a piece of text whose `outer`th
    /// decoration from the outermost is `key`'s, as Blink's
    /// `AppliedTextDecoration` compares them: the same lines, style,
    /// colour, thickness, underline offset, inset and
    /// `box-decoration-break`.
    fn continuesRun(p: *Painter, ls: *const box_mod.Lines, k: u32, key: DecoKey, outer: usize) bool {
        _ = p;
        const g = ls.fragments[k];
        if (g.kind != .text) return false;
        var keys: [max_decorations]DecoKey = undefined;
        const n = decorationKeys(ls.items[g.item].box, g.first_line, &keys);
        if (outer >= n) return false;
        const other = keys[n - 1 - outer];
        if (other.box == key.box and other.style == key.style) return true;
        const a = key.style;
        const z = other.style;
        return other.colour == key.colour and
            @as(u8, @bitCast(a.box.text_decoration_line)) == @as(u8, @bitCast(z.box.text_decoration_line)) and
            a.box.text_decoration_style == z.box.text_decoration_style and
            std.meta.eql(a.box.text_decoration_thickness, z.box.text_decoration_thickness) and
            std.meta.eql(a.text.text_underline_offset, z.text.text_underline_offset) and
            std.meta.eql(a.box.text_decoration_inset, z.box.text_decoration_inset) and
            a.columns.decoration_clone == z.columns.decoration_clone;
    }

    /// The lines `lines_` names on a piece of text, in `colour`, its
    /// decorating box `b` in the style `deco` - its own, or its first
    /// line's -, measured by the font `font_of`: an inline box's own, a
    /// block's that of the root inline box of the block whose line it is,
    /// which Blink propagates them to. Whether it names any.
    ///
    /// As Chrome 159 draws them across a line (Blink's
    /// `TextDecorationInfo`, since 1.72), by the decorating box's style
    /// and that font, not the text's: as thick as its
    /// `text-decoration-thickness` - `auto` a tenth of its font size,
    /// `from-font` its font's underline's thickness, a length - or a
    /// percentage of its font size - rounded to whole pixels -, a pixel
    /// at least, and drawn as many whole pixels thick as that holds; an
    /// underline its `text-underline-offset` below the baseline, rounded,
    /// or for `auto` half its thickness rounded up, a pixel at least -
    /// from the font's own underline where `text-underline-position` is
    /// `from-font` -; a line through centred a third of its font's ascent
    /// above the baseline, its top on the nearest pixel, the half down;
    /// an overline growing up from the text's top, as Blink's
    /// `ComputeUnderlineOffsetForUnder` puts it (`kTextTop`).
    fn decorationLines(p: *Painter, b: *const Box, deco: *const css.Style, font_of: *const css.Font, named: css.DecorationLine, colour: u32, face: *const box_mod.Face, x: i32, baseline: i32, w: i32) Error!bool {
        if (!(named.underline or named.overline or named.line_through)) return false;
        // Those of the pass (`deco_pass`): the lines under the text, or
        // the line through it.
        var lines_ = named;
        switch (p.deco_pass) {
            .all => {},
            .under => lines_.line_through = false,
            .through => {
                lines_.underline = false;
                lines_.overline = false;
            },
        }
        if (!(lines_.underline or lines_.overline or lines_.line_through)) return true;
        const m = (try p.layout.face(font_of)).metrics;
        const em = seam.fromPx(font_of.size);
        const thickness = p.decorationThickness(deco, m, em);
        const rows = @max(seam.unit, @divFloor(thickness, seam.unit) * seam.unit);
        if (p.column_run) |run| {
            try p.columnDecorationLines(b, deco, lines_, colour, face, run, thickness, p.underlineBelow(deco, m, em, thickness), em);
            return true;
        }
        if (lines_.underline) {
            const from = p.under_baseline orelse baseline;
            // `under`: a pixel below the em box of the decorating box's
            // font, its offset further, as Blink's
            // `ComputeUnderlineOffsetForUnder` puts it (since 1.73).
            const below = if (deco.text.text_underline_position.under) underBelow: {
                const offset = deco.text.text_underline_offset;
                const by: i32 = if (offset.auto) 0 else seam.roundPixels(p.layout.length(offset.value, em));
                break :underBelow @divFloor(m.emBox(em)[1] + by, seam.unit) * seam.unit + seam.unit;
            } else p.underlineBelow(deco, m, em, thickness);
            try p.skippingInk(b, deco, face, baseline, x, from + below, w, thickness, colour, .under);
        }
        if (lines_.overline) try p.skippingInk(b, deco, face, baseline, x, baseline - m.ascent - rows, w, thickness, colour, .over);
        if (lines_.line_through) {
            const high = baseline - @divTrunc(m.ascent, 3) - @divTrunc(thickness, 2);
            try p.decorationLine(b, deco, x, @divFloor(high + seam.unit / 2, seam.unit) * seam.unit, w, thickness, colour, .through);
        }
        return true;
    }

    /// How far along the line `x` is from the start of the content of
    /// decorating box `b` on it, where a wavy line's pattern is begun so
    /// that it runs on unbroken across the pieces it decorates (Blink's
    /// `InlineOffsetFromDecoratingBox`): an inline box's part on the line
    /// - inside its border and padding where it begins there -, a
    /// block's content box. 0 down a column.
    fn alongDecorating(p: *Painter, b: *const Box, x: i32) i32 {
        const at = p.deco_at orelse return 0;
        if (p.column_run != null) return 0;
        var from = at.cx;
        if (b.kind == .@"inline") {
            const ls = at.ls;
            const row = lineOf(ls, at.index);
            if (row < ls.lines.len) {
                const ln = ls.lines[row];
                for (ls.fragments[ln.first..][0..ln.count]) |g| {
                    if (g.kind != .box or ls.items[g.item].box != b) continue;
                    from = at.cx +| g.x +| (if (g.left_edge) b.border[left] +| b.padding[left] else 0);
                    break;
                }
            }
        }
        return x -| from;
    }

    /// An underline or an overline (`decorationLine`) cut where the
    /// glyphs of the piece of text it is drawn on (`deco_at`, in `face`,
    /// its baseline `baseline`) cross it, as Blink's
    /// `TextPainter::ClipDecorationLine` cuts it for the text's
    /// `text-decoration-skip-ink` (since 1.73): `none` not; `auto` each
    /// glyph's span across the band of the line's bounds less half a
    /// pixel at top and bottom (`seam.Fonts.intercepts`) - but a CJK
    /// character's, a slash's, a backslash's or a low line's -, widened
    /// by the line's thickness at both ends, 13 pixels at most, its ends
    /// on the nearest whole pixels; `all` the CJK characters' too. One
    /// item with the pieces left (`decorationPieces`), as Blink clips
    /// the one line it draws; an item for each where the painter keeps
    /// no effects.
    fn skippingInk(p: *Painter, b: *const Box, deco: *const css.Style, face: *const box_mod.Face, baseline: i32, x: i32, y: i32, w: i32, thickness: i32, colour: u32, which: LineSide) Error!void {
        const at = p.deco_at orelse return p.decorationLine(b, deco, x, y, w, thickness, colour, which);
        const f = at.ls.fragments[at.index];
        const item = at.ls.items[f.item];
        const skip = item.style.text.text_decoration_skip_ink;
        if (skip == .none or p.column_run != null or f.kind != .text or w <= 0) return p.decorationLine(b, deco, x, y, w, thickness, colour, which);
        const text = at.ls.text[f.start..f.end];
        var spacing = p.spacingIn(item.style);
        spacing.word += f.word_spacing;
        const band = decorationBounds(deco.box.text_decoration_style, y, thickness, which);
        var cuts: [most_cuts][2]i32 = undefined;
        // The text's left: the fragment's.
        const cut_n = p.inkCuts(face, skip == .auto, text, spacing, f.rtl(), band[0] - baseline, band[1] - baseline, thickness, at.cx +| f.x, null, &cuts);
        if (cut_n == 0) return p.decorationLine(b, deco, x, y, w, thickness, colour, which);
        var pieces: [most_cuts + 1][2]i32 = undefined;
        const n = piecesBetween(cuts[0..cut_n], x, w, &pieces);
        if (n == 0) return;
        if (n == 1 and pieces[0][0] == 0 and pieces[0][1] == w) return p.decorationLine(b, deco, x, y, w, thickness, colour, which);
        if (p.fx != null and p.coverage == null) return p.decorationPieces(b, deco, x, y, w, thickness, colour, which, pieces[0..n]);
        for (pieces[0..n]) |piece| try p.decorationLine(b, deco, x +| piece[0], y, piece[1] - piece[0], thickness, colour, which);
    }

    /// Pieces of a line (`decorationPieces`) kept with the effects
    /// (`fx.Store.pieces`): where they are. None for none.
    fn keepPieces(p: *Painter, pieces: []const [2]i32) Error![2]u32 {
        const store = p.fx orelse return .{ 0, 0 };
        if (pieces.len == 0) return .{ 0, 0 };
        const start: u32 = @intCast(store.pieces.len);
        for (pieces) |piece| try store.pieces.append(p.memory, piece);
        return .{ start, @intCast(pieces.len) };
    }

    /// Pieces of a line from `start` (64ths) kept with the effects as an
    /// effect's (`fx.DecoLine.pieces`): from `corner`, each end on the
    /// whole pixel it is drawn from, as a clip's is. None for none, or
    /// where none is left.
    fn wholePieces(p: *Painter, pieces: []const [2]i32, start: i32, corner: i32) Error![2]u32 {
        const store = p.fx orelse return .{ 0, 0 };
        const begun: u32 = @intCast(store.pieces.len);
        for (pieces) |piece| {
            const from = @divFloor(start +| piece[0] +| seam.unit / 2, seam.unit) * seam.unit -| corner;
            const to = @divFloor(start +| piece[1] +| seam.unit / 2, seam.unit) * seam.unit -| corner;
            if (to > from) try store.pieces.append(p.memory, .{ from, to });
        }
        return .{ begun, @as(u32, @intCast(store.pieces.len)) - begun };
    }

    /// A rectangle (`rect`) drawn only in the pieces `kept`
    /// (`Item.pieces`), along it across - down for `down` -; whole for
    /// none.
    fn rectIn(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32, kept: [2]u32, down: bool) Error!void {
        if (kept[1] == 0) return p.rect(box, x, y, w, h, colour);
        if (p.tint) |t| {
            if (t.colour >> 24 == 0 or w <= 0 or h <= 0) return;
            return p.add(.{ .kind = .rect, .box = box, .x = x +| t.dx, .y = y +| t.dy, .width = w, .height = h, .colour = t.colour, .ink = true, .pieces = kept, .vertical = down });
        }
        if (colour >> 24 == 0 or w <= 0 or h <= 0) return;
        try p.add(.{ .kind = .rect, .box = box, .x = x, .y = y, .width = w, .height = h, .colour = colour, .pieces = kept, .vertical = down });
    }

    /// Where a line `high` to `low` below the baseline of `text`
    /// (64ths; less than 0 above it) is cut for the ink of its glyphs
    /// (`skippingInk`): each glyph's span across the band less half a
    /// pixel at top and bottom - but with `auto` a character's that does
    /// not skip ink (`inkKept`) -, widened by `thickness`, 13 pixels at
    /// most, at both ends, on the nearest whole pixels; from `origin`
    /// on, or where the text is read up a column `length` long from
    /// `origin` (`up`), back from its end. Into `cuts`, in order: how
    /// many.
    noinline fn inkCuts(p: *Painter, face: *const box_mod.Face, auto: bool, text: []const u8, spacing: seam.Spacing, rtl: bool, high: i32, low: i32, thickness: i32, origin: i32, up: ?i32, cuts: *[most_cuts][2]i32) usize {
        // A text all of characters that skip no ink is not cut.
        if (auto) {
            var i: usize = 0;
            const any = while (i < text.len) {
                const r = utf8.read(text[i..]);
                if (skipsInk(r.char)) break true;
                i += @max(r.length, 1);
            } else false;
            if (!any) return 0;
        }
        var spans: [most_cuts]seam.Fonts.Span = undefined;
        const n = p.layout.fonts.intercepts(face.font, text, spacing, rtl, if (up == null) origin else 0, high + seam.unit / 2, low - seam.unit / 2, &spans);
        if (n == 0) return 0;
        // The spans of the characters whose ink a line does not skip
        // under `auto` taken out.
        if (auto) p.inkKept(face, text, spacing, rtl, spans[0..n]);
        const dilation = @min(thickness, 13 * seam.unit);
        var cut_n: usize = 0;
        for (spans[0..n]) |sp| {
            if (sp.to <= sp.from) continue;
            const from = if (up) |length| origin +| length -| sp.to else origin +| sp.from;
            const to = if (up) |length| origin +| length -| sp.from else origin +| sp.to;
            const l = @divFloor(from -| dilation +| seam.unit / 2, seam.unit) * seam.unit;
            const r = @divFloor(to +| dilation +| seam.unit / 2, seam.unit) * seam.unit;
            if (r > l) {
                // In order by their starts, as they come: insertion, a
                // small frame (`std.mem.sort`'s block sort keeps 4 KB).
                var k = cut_n;
                while (k > 0 and cuts[k - 1][0] > l) : (k -= 1) cuts[k] = cuts[k - 1];
                cuts[k] = .{ l, r };
                cut_n += 1;
            }
        }
        return cut_n;
    }

    /// A column's underline or overline (`columnDecorationLines`), its
    /// band `t` thick `from` across the line's baseline toward its over
    /// side, `thickness` its decoration's, on the `which` side of the
    /// text as Blink has it (an underline put on the over side is an
    /// overline to it); cut for the ink of the text's glyphs as across
    /// (`skippingInk`) where they are turned - set sideways, or mixed of
    /// characters that are all turned -, each piece in the line's style
    /// (`columnLine`).
    fn columnSkipping(p: *Painter, b: *const Box, deco: *const css.Style, face: *const box_mod.Face, run: ColumnRun, from: i32, t: i32, thickness: i32, colour: u32, which: LineSide) Error!void {
        const whole = .{ b, deco, run, from, t, thickness, colour, which, run.y, run.length };
        const d = p.deco_at orelse return @call(.auto, columnLine, .{p} ++ whole);
        const g = d.ls.fragments[d.index];
        const item = d.ls.items[g.item];
        const skip = item.style.text.text_decoration_skip_ink;
        if (skip == .none or run.orientation == .upright or g.kind != .text or run.text.len == 0 or run.length <= 0) return @call(.auto, columnLine, .{p} ++ whole);
        // Mixed: a text turned whole, its alphabetic baseline as far
        // under the column's middle line as half its ascent less its
        // descent, in whole pixels (graphics' `_column.rise`).
        var rise: i32 = 0;
        if (run.orientation == .mixed) {
            var i: usize = 0;
            while (i < run.text.len) {
                const r = utf8.read(run.text[i..]);
                if (r.char >= 0x1100) return @call(.auto, columnLine, .{p} ++ whole);
                i += @max(r.length, 1);
            }
            rise = @divFloor(@divFloor(face.metrics.ascent, seam.unit) - @divFloor(face.metrics.descent, seam.unit), 2) * seam.unit;
        }
        var spacing = p.spacingIn(item.style);
        spacing.word += g.word_spacing;
        var cuts: [most_cuts][2]i32 = undefined;
        const up = d.ls.frame == .lr_up;
        // The line's bounds across, below the baseline as across: a
        // wavy one's ribbon, a double one's two bands.
        const style = deco.box.text_decoration_style;
        const band = decorationBounds(style, -(from + t), thickness, which);
        const cut_n = p.inkCuts(face, skip == .auto, run.text, spacing, g.rtl(), band[0] - rise, band[1] - rise, t, run.start, if (up) run.whole else null, &cuts);
        if (cut_n == 0) return @call(.auto, columnLine, .{p} ++ whole);
        var pieces: [most_cuts + 1][2]i32 = undefined;
        const n = piecesBetween(cuts[0..cut_n], run.y, run.length, &pieces);
        if (n == 0) return;
        if (n == 1 and pieces[0][0] == 0 and pieces[0][1] == run.length) return @call(.auto, columnLine, .{p} ++ whole);
        if (p.fx != null and p.coverage == null) return p.columnPieces(b, deco, run, from, t, thickness, colour, which, run.y, run.length, pieces[0..n]);
        for (pieces[0..n]) |piece| try p.columnLine(b, deco, run, from, t, thickness, colour, which, run.y +| piece[0], piece[1] - piece[0]);
    }

    /// A column's line of a decoration (`columnSkipping`), from `y` down
    /// `length` long, in its style as across (`decorationLine`) turned
    /// onto the column as Blink turns a vertical text's frame - clockwise,
    /// counterclockwise in `sideways-lr` -: `solid` its band; `double` a
    /// second band the thickness and a pixel further from the text, on
    /// the nearest pixel; `dotted`, `dashed` and `wavy` as `fx.drawDeco`
    /// draws them turned (since 1.73).
    fn columnLine(p: *Painter, b: *const Box, deco: *const css.Style, run: ColumnRun, from: i32, t: i32, thickness: i32, colour: u32, which: LineSide, y: i32, length: i32) Error!void {
        return p.columnPieces(b, deco, run, from, t, thickness, colour, which, y, length, &.{});
    }

    /// A column's line (`columnLine`) drawn only in `pieces` of it, from
    /// `y` down (64ths) - all of it for none -, where it is cut for the
    /// ink of its text (`columnSkipping`): one item.
    fn columnPieces(p: *Painter, b: *const Box, deco: *const css.Style, run: ColumnRun, from: i32, t: i32, thickness: i32, colour: u32, which: LineSide, y: i32, length: i32, pieces: []const [2]i32) Error!void {
        const at = run.band(from, t);
        const style = deco.box.text_decoration_style;
        const away = thickness + seam.unit;
        // A frame's y down - toward the under side - is the page's left
        // turned clockwise, its right counterclockwise.
        const across: i32 = if (run.right) -1 else 1;
        switch (style) {
            .solid => return p.rectIn(b, at, y, t, length, colour, try p.keepPieces(pieces), true),
            .double => {
                const kept = try p.keepPieces(pieces);
                try p.rectIn(b, at, y, t, length, colour, kept, true);
                const off = switch (which) {
                    .under => away,
                    .over => -away,
                    .through => @divFloor(away, seam.unit) * seam.unit,
                };
                return p.rectIn(b, @divFloor(at + across * off + seam.unit / 2, seam.unit) * seam.unit, y, t, length, colour, kept, true);
            },
            .dotted, .dashed, .wavy => {},
        }
        const store = p.fx orelse return p.rect(b, at, y, t, length, colour);
        if (p.coverage != null) return p.rect(b, at, y, t, length, colour);
        var colour_ = colour;
        var dx: i32 = 0;
        var dy: i32 = 0;
        if (p.tint) |tint| {
            colour_ = tint.colour;
            dx = tint.dx;
            dy = tint.dy;
        }
        if (colour_ >> 24 == 0 or length <= 0) return;
        const shift: i32 = if (style == .wavy) switch (which) {
            .under => away,
            .over => -away,
            .through => 0,
        } else 0;
        // The page's box about the line, on whole pixels.
        const reach = (if (style == .wavy) 4 * thickness + 8 * seam.unit else thickness + 2 * seam.unit) + @as(i32, @intCast(@abs(shift)));
        const l = @divFloor(at +| dx -| reach, seam.unit) - 1;
        const t_row = @divFloor(y +| dy, seam.unit) - 2;
        const r = @divFloor(at +| dx +| t +| reach, seam.unit) + 2;
        const b_row = @divFloor(y +| dy +| length, seam.unit) + 3;
        const cx = l *| seam.unit;
        const cy = t_row *| seam.unit;
        // The line's rectangle in its turned frame, from the item's
        // corner: along from its line-left end, its top the band's edge
        // on the over side.
        const fx: i32 = if (run.right) y +| dy -| cy else cy -| (y +| dy +| length);
        const fy: i32 = (if (run.right) cx -| (at +| dx +| t) else at +| dx -| cx) + shift;
        // The pieces down the page on whole pixels from the item's top,
        // moved with the line.
        const kept = try p.wholePieces(pieces, y +| dy, cy);
        if (pieces.len > 0 and kept[1] == 0) return;
        const index = try store.add(p.memory, .{ .deco = .{
            .x = toPx(fx),
            .y = toPx(fy),
            .length = toPx(length),
            .thickness = toPx(thickness),
            .style = switch (style) {
                .dotted => .dotted,
                .dashed => .dashed,
                else => .wavy,
            },
            .turn = if (run.right) 1 else 2,
            .colour = colour_,
            .pieces = kept,
        } });
        try p.add(.{ .kind = .effect, .box = b, .x = cx, .y = cy, .width = (r -| l) *| seam.unit, .height = (b_row -| t_row) *| seam.unit, .effect = index, .ink = p.tint != null });
    }

    /// The spans of `spans` (`seam.Fonts.intercepts`, across `text`)
    /// of characters whose ink an underline does not skip under
    /// `text-decoration-skip-ink: auto` (Blink's
    /// `CanTextDecorationSkipInk`) - CJK ideographs and symbols, Hangul,
    /// Linear B's ideograms, `/`, `\` and `_` - made empty: those whose
    /// middle is within one, every one of them along the text.
    fn inkKept(p: *Painter, face: *const box_mod.Face, text: []const u8, spacing: seam.Spacing, rtl: bool, spans: []seam.Fonts.Span) void {
        const fonts = p.layout.fonts;
        var total: ?i32 = null;
        // The width of the text before the character, where it was
        // measured for the one before it.
        var before: ?i32 = null;
        var i: usize = 0;
        while (i < text.len) {
            const r = utf8.read(text[i..]);
            const next = i + @max(r.length, 1);
            if (skipsInk(r.char)) {
                before = null;
                i = next;
                continue;
            }
            const a = before orelse fonts.widthRead(face.font, text[0..i], spacing, rtl);
            const z = fonts.widthRead(face.font, text[0..next], spacing, rtl);
            before = z;
            if (rtl and total == null) total = fonts.widthRead(face.font, text, spacing, rtl);
            const k: [2]i32 = if (rtl) .{ total.? - z, total.? - a } else .{ a, z };
            for (spans) |*sp| {
                const mid = @divTrunc(sp.from + sp.to, 2);
                if (sp.to > sp.from and mid >= k[0] and mid < k[1]) sp.to = sp.from;
            }
            i = next;
        }
    }

    /// A line of a text decoration, its rectangle from (`x`, `y`) `w`
    /// long and `thickness` thick, in its decorating style's
    /// `text-decoration-style`, as Blink's `DecorationLinePainter` draws
    /// it (since 1.73): `solid` as many whole pixels thick as the
    /// thickness holds, one at least; `double` that and a second as
    /// thick, the thickness and a pixel further from the text -
    /// below an underline, above an overline, below a line through by
    /// whole pixels -, on the nearest pixel; `dotted`, `dashed` and
    /// `wavy` as `fx.drawDeco` draws them, a wavy one the thickness and
    /// a pixel off the text too (the middle of a line through). Where
    /// no effects are drawn, solid.
    fn decorationLine(p: *Painter, b: *const Box, deco: *const css.Style, x: i32, y: i32, w: i32, thickness: i32, colour: u32, which: LineSide) Error!void {
        return p.decorationPieces(b, deco, x, y, w, thickness, colour, which, &.{});
    }

    /// A decoration's line (`decorationLine`) drawn only in `pieces` of
    /// it, from `x` (64ths) - all of it for none -, where it is cut for
    /// the ink of its text (`skippingInk`): one item, the pieces kept
    /// with the effects (`fx.Store.pieces`), as Blink clips the one line
    /// it draws (since 1.73).
    fn decorationPieces(p: *Painter, b: *const Box, deco: *const css.Style, x: i32, y: i32, w: i32, thickness: i32, colour: u32, which: LineSide, pieces: []const [2]i32) Error!void {
        const rows = @max(seam.unit, @divFloor(thickness, seam.unit) * seam.unit);
        const style = deco.box.text_decoration_style;
        const away = thickness + seam.unit;
        switch (style) {
            .solid => return p.rectIn(b, x, y, w, rows, colour, try p.keepPieces(pieces), false),
            .double => {
                const kept = try p.keepPieces(pieces);
                try p.rectIn(b, x, y, w, rows, colour, kept, false);
                const off = switch (which) {
                    .under => away,
                    .over => -away,
                    .through => @divFloor(away, seam.unit) * seam.unit,
                };
                return p.rectIn(b, x, @divFloor(y + off + seam.unit / 2, seam.unit) * seam.unit, w, rows, colour, kept, false);
            },
            .dotted, .dashed, .wavy => {},
        }
        const store = p.fx orelse return p.rect(b, x, y, w, rows, colour);
        if (p.coverage != null) return p.rect(b, x, y, w, rows, colour);
        var at_y = y;
        if (style == .wavy) at_y += switch (which) {
            .under => away,
            .over => -away,
            .through => 0,
        };
        var colour_ = colour;
        var dx: i32 = 0;
        var dy: i32 = 0;
        if (p.tint) |t| {
            colour_ = t.colour;
            dx = t.dx;
            dy = t.dy;
        }
        if (colour_ >> 24 == 0 or w <= 0) return;
        // Room for its dots and waves about the rectangle, on whole
        // pixels.
        const reach = if (style == .wavy) 4 * thickness + 8 * seam.unit else thickness + 2 * seam.unit;
        const l = @divFloor(x +| dx, seam.unit) - 2;
        const t = @divFloor(at_y +| dy -| reach, seam.unit);
        const r = @divFloor(x +| dx +| w, seam.unit) + 3;
        const bt = @divFloor(at_y +| dy +| thickness +| reach, seam.unit) + 1;
        // The pieces across on whole pixels from the item's left, moved
        // with the line.
        const kept = try p.wholePieces(pieces, x +| dx, l *| seam.unit);
        if (pieces.len > 0 and kept[1] == 0) return;
        const index = try store.add(p.memory, .{ .deco = .{
            .shift = if (style == .wavy) toPx(p.alongDecorating(b, x)) else 0,
            .x = toPx(x +| dx -| l *| seam.unit),
            .y = toPx(at_y +| dy -| t *| seam.unit),
            .length = toPx(w),
            .thickness = toPx(thickness),
            .style = switch (style) {
                .dotted => .dotted,
                .dashed => .dashed,
                else => .wavy,
            },
            .colour = colour_,
            .pieces = kept,
        } });
        try p.add(.{ .kind = .effect, .box = b, .x = l *| seam.unit, .y = t *| seam.unit, .width = (r -| l) *| seam.unit, .height = (bt -| t) *| seam.unit, .effect = index, .ink = p.tint != null });
    }
};

/// A text set down a column as the lines its decorations draw see it
/// (`Painter.column_run`): the line its glyphs stand on, where it runs
/// down the column, how far its font's line reaches toward the over and
/// the under side, which side the over side is, and how it stands.
const ColumnRun = struct {
    point: i32,
    y: i32,
    length: i32,
    over: i32,
    under: i32,
    /// The over side is the right: in all but `sideways-lr`.
    right: bool,
    orientation: seam.Orientation,
    /// The fragment's text set down the column, from `start` `whole`
    /// long: where its glyphs are, which its underline skips the ink of
    /// (`Painter.columnSkipping`).
    text: []const u8 = &.{},
    start: i32 = 0,
    whole: i32 = 0,

    /// The left of a band `t` thick from `from` toward the over side of
    /// the line the glyphs stand on.
    fn band(r: ColumnRun, from: i32, t: i32) i32 {
        return if (r.right) r.point + from else r.point - from - t;
    }
};

/// Whether the decorations of a box's ancestors stop at it, as Blink's
/// `StopPropagateTextDecorations` stops them (CSS Text Decoration 3's
/// 2.1, since 1.73): at an atomic inline-level box, a float, a box
/// positioned out of the flow, ruby's text; not at a block that is a
/// formatting context of its own - a flex or grid container, a table,
/// a box with a writing mode of its own, one that scrolls -, whose
/// in-flow children they go on to.
fn stopsDecorations(b: *const Box) bool {
    return b.kind == .inline_block or b.out != .none or b.flags.replaced or b.style.box.display.internal == .ruby_text;
}

/// The most places a line is cut for ink in a piece of text
/// (`Painter.inkCuts`).
const most_cuts = 128;

/// The pieces of a line from `start` `length` long (64ths) left between
/// `cuts`, in order by their starts (`Painter.inkCuts`): from `start`,
/// into `out`; how many.
fn piecesBetween(cuts: []const [2]i32, start: i32, length: i32, out: *[most_cuts + 1][2]i32) usize {
    var n: usize = 0;
    var from = start;
    const end = start +| length;
    var k: usize = 0;
    while (from < end) {
        while (k < cuts.len and cuts[k][1] <= from) k += 1;
        const to = if (k < cuts.len) @min(end, @max(from, cuts[k][0])) else end;
        if (to > from and n < out.len) {
            out[n] = .{ from - start, to - start };
            n += 1;
        }
        if (k >= cuts.len) break;
        from = @max(from, cuts[k][1]);
        k += 1;
    }
    return n;
}

/// Which line of a text's decorations (`Painter.decorationLine`).
const LineSide = enum { under, over, through };

/// Whether an underline skips a character's ink under
/// `text-decoration-skip-ink: auto` (Blink's `CanTextDecorationSkipInk`):
/// not a CJK ideograph or symbol (`justify.isCjk`), Hangul, Linear B's
/// ideograms, `/`, `\\` or `_`.
fn skipsInk(c: u32) bool {
    if (c == '/' or c == '\\' or c == '_') return false;
    if (justify.isCjk(c)) return false;
    return switch (c) {
        0x1100...0x11FF, 0x3130...0x318F, 0xAC00...0xD7AF, 0xA960...0xA97F, 0xD7B0...0xD7FF, 0x10080...0x100FF => false,
        else => true,
    };
}

/// The bounds across of a decoration's line in `style`, from `y` and
/// `thickness` thick (64ths), as Blink's `DecorationLinePainter::Bounds`
/// has them: a solid line's rectangle; a double one's with the second
/// line's; a dotted or dashed one's about the middle pixel row, its
/// thickness rounded; a wavy one's ribbon, whole pixels.
fn decorationBounds(style: css.DecorationStyle, y: i32, thickness: i32, which: LineSide) [2]i32 {
    const away = thickness + seam.unit;
    switch (style) {
        .solid => return .{ y, y + thickness },
        .double => {
            const off: i32 = switch (which) {
                .under => away,
                .over => -away,
                .through => @divFloor(away, seam.unit) * seam.unit,
            };
            return .{ @min(y, y + off), @max(y, y + off) + thickness };
        },
        .dotted, .dashed => {
            const t = @divFloor(thickness + seam.unit / 2, seam.unit) * seam.unit;
            const mid = @divFloor(y + @max(@divTrunc(thickness, 2), seam.unit / 2), seam.unit) * seam.unit;
            return .{ mid - @divTrunc(t, 2), mid + @divTrunc(t, 2) };
        },
        .wavy => {
            const tf = @max(1.0, @as(f32, @floatFromInt(thickness)) / seam.unit);
            const cp = 0.5 + @round(3 * tf + 0.5);
            const reach = 0.2887 * cp + tf / 2;
            const line_y = y + switch (which) {
                .under => away,
                .over => -away,
                .through => 0,
            };
            return .{ line_y + seam.fromPx(@floor(0.5 - reach)), line_y + seam.fromPx(@ceil(0.5 + reach)) };
        },
    }
}

/// The most decorating boxes a piece of text's lines are drawn for.
const max_decorations = 16;

/// A decorating box of a piece of text (`Painter.decorationKeys`): the
/// style it decorates in, the font its lines are measured by, their
/// colour.
const DecoKey = struct {
    box: *const Box,
    style: *const css.Style,
    font: *const css.Font,
    colour: u32,
};

/// The piece of text `Painter.decorations` draws the lines of
/// (`Painter.deco_at`): its block's lines and its fragment's index.
const DecoAt = struct {
    ls: *const box_mod.Lines,
    index: u32,
    /// The left of the block's content box on the page, across.
    cx: i32 = 0,
};

/// Whether a `text-decoration-inset` insets: `auto`, or an end not 0.
fn insetGiven(v: css.DecorationInset) bool {
    if (v.auto) return true;
    const zero = css.LengthPercentage{};
    return !(std.meta.eql(v.start, zero) and std.meta.eql(v.end, zero));
}

/// Where a leaf of a line stands along it, from its line-left end: its
/// left across; down a column its top, its bottom read up.
fn alongLine(g: box_mod.Fragment, vertical: bool, up: bool) i64 {
    if (!vertical) return g.x;
    return if (up) -@as(i64, g.y) - g.height else g.y;
}

/// The index of the line fragment `k` of `ls` is on.
fn lineOf(ls: *const box_mod.Lines, k: u32) usize {
    for (ls.lines, 0..) |ln, i| {
        if (k >= ln.first and k < ln.first + ln.count) return i;
    }
    return ls.lines.len;
}

/// The leaf of a line - a text or an atomic box - beside leaf `k` in
/// the order they stand along it, after it where `forward`; with
/// `across`, on into the line before or after where it has none on
/// its own. Null for none.
fn leafBeside(ls: *const box_mod.Lines, k: u32, forward: bool, across: bool) ?u32 {
    const vertical = ls.frame.vertical();
    const up = ls.frame == .lr_up;
    var row = lineOf(ls, k);
    if (row == ls.lines.len) return null;
    var from: i64 = alongLine(ls.fragments[k], vertical, up);
    var from_index: u32 = k;
    var fresh = false;
    while (true) {
        const ln = ls.lines[row];
        var best: ?u32 = null;
        var best_at: i64 = 0;
        for (ln.first..ln.first + ln.count) |j_| {
            const j: u32 = @intCast(j_);
            const g = ls.fragments[j];
            if (g.kind != .text and g.kind != .atomic) continue;
            const o = alongLine(g, vertical, up);
            if (!fresh) {
                const beyond = if (forward) (o > from or (o == from and j > from_index)) else (o < from or (o == from and j < from_index));
                if (!beyond) continue;
            }
            const nearer = if (best) |bj| (if (forward) (o < best_at or (o == best_at and j < bj)) else (o > best_at or (o == best_at and j > bj))) else true;
            if (nearer) {
                best = j;
                best_at = o;
            }
        }
        if (best) |j| return j;
        if (!across) return null;
        if (forward) {
            row += 1;
            if (row == ls.lines.len) return null;
        } else {
            if (row == 0) return null;
            row -= 1;
        }
        fresh = true;
        from = 0;
        from_index = 0;
    }
}

/// How long a leaf of a line is along it.
fn lengthOf(g: box_mod.Fragment, vertical: bool) i32 {
    return if (vertical) g.height else g.width;
}

/// A piece's inset at an end, from the run's (Blink's
/// `ResolveInsetForFragment`): a negative one at the run's first piece
/// alone, a positive one what reaches past the `before` before it.
fn insetForPiece(inset: i32, before: i32) i32 {
    if (inset <= 0) return if (before == 0) inset else 0;
    return @max(inset - before, 0);
}

/// Where a fragment of a line set down a column begins along it, from
/// its line-left end: its top - its bottom, in `sideways-lr`.
fn alongOf(g: box_mod.Fragment, high: i32, up: bool) i32 {
    return if (up) high - g.y - g.height else g.y;
}

/// Whether a box's text is in Japanese or Korean (`lang`), whose
/// underline in a column is at its right by default, as Blink's
/// `ResolveUnderlinePosition` puts it for kana and Hangul - Mongolian's
/// at the left, as Chrome 159 draws it (1.73), though CSS Text
/// Decoration 3's 2.6 has it at the right.
fn underlineRight(b: *const Box) bool {
    var at = b.node;
    while (at) |n| : (at = n.parent) {
        if (n.kind != tree.ELEMENT) continue;
        const lang = std.mem.span(states.languageOf(n) orelse continue);
        const primary = lang[0 .. std.mem.indexOfScalar(u8, lang, '-') orelse lang.len];
        for ([_][]const u8{ "ja", "ko" }) |one| {
            if (std.ascii.eqlIgnoreCase(primary, one)) return true;
        }
        return false;
    }
    return false;
}

/// A line cut for an ellipsis (`Painter.cutLine`): what starts at or
/// past `at` across the block's content box is not shown, what crosses
/// it shown as far as whole characters fit; `text` drawn from `x` in
/// `face`, `width` wide.
/// Where a line is cut for a mark (`Painter.cutLine`): what is on its
/// end side of `at` is not shown, and the mark is at `x`, from the left
/// of the block's content box. The end side is the right, or the left
/// where the line reads from right to left (`rtl`).
const Cut = struct {
    at: i32,
    x: i32,
    text: []const u8,
    face: *const box_mod.Face,
    width: i32,
    rtl: bool = false,
    /// How far right the line was moved after it was laid out
    /// (`Scroll.lead`).
    shift: i32 = 0,
    /// The fragment of the line the mark is put after, its index in
    /// those cut; or whether it is put after the `<br>` the line ends
    /// with (`cutIn`, since 1.56).
    after: ?usize = null,
    after_break: bool = false,

    /// The cut at `at` with the mark from `x`, both measured from the
    /// line's start side's edge of a content box `edge` wide, put from
    /// its left, `shift` to the right.
    fn place(c: Cut, at: i32, x: i32, edge: i32) Cut {
        var placed = c;
        placed.at = (if (c.rtl) edge - at else at) + c.shift;
        placed.x = (if (c.rtl) edge - x - c.width else x) + c.shift;
        return placed;
    }
};

/// What shows of a text fragment a mark cuts into: `start` to `end` of
/// the text, `width` wide.
const Kept = struct { start: u32, end: u32, width: i32 };

/// Whether `char` joins the character before it where a mark cuts a
/// text: a combining mark or the zero-width joiner.
fn joinsBefore(char: u21) bool {
    return (char >= 0x300 and char < 0x370) or (char >= 0x1AB0 and char < 0x1B00) or (char >= 0x20D0 and char < 0x2100) or char == 0x200D;
}

/// As much of `text` as fits in `room`, whole characters - a character
/// and the marks that join it -: how many bytes, and how wide, read
/// from right to left where `rtl`.
fn fitText(fonts: seam.Fonts, font: *anyopaque, text: []const u8, spacing: seam.Spacing, room: i32, one: bool, rtl: bool, column: ?seam.Orientation) struct { len: usize, width: i32 } {
    var best: usize = 0;
    var best_width: i32 = 0;
    var at: usize = 0;
    while (at < text.len) {
        var next = at + (std.unicode.utf8ByteSequenceLength(text[at]) catch 1);
        // Combining marks go with the character before them.
        while (next < text.len) {
            const n = std.unicode.utf8ByteSequenceLength(text[next]) catch 1;
            if (next + n > text.len) break;
            const cp = std.unicode.utf8Decode(text[next..][0..n]) catch break;
            if (!joinsBefore(cp)) break;
            next += n;
        }
        next = @min(next, text.len);
        const w = fonts.lengthIn(font, text[0..next], spacing, column, rtl);
        if (w > room) break;
        best = next;
        best_width = w;
        at = next;
        if (one) break;
    }
    return .{ .len = best, .width = best_width };
}

/// As much of the end of `text` as fits in `room`, whole characters -
/// `fitText` from the other end: where it begins, and how wide it is.
fn fitTail(fonts: seam.Fonts, font: *anyopaque, text: []const u8, spacing: seam.Spacing, room: i32, one: bool, rtl: bool, column: ?seam.Orientation) struct { start: usize, width: i32 } {
    var best: usize = text.len;
    var best_width: i32 = 0;
    var at: usize = text.len;
    while (at > 0) {
        // The character before `at`, with the marks that join it.
        var from = at;
        while (from > 0) {
            var back = from - 1;
            while (back > 0 and text[back] & 0xC0 == 0x80) back -= 1;
            const cp = std.unicode.utf8Decode(text[back..from]) catch {
                from = back;
                break;
            };
            from = back;
            if (!joinsBefore(cp)) break;
        }
        const w = fonts.lengthIn(font, text[from..], spacing, column, rtl);
        if (w > room) break;
        best = from;
        best_width = w;
        at = from;
        if (one) break;
    }
    return .{ .start = best, .width = best_width };
}

/// The mark `text-overflow` ends a line that reaches past the end edge
/// of `block` with: its own where it cuts off what it holds along its
/// lines, or its parent's for an anonymous block (as Blink has it);
/// null for none - `clip`.
fn textOverflowOf(block: *const Box) ?[]const u8 {
    const owner = if (block.flags.anonymous) (block.parent orelse return null) else block;
    // A block container's: not a flex or a grid container's, whose
    // anonymous items are blocks of their own.
    const inside = owner.style.box.display.inside;
    if (inside != .flow and inside != .flow_root) return null;
    if (!owner.flags.clips) return null;
    // A field focused as the page opens (`autofocus`) shows its text
    // unmarked, as one being typed in.
    if (owner.field != .none) {
        if (owner.node) |n| if (tree.attribute(n, "autofocus") != null) return null;
    }
    const o = box_mod.usedOverflow(owner.style.box.overflow_x, owner.style.box.overflow_y);
    // Its overflow along its lines: down them where they are columns
    // (since 1.29).
    const axis: usize = if (block.lines) |ls| (if (ls.frame.vertical()) 1 else 0) else 0;
    if (o[axis] == .visible) return null;
    const lay = owner.style.layout;
    // One value is the end edge's; two the left's and the right's.
    const end = if (lay.text_overflow_pair) lay.text_overflow[if (owner.style.text.direction == .rtl) 0 else 1] else lay.text_overflow[0];
    return switch (end.kind) {
        .clip => null,
        .ellipsis => flow.ellipsis,
        .string => if (end.string) |s| std.mem.span(s) else null,
    };
}

/// The mark a line ends with (`endMark`): its box, from the top left of
/// its block's content box - as high as its font -, and the box of what
/// it is put after.
pub const EndMark = struct {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
    /// A text's box, an atomic box, or the `<br>` the line ends with;
    /// null for none.
    after: ?*const Box,
};

/// The mark line `index` of `block` ends with as `Painter.lines` draws
/// it - a clamp's ellipsis, or `text-overflow`'s on a line reaching past
/// the end edge -, and what it is put after, whose the ellipsis is as
/// Blink's `NGLineTruncator` makes it its child's: the text or atomic
/// box shown furthest towards the line's end, or the `<br>` ending the
/// line where it follows all the line holds (since 1.56). Null for
/// none, and down columns.
pub fn endMark(layout: *flow.Layout, block: *const Box, index: usize) Error!?EndMark {
    const ls = block.lines orelse return null;
    if (ls.frame.vertical()) return null;
    const shown = @min(ls.lines.len, @as(usize, block.clamp_lines));
    if (index >= shown) return null;
    const clamped = (index + 1 == shown and block.clamp_lines != std.math.maxInt(u32)) or index + 1 == block.clamp_mark;
    const mark = (if (clamped) block.clamp_ellipsis else textOverflowOf(block)) orelse return null;
    const ln = ls.lines[index];
    const frags = ls.fragments[ln.first..][0..ln.count];
    const line_style = if (index == 0 and frags.len > 0 and frags[0].first_line) block.line orelse block.style else block.style;
    const ending = if (clamped) breakEnding(ls, index) else null;
    const cut = (try Painter.cutIn(layout, block, line_style, ls, frags, ending, mark, !clamped, ln.rtl, null)) orelse return null;
    const m = cut.face.metrics;
    var after: ?*const Box = if (cut.after_break) ending else null;
    if (cut.after) |i| after = ls.items[frags[i].item].box;
    return .{ .x = cut.x, .y = ln.top + ln.baseline - m.ascent, .width = cut.width, .height = m.ascent + m.descent, .after = after };
}

/// The `<br>` line `index` of `ls` ends with, if one does: the first
/// forced break among the items after the line's and before those the
/// next line shows.
fn breakEnding(ls: *const box_mod.Lines, index: usize) ?*const Box {
    const ln = ls.lines[index];
    if (ln.count == 0) return null;
    var after: u32 = 0;
    for (ls.fragments[ln.first..][0..ln.count]) |f| after = @max(after, f.item);
    // An inline box's part on a line is of the item it begins with,
    // before that line's.
    var before: usize = ls.items.len;
    for (ls.lines[index + 1 ..]) |n| {
        for (ls.fragments[n.first..][0..n.count]) |f| {
            if (f.kind != .box) before = @min(before, f.item);
        }
        if (before < ls.items.len) break;
    }
    var i: usize = after + 1;
    while (i < before) : (i += 1) {
        if (ls.items[i].kind == .line_break) return ls.items[i].box;
    }
    return null;
}

/// How far from a line's start side the `<br>` it ends with stands
/// (`Painter.cutIn`): past the texts and atomic boxes before it, and the
/// inline boxes ending before it with their end margins - not those it
/// is in -, measured as `cutIn` measures, `edge` wide, `shift` right.
fn breakReach(ls: *const box_mod.Lines, frags: []const box_mod.Fragment, br: *const Box, edge: i32, shift: i32, rtl: bool) i32 {
    var reach: i32 = 0;
    for (frags) |f| {
        if (f.kind == .out or f.hangs) continue;
        var r = if (rtl) edge - (f.x - shift) else (f.x - shift) + f.width;
        if (f.kind == .box) {
            const b = ls.items[f.item].box;
            if (!f.has_end or inBox(b, br)) continue;
            r += b.margin[if (rtl) left else right];
        }
        reach = @max(reach, r);
    }
    return reach;
}

/// Whether `inner` is in `outer`.
fn inBox(outer: *const Box, inner: *const Box) bool {
    var up = inner.parent;
    while (up) |u| : (up = u.parent) {
        if (u == outer) return true;
    }
    return false;
}

/// Whether an inline box is one Blink makes no box fragment of its own
/// for (`LayoutInline::ComputeInitialShouldCreateBoxFragment`): no
/// background, border, padding, margin, shadow or outline, neither
/// positioned nor a stacking context. Its rectangles are then those of
/// what is in it, the ellipsis a line ends with after something in it
/// one of them (since 1.56).
pub fn culled(box: *const Box) bool {
    if (box.kind != .@"inline" or isLayer(box)) return false;
    for (0..4) |side| {
        if (box.margin[side] != 0 or box.border[side] != 0 or box.padding[side] != 0) return false;
    }
    const st = box.style;
    const e = st.effects;
    if (hasBackground(st) or e.box_shadow_count > 0) return false;
    return e.outline_style == .none or (e.outline_style != .auto and e.outline_width <= 0);
}

fn textHidden(st: *const css.Style) bool {
    return st.text.visibility != .visible;
}

const no_owner = std.math.maxInt(u32);

/// How many fragments on `lines` asks for a box before it paints it.
const ahead = 4;

/// The parts of a box that painting its text reads, asked of memory
/// before they are needed: its flags and the box it is in.
fn fetchAhead(b: *const Box) void {
    @prefetch(&b.flags, .{});
    @prefetch(&b.parent, .{});
}

/// For each item of a block's lines, the `open` item of the innermost
/// inline box around it that is painted as a layer of its own - its
/// own `open` and `close` its own -, or `no_owner`; null where there is
/// none.
fn ownersOf(memory: Memory, ls: *const box_mod.Lines) Error!?[]u32 {
    var any = false;
    for (ls.items) |item| {
        if (item.kind == .open and isLayer(item.box)) any = true;
    }
    if (!any) return null;
    const owners = memory.alloc(u32, ls.items.len) orelse return error.OutOfMemory;
    var stack: [64]u32 = undefined;
    var depth: usize = 0;
    for (ls.items, 0..) |item, i| {
        if (item.kind == .open and isLayer(item.box) and depth < stack.len) {
            stack[depth] = @intCast(i);
            depth += 1;
        }
        owners[i] = if (depth > 0) stack[depth - 1] else no_owner;
        if (item.kind == .close and depth > 0 and ls.items[stack[depth - 1]].box == item.box) depth -= 1;
    }
    return owners;
}

/// The style an inline box's part is drawn in: its first line's on
/// that line.
fn fragmentStyle(b: *const Box, f: box_mod.Fragment) *const css.Style {
    if (f.first_line) {
        if (b.line) |ln| return ln;
    }
    return b.style;
}

/// The border box an inline box's parts make put end to end, the part
/// `index` of a block's fragments at (`x`, `y`): what its background's
/// pictures are placed in, and its border-image cut from. Null for a
/// box with neither.
fn wholeOf(ls: *const box_mod.Lines, index: usize, x: i32, y: i32) ?Area {
    const f = ls.fragments[index];
    const b = ls.items[f.item].box;
    const st = fragmentStyle(b, f);
    if (st.background.image_count == 0 and st.effects.border_image.source.kind == .none) return null;
    var before: i32 = 0;
    var length: i32 = 0;
    for (ls.fragments, 0..) |g, at| {
        if (g.kind != .box or ls.items[g.item].box != b) continue;
        if (at < index) before += g.width;
        length += g.width;
    }
    return .{ .x = x - before, .y = y, .width = length, .height = f.height };
}

/// `wholeOf` for a fragment set down a column (`columnLines`), its part
/// of the box at (`x`, `y`): the parts put end to end down the column,
/// in the order they are read - also where the column is read up, as
/// Blink puts them (`InlineBoxFragmentPainterBase`). Since 1.38.
fn wholeDownOf(ls: *const box_mod.Lines, index: usize, x: i32, y: i32) ?Area {
    const f = ls.fragments[index];
    const b = ls.items[f.item].box;
    const st = fragmentStyle(b, f);
    if (st.background.image_count == 0 and st.effects.border_image.source.kind == .none) return null;
    var before: i32 = 0;
    var length: i32 = 0;
    for (ls.fragments, 0..) |g, at| {
        if (g.kind != .box or ls.items[g.item].box != b) continue;
        if (at < index) before += g.height;
        length += g.height;
    }
    return .{ .x = x, .y = y - before, .width = f.width, .height = length };
}

/// Where the grid's line left of column `c` is across the table box.
/// Where a table's grid lines are, as its collapsed borders are painted
/// on them (since 1.55): the lines between its columns across it and
/// between its rows down it - from the right where its columns run right
/// to left, from the bottom where its rows run up -, and how an edge's
/// width is shared about its line: the larger half before it, on its
/// row's block-start side or its column's inline-start side, as the
/// layout shares it (`table.zig`'s `upper`).
const GridLines = struct {
    g: *const box_mod.Grid,
    /// The columns from the right, the rows from the bottom.
    back_x: bool,
    back_y: bool,
    /// The lines the piece of the table painted begins and ends at
    /// (`collapsedBorders`): where one is parted, its end at the foot of
    /// the row above it.
    start: u32 = 0,
    end: u32 = std.math.maxInt(u32),
    /// The larger half on the left of a line down, on the top of a line
    /// across.
    more_left: bool,
    more_top: bool,

    fn of(box: *const Box, g: *const box_mod.Grid) GridLines {
        const t = box.style.text;
        const rtl = t.direction == .rtl;
        const frame = box_mod.Frame.of(t.writing_mode);
        const vertical = frame.vertical();
        return .{
            .g = g,
            .back_x = if (g.columns > 1) g.column_x[1] < g.column_x[0] else (!vertical and rtl),
            .back_y = if (g.rows > 1) g.row_y[1] < g.row_y[0] else (vertical and (rtl != (frame == .lr_up))),
            .more_left = switch (frame) {
                .horizontal => !rtl,
                .rl => false,
                .lr, .lr_up => true,
            },
            .more_top = switch (frame) {
                .horizontal => true,
                .lr_up => rtl,
                else => !rtl,
            },
        };
    }

    /// Line `c` down: before column `c`, after the last for the last.
    fn x(l: GridLines, c: u32) i32 {
        const g = l.g;
        const last = g.columns - 1;
        if (l.back_x) return if (c <= last) g.column_x[c] +| g.column_width[c] else g.column_x[last];
        return if (c <= last) g.column_x[c] else g.column_x[last] +| g.column_width[last];
    }

    fn y(l: GridLines, r: u32) i32 {
        const g = l.g;
        const last = g.rows - 1;
        if (l.back_y) return if (r <= last) g.row_y[r] +| g.row_height[r] else g.row_y[last];
        if (r == l.end and r > 0 and r <= last) return g.row_y[r - 1] +| g.row_height[r - 1];
        return if (r <= last) g.row_y[r] else g.row_y[last] +| g.row_height[last];
    }

    /// Whether line `r` across, between two rows, is parted: the columns
    /// broke the table there (`Grid.parted`, since 1.57).
    fn parted(l: GridLines, r: u32) bool {
        const g = l.g;
        if (l.back_y or r == 0 or r >= g.rows or r >= g.parted.len) return false;
        return g.parted[r] != .no;
    }

    /// Whether line `r` is where the piece painted begins or ends at a
    /// break (`parted`): where it begins with a cell spanning rows
    /// across the line (`hidden`; since 1.57), its edges across not
    /// painted there, as Chrome 158 has it.
    fn boundary(l: GridLines, r: u32) enum { none, start, hidden, end } {
        if (!l.parted(r)) return .none;
        if (r == l.start) return if (l.g.parted[r] == .spanned) .hidden else .start;
        if (r == l.end) return .end;
        return .none;
    }

    /// The edges that meet where line `r` across crosses line `c` down
    /// (`jointEdges`), in the piece painted: none down beyond a break.
    fn edgesAt(l: GridLines, r: u32, c: u32) [4]?*const box_mod.Border {
        var out = jointEdges(l.g, r, c);
        switch (l.boundary(r)) {
            .start, .hidden => out[2] = null,
            .end => out[3] = null,
            .none => {},
        }
        return out;
    }

    /// Whether the edge `e` covers the joint where line `r` across
    /// crosses line `c` down: no edge there in the piece beats it
    /// (`beatsAtJoint`).
    fn covers(l: GridLines, r: u32, c: u32, e: box_mod.Border) bool {
        for (l.edgesAt(r, c)) |found| {
            const f = found orelse continue;
            if (beatsAtJoint(f.*, e)) return false;
        }
        return true;
    }

    /// The part of an edge `w` wide on the left of its line down, above
    /// its line across.
    fn beforeX(l: GridLines, w: i32) i32 {
        return if (l.more_left) w -| @divTrunc(w, 2) else @divTrunc(w, 2);
    }

    fn beforeY(l: GridLines, w: i32) i32 {
        return if (l.more_top) w -| @divTrunc(w, 2) else @divTrunc(w, 2);
    }

    /// The square the edges meeting where line `r` across crosses line
    /// `c` down make: as wide as the widest edge down there, as high as
    /// the widest across, each about its line.
    fn joint(l: GridLines, g: *const box_mod.Grid, r: u32, c: u32) struct { x0: i32, x1: i32, y0: i32, y1: i32 } {
        var down: i32 = 0;
        var across: i32 = 0;
        for (l.edgesAt(r, c)) |found| {
            const e = found orelse continue;
            if (runsDown(g, e)) down = @max(down, e.width) else across = @max(across, e.width);
        }
        // At a break, none down: the edges down end at its line.
        if (l.boundary(r) != .none) across = 0;
        const lx = l.x(c);
        const ly = l.y(r);
        return .{
            .x0 = lx -| l.beforeX(down),
            .x1 = lx -| l.beforeX(down) +| down,
            .y0 = ly -| l.beforeY(across),
            .y1 = ly -| l.beforeY(across) +| across,
        };
    }
};

/// Whether `e`, one of `g`'s edges, runs down.
fn runsDown(g: *const box_mod.Grid, e: *const box_mod.Border) bool {
    const base = @intFromPtr(g.down.ptr);
    const at = @intFromPtr(e);
    return at >= base and at < base + g.down.len * @sizeOf(box_mod.Border);
}

/// The edges with a width that meet where line `r` across crosses line
/// `c` down: across before and after it, down before and after it.
fn jointEdges(g: *const box_mod.Grid, r: u32, c: u32) [4]?*const box_mod.Border {
    const cols = g.columns;
    const rows = g.rows;
    var out: [4]?*const box_mod.Border = @splat(null);
    if (c > 0) out[0] = &g.across[r * cols + c - 1];
    if (c < cols) out[1] = &g.across[r * cols + c];
    if (r > 0) out[2] = &g.down[(r - 1) * (cols + 1) + c];
    if (r < rows) out[3] = &g.down[r * (cols + 1) + c];
    for (&out) |*o| {
        if (o.*) |e| {
            if (e.width <= 0) o.* = null;
        }
    }
    return out;
}

/// Whether the edge `a` beats `b` at a joint where they meet, as Blink has
/// it: wider, else of a style that wins (CSS 2's 17.6.2.1), else from a
/// box that came first as the borders were collapsed.
fn beatsAtJoint(a: box_mod.Border, b: box_mod.Border) bool {
    if (a.width != b.width) return a.width > b.width;
    const ra = collapsedRank(a.style);
    const rb = collapsedRank(b.style);
    if (ra != rb) return ra > rb;
    return a.order < b.order;
}

fn collapsedRank(s: css.BorderStyle) u8 {
    return switch (s) {
        .double => 8,
        .solid => 7,
        .dashed => 6,
        .dotted => 5,
        .ridge => 4,
        .outset => 3,
        .groove => 2,
        .inset => 1,
        .none, .hidden => 0,
    };
}

/// A cell with nothing in it that shows: no children, or lines of
/// nothing.
fn emptyCell(cell: *const Box) bool {
    if (cell.first == null) return true;
    if (!cell.flags.lines) return false;
    const ls = cell.lines orelse return true;
    for (ls.lines) |ln| {
        if (ln.height > 0) return false;
    }
    return true;
}

/// Item `i` of a background's list, the list taken again from its first
/// where it has fewer; `initial` for a list of none.
fn itemOf(comptime T: type, list: ?[*]const T, count: u32, i: u32, initial: T) T {
    const items = list orelse return initial;
    if (count == 0) return initial;
    return items[i % count];
}

/// Whether a style has a background to draw: a colour that shows, or a
/// picture named.
fn hasBackground(style: *const css.Style) bool {
    const bg = style.background;
    if (colourOf(style, bg.color) >> 24 != 0) return true;
    if (bg.images) |images| {
        for (images[0..bg.image_count]) |image| {
            if (image.url != null) return true;
        }
    }
    const e = style.effects;
    const images = e.background_images orelse return false;
    for (images[0..e.background_image_count]) |image| {
        if (image.kind == .gradient or image.kind == .image_set) return true;
    }
    return false;
}

/// Whether a picture is mixed as it is scaled, or each pixel kept whole
/// (`image-rendering`).
fn smoothOf(style: *const css.Style) bool {
    return switch (style.painting.image_rendering) {
        .pixelated, .crisp_edges, .optimizespeed => false,
        else => true,
    };
}

/// `side` scaled by `scale`, to the nearest 64th.
fn scaled(side: i32, scale: f64) i32 {
    const v = @round(@as(f64, @floatFromInt(side)) * scale);
    return @intFromFloat(@max(0, @min(v, std.math.maxInt(i32) / 2)));
}

/// `side` scaled as `to` is to `from`: a side by the picture's ratio;
/// no less than a pixel where the side was a pixel or more (Blink's).
fn byRatio(side: i32, to: i32, from: i32) i32 {
    if (from <= 0) return side;
    const v: i32 = @intCast(@divTrunc(@as(i64, side) * to, from));
    return if (side >= seam.unit and v < seam.unit) seam.unit else v;
}

/// vector's `BLEND_*` for a CSS blend mode; `plus-darker`, which it has
/// none of, as normal.
fn blendOf(mode: css.BlendMode) u32 {
    return switch (mode) {
        .plus_darker => vector.BLEND_NORMAL,
        .plus_lighter => vector.BLEND_PLUS_LIGHTER,
        else => |m| @intFromEnum(m),
    };
}

/// How much a slice `slice` long is scaled to be `width` long; null
/// where it is no scale (either is 0).
fn factorOf(width: i32, slice: i32) ?f64 {
    if (width <= 0 or slice <= 0) return null;
    return @as(f64, @floatFromInt(width)) / @as(f64, @floatFromInt(slice));
}

/// A border-image's copies along one side: the first's place, their
/// size and the step from one to the next (0: that one alone).
const Laid = struct { start: i32, size: i32, step: i32 = 0 };

/// The copies of a border-image's side, `copy` long, along its part
/// from `start` `length` long, as `border-image-repeat` lays them:
/// stretched to fill it; repeated from its middle; scaled to a whole
/// number of them; or as many as fit whole, the room left shared out
/// between and round them - none where not one fits.
fn laidAlong(repeat: css.BorderImageRepeat, start: i32, length: i32, copy: i32) Laid {
    if (copy <= 0) return .{ .start = start, .size = 0 };
    switch (repeat) {
        .stretch => return .{ .start = start, .size = length },
        .repeat => return .{ .start = start + @divTrunc(length - copy, 2), .size = copy, .step = copy },
        .round => {
            const n: i32 = @intFromFloat(@max(1, @round(@as(f64, @floatFromInt(length)) / @as(f64, @floatFromInt(copy)))));
            const size = @divTrunc(length, n);
            return .{ .start = start, .size = size, .step = size };
        },
        .space => {
            const n = @divTrunc(length, copy);
            if (n == 0) return .{ .start = start, .size = 0 };
            const gap = @divTrunc(length - n * copy, n + 1);
            return .{ .start = start + gap, .size = copy, .step = copy + gap };
        },
    }
}

/// Where the copies of a background's picture go along one side, the
/// room from `start` `length` long and the picture `tile` long: the
/// place of one and the step to the next, 0 where there is no other.
/// `offset` is where `background-position` puts it in the room.
/// Whether a transform is given a box or a box it is in - one that
/// changes nothing too, and one `will-change` names, as Blink has it.
fn underTransform(box: *const Box) bool {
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
fn unitsOf(px: f32) i32 {
    return seam.clampUnits(@round(@as(f64, px) * seam.unit));
}

fn snapped(v: i32) i32 {
    return @divFloor(v + seam.unit / 2, seam.unit) * seam.unit;
}

/// `snapped`, saturating where `v` is near the end of what an i32 holds.
fn snappedSat(v: i32) i32 {
    return @divFloor(v +| seam.unit / 2, seam.unit) *| seam.unit;
}

/// The most fragments of a line `visualOrder` puts in order.
pub const most_in_order = 256;

/// The order a line's fragments `frags` are painted in where some of
/// its text is read from right to left - of a level of the bidirectional
/// algorithm that is not 0 -: from the left, those that stand at the
/// same place in the order they come, so an inline box before what is
/// in it. Null for a line all of left to right, painted as it comes,
/// and for one of more than `most_in_order` fragments.
pub fn visualOrder(frags: []const box_mod.Fragment, order: *[most_in_order]u16) ?[]const u16 {
    if (frags.len > most_in_order) return null;
    for (frags) |f| {
        if (f.level != 0) break;
    } else return null;
    const indices = order[0..frags.len];
    for (indices, 0..) |*i, at| i.* = @intCast(at);
    const Context = struct {
        frags: []const box_mod.Fragment,
        fn less(ctx: @This(), a: u16, b: u16) bool {
            return ctx.frags[a].x < ctx.frags[b].x;
        }
    };
    std.sort.insertion(u16, indices, Context{ .frags = frags }, Context.less);
    return indices;
}

/// An area with its edges on the whole pixels they round to.
fn snappedArea(a: Area) Area {
    const x = snapped(a.x);
    const y = snapped(a.y);
    return .{ .x = x, .y = y, .width = snapped(a.x + a.width) - x, .height = snapped(a.y + a.height) - y };
}

fn along(repeat: css.Repeat, start: i32, length: i32, tile: i32, offset: i32) [2]i32 {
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

pub fn spacingOf(l: *flow.Layout, style: *const css.Style) seam.Spacing {
    const t = style.text;
    const size = seam.fromPx(style.font.size);
    return .{
        .letter = if (t.letter_spacing.normal) 0 else l.length(t.letter_spacing.value, size),
        .word = l.length(t.word_spacing, size),
    };
}

/// What a text's glyphs are filled with: `-webkit-text-fill-color`,
/// its `color` unless it names another (CSS Text 4's compatibility
/// properties); its decorations keep `color`.
/// A run of text's outline as `-webkit-text-stroke` asks for it: its
/// `text` item as a `stroke` of the width and colour; null for none.
fn strokeOf(style: *const css.Style, text: Item) ?Item {
    const width = style.effects.text_stroke_width;
    if (!(width > 0)) return null;
    var stroke = text;
    stroke.kind = .stroke;
    stroke.colour = colourOf(style, style.effects.text_stroke_color);
    stroke.stroke = seam.fromPx(width);
    if (stroke.colour >> 24 == 0 or stroke.stroke <= 0) return null;
    return stroke;
}

/// Whether `paint-order` puts the stroke under the fill.
fn strokeFirst(style: *const css.Style) bool {
    for (style.painting.paint_order) |part| {
        switch (part) {
            .fill => return false,
            .stroke => return true,
            .markers => {},
        }
    }
    return false;
}

fn textColourOf(style: *const css.Style) u32 {
    return colourOf(style, style.effects.text_fill_color);
}

/// A colour as drawn: `currentcolor` the element's own.
/// Whether a run of generated content begins with a counter's
/// disclosure triangle (`counters.formatIn`): its `content` writes a
/// counter, and no string of it the triangle, which is the font's
/// character.
fn counterSymbol(b: *const Box, text: []const u8) bool {
    if (b.pseudo != .before and b.pseudo != .after) return false;
    if (disclosureOf(text) == null) return false;
    const g = b.style.generated;
    const items = g.content_items orelse return false;
    var counter = false;
    for (items[0..g.content_count]) |item| switch (item.kind) {
        .counter, .counters => counter = true,
        .string => if (std.mem.indexOf(u8, std.mem.span(item.text), text[0..3]) != null) return false,
        else => {},
    };
    return counter;
}

/// Where a disclosure triangle points.
const Pointing = enum { down, up, left, right };

/// Whether `marker` is a marker Blink sets as a symbol (`line.symbolOf`),
/// as long as Blink makes it (`line.symbolWidth`, since 1.71).
fn symbolMarker(marker: *const Box) bool {
    return marker.pseudo == .marker and line.symbolOf(marker) != null;
}

/// A marker's text that begins with a disclosure triangle - U+25BE,
/// U+25B4, U+25B8 or U+25C2, as `counters.disclosureTowards` turns
/// `disclosure-open` and `disclosure-closed` to the block's end and the
/// line's (since 1.71) -: where it points.
fn disclosureOf(text: []const u8) ?Pointing {
    if (text.len < 3 or text[0] != 0xE2) return null;
    if (text[1] == 0x96 and text[2] == 0xBE) return .down;
    if (text[1] == 0x96 and text[2] == 0xB4) return .up;
    if (text[1] == 0x96 and text[2] == 0xB8) return .right;
    if (text[1] == 0x97 and text[2] == 0x82) return .left;
    return null;
}

/// The disclosure widget of a triangle pointing `towards` (`fx`'s
/// `.disclosure`: open down - to the side of its column -, closed to
/// the end, from right to left to the start).
/// The side of a disclosure triangle's square, as Blink sizes a
/// `disclosure-open` or `-closed` marker (`DisclosureSymbolSize`): 0.66
/// of the font's size, in 64ths (since 1.71).
fn disclosureSide(face: *const box_mod.Face) i32 {
    return @divTrunc(face.size * 66, 100);
}

/// A marker's `disc`, `circle` or `square`, which Blink paints as a
/// shape (`ListMarker::PaintSymbol`), not as the font's character: the
/// predefined style's own symbol first in a marker of `content: normal`
/// (since 1.71).
const Bullet = enum { disc, circle, square };

fn bulletOf(marker_style: *const css.Style, text: []const u8) ?Bullet {
    const t = marker_style.list.list_style_type;
    if (t.kind != .counter_style or marker_style.generated.content != .normal) return null;
    const name = mem.span(t.name);
    const kinds = [_]struct { []const u8, []const u8, Bullet }{
        .{ "disc", "\u{2022}", .disc },
        .{ "circle", "\u{25E6}", .circle },
        .{ "square", "\u{25A0}", .square },
    };
    for (kinds) |k| {
        if (mem.eql(u8, name, k[0]) and mem.startsWith(u8, text, k[1])) return k[2];
    }
    return null;
}

fn disclosureWidget(towards: Pointing, colour: u32) fx_mod.Widget {
    var w = fx_mod.Widget{ .kind = .disclosure, .x = 0, .y = 0, .width = 0, .height = 0, .accent = colour };
    switch (towards) {
        .down => w.checked = true,
        .left => w.rtl = true,
        .right => {},
        .up => {
            w.rtl = true;
            w.column = .rightward;
        },
    }
    return w;
}

/// What is drawn on a field's accent: white, or black on a light one.
/// The colours Chrome 158 draws a checkbox, a radio button and a range
/// in (its `CompleteDefaultWebNativeRendererColorIdsDefinition`, as its
/// headless shell has them; since 1.57): a disabled one's lighter layer
/// under its ground, its ground - a tick's colour too -, its frame, its
/// accent, a range's track, the part of it done and the line round it.
const NativeColours = struct { lighten: u32, ground: u32, border: u32, accent: u32, fill: u32, slider: u32, slider_border: u32 };

/// A checkbox's, a radio button's or a range's colours as Chrome 158
/// draws them (since 1.57): in the dark scheme where the box's used
/// scheme is dark - `prefers_dark` where its `color-scheme` names both
/// -; with an `accent-color` (`custom`) in the other scheme where the
/// accent stands out from the scheme's ground by less than 3 to 1 and
/// less than from the other's, as Blink's `ThemePainterDefault` flips
/// it; disabled, in its disabled colours, the accent not used.
fn nativeColours(box: *const Box, prefers_dark: bool, custom: ?u32, disabled: bool) NativeColours {
    const scheme = box.style.text.color_scheme;
    var dark = scheme.dark and (!scheme.light or prefers_dark);
    if (custom) |c| {
        const with_light = contrast(c, 0xFFFFFFFF);
        const with_dark = contrast(c, 0xFF3B3B3B);
        if (dark and with_dark < 3 and with_dark < with_light) dark = false;
        if (!dark and with_light < 3 and with_light < with_dark) dark = true;
    }
    var n: NativeColours = if (dark) (if (disabled) .{
        .lighten = 0xFF3B3B3B,
        .ground = 0xFF3B3B3B,
        .border = 0xFF626262,
        .accent = 0xFF757575,
        .fill = 0xFF363636,
        .slider = 0xFF757575,
        .slider_border = 0xFF626262,
    } else .{
        .lighten = 0,
        .ground = 0xFF3B3B3B,
        .border = 0xFF858585,
        .accent = 0xFF99C8FF,
        .fill = 0xFF3B3B3B,
        .slider = 0xFF99C8FF,
        .slider_border = 0xFF858585,
    }) else (if (disabled) .{
        .lighten = 0x33A9A9A9,
        .ground = 0x99FFFFFF,
        .border = 0x4D767676,
        .accent = 0x4D767676,
        .fill = 0x4DEFEFEF,
        .slider = 0xFFCBCBCB,
        .slider_border = 0x4D767676,
    } else .{
        .lighten = 0,
        .ground = 0xFFFFFFFF,
        .border = 0xFF767676,
        .accent = 0xFF0075FF,
        .fill = 0xFFEFEFEF,
        .slider = 0xFF0075FF,
        .slider_border = 0x80767676,
    });
    if (custom) |c| {
        if (!disabled) {
            n.accent = c;
            n.slider = c;
        }
    }
    return n;
}

fn onAccent(accent: u32) u32 {
    const r: f32 = @floatFromInt((accent >> 16) & 0xFF);
    const g: f32 = @floatFromInt((accent >> 8) & 0xFF);
    const b: f32 = @floatFromInt(accent & 0xFF);
    const light = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255 > 0.6;
    return if (light) 0xFF000000 else 0xFFFFFFFF;
}

/// The side a vertical field's blocks go to (`fx.Widget.column`): the
/// left in `vertical-rl` and `sideways-rl`.
fn columnOf(f: box_mod.Frame) fx_mod.Widget.Column {
    return if (f == .rl) .leftward else .rightward;
}

/// A shape grown by `d` on every side - shrunk where it is less than 0
/// -, each radius it has with it, as Skia grows a rounded rectangle.
fn grown(r: fx_mod.Round, d: f32) fx_mod.Round {
    // Shaped corners (`corner-shape`) keep the border box's radii.
    if (r.isShaped()) return r.spread(d);
    var out = fx_mod.Round{ .x = r.x - d, .y = r.y - d, .width = @max(0, r.width + 2 * d), .height = @max(0, r.height + 2 * d), .radii = r.radii };
    for (&out.radii) |*c| {
        for (c) |*v| {
            if (v.* > 0) v.* = @max(0, v.* + d);
        }
    }
    return out.fitted();
}

/// Whether a colour is light: a focus ring of it has a dark halo.
fn lightColour(argb: u32) bool {
    const red: u32 = (argb >> 16) & 0xFF;
    const green: u32 = (argb >> 8) & 0xFF;
    const blue: u32 = argb & 0xFF;
    return red * 299 + green * 587 + blue * 114 > 128 * 1000;
}

/// How a field's frame covers the three by three pixels of its corner,
/// down and across from it: its line's share and its ground's, in
/// 255ths.
const Corner = [3][3][2]u8;

/// Chrome's button at a whole pixel (its theme's `PaintButton`, a pixel
/// wide line drawn as Skia's hairline), measured on a white page and a
/// black one: alike at all four corners, the same for a colour's.
const button_corner: Corner = .{
    .{ .{ 0, 0 }, .{ 172, 33 }, .{ 190, 116 } },
    .{ .{ 172, 33 }, .{ 143, 255 }, .{ 0, 255 } },
    .{ .{ 189, 124 }, .{ 0, 255 }, .{ 0, 255 } },
};

/// Chrome's list (`select` with a `size`, its sheet's border 2 pixels
/// round), measured as `button_corner`: its left corners, a scroll bar's
/// track over the right ones' innermost pixel.
const list_corner: Corner = .{
    .{ .{ 28, 0 }, .{ 217, 62 }, .{ 255, 255 } },
    .{ .{ 217, 70 }, .{ 78, 255 }, .{ 0, 255 } },
    .{ .{ 255, 255 }, .{ 0, 255 }, .{ 0, 255 } },
};

/// `upper` laid over `lower`, both 0xAARRGGBB (since 1.57).
fn laidOver(upper: u32, lower: u32) u32 {
    const at: u32 = upper >> 24;
    const au: u32 = (lower >> 24) * (255 - at) / 255;
    const a = at + au;
    if (a == 0) return 0;
    var out: u32 = a << 24;
    inline for (.{ 16, 8, 0 }) |shift| {
        const t = (upper >> shift) & 0xFF;
        const u = (lower >> shift) & 0xFF;
        out |= ((t * at + u * au + a / 2) / a) << shift;
    }
    return out;
}

/// `colour` with `share` 255ths of its alpha.
fn shareOf(colour: u32, share: u8) u32 {
    const alpha: u32 = (colour >> 24) * share / 255;
    return alpha << 24 | (colour & 0xFFFFFF);
}

/// `round` `by` pixels in on each side, its corners `radius` round - no
/// rounder than it was less `by`.
fn insetRound(round: fx_mod.Round, by: f32, radius: f32) fx_mod.Round {
    var r = round;
    r.x += by;
    r.y += by;
    r.width -= 2 * by;
    r.height -= 2 * by;
    for (&r.radii) |*corner| corner.* = .{ @max(@min(radius, corner[0] - by), 0), @max(@min(radius, corner[1] - by), 0) };
    return r;
}

/// Whether a field is drawn by the system whatever its background and
/// its border: a checkbox, a radio button or a range under any
/// `appearance` but `none` (Blink's `LayoutTheme::IsControlStyled` never
/// takes their look away). Since 1.57.
fn themed(box: *const Box, st: *const css.Style) bool {
    return st.ui.appearance != .none and (box.field == .checkbox or box.field == .radio or box.field == .range);
}

/// Whether a field is drawn as the system draws it: its `appearance`
/// not `none`, its border and its ground the system sheet's
/// (`look.zig`), in the light scheme's colours or the dark's, and no
/// pictures - a page that sets either draws it in CSS's look, as Blink
/// does (`HasAuthorBorder`, `HasAuthorBackground`).
fn nativeLook(box: *const Box, st: *const css.Style) bool {
    if (st.ui.appearance == .none) return false;
    // The sheet's colours in the light scheme and the dark, then
    // disabled (since 1.57).
    const Want = struct { style: css.BorderStyle, width: i32, ground: []const u32, frame: []const u32 };
    const field_frame = [_]u32{ 0xFF767676, 0xFF858585, 0x4D767676 };
    const field_ground = [_]u32{ 0xFFFFFFFF, 0xFF3B3B3B, 0x4DEFEFEF, 0x4D3B3B3B };
    const button_ground = [_]u32{ 0xFFEFEFEF, 0xFF6B6B6B, 0x4DEFEFEF, 0x4D130101 };
    const want: Want = switch (box.field) {
        .text, .textarea => .{ .style = if (box.field == .text) .inset else .solid, .width = if (box.field == .text) 2 else 1, .ground = &field_ground, .frame = &field_frame },
        .button => .{ .style = .outset, .width = 2, .ground = &button_ground, .frame = &.{ 0xFF767676, 0xFF6B6B6B, 0x4D767676, 0x4DC3C3C3 } },
        .menu, .list => .{ .style = .solid, .width = 1, .ground = field_ground[0..2], .frame = &field_frame },
        .color => .{ .style = .solid, .width = 1, .ground = &button_ground, .frame = &.{ 0xFF767676, 0xFF858585, 0x4D767676, 0x4DC3C3C3 } },
        else => return false,
    };
    // At a zoom (since 1.62): its border zoomed as css.library zooms
    // one; a line of text, a textarea and a select's button drawn so
    // (`Painter.zoomedFrame`), a button, a colour and a list too (since
    // 1.67, `Painter.zoomedButton`).
    const width: i32 = if (box.zoom == 1) want.width * seam.unit else zoomedBorder(want.width, box.zoom);
    const e = st.edges;
    for (0..4) |side| {
        if (e.border_style[side] != want.style) return false;
        if (box.border[side] != width) return false;
        const c = colourOf(st, e.border_color[side]);
        if (std.mem.indexOfScalar(u32, want.frame, c) == null) return false;
        const r = e.radius[side];
        if (r.horizontal.px != 0 or r.horizontal.percent != 0 or r.horizontal.kind == .expression) return false;
    }
    const ground = colourOf(st, st.background.color);
    if (std.mem.indexOfScalar(u32, want.ground, ground) == null) return false;
    if (st.background.images) |images| {
        for (images[0..st.background.image_count]) |image| {
            if (image.url != null) return false;
        }
    }
    if (st.effects.background_images) |images| {
        for (images[0..st.effects.background_image_count]) |image| {
            if (image.kind != .none) return false;
        }
    }
    return true;
}

/// A border `px` wide at `zoom` as css.library snaps it (whole pixels,
/// at least one), in 64ths.
fn zoomedBorder(px: i32, zoom: f32) i32 {
    const v = @as(f64, @floatFromInt(px)) * zoom + 1e-3;
    const w: f64 = if (v < 1) 1 else @floor(v);
    return @intFromFloat(w * seam.unit);
}

pub fn colourOf(style: *const css.Style, c: css.Colour) u32 {
    return if (c.current) style.text.color.argb else c.argb;
}

/// Whether `will-change` names a property that makes a box a backdrop
/// root (Filter Effects 2's §3.4) - what a backdrop filter in it reads
/// stops there, as at a group.
fn backdropRoot(st: *const css.Style) bool {
    const names = std.mem.span(st.layout.will_change.names orelse return false);
    var words = std.mem.tokenizeAny(u8, names, ", ");
    while (words.next()) |word| {
        for ([_][]const u8{ "opacity", "filter", "backdrop-filter", "mix-blend-mode", "clip-path", "mask", "mask-image", "mask-border" }) |name| {
            if (std.ascii.eqlIgnoreCase(word, name)) return true;
        }
    }
    return false;
}

/// The root's `body` box, if it is the HTML one.
fn bodyOf(root: *const Box) ?*const Box {
    const n = root.node orelse return null;
    if (!tree.isHtml(n, .html)) return null;
    var child = root.first;
    while (child) |c| : (child = c.next) {
        const cn = c.node orelse continue;
        if (c.pseudo == .none and tree.isHtml(cn, .body)) return c;
    }
    return null;
}

/// A pen made `a` as opaque again (0 to 1).
fn fadedPen(pen: u32, a: f32) u32 {
    const alpha: f32 = @floatFromInt(pen >> 24);
    const out: u32 = @intFromFloat(@round(std.math.clamp(alpha * a, 0, 255)));
    return (out << 24) | (pen & 0x00FFFFFF);
}

/// How dark a video's controls' gradient is `t` of the way down it,
/// Chrome's steps between (`--gradient-steps`).
fn gradientAlpha(t: f32) f32 {
    const stops = [_][2]f32{
        .{ 0, 0 },         .{ 0.081, 0.013 }, .{ 0.155, 0.049 }, .{ 0.225, 0.104 },
        .{ 0.29, 0.175 },  .{ 0.353, 0.259 }, .{ 0.412, 0.352 }, .{ 0.471, 0.45 },
        .{ 0.529, 0.55 },  .{ 0.588, 0.648 }, .{ 0.647, 0.741 }, .{ 0.71, 0.825 },
        .{ 0.775, 0.896 }, .{ 0.845, 0.951 }, .{ 0.919, 0.987 }, .{ 1, 1 },
    };
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    var i: usize = 1;
    while (i < stops.len and stops[i][0] < t) i += 1;
    const a = stops[i - 1];
    const b = stops[i];
    return a[1] + (b[1] - a[1]) * (t - a[0]) / (b[0] - a[0]);
}

/// The `n`th caption track's name in the menu: its `label`, else its
/// `srclang`, else "Track" and its number.
fn trackLabel(player: *const media_mod.Player, n: u32) []const u8 {
    const track = media_mod.captionTrack(player, n) orelse return "";
    if (tree.attributeValue(track, "label")) |l| if (std.mem.trim(u8, l, " \t\n\r\x0C").len > 0) return l;
    if (tree.attributeValue(track, "srclang")) |l| if (l.len > 0) return l;
    return "Track";
}
