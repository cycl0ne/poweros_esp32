// SPDX-License-Identifier: MIT
//! What a page paints beyond squares of colour, text and pictures (the
//! plan's row 8, E39): boxes with rounded corners, gradients, shadows,
//! and groups - what a stacking context with an effect holds, drawn by
//! itself and then laid down as one: filtered, cut to its rounded box,
//! its clip path and its mask, blended and less opaque, transformed.
//!
//! The painter keeps what each such item needs in a `Store` beside the
//! display list; an item names its entry by its index. Each is drawn by
//! vector.library into pens of its own - 0xAARRGGBB, not premultiplied,
//! clear where nothing is - which are then laid over what is beneath:
//! html.library's DrawPage calls the library, tools/htmlcompare its
//! module, either as `vb`, the calls by their names, as svg.datatype's
//! draw takes them. A page without such items draws none of this.
//!
//! **Rounded corners** (CSS Backgrounds 3 §5): each corner's two radii,
//! made smaller all alike where two on a side would overlap; the box
//! inside the borders has them less the borders' widths. A border goes
//! round between the two, each side within the corners it shares.
//!
//! **Dashes and dots** (CSS Backgrounds 3 §4.2, since html.library
//! 1.14): a side of a border `dashed` or `dotted` is drawn along the line
//! half way through it, from the middle of one corner to the middle of
//! the next - round the corners where they are rounded -, a dash or a dot
//! on each corner and the rest spread evenly between: a dash three times
//! as long as the side is wide, two widths between them; a dot as wide
//! as the side, a width between them, square where it is less than three
//! pixels wide. Where the side beside it has no border, the first or the
//! last is a whole one at the side's end. A rule or a table's collapsed
//! border is a line of them (`Line`), the first at its start and the
//! last at its end.
//!
//! **Gradients** (CSS Images 3 §3, 4 §3): drawn the size of the tile a
//! background has for them. The stops are placed as §3.5.3 says - the
//! first at 0 and the last at the end where they have no place, none
//! before one before it, those without a place spread evenly between
//! those with one -, a hint as stops along the curve it makes, and
//! mixed in the space the gradient names (vector.library's
//! `PAINTF_SPACE`). A linear gradient's line runs through the middle,
//! as long as the box's corners need; to a corner, at the angle that
//! puts the middle's colour across the other two corners. A radial
//! gradient's ending shape is sized by its extent; a conic one turns
//! from up, clockwise.
//!
//! **Shadows** (CSS Backgrounds 3 §7): the box grown by the spread -
//! its radii as §7.1.1 grows them -, moved by the offset, blurred by a
//! Gaussian of half the blur radius, and seen only outside the box's
//! border (an outer one) or inside its padding box (an inset one).
//!
//! **Filters** (Filter Effects 1 §5): a group's list run over its pixels
//! as vector.library's `FilterLayer` primitives, each on the last's
//! output - `blur()` a Gaussian of the deviation it gives,
//! `drop-shadow()` of its third length, the colour functions as matrices
//! and transfers in the colours as written. A filter that names an
//! address (`url()`) runs the page's `<filter>` there in the box's
//! units (since 1.74), and draws the group unfiltered where it names
//! none the page runs. A backdrop filter
//! (Filter Effects 2) reads what is under the group within its border
//! box where it lands, its pixels mirrored past the box's edges, runs
//! there - its lengths scaled as the transform scales them -, and is
//! the first of the group's own pixels, within its shape.
//!
//! **Blending** (Compositing 1): a group laid on what is under it by its
//! `mix-blend-mode`, vector.library's `PushBlendLayer`; what it blends
//! with are the pixels of its stacking context's group.
//!
//! **Clip paths and masks** (CSS Masking 1): a basic shape or a box as a
//! path in the group's own pixels, its fill rule a polygon's; a mask's
//! layers - gradients and pictures, laid as a background's are - drawn
//! between `BeginMask` and `EndMask`, each put with those under it as
//! its `mask-composite` says, seen as coverage or luminance.
//!
//! **Fields** (row 10): the form controls drawn whole - a checkbox, a
//! radio button, a range, a meter, a progress bar, a colour's swatch,
//! a select's arrow - in the look of Blink's, their marks in the
//! accent colour (`accent-color`).
//!
//! **Icons** (row 21, since 1.58): a media element's controls' icons,
//! Material ones in a 24 by 24 box (`controls.icons`), their path data
//! filled at the size and place they are drawn.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const vector = sdk.vector;
const space_mod = @import("space.zig");
const memory_mod = @import("../memory.zig");
const seam = @import("seam.zig");
const stopcolour = @import("stopcolour.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Error = memory_mod.Error;

pub const Pen = sdk.graphics.Pen;

/// 64ths of a pixel as the whole pixel an edge falls on, the half up:
/// where the page's squares of colour put their edges.
pub fn pixels(v: i32) i32 {
    return @divFloor(v +| seam.unit / 2, seam.unit);
}

/// A box's corners' radii, across and down, in pixels: top left, top
/// right, bottom right, bottom left.
pub const Corners = [4][2]f32;

const square: Corners = .{ .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } };

/// A box on the page, in pixels, its corners rounded.
pub const Round = struct {
    x: f32,
    y: f32,
    width: f32,
    height: f32,
    radii: Corners = square,
    /// Each corner's `corner-shape` (since 1.73), `superellipse()`'s
    /// parameter: 1 round, 0 bevel, -1 scoop, +infinity square, -infinity
    /// notch. A box with a corner not round (`isShaped`) keeps the radii of
    /// the border box it was made from, and how far in from that border
    /// box its edges are (`inset`, top, right, bottom, left; less than 0
    /// out): its corners are worked out from those as Chrome 159 works
    /// them out (`addContour`) - not `inner`'s and `spread`'s radii.
    shape: [4]f32 = .{ 1, 1, 1, 1 },
    inset: [4]f32 = .{ 0, 0, 0, 0 },

    pub fn isSquare(r: Round) bool {
        for (r.radii, r.shape) |c, k| if (c[0] > 0 and c[1] > 0 and !(std.math.isInf(k) and k > 0)) return false;
        return true;
    }

    /// Whether a corner of it with radii is not round (`shape`).
    pub fn isShaped(r: Round) bool {
        for (r.radii, r.shape) |c, k| if (c[0] > 0 and c[1] > 0 and k != 1) return true;
        return false;
    }

    /// The radii made smaller, all by one factor, where two on a side
    /// add up to more than the side (CSS Backgrounds 3 §5.5).
    pub fn fitted(r: Round) Round {
        var out = r;
        var f: f32 = 1;
        // A shaped one's radii are its border box's (`inset`).
        const across = r.width + r.inset[1] + r.inset[3];
        const down = r.height + r.inset[0] + r.inset[2];
        const sums = [4]struct { f32, f32 }{
            .{ r.radii[0][0] + r.radii[1][0], across },
            .{ r.radii[1][1] + r.radii[2][1], down },
            .{ r.radii[2][0] + r.radii[3][0], across },
            .{ r.radii[3][1] + r.radii[0][1], down },
        };
        for (sums) |s| {
            if (s[0] > 0 and s[1] / s[0] < f) f = @max(0, s[1] / s[0]);
        }
        if (f < 1) {
            for (&out.radii) |*c| {
                c[0] *= f;
                c[1] *= f;
            }
        }
        // And smaller still where a corner not convex reaches into the
        // one opposite it (`oppositeCornersFactor`, as Chrome 159).
        const g = oppositeCornersFactor(across, down, out.radii, r.shape);
        if (g < 1) {
            for (&out.radii) |*c| {
                c[0] *= g;
                c[1] *= g;
            }
        }
        return out;
    }

    /// Inside borders `widths` wide - top, right, bottom, left -, each
    /// radius less the border's width beside it.
    pub fn inner(r: Round, widths: [4]f32) Round {
        if (r.isShaped()) {
            var out = r;
            out.x = r.x + widths[3];
            out.y = r.y + widths[0];
            out.width = @max(0, r.width - widths[1] - widths[3]);
            out.height = @max(0, r.height - widths[0] - widths[2]);
            for (&out.inset, widths) |*v, w| v.* += w;
            return out;
        }
        return .{
            .x = r.x + widths[3],
            .y = r.y + widths[0],
            .width = @max(0, r.width - widths[1] - widths[3]),
            .height = @max(0, r.height - widths[0] - widths[2]),
            .radii = .{
                .{ @max(0, r.radii[0][0] - widths[3]), @max(0, r.radii[0][1] - widths[0]) },
                .{ @max(0, r.radii[1][0] - widths[1]), @max(0, r.radii[1][1] - widths[0]) },
                .{ @max(0, r.radii[2][0] - widths[1]), @max(0, r.radii[2][1] - widths[2]) },
                .{ @max(0, r.radii[3][0] - widths[3]), @max(0, r.radii[3][1] - widths[2]) },
            },
        };
    }

    /// Grown by `d` on every side - shrunk where it is less than 0 -,
    /// its radii with it as a shadow's spread grows them (CSS
    /// Backgrounds 3 §7.1.1): a radius less than the spread by less.
    pub fn spread(r: Round, d: f32) Round {
        if (r.isShaped()) {
            var shaped = r;
            shaped.x = r.x - d;
            shaped.y = r.y - d;
            shaped.width = @max(0, r.width + 2 * d);
            shaped.height = @max(0, r.height + 2 * d);
            for (&shaped.inset) |*v| v.* -= d;
            return shaped;
        }
        var out = Round{ .x = r.x - d, .y = r.y - d, .width = @max(0, r.width + 2 * d), .height = @max(0, r.height + 2 * d), .radii = r.radii };
        for (&out.radii) |*c| {
            for (c) |*v| {
                if (v.* <= 0) continue;
                if (d >= 0 and v.* < d) {
                    const t = v.* / d - 1;
                    v.* += d * (1 + t * t * t);
                } else v.* = @max(0, v.* + d);
            }
        }
        return out;
    }

    pub fn moved(r: Round, dx: f32, dy: f32) Round {
        var out = r;
        out.x += dx;
        out.y += dy;
        return out;
    }
};

/// A gradient as it is drawn in a tile `width` by `height` pixels: its
/// stops' offsets 0 to 1 along what runs from its start to its end.
pub const Gradient = struct {
    kind: css.GradientKind,
    repeating: bool,
    width: f32,
    height: f32,
    /// Linear: from (`x1`, `y1`) to (`x2`, `y2`).
    x1: f32 = 0,
    y1: f32 = 0,
    x2: f32 = 0,
    y2: f32 = 0,
    /// Radial and conic: the centre. Radial: offset 0 at `r0` from it, 1
    /// at `rx` across, the ellipse `ry` down.
    cx: f32 = 0,
    cy: f32 = 0,
    rx: f32 = 0,
    ry: f32 = 0,
    r0: f32 = 0,
    /// Conic: offset 0 at `start`, 1 at `end`, in degrees clockwise from
    /// up.
    start: f32 = 0,
    end: f32 = 360,
    /// Conic: where its angles are measured from, the `from` angle - a
    /// pixel's angle 0 to 360 from it, its stops' offsets past 0 or 1
    /// never reached.
    from: f32 = 0,
    /// Its stops, from `stops[0]`, `stops[1]` of them, in the store.
    stops: [2]u32 = .{ 0, 0 },
    space: u32 = vector.SPACE_SRGB,
    hue: u32 = vector.HUE_SHORTER,
    /// Its first and last colours where it has no length to run along:
    /// the whole tile the last (CSS Images 3 §3.4.2, §3.5.4).
    flat: ?Pen = null,
};

/// A box's background colour or its border, rounded: `outer` filled,
/// less `inner` where there is one; each side of a border in its own
/// colour, `colours` top, right, bottom, left - a background's in the
/// first.
pub const RoundFill = struct {
    outer: Round,
    inner: ?Round = null,
    colours: [4]Pen,
    /// How each side of a border is drawn.
    strokes: [4]Stroke = @splat(.solid),
    /// A box's border or outline - `inner` its padding box, the sides'
    /// widths whole pixels - drawn as Blink's border painter draws one
    /// (`drawBorder`, since html.library 1.55): its sides one by one in
    /// Blink's order, each mitred at its corners as Blink mitres it.
    /// Not set: each side within its corners' diagonals, as before.
    border: bool = false,
};

/// How a border's side, an outline or a rule is drawn: whole, in dashes
/// or in dots; since html.library 1.55 also as two lines a third as
/// wide each (`double`), in two halves of the colour's shades
/// (`groove`, `ridge`) or in one of them (`inset`, `outset`) - its
/// colour's own, before it is shaded (`shades`).
pub const Stroke = enum(u8) { solid, dashed, dotted, double, groove, ridge, inset, outset };

/// A straight rule of dashes or dots: from its corner (`x`, `y`),
/// `length` along - down for `down` - and `width` wide, in pixels.
pub const Line = struct {
    x: f32,
    y: f32,
    length: f32,
    width: f32,
    down: bool,
    stroke: Stroke,
    colour: Pen,
};

/// A text decoration's line drawn dotted, dashed or wavy (since
/// html.library 1.73): Blink's decoration rectangle - from its corner
/// (`x`, `y`) `length` along the line and `thickness` thick, in pixels
/// from the item's corner -, drawn as Blink's `DecorationLinePainter`
/// draws it. Down a column (`turn`) the line's frame is turned a
/// quarter onto the page about the item's corner: clockwise, or with
/// `turn` 2 counterclockwise; across, `turn` 0.
pub const DecoLine = struct {
    x: f32,
    y: f32,
    length: f32,
    thickness: f32,
    style: DecoStyle,
    /// A wavy line's pattern moved back along it by this many pixels.
    shift: f32 = 0,
    turn: u8 = 0,
    colour: Pen,
    /// Where a line cut for the ink of its text is drawn
    /// (`text-decoration-skip-ink`, since 1.73): the pieces of
    /// `Store.pieces` from `pieces[0]`, `pieces[1]` of them - along the
    /// page's y for a turned line, else its x -, in 64ths from the
    /// item's corner, each on whole pixels; all of it for none.
    pieces: [2]u32 = .{ 0, 0 },
};

pub const DecoStyle = enum(u8) { dotted, dashed, wavy };

/// A box's shadow (`box-shadow`): `box` its border box, or its padding
/// box for one `inset`.
pub const Shadow = struct {
    box: Round,
    inset: bool,
    x: f32,
    y: f32,
    blur: f32,
    spread: f32,
    colour: Pen,
};

/// What a group is laid down with: how much of it shows, the transform
/// that takes its page's pixels to where they are drawn, and the
/// rounded box it is cut to, before the transform.
pub const Group = struct {
    opacity: f32 = 1,
    matrix: ?vector.Matrix = null,
    /// In place of `matrix` where its transform has depth - a turn about
    /// another axis than z with a perspective, `perspective()` - (since
    /// html.library 1.21): the 3 by 3 transform its plane is seen
    /// through (`space.Mat4.flat`), its pixels laid down where they are
    /// seen and nowhere behind the eye (`space.seenFlat`).
    seen: ?vector.Projective = null,
    /// Turned away from the eye with `backface-visibility: hidden`:
    /// drawn not at all.
    turned_away: bool = false,
    /// Of a box in a 3D rendering context, or one that holds one
    /// (`transform-style: preserve-3d`, since html.library 1.21): its
    /// place there, the store's `spaces` from 1 (0 for none). Its
    /// transform is that one's, not `matrix` or `seen`: drawn unturned on
    /// a layer of its own, and laid down with the context's other planes
    /// in order, back to front.
    space: u32 = 0,
    clip: ?Round = null,
    /// Its `filter`: where its filter functions start in the store's,
    /// and how many - run over it before it is cut, faded and moved.
    filters: [2]u32 = .{ 0, 0 },
    /// How it is laid on what is under it (`mix-blend-mode`): one of
    /// vector's `BLEND_*`.
    blend: u32 = vector.BLEND_NORMAL,
    /// Its `backdrop-filter`'s functions, run over what is under it
    /// within `shape` - its border box, from its corner - before it is
    /// drawn.
    backdrop: [2]u32 = .{ 0, 0 },
    shape: ?Round = null,
    /// Its `clip-path`: nothing of it shows outside this.
    clip_path: ?ClipShape = null,
    /// Its mask's layers in the store's, where they start and how many:
    /// it shows as much as they do.
    masks: [2]u32 = .{ 0, 0 },
    /// As far as what it holds draws, from its corner, in pixels - its
    /// filter's reach and its backdrop's shape with it, cut to its clips
    /// - as the page measures it once it is painted; null where that
    /// is not known: something in it moves with a scroll and no clip in
    /// it holds it. Its layer is no larger (`groupSource`).
    ink: ?Span = null,
    /// A box's own (`Painter.openGroup`): its `opacity` and its
    /// transform, which a frame or a state that changes those alone sets
    /// in it as it is, the page not painted again (`Page.repaint`).
    own: bool = false,
    /// Drawn apart from the page as a layer that moves (`paint.Layers.
    /// moving`), where it may be: a box's own group whose element's
    /// animations or transitions run, holding nothing that shifts
    /// (`Page.movingAt`).
    moving: bool = false,
    /// Of a group that moves, as far as what it holds landed in the
    /// frames since the page was painted, from its corner, in pixels:
    /// with where it lands now, where it is taken to be - what is drawn
    /// after it and there is drawn over it (`paint.layersOf`), which
    /// then changes no more as it goes round and round.
    swept: ?Span = null,
    /// A backdrop's root (`will-change` naming what makes one): what in
    /// it filters what is under it reads no further (Filter Effects 2's
    /// Backdrop Root).
    backdrop_root: bool = false,
    /// It keeps to itself what it holds that blends with what is under
    /// it (`blend`), or as a backdrop's root what filters that
    /// (`backdrop`): on a page that does either (`Store.backdrops`), a
    /// layer of its own (`drawnBare`).
    isolates: bool = false,
    /// The scale its layer is drawn at (since html.library 1.62): what it
    /// holds drawn that much larger - its text in its fonts at that size,
    /// its edges where they fall then -, and the layer laid down through
    /// its transform made that much smaller, so that what a transform
    /// scales up is as sharp as Chrome draws it. Of the page, from the
    /// groups it is in (`rasterOf`); set as the page is painted
    /// (`paint.rasterScales`), 1 for one drawn at the page's own.
    raster: f32 = 1,
    /// Its layer is drawn at the page's scale and on the page's pixels,
    /// whatever its transform (since 1.62): it holds what cannot be drawn
    /// at another (`paint.rasterScales`).
    fixed: bool = false,
};

/// The most and the least a group's layer is drawn scaled by
/// (`Group.raster`): past them, the layer is scaled when it is laid down.
pub const most_raster: f32 = 16;
pub const least_raster: f32 = 1.0 / 16.0;

/// The scale a group's layer is drawn at (`Group.raster`) where what it
/// is in is drawn at `parent`'s: what its transform does to a pixel
/// across and down - the lengths of its matrix's columns, as cc's
/// `gfx::TryComputeTransform2dScaleComponents` has them - times
/// `parent`'s. Chrome draws a box that is not composited - a 2D
/// transform alone does not make one - through its transform, every
/// edge and every text where it lands, as large as it lands. One that
/// scales alike across and down - a turn with it - is drawn that much
/// larger or smaller: as sharp as Chrome draws it. One that scales more
/// one way than the other (`rotateX()` flattened, a skew) is drawn at
/// the smaller, but never smaller than the page's pixel, so that the
/// layer laid down through its transform is made larger no way it need
/// not be and the edges it keeps on rows and columns stay sharp (cc
/// draws a composited layer at the larger of the two,
/// `LayerImpl::GetIdealContentsScale`, at most five times the smaller).
/// Within `least_raster` and `most_raster`; a transform that scales by
/// nothing is drawn as what it is in is. A plane seen with depth
/// (`Group.seen`) that is seen as large everywhere - `perspective()`
/// with `translateZ()` alone - is drawn as the 2D transform it is seen
/// through (`seenFlat`); one seen larger nearer the eye is drawn at the
/// page's (`scalesWithin`).
pub fn rasterOf(parent: f32, g: Group) f32 {
    const m = if (g.seen) |p| seenFlat(p) orelse return 1 else g.matrix orelse return parent;
    const across = std.math.hypot(m.a, m.b);
    const down = std.math.hypot(m.c, m.d);
    const lower = @min(across, down);
    if (!(lower > 0) or !std.math.isFinite(across) or !std.math.isFinite(down)) return parent;
    const higher = @max(across, down);
    const alike = higher - lower <= higher * (1.0 / 1024.0);
    const s = std.math.clamp(parent * lower, if (alike) least_raster else 1, most_raster);
    // A turn, or what rounds to none.
    return if (@abs(s - 1) < 1.0 / 1024.0) 1 else s;
}

/// The 2D transform a plane seen with depth is seen through where it is
/// seen as large everywhere - its W the same at every point, in front
/// of the eye -; null where it is not.
fn seenFlat(p: vector.Projective) ?vector.Matrix {
    if (p.m[6] != 0 or p.m[7] != 0 or !(p.m[8] > 0)) return null;
    const k = 1 / p.m[8];
    return .{ .a = p.m[0] * k, .b = p.m[3] * k, .c = p.m[1] * k, .d = p.m[4] * k, .e = p.m[2] * k, .f = p.m[5] * k };
}

/// Whether a group may be drawn at a scale (`Group.raster`), and laid on
/// a layer drawn at one: not a box of a 3D rendering context, laid down
/// plane by plane, nor a plane seen larger nearer the eye; not one that
/// reads what is under it (`backdrop-filter`), runs an SVG `<filter>`
/// whose lengths do not all scale (`Filter.scales`), or moves apart. (cc draws a plane seen with depth at the larger side
/// of what its transform makes of a pixel at its corner, rounded -
/// `ComputeApproximateMaxScale` -, its layer no larger than so many
/// tiles; a layer of ours holds all its plane may show, which may be
/// far more, and is drawn at the page's.)
pub fn scalesWithin(store: *const Store, g: Group) bool {
    if (g.space != 0 or g.moving or g.backdrop[1] > 0) return false;
    if (g.seen) |p| if (seenFlat(p) == null) return false;
    for (store.filtersOf(g)) |f| {
        if (f.kind == .url and !f.scales) return false;
    }
    return true;
}

/// Whether the primitives of an HTML box's SVG filter (`Filter.graph`)
/// are all as long drawn at a scale (`Filter.scales`): none whose
/// lengths `scaledPrimitive` does not scale - a light's place, a
/// turbulence's frequency, an image's, a kernel's unit, a tile's.
pub fn graphScales(store: *const Store, f: Filter) bool {
    const all = store.primitives.items();
    if (f.kind != .url or f.graph[1] == 0 or @as(u64, f.graph[0]) + f.graph[1] > all.len) return false;
    for (all[f.graph[0]..][0..f.graph[1]]) |one| switch (one.p.kind) {
        vector.FILTER_COMPONENT_TRANSFER, vector.FILTER_COLOUR_MATRIX, vector.FILTER_MERGE, vector.FILTER_FLOOD, vector.FILTER_COMPOSITE, vector.FILTER_BLEND, vector.FILTER_OFFSET, vector.FILTER_GAUSSIAN_BLUR, vector.FILTER_DROP_SHADOW, vector.FILTER_MORPHOLOGY => {},
        else => return false,
    };
    return true;
}

/// A primitive of an HTML box's SVG filter as long on a layer drawn `k`
/// times its pixels (`Group.raster`, `Filter.scales`): its subregion,
/// blur, offset and radius `k` times theirs.
fn scaledPrimitive(p: *vector.FilterPrimitive, k: f32) void {
    p.region = .{ .x = p.region.x * k, .y = p.region.y * k, .width = p.region.width * k, .height = p.region.height * k };
    switch (p.kind) {
        vector.FILTER_OFFSET => {
            p.as.offset.dx *= k;
            p.as.offset.dy *= k;
        },
        vector.FILTER_GAUSSIAN_BLUR => {
            p.as.blur.deviation_x *= k;
            p.as.blur.deviation_y *= k;
        },
        vector.FILTER_DROP_SHADOW => {
            p.as.drop_shadow.dx *= k;
            p.as.drop_shadow.dy *= k;
            p.as.drop_shadow.deviation_x *= k;
            p.as.drop_shadow.deviation_y *= k;
        },
        vector.FILTER_MORPHOLOGY => {
            p.as.morphology.radius_x *= k;
            p.as.morphology.radius_y *= k;
        },
        else => {},
    }
}

/// Where a page's pixels are drawn on a layer drawn at a scale
/// (`Group.raster`, since html.library 1.62): the page's pixel `a` -
/// its group's corner - at the layer's (`b`), every pixel `r` of the
/// layer's.
pub const Zoom = struct {
    r: f32,
    a: [2]i32,
    b: [2]f32,

    /// Where the page's `p` along `axis` (0 across, 1 down), in pixels,
    /// is on the layer.
    pub fn at(z: Zoom, axis: u1, p: f32) f32 {
        return z.r * (p - @as(f32, @floatFromInt(z.a[axis]))) + z.b[axis];
    }

    /// The same, of a place in 64ths, in 64ths: saturated.
    pub fn at64(z: Zoom, axis: u1, p: i32) i32 {
        const v = @as(f64, z.r) * (@as(f64, @floatFromInt(p)) - @as(f64, @floatFromInt(z.a[axis])) * 64) + @as(f64, z.b[axis]) * 64;
        return saturated(v);
    }

    /// A length in 64ths, as long on the layer.
    pub fn len64(z: Zoom, v: i32) i32 {
        return saturated(@as(f64, z.r) * @as(f64, @floatFromInt(v)));
    }

    /// The page's whole pixel `p` along `axis` on the layer, rounded to
    /// its nearest.
    pub fn whole(z: Zoom, axis: u1, p: i32) i32 {
        return saturated(@round(@as(f64, z.at(axis, @floatFromInt(p)))));
    }

    fn saturated(v: f64) i32 {
        const big: f64 = @floatFromInt(std.math.maxInt(i32));
        return @intFromFloat(std.math.clamp(@round(v), -big, big));
    }
};

/// Where a group whose corner is the page's pixel (`left`, `top`) lands
/// on what it is drawn in - `zoom` its, or the page's corner at (`ox`,
/// `oy`) -: its corner there, in whole pixels, and what moves it on past
/// them and scales it as that is drawn, before its own transform; none
/// where it is drawn as it is (since 1.62).
pub const Seat = struct { corner: [2]i32, pre: ?vector.Matrix };

pub fn seatOf(zoom: ?Zoom, ox: i32, oy: i32, left: i32, top: i32) Seat {
    const z = zoom orelse return .{ .corner = .{ ox + left, oy + top }, .pre = null };
    const tx = z.at(0, @floatFromInt(left));
    const ty = z.at(1, @floatFromInt(top));
    const big: f32 = 1 << 24;
    const cx = std.math.clamp(@floor(tx), -big, big);
    const cy = std.math.clamp(@floor(ty), -big, big);
    return .{ .corner = .{ @intFromFloat(cx), @intFromFloat(cy) }, .pre = vector.Matrix.translate(tx - cx, ty - cy).then(vector.Matrix.scale(z.r, z.r)) };
}

/// A group as it is laid where `seatOf` put it: its transform after
/// `pre`.
pub fn laidOf(g: Group, pre: ?vector.Matrix) Group {
    const p = pre orelse return g;
    var out = g;
    if (g.seen) |seen| {
        out.seen = vector.Projective.fromMatrix(p).then(seen);
        return out;
    }
    out.matrix = if (g.matrix) |m| p.then(m) else p;
    return out;
}

/// A group's layer: drawn `r` times its pixels (`Group.raster`), its
/// pixel `u` at the layer's `r * u + phase` from the group's corner -
/// the fraction that puts what it holds on the pixels it lands on, where
/// its transform moves it by whole pixels then -, `span` of it held, in
/// the layer's pixels from the group's corner (since 1.62).
pub const Plan = struct {
    r: f32,
    phase: [2]f32,
    span: Span,

    pub fn pixels(p: Plan) u64 {
        return @as(u64, @intCast(p.span[2] - p.span[0])) * @as(u64, @intCast(p.span[3] - p.span[1]));
    }

    /// Drawn at a scale or a fraction along: what it holds is drawn
    /// through a `Zoom`.
    pub fn zoomed(p: Plan) bool {
        return p.r != 1 or p.phase[0] != 0 or p.phase[1] != 0;
    }

    /// Its pen (0, 0), in the group's pixels.
    pub fn at(p: Plan) [2]f32 {
        return .{ (@as(f32, @floatFromInt(p.span[0])) - p.phase[0]) / p.r, (@as(f32, @floatFromInt(p.span[1])) - p.phase[1]) / p.r };
    }

    /// The page's pixels its layer holds, the group's corner at the
    /// page's (`left`, `top`): what is drawn there.
    pub fn cullOf(p: Plan, left: i32, top: i32) Span {
        const big: f32 = 1 << 24;
        const x0 = (@as(f32, @floatFromInt(p.span[0])) - p.phase[0]) / p.r;
        const y0 = (@as(f32, @floatFromInt(p.span[1])) - p.phase[1]) / p.r;
        const x1 = (@as(f32, @floatFromInt(p.span[2])) - p.phase[0]) / p.r;
        const y1 = (@as(f32, @floatFromInt(p.span[3])) - p.phase[1]) / p.r;
        return .{
            left +| @as(i32, @intFromFloat(std.math.clamp(@floor(x0), -big, big))),
            top +| @as(i32, @intFromFloat(std.math.clamp(@floor(y0), -big, big))),
            left +| @as(i32, @intFromFloat(std.math.clamp(@ceil(x1), -big, big))),
            top +| @as(i32, @intFromFloat(std.math.clamp(@ceil(y1), -big, big))),
        };
    }
};

/// How far past a whole pixel `v` is - none within a 256th of one, as
/// `laidWhole` takes it.
fn fractionOf(v: f32) f32 {
    if (@abs(v - @round(v)) <= 1.0 / 256.0) return 0;
    return v - @floor(v);
}

/// The layer of group `g` - as it is laid (`laidOf`) - drawn at
/// `raster`, to hold its pixels `source`: the fraction along that lands
/// what it holds on whole pixels where its transform moves and scales
/// it as the layer is drawn and by no more - the axes it does not turn,
/// each scaled by `raster` -, none along another.
pub fn planOf(g: Group, raster: f32, source: Span, fixed: bool) Plan {
    const m = g.matrix orelse vector.Matrix{};
    const near = 1.0 / 4096.0;
    const straight = !fixed and @abs(m.b) < near and @abs(m.c) < near;
    var phase = [2]f32{ 0, 0 };
    if (straight and @abs(m.a - raster) < near * raster) phase[0] = fractionOf(m.e);
    if (straight and @abs(m.d - raster) < near * raster) phase[1] = fractionOf(m.f);
    const big: f32 = 1 << 24;
    var span: Span = undefined;
    for (0..4) |i| {
        const v = raster * @as(f32, @floatFromInt(source[i])) + phase[i % 2];
        const edge = if (i < 2) @floor(v) else @ceil(v);
        span[i] = @intFromFloat(std.math.clamp(edge, -big, big));
    }
    if (span[2] <= span[0]) span[2] = span[0] + 1;
    if (span[3] <= span[1]) span[3] = span[1] + 1;
    return .{ .r = raster, .phase = phase, .span = span };
}

/// A run of whole pixels along an edge of a box drawn on a layer at a
/// scale (`DrawPage`'s `coverRect`), and how much of each it holds.
pub const Strip = struct { from: i32, to: i32, cover: f32 };

/// The pixels from `lo` to `hi` - fractions of them - in at most three
/// strips: the first pixel's part, those held whole, the last's part.
pub fn strips(lo: f32, hi: f32, out: *[3]Strip) usize {
    const near = 1.0 / 128.0;
    var a = @floor(lo);
    if (lo - a > 1 - near) a += 1;
    var b = @ceil(hi);
    if (b - hi > 1 - near) b -= 1;
    const first: i32 = @intFromFloat(a);
    const last: i32 = @intFromFloat(b);
    if (last - first <= 1) {
        out[0] = .{ .from = first, .to = first + 1, .cover = @min(hi - lo, 1) };
        return 1;
    }
    var n: usize = 0;
    var from = first;
    var to = last;
    const head = (a + 1) - lo;
    if (head < 1 - near) {
        out[n] = .{ .from = first, .to = first + 1, .cover = head };
        n += 1;
        from += 1;
    }
    const tail = hi - (b - 1);
    var tail_strip: ?Strip = null;
    if (tail < 1 - near) {
        tail_strip = .{ .from = last - 1, .to = last, .cover = tail };
        to -= 1;
    }
    if (to > from) {
        out[n] = .{ .from = from, .to = to, .cover = 1 };
        n += 1;
    }
    if (tail_strip) |t| {
        out[n] = t;
        n += 1;
    }
    return n;
}

/// `vb` - vector.library's calls by their names - drawing all it draws
/// `r` times as large: each matrix it is given scaled after, a blur's
/// deviation with it. What an item of the page draws on a layer drawn at
/// a scale (`Group.raster`, since html.library 1.62).
pub fn Zoomed(comptime VB: type) type {
    return struct {
        vb: VB,
        r: f32,

        const Z = @This();

        fn scaled(z: Z, matrix: ?*const vector.Matrix) vector.Matrix {
            const s = vector.Matrix.scale(z.r, z.r);
            return if (matrix) |m| s.then(m.*) else s;
        }

        pub fn FillPath(z: Z, canvas: *vector.Canvas, path: *vector.Path, matrix: ?*const vector.Matrix, paint: *const vector.Paint, rule: u32) i32 {
            const m = z.scaled(matrix);
            return z.vb.FillPath(canvas, path, &m, paint, rule);
        }
        pub fn StrokePath(z: Z, canvas: *vector.Canvas, path: *vector.Path, matrix: ?*const vector.Matrix, paint: *const vector.Paint, stroke: *const vector.Stroke) i32 {
            const m = z.scaled(matrix);
            return z.vb.StrokePath(canvas, path, &m, paint, stroke);
        }
        pub fn PushClip(z: Z, canvas: *vector.Canvas, path: *vector.Path, matrix: ?*const vector.Matrix, rule: u32) i32 {
            const m = z.scaled(matrix);
            return z.vb.PushClip(canvas, path, &m, rule);
        }
        pub fn BlurLayer(z: Z, canvas: *vector.Canvas, deviation_x: f32, deviation_y: f32) i32 {
            return z.vb.BlurLayer(canvas, deviation_x * z.r, deviation_y * z.r);
        }
        pub fn PopClip(z: Z, canvas: *vector.Canvas) void {
            z.vb.PopClip(canvas);
        }
        pub fn PushLayer(z: Z, canvas: *vector.Canvas, opacity: f32) i32 {
            return z.vb.PushLayer(canvas, opacity);
        }
        pub fn PushBlendLayer(z: Z, canvas: *vector.Canvas, opacity: f32, mode: u32) i32 {
            return z.vb.PushBlendLayer(canvas, opacity, mode);
        }
        pub fn PopLayer(z: Z, canvas: *vector.Canvas) void {
            z.vb.PopLayer(canvas);
        }
        pub fn BeginMask(z: Z, canvas: *vector.Canvas) i32 {
            return z.vb.BeginMask(canvas);
        }
        pub fn EndMask(z: Z, canvas: *vector.Canvas, kind: u32) i32 {
            return z.vb.EndMask(canvas, kind);
        }
        pub fn FilterLayer(z: Z, canvas: *vector.Canvas, primitives: [*]const vector.FilterPrimitive, count: u32, region: *const vector.Rect) i32 {
            return z.vb.FilterLayer(canvas, primitives, count, region);
        }
        pub fn ClearPath(z: Z, path: *vector.Path) void {
            z.vb.ClearPath(path);
        }
        pub fn MoveTo(z: Z, path: *vector.Path, x: f32, y: f32) void {
            z.vb.MoveTo(path, x, y);
        }
        pub fn LineTo(z: Z, path: *vector.Path, x: f32, y: f32) void {
            z.vb.LineTo(path, x, y);
        }
        pub fn QuadTo(z: Z, path: *vector.Path, x1: f32, y1: f32, x: f32, y: f32) void {
            z.vb.QuadTo(path, x1, y1, x, y);
        }
        pub fn CubicTo(z: Z, path: *vector.Path, x1: f32, y1: f32, x2: f32, y2: f32, x: f32, y: f32) void {
            z.vb.CubicTo(path, x1, y1, x2, y2, x, y);
        }
        pub fn ClosePath(z: Z, path: *vector.Path) void {
            z.vb.ClosePath(path);
        }
        pub fn AddRect(z: Z, path: *vector.Path, rect: *const vector.Rect, rx: f32, ry: f32) void {
            z.vb.AddRect(path, rect, rx, ry);
        }
        pub fn AddEllipse(z: Z, path: *vector.Path, cx: f32, cy: f32, rx: f32, ry: f32) void {
            z.vb.AddEllipse(path, cx, cy, rx, ry);
        }
        pub fn AddPathData(z: Z, path: *vector.Path, text: [*]const u8, length: u32) i32 {
            return z.vb.AddPathData(path, text, length);
        }
        pub fn TransformPath(z: Z, path: *vector.Path, matrix: *const vector.Matrix) void {
            z.vb.TransformPath(path, matrix);
        }
        pub fn movesPaths(z: Z) bool {
            return transforms(z.vb);
        }
        pub fn PathLength(z: Z, path: *vector.Path, matrix: ?*const vector.Matrix) f32 {
            return z.vb.PathLength(path, matrix);
        }
    };
}

/// A box's place in a 3D rendering context (`Group.space`).
pub const Space = struct {
    /// Its transform from its corner, in pixels: `space.Mat4`'s columns.
    m: [16]f64,
    /// It holds the context - `transform-style: preserve-3d` on a box
    /// whose own is drawn flat -: its own content and the planes in it
    /// put in order and laid down where it is. Else a plane of the
    /// context of the box it is in.
    root: bool,
    /// `backface-visibility: hidden`: not drawn where turned away.
    hidden_back: bool = false,
};

/// A `clip-path`'s basic shape, in pixels from its group's corner: a
/// rectangle with its corners rounded (`inset()`, a box alone), an
/// ellipse (`circle()`, `ellipse()`), or a polygon whose corners are
/// the store's `points`.
pub const ClipShape = struct {
    kind: enum { round, ellipse, polygon, path },
    round: Round = .{ .x = 0, .y = 0, .width = 0, .height = 0 },
    cx: f32 = 0,
    cy: f32 = 0,
    rx: f32 = 0,
    ry: f32 = 0,
    points: [2]u32 = .{ 0, 0 },
    /// `path()`'s data as written, or `shape()`'s as path data (since
    /// 1.73) - where it starts in `Store.texts` and how long it is -,
    /// drawn from (`cx`, `cy`), its reference box's corner, `scale`
    /// times as large: path()'s by the box's zoom.
    text: [2]u32 = .{ 0, 0 },
    scale: f32 = 1,
    evenodd: bool = false,
    /// An SVG `<clipPath>`'s shapes, each in its own space (since 1.79):
    /// where they start in `Store.clip_parts` and how many - in place of
    /// `text` where there are any -, laid as one path, from (`cx`, `cy`)
    /// `scale` times as large as `text` is.
    parts: [2]u32 = .{ 0, 0 },
    /// The box round it: x, y, width, height.
    bounds: [4]f32,

    /// What it is pushed with on a canvas `to_canvas` draws the group's
    /// pixels in: `path()`'s data moved to its reference box's corner.
    fn matrix(c: ClipShape, to_canvas: vector.Matrix) vector.Matrix {
        return if (c.kind == .path) to_canvas.then(vector.Matrix.translate(c.cx, c.cy)).then(vector.Matrix.scale(c.scale, c.scale)) else to_canvas;
    }

    /// Whether `vb` lays it as it is: false for an SVG clip with a
    /// shape to be moved where vector.library cannot move one (before
    /// 1.11, `transforms`), whose path would lack that shape.
    pub fn drawable(c: ClipShape, vb: anytype, store: *const Store) bool {
        if (c.kind != .path or c.parts[1] == 0 or transforms(vb)) return true;
        const all = store.clip_parts.items();
        if (@as(usize, c.parts[0]) + c.parts[1] > all.len) return true;
        for (all[c.parts[0]..][0..c.parts[1]]) |part| {
            const m = part.matrix;
            if (!(m.a == 1 and m.b == 0 and m.c == 0 and m.d == 1 and m.e == 0 and m.f == 0)) return false;
        }
        return true;
    }

    fn add(c: ClipShape, vb: anytype, path: *vector.Path, store: *const Store) void {
        switch (c.kind) {
            .round => addRound(vb, path, c.round, 0, 0),
            .ellipse => vb.AddEllipse(path, c.cx, c.cy, c.rx, c.ry),
            .polygon => {
                const points = store.points.items()[c.points[0]..][0..c.points[1]];
                if (points.len == 0) return;
                vb.MoveTo(path, points[0][0], points[0][1]);
                for (points[1..]) |q| vb.LineTo(path, q[0], q[1]);
                vb.ClosePath(path);
            },
            .path => {
                if (c.parts[1] > 0) return addParts(c, vb, path, store);
                const all = store.texts.items();
                if (@as(usize, c.text[0]) + c.text[1] > all.len) return;
                const text = all[c.text[0]..][0..c.text[1]];
                _ = vb.AddPathData(path, text.ptr, @intCast(text.len));
            },
        }
    }
};

/// A shape of an SVG `<clipPath>` (`ClipShape.parts`, since 1.79): its
/// path data - where it starts in `Store.texts`, how long it is -, and
/// its units into the clip's: its own transform, the clip's, and the
/// box of an element's units, where they are of that.
pub const ClipPart = struct {
    text: [2]u32,
    matrix: vector.Matrix,
};

/// A clip's shapes laid as one path: each added in its own units and
/// moved into the clip's by vector.library 1.11's `TransformPath` - the
/// path so far moved out of them first, then back -, their union as
/// the nonzero rule fills it. One whose units flatten it, and any where
/// the library is older than 1.11 that is moved, is left out.
fn addParts(c: ClipShape, vb: anytype, path: *vector.Path, store: *const Store) void {
    const all = store.clip_parts.items();
    if (@as(usize, c.parts[0]) + c.parts[1] > all.len) return;
    const texts = store.texts.items();
    const moves = transforms(vb);
    for (all[c.parts[0]..][0..c.parts[1]]) |part| {
        if (@as(usize, part.text[0]) + part.text[1] > texts.len) continue;
        const text = texts[part.text[0]..][0..part.text[1]];
        const m = part.matrix;
        const identity = m.a == 1 and m.b == 0 and m.c == 0 and m.d == 1 and m.e == 0 and m.f == 0;
        if (identity) {
            _ = vb.AddPathData(path, text.ptr, @intCast(text.len));
            continue;
        }
        if (!moves) continue;
        const back = m.invert() orelse continue;
        vb.TransformPath(path, &back);
        _ = vb.AddPathData(path, text.ptr, @intCast(text.len));
        vb.TransformPath(path, &m);
    }
}

/// Whether `vb` moves a path by a matrix (`TransformPath`): vector.library
/// 1.11 or later, or what draws as it does.
pub fn transforms(vb: anytype) bool {
    const T = @TypeOf(vb);
    const V = switch (@typeInfo(T)) {
        .pointer => |info| info.child,
        else => T,
    };
    if (@hasDecl(V, "movesPaths")) return vb.movesPaths();
    if (@hasDecl(V, "lib")) {
        const lib = vb.lib();
        return !(lib.version == vector.VECTOR_VERSION and lib.revision < TRANSFORM_REVISION);
    }
    return true;
}

/// vector.library's revision that has `TransformPath`.
pub const TRANSFORM_REVISION = 11;

/// A filter function of a group's (Filter Effects 1's §13): its lengths
/// in pixels, its colour a pen. One of kind `url` is an SVG `<filter>`
/// element's primitives (since html.library 1.61; `graph`), run over
/// the group within `region`.
pub const Filter = struct {
    kind: css.FilterKind,
    /// 1 for 100%; an angle in degrees.
    amount: f32 = 1,
    dx: f32 = 0,
    dy: f32 = 0,
    deviation: f32 = 0,
    colour: Pen = 0,
    /// A `url` one's primitives in the store's (`Store.primitives`):
    /// where they start and how many; none for an address no filter is
    /// found by, which is then run as none.
    graph: [2]u32 = .{ 0, 0 },
    /// A `url` one's filter region, from the group's corner, in pixels:
    /// x, y, width, height. Nothing of the group shows outside it, and
    /// what its primitives make - a flood's colour - shows anywhere in
    /// it, whatever the group holds there.
    region: [4]f32 = .{ 0, 0, 0, 0 },
    /// A `url` one's result tainted - made from `currentcolor` - as
    /// Chrome taints one: what the next filter of the list reads then
    /// is (since 1.74). Not drawn by.
    tainted: bool = false,
    /// A `url` one an HTML box's (`paint/layers.boxFilterOf`) whose
    /// primitives are all as long at a scale - their regions, blurs,
    /// offsets and radii times it (`scaledPrimitive`) -: its group may
    /// be drawn at one (`scalesWithin`), as Chrome draws a box with a
    /// 2D transform, filter and all, as large as it lands (since 1.74).
    scales: bool = false,
};

/// A primitive of an SVG `<filter>` (`Filter.graph`, since html.library
/// 1.61): vector.library's, its region from the group's corner in
/// pixels, its inputs by their places in the graph; what it reads
/// besides kept in the store - its transfers' tables and a kernel in
/// `numbers`, a merge's inputs in `inputs` - where they start and how
/// many, set into it as it is run (`runGraph`).
pub const Primitive = struct {
    p: vector.FilterPrimitive,
    /// Each channel's table of a transfer; a convolution's kernel the
    /// first.
    tables: [4][2]u32 = @splat(.{ 0, 0 }),
    inputs: [2]u32 = .{ 0, 0 },
};

/// The most primitives a graph runs (`Filter.graph`): they go to
/// `FilterLayer` at once, from the stack.
pub const most_primitives = 16;

/// A background's gradient: copies of it, the first with its corner at
/// (`x`, `y`) and the others every `step_x` across and `step_y` down -
/// none more that way where a step is 0 -, each `gradient.width` by
/// `gradient.height`; within `clip` where it is rounded.
pub const Tiles = struct {
    /// What each copy is: the gradient, or - where it is given - a
    /// picture, `width` by `height` (`Image`).
    gradient: Gradient = undefined,
    picture: ?*anyopaque = null,
    width: f32 = 0,
    height: f32 = 0,
    /// How the picture's pixels are turned (`Item.turn`).
    turn: u8 = 1,
    x: f32,
    y: f32,
    step_x: f32 = 0,
    step_y: f32 = 0,
    clip: ?Round = null,
    /// The part of the gradient each copy is made of, `width` by
    /// `height` - a slice of a `border-image`: left, top, right and
    /// bottom in the gradient's pixels; of a picture, in shares of its
    /// width and height (since 1.74: a reflection's mask's slice,
    /// `paint/layers.reflectMask`). Null: all of it, at its size.
    source: ?[4]f32 = null,
    /// Each copy's edges, and the clip's, on whole pens where they land
    /// - copies that meet leave no seam -, as Skia lays the parts of a
    /// nine-piece mask (a reflection's, since 1.74).
    snap: bool = false,

    fn size(t: Tiles) [2]f32 {
        return if (t.picture != null or t.source != null) .{ t.width, t.height } else .{ t.gradient.width, t.gradient.height };
    }
};

/// A picture's pixels, as its drawer keeps them: what `images.pixelsOf`
/// gives for a picture's handle, turned as `Item.turn` says.
pub const Image = struct {
    pens: [*]const Pen,
    width: u32,
    height: u32,
    bytes_per_row: u32,
};

/// A layer of a group's mask (CSS Masking 1's `mask-*`): its picture or
/// gradient laid as a background's is, from the group's corner; how it
/// goes with the layers under it; whether what it shows is its coverage
/// or its luminance.
pub const MaskLayer = struct {
    tiles: Tiles,
    composite: css.MaskComposite = .add,
    luminance: bool = false,
    /// A picture that could not be had: nothing, a layer still.
    none: bool = false,
};

/// A form control drawn whole (`fields.zig`): `x`, `y`, `width` and
/// `height` its content box in the page's pixels.
pub const Widget = struct {
    kind: Kind,
    x: f32,
    y: f32,
    width: f32,
    height: f32,
    /// Its marks' colour (`accent-color`) - a colour field's colour, an
    /// arrow's or a disclosure triangle's -, what is drawn on them, its
    /// ground, its frame, a bar's empty track.
    accent: Pen = 0xFF0075FF,
    on_accent: Pen = 0xFFFFFFFF,
    ground: Pen = 0xFFFFFFFF,
    frame: Pen = 0xFF767676,
    track: Pen = 0xFFEFEFEF,
    /// Checked; a disclosure triangle's details open.
    checked: bool = false,
    /// A disabled checkbox's or radio button's lighter layer, under its
    /// ground (Chrome's `PaintLightenLayer`); none where it is clear
    /// (since 1.57).
    lighten: Pen = 0,
    /// How far along a range, a meter or a progress bar is, 0 to 1;
    /// none for a progress bar that does not say.
    value: ?f32 = null,
    /// A range's content box, where its thumb moves - in the middle of
    /// it across, past it where it is thinner -, its track drawn over
    /// its border box (`x`, `y`, `width`, `height`) as Chrome draws it
    /// (since 1.57); null for one that is all content box.
    inner: ?Laid = null,
    /// From right to left: a bar fills from its right - from its bottom
    /// down a column.
    rtl: bool = false,
    /// Set down a column, its writing mode vertical (since 1.32): a
    /// range's, a meter's and a progress bar's track runs down; a
    /// select's arrow and an open disclosure triangle point to the side
    /// its blocks go to - the left in `vertical-rl` -, a closed one down
    /// the column, up it where `rtl`.
    column: Column = .across,
    /// Under `appearance: none` (since 1.35), as Blink draws its parts
    /// unstyled: a progress bar's gray track and green value, a range's
    /// thumb alone.
    plain: bool = false,
    /// Its element's effective zoom (since 1.67), where Chrome draws by
    /// it: a select's arrow, a colour's swatch.
    zoom: f32 = 1,

    pub const Kind = enum { checkbox, radio, range, meter, progress, colour, arrow, disclosure };
    pub const Column = enum(u8) { across, leftward, rightward };
};

/// `w`'s zoom, 1 where it is none.
fn zoomIn(w: Widget) f32 {
    return if (w.zoom > 0 and std.math.isFinite(w.zoom)) w.zoom else 1;
}

/// A rectangle along a field's track and across it (`Widget.column`):
/// `a` along, `c` across, as the page has it.
const Laid = struct { x: f32, y: f32, width: f32, height: f32 };

fn laid(down: bool, a: f32, c: f32, along: f32, across: f32) Laid {
    return if (down) .{ .x = c, .y = a, .width = across, .height = along } else .{ .x = a, .y = c, .width = along, .height = across };
}

/// An icon (`controls.icons`): its path data, in a 24 by 24 box, drawn
/// `size` pixels square from (`x`, `y`) - from the item's corner -,
/// filled with `pen` (since 1.58); by the even-odd rule where
/// `evenodd`, and stroked with `stroke` `stroke_width` pixels wide
/// over that - a permission element's icon (`permission.zig`, since
/// 1.77).
pub const Icon = struct {
    data: []const u8,
    x: f32,
    y: f32,
    size: f32,
    pen: Pen,
    evenodd: bool = false,
    stroke: Pen = 0,
    stroke_width: f32 = 0,
};

pub const Effect = union(enum) {
    round: RoundFill,
    line: Line,
    deco: DecoLine,
    tiles: Tiles,
    shadow: Shadow,
    group: Group,
    widget: Widget,
    icon: Icon,
    shaped: Shaped,
};

// --- border shapes (since 1.73) ---------------------------------------------------------

/// None of `Store.regions`.
pub const no_region = std.math.maxInt(u32);

/// A basic shape of a `border-shape` grown by `extent` (in where less than
/// 0), as Blink's `BorderShapePainter::OuterPathWithOffset` grows it: an
/// ellipse or a rounded rectangle exactly, Skia's `SkRRect::outset`;
/// anything else as the shape and its stroke `2 * extent` wide joined
/// (taken away where less than 0) - miters up to `miter` widths long,
/// round joins for `round_join` (a polygon's `round`).
pub const Region = struct {
    shape: ClipShape,
    extent: f32 = 0,
    miter: f32 = 4,
    round_join: bool = false,

    /// The box round it: x, y, right, bottom.
    pub fn reach(r: Region) [4]f32 {
        const b = r.shape.bounds;
        const e = @max(0, r.extent) * (if (r.round_join or r.miter <= 4) r.miter else 4);
        return .{ b[0] - e, b[1] - e, b[0] + b[2] + e, b[1] + b[3] + e };
    }
};

/// What a box with a `border-shape` draws of it (CSS Borders 4, since
/// 1.73): a region (`plus`, in `Store.regions`) filled - or its shape
/// stroked `stroke` wide -, `minus` taken from it, or everything but it
/// for `invert`; moved by (`dx`, `dy`) and blurred by `blur` (a shadow's
/// radius); then kept within `within` alone, or outside `outside`. In
/// `pen`, laid down at once, so that what overlaps in it is not drawn
/// twice. The regions from the item's corner, in pixels.
pub const Shaped = struct {
    plus: u32,
    minus: u32 = no_region,
    within: u32 = no_region,
    outside: u32 = no_region,
    invert: bool = false,
    stroke: f32 = 0,
    /// A stroke's dashes and gaps (`dotted`, `dashed`), and where it starts.
    dash: [2]f32 = .{ 0, 0 },
    dash_offset: f32 = 0,
    round_caps: bool = false,
    pen: Pen,
    blur: f32 = 0,
    dx: f32 = 0,
    dy: f32 = 0,
    /// Where the regions' (0, 0) is from the item's corner.
    at: [2]f32 = .{ 0, 0 },
};

/// Whether a path's data has nothing but straight lines (Blink gives a
/// border shape of lines alone miters as long as they come).
pub fn linesOnly(text: []const u8) bool {
    for (text) |c| switch (c) {
        'C', 'c', 'S', 's', 'Q', 'q', 'T', 't', 'A', 'a' => return false,
        else => {},
    };
    return true;
}

/// `r`'s shape as a path, moved by (`x`, `y`): its matrix.
fn regionPath(vb: anytype, path: *vector.Path, store: *const Store, shape: ClipShape, x: f32, y: f32) vector.Matrix {
    vb.ClearPath(path);
    shape.add(vb, path, store);
    return shape.matrix(vector.Matrix.translate(x, y));
}

/// Whether (`x`, `y`) is in `c` as it is filled: what a box's border
/// shape is found within (since 1.73). Within path data, whatever it
/// draws.
pub fn clipHolds(c: ClipShape, store: *const Store, x: f32, y: f32) bool {
    return switch (c.kind) {
        .round => roundHolds(c.round, x, y),
        .ellipse => blk: {
            if (!(c.rx > 0 and c.ry > 0)) break :blk false;
            const dx = (x - c.cx) / c.rx;
            const dy = (y - c.cy) / c.ry;
            break :blk dx * dx + dy * dy <= 1;
        },
        .polygon => inPolygon(store.points.items()[c.points[0]..][0..c.points[1]], x, y, c.evenodd),
        .path => true,
    };
}

/// Whether (`x`, `y`) is within `r`: its corners rounded, or the shapes
/// `corner-shape` gives them (since 1.73).
pub fn roundHolds(r: Round, x: f32, y: f32) bool {
    if (!r.isShaped()) return holds(r, x, y);
    if (x < r.x or x > r.x + r.width or y < r.y or y > r.y + r.height) return false;
    return shapedHolds(r, x, y);
}

/// `roundHolds` along a shaped box's contour, its points kept out of
/// the frames of what calls it.
noinline fn shapedHolds(r: Round, x: f32, y: f32) bool {
    var points: [4 * 62 + 1][2]f32 = undefined;
    return inPolygon(points[0..contourPoints(r, &points)], x, y, false);
}

/// Whether (`x`, `y`) is in the polygon with corners `points`, by the
/// nonzero rule or the even-odd one.
pub fn inPolygon(points: []const [2]f32, x: f32, y: f32, evenodd: bool) bool {
    if (points.len < 3) return false;
    var winding: i32 = 0;
    var crossed: u32 = 0;
    var from = points[points.len - 1];
    for (points) |to| {
        defer from = to;
        const side = (to[0] - from[0]) * (y - from[1]) - (x - from[0]) * (to[1] - from[1]);
        if (from[1] <= y) {
            if (to[1] > y and side > 0) {
                winding += 1;
                crossed += 1;
            }
        } else if (to[1] <= y and side < 0) {
            winding -= 1;
            crossed += 1;
        }
    }
    return if (evenodd) crossed % 2 == 1 else winding != 0;
}

/// `shape` grown or shrunk by `e` exactly, where it is an ellipse or a
/// rounded rectangle (Skia's `isOval` and `isRRect`); null for another.
fn grownExactly(shape: ClipShape, e: f32) ?ClipShape {
    var out = shape;
    switch (shape.kind) {
        .ellipse => {
            // A point stroked is nothing, as Skia strokes one.
            if (shape.rx <= 0 and shape.ry <= 0) return out;
            out.rx = shape.rx + e;
            out.ry = shape.ry + e;
            if (out.rx <= 0 or out.ry <= 0) {
                out.rx = 0;
                out.ry = 0;
            }
        },
        .round => {
            var r = shape.round;
            if (r.isShaped()) return null;
            if (r.width <= 0 and r.height <= 0) return out;
            r.x -= e;
            r.y -= e;
            r.width += 2 * e;
            r.height += 2 * e;
            if (r.width <= 0 or r.height <= 0) {
                r.width = 0;
                r.height = 0;
            }
            for (&r.radii) |*c| {
                if (c[0] > 0) c[0] = @max(0, c[0] + e);
                if (c[1] > 0) c[1] = @max(0, c[1] + e);
            }
            out.round = r.fitted();
        },
        else => return null,
    }
    return out;
}

/// A region as a clip shape (`Group.clip_path`), for a box's border
/// shape cutting off what it holds at its inner edge (since 1.73): an
/// ellipse or rectangle grown or shrunk exactly, a convex polygon's
/// sides moved in or out and met again - as Skia's difference with its
/// stroke has them, mitred -; any other region as its shape alone, its
/// new points kept in `store`.
pub fn regionClip(memory: anytype, store: *Store, r: Region) !ClipShape {
    if (r.extent == 0) return r.shape;
    if (grownExactly(r.shape, r.extent)) |g| return g;
    if (r.shape.kind != .polygon or r.round_join) return r.shape;
    const points = store.points.items()[r.shape.points[0]..][0..r.shape.points[1]];
    const n = points.len;
    if (n < 3 or n > 256) return r.shape;
    // Which way round it goes, and that it turns that way alone.
    var area: f32 = 0;
    for (points, 0..) |q, i| {
        const next = points[(i + 1) % n];
        area += q[0] * next[1] - next[0] * q[1];
    }
    if (area == 0) return r.shape;
    const sign: f32 = if (area > 0) 1 else -1;
    for (0..n) |i| {
        const a0 = points[i];
        const a1 = points[(i + 1) % n];
        const a2 = points[(i + 2) % n];
        const turn = (a1[0] - a0[0]) * (a2[1] - a1[1]) - (a1[1] - a0[1]) * (a2[0] - a1[0]);
        if (turn * sign < 0) return r.shape;
    }
    // Each side moved along its normal, outward for a positive extent.
    const start: u32 = @intCast(store.points.len);
    const inf = std.math.inf(f32);
    var lo = [2]f32{ inf, inf };
    var hi = [2]f32{ -inf, -inf };
    for (0..n) |i| {
        const prev = points[(i + n - 1) % n];
        const q = points[i];
        const next = points[(i + 1) % n];
        const n0 = sideNormal(prev, q, sign);
        const n1 = sideNormal(q, next, sign);
        // The two moved sides met: the point their normals' sum reaches,
        // as long as the miter.
        const sum = [2]f32{ n0[0] + n1[0], n0[1] + n1[1] };
        const dot = sum[0] * n0[0] + sum[1] * n0[1];
        if (dot <= 1e-6) return r.shape;
        const k = r.extent / dot;
        const at = [2]f32{ q[0] + sum[0] * k, q[1] + sum[1] * k };
        try store.points.append(memory, at);
        lo = .{ @min(lo[0], at[0]), @min(lo[1], at[1]) };
        hi = .{ @max(hi[0], at[0]), @max(hi[1], at[1]) };
    }
    var out = r.shape;
    out.points = .{ start, @intCast(n) };
    out.bounds = .{ lo[0], lo[1], @max(0, hi[0] - lo[0]), @max(0, hi[1] - lo[1]) };
    return out;
}

/// The unit normal of the side from `a` to `b` pointing out of a polygon
/// that goes round the way `sign` says.
fn sideNormal(a: [2]f32, b: [2]f32, sign: f32) [2]f32 {
    const dx = b[0] - a[0];
    const dy = b[1] - a[1];
    const l = @sqrt(dx * dx + dy * dy);
    if (l == 0) return .{ 0, 0 };
    return .{ sign * dy / l, -sign * dx / l };
}

/// The stroke a region's shape is grown by, `width` wide in pixels,
/// in the units of its path (`scale`).
fn regionStroke(r: Region, width: f32) vector.Stroke {
    const k = if (r.shape.kind == .path and r.shape.scale > 0) r.shape.scale else 1;
    return .{ .width = width / k, .join = if (r.round_join) vector.JOIN_ROUND else vector.JOIN_MITER, .cap = vector.CAP_BUTT, .miter_limit = r.miter };
}

/// A region filled in `colour`, opaque where it is, moved by (`x`, `y`).
fn fillRegion(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, r: Region, colour: vector.Colour, x: f32, y: f32) void {
    const rule = if (r.shape.evenodd) vector.RULE_EVENODD else vector.RULE_NONZERO;
    if (r.extent != 0) {
        if (grownExactly(r.shape, r.extent)) |g| {
            const m = regionPath(vb, path, store, g, x, y);
            _ = vb.FillPath(canvas, path, &m, &.{ .colour = colour }, rule);
            return;
        }
    }
    const m = regionPath(vb, path, store, r.shape, x, y);
    if (r.extent > 0) {
        // The shape and its stroke as one: on a layer, so that where they
        // overlap is not laid down twice.
        const layered = layerPushed(vb, canvas, vb.PushLayer(canvas, 1));
        _ = vb.FillPath(canvas, path, &m, &.{ .colour = colour }, rule);
        _ = vb.StrokePath(canvas, path, &m, &.{ .colour = colour }, &regionStroke(r, 2 * r.extent));
        if (layered) vb.PopLayer(canvas);
    } else if (r.extent < 0) {
        const layered = layerPushed(vb, canvas, vb.PushLayer(canvas, 1));
        _ = vb.FillPath(canvas, path, &m, &.{ .colour = colour }, rule);
        if (layered) {
            if (layerPushed(vb, canvas, vb.PushBlendLayer(canvas, 1, vector.BLEND_DESTINATION_OUT))) {
                _ = vb.StrokePath(canvas, path, &m, &.{ .colour = colour }, &regionStroke(r, -2 * r.extent));
                vb.PopLayer(canvas);
            }
            vb.PopLayer(canvas);
        }
    } else _ = vb.FillPath(canvas, path, &m, &.{ .colour = colour }, rule);
}

/// A layer laid down in `mode` holding a region, opaque.
fn regionLayer(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, r: Region, mode: u32, x: f32, y: f32) void {
    if (!layerPushed(vb, canvas, vb.PushBlendLayer(canvas, 1, mode))) return;
    fillRegion(vb, canvas, path, store, r, colourOf(0xFF000000), x, y);
    vb.PopLayer(canvas);
}

pub fn drawShaped(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, s: Shaped, ox: f32, oy: f32, width: u32, height: u32) void {
    const regions = store.regions.items();
    if (s.plus >= regions.len or s.pen >> 24 == 0) return;
    const alpha: f32 = @as(f32, @floatFromInt(s.pen >> 24)) / 255;
    const opaque_colour = colourOf(s.pen | 0xFF000000);
    // The whole laid down at the pen's alpha, drawn opaque on it.
    const layered = layerPushed(vb, canvas, vb.PushLayer(canvas, alpha));
    const colour = if (layered) opaque_colour else colourOf(s.pen);
    const blurred = s.blur > 0 and layerPushed(vb, canvas, vb.PushLayer(canvas, 1));
    const x = s.at[0] + s.dx - ox;
    const y = s.at[1] + s.dy - oy;
    const first = regions[s.plus];
    if (s.invert) {
        const far = blurReach(s.blur) + @abs(s.dx) + @abs(s.dy) + 2;
        const w: f32 = @floatFromInt(width);
        const h: f32 = @floatFromInt(height);
        vb.ClearPath(path);
        vb.AddRect(path, &.{ .x = -far, .y = -far, .width = w + 2 * far, .height = h + 2 * far }, 0, 0);
        _ = vb.FillPath(canvas, path, null, &.{ .colour = colour }, vector.RULE_NONZERO);
        regionLayer(vb, canvas, path, store, first, vector.BLEND_DESTINATION_OUT, x, y);
    } else if (s.stroke > 0) {
        const m = regionPath(vb, path, store, first.shape, x, y);
        var stroke = regionStroke(first, s.stroke);
        const k = s.stroke / stroke.width;
        var dashes: [2]f32 = .{ s.dash[0] / k, s.dash[1] / k };
        if (s.dash[0] > 0 or s.dash[1] > 0) {
            stroke.dashes = &dashes;
            stroke.dash_count = 2;
            stroke.dash_offset = s.dash_offset / k;
            if (s.round_caps) stroke.cap = vector.CAP_ROUND;
        }
        _ = vb.StrokePath(canvas, path, &m, &.{ .colour = colour }, &stroke);
    } else fillRegion(vb, canvas, path, store, first, colour, x, y);
    if (s.minus < regions.len) regionLayer(vb, canvas, path, store, regions[s.minus], vector.BLEND_DESTINATION_OUT, x, y);
    if (blurred) {
        _ = vb.BlurLayer(canvas, s.blur / 2, s.blur / 2);
        vb.PopLayer(canvas);
    }
    if (s.within < regions.len) regionLayer(vb, canvas, path, store, regions[s.within], vector.BLEND_DESTINATION_IN, s.at[0] - ox, s.at[1] - oy);
    if (s.outside < regions.len) regionLayer(vb, canvas, path, store, regions[s.outside], vector.BLEND_DESTINATION_OUT, s.at[0] - ox, s.at[1] - oy);
    if (layered) vb.PopLayer(canvas);
}

/// What the items of a display list draw beyond what an item holds.
pub const Store = struct {
    effects: List(Effect) = .{},
    stops: List(vector.Stop) = .{},
    filters: List(Filter) = .{},
    /// The corners of the polygons groups are cut to.
    points: List([2]f32) = .{},
    masks: List(MaskLayer) = .{},
    /// The places of boxes in 3D rendering contexts (`Group.space`).
    spaces: List(Space) = .{},
    /// The primitives of SVG filters (`Filter.graph`), and what they
    /// read besides (`Primitive`).
    primitives: List(Primitive) = .{},
    numbers: List(f32) = .{},
    inputs: List(i32) = .{},
    /// The path data groups are cut to (`ClipShape.text`, since 1.73).
    texts: List(u8) = .{},
    /// The regions of border shapes (`Shaped`, since 1.73).
    regions: List(Region) = .{},
    /// The pieces of the lines of text decorations cut for the ink of
    /// their text (`DecoLine.pieces`, `paint.Item.pieces`, since 1.73):
    /// from and to, in 64ths.
    pieces: List([2]i32) = .{},
    /// The shapes of SVG clips (`ClipShape.parts`, since 1.79).
    clip_parts: List(ClipPart) = .{},
    /// Whether a group is blended with what is under it, or filters it:
    /// what is drawn under one must then be on pixels of the drawer's
    /// own.
    backdrops: bool = false,
    /// How many groups blend with what is under them other than
    /// normally (`mix-blend-mode`) and are not yet within a group of
    /// their stacking context: one is made for it where they are.
    blending: u32 = 0,

    pub fn clear(s: *Store) void {
        s.effects.clear();
        s.stops.clear();
        s.filters.clear();
        s.points.clear();
        s.masks.clear();
        s.spaces.clear();
        s.primitives.clear();
        s.numbers.clear();
        s.inputs.clear();
        s.texts.clear();
        s.regions.clear();
        s.pieces.clear();
        s.clip_parts.clear();
        s.backdrops = false;
        s.blending = 0;
    }

    pub fn deinit(s: *Store, memory: Memory) void {
        s.effects.deinit(memory);
        s.stops.deinit(memory);
        s.filters.deinit(memory);
        s.points.deinit(memory);
        s.masks.deinit(memory);
        s.spaces.deinit(memory);
        s.primitives.deinit(memory);
        s.numbers.deinit(memory);
        s.texts.deinit(memory);
        s.regions.deinit(memory);
        s.pieces.deinit(memory);
        s.clip_parts.deinit(memory);
        s.inputs.deinit(memory);
    }

    /// A group's place in a 3D rendering context; null for none.
    pub fn spaceOf(s: *const Store, g: Group) ?Space {
        if (g.space == 0 or g.space > s.spaces.len) return null;
        return s.spaces.items()[g.space - 1];
    }

    pub fn filtersOf(s: *const Store, g: Group) []const Filter {
        return s.filters.items()[g.filters[0]..][0..g.filters[1]];
    }

    pub fn backdropOf(s: *const Store, g: Group) []const Filter {
        return s.filters.items()[g.backdrop[0]..][0..g.backdrop[1]];
    }

    /// An effect kept: its index.
    pub fn add(s: *Store, memory: Memory, e: Effect) Error!u32 {
        try s.effects.append(memory, e);
        return @intCast(s.effects.len - 1);
    }

    /// The pieces kept at `range` (`pieces`): none where it is not one.
    pub fn piecesOf(s: *const Store, range: [2]u32) []const [2]i32 {
        const all = s.pieces.items();
        if (range[1] == 0 or @as(u64, range[0]) + range[1] > all.len) return all[0..0];
        return all[range[0]..][0..range[1]];
    }

    pub fn stopsOf(s: *const Store, g: Gradient) []const vector.Stop {
        return s.stops.items()[g.stops[0]..][0..g.stops[1]];
    }
};

// --- gradients ----------------------------------------------------------------------

pub fn colourOf(pen: Pen) vector.Colour {
    return .{
        .r = @as(f32, @floatFromInt((pen >> 16) & 0xFF)) / 255,
        .g = @as(f32, @floatFromInt((pen >> 8) & 0xFF)) / 255,
        .b = @as(f32, @floatFromInt(pen & 0xFF)) / 255,
        .a = @as(f32, @floatFromInt(pen >> 24)) / 255,
    };
}

fn spaceOf(space: css.ColourSpace) u32 {
    return switch (space) {
        .srgb, .device_cmyk, .custom => vector.SPACE_SRGB,
        .hsl => vector.SPACE_HSL,
        .hwb => vector.SPACE_HWB,
        .srgb_linear => vector.SPACE_SRGB_LINEAR,
        .display_p3 => vector.SPACE_DISPLAY_P3,
        .display_p3_linear => vector.SPACE_DISPLAY_P3_LINEAR,
        .a98_rgb => vector.SPACE_A98_RGB,
        .prophoto_rgb => vector.SPACE_PROPHOTO_RGB,
        .rec2020 => vector.SPACE_REC2020,
        .xyz_d50 => vector.SPACE_XYZ_D50,
        .xyz_d65 => vector.SPACE_XYZ_D65,
        .lab => vector.SPACE_LAB,
        .lch => vector.SPACE_LCH,
        .oklab => vector.SPACE_OKLAB,
        .oklch => vector.SPACE_OKLCH,
    };
}

/// A stop placed on the line: where, in pixels (degrees for a conic
/// gradient), and its colour; or a hint.
const Placed = struct { at: f32, pen: Pen, hint: bool };

const most_stops = 256;

/// `g` resolved for a tile `width` by `height` pixels, its stops kept in
/// `store`; `lengths.px(lp, basis)` a length-percentage in pixels.
pub fn resolveGradient(memory: Memory, store: *Store, g: *const css.Gradient, width: f32, height: f32, lengths: anytype) Error!Gradient {
    var out = Gradient{ .kind = g.kind, .repeating = g.repeating, .width = width, .height = height };
    // The space css.library worked out: the one written, or sRGB or
    // Oklab by the stops' colours.
    out.space = spaceOf(g.space);
    out.hue = switch (g.hue) {
        .shorter => vector.HUE_SHORTER,
        .longer => vector.HUE_LONGER,
        .increasing => vector.HUE_INCREASING,
        .decreasing => vector.HUE_DECREASING,
    };
    // The line's length: what a percentage of a stop's place is of.
    var length: f32 = 0;
    switch (g.kind) {
        .linear => {
            const angle = lineAngle(g, width, height);
            const rad = angle * std.math.pi / 180;
            const dx = @sin(rad);
            const dy = -@cos(rad);
            length = @abs(width * dx) + @abs(height * dy);
            out.cx = width / 2;
            out.cy = height / 2;
            // The start and end for offsets 0 and 1, placed once the
            // stops are.
            out.x1 = dx;
            out.y1 = dy;
        },
        .radial => {
            out.cx = lengths.px(g.at[0], width);
            out.cy = lengths.px(g.at[1], height);
            const r = radialSize(g, out.cx, out.cy, width, height, lengths);
            out.rx = r[0];
            out.ry = r[1];
            length = r[0];
        },
        .conic => {
            out.cx = lengths.px(g.at[0], width);
            out.cy = lengths.px(g.at[1], height);
            length = 360;
        },
    }
    // The stops placed (CSS Images 3 §3.5.3).
    var placed: [most_stops]Placed = undefined;
    var given: [most_stops]bool = undefined;
    var n: usize = 0;
    const list = if (g.stops) |s| s[0..g.stop_count] else &[_]css.ColourStop{};
    for (list) |stop| {
        if (n == most_stops) break;
        placed[n] = .{ .at = 0, .pen = stop.colour.argb, .hint = stop.hint };
        given[n] = stop.given;
        if (stop.given) placed[n].at = if (g.kind == .conic) conicDegrees(stop.position) else lengths.px(stop.position, length);
        n += 1;
    }
    if (n == 0) return out;
    if (!given[0]) {
        placed[0].at = 0;
        given[0] = true;
    }
    if (!given[n - 1]) {
        placed[n - 1].at = length;
        given[n - 1] = true;
    }
    var most: f32 = placed[0].at;
    for (placed[0..n], given[0..n]) |*s, has| {
        if (!has) continue;
        if (s.at < most) s.at = most;
        most = s.at;
    }
    var i: usize = 0;
    while (i < n) : (i += 1) {
        if (given[i]) continue;
        var j = i;
        while (!given[j]) j += 1;
        const from = placed[i - 1].at;
        const to = placed[j].at;
        const count: f32 = @floatFromInt(j - i + 1);
        for (i..j) |k| placed[k].at = from + (to - from) * @as(f32, @floatFromInt(k - i + 1)) / count;
        i = j;
    }
    const first = placed[0].at;
    const last = placed[n - 1].at;
    // Where offsets 0 and 1 are: from the first stop to the last for a
    // repeating gradient; else the line itself, as far as the stops
    // reach past it.
    var lo: f32 = if (g.repeating) first else @min(0, first);
    const hi: f32 = if (g.repeating) last else @max(length, last);
    if (g.kind == .radial and lo < 0) lo = 0;
    if (hi - lo <= 0.0001) {
        // No length: the last colour all over; a repeating one the mean,
        // as near as one colour comes.
        out.flat = placed[n - 1].pen;
        return out;
    }
    switch (g.kind) {
        .linear => {
            const dx = out.x1;
            const dy = out.y1;
            out.x1 = out.cx + dx * (lo - length / 2);
            out.y1 = out.cy + dy * (lo - length / 2);
            out.x2 = out.cx + dx * (hi - length / 2);
            out.y2 = out.cy + dy * (hi - length / 2);
        },
        .radial => {
            if (out.rx <= 0 or out.ry <= 0) {
                out.flat = placed[n - 1].pen;
                return out;
            }
            const ratio = out.ry / out.rx;
            out.r0 = lo;
            out.rx = hi;
            out.ry = hi * ratio;
        },
        .conic => {
            out.from = @mod(finiteDegrees(g.angle), 360);
            out.start = out.from + lo;
            out.end = out.from + hi;
        },
    }
    // The stops, the hints made stops along their curves.
    const start = store.stops.len;
    i = 0;
    while (i < n) : (i += 1) {
        const s = placed[i];
        if (s.hint and i > 0 and i + 1 < n) {
            const a = placed[i - 1];
            const b = placed[i + 1];
            const span = b.at - a.at;
            if (span <= 0) continue;
            const h = std.math.clamp((s.at - a.at) / span, 0.001, 0.999);
            const power = @log(0.5) / @log(h);
            for (1..10) |k| {
                const t = @as(f32, @floatFromInt(k)) / 10;
                const mix = std.math.pow(f32, t, power);
                try store.stops.append(memory, .{ .offset = (a.at + span * t - lo) / (hi - lo), .colour = mixed(stopcolour.of(&list[i - 1].colour, null, g.space), stopcolour.of(&list[i + 1].colour, null, g.space), mix) });
            }
            continue;
        }
        if (s.hint) continue;
        const offset = (s.at - lo) / (hi - lo);
        // A stop's colour as written, past sRGB's gamut too; one that
        // leaves a component out two stops in one place, each taking it
        // from the neighbour on its side. `placed[i]` is `list[i]`
        // placed: its colour as written is the list's.
        const own = &list[i].colour;
        const before: ?*const css.Colour = if (i > 0) &list[i - 1].colour else null;
        const after: ?*const css.Colour = if (i + 1 < n) &list[i + 1].colour else null;
        if (own.none != 0 and before != null and after != null) {
            try store.stops.append(memory, .{ .offset = offset, .colour = stopcolour.of(own, before, g.space) });
            try store.stops.append(memory, .{ .offset = offset, .colour = stopcolour.of(own, after, g.space) });
        } else try store.stops.append(memory, .{ .offset = offset, .colour = stopcolour.of(own, before orelse after, g.space) });
    }
    out.stops = .{ @intCast(start), @intCast(store.stops.len - start) };
    return out;
}

/// `a` and `b` mixed, `t` of `b`, premultiplied as CSS mixes them.
fn mixed(ca: vector.Colour, cb: vector.Colour, t: f32) vector.Colour {
    const alpha = ca.a + (cb.a - ca.a) * t;
    if (alpha <= 0) return .{ .r = 0, .g = 0, .b = 0, .a = 0 };
    return .{
        .r = (ca.r * ca.a + (cb.r * cb.a - ca.r * ca.a) * t) / alpha,
        .g = (ca.g * ca.a + (cb.g * cb.a - ca.g * ca.a) * t) / alpha,
        .b = (ca.b * ca.a + (cb.b * cb.a - ca.b * ca.a) * t) / alpha,
        .a = alpha,
    };
}

/// A conic gradient's stop's place in degrees, an angle's or a
/// percentage of the turn: an infinite one (`calc(infinity * 1%)`) as far
/// as a float goes, as Chrome 159 clamps it, a NaN nothing (since 1.76).
fn conicDegrees(lp: css.LengthPercentage) f32 {
    return finiteDegrees(lp.px + lp.percent * 3.6);
}

fn finiteDegrees(v: f32) f32 {
    if (std.math.isNan(v)) return 0;
    return std.math.clamp(v, -1e9, 1e9);
}

/// A linear gradient's angle: the one written, or to a corner the one
/// whose line is square to the diagonal between the other two - in a
/// box wider than high, nearer up or down than across.
fn lineAngle(g: *const css.Gradient, width: f32, height: f32) f32 {
    if (g.corner == .none) return g.angle;
    const a = std.math.atan2(height, width) * 180 / std.math.pi;
    return switch (g.corner) {
        .top_right => a,
        .bottom_right => 180 - a,
        .bottom_left => 180 + a,
        .top_left => 360 - a,
        .none => g.angle,
    };
}

/// A radial gradient's radii, across and down (CSS Images 3 §3.2.2).
fn radialSize(g: *const css.Gradient, cx: f32, cy: f32, w: f32, h: f32, lengths: anytype) [2]f32 {
    const sides = [2]f32{ @min(@abs(cx), @abs(w - cx)), @min(@abs(cy), @abs(h - cy)) };
    const far_sides = [2]f32{ @max(@abs(cx), @abs(w - cx)), @max(@abs(cy), @abs(h - cy)) };
    switch (g.extent) {
        .size => {
            if (g.circle) {
                const r = lengths.px(g.size[0], w);
                return .{ r, r };
            }
            return .{ lengths.px(g.size[0], w), lengths.px(g.size[1], h) };
        },
        .closest_side, .farthest_side => {
            const s = if (g.extent == .closest_side) sides else far_sides;
            if (g.circle) {
                const r = if (g.extent == .closest_side) @min(s[0], s[1]) else @max(s[0], s[1]);
                return .{ r, r };
            }
            return s;
        },
        .closest_corner, .farthest_corner => {
            const s = if (g.extent == .closest_corner) sides else far_sides;
            const corner = @sqrt(s[0] * s[0] + s[1] * s[1]);
            if (g.circle) return .{ corner, corner };
            // The ellipse closest-side would be, grown to pass through
            // the corner: its radii by √2.
            if (s[0] == 0 or s[1] == 0) return .{ 0, 0 };
            return .{ s[0] * std.math.sqrt2, s[1] * std.math.sqrt2 };
        },
    }
}

/// A copy of `g`, `to_canvas` taking its tile's pixels to the canvas's
/// pens.
pub fn drawGradient(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, g: Gradient, to_canvas: vector.Matrix) void {
    drawGradientPart(vb, canvas, path, store, g, to_canvas, .{ 0, 0, g.width, g.height });
}

/// The part of a gradient from (`part[0]`, `part[1]`) to (`part[2]`,
/// `part[3]`), in its pixels, drawn through `to_canvas`.
fn drawGradientPart(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, g: Gradient, to_canvas: vector.Matrix, part: [4]f32) void {
    vb.ClearPath(path);
    vb.AddRect(path, &.{ .x = part[0], .y = part[1], .width = part[2] - part[0], .height = part[3] - part[1] }, 0, 0);
    if (g.flat) |pen| {
        _ = vb.FillPath(canvas, path, &to_canvas, &.{ .colour = colourOf(pen) }, vector.RULE_NONZERO);
        return;
    }
    const stops = store.stopsOf(g);
    if (stops.len == 0) return;
    var paint = vector.Paint{
        .stops = stops.ptr,
        .stop_count = @intCast(stops.len),
        .spread = if (g.repeating) vector.SPREAD_REPEAT else vector.SPREAD_PAD,
        .flags = vector.PAINTF_SPACE,
        .space = g.space,
        .hue = g.hue,
    };
    switch (g.kind) {
        .linear => {
            paint.kind = vector.PAINT_LINEAR;
            paint.x1 = g.x1;
            paint.y1 = g.y1;
            paint.x2 = g.x2;
            paint.y2 = g.y2;
        },
        .radial => {
            paint.kind = vector.PAINT_RADIAL;
            paint.r = g.rx;
            paint.fr = g.r0;
            // The circle squeezed into the ellipse, about its centre.
            const squeeze = if (g.rx > 0) g.ry / g.rx else 1;
            paint.matrix = vector.Matrix.translate(g.cx, g.cy).then(vector.Matrix.scale(1, squeeze));
        },
        .conic => {
            paint.kind = vector.PAINT_SWEEP;
            // From up, clockwise: the sweep's angles from across.
            paint.cx = 0;
            paint.cy = 0;
            // Round from the `from` angle, 0 to 360: a stop before 0 or
            // past 360 colours the ones between, nothing more.
            const turn = g.end - g.start;
            paint.start_angle = g.start - g.from;
            paint.end_angle = paint.start_angle + (if (turn > 0) turn else 360);
            paint.matrix = vector.Matrix.translate(g.cx, g.cy).then(vector.Matrix.rotate(g.from - 90));
        },
    }
    _ = vb.FillPath(canvas, path, &to_canvas, &paint, vector.RULE_NONZERO);
}

/// A gradient's colours averaged along it, premultiplied: each stretch
/// between two stops their mean as long as it is, the ends' colours as
/// far as the line goes past the first and last.
fn meanColour(store: *const Store, g: Gradient) ?vector.Colour {
    if (g.flat) |pen| return colourOf(pen);
    const stops = store.stopsOf(g);
    if (stops.len == 0) return null;
    var sum = [4]f32{ 0, 0, 0, 0 };
    var at: f32 = 0;
    var before = stops[0];
    const add = struct {
        fn of(total: *[4]f32, c: vector.Colour, weight: f32) void {
            total[0] += c.r * c.a * weight;
            total[1] += c.g * c.a * weight;
            total[2] += c.b * c.a * weight;
            total[3] += c.a * weight;
        }
    }.of;
    for (stops) |stop| {
        const to = std.math.clamp(stop.offset, at, 1);
        add(&sum, before.colour, (to - at) / 2);
        add(&sum, stop.colour, (to - at) / 2);
        at = to;
        before = stop;
    }
    add(&sum, before.colour, 1 - at);
    if (sum[3] <= 0) return .{ .a = 0 };
    return .{ .r = sum[0] / sum[3], .g = sum[1] / sum[3], .b = sum[2] / sum[3], .a = @min(sum[3], 1) };
}

/// The most copies of a gradient drawn for one item.
const most_copies = 4096;

/// A background's gradient drawn on a canvas `width` by `height` pens,
/// its pen (0, 0) at (`ox`, `oy`) from the item's corner: each copy
/// that reaches onto it.
pub fn drawTiles(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, images: anytype, t: Tiles, ox: f32, oy: f32, width: u32, height: u32) void {
    tilesThrough(vb, canvas, path, store, images, t, vector.Matrix.translate(-ox, -oy), .{ ox, oy, @floatFromInt(width), @floatFromInt(height) });
}

/// The copies of `t` that reach into `seen` - x, y, width and height,
/// in `t`'s units -, drawn through `to_canvas`.
fn tilesThrough(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, images: anytype, t: Tiles, to_canvas: vector.Matrix, seen: [4]f32) void {
    const size = t.size();
    if (size[0] <= 0 or size[1] <= 0) return;
    const image: ?Image = if (t.picture) |handle| images.pixelsOf(handle, t.turn) orelse return else null;
    var clipped = false;
    // Snapped only where the canvas is not turned.
    const snap = t.snap and to_canvas.b == 0 and to_canvas.c == 0 and to_canvas.a != 0 and to_canvas.d != 0;
    if (t.clip) |given| {
        var c = given;
        if (snap) {
            const e = snapped(to_canvas, .{ c.x, c.y, c.x + c.width, c.y + c.height });
            c = .{ .x = e[0], .y = e[1], .width = e[2] - e[0], .height = e[3] - e[1] };
        }
        vb.ClearPath(path);
        addRound(vb, path, c, 0, 0);
        if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, &to_canvas, vector.RULE_NONZERO))) return;
        clipped = true;
    }
    defer if (clipped) vb.PopClip(canvas);
    const across = copies(t.x, t.step_x, size[0], seen[0], seen[2]);
    const down = copies(t.y, t.step_y, size[1], seen[1], seen[3]);
    // A gradient's copies too many to draw, each under a pixel and none
    // apart: what they come to, the gradient's mean colour all over
    // (since 1.76), as Chrome 159's copies of a fraction of a pixel are.
    const count = (@as(i64, across[1]) - across[0] + 1) * (@as(i64, down[1]) - down[0] + 1);
    const small_x = size[0] < 1 and t.step_x <= size[0];
    const small_y = size[1] < 1 and t.step_y <= size[1];
    if (image == null and t.source == null and count > most_copies and small_x and small_y) {
        const mean = meanColour(store, t.gradient) orelse return;
        vb.ClearPath(path);
        vb.AddRect(path, &.{ .x = seen[0], .y = seen[1], .width = seen[2], .height = seen[3] }, 0, 0);
        _ = vb.FillPath(canvas, path, &to_canvas, &.{ .colour = mean }, vector.RULE_NONZERO);
        return;
    }
    // Copies under a pixel one way, none apart, of a gradient that does
    // not change that way (`to bottom` in copies 0.2px wide): each row
    // of them drawn as one copy stretched over the row - the gradient
    // the same, with no seams between copies' edges - as Chrome 159
    // shows them, the gradient running down each (since 1.76).
    if (image == null and t.source == null) {
        const g = t.gradient;
        if (mergedAxis(t)) |axis| {
            const along_x = axis == 0;
            const first = if (along_x) across[0] else down[0];
            const last = if (along_x) across[1] else down[1];
            const step = if (along_x) t.step_x else t.step_y;
            const extent = @as(f32, @floatFromInt(@as(i64, last) - first)) * step + size[if (along_x) 0 else 1];
            const stretch = extent / size[if (along_x) 0 else 1];
            const start = (if (along_x) t.x else t.y) + @as(f32, @floatFromInt(first)) * step;
            const other = if (along_x) down else across;
            var drawn: u32 = 0;
            var k = other[0];
            while (k <= other[1]) : (k += 1) {
                if (drawn == most_copies) return;
                drawn += 1;
                const m = if (along_x)
                    to_canvas.then(vector.Matrix.translate(start, t.y + @as(f32, @floatFromInt(k)) * t.step_y)).then(vector.Matrix.scale(stretch, 1))
                else
                    to_canvas.then(vector.Matrix.translate(t.x + @as(f32, @floatFromInt(k)) * t.step_x, start)).then(vector.Matrix.scale(1, stretch));
                const e = if (snap) snapped(m, .{ 0, 0, size[0], size[1] }) else [4]f32{ 0, 0, size[0], size[1] };
                drawGradientPart(vb, canvas, path, store, g, m, e);
            }
            return;
        }
    }
    var drawn: u32 = 0;
    var j = down[0];
    while (j <= down[1]) : (j += 1) {
        var i = across[0];
        while (i <= across[1]) : (i += 1) {
            if (drawn == most_copies) return;
            drawn += 1;
            const at_x = t.x + @as(f32, @floatFromInt(i)) * t.step_x;
            const at_y = t.y + @as(f32, @floatFromInt(j)) * t.step_y;
            const m = to_canvas.then(vector.Matrix.translate(at_x, at_y));
            // The copy's part drawn: all of it, or snapped.
            const e = if (snap) snapped(m, .{ 0, 0, size[0], size[1] }) else [4]f32{ 0, 0, size[0], size[1] };
            if (image) |im| {
                vb.ClearPath(path);
                vb.AddRect(path, &.{ .x = e[0], .y = e[1], .width = e[2] - e[0], .height = e[3] - e[1] }, 0, 0);
                // A slice of it scaled onto the copy, where one is given:
                // its pixels alone, none of its neighbours' read at its
                // edges (Skia's strict source rectangle).
                var from = [4]u32{ 0, 0, im.width, im.height };
                if (t.source) |part| {
                    const iw: f32 = @floatFromInt(im.width);
                    const ih: f32 = @floatFromInt(im.height);
                    from = .{
                        @intFromFloat(std.math.clamp(@round(part[0] * iw), 0, iw)),
                        @intFromFloat(std.math.clamp(@round(part[1] * ih), 0, ih)),
                        @intFromFloat(std.math.clamp(@round(part[2] * iw), 0, iw)),
                        @intFromFloat(std.math.clamp(@round(part[3] * ih), 0, ih)),
                    };
                }
                if (from[2] <= from[0] or from[3] <= from[1]) return;
                const pw: f32 = @floatFromInt(from[2] - from[0]);
                const ph: f32 = @floatFromInt(from[3] - from[1]);
                const first: [*]const Pen = @ptrFromInt(@intFromPtr(im.pens) + @as(usize, from[1]) * im.bytes_per_row + @as(usize, from[0]) * @sizeOf(Pen));
                const paint = vector.Paint{
                    .kind = vector.PAINT_IMAGE,
                    .image = first,
                    .image_width = from[2] - from[0],
                    .image_height = from[3] - from[1],
                    .image_bytes_per_row = im.bytes_per_row,
                    .matrix = vector.Matrix.scale(size[0] / pw, size[1] / ph),
                };
                _ = vb.FillPath(canvas, path, &m, &paint, vector.RULE_NONZERO);
            } else if (t.source) |s| {
                // The slice scaled onto the copy.
                const sw = s[2] - s[0];
                const sh = s[3] - s[1];
                if (sw <= 0 or sh <= 0) return;
                const onto = m.then(vector.Matrix.scale(size[0] / sw, size[1] / sh)).then(vector.Matrix.translate(-s[0], -s[1]));
                const kx = sw / size[0];
                const ky = sh / size[1];
                drawGradientPart(vb, canvas, path, store, t.gradient, onto, .{ s[0] + e[0] * kx, s[1] + e[1] * ky, s[0] + e[2] * kx, s[1] + e[3] * ky });
            } else drawGradient(vb, canvas, path, store, t.gradient, m);
        }
    }
}

/// The way - 0 across, 1 down - `t`'s copies of a gradient are drawn
/// as one stretched over each row or column (`tilesThrough`): each under
/// a pixel that way and none apart, the gradient the same all along it
/// - flat, or linear with its line across the copies to a ten-
/// thousandth (`to bottom`'s angle's sine is not 0 in a float). Null
/// for copies drawn each (pictures and slices too).
pub fn mergedAxis(t: Tiles) ?u1 {
    if (t.picture != null or t.source != null) return null;
    const g = t.gradient;
    const size = t.size();
    const small_x = size[0] < 1 and t.step_x <= size[0];
    const small_y = size[1] < 1 and t.step_y <= size[1];
    if (small_x and (g.flat != null or (g.kind == .linear and @abs(g.x2 - g.x1) <= @abs(g.y2 - g.y1) * 1e-4))) return 0;
    if (small_y and (g.flat != null or (g.kind == .linear and @abs(g.y2 - g.y1) <= @abs(g.x2 - g.x1) * 1e-4))) return 1;
    return null;
}

/// A rectangle - left, top, right, bottom - of the units `m` takes onto
/// a canvas it does not turn, its edges moved onto whole pens there.
fn snapped(m: vector.Matrix, r: [4]f32) [4]f32 {
    return .{
        (@round(m.a * r[0] + m.e) - m.e) / m.a,
        (@round(m.d * r[1] + m.f) - m.f) / m.d,
        (@round(m.a * r[2] + m.e) - m.e) / m.a,
        (@round(m.d * r[3] + m.f) - m.f) / m.d,
    };
}

/// The first and last copies along a side that reach into the span
/// from `from` `length` long: the first at `start`, one every `step`,
/// each `size` long.
fn copies(start: f32, step: f32, size: f32, from: f32, length: f32) [2]i32 {
    if (step <= 0) return .{ 0, 0 };
    const first = @floor((from - start - size) / step) + 1;
    const last = @floor((from + length - start) / step);
    const lo: i32 = @intFromFloat(std.math.clamp(first, -1e6, 1e6));
    const hi: i32 = @intFromFloat(std.math.clamp(last, -1e6, 1e6));
    return .{ lo, @max(lo, hi) };
}

/// An effect drawn on a canvas `width` by `height` pens, its pen (0, 0)
/// at (`ox`, `oy`) from the item's corner. A group is laid down by
/// `drawGroup`, not here.
pub fn draw(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, images: anytype, e: Effect, ox: f32, oy: f32, width: u32, height: u32) void {
    switch (e) {
        .round => |f| drawRound(vb, canvas, path, f, ox, oy),
        .line => |l| drawLine(vb, canvas, path, l, ox, oy),
        .deco => |d| drawDecoPieces(vb, canvas, path, store, d, ox, oy),
        .tiles => |t| drawTiles(vb, canvas, path, store, images, t, ox, oy, width, height),
        .shadow => |s| drawShadow(vb, canvas, path, s, ox, oy, width, height),
        .group => {},
        .widget => |w| drawWidget(vb, canvas, path, w, ox, oy),
        .icon => |i| drawIcon(vb, canvas, path, i, ox, oy),
        .shaped => |sh| drawShaped(vb, canvas, path, store, sh, ox, oy, width, height),
    }
}

/// An icon's path filled where it is drawn (since 1.58).
pub fn drawIcon(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, i: Icon, ox: f32, oy: f32) void {
    const stroked = i.stroke >> 24 != 0 and i.stroke_width > 0;
    if (i.size <= 0 or (i.pen >> 24 == 0 and !stroked)) return;
    vb.ClearPath(path);
    if (vb.AddPathData(path, i.data.ptr, @intCast(i.data.len)) < 0) return;
    const k = i.size / 24;
    const m = vector.Matrix.translate(i.x - ox, i.y - oy).then(vector.Matrix.scale(k, k));
    if (i.pen >> 24 != 0) _ = vb.FillPath(canvas, path, &m, &.{ .colour = colourOf(i.pen) }, if (i.evenodd) vector.RULE_EVENODD else vector.RULE_NONZERO);
    // Its width in the page's pixels, as the path is drawn scaled.
    if (stroked) _ = vb.StrokePath(canvas, path, &m, &.{ .colour = colourOf(i.stroke) }, &.{ .width = i.stroke_width / k });
}

// --- fields ---------------------------------------------------------------------------

fn fill(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, pen: Pen) void {
    _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(pen) }, vector.RULE_NONZERO);
}

fn rounded(vb: anytype, path: *vector.Path, x: f32, y: f32, w: f32, h: f32, r: f32, ox: f32, oy: f32) void {
    const c = @min(r, @min(w, h) / 2);
    addRound(vb, path, .{ .x = x, .y = y, .width = w, .height = h, .radii = .{ .{ c, c }, .{ c, c }, .{ c, c }, .{ c, c } } }, ox, oy);
}

/// A line a pixel wide within the edge of the rectangle at (`x`, `y`)
/// on the page, along the rectangle half a pixel in, its corners `r`
/// round, as Skia draws it there (since 1.57): a hairline
/// (`SkDrawTreatAsHairline`), each of its pixels as much as Skia's
/// `SkScan_Antihair` covers - the outline as Skia lays it (`Outline`),
/// its conics cut into quadratics and those into lines, each line a
/// pixel thick across the way it mostly goes.
fn lineWithin(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, x: f32, y: f32, w: f32, h: f32, r: f32, pen: Pen, ox: f32, oy: f32) void {
    if (w <= 1 or h <= 1) return;
    const outline = Outline.of(x - ox + 0.5, y - oy + 0.5, w - 1, h - 1, r);
    var hair: Hair = .{ .pen = pen };
    const Quads = struct {
        hair: *Hair,
        vb: @TypeOf(vb),
        canvas: *vector.Canvas,
        path: *vector.Path,
        fn quad(q: @This(), p0: Point, p1: Point, p2: Point) void {
            q.hair.quad(q.vb, q.canvas, q.path, p0, p1, p2);
        }
    };
    const quads: Quads = .{ .hair = &hair, .vb = vb, .canvas = canvas, .path = path };
    for (outline.pieces[0..outline.count]) |piece| {
        if (piece.weight == 0) hair.line(vb, canvas, path, piece.from, piece.to) else conicQuads(quads, piece.from, piece.control, piece.to, piece.weight);
    }
    hair.flush(vb, canvas, path);
}

/// The rectangle at (`x`, `y`) on the page, its corners `r` round,
/// filled as Skia fills it (since 1.57): its outline as Skia lays it
/// (`Outline`), its conics cut into quadratics - an oval a little
/// fuller than a circle where it is small.
fn fillSkia(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, x: f32, y: f32, w: f32, h: f32, r: f32, pen: Pen, ox: f32, oy: f32) void {
    if (w <= 0 or h <= 0) return;
    const outline = Outline.of(x - ox, y - oy, w, h, r);
    vb.ClearPath(path);
    const Quads = struct {
        vb: @TypeOf(vb),
        path: *vector.Path,
        fn quad(q: @This(), _: Point, p1: Point, p2: Point) void {
            q.vb.QuadTo(q.path, p1[0], p1[1], p2[0], p2[1]);
        }
    };
    const quads: Quads = .{ .vb = vb, .path = path };
    vb.MoveTo(path, outline.pieces[0].from[0], outline.pieces[0].from[1]);
    for (outline.pieces[0..outline.count]) |piece| {
        if (piece.weight == 0) vb.LineTo(path, piece.to[0], piece.to[1]) else conicQuads(quads, piece.from, piece.control, piece.to, piece.weight);
    }
    vb.ClosePath(path);
    fill(vb, canvas, path, pen);
}

const Point = [2]f32;

/// A rounded rectangle's outline as Skia lays it (`SkPath::addRRect`,
/// clockwise from its left side's bottom; an oval as `SkPath::Oval`,
/// clockwise from its right): its sides' lines and its corners' conics
/// - quarters of an ellipse, their weight a half of the root of 2 -,
/// radii too large for it shrunk together (`SkRRect::setRectXY`), as
/// large as it in both ways an oval (since 1.57).
const Outline = struct {
    const Piece = struct { from: Point, control: Point = .{ 0, 0 }, to: Point, weight: f32 = 0 };
    pieces: [8]Piece = undefined,
    count: usize = 0,

    fn of(x: f32, y: f32, w: f32, h: f32, radius: f32) Outline {
        var o: Outline = .{};
        const l = x;
        const t = y;
        const rt = x + w;
        const b = y + h;
        var c = @max(0, radius);
        if (c > 0 and (2 * c > w or 2 * c > h)) c *= @min(w / (2 * c), h / (2 * c));
        const k: f32 = 0.707106781;
        if (c <= 0) {
            o.line(.{ l, b }, .{ l, t });
            o.line(.{ l, t }, .{ rt, t });
            o.line(.{ rt, t }, .{ rt, b });
            o.line(.{ rt, b }, .{ l, b });
        } else if (c >= w / 2 and c >= h / 2) {
            const cx = (l + rt) / 2;
            const cy = (t + b) / 2;
            o.conic(.{ rt, cy }, .{ rt, b }, .{ cx, b }, k);
            o.conic(.{ cx, b }, .{ l, b }, .{ l, cy }, k);
            o.conic(.{ l, cy }, .{ l, t }, .{ cx, t }, k);
            o.conic(.{ cx, t }, .{ rt, t }, .{ rt, cy }, k);
        } else {
            o.line(.{ l, b - c }, .{ l, t + c });
            o.conic(.{ l, t + c }, .{ l, t }, .{ l + c, t }, k);
            o.line(.{ l + c, t }, .{ rt - c, t });
            o.conic(.{ rt - c, t }, .{ rt, t }, .{ rt, t + c }, k);
            o.line(.{ rt, t + c }, .{ rt, b - c });
            o.conic(.{ rt, b - c }, .{ rt, b }, .{ rt - c, b }, k);
            o.line(.{ rt - c, b }, .{ l + c, b });
            o.conic(.{ l + c, b }, .{ l, b }, .{ l, b - c }, k);
        }
        return o;
    }

    fn line(o: *Outline, from: Point, to: Point) void {
        o.pieces[o.count] = .{ .from = from, .to = to };
        o.count += 1;
    }

    fn conic(o: *Outline, from: Point, control: Point, to: Point, weight: f32) void {
        o.pieces[o.count] = .{ .from = from, .control = control, .to = to, .weight = weight };
        o.count += 1;
    }
};

/// A conic as quadratics into `sink` (`SkAutoConicToQuads`, a quarter
/// of a pixel near): cut in halves until they are that near it, each
/// half's ends kept in order down the page (`SkConic::chop`).
fn conicQuads(sink: anytype, p0: Point, p1: Point, p2: Point, weight: f32) void {
    const a = weight - 1;
    const k = a / (4 * (2 + a));
    const ex = k * (p0[0] - 2 * p1[0] + p2[0]);
    const ey = k * (p0[1] - 2 * p1[1] + p2[1]);
    var err = @sqrt(ex * ex + ey * ey);
    var pow2: u32 = 0;
    while (pow2 < 5) : (pow2 += 1) {
        if (err <= 0.25) break;
        err *= 0.25;
    }
    conicHalves(sink, p0, p1, p2, weight, pow2);
}

fn conicHalves(sink: anytype, p0: Point, p1: Point, p2: Point, weight: f32, level: u32) void {
    if (level == 0) return sink.quad(p0, p1, p2);
    const scale = 1 / (1 + weight);
    const w = @sqrt(0.5 + weight * 0.5);
    const wp1 = Point{ weight * p1[0], weight * p1[1] };
    var m = Point{ (p0[0] + 2 * wp1[0] + p2[0]) * scale * 0.5, (p0[1] + 2 * wp1[1] + p2[1]) * scale * 0.5 };
    var c0 = Point{ (p0[0] + wp1[0]) * scale, (p0[1] + wp1[1]) * scale };
    var c1 = Point{ (wp1[0] + p2[0]) * scale, (wp1[1] + p2[1]) * scale };
    if (between(p0[1], p1[1], p2[1])) {
        if (!between(p0[1], m[1], p2[1])) m[1] = if (@abs(m[1] - p0[1]) < @abs(m[1] - p2[1])) p0[1] else p2[1];
        if (!between(p0[1], c0[1], m[1])) c0[1] = p0[1];
        if (!between(m[1], c1[1], p2[1])) c1[1] = p2[1];
    }
    conicHalves(sink, p0, c0, m, w, level - 1);
    conicHalves(sink, m, c1, p2, w, level - 1);
}

fn between(a: f32, b: f32, c: f32) bool {
    return (a - b) * (c - b) <= 0;
}

/// The pixels a hairline covers on a canvas, as Skia's `SkScan_Antihair`
/// covers them, gathered to be filled a few at a time: those covered
/// alike in one path (since 1.57). A pixel covered twice is laid over
/// itself, as Skia's blitter blends it twice.
const Hair = struct {
    const Blit = struct { x: i16, y: i16, cover: u8 };
    const half: i32 = 1 << 15;

    pen: Pen,
    blits: [160]Blit = undefined,
    count: usize = 0,

    fn put(hair: *Hair, vb: anytype, canvas: *vector.Canvas, path: *vector.Path, x: i32, y: i32, cover: i32) void {
        if (cover <= 0) return;
        if (hair.count == hair.blits.len) hair.flush(vb, canvas, path);
        hair.blits[hair.count] = .{
            .x = @intCast(std.math.clamp(x, -32768, 32767)),
            .y = @intCast(std.math.clamp(y, -32768, 32767)),
            .cover = @intCast(@min(cover, 255)),
        };
        hair.count += 1;
    }

    fn flush(hair: *Hair, vb: anytype, canvas: *vector.Canvas, path: *vector.Path) void {
        const blits = hair.blits[0..hair.count];
        var n = blits.len;
        var i: usize = 0;
        while (i < n) : (i += 1) {
            var j = i + 1;
            while (j < n) {
                if (blits[j].x == blits[i].x and blits[j].y == blits[i].y) {
                    const a: u32 = blits[i].cover;
                    const b: u32 = blits[j].cover;
                    blits[i].cover = @intCast(255 - (255 - a) * (255 - b) / 255);
                    blits[j] = blits[n - 1];
                    n -= 1;
                } else j += 1;
            }
        }
        while (n > 0) {
            const cover = blits[0].cover;
            vb.ClearPath(path);
            var k: usize = 0;
            while (k < n) {
                if (blits[k].cover == cover) {
                    vb.AddRect(path, &.{ .x = @floatFromInt(blits[k].x), .y = @floatFromInt(blits[k].y), .width = 1, .height = 1 }, 0, 0);
                    blits[k] = blits[n - 1];
                    n -= 1;
                } else k += 1;
            }
            var colour = colourOf(hair.pen);
            colour.a *= @as(f32, @floatFromInt(cover)) / 255;
            _ = vb.FillPath(canvas, path, null, &.{ .colour = colour }, vector.RULE_NONZERO);
        }
        hair.count = 0;
    }

    /// A quadratic in lines (`hair_quad`): twice as many for each four
    /// times as far as its control point stands off its chord, up to 32.
    fn quad(hair: *Hair, vb: anytype, canvas: *vector.Canvas, path: *vector.Path, p0: Point, p1: Point, p2: Point) void {
        const dx: u32 = @intFromFloat(@min(1e6, @ceil(@abs((p0[0] + p2[0]) * 0.5 - p1[0]))));
        const dy: u32 = @intFromFloat(@min(1e6, @ceil(@abs((p0[1] + p2[1]) * 0.5 - p1[1]))));
        const d = if (dx > dy) dx + (dy >> 1) else dy + (dx >> 1);
        const level: u5 = @intCast(@min(5, (33 - @as(u32, @clz(d))) >> 1));
        const lines: u32 = @as(u32, 1) << level;
        const a = Point{ p2[0] - 2 * p1[0] + p0[0], p2[1] - 2 * p1[1] + p0[1] };
        const b = Point{ 2 * (p1[0] - p0[0]), 2 * (p1[1] - p0[1]) };
        const dt = 1 / @as(f32, @floatFromInt(lines));
        var t: f32 = 0;
        var from = p0;
        var i: u32 = 1;
        while (i < lines) : (i += 1) {
            t += dt;
            const to = Point{ (a[0] * t + b[0]) * t + p0[0], (a[1] * t + b[1]) * t + p0[1] };
            hair.line(vb, canvas, path, from, to);
            from = to;
        }
        hair.line(vb, canvas, path, from, p2);
    }

    fn line(hair: *Hair, vb: anytype, canvas: *vector.Canvas, path: *vector.Path, p0: Point, p1: Point) void {
        hair.dot6(vb, canvas, path, dot6Of(p0[0]), dot6Of(p0[1]), dot6Of(p1[0]), dot6Of(p1[1]));
    }

    fn dot6Of(v: f32) i32 {
        if (!(v == v)) return 0;
        return @intFromFloat(std.math.clamp(v * 64, -32767 * 64, 32767 * 64));
    }

    /// A line between points in 64ths (`do_anti_hairline`): along the
    /// way it mostly goes, pixel by pixel, the two pixels across it a
    /// line a pixel thick through its middle covers, its end pixels as
    /// much as it runs through them.
    fn dot6(hair: *Hair, vb: anytype, canvas: *vector.Canvas, path: *vector.Path, ax0: i32, ay0: i32, ax1: i32, ay1: i32) void {
        if (@abs(ax1 - ax0) > 511 * 64 or @abs(ay1 - ay0) > 511 * 64) {
            const hx = (ax0 >> 1) + (ax1 >> 1);
            const hy = (ay0 >> 1) + (ay1 >> 1);
            hair.dot6(vb, canvas, path, ax0, ay0, hx, hy);
            hair.dot6(vb, canvas, path, hx, hy, ax1, ay1);
            return;
        }
        const across = @abs(ax1 - ax0) > @abs(ay1 - ay0);
        // Along `u`, across `v`, from the lower `u`.
        var from_u = if (across) ax0 else ay0;
        var from_v = if (across) ay0 else ax0;
        var to_u = if (across) ax1 else ay1;
        var to_v = if (across) ay1 else ax1;
        if (from_u > to_u) {
            std.mem.swap(i32, &from_u, &to_u);
            std.mem.swap(i32, &from_v, &to_v);
        }
        if (from_u == to_u and from_v == to_v) return;
        const istart = from_u >> 6;
        const istop = (to_u + 63) >> 6;
        var fstart: i32 = from_v * 1024;
        var slope: i32 = 0;
        const straight = from_v == to_v;
        if (!straight) {
            slope = @intCast(@divTrunc(@as(i64, to_v - from_v) * 65536, to_u - from_u));
            fstart += (slope * (32 - (from_u & 63)) + 32) >> 6;
        }
        var scale_start: i32 = 64 - (from_u & 63);
        var scale_stop: i32 = to_u & 63;
        if (istop - istart == 1) {
            scale_start = to_u - from_u;
            scale_stop = 0;
        }
        fstart = hair.cap(vb, canvas, path, across, straight, istart, fstart, slope, scale_start);
        const first = istart + 1;
        const full = istop - first - @intFromBool(scale_stop > 0);
        var at = first;
        while (at < first + full) : (at += 1) {
            const f = fstart + half;
            const lower = f >> 16;
            const a = (f >> 8) & 0xFF;
            hair.pair(vb, canvas, path, across, at, lower, 255 - a, a);
            if (!straight) fstart += slope;
        }
        if (scale_stop > 0) _ = hair.cap(vb, canvas, path, across, straight, istop - 1, fstart, slope, scale_stop);
    }

    fn cap(hair: *Hair, vb: anytype, canvas: *vector.Canvas, path: *vector.Path, across: bool, straight: bool, at: i32, fv: i32, slope: i32, mod64: i32) i32 {
        const f = fv + half;
        const lower = f >> 16;
        const a = (f >> 8) & 0xFF;
        hair.pair(vb, canvas, path, across, at, lower, ((255 - a) * mod64) >> 6, (a * mod64) >> 6);
        return if (straight) fv else fv + slope;
    }

    /// The pixel before `lower` across the line and `lower` itself, at
    /// `at` along it.
    fn pair(hair: *Hair, vb: anytype, canvas: *vector.Canvas, path: *vector.Path, across: bool, at: i32, lower: i32, upper_cover: i32, lower_cover: i32) void {
        if (across) {
            hair.put(vb, canvas, path, at, lower - 1, upper_cover);
            hair.put(vb, canvas, path, at, lower, lower_cover);
        } else {
            hair.put(vb, canvas, path, lower - 1, at, upper_cover);
            hair.put(vb, canvas, path, lower, at, lower_cover);
        }
    }
};

fn circle(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, cx: f32, cy: f32, r: f32, pen: Pen) void {
    if (r <= 0) return;
    vb.ClearPath(path);
    vb.AddEllipse(path, cx, cy, r, r);
    fill(vb, canvas, path, pen);
}

/// A field drawn on a canvas whose pen (0, 0) is the page's pixel
/// (`ox`, `oy`).
pub fn drawWidget(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, w: Widget, ox: f32, oy: f32) void {
    if (w.width <= 0 or w.height <= 0) return;
    const x = w.x - ox;
    const y = w.y - oy;
    switch (w.kind) {
        .checkbox => {
            // As Chrome's `NativeThemeBase::PaintCheckbox` draws it (since
            // 1.57): the largest square in the middle, its corners 2
            // round; its ground - a disabled one's lighter layer under it
            // - a fifth of a pixel in; checked, filled
            // with the accent and ticked in `on_accent`, the tick's
            // stroke 0.16 of it wide; else its frame a line a pixel wide
            // within its edge.
            const size = @min(w.width, w.height);
            const sx = w.x + (w.width - size) / 2;
            const sy = w.y + (w.height - size) / 2;
            vb.ClearPath(path);
            if (size <= 2) {
                vb.AddRect(path, &.{ .x = sx - ox, .y = sy - oy, .width = size, .height = size }, 0, 0);
                return fill(vb, canvas, path, if (w.checked) w.accent else w.frame);
            }
            const r: f32 = 2;
            if (w.lighten >> 24 != 0) fillSkia(vb, canvas, path, sx + 0.2, sy + 0.2, size - 0.4, size - 0.4, r, w.lighten, ox, oy);
            fillSkia(vb, canvas, path, sx + 0.2, sy + 0.2, size - 0.4, size - 0.4, r, w.ground, ox, oy);
            if (!w.checked) return lineWithin(vb, canvas, path, sx, sy, size, size, r, w.frame, ox, oy);
            fillSkia(vb, canvas, path, sx, sy, size, size, r, w.accent, ox, oy);
            vb.ClearPath(path);
            vb.MoveTo(path, sx - ox + size * 0.2, sy - oy + size / 2);
            vb.LineTo(path, sx - ox + size * 0.4, sy - oy + size * 0.7);
            vb.LineTo(path, sx - ox + size * 0.8, sy - oy + size * 0.2);
            _ = vb.StrokePath(canvas, path, null, &.{ .colour = colourOf(w.on_accent) }, &.{ .width = size * 0.16 });
        },
        .radio => {
            // As Chrome's `PaintRadio` draws it (since 1.57): the largest
            // circle in the middle, its ground - a disabled one's lighter
            // layer under it - a fifth of a pixel in, a
            // line a pixel wide within its edge - the accent's where it
            // is checked, its frame's else -, and checked a dot in the
            // accent, three fifths of it across.
            const r = @min(w.width, w.height) / 2;
            const cx = x + w.width / 2;
            const cy = y + w.height / 2;
            if (r <= 1) {
                vb.ClearPath(path);
                vb.AddRect(path, &.{ .x = cx - r, .y = cy - r, .width = 2 * r, .height = 2 * r }, 0, 0);
                return fill(vb, canvas, path, if (w.checked) w.accent else w.frame);
            }
            const sx = cx + ox - r;
            const sy = cy + oy - r;
            if (w.lighten >> 24 != 0) fillSkia(vb, canvas, path, sx + 0.2, sy + 0.2, 2 * r - 0.4, 2 * r - 0.4, r, w.lighten, ox, oy);
            fillSkia(vb, canvas, path, sx + 0.2, sy + 0.2, 2 * r - 0.4, 2 * r - 0.4, r, w.ground, ox, oy);
            lineWithin(vb, canvas, path, sx, sy, 2 * r, 2 * r, r, if (w.checked) w.accent else w.frame, ox, oy);
            if (w.checked) fillSkia(vb, canvas, path, sx + 0.4 * r, sy + 0.4 * r, 1.2 * r, 1.2 * r, r, w.accent, ox, oy);
        },
        .range => {
            const at = w.value orelse 0.5;
            const down = w.column != .across;
            const long = if (down) w.height else w.width;
            const thick = if (down) w.width else w.height;
            const a0 = if (down) w.y else w.x;
            const c0 = if (down) w.x else w.y;
            const a = if (down) y else x;
            const c = if (down) x else y;
            // Its content box (`inner`), where the thumb moves.
            const in = w.inner orelse Laid{ .x = w.x, .y = w.y, .width = w.width, .height = w.height };
            const in_a = if (down) in.y else in.x;
            const in_c = if (down) in.x else in.y;
            const in_long = if (down) in.height else in.width;
            const in_thick = if (down) in.width else in.height;
            // Unstyled (since 1.35): its thumb alone, as Blink's.
            if (w.plain) {
                const thumb = @min(in_thick, 16) / 2;
                const travel = @max(0, in_long - 2 * thumb);
                const ta = (in_a - a0 + a) + thumb + travel * (if (w.rtl) 1 - at else at);
                const middle = (in_c - c0 + c) + in_thick / 2;
                return circle(vb, canvas, path, if (down) middle else ta, if (down) ta else middle, thumb, w.accent);
            }
            // As Chrome's `PaintSliderTrack` and `PaintSliderThumb` draw
            // it (since 1.57): a track 8 pixels thick across the middle
            // of its border box - down it in a column -, a pixel short of
            // each end, round at its ends, filled with `track`; the
            // accent over it from its start to 4 pixels past the thumb's
            // start - from there to its end right to left -; a line a
            // pixel wide in its frame within its edge; the thumb a circle
            // 15 pixels across in the accent, in the middle of its 16
            // pixel square, which moves along the content box (`inner`)
            // its length less 16, stops on whole pixels and sits in the
            // middle of it across.
            const thumb_side: f32 = 16;
            const track_h = @min(thick, 8);
            const travel = @max(0, in_long - thumb_side);
            const start = (in_a - a0) + @round(travel * (if (w.rtl) 1 - at else at));
            const t = laid(down, a0 + 1, c0 + (thick - track_h) / 2, @max(0, long - 2), track_h);
            fillSkia(vb, canvas, path, t.x, t.y, t.width, t.height, 40, w.track, ox, oy);
            const value = if (w.rtl) laid(down, a + start + 4, c, @max(0, long - start - 4), thick) else laid(down, a, c, @max(0, start + 4), thick);
            vb.ClearPath(path);
            vb.AddRect(path, &.{ .x = value.x, .y = value.y, .width = value.width, .height = value.height }, 0, 0);
            if (clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_NONZERO))) {
                fillSkia(vb, canvas, path, t.x, t.y, t.width, t.height, 40, w.accent, ox, oy);
                vb.PopClip(canvas);
            }
            lineWithin(vb, canvas, path, t.x, t.y, t.width, t.height, 40, w.frame, ox, oy);
            const thumb = laid(down, a0 + start + 0.5, in_c + (in_thick - thumb_side) / 2 + 0.5, thumb_side - 1, thumb_side - 1);
            fillSkia(vb, canvas, path, thumb.x, thumb.y, thumb.width, thumb.height, thumb_side / 2, w.accent, ox, oy);
        },
        .meter, .progress => {
            // A rounded track, filled as far as it goes - down it in a
            // column.
            const down = w.column != .across;
            const long = if (down) w.height else w.width;
            const thick = if (down) w.width else w.height;
            // Unstyled (since 1.35): Blink's gray bar and its green
            // value from the inline-start side, square, the whole box.
            if (w.plain) {
                vb.ClearPath(path);
                vb.AddRect(path, &.{ .x = x, .y = y, .width = w.width, .height = w.height }, 0, 0);
                fill(vb, canvas, path, 0xFF808080);
                const value = std.math.clamp(w.value orelse return, 0, 1) * long;
                if (value <= 0) return;
                const a = if (down) y else x;
                const bar = laid(down, if (w.rtl) a + long - value else a, if (down) x else y, value, thick);
                vb.ClearPath(path);
                vb.AddRect(path, &.{ .x = bar.x, .y = bar.y, .width = bar.width, .height = bar.height }, 0, 0);
                return fill(vb, canvas, path, 0xFF008000);
            }
            const r = @min(thick / 2, 5);
            vb.ClearPath(path);
            rounded(vb, path, w.x, w.y, w.width, w.height, r, ox, oy);
            fill(vb, canvas, path, w.frame);
            vb.ClearPath(path);
            rounded(vb, path, w.x + 1, w.y + 1, w.width - 2, w.height - 2, @max(0, r - 1), ox, oy);
            fill(vb, canvas, path, w.track);
            const at = w.value orelse return;
            const filled = (long - 2) * std.math.clamp(at, 0, 1);
            if (filled <= 0) return;
            vb.ClearPath(path);
            rounded(vb, path, w.x + 1, w.y + 1, w.width - 2, w.height - 2, @max(0, r - 1), ox, oy);
            if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_NONZERO))) return;
            vb.ClearPath(path);
            const a = if (down) y else x;
            const c = if (down) x else y;
            const f0 = if (w.rtl) a + long - 1 - filled else a + 1;
            const bar = laid(down, f0, c + 1, filled, thick - 2);
            vb.AddRect(path, &.{ .x = bar.x, .y = bar.y, .width = bar.width, .height = bar.height }, 0, 0);
            fill(vb, canvas, path, w.accent);
            vb.PopClip(canvas);
        },
        .colour => {
            // The swatch: the colour framed, 4 pixels in from the top and
            // the bottom, 2 from the sides, its frame a pixel wide - each
            // times the zoom, as CSS zooms Chrome's sheet's, the frame to
            // a whole pixel down, one at least (since 1.67).
            const z = zoomIn(w);
            const line = @max(@floor(z), 1);
            const sw = w.width - 4 * z;
            const sh = w.height - 8 * z;
            if (sw <= 2 * line or sh <= 2 * line) return;
            vb.ClearPath(path);
            vb.AddRect(path, &.{ .x = x + 2 * z, .y = y + 4 * z, .width = sw, .height = sh }, 0, 0);
            fill(vb, canvas, path, w.frame);
            vb.ClearPath(path);
            vb.AddRect(path, &.{ .x = x + 2 * z + line, .y = y + 4 * z + line, .width = sw - 2 * line, .height = sh - 2 * line }, 0, 0);
            fill(vb, canvas, path, w.accent);
        },
        .arrow => {
            // A select's, as Chrome's theme draws it whatever the font's
            // size (measured from 10 to 40 pixels; since 1.46): a chevron
            // 8 pixels across and 4 down, stroked 2 wide, pointing down -
            // in a column to the side its blocks go to -, its point in
            // the middle of the room at its end, about the middle of the
            // select down to a whole pixel. At a zoom past 1 (since 1.67)
            // as many times larger, to whole pixels down, still 2 wide
            // (Blink's `SetupMenuListArrow`).
            const cx = @floor(x + w.width / 2);
            const cy = @floor(y + w.height / 2);
            const long = @floor(8 * @max(zoomIn(w), 1));
            const half = @floor(long / 2) / 2;
            const side = long / 2;
            vb.ClearPath(path);
            if (w.column != .across) {
                const d: f32 = if (w.column == .leftward) -1 else 1;
                vb.MoveTo(path, cx - d * half, cy - side);
                vb.LineTo(path, cx + d * half, cy);
                vb.LineTo(path, cx - d * half, cy + side);
            } else {
                vb.MoveTo(path, cx - side, cy - half);
                vb.LineTo(path, cx, cy + half);
                vb.LineTo(path, cx + side, cy - half);
            }
            _ = vb.StrokePath(canvas, path, null, &.{ .colour = colourOf(w.accent) }, &.{ .width = 2, .join = vector.JOIN_MITER, .cap = vector.CAP_BUTT });
        },
        .disclosure => {
            // A summary's marker (`disclosure-open`, `-closed`): a
            // triangle pointing down, or to the end.
            // Down a column (since 1.32): closed pointing down it - up
            // it read up -, open to the side its blocks go to.
            const Points = enum { down, up, left, right };
            const points: Points = if (w.column != .across)
                (if (w.checked) (if (w.column == .leftward) .left else .right) else if (w.rtl) .up else .down)
            else if (w.checked) .down else if (w.rtl) .left else .right;
            // Blink's corners (`GetCanonicalDisclosurePath`, since
            // html.library 1.71).
            const pts: [3][2]f32 = switch (points) {
                .down => .{ .{ 0, 0.07 }, .{ 0.5, 0.93 }, .{ 1, 0.07 } },
                .up => .{ .{ 0, 0.93 }, .{ 0.5, 0.07 }, .{ 1, 0.93 } },
                .left => .{ .{ 1, 0 }, .{ 0.14, 0.5 }, .{ 1, 1 } },
                .right => .{ .{ 0, 0 }, .{ 0.86, 0.5 }, .{ 0, 1 } },
            };
            vb.ClearPath(path);
            vb.MoveTo(path, x + pts[0][0] * w.width, y + pts[0][1] * w.height);
            vb.LineTo(path, x + pts[1][0] * w.width, y + pts[1][1] * w.height);
            vb.LineTo(path, x + pts[2][0] * w.width, y + pts[2][1] * w.height);
            vb.ClosePath(path);
            fill(vb, canvas, path, w.accent);
        },
    }
}

// --- rounded boxes ----------------------------------------------------------------------

/// How far along a quarter of a circle a cubic's control points are.
const kappa: f32 = 0.5522847498;

/// `r` added to `path`, moved by `-ox`, `-oy`: round where it has
/// radii, clockwise.
pub fn addRound(vb: anytype, path: *vector.Path, r: Round, ox: f32, oy: f32) void {
    const x0 = r.x - ox;
    const y0 = r.y - oy;
    const x1 = x0 + r.width;
    const y1 = y0 + r.height;
    if (r.width <= 0 or r.height <= 0) return;
    if (r.isSquare()) {
        vb.AddRect(path, &.{ .x = x0, .y = y0, .width = r.width, .height = r.height }, 0, 0);
        return;
    }
    if (r.isShaped()) return addContour(vb, path, r, ox, oy);
    // Radii that add up to more than a side - a box inside borders -
    // made smaller, as Blink's `AdjustRadii` and Skia's rounded
    // rectangles fit them (since 1.73).
    const c = r.fitted().radii;
    vb.MoveTo(path, x0 + c[0][0], y0);
    vb.LineTo(path, x1 - c[1][0], y0);
    // A corner with a radius of nothing either way is square (since
    // 1.55: not cut across from where the other radius ends).
    if (c[1][0] > 0 and c[1][1] > 0) vb.CubicTo(path, x1 - c[1][0] * (1 - kappa), y0, x1, y0 + c[1][1] * (1 - kappa), x1, y0 + c[1][1]) else vb.LineTo(path, x1, y0);
    vb.LineTo(path, x1, y1 - c[2][1]);
    if (c[2][0] > 0 and c[2][1] > 0) vb.CubicTo(path, x1, y1 - c[2][1] * (1 - kappa), x1 - c[2][0] * (1 - kappa), y1, x1 - c[2][0], y1) else vb.LineTo(path, x1, y1);
    vb.LineTo(path, x0 + c[3][0], y1);
    if (c[3][0] > 0 and c[3][1] > 0) vb.CubicTo(path, x0 + c[3][0] * (1 - kappa), y1, x0, y1 - c[3][1] * (1 - kappa), x0, y1 - c[3][1]) else vb.LineTo(path, x0, y1);
    vb.LineTo(path, x0, y0 + c[0][1]);
    if (c[0][0] > 0 and c[0][1] > 0) vb.CubicTo(path, x0, y0 + c[0][1] * (1 - kappa), x0 + c[0][0] * (1 - kappa), y0, x0 + c[0][0], y0) else vb.LineTo(path, x0, y0);
    vb.ClosePath(path);
}

/// A point of a corner's contour (`addContour`).
const P = [2]f32;

fn plus(a: P, b: P) P {
    return .{ a[0] + b[0], a[1] + b[1] };
}

fn times(a: P, k: f32) P {
    return .{ a[0] * k, a[1] * k };
}

fn minus(a: P, b: P) P {
    return .{ a[0] - b[0], a[1] - b[1] };
}

fn normalized(a: P) P {
    const n = @sqrt(a[0] * a[0] + a[1] * a[1]);
    return if (n > 0) times(a, 1 / n) else a;
}

fn dotOf(a: P, b: P) f32 {
    return a[0] * b[0] + a[1] * b[1];
}

fn crossOf(a: P, b: P) f32 {
    return a[0] * b[1] - a[1] * b[0];
}

/// Where the lines through `a0`, `a1` and through `b0`, `b1` meet; null
/// where they run alike.
fn meetLines(a0: P, a1: P, b0: P, b1: P) ?P {
    const da = minus(a1, a0);
    const db = minus(b1, b0);
    const d = crossOf(da, db);
    if (@abs(d) < 1e-6) return null;
    return plus(a0, times(da, crossOf(minus(b0, a0), db) / d));
}

/// Where the segment `a0`-`a1` meets the line through `b0`, `b1`, or the
/// segment `b0`-`b1` the line through `a0`, `a1`; null where neither.
fn meetSegment(a0: P, a1: P, b0: P, b1: P) ?P {
    const da = minus(a1, a0);
    const db = minus(b1, b0);
    const d = crossOf(da, db);
    if (@abs(d) < 1e-6) return null;
    const off = minus(b0, a0);
    const sa = crossOf(off, db) / d;
    if (sa >= 0 and sa <= 1) return plus(a0, times(da, sa));
    const sb = crossOf(off, da) / d;
    if (sb >= 0 and sb <= 1) return plus(b0, times(db, sb));
    return null;
}

/// A border radius moved out by `outset` (in where less than 0), as Blink
/// moves one for an outline or a shadow's spread (`coverage`, CSS
/// Backgrounds 3 §7.1.1 as Chrome 159 has it).
fn outsetRadius(coverage: f32, radius: f32, outset: f32) f32 {
    if (radius > outset or coverage > 1) return radius + outset;
    const ratio = radius / outset;
    const k = 1 - ratio;
    return radius + outset * (1 - k * k * k * (1 - coverage * coverage * coverage));
}

/// How much a box's corners' radii are all made smaller where a corner
/// shaped by `corner-shape` reaches into the one opposite it, as Chrome
/// 159 does (Blink's `RadiiConstraintFactorForOppositeCorners`, applied
/// after CSS Backgrounds 3's §5.5 fit): the box `width` by `height`, its
/// radii `radii` fitted already, each corner's `superellipse()`
/// parameter in `params` (`css.Edges.corner_shape`'s order). 1 where all
/// its corners are convex, or where the hulls of opposite corners - top
/// left and bottom right, bottom left and top right - do not overlap;
/// else the largest scale, found as Blink finds it, at which both hulls
/// scaled about their box corners only touch. A shape's box
/// (`shape.zig`) and a painted box take it alike.
pub fn oppositeCornersFactor(width: f32, height: f32, radii: Corners, params: [4]f32) f32 {
    // Convex where every corner with a size has a parameter of 0 or more.
    var convex = true;
    for (radii, params) |r, s| {
        if (r[0] != 0 and r[1] != 0 and s < 0) convex = false;
    }
    if (convex) return 1;
    var k: [4]f32 = undefined;
    for (&k, radii, params) |*c, r, s| {
        // Blink's `EffectiveCurvature`: a corner without a size is round.
        c.* = if (r[0] == 0 or r[1] == 0) 2 else std.math.pow(f32, 2, std.math.clamp(s, -16, 16));
    }
    const w = width;
    const h = height;
    // Each corner as Blink's `ContouredRect::Corner`: where its curve
    // leaves the edge before it, the box's corner, where it meets the
    // edge after, and the corner of its radii's box inside.
    const tl = HullCorner{ .start = .{ 0, radii[0][1] }, .outer = .{ 0, 0 }, .end = .{ radii[0][0], 0 }, .center = .{ radii[0][0], radii[0][1] }, .k = k[0] };
    const tr = HullCorner{ .start = .{ w - radii[1][0], 0 }, .outer = .{ w, 0 }, .end = .{ w, radii[1][1] }, .center = .{ w - radii[1][0], radii[1][1] }, .k = k[1] };
    const br = HullCorner{ .start = .{ w, h - radii[2][1] }, .outer = .{ w, h }, .end = .{ w - radii[2][0], h }, .center = .{ w - radii[2][0], h - radii[2][1] }, .k = k[2] };
    const bl = HullCorner{ .start = .{ radii[3][0], h }, .outer = .{ 0, h }, .end = .{ 0, h - radii[3][1] }, .center = .{ radii[3][0], h - radii[3][1] }, .k = k[3] };
    return @min(1, @min(hullFactor(tl, br), hullFactor(bl, tr)));
}

const HullCorner = struct { start: P, outer: P, end: P, center: P, k: f32 };

/// Blink's factor for two opposite corners (`oppositeCornersFactor`).
fn hullFactor(a: HullCorner, b: HullCorner) f32 {
    // Their boxes (`Corner::BoundingBox`) first: apart, or one empty.
    const ba = [4]f32{ @min(a.start[0], a.end[0]), @min(a.start[1], a.end[1]), @max(a.start[0], a.end[0]), @max(a.start[1], a.end[1]) };
    const bb = [4]f32{ @min(b.start[0], b.end[0]), @min(b.start[1], b.end[1]), @max(b.start[0], b.end[0]), @max(b.start[1], b.end[1]) };
    if (ba[2] == ba[0] or ba[3] == ba[1] or bb[2] == bb[0] or bb[3] == bb[1]) return 1;
    if (!(bb[0] < ba[2] and bb[2] > ba[0] and bb[1] < ba[3] and bb[3] > ba[1])) return 1;
    const ha = hullQuad(a);
    const hb = hullQuad(b);
    if (!quadsMeet(ha, hb)) return 1;
    // Floating point noise where they should only touch.
    const near: f32 = 1 - 5 * std.math.floatEps(f32);
    if (!quadsMeet(scaledQuad(ha, a.outer, near), scaledQuad(hb, b.outer, near))) return 1;
    // `SolveOptimalHullScale`: halved until within 0.05 (Chrome 159's;
    // later Blink halves on to 1e-5), the lower end taken.
    var lo: f32 = 0;
    var hi: f32 = 1;
    while (hi - lo > 0.05) {
        const mid = (lo + hi) / 2;
        if (quadsMeet(scaledQuad(ha, a.outer, mid), scaledQuad(hb, b.outer, mid))) hi = mid else lo = mid;
    }
    return lo;
}

/// Chrome 159's `ComputeHullQuad`: a corner's curve held between its
/// ends and the line through its middle (`Corner::HalfCorner`) square to
/// the way there from the box's corner, where that meets the lines from
/// its ends to its inner corner.
fn hullQuad(c: HullCorner) [4]P {
    const t: f32 = @floatCast(std.math.pow(f64, 0.5, 1 / @as(f64, std.math.clamp(c.k, 0.001, 1000))));
    const half = plus(c.center, plus(times(minus(c.outer, c.start), t), times(minus(c.start, c.center), t)));
    // `LineF(outer, half).Normal()`.
    const along = plus(half, .{ c.outer[1] - half[1], half[0] - c.outer[0] });
    return .{ c.start, lineCross(half, along, c.start, c.center) orelse c.center, lineCross(half, along, c.end, c.center) orelse c.center, c.end };
}

/// `gfx::LineF::IntersectionWith`: where the lines through `a0`, `a1`
/// and `b0`, `b1` meet; null only where they run exactly alike.
fn lineCross(a0: P, a1: P, b0: P, b1: P) ?P {
    const da = minus(a1, a0);
    const db = minus(b1, b0);
    const d: f32 = @floatCast(crossWide(da, db));
    if (d == 0) return null;
    const t: f32 = @as(f32, @floatCast(crossWide(minus(b0, a0), db))) / d;
    return plus(a0, times(da, t));
}

/// gfx's `CrossProduct`, in double.
fn crossWide(a: P, b: P) f64 {
    return @as(f64, a[0]) * b[1] - @as(f64, a[1]) * b[0];
}

/// `ScaleQuadFromOrigin`: `q` scaled by `s` about `o`, in double as
/// Blink's `AffineTransform` maps it.
fn scaledQuad(q: [4]P, o: P, s: f32) [4]P {
    var out: [4]P = undefined;
    for (&out, q) |*r, p| {
        r.* = .{ @floatCast(@as(f64, o[0]) + (@as(f64, p[0]) - o[0]) * s), @floatCast(@as(f64, o[1]) + (@as(f64, p[1]) - o[1]) * s) };
    }
    return out;
}

/// `gfx::QuadF::IntersectsQuad`, of two convex quads: neither lies wholly
/// outside one of the other's edges.
fn quadsMeet(a: [4]P, b: [4]P) bool {
    return !outsideAnEdge(a, b) and !outsideAnEdge(b, a);
}

/// `QuadF::FullyOutsideOneEdge`: `q` wholly on the outer side of an edge
/// of `self` - or touching it -, its edges taken clockwise.
fn outsideAnEdge(self: [4]P, q: [4]P) bool {
    const p24: f64 = self[1][1] - self[3][1];
    const p31: f64 = self[2][1] - self[0][1];
    const ccw = @as(f64, self[0][0]) * p24 + @as(f64, self[1][0]) * p31 < @as(f64, self[2][0]) * p24 + @as(f64, self[3][0]) * p31;
    const edges: [4]P = if (ccw)
        .{ minus(self[3], self[0]), minus(self[0], self[1]), minus(self[1], self[2]), minus(self[2], self[3]) }
    else
        .{ minus(self[1], self[0]), minus(self[2], self[1]), minus(self[3], self[2]), minus(self[0], self[3]) };
    for (self, edges) |base, v| {
        var left = true;
        for (q) |p| {
            if (crossWide(v, minus(p, base)) >= 0) {
                left = false;
                break;
            }
        }
        if (left) return true;
    }
    return false;
}

/// The points of a corner's contour - from where it leaves the edge before
/// it to where it meets the one after -, as Chrome 159 draws a corner of a
/// `corner-shape` (Blink's `ContouredRect`, web-platform-tests'
/// render-corner-shape.js): its border box's corner `outer` moved in by
/// the insets, its radii `start_radius` along `v2` and `end_radius` along
/// `v3`, its superellipse parameter `k`. Null for a square corner.
fn cornerContour(start_radius: f32, end_radius: f32, start_inset: f32, end_inset: f32, target: P, v3: P, v2: P, k: f32, out: *[62]P) ?[]P {
    if (start_radius <= 0 or end_radius <= 0 or (std.math.isInf(k) and k > 0)) return null;
    const original = plus(target, plus(times(v3, -end_inset), times(v2, -start_inset)));
    const original_start = plus(original, times(v3, end_radius));
    const original_end = plus(original, times(v2, start_radius));
    // Where half of a unit superellipse is, across, and its control point.
    const half = blk: {
        if (std.math.isInf(k)) break :blk @as(f32, if (k > 0) 1 else 0);
        const n = std.math.pow(f32, 2, @abs(k));
        const convex = std.math.pow(f32, 0.5, 1 / n);
        break :blk if (k < 0) 1 - convex else convex;
    };
    const sqrt2: f32 = std.math.sqrt2;
    const control = std.math.clamp(half / (sqrt2 - 1) - 1 / sqrt2, 0, 1);
    const inset_diff = std.math.clamp(end_inset - start_inset, -start_radius, end_radius);
    if (k <= 0 and (inset_diff == -start_radius or inset_diff == end_radius)) return null;
    var start_control = control;
    var end_control = control;
    if (inset_diff != 0) {
        const delta = @sqrt(@max(0, start_radius * start_radius + end_radius * end_radius - inset_diff * inset_diff));
        const nx = end_radius * inset_diff + start_radius * delta;
        const ny = -start_radius * inset_diff + end_radius * delta;
        const bevel = start_radius * ny / (start_radius * ny + end_radius * nx);
        start_control = if (k < 0) bevel * (2 * control) else 1 - (1 - bevel) * (2 * (1 - control));
        end_control = 2 * control - start_control;
    }
    const us = normalized(.{ (1 - start_control) * start_radius, start_control * end_radius });
    const ue = normalized(.{ end_control * start_radius, (1 - end_control) * end_radius });
    const start_normal = plus(times(v3, us[0]), times(v2, us[1]));
    const end_normal = plus(times(v3, ue[0]), times(v2, ue[1]));
    var adj_start = plus(original_start, times(start_normal, start_inset));
    var adj_end = plus(original_end, times(end_normal, end_inset));
    const start_tangent = P{ start_normal[1], -start_normal[0] };
    const end_tangent = P{ -end_normal[1], end_normal[0] };
    var miter_start = adj_start;
    var miter_end = adj_end;
    if (start_inset < 0) {
        miter_start = meetLines(adj_start, plus(adj_start, start_tangent), plus(target, v3), target) orelse adj_start;
        if (k >= 0) adj_start = miter_start;
    }
    if (end_inset < 0) {
        miter_end = meetLines(adj_end, plus(adj_end, end_tangent), plus(target, v2), target) orelse adj_end;
        if (k >= 0) adj_end = miter_end;
    }
    const height = dotOf(minus(adj_end, adj_start), v2);
    const adj_outer = plus(adj_end, times(v2, -height));
    const adj_centre = plus(adj_start, times(v2, height));
    var n: usize = 0;
    out[n] = miter_start;
    n += 1;
    const crossing: ?P = if (k < 0 and start_inset < 0 and end_inset < 0 and (-end_inset >= start_radius or -start_inset >= end_radius))
        meetSegment(miter_start, adj_start, miter_end, adj_end)
    else
        null;
    if (crossing) |q| {
        out[n] = q;
        n += 1;
    } else if (std.math.isInf(k)) {
        out[n] = adj_centre;
        n += 1;
    } else {
        // The curve: a superellipse about its centre (convex) or its
        // outer corner (concave from -1 down); between -1 and 0, a
        // concave quarter of an ellipse about where the tangents at its
        // ends meet.
        const mid = k > -1 and k < 0;
        const e: f32 = if (mid) 2 else std.math.pow(f32, 2, @abs(k));
        const centre = if (mid)
            meetLines(adj_start, plus(adj_start, start_tangent), adj_end, plus(adj_end, end_tangent)) orelse adj_start
        else if (k < 0) adj_outer else adj_centre;
        // Points spread along both axes: where the curve's x, and where
        // its y, go through evenly spaced steps (x^e + y^e = 1; worked
        // out in f64, so that a large `e` is square).
        const reach = @max(@abs(adj_end[0] - adj_start[0]), @abs(adj_end[1] - adj_start[1]));
        const steps: usize = @intFromFloat(std.math.clamp(@ceil(reach), 4, 26));
        var pts: [55]P = undefined;
        var count: usize = 0;
        const ee: f64 = e;
        for (0..steps + 1) |i| {
            const f: f64 = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(steps));
            const other: f32 = @floatCast(std.math.pow(f64, @max(0, 1 - std.math.pow(f64, f, ee)), 1 / ee));
            pts[count] = .{ @floatCast(f), other };
            pts[count + 1] = .{ other, @floatCast(f) };
            count += 2;
        }
        // And its middle, where a large `e` has its corner.
        const middle: f32 = @floatCast(std.math.pow(f64, 0.5, 1 / ee));
        pts[count] = .{ middle, middle };
        count += 1;
        // By insertion: a block sort's cache would take 4 KB of stack.
        std.sort.insertion(P, pts[0..count], {}, struct {
            fn less(_: void, a: P, b: P) bool {
                return a[0] < b[0] or (a[0] == b[0] and a[1] > b[1]);
            }
        }.less);
        var last = P{ -1, -1 };
        for (pts[0..count]) |q| {
            if (@abs(q[0] - last[0]) < 1e-5 and @abs(q[1] - last[1]) < 1e-5) continue;
            last = q;
            // Between -1 and 0 the ellipse is the other way round.
            const x = if (mid) 1 - q[1] else q[0];
            const y = if (mid) 1 - q[0] else q[1];
            if (n + 1 >= out.len) break;
            out[n] = plus(centre, plus(times(minus(adj_end, centre), x), times(minus(adj_start, centre), y)));
            n += 1;
        }
    }
    out[n] = miter_end;
    n += 1;
    return out[0..n];
}

/// A box with a corner not round (`Round.isShaped`) added to `path`,
/// clockwise: its edges `inset` in from its border box, each corner's
/// contour as Chrome 159 works it out (`cornerContour`) - its radii moved
/// with an inset less than 0 as an outline's or a shadow's are -, what
/// reaches out of its edges cut off at them.
fn addContour(vb: anytype, path: *vector.Path, r: Round, ox: f32, oy: f32) void {
    var buffer: [62]P = undefined;
    var first = true;
    for (0..4) |i| {
        for (cornerPoints(r, i, &buffer)) |q| {
            if (first) vb.MoveTo(path, q[0] - ox, q[1] - oy) else vb.LineTo(path, q[0] - ox, q[1] - oy);
            first = false;
        }
    }
    vb.ClosePath(path);
}

/// Corner `i` of a shaped box (`addContour`) - top right, bottom right,
/// bottom left, top left, as render-corner-shape.js walks them -: its
/// contour's points, held to the box; the corner alone where it has
/// none.
fn cornerPoints(r: Round, i: usize, buffer: *[62]P) []const P {
    const ins = r.inset;
    const bw = r.width + ins[1] + ins[3];
    const bh = r.height + ins[0] + ins[2];
    const x0 = r.x;
    const y0 = r.y;
    const x1 = r.x + r.width;
    const y1 = r.y + r.height;
    const c = r.radii;
    // Each corner's insets as its radii move, across then down: by its
    // coverage of the border box.
    const sides = [4][2]usize{ .{ 3, 0 }, .{ 1, 0 }, .{ 1, 2 }, .{ 3, 2 } };
    var adj: [4][2]f32 = undefined;
    for (&adj, c, sides) |*a, rad, sd| {
        const cov = 2 * @min(if (bw > 0) rad[0] / bw else 0, if (bh > 0) rad[1] / bh else 0);
        a.* = .{ rad[0] - outsetRadius(cov, rad[0], -ins[sd[0]]), rad[1] - outsetRadius(cov, rad[1], -ins[sd[1]]) };
    }
    // Each its start radius, end radius, start and end insets, corner,
    // and two directions.
    const corners = [4]struct { sr: f32, er: f32, si: f32, ei: f32, at: P, v3: P, v2: P, k: f32 }{
        .{ .sr = c[1][1], .er = c[1][0], .si = adj[1][1], .ei = adj[1][0], .at = .{ x1, y0 }, .v3 = .{ -1, 0 }, .v2 = .{ 0, 1 }, .k = r.shape[1] },
        .{ .sr = c[2][0], .er = c[2][1], .si = adj[2][0], .ei = adj[2][1], .at = .{ x1, y1 }, .v3 = .{ 0, -1 }, .v2 = .{ -1, 0 }, .k = r.shape[2] },
        .{ .sr = c[3][1], .er = c[3][0], .si = adj[3][1], .ei = adj[3][0], .at = .{ x0, y1 }, .v3 = .{ 1, 0 }, .v2 = .{ 0, -1 }, .k = r.shape[3] },
        .{ .sr = c[0][0], .er = c[0][1], .si = adj[0][0], .ei = adj[0][1], .at = .{ x0, y0 }, .v3 = .{ 0, 1 }, .v2 = .{ 1, 0 }, .k = r.shape[0] },
    };
    const k = corners[i];
    const pts = cornerContour(k.sr, k.er, k.si, k.ei, k.at, k.v3, k.v2, k.k, buffer) orelse {
        buffer[0] = k.at;
        return buffer[0..1];
    };
    for (pts) |*q| q.* = .{ std.math.clamp(q[0], x0, x1), std.math.clamp(q[1], y0, y1) };
    return pts;
}

/// A shaped box's outline (`addContour`) as points into `out`, from the
/// top left corner's end on, clockwise - where `offset-path` starts on
/// a box -: how many there are.
pub fn contourPoints(r: Round, out: [][2]f32) usize {
    var buffer: [62]P = undefined;
    var n: usize = 0;
    const last = cornerPoints(r, 3, &buffer);
    if (out.len == 0) return 0;
    out[0] = last[last.len - 1];
    n = 1;
    for (0..4) |i| {
        for (cornerPoints(r, i, &buffer)) |q| {
            if (n == out.len) return n;
            out[n] = q;
            n += 1;
        }
    }
    return n;
}

/// The corner of the box a shaped box's corner `i` (`cornerPoints`) is
/// at.
fn cornerAt(r: Round, i: usize) P {
    return switch (i) {
        0 => .{ r.x + r.width, r.y },
        1 => .{ r.x + r.width, r.y + r.height },
        2 => .{ r.x, r.y + r.height },
        else => .{ r.x, r.y },
    };
}

/// Whether two corners of a shaped box reach into each other - an
/// outline inset past its radii -, so that no one contour draws it: the
/// boxes round what each cuts off overlap.
fn cornersMeet(r: Round) bool {
    if (!r.isShaped()) return false;
    var boxes: [4][4]f32 = undefined;
    var buffer: [62]P = undefined;
    for (&boxes, 0..) |*b, i| {
        const at = cornerAt(r, i);
        b.* = .{ at[0], at[1], at[0], at[1] };
        for (cornerPoints(r, i, &buffer)) |q| b.* = .{ @min(b[0], q[0]), @min(b[1], q[1]), @max(b[2], q[0]), @max(b[3], q[1]) };
    }
    const slack = 0.01;
    for (0..4) |i| {
        for (i + 1..4) |j| {
            const a = boxes[i];
            const b = boxes[j];
            if (@min(a[2], b[2]) - @max(a[0], b[0]) > slack and @min(a[3], b[3]) - @max(a[1], b[1]) > slack) return true;
        }
    }
    return false;
}

/// What shaped corner `i` cuts off its box (`cornerPoints`) added to
/// `path`, the way round `positive` says (its area's sign).
fn addCornerCut(vb: anytype, path: *vector.Path, r: Round, i: usize, positive: bool, ox: f32, oy: f32) void {
    var buffer: [63]P = undefined;
    const pts = cornerPoints(r, i, buffer[0..62]);
    if (pts.len < 2) return;
    buffer[pts.len] = cornerAt(r, i);
    const ring = buffer[0 .. pts.len + 1];
    var area: f32 = 0;
    for (ring, 0..) |q, n| {
        const next = ring[(n + 1) % ring.len];
        area += q[0] * next[1] - next[0] * q[1];
    }
    const forwards = (area > 0) == positive;
    for (0..ring.len) |n| {
        const q = if (forwards) ring[n] else ring[ring.len - 1 - n];
        if (n == 0) vb.MoveTo(path, q[0] - ox, q[1] - oy) else vb.LineTo(path, q[0] - ox, q[1] - oy);
    }
    vb.ClosePath(path);
}

/// A rectangle added to `path` the way round `positive` says.
fn addSpan(vb: anytype, path: *vector.Path, b: [4]f32, positive: bool, ox: f32, oy: f32) void {
    // (x0, y0), (x1, y0), (x1, y1): a positive area, y going down.
    const xs = if (positive) [4]f32{ b[0], b[2], b[2], b[0] } else [4]f32{ b[0], b[0], b[2], b[2] };
    const ys = if (positive) [4]f32{ b[1], b[1], b[3], b[3] } else [4]f32{ b[1], b[3], b[3], b[1] };
    vb.MoveTo(path, xs[0] - ox, ys[0] - oy);
    for (1..4) |n| vb.LineTo(path, xs[n] - ox, ys[n] - oy);
    vb.ClosePath(path);
}

/// A one-colour fill of shaped boxes whose corners meet (`cornersMeet`),
/// as render-corner-shape.js clips them: the outer box less what each
/// corner cuts off, a clip each; then, within it, what is outside the
/// inner one - outside its box, or cut off by a corner -, one fill.
fn drawMet(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, f: RoundFill, paint: *const vector.Paint, ox: f32, oy: f32) void {
    const o = f.outer;
    var pushed: usize = 0;
    defer for (0..pushed) |_| vb.PopClip(canvas);
    const ob = [4]f32{ o.x, o.y, o.x + o.width, o.y + o.height };
    if (o.isShaped()) {
        for (0..4) |i| {
            vb.ClearPath(path);
            addSpan(vb, path, ob, true, ox, oy);
            addCornerCut(vb, path, o, i, true, ox, oy);
            if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_EVENODD))) return;
            pushed += 1;
        }
    } else {
        vb.ClearPath(path);
        addRound(vb, path, o, ox, oy);
        if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_NONZERO))) return;
        pushed += 1;
    }
    vb.ClearPath(path);
    // A pixel past the outer box all round, which the clip cuts back.
    const around = [4]f32{ ob[0] - 1, ob[1] - 1, ob[2] + 1, ob[3] + 1 };
    addSpan(vb, path, around, true, ox, oy);
    if (f.inner) |in| {
        if (in.isShaped()) {
            addSpan(vb, path, .{ in.x, in.y, in.x + in.width, in.y + in.height }, false, ox, oy);
            for (0..4) |i| addCornerCut(vb, path, in, i, true, ox, oy);
            _ = vb.FillPath(canvas, path, null, paint, vector.RULE_NONZERO);
            return;
        }
        addRound(vb, path, in, ox, oy);
        _ = vb.FillPath(canvas, path, null, paint, vector.RULE_EVENODD);
        return;
    }
    _ = vb.FillPath(canvas, path, null, paint, vector.RULE_NONZERO);
}

/// A rounded fill drawn on a canvas whose pen (0, 0) is the page's
/// pixel (`ox`, `oy`): a border's sides each within the four corners'
/// diagonals it lies between - or, a box's border or outline
/// (`RoundFill.border`), as Blink draws one (`drawBorder`).
pub fn drawRound(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, f: RoundFill, ox: f32, oy: f32) void {
    const ring = f.inner != null;
    const same = for (f.colours[1..]) |c| {
        if (c != f.colours[0]) break false;
    } else true;
    const solid = for (f.strokes) |k| {
        if (k != .solid) break false;
    } else true;
    if (!ring or (same and solid)) {
        if (cornersMeet(f.outer) or (f.inner != null and cornersMeet(f.inner.?))) return drawMet(vb, canvas, path, f, &.{ .colour = colourOf(f.colours[0]) }, ox, oy);
        vb.ClearPath(path);
        addRound(vb, path, f.outer, ox, oy);
        if (f.inner) |in| addRound(vb, path, in, ox, oy);
        _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(f.colours[0]) }, vector.RULE_EVENODD);
        return;
    }
    if (f.border and (!dashesAlone(f) or (f.outer.isSquare() and f.inner.?.isSquare()))) return drawBorder(vb, canvas, path, f, ox, oy);
    const parts = partsOf(f.outer, f.inner.?);
    for (0..4) |side| {
        if (f.colours[side] >> 24 == 0) continue;
        drawPart(vb, canvas, path, f, parts, side, f.colours[side], ox, oy);
    }
}

/// Every side of `f` that shows is dashed or dotted: drawn as such
/// borders were before Blink's painter (`drawPart`).
fn dashesAlone(f: RoundFill) bool {
    for (f.strokes, f.colours) |k, c| {
        if (c >> 24 != 0 and k != .dashed and k != .dotted) return false;
    }
    return true;
}

/// Where each corner's two sides part, of a border between `o` and
/// `in`: on the line from its outer corner through its inner one,
/// carried on inwards to the edge of the corner's curve - a radius
/// larger than the borders bends the border in past the inner corner.
fn partsOf(o: Round, in: Round) [4][2]f32 {
    const outer_pts = cornersOf(o);
    const inner_pts = cornersOf(in);
    var parts: [4][2]f32 = undefined;
    for (&parts, 0..) |*q, c| {
        const d = [2]f32{ inner_pts[c][0] - outer_pts[c][0], inner_pts[c][1] - outer_pts[c][1] };
        const reach = [2]f32{ @max(o.radii[c][0], @abs(d[0])), @max(o.radii[c][1], @abs(d[1])) };
        var t: f32 = 1;
        if (d[0] != 0 and d[1] != 0) t = @max(1, @min(reach[0] / @abs(d[0]), reach[1] / @abs(d[1])));
        q.* = .{ outer_pts[c][0] + d[0] * t, outer_pts[c][1] + d[1] * t };
    }
    return parts;
}

/// A box's corners: top left, top right, bottom right, bottom left.
fn cornersOf(r: Round) [4][2]f32 {
    return .{ .{ r.x, r.y }, .{ r.x + r.width, r.y }, .{ r.x + r.width, r.y + r.height }, .{ r.x, r.y + r.height } };
}

/// Side `side` of the border `f` in `pen`, within the diagonals of its
/// corners (`partsOf`): whole, or in its dashes or dots.
fn drawPart(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, f: RoundFill, parts: [4][2]f32, side: usize, pen_value: Pen, ox: f32, oy: f32) void {
    const o = f.outer;
    const in = f.inner.?;
    const outer_pts = cornersOf(o);
    const inner_pts = cornersOf(in);
    const a = side;
    const b = (side + 1) % 4;
    // The diagonals carried on outwards, so a round corner's curve
    // is all inside the part.
    const ca = extend(inner_pts[a], outer_pts[a]);
    const cb = extend(inner_pts[b], outer_pts[b]);
    vb.ClearPath(path);
    vb.MoveTo(path, parts[a][0] - ox, parts[a][1] - oy);
    vb.LineTo(path, ca[0] - ox, ca[1] - oy);
    vb.LineTo(path, cb[0] - ox, cb[1] - oy);
    vb.LineTo(path, parts[b][0] - ox, parts[b][1] - oy);
    vb.ClosePath(path);
    if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_NONZERO))) return;
    defer vb.PopClip(canvas);
    sideStrokes(vb, canvas, path, f, side, pen_value, ox, oy);
}

/// Side `side` of the border `f` in `pen_value` within the clip that cuts
/// it to its part: whole, or in its dashes or dots; the ring filled.
fn sideStrokes(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, f: RoundFill, side: usize, pen_value: Pen, ox: f32, oy: f32) void {
    const o = f.outer;
    const in = f.inner.?;
    const pen = colourOf(pen_value);
    var gaps = false;
    defer if (gaps) vb.PopClip(canvas);
    const k = f.strokes[side];
    if ((k == .dashed or k == .dotted) and !o.isSquare() and contourStrokes(vb, canvas, path, f, side, pen, ox, oy)) return;
    switch (k) {
        .solid, .double, .groove, .ridge, .inset, .outset => {},
        // Less the gaps between its dashes: what is on the corners
        // is left whole.
        .dashed => {
            vb.ClearPath(path);
            const reach = alongReach(o, in);
            vb.AddRect(path, &.{ .x = o.x - reach - ox, .y = o.y - reach - oy, .width = o.width + 2 * reach, .height = o.height + 2 * reach }, 0, 0);
            const along = Along.of(o, in, side);
            const ends = along.ends(.dashed, side);
            const p = pattern(.dashed, ends[1] - ends[0], along.width);
            for (0..p.count) |i| {
                const at = ends[0] + @as(f32, @floatFromInt(i)) * p.step;
                along.addSpan(vb, path, at + p.dash / 2, at + p.step - p.dash / 2, reach, ox, oy);
            }
            if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_EVENODD))) return;
            gaps = true;
        },
        // Its dots alone.
        .dotted => {
            vb.ClearPath(path);
            const along = Along.of(o, in, side);
            const ends = along.ends(.dotted, side);
            const p = pattern(.dotted, ends[1] - ends[0], along.width);
            for (0..p.count + 1) |i| {
                const c = along.at(ends[0] + @as(f32, @floatFromInt(i)) * p.step);
                addDot(vb, path, c.point[0], c.point[1], along.width, ox, oy);
            }
            _ = vb.FillPath(canvas, path, null, &.{ .colour = pen }, vector.RULE_NONZERO);
            return;
        },
    }
    vb.ClearPath(path);
    addRound(vb, path, o, ox, oy);
    addRound(vb, path, in, ox, oy);
    _ = vb.FillPath(canvas, path, null, &.{ .colour = pen }, vector.RULE_EVENODD);
}

/// Side `side` of the rounded border `f` dashed or dotted as Chrome 159
/// draws it (Blink's `DrawCurvedDashedDottedBoxSide`, since 1.73): the
/// line half way through the border all round - its corners' curves, or
/// the contours `corner-shape` gives them - stroked from where its top
/// side starts after the top left corner, clockwise, its dashes or dots
/// spread evenly over its whole length as over a closed path
/// (`closedDashes`), with the side's own width; a dash as wide as 2.2
/// times the widest of the side and the two beside it, cut to the ring;
/// a round dot as wide as the side. Within the clip that cuts it to its
/// part. False, nothing drawn, where the line has no length.
fn contourStrokes(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, f: RoundFill, side: usize, pen: vector.Colour, ox: f32, oy: f32) bool {
    const o = f.outer;
    const in = f.inner.?;
    // The borders' widths, top, right, bottom, left.
    const widths = [4]f32{ in.y - o.y, (o.x + o.width) - (in.x + in.width), (o.y + o.height) - (in.y + in.height), in.x - o.x };
    const centre = o.inner(.{ widths[0] / 2, widths[1] / 2, widths[2] / 2, widths[3] / 2 });
    vb.ClearPath(path);
    addCentre(vb, path, centre, ox, oy);
    const length = vb.PathLength(path, null);
    if (!(length > 0)) return false;
    // A side's width a whole pixel, as Blink's `BorderEdge` has it.
    const w = @round(widths[side]);
    if (!(w > 0)) return true;
    const widest = @max(w, @max(@round(widths[(side + 3) % 4]), @round(widths[(side + 1) % 4])));
    const d = closedDashes(f.strokes[side], length, w);
    var dashes: [2]f32 = .{ d.on, d.off };
    var stroke = vector.Stroke{ .width = if (d.round) w else widest * 2.2, .join = vector.JOIN_ROUND };
    if (!d.whole) {
        stroke.dashes = &dashes;
        stroke.dash_count = 2;
        if (d.round) stroke.cap = vector.CAP_ROUND;
    }
    // Cut to the ring, stroked along the line half way through it.
    vb.ClearPath(path);
    addRound(vb, path, o, ox, oy);
    addRound(vb, path, in, ox, oy);
    if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_EVENODD))) return true;
    defer vb.PopClip(canvas);
    vb.ClearPath(path);
    addCentre(vb, path, centre, ox, oy);
    _ = vb.StrokePath(canvas, path, null, &.{ .colour = pen }, &stroke);
    return true;
}

/// The line a rounded border's dashes or dots go along (`contourStrokes`),
/// as Chrome 159 walks it: round corners as Skia's rounded rectangle,
/// from the top side's start clockwise (`addRound`); corners `corner-shape`
/// shapes as Blink's `ContouredRect` path, from the top left corner's end
/// on the left side, anticlockwise.
fn addCentre(vb: anytype, path: *vector.Path, r: Round, ox: f32, oy: f32) void {
    if (!r.isShaped() or r.width <= 0 or r.height <= 0) return addRound(vb, path, r, ox, oy);
    var buffer: [62]P = undefined;
    var first = true;
    for ([4]usize{ 3, 2, 1, 0 }, 0..) |corner, n| {
        const pts = cornerPoints(r, corner, &buffer);
        var i = pts.len;
        // The top left corner's points from its end on the left side;
        // the others' from their ends back.
        if (n == 0) {
            vb.MoveTo(path, pts[0][0] - ox, pts[0][1] - oy);
            first = false;
            continue;
        }
        while (i > 0) {
            i -= 1;
            vb.LineTo(path, pts[i][0] - ox, pts[i][1] - oy);
        }
    }
    if (first) return;
    const last = cornerPoints(r, 3, &buffer);
    var i = last.len;
    while (i > 1) {
        i -= 1;
        vb.LineTo(path, last[i][0] - ox, last[i][1] - oy);
    }
    vb.ClosePath(path);
}

/// How Blink dashes a closed path `length` long for a border side `w`
/// wide in `k` (`StyledStrokeData::DashEffectFromStrokeStyle` with a
/// closed path's `SelectBestDashGap`): as many dashes - or dots - as
/// gaps, the gap nearest the ideal that makes them go round evenly;
/// two dashes and two gaps made to fit where it is short; whole where
/// two dashes do not fit (since 1.73).
pub fn closedDashes(k: Stroke, length: f32, w: f32) Dashes {
    if (k == .dashed or w <= 3) {
        var dash = w;
        var gap = w;
        if (k == .dashed) {
            dash *= if (w >= 3) 2 else 3;
            gap *= if (w >= 3) 1 else 2;
        }
        if (length <= dash * 2) return .{ .whole = true };
        const two = 2 * dash + 2 * gap;
        if (length <= two) return .{ .on = dash * (length / two), .off = gap * (length / two) };
        return .{ .on = dash, .off = if (k == .dashed) closedGap(length, dash, gap) else gap };
    }
    // Round dots a width apart, near as may be.
    if (length < w * 2) return .{ .off = w * 2, .round = true };
    return .{ .off = closedGap(length, w, w) + w, .round = true };
}

/// Blink's `SelectBestDashGap` for a closed path: the gap of `n` dashes
/// `dash` long and `n` gaps round `length`, nearest to `gap`.
fn closedGap(length: f32, dash: f32, gap: f32) f32 {
    const fewer = @floor(length / (dash + gap));
    const more = fewer + 1;
    const fewer_gap = if (fewer > 0) (length - fewer * dash) / fewer else std.math.inf(f32);
    const more_gap = (length - more * dash) / more;
    return if (more_gap <= 0 or @abs(fewer_gap - gap) < @abs(more_gap - gap)) fewer_gap else more_gap;
}

// --- borders as Blink draws them (since html.library 1.55) -----------------------------

/// Blink's `Color::Dark`: `pen` with its largest component less 0.33
/// and the others in proportion - black #545454 -, its alpha kept.
pub fn darkOf(pen: Pen) Pen {
    const c = componentsOf(pen);
    const v = @max(c[0], @max(c[1], c[2]));
    if (v == 0) return (pen & 0xFF000000) | 0x545454;
    return scaledPen(pen, c, @max(0, (v - 0.33) / v));
}

/// Blink's `Color::Light`: `pen` with its largest component more by
/// 0.33, up to the whole, and the others in proportion - black
/// #545454 -, its alpha kept.
pub fn lightOf(pen: Pen) Pen {
    const c = componentsOf(pen);
    const v = @max(c[0], @max(c[1], c[2]));
    if (v == 0) return (pen & 0xFF000000) | 0x545454;
    return scaledPen(pen, c, @min(1, v + 0.33) / v);
}

fn componentsOf(pen: Pen) [3]f32 {
    return .{
        @as(f32, @floatFromInt((pen >> 16) & 0xFF)) / 255,
        @as(f32, @floatFromInt((pen >> 8) & 0xFF)) / 255,
        @as(f32, @floatFromInt(pen & 0xFF)) / 255,
    };
}

/// `c` times `m` as a pen with `pen`'s alpha, each component cut down
/// to its byte as Blink cuts it (`nextafterf(256, 0)`).
fn scaledPen(pen: Pen, c: [3]f32, m: f32) Pen {
    const scale: f32 = 255.99998474121094;
    var out: Pen = pen & 0xFF000000;
    for (c, 0..) |v, i| {
        const byte: Pen = @intFromFloat(std.math.clamp(@trunc((m * v) * scale), 0, 255));
        out |= byte << @intCast(16 - 8 * i);
    }
    return out;
}

/// A colour's relative luminance: its sRGB components in linear light,
/// weighted.
fn luminanceOf(pen: Pen) f32 {
    const weights = [3]f32{ 0.2126, 0.7152, 0.0722 };
    var l: f32 = 0;
    for (componentsOf(pen), weights) |v, w| {
        l += w * (if (v <= 0.04045) v / 12.92 else std.math.pow(f32, (v + 0.055) / 1.055, 2.4));
    }
    return l;
}

/// The two shades a side of an `inset` or `outset` border - a half of a
/// `groove` or `ridge` one - is drawn in, the darker and the lighter,
/// as Chrome 158 shades `pen`: `darkOf` and `lightOf` it; one no
/// lighter than #202020 lightened for the darker and again for the
/// lighter; one lighter than #EBEBEB its own lighter.
pub fn shades(pen: Pen) [2]Pen {
    const l = luminanceOf(pen);
    if (l > luminanceOf(0xFF202020)) return .{ darkOf(pen), if (l > luminanceOf(0xFFEBEBEB)) pen else lightOf(pen) };
    const lighter = lightOf(pen);
    return .{ lighter, lightOf(lighter) };
}

/// The shade side `side` (top, right, bottom, left) of an `inset`
/// border in `pen` is drawn in - of an `outset` one where not `inset`:
/// the darker at the top and the left of an inset one, at the bottom
/// and the right of an outset one.
pub fn shadeOf(pen: Pen, inset: bool, side: usize) Pen {
    const s = shades(pen);
    return if ((side == 0 or side == 3) == inset) s[0] else s[1];
}

/// `stroke` as Blink draws a side `width` whole pixels wide in it:
/// `double` less than 3 wide and `groove` and `ridge` less than 2
/// whole (`solid`).
pub fn effective(stroke: Stroke, width: i32) Stroke {
    return switch (stroke) {
        .double => if (width < 3) .solid else .double,
        .groove, .ridge => if (width < 2) .solid else stroke,
        else => stroke,
    };
}

/// A band along a side of a border, from its outer edge in: `from` to
/// `to` whole pixels in, in `pen`.
pub const Band = struct { from: i32, to: i32, pen: Pen };

/// How a side of a border is drawn across where nothing meets its ends
/// (`bandsOf`): `count` bands.
pub const Bands = struct {
    bands: [2]Band = undefined,
    count: usize = 0,

    pub fn items(b: *const Bands) []const Band {
        return b.bands[0..b.count];
    }
};

/// Side `side` (top, right, bottom, left) of a border `width` whole
/// pixels wide in `stroke` and `pen`, across it from its outer edge,
/// as Blink draws a side nothing meets at its ends - a column rule, a
/// table's collapsed border, a border where there are no effects:
/// whole; `double` as two lines `(width + 1) / 3` wide; `groove` and
/// `ridge` as two halves in their shades, the outer half the larger at
/// the top and the left, the smaller at the bottom and the right - the
/// smaller on every side where the box's corners are rounded
/// (`round_box`); `inset`
/// and `outset` in their shade.
pub fn bandsOf(stroke: Stroke, pen: Pen, side: usize, width: i32, round_box: bool) Bands {
    if (width <= 0) return .{};
    switch (effective(stroke, width)) {
        .double => {
            const t = @divTrunc(width + 1, 3);
            return .{ .bands = .{ .{ .from = 0, .to = t, .pen = pen }, .{ .from = width - t, .to = width, .pen = pen } }, .count = 2 };
        },
        .groove, .ridge => |k| {
            const smaller = @divTrunc(width, 2);
            const half = if (round_box or side == 1 or side == 2) smaller else width - smaller;
            const groove = k == .groove;
            return .{ .bands = .{
                .{ .from = 0, .to = half, .pen = shadeOf(pen, groove, side) },
                .{ .from = half, .to = width, .pen = shadeOf(pen, !groove, side) },
            }, .count = 2 };
        },
        .inset, .outset => |k| return .{ .bands = .{ .{ .from = 0, .to = width, .pen = shadeOf(pen, k == .inset, side) }, undefined }, .count = 1 },
        else => return .{ .bands = .{ .{ .from = 0, .to = width, .pen = pen }, undefined }, .count = 1 },
    }
}

/// How a side meets the side beside it at a corner (Blink's miters):
/// not at all, the side drawn whole over the corner; along the
/// corner's diagonal unsmoothed; or smoothed.
const Miter = enum { none, hard, soft };

/// A border as Blink's border painter sees it (`drawBorder`).
const Edges = struct {
    f: RoundFill,
    o: Round,
    in: Round,
    widths: [4]i32,
    strokes: [4]Stroke,
    pens: [4]Pen,
    /// The sides with a width, and of those the ones that show.
    present: [4]bool,
    visible: [4]bool,
    rounded: bool,

    fn of(f: RoundFill) Edges {
        const o = f.outer;
        const in = f.inner.?;
        const widths = [4]i32{
            @intFromFloat(@round(in.y - o.y)),
            @intFromFloat(@round((o.x + o.width) - (in.x + in.width))),
            @intFromFloat(@round((o.y + o.height) - (in.y + in.height))),
            @intFromFloat(@round(in.x - o.x)),
        };
        var e = Edges{ .f = f, .o = o, .in = in, .widths = widths, .strokes = f.strokes, .pens = f.colours, .present = undefined, .visible = undefined, .rounded = !o.isSquare() };
        for (0..4) |s| {
            // Blink's edges take a `double` too thin for two lines as
            // `solid` from the first.
            if (e.strokes[s] == .double and widths[s] < 3) e.strokes[s] = .solid;
            e.present[s] = widths[s] > 0;
            e.visible[s] = e.present[s] and e.pens[s] >> 24 != 0;
        }
        return e;
    }

    /// The sides beside side `s`, at its start and at its end: top and
    /// bottom's left and right, left and right's top and bottom.
    fn besides(s: usize) [2]usize {
        return if (s == 0 or s == 2) .{ 3, 1 } else .{ 0, 2 };
    }

    /// The corner sides `s` and `a` meet at: top left, top right, bottom
    /// right, bottom left.
    fn cornerOf(s: usize, a: usize) usize {
        const top_or_bottom = if (s == 0 or s == 2) s else a;
        const left_or_right = if (s == 1 or s == 3) s else a;
        return if (top_or_bottom == 0) (if (left_or_right == 3) 0 else 1) else (if (left_or_right == 1) 2 else 3);
    }

    /// An `inset`, `outset`, `groove` or `ridge` side's two shades meet
    /// at the top right and the bottom left.
    fn unmatched(k: Stroke, s: usize, a: usize) bool {
        switch (k) {
            .inset, .outset, .groove, .ridge => {},
            else => return false,
        }
        const c = cornerOf(s, a);
        return c == 1 or c == 3;
    }

    fn colorsMatch(e: *const Edges, s: usize, a: usize) bool {
        if (!e.visible[a]) return false;
        if (e.pens[s] != e.pens[a]) return false;
        return !unmatched(e.strokes[s], s, a);
    }

    /// What side `s` does at its corner with side `a`, the sides
    /// `completed` drawn before it (Blink's `ComputeMiter`).
    fn miter(e: *const Edges, s: usize, a: usize, completed: u4) Miter {
        if (!e.present[a]) return .none;
        // `a`, still to be drawn, covers the corner itself.
        const done = completed & (@as(u4, 1) << @intCast(a)) != 0;
        if (!done and fills(e.strokes[a])) return .none;
        if (!e.colorsMatch(s, a)) return .soft;
        if (e.stylesRequireMiter(s, a)) return .hard;
        return .none;
    }

    fn stylesRequireMiter(e: *const Edges, s: usize, a: usize) bool {
        const k = e.strokes[s];
        const ka = e.strokes[a];
        if (k == .double or ka == .double or ka == .groove or ka == .ridge) return true;
        if (unmatched(k, s, a) != unmatched(ka, a, s)) return true;
        return k != ka;
    }

    fn fills(k: Stroke) bool {
        return switch (k) {
            .dashed, .dotted, .double => false,
            else => true,
        };
    }

    /// The inner corner `c` arcs: side `s` drawn as a ring there.
    fn innerArcs(e: *const Edges, c: usize) bool {
        return e.in.radii[c][0] > 0 or e.in.radii[c][1] > 0;
    }
};

/// A box's border as Blink's border painter draws one (since
/// html.library 1.55): four sides alike in colour and `double` as two
/// rings; else the sides that show by their alpha - the least opaque
/// first, each alpha but the whole one in a layer of its own -, then
/// their style - dashes, dots and `double` first, `solid` last -, then
/// top, bottom, right, left. Each is drawn whole over a corner the side
/// beside it will cover, mitred where the two meet in other colours -
/// as `inset`, `outset`, `groove` and `ridge` meet themselves at the top
/// right and the bottom left - along the diagonal from the outer corner
/// to the inner one, smoothed, and mitred unsmoothed where their styles
/// differ; rounded, within the ring between the two boxes, a side with
/// inner detail or that arcs inside drawn as the whole ring cut to its
/// part. Dashes and dots as `drawPart` draws them.
fn drawBorder(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, f: RoundFill, ox: f32, oy: f32) void {
    const e = Edges.of(f);
    const all_double = for (0..4) |s| {
        if (!e.visible[s] or e.strokes[s] != .double or e.pens[s] != e.pens[0]) break false;
    } else true;
    if (all_double) {
        const t = thirds(e.widths, false);
        fillRing(vb, canvas, path, e.o, e.o.inner(t), e.pens[0], ox, oy);
        fillRing(vb, canvas, path, e.o.inner(thirds(e.widths, true)), e.in, e.pens[0], ox, oy);
        return;
    }
    if (e.rounded) {
        vb.ClearPath(path);
        addRound(vb, path, e.o, ox, oy);
        addRound(vb, path, e.in, ox, oy);
        if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_EVENODD))) return;
    }
    defer if (e.rounded) vb.PopClip(canvas);
    // The sides that show, in the order Blink sorts them.
    const side_priority = [4]u32{ 0, 2, 1, 3 };
    var order: [4]usize = undefined;
    var n: usize = 0;
    for (0..4) |s| {
        if (!e.visible[s]) continue;
        order[n] = s;
        n += 1;
    }
    const key = struct {
        fn of(edges: *const Edges, s: usize, priority: [4]u32) u32 {
            const style: u32 = switch (edges.strokes[s]) {
                .dashed, .dotted, .double => 1,
                .inset, .outset, .groove, .ridge => 2,
                .solid => 3,
            };
            return (edges.pens[s] >> 24) << 16 | style << 8 | priority[s];
        }
    };
    var i: usize = 1;
    while (i < n) : (i += 1) {
        var j = i;
        while (j > 0 and key.of(&e, order[j], side_priority) < key.of(&e, order[j - 1], side_priority)) : (j -= 1) {
            std.mem.swap(usize, &order[j], &order[j - 1]);
        }
    }
    // Their alphas, least first.
    var groups: [4]SideGroup = undefined;
    var count: usize = 0;
    for (order[0..n]) |s| {
        const alpha = e.pens[s] >> 24;
        if (count == 0 or groups[count - 1].alpha != alpha) {
            groups[count] = .{ .alpha = alpha };
            count += 1;
        }
        const g = &groups[count - 1];
        g.sides[g.count] = s;
        g.count += 1;
    }
    var invisible: u4 = 0;
    for (0..4) |s| {
        if (!e.visible[s]) invisible |= @as(u4, 1) << @intCast(s);
    }
    _ = paintGroup(vb, canvas, path, &e, groups[0..count], 0, 1, invisible, ox, oy);
}

/// Sides of one alpha, in the order they are drawn.
const SideGroup = struct {
    alpha: Pen,
    sides: [4]usize = undefined,
    count: usize = 0,
};

/// The sides' `double` lines' widths - or how far in their inner lines
/// begin, for `inner`.
fn thirds(widths: [4]i32, inner: bool) [4]f32 {
    var out: [4]f32 = undefined;
    for (widths, &out) |w, *t| {
        const third = @divTrunc(w + 1, 3);
        t.* = @floatFromInt(if (inner) w - third else third);
    }
    return out;
}

/// The groups from the `index`th most opaque in, the most opaque
/// outermost (Blink's `PaintOpacityGroup`): the less opaque drawn first,
/// within a layer this one's alpha makes where it is not whole and has
/// sides that meet or groups within. What has been drawn when it is
/// done; `invisible` counted as drawn.
fn paintGroup(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, e: *const Edges, groups: []const SideGroup, index: usize, opacity: f32, invisible: u4, ox: f32, oy: f32) u4 {
    if (index >= groups.len) return invisible;
    const g = groups[groups.len - 1 - index];
    var flags: u4 = 0;
    for (g.sides[0..g.count]) |s| flags |= @as(u4, 1) << @intCast(s);
    const meet = (flags & 0b0011) == 0b0011 or (flags & 0b0110) == 0b0110 or (flags & 0b1100) == 0b1100 or (flags & 0b1001) == 0b1001;
    var alpha: Pen = @intFromFloat(@min(255, @as(f32, @floatFromInt(g.alpha)) / opacity));
    var within = opacity;
    var layered = false;
    if (g.alpha != 255 and (meet or index + 1 < groups.len)) {
        const own = @as(f32, @floatFromInt(g.alpha)) / 255;
        if (layerPushed(vb, canvas, vb.PushLayer(canvas, own / opacity))) {
            layered = true;
            within = own;
            alpha = 255;
        }
    }
    var completed = paintGroup(vb, canvas, path, e, groups, index + 1, within, invisible, ox, oy);
    for (g.sides[0..g.count]) |s| {
        paintSide(vb, canvas, path, e, s, alpha, completed, ox, oy);
        completed |= @as(u4, 1) << @intCast(s);
    }
    if (layered) vb.PopLayer(canvas);
    return completed;
}

/// Side `s` of the border, in its colour at `alpha`, the sides
/// `completed` drawn before it (Blink's `PaintSide`).
fn paintSide(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, e: *const Edges, s: usize, alpha: Pen, completed: u4, ox: f32, oy: f32) void {
    const pen = (e.pens[s] & 0xFFFFFF) | alpha << 24;
    const k = e.strokes[s];
    if ((k == .dashed or k == .dotted) and e.rounded) return drawPart(vb, canvas, path, e.f, partsOf(e.o, e.in), s, pen, ox, oy);
    const beside = Edges.besides(s);
    const corners = [2]usize{ Edges.cornerOf(s, beside[0]), Edges.cornerOf(s, beside[1]) };
    if (k == .dashed or k == .dotted) {
        // Square: over its corners, cut along a corner's diagonal where
        // it has a miter there.
        const m = [2]Miter{ e.miter(s, beside[0], completed), e.miter(s, beside[1], completed) };
        const clips = if (m[0] != .none or m[1] != .none) clipSide(vb, canvas, path, e, s, corners, m, true, ox, oy) else 0;
        defer for (0..clips) |_| vb.PopClip(canvas);
        const r = sideRect(e, s);
        return dashedSide(vb, canvas, path, r[0], r[1], r[2], r[3], s == 1 or s == 3, pen, k, ox, oy);
    }
    const detail = k == .double or k == .groove or k == .ridge;
    if (e.rounded and (detail or e.innerArcs(corners[0]) or e.innerArcs(corners[1]))) {
        // The whole ring in its style, cut to its part.
        var m: [2]Miter = undefined;
        for (beside, &m) |a, *mm| mm.* = if (e.colorsMatch(s, a)) .hard else .soft;
        const clips = clipSide(vb, canvas, path, e, s, corners, m, false, ox, oy);
        defer for (0..clips) |_| vb.PopClip(canvas);
        sideFromPath(vb, canvas, path, e, s, pen, effective(k, e.widths[s]), ox, oy);
        return;
    }
    var m = [2]Miter{ e.miter(s, beside[0], completed), e.miter(s, beside[1], completed) };
    var clips: usize = 0;
    if (m[0] == .hard or m[1] == .hard) {
        // Blink's `MitersRequireClipping`: cut along its diagonals - a
        // tenth of a pixel on where its corners differ.
        clips = clipSide(vb, canvas, path, e, s, corners, m, true, ox, oy);
        m = .{ .none, .none };
    } else if (m[0] == .soft or m[1] == .soft) {
        // Drawn as Blink draws its smoothed miters, a polygon's ends.
        clips = clipSide(vb, canvas, path, e, s, corners, m, false, ox, oy);
        m = .{ .none, .none };
    }
    defer for (0..clips) |_| vb.PopClip(canvas);
    const r = sideRect(e, s);
    lineForSide(vb, canvas, path, r[0], r[1], r[2], r[3], s, pen, k, if (m[0] != .none) e.widths[beside[0]] else 0, if (m[1] != .none) e.widths[beside[1]] else 0, ox, oy);
}

/// Side `s`'s square of the border box, in whole pixels: x1, y1, x2,
/// y2.
fn sideRect(e: *const Edges, s: usize) [4]i32 {
    const x1: i32 = @intFromFloat(@round(e.o.x));
    const y1: i32 = @intFromFloat(@round(e.o.y));
    const x2: i32 = @intFromFloat(@round(e.o.x + e.o.width));
    const y2: i32 = @intFromFloat(@round(e.o.y + e.o.height));
    return switch (s) {
        0 => .{ x1, y1, x2, y1 + e.widths[0] },
        1 => .{ x2 - e.widths[1], y1, x2, y2 },
        2 => .{ x1, y2 - e.widths[2], x2, y2 },
        else => .{ x1, y1, x1 + e.widths[3], y2 },
    };
}

/// Side `s` cut to its part of the border at its corners `corners`
/// (Blink's `ClipBorderSidePolygon`): along each corner's diagonal from
/// its outer corner to its inner one - to where that meets the line
/// across an arcing inner corner -, smoothed for a soft miter. Where the
/// two corners differ, one cut for each: the side's square to as deep
/// as its inner corners reach, the corner's diagonal carried on to that
/// depth, the other end left whole - a hard miter's end a tenth of a
/// pixel on where it is `extended`, as Blink cuts a side it clips (its
/// `MitersRequireClipping`). How many clips it pushed.
fn clipSide(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, e: *const Edges, s: usize, corners: [2]usize, m: [2]Miter, extended: bool, ox: f32, oy: f32) usize {
    const outer = cornersOf(e.o);
    const inner = cornersOf(e.in);
    var bent: [2][2]f32 = undefined;
    for (corners, &bent) |c, *b| {
        b.* = inner[c];
        if (!e.innerArcs(c)) continue;
        // The diagonal carried on to the line between the ends of the
        // inner corner's arc.
        const r = e.in.radii[c];
        const sx: f32 = if (c == 0 or c == 3) 1 else -1;
        const sy: f32 = if (c < 2) 1 else -1;
        const p1 = [2]f32{ inner[c][0] + sx * r[0], inner[c][1] };
        const p2 = [2]f32{ inner[c][0], inner[c][1] + sy * r[1] };
        if (intersection(outer[c], inner[c], p1, p2)) |q| b.* = q;
    }
    if (m[0] == m[1]) {
        const quad = [4][2]f32{ outer[corners[0]], bent[0], bent[1], outer[corners[1]] };
        return if (pushQuadClip(vb, canvas, path, &quad, m[0] == .soft, ox, oy)) 1 else 0;
    }
    // The axis across the side, and the depth its inner corners reach
    // along it: the inner edge's, or a bent corner's deeper.
    const across = s == 0 or s == 2;
    const axis: usize = if (across) 1 else 0;
    const inward: f32 = if (s == 0 or s == 3) 1 else -1;
    var depth = inner[corners[0]][axis];
    for (bent) |b| {
        if ((b[axis] - depth) * inward > 0) depth = b[axis];
    }
    var pushed: usize = 0;
    for (0..2) |end| {
        if (m[end] == .none) continue;
        const c = corners[end];
        const oc = corners[1 - end];
        var level: [2]f32 = undefined;
        level[axis] = depth;
        level[1 - axis] = outer[oc][1 - axis];
        var diagonal: [2]f32 = undefined;
        diagonal[axis] = depth;
        diagonal[1 - axis] = bent[end][1 - axis];
        var line_end = level;
        line_end[1 - axis] = outer[c][1 - axis];
        if (intersection(outer[c], bent[end], line_end, level)) |q| diagonal = q;
        // A hard miter's end pushed a tenth of a pixel on past the
        // corner along the side where it is cut so (`extended`), as
        // Blink's `kExtensionLength` pushes it (since 1.55): which side
        // a pixel whose middle is on the diagonal is drawn by. Chrome
        // 158's smoothed cuts show none of it.
        var corner = outer[c];
        const away: f32 = if (!extended or m[end] != .hard) 0 else if (outer[c][1 - axis] < outer[oc][1 - axis]) -0.1 else 0.1;
        corner[1 - axis] += away;
        diagonal[1 - axis] += away;
        const quad = [4][2]f32{ corner, diagonal, level, outer[oc] };
        if (pushQuadClip(vb, canvas, path, &quad, m[end] == .soft, ox, oy)) pushed += 1;
    }
    return pushed;
}

/// Where the line through `a` and `b` meets the line through `c` and
/// `d`; null where they do not.
fn intersection(a: [2]f32, b: [2]f32, c: [2]f32, d: [2]f32) ?[2]f32 {
    const r = [2]f32{ b[0] - a[0], b[1] - a[1] };
    const q = [2]f32{ d[0] - c[0], d[1] - c[1] };
    const den = r[0] * q[1] - r[1] * q[0];
    if (@abs(den) < 1e-6) return null;
    const t = ((c[0] - a[0]) * q[1] - (c[1] - a[1]) * q[0]) / den;
    return .{ a[0] + r[0] * t, a[1] + r[1] * t };
}

/// Whether the clip `PushClip` or `EndMask` answered `result` for was
/// pushed: where it was not, the `PopClip` that goes with it whatever
/// it answers (vector.library's `PushClip`) is given at once, and
/// nothing is to be drawn through it (since 1.57).
fn clipPushed(vb: anytype, canvas: *vector.Canvas, result: i32) bool {
    if (result == 0) return true;
    vb.PopClip(canvas);
    return false;
}

/// Whether the layer `PushLayer` or `PushBlendLayer` answered `result`
/// for was pushed: where it was not, the `PopLayer` that goes with it
/// whatever it answers (vector.library's `PushLayer`) is given at once,
/// and what was to go on it is drawn without it (since 1.57).
fn layerPushed(vb: anytype, canvas: *vector.Canvas, result: i32) bool {
    if (result == 0) return true;
    vb.PopLayer(canvas);
    return false;
}

/// A clip to the polygon `pts`: smoothed, or as the pixels whose middles
/// it holds (`addPixels`). Whether it was pushed.
fn pushQuadClip(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, pts: []const [2]f32, smooth: bool, ox: f32, oy: f32) bool {
    vb.ClearPath(path);
    if (smooth) {
        vb.MoveTo(path, pts[0][0] - ox, pts[0][1] - oy);
        for (pts[1..]) |q| vb.LineTo(path, q[0] - ox, q[1] - oy);
        vb.ClosePath(path);
    } else addPixels(vb, path, pts, ox, oy);
    return clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_NONZERO));
}

/// The ring between `a` and `b` filled in `pen`.
fn fillRing(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, a: Round, b: Round, pen: Pen, ox: f32, oy: f32) void {
    vb.ClearPath(path);
    addRound(vb, path, a, ox, oy);
    addRound(vb, path, b, ox, oy);
    _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(pen) }, vector.RULE_EVENODD);
}

/// Side `s` drawn in its style `k` over the whole border box, within
/// the clips that cut it to its part of the ring (Blink's
/// `DrawBoxSideFromPath`, the ring's clip its only smoothing):
/// `groove` and `ridge` in the outer half's shade, then within the box
/// half each side's width in - its smaller half, whole pixels - in the
/// inner's; `double` its outer line out of the box a third in, its
/// inner line within the box two thirds in.
fn sideFromPath(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, e: *const Edges, s: usize, pen: Pen, k: Stroke, ox: f32, oy: f32) void {
    switch (k) {
        .double => {
            vb.ClearPath(path);
            addBox(vb, path, e.o, ox, oy);
            addRound(vb, path, e.o.inner(thirds(e.widths, false)), ox, oy);
            _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(pen) }, vector.RULE_EVENODD);
            fillRound(vb, canvas, path, e.o.inner(thirds(e.widths, true)), pen, ox, oy);
        },
        .groove, .ridge => {
            const groove = k == .groove;
            fillBox(vb, canvas, path, e.o, shadeOf(pen, groove, s), ox, oy);
            var halves: [4]f32 = undefined;
            for (e.widths, &halves) |w, *h| h.* = @floatFromInt(@divTrunc(w, 2));
            fillRound(vb, canvas, path, e.o.inner(halves), shadeOf(pen, !groove, s), ox, oy);
        },
        .inset, .outset => fillBox(vb, canvas, path, e.o, shadeOf(pen, k == .inset, s), ox, oy),
        else => fillBox(vb, canvas, path, e.o, pen, ox, oy),
    }
}

/// `r`'s box, its corners square and its edges whole pixels.
fn addBox(vb: anytype, path: *vector.Path, r: Round, ox: f32, oy: f32) void {
    const x = @round(r.x);
    const y = @round(r.y);
    vb.AddRect(path, &.{ .x = x - ox, .y = y - oy, .width = @round(r.x + r.width) - x, .height = @round(r.y + r.height) - y }, 0, 0);
}

fn fillBox(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, r: Round, pen: Pen, ox: f32, oy: f32) void {
    vb.ClearPath(path);
    addBox(vb, path, r, ox, oy);
    _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(pen) }, vector.RULE_NONZERO);
}

fn fillRound(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, r: Round, pen: Pen, ox: f32, oy: f32) void {
    vb.ClearPath(path);
    addRound(vb, path, r, ox, oy);
    _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(pen) }, vector.RULE_NONZERO);
}

/// Side `s` from (`x1`, `y1`) to (`x2`, `y2`) in style `k`, its ends
/// mitred unsmoothed against sides `a1` and `a2` wide where they are
/// not 0 - the start's, the end's (Blink's `DrawLineForBoxSide`, its
/// divisions whole as Blink's are).
fn lineForSide(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, x1: i32, y1: i32, x2: i32, y2: i32, s: usize, pen: Pen, k: Stroke, a1: i32, a2: i32, ox: f32, oy: f32) void {
    const across = s == 0 or s == 2;
    const thickness = if (across) y2 - y1 else x2 - x1;
    const length = if (across) x2 - x1 else y2 - y1;
    if (length <= 0 or thickness <= 0) return;
    switch (effective(k, thickness)) {
        .double => doubleSide(vb, canvas, path, x1, y1, x2, y2, s, pen, thickness, a1, a2, ox, oy),
        .groove, .ridge => grooveSide(vb, canvas, path, x1, y1, x2, y2, s, pen, k, a1, a2, ox, oy),
        .inset, .outset => solidSide(vb, canvas, path, x1, y1, x2, y2, s, shadeOf(pen, k == .inset, s), a1, a2, ox, oy),
        else => solidSide(vb, canvas, path, x1, y1, x2, y2, s, pen, a1, a2, ox, oy),
    }
}

fn solidSide(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, x1: i32, y1: i32, x2: i32, y2: i32, s: usize, pen: Pen, a1: i32, a2: i32, ox: f32, oy: f32) void {
    vb.ClearPath(path);
    if (a1 == 0 and a2 == 0) {
        vb.AddRect(path, &.{ .x = @as(f32, @floatFromInt(x1)) - ox, .y = @as(f32, @floatFromInt(y1)) - oy, .width = @floatFromInt(x2 - x1), .height = @floatFromInt(y2 - y1) }, 0, 0);
    } else {
        const q: [4][2]i32 = switch (s) {
            0 => .{ .{ x1 + @max(-a1, 0), y1 }, .{ x1 + @max(a1, 0), y2 }, .{ x2 - @max(a2, 0), y2 }, .{ x2 - @max(-a2, 0), y1 } },
            2 => .{ .{ x1 + @max(a1, 0), y1 }, .{ x1 + @max(-a1, 0), y2 }, .{ x2 - @max(-a2, 0), y2 }, .{ x2 - @max(a2, 0), y1 } },
            3 => .{ .{ x1, y1 + @max(-a1, 0) }, .{ x1, y2 - @max(-a2, 0) }, .{ x2, y2 - @max(a2, 0) }, .{ x2, y1 + @max(a1, 0) } },
            else => .{ .{ x1, y1 + @max(a1, 0) }, .{ x1, y2 - @max(a2, 0) }, .{ x2, y2 - @max(-a2, 0) }, .{ x2, y1 + @max(-a1, 0) } },
        };
        var pts: [4][2]f32 = undefined;
        for (q, &pts) |p, *f| f.* = .{ @floatFromInt(p[0]), @floatFromInt(p[1]) };
        addPixels(vb, path, &pts, ox, oy);
    }
    _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(pen) }, vector.RULE_NONZERO);
}

fn doubleSide(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, x1: i32, y1: i32, x2: i32, y2: i32, s: usize, pen: Pen, thickness: i32, a1: i32, a2: i32, ox: f32, oy: f32) void {
    const third = @divTrunc(thickness + 1, 3);
    if (a1 == 0 and a2 == 0) {
        if (s == 0 or s == 2) {
            solidSide(vb, canvas, path, x1, y1, x2, y1 + third, s, pen, 0, 0, ox, oy);
            solidSide(vb, canvas, path, x1, y2 - third, x2, y2, s, pen, 0, 0, ox, oy);
        } else {
            solidSide(vb, canvas, path, x1, y1, x1 + third, y2, s, pen, 0, 0, ox, oy);
            solidSide(vb, canvas, path, x2 - third, y1, x2, y2, s, pen, 0, 0, ox, oy);
        }
        return;
    }
    const b1 = @divTrunc(if (a1 > 0) a1 + 1 else a1 - 1, 3);
    const b2 = @divTrunc(if (a2 > 0) a2 + 1 else a2 - 1, 3);
    // How far an end of the outer line and of the inner line is in.
    const out1 = @max(@divTrunc(-a1 * 2 + 1, 3), 0);
    const out2 = @max(@divTrunc(-a2 * 2 + 1, 3), 0);
    const in1 = @max(@divTrunc(a1 * 2 + 1, 3), 0);
    const in2 = @max(@divTrunc(a2 * 2 + 1, 3), 0);
    switch (s) {
        0 => {
            lineForSide(vb, canvas, path, x1 + out1, y1, x2 - out2, y1 + third, s, pen, .solid, b1, b2, ox, oy);
            lineForSide(vb, canvas, path, x1 + in1, y2 - third, x2 - in2, y2, s, pen, .solid, b1, b2, ox, oy);
        },
        3 => {
            lineForSide(vb, canvas, path, x1, y1 + out1, x1 + third, y2 - out2, s, pen, .solid, b1, b2, ox, oy);
            lineForSide(vb, canvas, path, x2 - third, y1 + in1, x2, y2 - in2, s, pen, .solid, b1, b2, ox, oy);
        },
        2 => {
            lineForSide(vb, canvas, path, x1 + in1, y1, x2 - in2, y1 + third, s, pen, .solid, b1, b2, ox, oy);
            lineForSide(vb, canvas, path, x1 + out1, y2 - third, x2 - out2, y2, s, pen, .solid, b1, b2, ox, oy);
        },
        else => {
            lineForSide(vb, canvas, path, x1, y1 + in1, x1 + third, y2 - in2, s, pen, .solid, b1, b2, ox, oy);
            lineForSide(vb, canvas, path, x2 - third, y1 + out1, x2, y2 - out2, s, pen, .solid, b1, b2, ox, oy);
        },
    }
}

fn grooveSide(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, x1: i32, y1: i32, x2: i32, y2: i32, s: usize, pen: Pen, k: Stroke, a1: i32, a2: i32, ox: f32, oy: f32) void {
    const s1: Stroke = if (k == .groove) .inset else .outset;
    const s2: Stroke = if (k == .groove) .outset else .inset;
    const h1 = @divTrunc(if (a1 > 0) a1 + 1 else a1 - 1, 2);
    const h2 = @divTrunc(if (a2 > 0) a2 + 1 else a2 - 1, 2);
    const mid_y = @divTrunc(y1 + y2 + 1, 2);
    const mid_x = @divTrunc(x1 + x2 + 1, 2);
    switch (s) {
        0 => {
            lineForSide(vb, canvas, path, x1 + @divTrunc(@max(-a1, 0), 2), y1, x2 - @divTrunc(@max(-a2, 0), 2), mid_y, s, pen, s1, h1, h2, ox, oy);
            lineForSide(vb, canvas, path, x1 + @divTrunc(@max(a1 + 1, 0), 2), mid_y, x2 - @divTrunc(@max(a2 + 1, 0), 2), y2, s, pen, s2, @divTrunc(a1, 2), @divTrunc(a2, 2), ox, oy);
        },
        3 => {
            lineForSide(vb, canvas, path, x1, y1 + @divTrunc(@max(-a1, 0), 2), mid_x, y2 - @divTrunc(@max(-a2, 0), 2), s, pen, s1, h1, h2, ox, oy);
            lineForSide(vb, canvas, path, mid_x, y1 + @divTrunc(@max(a1 + 1, 0), 2), x2, y2 - @divTrunc(@max(a2 + 1, 0), 2), s, pen, s2, @divTrunc(a1, 2), @divTrunc(a2, 2), ox, oy);
        },
        2 => {
            lineForSide(vb, canvas, path, x1 + @divTrunc(@max(a1, 0), 2), y1, x2 - @divTrunc(@max(a2, 0), 2), mid_y, s, pen, s2, @divTrunc(a1, 2), @divTrunc(a2, 2), ox, oy);
            lineForSide(vb, canvas, path, x1 + @divTrunc(@max(-a1 + 1, 0), 2), mid_y, x2 - @divTrunc(@max(-a2 + 1, 0), 2), y2, s, pen, s1, h1, h2, ox, oy);
        },
        else => {
            lineForSide(vb, canvas, path, x1, y1 + @divTrunc(@max(a1, 0), 2), mid_x, y2 - @divTrunc(@max(a2, 0), 2), s, pen, s2, @divTrunc(a1, 2), @divTrunc(a2, 2), ox, oy);
            lineForSide(vb, canvas, path, mid_x, y1 + @divTrunc(@max(-a1 + 1, 0), 2), x2, y2 - @divTrunc(@max(-a2 + 1, 0), 2), s, pen, s1, h1, h2, ox, oy);
        },
    }
}

/// The pixels whose middles the convex polygon `pts` holds - an edge
/// through a middle holding it on its right and its bottom, not its
/// left and its top, as Skia fills unsmoothed - added to `path` as
/// squares, so a smoothed fill or clip of them is the same.
fn addPixels(vb: anytype, path: *vector.Path, pts: []const [2]f32, ox: f32, oy: f32) void {
    var y_lo: f32 = pts[0][1];
    var y_hi: f32 = pts[0][1];
    for (pts[1..]) |q| {
        y_lo = @min(y_lo, q[1]);
        y_hi = @max(y_hi, q[1]);
    }
    const first: i32 = @intFromFloat(@floor(y_lo + 0.5));
    const end: i32 = @intFromFloat(@floor(y_hi + 0.5));
    // A run of rows with the same span, as one square.
    var run_start: i32 = first;
    var run: [2]i32 = .{ 0, 0 };
    var row = first;
    while (row <= end) : (row += 1) {
        var span: [2]i32 = .{ 0, 0 };
        if (row < end) {
            const cy = @as(f32, @floatFromInt(row)) + 0.5;
            var lo: f32 = std.math.inf(f32);
            var hi: f32 = -std.math.inf(f32);
            for (pts, 0..) |p, i| {
                const q = pts[(i + 1) % pts.len];
                if (p[1] == q[1]) continue;
                if (cy < @min(p[1], q[1]) or cy > @max(p[1], q[1])) continue;
                const x = p[0] + (cy - p[1]) * (q[0] - p[0]) / (q[1] - p[1]);
                lo = @min(lo, x);
                hi = @max(hi, x);
            }
            if (lo <= hi) span = .{ @intFromFloat(@floor(lo + 0.5)), @intFromFloat(@floor(hi + 0.5)) };
            if (span[1] <= span[0]) span = .{ 0, 0 };
        }
        if (row == first) {
            run = span;
            continue;
        }
        if (row < end and span[0] == run[0] and span[1] == run[1]) continue;
        if (run[1] > run[0]) vb.AddRect(path, &.{
            .x = @as(f32, @floatFromInt(run[0])) - ox,
            .y = @as(f32, @floatFromInt(run_start)) - oy,
            .width = @floatFromInt(run[1] - run[0]),
            .height = @floatFromInt(row - run_start),
        }, 0, 0);
        run_start = row;
        run = span;
    }
}

/// Where dashes or dots go along a stretch `length` long between the
/// middles of the first and the last, `width` wide: how long a dash is,
/// how far apart their middles are, and how many steps there are - one
/// more of them.
const Pattern = struct { dash: f32, step: f32, count: usize };

fn pattern(stroke: Stroke, length: f32, width: f32) Pattern {
    const dash = dashOf(stroke, width);
    const gap = if (stroke == .dotted) width else width * 2;
    if (!(length > 0) or !(dash + gap > 0)) return .{ .dash = dash, .step = 0, .count = 0 };
    const n = @max(1, @round(@min(length / (dash + gap), 1e5)));
    return .{ .dash = dash, .step = length / n, .count = @intFromFloat(n) };
}

/// How long a dash or a dot is, `width` wide.
fn dashOf(stroke: Stroke, width: f32) f32 {
    return if (stroke == .dotted) width else width * 3;
}

/// How far a gap reaches past the middle line of a border between `o`
/// and `in`: past its widest side, whose width a corner may take.
fn alongReach(o: Round, in: Round) f32 {
    const widths = [4]f32{ in.y - o.y, (o.x + o.width) - (in.x + in.width), (o.y + o.height) - (in.y + in.height), in.x - o.x };
    return @max(@max(widths[0], widths[1]), @max(widths[2], widths[3])) / 2 + 1;
}

/// A dot `size` wide, its middle at (`x`, `y`): square where it is less
/// than three pixels wide, else round as Skia draws Chrome 158's (since
/// 1.55): four quarter conics of weight √½ between the ends of its
/// axes, each cut into 2^p quadratics to within a quarter of a pixel
/// (`SkConic::computeQuadPOW2`), each of those drawn as 2^s lines
/// (`SkQuadraticEdge`'s `diff_to_shift`) - a little outside the circle
/// between its axes, as Chrome's dots are.
fn addDot(vb: anytype, path: *vector.Path, x: f32, y: f32, size: f32, ox: f32, oy: f32) void {
    if (size <= 0) return;
    const h = size / 2;
    if (size < 3) {
        vb.AddRect(path, &.{ .x = x - h - ox, .y = y - h - oy, .width = size, .height = size }, 0, 0);
        return;
    }
    const cx = x - ox;
    const cy = y - oy;
    const w: f32 = std.math.sqrt1_2;
    // A quarter's distance from its quadratic: |P0 - 2 P1 + P2| is h√2.
    const k = @abs((w - 1) / (4 * (2 + (w - 1))));
    var err = k * h * std.math.sqrt2;
    var pow2: u3 = 0;
    while (pow2 < 5 and err > 0.25) : (pow2 += 1) err *= 0.25;
    // Clockwise from the right, as an oval's path.
    const axes = [5][2]f32{ .{ cx + h, cy }, .{ cx, cy + h }, .{ cx - h, cy }, .{ cx, cy - h }, .{ cx + h, cy } };
    const corners = [4][2]f32{ .{ cx + h, cy + h }, .{ cx - h, cy + h }, .{ cx - h, cy - h }, .{ cx + h, cy - h } };
    vb.MoveTo(path, axes[0][0], axes[0][1]);
    for (0..4) |q| {
        var conics: [32]Conic = undefined;
        conics[0] = .{ .p = .{ axes[q], corners[q], axes[q + 1] }, .w = w };
        var n: usize = 1;
        for (0..pow2) |_| {
            var i = n;
            while (i > 0) {
                i -= 1;
                const halves = conics[i].chop();
                conics[2 * i] = halves[0];
                conics[2 * i + 1] = halves[1];
            }
            n *= 2;
        }
        for (conics[0..n]) |c| {
            var points: [66][2]f32 = undefined;
            for (quadPoints(c.p, &points)) |pt| vb.LineTo(path, pt[0], pt[1]);
        }
    }
    vb.ClosePath(path);
}

/// A conic as Skia keeps one: its points and weight.
const Conic = struct {
    p: [3][2]f32,
    w: f32,

    /// Cut in two at its middle (`SkConic::chop`).
    fn chop(c: Conic) [2]Conic {
        const scale = 1 / (1 + c.w);
        var a: [2]f32 = undefined;
        var b: [2]f32 = undefined;
        var m: [2]f32 = undefined;
        for (0..2) |i| {
            const wp = c.w * c.p[1][i];
            a[i] = (c.p[0][i] + wp) * scale;
            b[i] = (wp + c.p[2][i]) * scale;
            m[i] = (c.p[0][i] + 2 * wp + c.p[2][i]) * scale * 0.5;
        }
        const nw = @sqrt(0.5 + c.w * 0.5);
        return .{ .{ .p = .{ c.p[0], a, m }, .w = nw }, .{ .p = .{ m, b, c.p[2] }, .w = nw } };
    }
};

/// A quadratic's points as Skia's analytic rasteriser draws it
/// (`SkAnalyticQuadraticEdge`, its accuracy 2), in the order of `p`:
/// 2^s steps forward-differenced in 16.16 from its top - s from how far
/// its middle is from its chord (`diff_to_shift`) -, each step's end
/// down on a quarter of a pixel, on a whole one where a step falls two
/// pixels or more (its x then moved along to it), a step that falls
/// less than a 64th of a pixel joined to the next.
fn quadPoints(p: [3][2]f32, out: *[66][2]f32) [][2]f32 {
    const one: i64 = 65536;
    var v: [3][2]i64 = undefined;
    for (p, &v) |pt, *o| {
        for (0..2) |i| o[i] = @intFromFloat(std.math.clamp(pt[i] * 256, -1e12, 1e12));
    }
    const up = v[0][1] > v[2][1];
    if (up) std.mem.swap([2]i64, &v[0], &v[2]);
    if ((v[0][1] + 32) >> 6 == (v[2][1] + 32) >> 6) {
        out[0] = p[0];
        out[1] = p[2];
        return out[0..2];
    }
    const ddx = ((v[1][0] << 1) - v[0][0] - v[2][0]) >> 2;
    const ddy = ((v[1][1] << 1) - v[0][1] - v[2][1]) >> 2;
    const adx = @abs(ddx);
    const ady = @abs(ddy);
    const dist: u64 = ((if (adx > ady) adx + (ady >> 1) else ady + (adx >> 1)) + 16) >> 5;
    var shift: u6 = @intCast((64 - @clz(dist)) >> 1);
    if (shift == 0) shift = 1 else if (shift > 6) shift = 6;
    const cs = shift - 1;
    var q: [2]i64 = undefined;
    var d: [2]i64 = undefined;
    var dd: [2]i64 = undefined;
    var last: [2]i64 = undefined;
    for (0..2) |i| {
        const a = (v[0][i] - v[1][i] - v[1][i] + v[2][i]) << 9;
        const b = (v[1][i] - v[0][i]) << 10;
        q[i] = (v[0][i] << 10) >> 2;
        d[i] = (b + (a >> shift)) >> 2;
        dd[i] = (a >> cs) >> 2;
        last[i] = (v[2][i] << 10) >> 2;
    }
    q[1] = snapQuarter(q[1]);
    last[1] = snapQuarter(last[1]);
    var at = q;
    var n: usize = 0;
    out[n] = .{ @as(f32, @floatFromInt(at[0])) / one, @as(f32, @floatFromInt(at[1])) / one };
    n += 1;
    var count = @as(u32, 1) << @intCast(shift);
    while (count > 0) {
        count -= 1;
        var next: [2]i64 = undefined;
        if (count > 0) {
            const nx = q[0] + (d[0] >> cs);
            const ny = q[1] + (d[1] >> cs);
            if (@abs(d[1] >> cs) >= 2 * one) {
                next[1] = @min(last[1], (ny + 0x8000) & ~@as(i64, 0xFFFF));
                const fall = (ny - at[1]) >> 10;
                next[0] = nx;
                if (fall != 0) {
                    const slope = @divTrunc(((nx - at[0]) >> 10) << 16, fall);
                    next[0] = nx - ((slope * (ny - next[1])) >> 16);
                }
            } else {
                next = .{ nx, @min(last[1], snapQuarter(ny)) };
            }
            q = .{ nx, ny };
            d[0] += dd[0];
            d[1] += dd[1];
            if ((next[1] - at[1]) >> 10 == 0) continue;
        } else next = last;
        at = next;
        out[n] = .{ @as(f32, @floatFromInt(at[0])) / one, @as(f32, @floatFromInt(at[1])) / one };
        n += 1;
    }
    if (up) std.mem.reverse([2]f32, out[0..n]);
    return out[0..n];
}

/// A 16.16 y on the nearest quarter of a pixel (Skia's `SnapY`).
fn snapQuarter(y: i64) i64 {
    return ((y + (65536 >> 3)) >> 14) << 14;
}

/// A rule of dashes or dots (`Line`) - a table's collapsed border, a
/// column rule - on a canvas whose pen (0, 0) is the page's pixel (`ox`,
/// `oy`): as Blink draws one (its `DrawBoxSide`, since 1.55), on whole
/// pixels.
pub fn drawLine(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, l: Line, ox: f32, oy: f32) void {
    if (l.length <= 0 or l.width <= 0) return;
    const x1 = wholeOf(l.x);
    const y1 = wholeOf(l.y);
    const x2 = wholeOf(l.x + (if (l.down) l.width else l.length));
    const y2 = wholeOf(l.y + (if (l.down) l.length else l.width));
    dashedSide(vb, canvas, path, x1, y1, x2, y2, l.down, l.colour, l.stroke, ox, oy);
}

/// A text decoration's dotted, dashed or wavy line (`DecoLine`) on a
/// canvas whose pen (0, 0) is the page's pixel (`ox`, `oy`), as Blink
/// draws one (`DecorationLinePainter::Paint`): dotted and dashed as a
/// line stroked along the pixel row of the rectangle's middle - half a
/// pixel down where its thickness rounds to an odd number of pixels -
/// from its left to its right, both cut to whole pixels, as wide as the
/// thickness and dashed as `StyledStrokeData` dashes it (`dashesOf` at
/// the rounded thickness): square dashes for dots up to 3 pixels, else
/// round dots, the line's ends moved in by half a dot; wavy as a ribbon
/// of cubic curves one per wavelength - `1 + 2 round(2t + 0.5)` pixels,
/// its control points `0.5 + round(3t + 0.5)` off the middle line, for
/// a thickness t of a pixel at least -, the middle line half a pixel
/// below the rectangle's top, as thick as the line, the pattern begun on
/// the whole pixel the rectangle's left less `shift` rounds to, cut to
/// the rectangle's length.
pub fn drawDeco(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, d: DecoLine, ox: f32, oy: f32) void {
    if (!(d.length > 0) or !(d.thickness > 0) or d.colour >> 24 == 0) return;
    const paint_ = vector.Paint{ .colour = colourOf(d.colour) };
    // The line's frame on the page: across, or turned about the item's
    // corner.
    const m: vector.Matrix = switch (d.turn) {
        1 => .{ .a = 0, .b = 1, .c = -1, .d = 0, .e = -ox, .f = -oy },
        2 => .{ .a = 0, .b = -1, .c = 1, .d = 0, .e = -ox, .f = -oy },
        else => .{ .e = -ox, .f = -oy },
    };
    vb.ClearPath(path);
    switch (d.style) {
        .dotted, .dashed => {
            const t = @round(d.thickness);
            const ti: i32 = @intFromFloat(t);
            const mid = @floor(d.y + @max(d.thickness / 2, 0.5));
            // Down to whole pixels - a turned frame's coordinates may be
            // less than 0.
            const sx = @floor(d.x);
            const ex = @floor(d.x + d.length);
            const length = ex - sx;
            if (!(length > 0)) return;
            const y = mid + (if (@mod(ti, 2) == 1) @as(f32, 0.5) else 0);
            var a1 = sx;
            var a2 = ex;
            const dashed = d.style == .dashed or t <= 3;
            if (!dashed) {
                a1 += t / 2;
                a2 -= t / 2;
            }
            const k: Stroke = if (d.style == .dashed) .dashed else .dotted;
            const dash = dashesOf(k, @intFromFloat(length), @max(ti, 1));
            const h = d.thickness / 2;
            if (dash.whole) {
                if (a2 > a1) vb.AddRect(path, &.{ .x = a1, .y = y - h, .width = a2 - a1, .height = d.thickness }, 0, 0);
            } else {
                const run = a2 - a1;
                var at: f32 = 0;
                var on = true;
                var count: usize = 0;
                while (at < run and count < 100_000) : (count += 1) {
                    if (on) {
                        if (dash.round) {
                            addDot(vb, path, a1 + at, y, d.thickness, 0, 0);
                        } else {
                            const to = @min(run, at + dash.on);
                            if (to > at) vb.AddRect(path, &.{ .x = a1 + at, .y = y - h, .width = to - at, .height = d.thickness }, 0, 0);
                        }
                    }
                    at += if (on) dash.on else dash.off;
                    on = !on;
                }
            }
            _ = vb.FillPath(canvas, path, &m, &paint_, vector.RULE_NONZERO);
        },
        .wavy => {
            const t = @max(1, d.thickness);
            const wavelength = 1 + 2 * @round(2 * t + 0.5);
            const cp = 0.5 + @round(3 * t + 0.5);
            // The pattern's start: on a whole pixel, as Blink lays its
            // tile down.
            const origin = @round(d.x - @mod(d.shift, wavelength));
            const y = @round(d.y) + 0.5;
            const x0 = @floor(d.x + 0.5);
            const x1 = @floor(d.x + d.length + 0.5);
            if (!(x1 > x0)) return;
            // Cut to the rectangle's length.
            vb.AddRect(path, &.{ .x = x0, .y = y - cp - t - 1, .width = x1 - x0, .height = 2 * (cp + t + 1) }, 0, 0);
            if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, &m, vector.RULE_NONZERO))) return;
            defer vb.PopClip(canvas);
            vb.ClearPath(path);
            var x = origin - wavelength * @ceil((origin - x0) / wavelength + 1);
            vb.MoveTo(path, x, y);
            var count: usize = 0;
            while (x < x1 + wavelength and count < 100_000) : (count += 1) {
                vb.CubicTo(path, x + wavelength * 0.5, y + cp, x + wavelength * 0.5, y - cp, x + wavelength, y);
                x += wavelength;
            }
            _ = vb.StrokePath(canvas, path, &m, &paint_, &.{ .width = d.thickness, .join = vector.JOIN_MITER, .cap = vector.CAP_BUTT });
        },
    }
}

/// A decoration's line (`drawDeco`) within its pieces (`DecoLine.pieces`),
/// where it is cut for the ink of its text: drawn whole within each, as
/// Blink clips the line it draws once.
fn drawDecoPieces(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, d: DecoLine, ox: f32, oy: f32) void {
    if (d.pieces[1] == 0) return drawDeco(vb, canvas, path, d, ox, oy);
    const pieces = store.piecesOf(d.pieces);
    if (pieces.len == 0) return;
    // Across the whole line: farther than any canvas reaches.
    const far = 1 << 14;
    vb.ClearPath(path);
    for (pieces) |piece| {
        const from = @as(f32, @floatFromInt(piece[0])) / 64;
        const length = @as(f32, @floatFromInt(piece[1] - piece[0])) / 64;
        if (!(length > 0)) continue;
        if (d.turn != 0)
            vb.AddRect(path, &.{ .x = -far, .y = from, .width = 2 * far, .height = length }, 0, 0)
        else
            vb.AddRect(path, &.{ .x = from, .y = -far, .width = length, .height = 2 * far }, 0, 0);
    }
    if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, &.{ .e = -ox, .f = -oy }, vector.RULE_NONZERO))) return;
    defer vb.PopClip(canvas);
    drawDeco(vb, canvas, path, d, ox, oy);
}

fn wholeOf(v: f32) i32 {
    return @intFromFloat(std.math.clamp(@round(v), -1e6, 1e6));
}

/// A side of a square border - or a rule - in dashes or dots as Blink
/// draws one (`DrawDashedOrDottedBoxSide`, since 1.55): a line along
/// the middle of the square x1..x2, y1..y2 - down it for `down` - from
/// its one end to its other, stroked as wide as the square is thick
/// and dashed as Skia dashes it (`dashesOf`). Dots of up to 3 pixels
/// are square dashes, a whole one at each end (`enforceDots`); wider
/// ones round, their middles from half a dot in from each end. A line
/// too short for its dashes is whole.
fn dashedSide(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, x1: i32, y1: i32, x2: i32, y2: i32, down: bool, pen: Pen, k: Stroke, ox: f32, oy: f32) void {
    const w = if (down) x2 - x1 else y2 - y1;
    const length = if (down) y2 - y1 else x2 - x1;
    if (w <= 0 or length <= 0) return;
    const start = if (down) y1 else x1;
    // Its middle across, on a whole pixel: half a pixel on for an odd
    // width.
    const mid = (if (down) x1 else y1) + @divTrunc(w, 2);
    const wf: f32 = @floatFromInt(w);
    const top = @as(f32, @floatFromInt(mid)) + (if (@mod(w, 2) == 1) @as(f32, 0.5) else 0) - wf / 2;
    const d = dashesOf(k, length, w);
    vb.ClearPath(path);
    var a1: f32 = @floatFromInt(start);
    var a2: f32 = @floatFromInt(start + length);
    if (k == .dotted and w <= 3) {
        enforceDots(vb, path, &a1, &a2, mid, length, w, down, ox, oy);
    } else if (k == .dotted) {
        a1 += wf / 2;
        a2 -= wf / 2;
    }
    if (d.whole) {
        addAlong(vb, path, @min(a1, a2), @max(a1, a2), top, wf, down, ox, oy);
    } else {
        // Skia's dashing: from `a1` towards `a2`, an interval on, one
        // off, the last dash cut at the end.
        const run = @abs(a2 - a1);
        const dir: f32 = if (a2 < a1) -1 else 1;
        var at: f32 = 0;
        var on = true;
        var count: usize = 0;
        while (at < run and count < 1_000_000) : (count += 1) {
            if (on) {
                const from = a1 + dir * at;
                if (d.round) {
                    if (down) addDot(vb, path, top + wf / 2, from, wf, ox, oy) else addDot(vb, path, from, top + wf / 2, wf, ox, oy);
                } else if (w == 1) {
                    // A pixel wide, a hairline's dashes (Skia's
                    // `SkDrawTreatAsHairline`): found along it as a part
                    // of its length, their ends down to a 64th of a pixel.
                    const ends = [2]f32{ a1 + (a2 - a1) * (at / run), a1 + (a2 - a1) * (@min(run, at + d.on) / run) };
                    const lo = @floor(@min(ends[0], ends[1]) * 64) / 64;
                    const hi = @floor(@max(ends[0], ends[1]) * 64) / 64;
                    if (down) {
                        vb.AddRect(path, &.{ .x = top - ox, .y = lo - oy, .width = 1, .height = hi - lo }, 0, 0);
                    } else {
                        vb.AddRect(path, &.{ .x = lo - ox, .y = top - oy, .width = hi - lo, .height = 1 }, 0, 0);
                    }
                } else {
                    const to = a1 + dir * @min(run, at + d.on);
                    addAlong(vb, path, @min(from, to), @max(from, to), top, wf, down, ox, oy);
                }
            }
            at += if (on) d.on else d.off;
            on = !on;
        }
    }
    _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(pen) }, vector.RULE_NONZERO);
}

/// The square from `from` to `to` along a line - down the page for
/// `down` -, from `top` across it `thick` wide; down the page its ends
/// on the nearest quarter of a pixel, where Skia puts them as it fills
/// it (`SnapY`).
fn addAlong(vb: anytype, path: *vector.Path, from: f32, to: f32, top: f32, thick: f32, down: bool, ox: f32, oy: f32) void {
    if (!(to > from)) return;
    if (down) {
        const a = @round(from * 4) / 4;
        const b = @round(to * 4) / 4;
        if (b > a) vb.AddRect(path, &.{ .x = top - ox, .y = a - oy, .width = thick, .height = b - a }, 0, 0);
    } else {
        vb.AddRect(path, &.{ .x = from - ox, .y = top - oy, .width = to - from, .height = thick }, 0, 0);
    }
}

/// How Blink dashes a line `length` long and `w` wide in `k`
/// (`DashEffectFromStrokeStyle`): a dash and a gap - a dot of no length,
/// `round`, and the way to the next -, or the line `whole`.
const Dashes = struct { on: f32 = 0, off: f32 = 0, round: bool = false, whole: bool = false };

fn dashesOf(k: Stroke, length: i32, w: i32) Dashes {
    const len: f32 = @floatFromInt(length);
    const wf: f32 = @floatFromInt(w);
    if (k != .dashed and k != .dotted) return .{ .whole = true };
    if (k == .dashed or w <= 3) {
        // Dashes twice as long as they are wide, a width apart - three
        // times, two apart, below 3 pixels -; dots of up to 3 pixels
        // as long as wide, a width apart.
        var dash = wf;
        var gap = wf;
        if (k == .dashed) {
            dash *= if (wf >= 3) 2 else 3;
            gap *= if (wf >= 3) 1 else 2;
        }
        if (len <= dash * 2) return .{ .whole = true };
        // Two dashes made to fit.
        const two = 2 * dash + gap;
        if (len <= two) return .{ .on = dash * (len / two), .off = gap * (len / two) };
        return .{ .on = dash, .off = if (k == .dashed) bestGap(len, dash, gap) else gap };
    }
    // Round dots a width apart, near as may be.
    if (len < wf * 2) return .{ .off = wf * 2, .round = true };
    return .{ .off = bestGap(len, wf, wf) + wf - 1.0e-2, .round = true };
}

/// The gap that puts dashes `dash` long at both ends of a line `length`
/// long, nearest to `gap` (Blink's `SelectBestDashGap`).
fn bestGap(length: f32, dash: f32, gap: f32) f32 {
    const fewer = @floor((length + gap) / (dash + gap));
    const more = fewer + 1;
    const fewer_gap = if (fewer > 1) (length - fewer * dash) / (fewer - 1) else std.math.inf(f32);
    const more_gap = (length - more * dash) / (more - 1);
    return if (more_gap <= 0 or @abs(fewer_gap - gap) < @abs(more_gap - gap)) fewer_gap else more_gap;
}

/// Blink's `EnforceDotsAtEndpoints`: a line of square dots `w` (1 to 3)
/// pixels wide, `length` long - `a1` to `a2` along it, `mid` its middle
/// across -, given a whole dot at an end where its length would leave
/// a part of one or a gap there: that dot drawn - a pixel longer, or a
/// gap a pixel shorter or longer after it, as the length's remainder
/// says -, the line to dash begun after it, or ended before it.
fn enforceDots(vb: anytype, path: *vector.Path, a1: *f32, a2: *f32, mid: i32, length: i32, w: i32, down: bool, ox: f32, oy: f32) void {
    const m4 = @mod(length, 4);
    const m6 = @mod(length, 6);
    var start = false;
    var start_growth: i32 = 0;
    var start_offset: i32 = 0;
    var end = false;
    var end_growth: i32 = 0;
    if ((w == 1 and @mod(length, 2) == 0) or (w == 3 and m6 == 0)) {
        start = true;
        start_growth = 1;
        start_offset = 1;
    }
    if ((w == 2 and (m4 == 0 or m4 == 1)) or (w == 3 and (m6 == 1 or m6 == 2))) {
        start = true;
        start_offset = -1;
    }
    if ((w == 2 and m4 == 0) or (w == 3 and m6 == 1)) end = true;
    if ((w == 2 and m4 == 3) or (w == 3 and (m6 == 4 or m6 == 5))) {
        start = true;
        start_offset = 1;
    }
    if (w == 3 and m6 == 5) {
        end = true;
    } else if (w == 3 and m6 == 0) {
        end = true;
        end_growth = 1;
    }
    const top: f32 = @floatFromInt(mid - @divTrunc(w, 2));
    const wf: f32 = @floatFromInt(w);
    if (start) {
        addAlong(vb, path, a1.*, a1.* + @as(f32, @floatFromInt(w + start_growth)), top, wf, down, ox, oy);
        a1.* += @floatFromInt(2 * w + start_offset);
    }
    if (end) {
        addAlong(vb, path, a2.* - @as(f32, @floatFromInt(w + end_growth)), a2.*, top, wf, down, ox, oy);
        a2.* -= @floatFromInt(w + end_growth + 1);
    }
}

/// A side of a border, along the line half way through it: from the
/// start of the corner it begins at round to the end of the one it ends
/// at, in points no further apart than a pixel or two on the corners.
/// `start` and `end` are the corners' middles along it; `width` the
/// side's.
const Along = struct {
    points: [2 * corner_points + 2][2]f32 = undefined,
    /// Each point's way out of the box.
    normals: [2 * corner_points + 2][2]f32 = undefined,
    /// How far along each is.
    dist: [2 * corner_points + 2]f32 = undefined,
    count: usize = 0,
    start: f32 = 0,
    end: f32 = 0,
    width: f32 = 0,
    /// The border's sides' widths.
    widths: [4]f32 = .{ 0, 0, 0, 0 },

    const corner_points = 16;

    fn length(a: *const Along) f32 {
        return a.dist[a.count - 1];
    }

    /// Where the first and the last dash or dot of side `side` have
    /// their middles: on the corners' middles, or a whole one in from
    /// a corner where the side beside it has no border - as a rule
    /// begins and ends.
    fn ends(a: *const Along, stroke: Stroke, side: usize) [2]f32 {
        const d = dashOf(stroke, a.width) / 2;
        return .{
            a.start + (if (a.widths[(side + 3) % 4] == 0) d else 0),
            a.end - (if (a.widths[(side + 1) % 4] == 0) d else 0),
        };
    }

    /// Side `side` (top, right, bottom, left) of the border between
    /// `o` and `in`.
    fn of(o: Round, in: Round, side: usize) Along {
        const widths = [4]f32{ in.y - o.y, (o.x + o.width) - (in.x + in.width), (o.y + o.height) - (in.y + in.height), in.x - o.x };
        const half = [4]f32{ widths[0] / 2, widths[1] / 2, widths[2] / 2, widths[3] / 2 };
        const m = o.inner(half);
        var a = Along{ .width = widths[side], .widths = widths };
        // Corner `side` from its start to its end, then corner `side +
        // 1` likewise: each a quarter of an ellipse round its middle.
        for ([2]usize{ side, (side + 1) % 4 }, 0..) |corner, k| {
            const r = m.radii[corner];
            const cx = if (corner == 0 or corner == 3) m.x + r[0] else m.x + m.width - r[0];
            const cy = if (corner < 2) m.y + r[1] else m.y + m.height - r[1];
            const from = std.math.pi * (1 + @as(f32, @floatFromInt(corner)) / 2);
            for (0..corner_points + 1) |i| {
                const t = from + @as(f32, std.math.pi / 2.0) * @as(f32, @floatFromInt(i)) / @as(f32, corner_points);
                const cos = @cos(t);
                const sin = @sin(t);
                const p = [2]f32{ cx + r[0] * cos, cy + r[1] * sin };
                var n = if (r[0] > 0 and r[1] > 0) [2]f32{ r[1] * cos, r[0] * sin } else [2]f32{ cos, sin };
                const size = @sqrt(n[0] * n[0] + n[1] * n[1]);
                if (size > 0) n = .{ n[0] / size, n[1] / size };
                // A corner's middle; a square one's start, middle and end
                // alone, which turn its way out.
                const middle = i == corner_points / 2;
                if (r[0] == 0 and r[1] == 0 and i != 0 and !middle and i != corner_points) continue;
                const last = if (a.count > 0) a.points[a.count - 1] else p;
                const run = @sqrt((p[0] - last[0]) * (p[0] - last[0]) + (p[1] - last[1]) * (p[1] - last[1]));
                if (a.count == a.points.len) break;
                a.points[a.count] = p;
                a.normals[a.count] = n;
                a.dist[a.count] = (if (a.count > 0) a.dist[a.count - 1] else 0) + run;
                if (middle) {
                    if (k == 0) a.start = a.dist[a.count] else a.end = a.dist[a.count];
                }
                a.count += 1;
            }
        }
        return a;
    }

    const Place = struct { point: [2]f32, normal: [2]f32 };

    /// Where `s` along it is, and its way out there.
    fn at(a: *const Along, s: f32) Place {
        var i: usize = 1;
        while (i < a.count - 1 and a.dist[i] < s) i += 1;
        const s0 = a.dist[i - 1];
        const s1 = a.dist[i];
        const t = if (s1 > s0) std.math.clamp((s - s0) / (s1 - s0), 0, 1) else 0;
        const p0 = a.points[i - 1];
        const p1 = a.points[i];
        const n0 = a.normals[i - 1];
        const n1 = a.normals[i];
        var n = [2]f32{ n0[0] + (n1[0] - n0[0]) * t, n0[1] + (n1[1] - n0[1]) * t };
        const size = @sqrt(n[0] * n[0] + n[1] * n[1]);
        if (size > 0) n = .{ n[0] / size, n[1] / size };
        return .{ .point = .{ p0[0] + (p1[0] - p0[0]) * t, p0[1] + (p1[1] - p0[1]) * t }, .normal = n };
    }

    /// The part of the border from `from` to `to` along it - between its
    /// corners' middles -, as a shape reaching `reach` past its middle
    /// line on both sides.
    fn addSpan(a: *const Along, vb: anytype, path: *vector.Path, from: f32, to: f32, reach: f32, ox: f32, oy: f32) void {
        if (!(to > from)) return;
        const most = 2 * corner_points + 4;
        var outer: [most][2]f32 = undefined;
        var inner: [most][2]f32 = undefined;
        var n: usize = 0;
        const put = struct {
            fn put(o: *[most][2]f32, i: *[most][2]f32, count: *usize, place: Place, r: f32) void {
                if (count.* == o.len) return;
                o[count.*] = .{ place.point[0] + place.normal[0] * r, place.point[1] + place.normal[1] * r };
                i[count.*] = .{ place.point[0] - place.normal[0] * r, place.point[1] - place.normal[1] * r };
                count.* += 1;
            }
        }.put;
        put(&outer, &inner, &n, a.at(from), reach);
        for (0..a.count) |i| {
            if (a.dist[i] > from and a.dist[i] < to) put(&outer, &inner, &n, .{ .point = a.points[i], .normal = a.normals[i] }, reach);
        }
        put(&outer, &inner, &n, a.at(to), reach);
        vb.MoveTo(path, outer[0][0] - ox, outer[0][1] - oy);
        for (1..n) |i| vb.LineTo(path, outer[i][0] - ox, outer[i][1] - oy);
        var i = n;
        while (i > 0) {
            i -= 1;
            vb.LineTo(path, inner[i][0] - ox, inner[i][1] - oy);
        }
        vb.ClosePath(path);
    }
};

/// From `from` through `to` and as far again.
fn extend(from: [2]f32, to: [2]f32) [2]f32 {
    return .{ to[0] + (to[0] - from[0]) * 2, to[1] + (to[1] - from[1]) * 2 };
}

// --- shadows ----------------------------------------------------------------------------

/// How far a shadow's blur reaches past its shape, in pixels.
pub fn blurReach(blur: f32) f32 {
    return @ceil(blur * 1.5);
}

/// How far round a piece of an effect - what a tile, or the part of a
/// window drawn again, holds of it - it is drawn on its layer, in whole
/// pixels: as far as its blur reaches, so that what the blur brings in
/// from beyond the piece is there; 0 for one not blurred (since 1.73 -
/// a shadow drawn in two tiles was lighter at the second's edge).
pub fn blurBeyond(e: Effect) i32 {
    const blur: f32 = switch (e) {
        .shadow => |s| s.blur,
        .shaped => |sh| sh.blur,
        else => 0,
    };
    if (!(blur > 0)) return 0;
    return @intFromFloat(@min(blurReach(blur) + 1, 4096));
}

/// A shadow drawn on a canvas `width` by `height` pens whose pen (0, 0)
/// is the page's pixel (`ox`, `oy`).
pub fn drawShadow(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, s: Shadow, ox: f32, oy: f32, width: u32, height: u32) void {
    const all = vector.Rect{ .x = 0, .y = 0, .width = @floatFromInt(width), .height = @floatFromInt(height) };
    // Where it is seen: outside the box, or inside it.
    vb.ClearPath(path);
    if (!s.inset) vb.AddRect(path, &all, 0, 0);
    addRound(vb, path, s.box, ox, oy);
    if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, null, vector.RULE_EVENODD))) return;
    defer vb.PopClip(canvas);
    const blurred = s.blur > 0 and layerPushed(vb, canvas, vb.PushLayer(canvas, 1));
    vb.ClearPath(path);
    if (s.inset) {
        // Everything but the box shrunk by the spread, moved.
        const far = blurReach(s.blur) + @abs(s.x) + @abs(s.y) + 2;
        vb.AddRect(path, &.{ .x = -far, .y = -far, .width = all.width + 2 * far, .height = all.height + 2 * far }, 0, 0);
        addRound(vb, path, s.box.spread(-s.spread).moved(s.x, s.y), ox, oy);
    } else addRound(vb, path, s.box.spread(s.spread).moved(s.x, s.y), ox, oy);
    _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(s.colour) }, vector.RULE_EVENODD);
    if (blurred) {
        _ = vb.BlurLayer(canvas, s.blur / 2, s.blur / 2);
        vb.PopLayer(canvas);
    }
}

/// `source`, `width` by `height` pens, drawn onto `canvas` (as large,
/// cleared) blurred by a Gaussian of deviation `deviation`.
pub fn drawBlurred(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, source: [*]const Pen, width: u32, height: u32, deviation: f32) void {
    const w: f32 = @floatFromInt(width);
    const h: f32 = @floatFromInt(height);
    const layered = layerPushed(vb, canvas, vb.PushLayer(canvas, 1));
    vb.ClearPath(path);
    vb.AddRect(path, &.{ .x = 0, .y = 0, .width = w, .height = h }, 0, 0);
    const paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .image = source,
        .image_width = width,
        .image_height = height,
        .image_bytes_per_row = width * 4,
    };
    _ = vb.FillPath(canvas, path, null, &paint, vector.RULE_NONZERO);
    if (layered) {
        if (deviation > 0) _ = vb.BlurLayer(canvas, deviation, deviation);
        vb.PopLayer(canvas);
    }
}

// --- groups -------------------------------------------------------------------------------

/// Whether a group is drawn as if it were none: it has nothing of its
/// own to do (`isBare`), and on a page that blends or filters what is
/// under a box (`backdrops`) holds nothing that does (`Group.isolates`)
/// - what it would keep to itself.
pub fn drawnBare(g: Group, backdrops: bool) bool {
    return isBare(g) and (!backdrops or !g.isolates);
}

/// How far a group drawn as it comes moves what it holds, in whole
/// pixels: one drawn as if it were none (`drawnBare`), (0, 0), or one a
/// 2D translate by whole pixels alone moves - opaque, cut by nothing,
/// filtering nothing, blended normally, drawn at the page's scale and
/// not moving apart (`moving`) -, what it holds drawn straight on what
/// it is in, that much along, as Chrome draws a box a 2D transform alone
/// moves, which is not composited: no layer whose pens round twice where
/// its glyphs overlap (since html.library 1.72). Null where it is drawn
/// on a layer of its own.
pub fn drawnStraight(g: Group, backdrops: bool) ?[2]i32 {
    if (drawnBare(g, backdrops)) return .{ 0, 0 };
    if (g.moving or g.raster != 1 or (backdrops and g.isolates)) return null;
    const m = g.matrix orelse return null;
    var unmoved = g;
    unmoved.matrix = null;
    if (!isBare(unmoved)) return null;
    const near = 1.0 / 4096.0;
    if (@abs(m.b) > near or @abs(m.c) > near or @abs(m.a - 1) > near or @abs(m.d - 1) > near) return null;
    if (@abs(m.e - @round(m.e)) > 1.0 / 256.0 or @abs(m.f - @round(m.f)) > 1.0 / 256.0) return null;
    if (@abs(m.e) > 1 << 24 or @abs(m.f) > 1 << 24) return null;
    return .{ @intFromFloat(@round(m.e)), @intFromFloat(@round(m.f)) };
}

/// Whether a group has nothing of its own to do to what it holds: one
/// isolated (`isolation: isolate`), or a backdrop's root (`will-change`),
/// that is all. Where nothing in it blends or filters what is under it
/// (`drawnBare`), it is drawn as if it were none.
pub fn isBare(g: Group) bool {
    return g.opacity >= 1 and g.matrix == null and g.seen == null and !g.turned_away and g.space == 0 and g.clip == null and g.filters[1] == 0 and
        g.blend == vector.BLEND_NORMAL and g.backdrop[1] == 0 and g.shape == null and
        g.clip_path == null and g.masks[1] == 0;
}

/// Whether a group's pens go down as they are, cut at most to its
/// rounded box (`Group.clip`): opaque, not moved, blended normally, no
/// clip path or mask. What its rounded box holds of whole pixels is
/// then laid down from its layer itself, and only its edges and
/// corners are drawn through a canvas (`drawGroup`).
pub fn laidAsItIs(g: Group) bool {
    return g.opacity >= 1 and g.matrix == null and g.seen == null and !g.turned_away and g.space == 0 and g.blend == vector.BLEND_NORMAL and
        g.clip_path == null and g.masks[1] == 0;
}

/// Where the pen (0, 0) of a group's layer - drawn at its scale
/// (`Group.raster`), that pen at (`sx`, `sy`) of its pixels - lands from
/// its corner where its pens go down as they are under its transform:
/// moved by whole pixels and scaled as the layer was drawn, opaque,
/// blended normally and cut by nothing; null where they do not (since
/// html.library 1.62).
pub fn laidWhole(g: Group, sx: f32, sy: f32) ?[2]i32 {
    if (g.opacity < 1 or g.seen != null or g.turned_away or g.space != 0 or g.blend != vector.BLEND_NORMAL or
        g.clip != null or g.clip_path != null or g.masks[1] != 0) return null;
    const m = g.matrix orelse vector.Matrix{};
    const k = 1 / g.raster;
    const near = 1.0 / 4096.0;
    if (@abs(m.b) > near or @abs(m.c) > near or @abs(m.a * k - 1) > near or @abs(m.d * k - 1) > near) return null;
    const tx = m.a * sx + m.e;
    const ty = m.d * sy + m.f;
    if (@abs(tx - @round(tx)) > 1.0 / 256.0 or @abs(ty - @round(ty)) > 1.0 / 256.0) return null;
    if (@abs(tx) > 1 << 24 or @abs(ty) > 1 << 24) return null;
    return .{ @intFromFloat(@round(tx)), @intFromFloat(@round(ty)) };
}

/// The pieces of `dest` - a span of a group from its corner - where its
/// pens go down as they are (`laidAsItIs`): those its rounded box `clip`
/// holds whole, in `whole`; those along its edges and in its corners,
/// which a canvas cuts to it, in `edges`. Their counts.
pub const Pieces = struct {
    whole: [3]Span = undefined,
    whole_count: usize = 0,
    edges: [8]Span = undefined,
    edge_count: usize = 0,

    pub fn of(clip: ?Round, dest: Span) Pieces {
        var p = Pieces{};
        const c = clip orelse {
            p.whole[0] = dest;
            p.whole_count = 1;
            return p;
        };
        // What the box touches at all; nothing beyond it shows.
        const o = Span{
            @max(dest[0], floorOf(c.x)),
            @max(dest[1], floorOf(c.y)),
            @min(dest[2], ceilOf(c.x + c.width)),
            @min(dest[3], ceilOf(c.y + c.height)),
        };
        if (o[2] <= o[0] or o[3] <= o[1]) return p;
        const r = if (c.isSquare()) square else c.radii;
        // The rows of its top corners, between them, and of its bottom
        // corners: from each, the columns it holds whole.
        const top_rows = @max(r[0][1], r[1][1]);
        const bottom_rows = @max(r[2][1], r[3][1]);
        const ys = [4]i32{ ceilOf(c.y), ceilOf(c.y + top_rows), floorOf(c.y + c.height - bottom_rows), floorOf(c.y + c.height) };
        if (ys[1] > ys[2] or ys[0] > ys[3]) {
            p.edges[0] = o;
            p.edge_count = 1;
            return p;
        }
        const xs = [3][2]i32{
            .{ ceilOf(c.x + r[0][0]), floorOf(c.x + c.width - r[1][0]) },
            .{ ceilOf(c.x), floorOf(c.x + c.width) },
            .{ ceilOf(c.x + r[3][0]), floorOf(c.x + c.width - r[2][0]) },
        };
        // Above the top's whole rows, and below the bottom's: all edge.
        p.edge(.{ o[0], o[1], o[2], @min(o[3], ys[0]) });
        for (0..3) |band| {
            const top = std.math.clamp(ys[band], o[1], o[3]);
            const bottom = std.math.clamp(ys[band + 1], o[1], o[3]);
            if (bottom <= top) continue;
            const left = std.math.clamp(xs[band][0], o[0], o[2]);
            const right = std.math.clamp(xs[band][1], o[0], o[2]);
            if (right <= left) {
                p.edge(.{ o[0], top, o[2], bottom });
                continue;
            }
            p.whole[p.whole_count] = .{ left, top, right, bottom };
            p.whole_count += 1;
            p.edge(.{ o[0], top, left, bottom });
            p.edge(.{ right, top, o[2], bottom });
        }
        p.edge(.{ o[0], @max(o[1], ys[3]), o[2], o[3] });
        return p;
    }

    fn edge(p: *Pieces, s: Span) void {
        if (s[2] <= s[0] or s[3] <= s[1]) return;
        p.edges[p.edge_count] = s;
        p.edge_count += 1;
    }

    fn floorOf(v: f32) i32 {
        return @intFromFloat(std.math.clamp(@floor(v), -(1 << 24), 1 << 24));
    }

    fn ceilOf(v: f32) i32 {
        return @intFromFloat(std.math.clamp(@ceil(v), -(1 << 24), 1 << 24));
    }
};

/// A group's pens - `width` by `height`, `bytes_per_row` from one row
/// to the next, their (0, 0) at (`sx`, `sy`) from the group's corner,
/// in its pixels, each pen `1 / g.raster` of them (`Group.raster`) -
/// laid onto `canvas`, whose (0, 0) is at (`ox`, `oy`) from it: cut to
/// its rounded box, transformed, as opaque as it says, in its blend
/// mode - `canvas` holding what is under it, for one other than
/// normal.
pub fn drawGroup(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, images: anytype, source: [*]const Pen, width: u32, height: u32, bytes_per_row: u32, sx: f32, sy: f32, g: Group, ox: f32, oy: f32) void {
    if (g.turned_away) return;
    if (g.seen) |p| return drawSeen(vb, canvas, path, source, width, height, bytes_per_row, sx, sy, g, p, ox, oy);
    const to_canvas = vector.Matrix.translate(-ox, -oy).then(g.matrix orelse vector.Matrix{});
    var clipped = false;
    if (g.clip) |c| {
        vb.ClearPath(path);
        addRound(vb, path, c, 0, 0);
        clipped = clipPushed(vb, canvas, vb.PushClip(canvas, path, &to_canvas, vector.RULE_NONZERO));
    }
    defer if (clipped) vb.PopClip(canvas);
    var cut = false;
    // An SVG clip whose shapes vector.library cannot move (one before
    // 1.11) clips nothing, as before html.library 1.79 - not all of it.
    if (g.clip_path) |c| if (c.drawable(vb, store)) {
        vb.ClearPath(path);
        c.add(vb, path, store);
        const m = c.matrix(to_canvas);
        cut = clipPushed(vb, canvas, vb.PushClip(canvas, path, &m, if (c.evenodd) vector.RULE_EVENODD else vector.RULE_NONZERO));
    };
    defer if (cut) vb.PopClip(canvas);
    const masked = g.masks[1] > 0 and drawMask(vb, canvas, path, store, images, g, to_canvas, .{ sx, sy, @floatFromInt(width), @floatFromInt(height) });
    defer if (masked) vb.PopClip(canvas);
    // Blended with what `canvas` holds of what is under it.
    const blended = g.blend != vector.BLEND_NORMAL and layerPushed(vb, canvas, vb.PushBlendLayer(canvas, 1, g.blend));
    defer if (blended) vb.PopLayer(canvas);
    // Made larger: read where it drew alone, its edges kept - what is
    // clear round it is not mixed into them (since html.library 1.21).
    // A pen of a layer drawn at a scale is that much less of the group's
    // pixel (1.62).
    const k = 1 / g.raster;
    const r2 = g.raster * g.raster * 1.0001;
    var pens = source;
    var w = width;
    var h = height;
    var x0 = sx;
    var y0 = sy;
    if (g.matrix) |m| if (m.a * m.a + m.b * m.b > r2 or m.c * m.c + m.d * m.d > r2) {
        const at = inkedSpan(source, width, height, bytes_per_row / 4) orelse return;
        pens = source + @as(usize, @intCast(at[1])) * (bytes_per_row / 4) + @as(usize, @intCast(at[0]));
        w = @intCast(at[2] - at[0]);
        h = @intCast(at[3] - at[1]);
        x0 = sx + @as(f32, @floatFromInt(at[0])) * k;
        y0 = sy + @as(f32, @floatFromInt(at[1])) * k;
    };
    vb.ClearPath(path);
    vb.AddRect(path, &.{ .x = x0, .y = y0, .width = @as(f32, @floatFromInt(w)) * k, .height = @as(f32, @floatFromInt(h)) * k }, 0, 0);
    const paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .opacity = g.opacity,
        .image = pens,
        .image_width = w,
        .image_height = h,
        .image_bytes_per_row = bytes_per_row,
        .matrix = if (k == 1) vector.Matrix.translate(x0, y0) else vector.Matrix.translate(x0, y0).then(vector.Matrix.scale(k, k)),
    };
    _ = vb.FillPath(canvas, path, &to_canvas, &paint, vector.RULE_NONZERO);
}

/// A group whose plane has depth (`Group.seen`) laid onto `canvas`: its
/// pixels painted where they are seen (vector.library 1.7's
/// `PAINTF_PROJECTIVE`), within what of their rectangle is in front of
/// the eye; cut to its rounded box as that is seen - its corners as
/// lines, 8 to a corner -, as opaque as it says, in its blend mode. Its
/// clip path and its mask are not drawn (not yet).
fn drawSeen(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, source: [*]const Pen, width: u32, height: u32, bytes_per_row: u32, sx: f32, sy: f32, g: Group, p: vector.Projective, ox: f32, oy: f32) void {
    const to_canvas = vector.Matrix.translate(-ox, -oy);
    var clipped = false;
    if (g.clip) |c| clip: {
        var corners: [36][2]f32 = undefined;
        const n = roundPoints(c, &corners);
        if (n < 3) break :clip;
        vb.ClearPath(path);
        for (corners[0..n], 0..) |q, i| {
            const at = p.apply(.{ .x = q[0], .y = q[1] }) orelse break :clip;
            if (i == 0) vb.MoveTo(path, at.x, at.y) else vb.LineTo(path, at.x, at.y);
        }
        vb.ClosePath(path);
        clipped = clipPushed(vb, canvas, vb.PushClip(canvas, path, &to_canvas, vector.RULE_NONZERO));
    }
    defer if (clipped) vb.PopClip(canvas);
    const blended = g.blend != vector.BLEND_NORMAL and layerPushed(vb, canvas, vb.PushBlendLayer(canvas, 1, g.blend));
    defer if (blended) vb.PopLayer(canvas);
    // Read where it drew alone, its edges kept: made larger, what is
    // clear round it is not mixed into them. A pen of a layer drawn at a
    // scale is that much less of the group's pixel (1.62).
    const at = inkedSpan(source, width, height, bytes_per_row / 4) orelse return;
    const pens = source + @as(usize, @intCast(at[1])) * (bytes_per_row / 4) + @as(usize, @intCast(at[0]));
    const w: u32 = @intCast(at[2] - at[0]);
    const h: u32 = @intCast(at[3] - at[1]);
    const k = 1 / g.raster;
    const x0 = sx + @as(f32, @floatFromInt(at[0])) * k;
    const y0 = sy + @as(f32, @floatFromInt(at[1])) * k;
    const placed = if (k == 1) vector.Matrix.translate(x0, y0) else vector.Matrix.translate(x0, y0).then(vector.Matrix.scale(k, k));
    var seen: [8][2]f64 = undefined;
    const n = space_mod.seenFlat(p, x0, y0, @as(f32, @floatFromInt(w)) * k, @as(f32, @floatFromInt(h)) * k, &seen);
    if (n < 3) return;
    vb.ClearPath(path);
    for (seen[0..n], 0..) |q, i| {
        const x: f32 = @floatCast(q[0]);
        const y: f32 = @floatCast(q[1]);
        if (i == 0) vb.MoveTo(path, x, y) else vb.LineTo(path, x, y);
    }
    vb.ClosePath(path);
    const paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .opacity = g.opacity,
        .image = pens,
        .image_width = w,
        .image_height = h,
        .image_bytes_per_row = bytes_per_row,
        .matrix = placed,
        .flags = vector.PAINTF_PROJECTIVE,
        .projective = p.then(vector.Projective.fromMatrix(placed)),
    };
    _ = vb.FillPath(canvas, path, &to_canvas, &paint, vector.RULE_NONZERO);
}

/// The 3D rendering contexts a drawing has open (CSS Transforms 2, since
/// html.library 1.21), and their planes, each drawn on a `Layer` of the
/// drawing's: each box of a context - the box that holds it, and those
/// in it that turn, keep depth or hide their backs - drawn unturned on a
/// layer of its own, its transform from the context's corner kept; at the
/// context's end each plane is seen through it, cut where it is behind
/// the eye, those turned away with `backface-visibility: hidden` left
/// out, and all of them put in order back to front - cut where they
/// cross (`space.order`) -, for the drawing to lay down piece by piece
/// (`drawPiece`) where the context's box is. DrawPage's and htmlcompare's.
pub fn Depth(comptime Layer: type) type {
    return struct {
        const D = @This();

        memory: Memory,
        ctx: List(Ctx) = .{},
        planes: List(Plane) = .{},
        points: List([3]f64) = .{},
        seen: List(space_mod.Plane) = .{},
        order: space_mod.Order = .{},
        /// How many pieces each plane was cut in, by its place from the
        /// context's first.
        cuts: List(u32) = .{},

        const Ctx = struct {
            /// Its place among the drawing's groups open.
            open: usize,
            /// Its transform from the context's corner.
            m: space_mod.Mat4,
            left: i32,
            top: i32,
            root: bool,
            hidden_back: bool,
            /// Its plane in `planes`, taken when it opens so that the
            /// planes are in the order the page paints them.
            plane: usize,
        };

        pub const Plane = struct {
            layer: ?Layer = null,
            /// What its layer holds, from its box's corner.
            source: Span = .{ 0, 0, 0, 0 },
            /// Where it drew on it, from its box's corner: the polygon it
            /// is seen as, so that what is clear on it cuts no other.
            shape: Span = .{ 0, 0, 0, 0 },
            m: space_mod.Mat4 = .{},
            effect: u32 = 0,
            shown: bool = false,

            /// Its pens where it drew, of `pens`, its layer's, `stride`
            /// apart, and where they are from its box's corner: what
            /// `drawPiece` reads.
            pub fn drawn(pl: *const Plane, pens: [*]const Pen, stride: u32) struct { pens: [*]const Pen, width: u32, height: u32, x: f32, y: f32 } {
                const dx: usize = @intCast(pl.shape[0] - pl.source[0]);
                const dy: usize = @intCast(pl.shape[1] - pl.source[1]);
                return .{ .pens = pens + dy * stride + dx, .width = @intCast(pl.shape[2] - pl.shape[0]), .height = @intCast(pl.shape[3] - pl.shape[1]), .x = @floatFromInt(pl.shape[0]), .y = @floatFromInt(pl.shape[1]) };
            }
        };

        /// A piece of a plane to lay down: `points` its polygon, `dest`
        /// the pixels it covers, both from the context's corner; `split`
        /// one of several pieces of its plane.
        pub const Piece = struct {
            plane: *const Plane,
            points: []const [3]f64,
            dest: Span,
            split: bool,
        };

        /// A group of a context opened, at `at` among the drawing's
        /// groups open, its corner at the page's (`left`, `top`). Where
        /// there is no room, none: drawn as a group of its own.
        pub fn open(d: *D, at: usize, sp: Space, left: i32, top: i32) void {
            const own = space_mod.Mat4{ .m = sp.m };
            var c = Ctx{ .open = at, .m = own, .left = left, .top = top, .root = sp.root, .hidden_back = sp.hidden_back, .plane = d.planes.len };
            if (!sp.root and d.ctx.len > 0) {
                // Its transform from the context's corner: the one of the
                // box it is in, from where its box is.
                const up = d.ctx.items()[d.ctx.len - 1];
                c.m = up.m.then(space_mod.Mat4.translate(@floatFromInt(left - up.left), @floatFromInt(top - up.top), 0)).then(own);
            }
            d.planes.append(d.memory, .{}) catch return;
            d.ctx.append(d.memory, c) catch {
                d.planes.len -= 1;
                return;
            };
        }

        /// Whether a context is open, for a plane that opens.
        pub fn any(d: *const D) bool {
            return d.ctx.len > 0;
        }

        /// Whether the group closing, at `at` among those open, is of a
        /// context.
        pub fn isOpen(d: *const D, at: usize) bool {
            return d.ctx.len > 0 and d.ctx.items()[d.ctx.len - 1].open == at;
        }

        /// The group of a context closed, `layer` drawn - where on it,
        /// `inked` (`inkedSpan`), from its corner -: kept. Where it holds
        /// the context, the first of its planes: the drawing lays them
        /// down (`arrange`, `pieceAt`) and gives their layers back
        /// (`planesFrom`, `drop`).
        pub fn close(d: *D, layer: Layer, source: Span, effect: u32, inked: ?Span) ?usize {
            const c = d.ctx.items()[d.ctx.len - 1];
            d.ctx.len -= 1;
            const at = inked orelse Span{ 0, 0, 0, 0 };
            const shape = Span{ source[0] + at[0], source[1] + at[1], source[0] + at[2], source[1] + at[3] };
            d.planes.items()[c.plane] = .{ .layer = layer, .source = source, .shape = shape, .m = c.m, .effect = effect, .shown = inked != null and !(c.hidden_back and c.m.backFacing()) };
            return if (c.root) c.plane else null;
        }

        /// The planes of a context from `first` on - the context's own
        /// first - seen and put in order; false where there was no room.
        pub fn arrange(d: *D, first: usize) bool {
            d.points.len = 0;
            d.seen.len = 0;
            const planes = d.planes.items()[first..];
            const count = @min(planes.len, most_planes);
            // Each plane as it is seen: where its points start, how many.
            var ranges: [most_planes][2]u32 = undefined;
            for (planes[0..count], 0..) |pl, i| {
                ranges[i] = .{ @intCast(d.points.len), 0 };
                if (pl.layer == null or !pl.shown) continue;
                var corners: [8][3]f64 = undefined;
                const s = pl.shape;
                const n = space_mod.seen(pl.m, @floatFromInt(s[0]), @floatFromInt(s[1]), @floatFromInt(s[2] - s[0]), @floatFromInt(s[3] - s[1]), &corners);
                for (corners[0..n]) |q| d.points.append(d.memory, q) catch return false;
                ranges[i][1] = @intCast(n);
            }
            for (ranges[0..count], 0..) |r, i| {
                if (r[1] < 3) continue;
                d.seen.append(d.memory, .{ .points = d.points.items()[r[0]..][0..r[1]], .index = @intCast(i) }) catch return false;
            }
            space_mod.order(d.memory, d.seen.items(), &d.order) catch return false;
            d.cuts.len = 0;
            for (0..count) |_| d.cuts.append(d.memory, 0) catch return false;
            for (d.order.pieces.items()) |piece| d.cuts.items()[piece.index] += 1;
            return true;
        }

        /// How many pieces `arrange` put in order.
        pub fn pieceCount(d: *const D) usize {
            return d.order.pieces.len;
        }

        /// The `n`th piece, back to front, of the context whose first plane
        /// is `first`, within `within` from its corner; null where it
        /// covers none of it.
        pub fn pieceAt(d: *const D, first: usize, n: usize, within: Span) ?Piece {
            const piece = d.order.pieces.items()[n];
            const plane = &d.planes.items()[first + piece.index];
            if (plane.layer == null) return null;
            const points = d.order.pointsOf(piece);
            const b = space_mod.boundsOf(points);
            const box = outward(.{ @floatCast(b[0]), @floatCast(b[1]), @floatCast(b[2] - b[0]), @floatCast(b[3] - b[1]) });
            const dest = Span{ @max(box[0], within[0]), @max(box[1], within[1]), @min(box[2], within[2]), @min(box[3], within[3]) };
            if (dest[2] <= dest[0] or dest[3] <= dest[1]) return null;
            return .{ .plane = plane, .points = points, .dest = dest, .split = d.cuts.items()[piece.index] > 1 };
        }

        /// The planes of the context from `first` on, their layers for
        /// the drawing to give back before `drop`.
        pub fn planesFrom(d: *D, first: usize) []Plane {
            return d.planes.items()[first..];
        }

        pub fn drop(d: *D, first: usize) void {
            d.planes.len = first;
        }

        /// Its lists given back; the planes' layers the drawing's
        /// (`planesFrom(0)`).
        pub fn deinit(d: *D) void {
            d.ctx.deinit(d.memory);
            d.planes.deinit(d.memory);
            d.points.deinit(d.memory);
            d.seen.deinit(d.memory);
            d.order.deinit(d.memory);
            d.cuts.deinit(d.memory);
        }

        /// The most planes a context is drawn with; past them, none.
        pub const most_planes = 256;
    };
}

/// Where a layer of `width` by `height` pens, `stride` apart, has any
/// that is not clear: left, top, right, bottom; null for none.
pub fn inkedSpan(pens: [*]const Pen, width: u32, height: u32, stride: u32) ?Span {
    var out = Span{ @intCast(width), @intCast(height), 0, 0 };
    for (0..height) |y| {
        const row = pens[y * stride ..][0..width];
        var first: ?usize = null;
        for (row, 0..) |pen, x| if (pen >> 24 != 0) {
            first = x;
            break;
        };
        const left = first orelse continue;
        var right = width;
        while (right > left and row[right - 1] >> 24 == 0) right -= 1;
        out[0] = @min(out[0], @as(i32, @intCast(left)));
        out[2] = @max(out[2], @as(i32, @intCast(right)));
        if (out[3] == 0) out[1] = @intCast(y);
        out[3] = @intCast(y + 1);
    }
    if (out[2] <= out[0] or out[3] <= out[1]) return null;
    return out;
}

/// A box of a 3D rendering context drawn as a group of its own - where
/// none is open for it, or no room was -: its transform seen flat.
pub fn ownPlane(g: Group, sp: Space) Group {
    var out = g;
    out.space = 0;
    const m = space_mod.Mat4{ .m = sp.m };
    out.turned_away = sp.hidden_back and m.backFacing();
    if (m.affine()) |a| {
        out.matrix = if (a.isIdentity()) null else a;
    } else out.seen = m.flat();
    return out;
}

/// A piece of a plane of a 3D rendering context laid onto `canvas`,
/// whose (0, 0) is at (`ox`, `oy`) from the context's corner: the plane's
/// pixels - `width` by `height`, their (0, 0) at (`sx`, `sy`) from its
/// corner; those where it drew (`inkedSpan`) - painted where they are
/// seen through `p` within the polygon
/// `piece` (`space.order`'s), as opaque as `opacity` says. `split`: one
/// of several pieces of the plane, drawn with edges not smoothed, so no
/// seam shows where they meet. `projective`: vector.library paints with
/// depth (1.7); else the plane by its 2D part.
pub fn drawPiece(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, source: [*]const Pen, width: u32, height: u32, bytes_per_row: u32, sx: f32, sy: f32, opacity: f32, p: vector.Projective, piece: []const [3]f64, split: bool, projective: bool, ox: f32, oy: f32) void {
    if (piece.len < 3) return;
    const to_canvas = vector.Matrix.translate(-ox, -oy);
    vb.ClearPath(path);
    for (piece, 0..) |q, i| {
        const x: f32 = @floatCast(q[0]);
        const y: f32 = @floatCast(q[1]);
        if (i == 0) vb.MoveTo(path, x, y) else vb.LineTo(path, x, y);
    }
    vb.ClosePath(path);
    const placed = p.then(vector.Projective.fromMatrix(vector.Matrix.translate(sx, sy)));
    var paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .opacity = opacity,
        .image = source,
        .image_width = width,
        .image_height = height,
        .image_bytes_per_row = bytes_per_row,
        .flags = if (split) vector.PAINTF_ALIASED else 0,
    };
    if (projective) {
        paint.flags |= vector.PAINTF_PROJECTIVE;
        paint.projective = placed;
        paint.matrix = vector.Matrix.translate(sx, sy);
    } else {
        const k: f32 = if (placed.m[8] > 0) 1 / placed.m[8] else 1;
        paint.matrix = .{ .a = placed.m[0] * k, .b = placed.m[3] * k, .c = placed.m[1] * k, .d = placed.m[4] * k, .e = placed.m[2] * k, .f = placed.m[5] * k };
    }
    _ = vb.FillPath(canvas, path, &to_canvas, &paint, vector.RULE_NONZERO);
}

/// A group whose plane has depth drawn by its 2D part alone - the 3 by 3
/// transform without what W does -, for a vector.library before 1.7,
/// which paints no image seen with depth.
pub fn flattened(g: Group) Group {
    var out = g;
    const p = g.seen orelse return g;
    const k: f32 = if (p.m[8] > 0) 1 / p.m[8] else 1;
    out.seen = null;
    out.matrix = .{ .a = p.m[0] * k, .b = p.m[3] * k, .c = p.m[1] * k, .d = p.m[4] * k, .e = p.m[2] * k, .f = p.m[5] * k };
    return out;
}

/// A rounded box's outline as points round it, each corner 8 lines (a
/// square one a point), into `out`; how many.
fn roundPoints(r: Round, out: *[36][2]f32) usize {
    if (r.width <= 0 or r.height <= 0) return 0;
    const c = r.radii;
    const x0 = r.x;
    const y0 = r.y;
    const x1 = r.x + r.width;
    const y1 = r.y + r.height;
    // Each corner's middle, its radii, and the angle it starts at.
    const corners = [4]struct { cx: f32, cy: f32, rx: f32, ry: f32, start: f32 }{
        .{ .cx = x0 + c[0][0], .cy = y0 + c[0][1], .rx = c[0][0], .ry = c[0][1], .start = 180 },
        .{ .cx = x1 - c[1][0], .cy = y0 + c[1][1], .rx = c[1][0], .ry = c[1][1], .start = 270 },
        .{ .cx = x1 - c[2][0], .cy = y1 - c[2][1], .rx = c[2][0], .ry = c[2][1], .start = 0 },
        .{ .cx = x0 + c[3][0], .cy = y1 - c[3][1], .rx = c[3][0], .ry = c[3][1], .start = 90 },
    };
    var n: usize = 0;
    for (corners) |k| {
        if (k.rx <= 0 or k.ry <= 0) {
            out[n] = .{ k.cx, k.cy };
            n += 1;
            continue;
        }
        for (0..9) |i| {
            const a = (k.start + @as(f32, @floatFromInt(i)) * 10) * std.math.pi / 180;
            out[n] = .{ k.cx + k.rx * @cos(a), k.cy + k.ry * @sin(a) };
            n += 1;
        }
    }
    return n;
}

/// A group's mask pushed as a clip on `canvas`: its layers, the last
/// lowest, each put with those under it as its `mask-composite` says -
/// added, taken away, where both are, where one is alone -, seen as
/// coverage or as luminance. Whether it was pushed.
fn drawMask(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, images: anytype, g: Group, to_canvas: vector.Matrix, seen: [4]f32) bool {
    const layers = store.masks.items()[g.masks[0]..][0..g.masks[1]];
    var luminance = true;
    for (layers) |l| {
        if (!l.luminance) luminance = false;
    }
    const kind: u32 = if (luminance) vector.MASK_LUMINANCE else vector.MASK_ALPHA;
    // Whatever `BeginMask` answers, an `EndMask` goes with it and a
    // `PopClip` with that: nothing drawn into a mask not begun, and the
    // clip it makes taken off at once.
    if (vb.BeginMask(canvas) != 0) {
        _ = vb.EndMask(canvas, kind);
        vb.PopClip(canvas);
        return false;
    }
    var i = layers.len;
    while (i > 0) {
        i -= 1;
        const l = layers[i];
        const mode: u32 = if (i == layers.len - 1) vector.BLEND_NORMAL else switch (l.composite) {
            .add => vector.BLEND_NORMAL,
            .subtract => vector.BLEND_SOURCE_OUT,
            .intersect => vector.BLEND_SOURCE_IN,
            .exclude => vector.BLEND_XOR,
        };
        const layered = mode != vector.BLEND_NORMAL and layerPushed(vb, canvas, vb.PushBlendLayer(canvas, 1, mode));
        if (!l.none) tilesThrough(vb, canvas, path, store, images, l.tiles, to_canvas, seen);
        if (layered) vb.PopLayer(canvas);
    }
    return clipPushed(vb, canvas, vb.EndMask(canvas, kind));
}

/// Left, top, right and bottom, in whole pixels.
pub const Span = [4]i32;

/// How far a group's filter reaches past what it is run on - a blur's
/// three deviations, a shadow's offset besides -, in whole pixels.
pub fn filterReach(store: *const Store, g: Group) i32 {
    return reachOf(store.filtersOf(g));
}

/// How far filter functions reach past what they are run on: an SVG
/// filter's across its region, any of whose pixels may be made from any
/// other's.
pub fn reachOf(list: []const Filter) i32 {
    var reach: f32 = 0;
    for (list) |f| {
        switch (f.kind) {
            .blur => reach += 3 * @max(f.deviation, 0),
            .drop_shadow => reach += @max(@abs(f.dx), @abs(f.dy)) + 3 * @max(f.deviation, 0),
            .url => if (f.graph[1] > 0) {
                reach += @max(@abs(f.region[2]), @abs(f.region[3]));
            },
            else => {},
        }
    }
    return @intFromFloat(@min(@ceil(reach), 1 << 16));
}

/// How far an SVG filter's primitives (`Filter.graph`) may take what
/// they read from where it was, in pixels, all of them one after
/// another: a blur three deviations, an offset or a shadow's its move,
/// a morphology its radius, a displacement half its scale, a kernel its
/// order (since 1.61).
pub fn graphReach(store: *const Store, f: Filter) f32 {
    const list = rangeIn(Primitive, store.primitives.items(), f.graph) orelse return 0;
    var reach: f32 = 0;
    for (list) |one| {
        const p = one.p;
        reach += switch (p.kind) {
            vector.FILTER_GAUSSIAN_BLUR => 3 * @max(p.as.blur.deviation_x, p.as.blur.deviation_y, 0),
            vector.FILTER_DROP_SHADOW => @max(@abs(p.as.drop_shadow.dx), @abs(p.as.drop_shadow.dy)) + 3 * @max(p.as.drop_shadow.deviation_x, p.as.drop_shadow.deviation_y, 0),
            vector.FILTER_OFFSET => @max(@abs(p.as.offset.dx), @abs(p.as.offset.dy)),
            vector.FILTER_MORPHOLOGY => @max(p.as.morphology.radius_x, p.as.morphology.radius_y, 0),
            vector.FILTER_DISPLACEMENT_MAP => @max(@abs(p.as.displacement.scale_x), @abs(p.as.displacement.scale_y)) / 2,
            vector.FILTER_CONVOLVE => @floatFromInt(@max(p.as.convolve.order_x, p.as.convolve.order_y)),
            else => 0,
        };
    }
    return @min(reach, 1 << 16);
}

/// The part of a group an SVG filter of its list (`Filter.graph`) may
/// draw in, from its corner: its regions joined; null where it has none.
pub fn graphSpan(store: *const Store, g: Group) ?Span {
    var out: ?Span = null;
    for (store.filtersOf(g)) |f| {
        if (f.kind != .url or f.graph[1] == 0) continue;
        const b = outward(.{ f.region[0], f.region[1], f.region[2], f.region[3] });
        out = if (out) |o| .{ @min(o[0], b[0]), @min(o[1], b[1]), @max(o[2], b[2]), @max(o[3], b[3]) } else b;
    }
    return out;
}

/// A group's filter run over its pixels - those of `canvas`, `pens`,
/// `width` by `height`, `bytes_per_row` from one row to the next, their
/// (0, 0) at (`sx`, `sy`) from the group's corner - in their place:
/// each function as the filter primitive Filter Effects 1 makes it, in
/// the colours as written; an SVG filter's primitives as they are, within
/// its region (since html.library 1.61).
pub fn filterGroup(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, g: Group, pens: [*]const Pen, width: u32, height: u32, bytes_per_row: u32, sx: f32, sy: f32) void {
    // On a layer drawn at a scale, its lengths as long there (1.62).
    const scaled: ?vector.Matrix = if (g.raster != 1) vector.Matrix.scale(g.raster, g.raster) else null;
    runFilters(vb, canvas, path, store, store.filtersOf(g), pens, width, height, bytes_per_row, null, scaled, g.raster, sx, sy);
}

/// A group's backdrop (`backdrop-filter`): `under` - a copy of what is
/// under it, on `under_canvas`, `width` by `height`, its (0, 0) at
/// (`ux`, `uy`) from the group's corner where it lands, transformed -
/// filtered there, then drawn within its shape onto `canvas`, the
/// group's own pixels, whose (0, 0) is at (`sx`, `sy`) from its corner
/// before its transform: the first of what it shows, faded and blended
/// with the rest.
pub fn drawBackdrop(vb: anytype, under_canvas: *vector.Canvas, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, g: Group, under: [*]const Pen, width: u32, height: u32, bytes_per_row: u32, ux: f32, uy: f32, sx: f32, sy: f32) void {
    const shape = g.shape orelse return;
    // Filtered where it lands, its lengths as the transform makes them.
    runFilters(vb, under_canvas, path, store, store.backdropOf(g), under, width, height, bytes_per_row, null, g.matrix, 1, ux, uy);
    const to_canvas = vector.Matrix.translate(-sx, -sy);
    vb.ClearPath(path);
    addRound(vb, path, shape, 0, 0);
    if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, &to_canvas, vector.RULE_NONZERO))) return;
    defer vb.PopClip(canvas);
    // Seen with depth: where it lands taken back through the plane's
    // transform undone, within its shape (vector.library 1.7).
    if (g.seen) |p| {
        const back = p.invert() orelse return;
        vb.ClearPath(path);
        vb.AddRect(path, &.{ .x = shape.x, .y = shape.y, .width = shape.width, .height = shape.height }, 0, 0);
        const seen_paint = vector.Paint{
            .kind = vector.PAINT_IMAGE,
            .image = under,
            .image_width = width,
            .image_height = height,
            .image_bytes_per_row = bytes_per_row,
            .matrix = vector.Matrix.translate(ux, uy),
            .flags = vector.PAINTF_PROJECTIVE,
            .projective = back.then(vector.Projective.fromMatrix(vector.Matrix.translate(ux, uy))),
        };
        _ = vb.FillPath(canvas, path, &to_canvas, &seen_paint, vector.RULE_NONZERO);
        return;
    }
    // Where it lands taken back to the group's own pixels.
    var from_under = to_canvas;
    if (g.matrix) |m| from_under = to_canvas.then(m.invert() orelse return);
    vb.ClearPath(path);
    vb.AddRect(path, &.{ .x = ux, .y = uy, .width = @floatFromInt(width), .height = @floatFromInt(height) }, 0, 0);
    const paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .image = under,
        .image_width = width,
        .image_height = height,
        .image_bytes_per_row = bytes_per_row,
        .matrix = vector.Matrix.translate(ux, uy),
    };
    _ = vb.FillPath(canvas, path, &from_under, &paint, vector.RULE_NONZERO);
}

/// Whether what is under a box's backdrop filter reads past group `g`
/// it is in, as Chrome reads it (since html.library 1.74): a group that
/// only cuts what it holds to its rounded box (`Group.clip`) - a clip in
/// Chrome, drawn on what is under it, no layer -, the backdrop then what
/// the group is laid on with what the group holds so far over it
/// (`layUnder`).
pub fn passesBackdrop(g: Group) bool {
    return g.clip != null and laidAsItIs(g) and !g.backdrop_root and g.filters[1] == 0 and g.backdrop[1] == 0 and
        g.shape == null and g.raster == 1 and !g.moving;
}

/// `pens`, `width` by `height` - a group's layer -, laid over what
/// `canvas` holds with its pen (0, 0) at (`dx`, `dy`) there, each by its
/// own coverage: what a backdrop filter reads past a group that passes
/// it (`passesBackdrop`).
pub fn layUnder(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, pens: [*]const Pen, width: u32, height: u32, bytes_per_row: u32, dx: f32, dy: f32) void {
    vb.ClearPath(path);
    vb.AddRect(path, &.{ .x = dx, .y = dy, .width = @floatFromInt(width), .height = @floatFromInt(height) }, 0, 0);
    const paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .image = pens,
        .image_width = width,
        .image_height = height,
        .image_bytes_per_row = bytes_per_row,
        .matrix = vector.Matrix.translate(dx, dy),
    };
    _ = vb.FillPath(canvas, path, &vector.Matrix{}, &paint, vector.RULE_NONZERO);
}

/// The part of what is under a group its backdrop filter reads (Filter
/// Effects 2's §3.1: nothing past its border box): its shape where it
/// lands, transformed, from its corner; null for none.
pub fn backdropSpan(g: Group) ?Span {
    const shape = g.shape orelse return null;
    if (g.backdrop[1] == 0 or g.turned_away) return null;
    if (g.seen) |p| {
        const b = space_mod.seenBounds(p, shape.x, shape.y, shape.width, shape.height) orelse return null;
        return outward(.{ @floatCast(b[0]), @floatCast(b[1]), @floatCast(b[2] - b[0]), @floatCast(b[3] - b[1]) });
    }
    return if (g.matrix) |m| outward(transformedBounds(m, shape.x, shape.y, shape.width, shape.height)) else outward(.{ shape.x, shape.y, shape.width, shape.height });
}

/// How far round its span a group's backdrop filter reads, the pixels
/// there mirrored from within (`mirrorEdges`) - 512 at most, past which
/// a blur reads its own edge pixels over again.
pub fn backdropReach(store: *const Store, g: Group) i32 {
    var reach: f32 = @floatFromInt(reachOf(store.backdropOf(g)));
    // Where it lands, as long as the transform makes it.
    if (g.matrix) |t| reach *= @max(std.math.hypot(t.a, t.b), std.math.hypot(t.c, t.d));
    return @intFromFloat(@min(@ceil(reach), 512));
}

/// `pens`, `width` by `height`, filled round `inner` - left, top, right
/// and bottom - by its pixels mirrored across its edges: what a backdrop
/// filter reads past what is under it, so a blur takes in no clear
/// pixels at the box's edges, as browsers draw it.
pub fn mirrorEdges(pens: [*]Pen, width: u32, height: u32, bytes_per_row: u32, inner: Span) void {
    if (inner[2] <= inner[0] or inner[3] <= inner[1]) return;
    const w: i32 = @intCast(width);
    const h: i32 = @intCast(height);
    const stride = bytes_per_row / 4;
    // Its rows across first, then those above and below whole.
    var y: i32 = @max(0, inner[1]);
    while (y < @min(h, inner[3])) : (y += 1) {
        const row = pens + @as(usize, @intCast(y)) * stride;
        var x: i32 = 0;
        while (x < inner[0]) : (x += 1) row[@intCast(x)] = row[@intCast(mirrored(x, inner[0], inner[2]))];
        x = inner[2];
        while (x < w) : (x += 1) row[@intCast(x)] = row[@intCast(mirrored(x, inner[0], inner[2]))];
    }
    y = 0;
    while (y < h) : (y += 1) {
        const from_y = mirrored(y, inner[1], inner[3]);
        if (from_y == y) continue;
        const row = pens + @as(usize, @intCast(y)) * stride;
        const from = pens + @as(usize, @intCast(from_y)) * stride;
        @memcpy(row[0..width], from[0..width]);
    }
}

/// `v` mirrored into `lo` to `hi`: the edge's own pixel next past it.
fn mirrored(v: i32, lo: i32, hi: i32) i32 {
    var x = v;
    if (x < lo) x = lo + (lo - 1 - x);
    if (x >= hi) x = hi - 1 - (x - hi);
    return std.math.clamp(x, lo, hi - 1);
}

/// Filter functions run over `canvas`'s pens in their place - within
/// `within` alone, where it is given.
/// Their lengths - a blur's, a shadow's offset - taken through `m`'s
/// scale and turn where it is given. An SVG filter's primitives
/// (`Filter.graph`) run at once, their regions from the group's corner
/// moved to the pens', whose (0, 0) is at (`sx`, `sy`) of the group's
/// pixels from it - on a layer drawn `raster` times its pixels, an HTML
/// box's that may be (`Filter.scales`), that many times as long.
fn runFilters(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, list: []const Filter, pens: [*]const Pen, width: u32, height: u32, bytes_per_row: u32, within: ?Round, m: ?vector.Matrix, raster: f32, sx: f32, sy: f32) void {
    if (list.len == 0) return;
    const region = vector.Rect{ .x = 0, .y = 0, .width = @floatFromInt(width), .height = @floatFromInt(height) };
    var clipped = false;
    if (within) |w| {
        vb.ClearPath(path);
        addRound(vb, path, w, 0, 0);
        if (!clipPushed(vb, canvas, vb.PushClip(canvas, path, &vector.Matrix{}, vector.RULE_NONZERO))) return;
        clipped = true;
    }
    defer if (clipped) vb.PopClip(canvas);
    // Drawn on a layer, filtered there, and put back in its place.
    if (!layerPushed(vb, canvas, vb.PushBlendLayer(canvas, 1, vector.BLEND_COPY))) return;
    defer vb.PopLayer(canvas);
    vb.ClearPath(path);
    vb.AddRect(path, &region, 0, 0);
    const paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .image = pens,
        .image_width = width,
        .image_height = height,
        .image_bytes_per_row = bytes_per_row,
    };
    _ = vb.FillPath(canvas, path, &vector.Matrix{}, &paint, vector.RULE_NONZERO);
    // A few at a time, each run on what the last left on the layer: the
    // primitives are large, and a program's stack is not. An SVG
    // filter's on its own.
    var primitives: [filters_a_run]vector.FilterPrimitive = undefined;
    var tables: [filters_a_run][2]f32 = undefined;
    var start: usize = 0;
    while (start < list.len) {
        if (list[start].kind == .url) {
            runGraph(vb, canvas, store, list[start], raster, sx, sy, width, height);
            start += 1;
            continue;
        }
        var end = start;
        while (end < list.len and end - start < filters_a_run and list[end].kind != .url) end += 1;
        const part = list[start..end];
        start = end;
        for (part, 0..) |f, i| {
            var through = f;
            if (m) |t| {
                // A blur as long as the turned and scaled sides of its
                // pixel, a shadow's offset turned and scaled with it.
                const scale = @sqrt(@abs(t.a * t.d - t.b * t.c));
                through.deviation = f.deviation * scale;
                through.dx = t.a * f.dx + t.c * f.dy;
                through.dy = t.b * f.dx + t.d * f.dy;
            }
            primitives[i] = primitiveOf(through, region, &tables[i]);
            primitives[i].in = if (i == 0) vector.FILTERIN_SOURCE else @intCast(i - 1);
        }
        _ = vb.FilterLayer(canvas, &primitives, @intCast(part.len), &region);
    }
}

/// An SVG filter's primitives (`Filter.graph`) run at once over what
/// the layer pushed on `canvas` holds - its (0, 0) at (`sx`, `sy`) from
/// the group's corner -, what each reads besides set into it from the
/// store; one with none run as none. Apart from `runFilters`, whose
/// frame does not hold its copy of them.
noinline fn runGraph(vb: anytype, canvas: *vector.Canvas, store: *const Store, f: Filter, scale: f32, sx: f32, sy: f32, width: u32, height: u32) void {
    // Drawn at a scale where it may be (`Filter.scales`); else the layer
    // is not (`scalesWithin`).
    const k: f32 = if (f.scales) scale else 1;
    const all = store.primitives.items();
    if (f.graph[1] == 0 or f.graph[1] > most_primitives or @as(u64, f.graph[0]) + f.graph[1] > all.len) return;
    const numbers = store.numbers.items();
    const inputs = store.inputs.items();
    var run: [most_primitives]vector.FilterPrimitive = undefined;
    for (all[f.graph[0]..][0..f.graph[1]], run[0..f.graph[1]]) |one, *p| {
        p.* = one.p;
        p.region.x -= sx;
        p.region.y -= sy;
        if (k != 1) scaledPrimitive(p, k);
        switch (p.kind) {
            vector.FILTER_COMPONENT_TRANSFER => for (&p.as.transfer.functions, one.tables) |*fun, t| {
                if (fun.kind != vector.TRANSFER_TABLE and fun.kind != vector.TRANSFER_DISCRETE) continue;
                const table = rangeIn(f32, numbers, t) orelse {
                    fun.* = .{};
                    continue;
                };
                fun.table = table.ptr;
                fun.table_count = @intCast(table.len);
            },
            vector.FILTER_CONVOLVE => {
                const kernel = rangeIn(f32, numbers, one.tables[0]) orelse &.{};
                p.as.convolve.kernel = if (kernel.len > 0) kernel.ptr else null;
            },
            vector.FILTER_MERGE => {
                const list = rangeIn(i32, inputs, one.inputs) orelse &.{};
                p.as.merge = .{ .inputs = if (list.len > 0) list.ptr else null, .count = @intCast(list.len) };
            },
            // Its noise where its user units are, moved with the pens.
            vector.FILTER_TURBULENCE => {
                p.as.turbulence.matrix.e -= sx;
                p.as.turbulence.matrix.f -= sy;
            },
            else => {},
        }
    }
    // Its region where the layer is: each result is as large.
    const x0 = @max((f.region[0] - sx) * k, 0);
    const y0 = @max((f.region[1] - sy) * k, 0);
    const x1 = @min((f.region[0] + f.region[2] - sx) * k, @as(f32, @floatFromInt(width)));
    const y1 = @min((f.region[1] + f.region[3] - sy) * k, @as(f32, @floatFromInt(height)));
    const region = vector.Rect{ .x = x0, .y = y0, .width = @max(x1 - x0, 0), .height = @max(y1 - y0, 0) };
    _ = vb.FilterLayer(canvas, &run, f.graph[1], &region);
}

/// The `range` - start and count - of `all`; null where it is not in it.
fn rangeIn(comptime T: type, all: []const T, range: [2]u32) ?[]const T {
    if (@as(u64, range[0]) + range[1] > all.len) return null;
    return all[range[0]..][0..range[1]];
}

/// How many filter functions go to `FilterLayer` at once.
const filters_a_run = 4;

/// A filter function as its primitive, over `region`; `table` what a
/// transfer of it reads.
fn primitiveOf(f: Filter, region: vector.Rect, table: *[2]f32) vector.FilterPrimitive {
    var primitive = vector.FilterPrimitive{ .region = region, .flags = 0 };
    const amount = f.amount;
    switch (f.kind) {
        .blur => {
            primitive.kind = vector.FILTER_GAUSSIAN_BLUR;
            primitive.as = .{ .blur = .{ .deviation_x = f.deviation, .deviation_y = f.deviation } };
        },
        .drop_shadow => {
            primitive.kind = vector.FILTER_DROP_SHADOW;
            primitive.as = .{ .drop_shadow = .{ .dx = f.dx, .dy = f.dy, .deviation_x = f.deviation, .deviation_y = f.deviation, .colour = colourOf(f.colour) } };
        },
        .grayscale, .sepia => {
            const rest = 1 - std.math.clamp(amount, 0, 1);
            primitive.kind = vector.FILTER_COLOUR_MATRIX;
            primitive.as = .{ .colour_matrix = .{ .values = if (f.kind == .grayscale) .{
                0.2126 + 0.7874 * rest, 0.7152 - 0.7152 * rest, 0.0722 - 0.0722 * rest, 0, 0,
                0.2126 - 0.2126 * rest, 0.7152 + 0.2848 * rest, 0.0722 - 0.0722 * rest, 0, 0,
                0.2126 - 0.2126 * rest, 0.7152 - 0.7152 * rest, 0.0722 + 0.9278 * rest, 0, 0,
                0,                      0,                      0,                      1, 0,
            } else .{
                0.393 + 0.607 * rest, 0.769 - 0.769 * rest, 0.189 - 0.189 * rest, 0, 0,
                0.349 - 0.349 * rest, 0.686 + 0.314 * rest, 0.168 - 0.168 * rest, 0, 0,
                0.272 - 0.272 * rest, 0.534 - 0.534 * rest, 0.131 + 0.869 * rest, 0, 0,
                0,                    0,                    0,                    1, 0,
            } } };
        },
        .saturate => {
            const level = @max(amount, 0);
            primitive.kind = vector.FILTER_COLOUR_MATRIX;
            primitive.as = .{ .colour_matrix = .{ .values = .{
                0.213 + 0.787 * level, 0.715 - 0.715 * level, 0.072 - 0.072 * level, 0, 0,
                0.213 - 0.213 * level, 0.715 + 0.285 * level, 0.072 - 0.072 * level, 0, 0,
                0.213 - 0.213 * level, 0.715 - 0.715 * level, 0.072 + 0.928 * level, 0, 0,
                0,                     0,                     0,                     1, 0,
            } } };
        },
        .hue_rotate => {
            const radians = amount * std.math.pi / 180;
            const cos = @cos(radians);
            const sin = @sin(radians);
            primitive.kind = vector.FILTER_COLOUR_MATRIX;
            primitive.as = .{ .colour_matrix = .{ .values = .{
                0.213 + 0.787 * cos - 0.213 * sin, 0.715 - 0.715 * cos - 0.715 * sin, 0.072 - 0.072 * cos + 0.928 * sin, 0, 0,
                0.213 - 0.213 * cos + 0.143 * sin, 0.715 + 0.285 * cos + 0.140 * sin, 0.072 - 0.072 * cos - 0.283 * sin, 0, 0,
                0.213 - 0.213 * cos - 0.787 * sin, 0.715 - 0.715 * cos + 0.715 * sin, 0.072 + 0.928 * cos + 0.072 * sin, 0, 0,
                0,                                 0,                                 0,                                 1, 0,
            } } };
        },
        .invert, .opacity, .brightness, .contrast, .url => {
            var transfer = vector.FilterComponentTransfer{};
            switch (f.kind) {
                .invert => {
                    const a = std.math.clamp(amount, 0, 1);
                    table.* = .{ a, 1 - a };
                    for (transfer.functions[0..3]) |*channel| channel.* = .{ .kind = vector.TRANSFER_TABLE, .table = table, .table_count = 2 };
                },
                .opacity => {
                    table.* = .{ 0, std.math.clamp(amount, 0, 1) };
                    transfer.functions[3] = .{ .kind = vector.TRANSFER_TABLE, .table = table, .table_count = 2 };
                },
                .brightness => for (transfer.functions[0..3]) |*channel| {
                    channel.* = .{ .kind = vector.TRANSFER_LINEAR, .slope = @max(amount, 0), .intercept = 0 };
                },
                .contrast => for (transfer.functions[0..3]) |*channel| {
                    const a = @max(amount, 0);
                    channel.* = .{ .kind = vector.TRANSFER_LINEAR, .slope = a, .intercept = -0.5 * a + 0.5 };
                },
                // An address no page's filter is found by: as none.
                else => {},
            }
            primitive.kind = vector.FILTER_COMPONENT_TRANSFER;
            primitive.as = .{ .transfer = transfer };
        },
    }
    return primitive;
}

/// The part of a group's own pixels that can land within `clip` under
/// its transform - and those its filter draws in from as far as
/// `filtered` around -, within `reach` - what it may hold at all - and
/// its `ink`, all from the group's corner; null where none can.
pub fn groupSource(g: Group, clip: Span, reach: Span, filtered: i32) ?Span {
    if (g.turned_away) return null;
    var out = clip;
    if (g.matrix) |m| {
        const inv = m.invert() orelse return null;
        out = outward(transformedBounds(inv, @floatFromInt(clip[0]), @floatFromInt(clip[1]), @floatFromInt(clip[2] - clip[0]), @floatFromInt(clip[3] - clip[1])));
    }
    if (g.seen) |p| {
        // What is seen within the clip, taken back to the plane: all it
        // may hold where some of the clip is seen past the horizon.
        out = reach;
        if (space_mod.unseen(p, clip)) |b| out = outward(b);
    }
    // What its filter draws in from around it.
    out = .{ out[0] -| filtered, out[1] -| filtered, out[2] +| filtered, out[3] +| filtered };
    // What may be held reaches as far again as the filter draws from:
    // a shadow moved in from further off than the page is wide shows
    // (since 1.76).
    out = .{ @max(out[0], reach[0] -| filtered), @max(out[1], reach[1] -| filtered), @min(out[2], reach[2] +| filtered), @min(out[3], reach[3] +| filtered) };
    // Nothing past what it holds draws.
    if (g.ink) |k| out = .{ @max(out[0], k[0]), @max(out[1], k[1]), @min(out[2], k[2]), @min(out[3], k[3]) };
    // Nothing past its rounded box, or its clip path, shows.
    if (g.clip) |c| {
        const b = outward(.{ c.x, c.y, c.width, c.height });
        out = .{ @max(out[0], b[0]), @max(out[1], b[1]), @min(out[2], b[2]), @min(out[3], b[3]) };
    }
    if (g.clip_path) |c| {
        const b = outward(c.bounds);
        out = .{ @max(out[0], b[0]), @max(out[1], b[1]), @min(out[2], b[2]), @min(out[3], b[3]) };
    }
    if (out[2] <= out[0] or out[3] <= out[1]) return null;
    return out;
}

/// Where what a group holds lands, from its corner, in pixels: its ink
/// (`Group.ink`), transformed; null where that is not known.
pub fn landed(g: Group) ?Span {
    const ink = g.ink orelse return null;
    return landing(g, ink);
}

/// Where a span of a group's own pixels lands, from its corner: moved
/// as its transform moves it; nothing for one turned away.
pub fn landing(g: Group, ink: Span) Span {
    if (g.turned_away) return .{ 0, 0, 0, 0 };
    if (g.seen) |p| return seenSpan(p, ink);
    const m = g.matrix orelse return ink;
    return outward(transformedBounds(m, @floatFromInt(ink[0]), @floatFromInt(ink[1]), @floatFromInt(ink[2] - ink[0]), @floatFromInt(ink[3] - ink[1])));
}

/// Where a group's pixels `source` land, from its corner, within `clip`;
/// null where nowhere.
pub fn groupDestination(g: Group, source: Span, clip: Span) ?Span {
    var out = landing(g, source);
    out = .{ @max(out[0], clip[0]), @max(out[1], clip[1]), @min(out[2], clip[2]), @min(out[3], clip[3]) };
    if (out[2] <= out[0] or out[3] <= out[1]) return null;
    return out;
}

/// Where a span of a plane lands seen through `p`: the box round what of
/// it is in front of the eye; nothing where none is.
pub fn seenSpan(p: vector.Projective, ink: Span) Span {
    const b = space_mod.seenBounds(p, @floatFromInt(ink[0]), @floatFromInt(ink[1]), @floatFromInt(ink[2] - ink[0]), @floatFromInt(ink[3] - ink[1])) orelse return .{ 0, 0, 0, 0 };
    return outward(.{ @floatCast(b[0]), @floatCast(b[1]), @floatCast(b[2] - b[0]), @floatCast(b[3] - b[1]) });
}

/// The whole pixels a box `x`, `y`, `width` by `height` touches.
pub fn outward(b: [4]f32) Span {
    const big: f32 = 1 << 24;
    return .{
        @intFromFloat(std.math.clamp(@floor(b[0]), -big, big)),
        @intFromFloat(std.math.clamp(@floor(b[1]), -big, big)),
        @intFromFloat(std.math.clamp(@ceil(b[0] + b[2]), -big, big)),
        @intFromFloat(std.math.clamp(@ceil(b[1] + b[3]), -big, big)),
    };
}

/// Where a box `x`, `y`, `width` by `height` ends up under `m`: the
/// box around its four corners moved.
pub fn transformedBounds(m: vector.Matrix, x: f32, y: f32, width: f32, height: f32) [4]f32 {
    var lo = [2]f32{ std.math.inf(f32), std.math.inf(f32) };
    var hi = [2]f32{ -std.math.inf(f32), -std.math.inf(f32) };
    for ([_][2]f32{ .{ x, y }, .{ x + width, y }, .{ x, y + height }, .{ x + width, y + height } }) |p| {
        const q = m.apply(.{ .x = p[0], .y = p[1] });
        lo = .{ @min(lo[0], q.x), @min(lo[1], q.y) };
        hi = .{ @max(hi[0], q.x), @max(hi[1], q.y) };
    }
    return .{ lo[0], lo[1], hi[0] - lo[0], hi[1] - lo[1] };
}

// --- tests ----------------------------------------------------------------------------------

const testing = std.testing;

/// Lengths as the painter gives them, without a layout: a percentage
/// of the basis, and the pixels.
const TestLengths = struct {
    pub fn px(_: TestLengths, v: css.LengthPercentage, basis: f32) f32 {
        return v.px + v.percent * basis / 100;
    }
};

/// A canvas for the tests of what is drawn pixel by pixel: the cover of
/// each pixel of 16 by 16 that rectangles filled leave, laid one over
/// the other.
const CoverCanvas = struct {
    cover: [16][16]f32 = .{.{0} ** 16} ** 16,
    rects: [64]vector.Rect = undefined,
    count: usize = 0,

    fn ClearPath(c: *CoverCanvas, _: *vector.Path) void {
        c.count = 0;
    }
    fn AddRect(c: *CoverCanvas, _: *vector.Path, r: *const vector.Rect, _: f32, _: f32) void {
        c.rects[c.count] = r.*;
        c.count += 1;
    }
    fn FillPath(c: *CoverCanvas, _: *vector.Canvas, _: *vector.Path, _: ?*const vector.Matrix, paint: *const vector.Paint, _: u32) i32 {
        for (c.rects[0..c.count]) |r| {
            const x: usize = @intFromFloat(r.x);
            const y: usize = @intFromFloat(r.y);
            c.cover[y][x] = 1 - (1 - c.cover[y][x]) * (1 - paint.colour.a);
        }
        return 0;
    }
};

/// A vector base whose clips and layers answer `clip_answer` and
/// `layer_answer`, counting what is pushed and not yet popped, and the
/// fills.
const Balance = struct {
    clip_answer: i32 = 0,
    layer_answer: i32 = 0,
    clips: i32 = 0,
    layers: i32 = 0,
    fills: u32 = 0,

    fn ClearPath(_: *Balance, _: *vector.Path) void {}
    fn AddRect(_: *Balance, _: *vector.Path, _: *const vector.Rect, _: f32, _: f32) void {}
    fn MoveTo(_: *Balance, _: *vector.Path, _: f32, _: f32) void {}
    fn LineTo(_: *Balance, _: *vector.Path, _: f32, _: f32) void {}
    fn CubicTo(_: *Balance, _: *vector.Path, _: f32, _: f32, _: f32, _: f32, _: f32, _: f32) void {}
    fn ClosePath(_: *Balance, _: *vector.Path) void {}
    fn FillPath(b: *Balance, _: *vector.Canvas, _: *vector.Path, _: ?*const vector.Matrix, _: *const vector.Paint, _: u32) i32 {
        b.fills += 1;
        return 0;
    }
    fn PushClip(b: *Balance, _: *vector.Canvas, _: *vector.Path, _: ?*const vector.Matrix, _: u32) i32 {
        b.clips += 1;
        return b.clip_answer;
    }
    fn PopClip(b: *Balance, _: *vector.Canvas) void {
        b.clips -= 1;
    }
    fn PushLayer(b: *Balance, _: *vector.Canvas, _: f32) i32 {
        b.layers += 1;
        return b.layer_answer;
    }
    fn PopLayer(b: *Balance, _: *vector.Canvas) void {
        b.layers -= 1;
    }
    fn BlurLayer(_: *Balance, _: *vector.Canvas, _: f32, _: f32) i32 {
        return 0;
    }
};

test "a clip or a layer vector.library did not push popped all the same, as its PushClip and PushLayer ask (1.57): a shadow drawn through no clip not drawn, one blurred without its layer drawn sharp" {
    const canvas: *vector.Canvas = @ptrFromInt(0x1000);
    const path: *vector.Path = @ptrFromInt(0x1000);
    const s = Shadow{ .box = .{ .x = 2, .y = 2, .width = 8, .height = 8 }, .inset = false, .x = 1, .y = 1, .blur = 4, .spread = 0, .colour = 0xFF000000 };
    for ([_]i32{ vector.VECTORERR_NOMEM, vector.VECTORERR_DEPTH }) |answer| {
        var b: Balance = .{ .clip_answer = answer };
        drawShadow(&b, canvas, path, s, 0, 0, 16, 16);
        try testing.expectEqual([3]i32{ 0, 0, 0 }, [3]i32{ b.clips, b.layers, @intCast(b.fills) });
        b = .{ .layer_answer = answer };
        drawShadow(&b, canvas, path, s, 0, 0, 16, 16);
        try testing.expectEqual([3]i32{ 0, 0, 1 }, [3]i32{ b.clips, b.layers, @intCast(b.fills) });
    }
    var b: Balance = .{};
    drawShadow(&b, canvas, path, s, 0, 0, 16, 16);
    try testing.expectEqual([3]i32{ 0, 0, 1 }, [3]i32{ b.clips, b.layers, @intCast(b.fills) });
}

test "a hairline as Skia covers it (1.57): a line along a row a pixel thick across it, its ends as much as it runs through them; a circle's line a pixel thick across the way it mostly runs, less than a ring a pixel wide" {
    var c: CoverCanvas = .{};
    const canvas: *vector.Canvas = @ptrFromInt(0x1000);
    const path: *vector.Path = @ptrFromInt(0x1000);
    var hair: Hair = .{ .pen = 0xFF000000 };
    hair.line(&c, canvas, path, .{ 0.5, 0.5 }, .{ 10.5, 0.5 });
    hair.flush(&c, canvas, path);
    try testing.expectApproxEqAbs(@as(f32, 127.0 / 255.0), c.cover[0][0], 0.001);
    for (1..10) |x| try testing.expectEqual(@as(f32, 1), c.cover[0][x]);
    try testing.expectApproxEqAbs(@as(f32, 127.0 / 255.0), c.cover[0][10], 0.001);
    try testing.expectEqual(@as(f32, 0), c.cover[1][5]);
    // A 13 pixel radio button's line: its top row as Chrome covers it,
    // all of it as much as Chrome's, 31.6 pixels' worth - a ring a pixel
    // wide 37.7.
    c = .{};
    lineWithin(&c, canvas, path, 0, 0, 13, 13, 6.5, 0xFF000000, 0, 0);
    var all: f32 = 0;
    for (c.cover) |row| {
        for (row) |v| all += v;
    }
    try testing.expectApproxEqAbs(@as(f32, 31.6), all, 0.5);
    try testing.expectEqual(@as(f32, 0), c.cover[0][2]);
    try testing.expectApproxEqAbs(@as(f32, 0.749), c.cover[0][6], 0.01);
    try testing.expectApproxEqAbs(@as(f32, 0.576), c.cover[0][4], 0.01);
}

test "rounded corners made smaller alike where two on a side overlap" {
    const r = (Round{ .x = 0, .y = 0, .width = 100, .height = 40, .radii = .{ .{ 60, 10 }, .{ 60, 10 }, .{ 0, 0 }, .{ 0, 0 } } }).fitted();
    try testing.expectApproxEqAbs(@as(f32, 50), r.radii[0][0], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 50), r.radii[1][0], 0.001);
    try testing.expectApproxEqAbs(@as(f32, 10.0 * 100.0 / 120.0), r.radii[0][1], 0.001);
    // Inside borders, each radius less the border beside it.
    const in = r.inner(.{ 4, 2, 4, 20 });
    try testing.expectApproxEqAbs(@as(f32, 30), in.radii[0][0], 0.001);
    try testing.expectEqual(@as(f32, 20), in.x);
    try testing.expectEqual(@as(f32, 32), in.height);
    // A shadow's spread grows a small radius by less (§7.1.1).
    const grown = (Round{ .x = 0, .y = 0, .width = 10, .height = 10, .radii = .{ .{ 5, 5 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } } }).spread(10);
    try testing.expectApproxEqAbs(@as(f32, 5 + 10 * (1 - 0.125)), grown.radii[0][0], 0.001);
    try testing.expectEqual(@as(f32, 0), grown.radii[1][0]);
}

test "a linear gradient to a corner at the angle of the other diagonal" {
    const g = css.Gradient{ .corner = .top_right, .to = true };
    try testing.expectApproxEqAbs(@as(f32, 26.565), lineAngle(&g, 200, 100), 0.01);
    try testing.expectApproxEqAbs(@as(f32, 45), lineAngle(&g, 100, 100), 0.01);
    const bl = css.Gradient{ .corner = .bottom_left, .to = true };
    try testing.expectApproxEqAbs(@as(f32, 225), lineAngle(&bl, 100, 100), 0.01);
}

test "stops placed: the ends, those between spread evenly, none back" {
    var store = Store{};
    defer store.deinit(memory_mod.test_memory);
    const stops = [_]css.ColourStop{
        .{ .colour = .{ .argb = 0xFFFF0000 } },
        .{ .colour = .{ .argb = 0xFF00FF00 } },
        .{ .colour = .{ .argb = 0xFF0000FF }, .position = .{ .px = 80 }, .given = true },
        // Before the one before it: there instead.
        .{ .colour = .{ .argb = 0xFF000000 }, .position = .{ .px = 20 }, .given = true },
        .{ .colour = .{ .argb = 0xFFFFFFFF } },
    };
    const g = css.Gradient{ .angle = 90, .stop_count = stops.len, .stops = &stops };
    const out = try resolveGradient(memory_mod.test_memory, &store, &g, 100, 50, TestLengths{});
    const placed = store.stopsOf(out);
    try testing.expectEqual(@as(usize, 5), placed.len);
    const want = [_]f32{ 0, 0.4, 0.8, 0.8, 1 };
    for (placed, want) |s, w| try testing.expectApproxEqAbs(w, s.offset, 0.001);
    // Left to right across the middle, 100 long.
    try testing.expectApproxEqAbs(@as(f32, 0), out.x1, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 25), out.y1, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 100), out.x2, 0.001);
}

test "a repeating gradient runs from its first stop to its last" {
    var store = Store{};
    defer store.deinit(memory_mod.test_memory);
    const stops = [_]css.ColourStop{
        .{ .colour = .{ .argb = 0xFF444444 }, .position = .{ .px = 10 }, .given = true },
        .{ .colour = .{ .argb = 0xFFDDDDDD }, .position = .{ .px = 30 }, .given = true },
    };
    const g = css.Gradient{ .repeating = true, .angle = 180, .stop_count = stops.len, .stops = &stops };
    const out = try resolveGradient(memory_mod.test_memory, &store, &g, 40, 100, TestLengths{});
    try testing.expectApproxEqAbs(@as(f32, 10), out.y1, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 30), out.y2, 0.001);
    // One with no length: its last colour all over.
    const flat = [_]css.ColourStop{
        .{ .colour = .{ .argb = 0xFFFF0000 }, .position = .{ .px = 10 }, .given = true },
        .{ .colour = .{ .argb = 0xFF0000FF }, .position = .{ .px = 10 }, .given = true },
    };
    const none = css.Gradient{ .repeating = true, .stop_count = flat.len, .stops = &flat };
    const out2 = try resolveGradient(memory_mod.test_memory, &store, &none, 40, 100, TestLengths{});
    try testing.expectEqual(@as(?Pen, 0xFF0000FF), out2.flat);
}

test "the copies of a tile that reach into a span" {
    try testing.expectEqual([2]i32{ 0, 0 }, copies(5, 0, 10, 0, 100));
    // Every 10 from 5, each 10 long, into 0 to 30: from the one at -5.
    try testing.expectEqual([2]i32{ -1, 2 }, copies(5, 10, 10, 0, 30));
}

test "a group's pixels within the clip, through its transform and back" {
    const g = Group{ .matrix = vector.Matrix.scale(2, 2) };
    const source = groupSource(g, .{ 0, 0, 100, 50 }, .{ -1000, -1000, 1000, 1000 }, 0).?;
    try testing.expectEqual(Span{ 0, 0, 50, 25 }, source);
    try testing.expectEqual(Span{ 0, 0, 100, 50 }, groupDestination(g, source, .{ 0, 0, 100, 50 }).?);
    // Cut to its rounded box: nothing past it.
    const cut = Group{ .clip = .{ .x = 10, .y = 10, .width = 20, .height = 20 } };
    try testing.expectEqual(Span{ 10, 10, 30, 30 }, groupSource(cut, .{ 0, 0, 100, 100 }, .{ -1000, -1000, 1000, 1000 }, 0).?);
    // One that flattens the plane shows nothing.
    try testing.expectEqual(@as(?Span, null), groupSource(.{ .matrix = vector.Matrix.scale(0, 1) }, .{ 0, 0, 10, 10 }, .{ -100, -100, 100, 100 }, 0));
}

test "a group's pieces: each pixel its rounded box touches in one, those laid as they are within it whole" {
    const rounds = [_]Round{
        .{ .x = 10, .y = 10, .width = 80, .height = 60, .radii = .{ .{ 6, 6 }, .{ 6, 6 }, .{ 6, 6 }, .{ 6, 6 } } },
        .{ .x = 10.5, .y = 3.25, .width = 70.5, .height = 50.75, .radii = .{ .{ 12, 4 }, .{ 3, 9 }, .{ 0, 0 }, .{ 7.5, 7.5 } } },
        .{ .x = 0, .y = 0, .width = 40, .height = 20, .radii = .{ .{ 10, 10 }, .{ 10, 10 }, .{ 10, 10 }, .{ 10, 10 } } },
        .{ .x = 5, .y = 5, .width = 30, .height = 30 },
    };
    const dests = [_]Span{ .{ 0, 0, 100, 100 }, .{ 20, 15, 60, 40 }, .{ -5, -5, 12, 12 }, .{ 50, 50, 55, 55 } };
    for (rounds) |c| for (dests) |dest| {
        const p = Pieces.of(c, dest);
        var counts: [110 * 110]u8 = @splat(0);
        for (p.whole[0..p.whole_count]) |s| {
            var y = s[1];
            while (y < s[3]) : (y += 1) {
                var x = s[0];
                while (x < s[2]) : (x += 1) {
                    counts[@intCast((y + 5) * 110 + x + 5)] += 1;
                    // Its corners within the rounded box.
                    for ([_][2]f32{ .{ 0, 0 }, .{ 1, 0 }, .{ 0, 1 }, .{ 1, 1 } }) |d| try testing.expect(holds(c, @as(f32, @floatFromInt(x)) + d[0], @as(f32, @floatFromInt(y)) + d[1]));
                }
            }
        }
        for (p.edges[0..p.edge_count]) |s| {
            var y = s[1];
            while (y < s[3]) : (y += 1) {
                var x = s[0];
                while (x < s[2]) : (x += 1) counts[@intCast((y + 5) * 110 + x + 5)] += 1;
            }
        }
        // Each pixel of `dest` the box touches in exactly one piece; none
        // beyond it.
        var y: i32 = -5;
        while (y < 105) : (y += 1) {
            var x: i32 = -5;
            while (x < 105) : (x += 1) {
                const in_dest = x >= dest[0] and x < dest[2] and y >= dest[1] and y < dest[3];
                const touched = @as(f32, @floatFromInt(x + 1)) > c.x and @as(f32, @floatFromInt(x)) < c.x + c.width and
                    @as(f32, @floatFromInt(y + 1)) > c.y and @as(f32, @floatFromInt(y)) < c.y + c.height;
                try testing.expectEqual(@as(u8, if (in_dest and touched) 1 else 0), counts[@intCast((y + 5) * 110 + x + 5)]);
            }
        }
    };
    // None: `dest` laid as it is, whole.
    const p = Pieces.of(null, .{ 1, 2, 3, 4 });
    try testing.expectEqual(@as(usize, 1), p.whole_count);
    try testing.expectEqual(@as(usize, 0), p.edge_count);
}

/// Whether (`x`, `y`) is within `c`, its corners rounded.
fn holds(c: Round, x: f32, y: f32) bool {
    if (x < c.x or x > c.x + c.width or y < c.y or y > c.y + c.height) return false;
    const corners = [4][2]f32{ .{ c.x, c.y }, .{ c.x + c.width, c.y }, .{ c.x + c.width, c.y + c.height }, .{ c.x, c.y + c.height } };
    for (corners, c.radii, 0..) |at, r, i| {
        if (r[0] <= 0 or r[1] <= 0) continue;
        const cx = if (i == 0 or i == 3) at[0] + r[0] else at[0] - r[0];
        const cy = if (i < 2) at[1] + r[1] else at[1] - r[1];
        const beyond_x = if (i == 0 or i == 3) x < cx else x > cx;
        const beyond_y = if (i < 2) y < cy else y > cy;
        if (beyond_x and beyond_y) {
            const dx = (x - cx) / r[0];
            const dy = (y - cy) / r[1];
            if (dx * dx + dy * dy > 1.0001) return false;
        }
    }
    return true;
}

test "a dot's quarter as Skia draws it (1.55): four lines from its top, their ends down on quarters of a pixel, back in its own order where it runs up" {
    var out: [66][2]f32 = undefined;
    try testing.expectEqualSlices([2]f32, &.{ .{ 35, 12 }, .{ 34.75, 13.75 }, .{ 34, 15 }, .{ 32.75, 15.75 }, .{ 31, 16 } }, quadPoints(.{ .{ 35, 12 }, .{ 35, 16 }, .{ 31, 16 } }, &out));
    try testing.expectEqualSlices([2]f32, &.{ .{ 35, 12 }, .{ 34.75, 10.25 }, .{ 34, 9 }, .{ 32.75, 8.25 }, .{ 31, 8 } }, quadPoints(.{ .{ 35, 12 }, .{ 35, 8 }, .{ 31, 8 } }, &out));
}

test "dashes and dots laid along a side as Blink lays them (1.55): the gap that puts a dash at each end, square dots a width apart, round ones a whole number of steps apart" {
    // A 100 pixel box's top, 4 pixels wide: 108 long, dashes 8 long.
    const dashes = dashesOf(.dashed, 108, 4);
    try testing.expectEqual(@as(f32, 8), dashes.on);
    try testing.expectEqual(@as(f32, 4.5), dashes.off);
    // A pixel wide: dashes 3 long, 1.95 apart.
    try testing.expectApproxEqAbs(@as(f32, 1.95), dashesOf(.dashed, 102, 1).off, 1e-5);
    // Dots of 3 pixels: square, as long as wide and a width apart.
    const small = dashesOf(.dotted, 106, 3);
    try testing.expect(!small.round and small.on == 3 and small.off == 3);
    // Dots of 5: round, 12 of them 9.535 apart.
    const big = dashesOf(.dotted, 110, 5);
    try testing.expect(big.round and big.on == 0);
    try testing.expectApproxEqAbs(@as(f32, 50.0 / 11.0 + 5 - 0.01), big.off, 1e-5);
    // Too short for two dashes: whole.
    try testing.expect(dashesOf(.dashed, 16, 4).whole);
}
