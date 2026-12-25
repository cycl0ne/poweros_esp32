// SPDX-License-Identifier: MIT
//! The shapes lines wrap around beside a float (CSS Shapes 1's
//! `shape-outside`, `shape-margin` and `shape-image-threshold`): a
//! reference box alone, with its corners rounded as the box's are - and
//! shaped by `corner-shape` -; `inset()` - and `rect()` and `xywh()`,
//! which compute to it -, `circle()`, `ellipse()`, `polygon()`,
//! `path()` and `shape()` laid on one; a picture's alpha - an
//! address's, a gradient's. Each is held in its float's margin box
//! (Shapes 1's 3.1), and grown by `shape-margin` all round.
//!
//! **What a float's lines wrap around** is an `Exclusion` (since 1.73),
//! made as Blink's `ShapeOutsideInfo` makes its shape: in pixels, in
//! floating point, from the reference box's corner - a box, `inset()`,
//! `circle()`, `ellipse()` and `polygon()` as Blink's `BoxShape`,
//! `EllipseShape` and `PolygonShape`; a picture, `path()` and `shape()`
//! as its `RasterShape`, a run of whole pixels a row - with the values
//! as written, physical, turned into the frame the float is laid out
//! in (`frame.zig`). It is asked the stretch it excludes across a band
//! of a line's height (`excluded`), in 64ths cut to the float's margin
//! box as Blink's `ExcludedSegment` cuts it (`reach`). Where it
//! excludes nothing in a band, the float takes no room from the line
//! there; a line that does not fit beside it tries a pixel lower
//! (`line.zig`).
//!
//! `Shape` is a basic shape laid on a box, in its formatting context's
//! coordinates, in 64ths - what `clip-path` and `offset-path` draw.

const std = @import("std");
const css = @import("sdk").css;
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const Frame = box_mod.Frame;
const seam = @import("seam.zig");
const fx_mod = @import("fx.zig");
const motion = @import("motion.zig");
const pictures_mod = @import("pictures.zig");
const sources = @import("sources.zig");
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;

const Box = box_mod.Box;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

pub const Kind = enum(u8) { rect, ellipse, polygon };

pub const Shape = struct {
    kind: Kind,
    /// The box's margin box: left, top, right, bottom.
    clip: [4]i32,
    /// `shape-margin`.
    margin: i32 = 0,
    /// A rectangle - left, top, right, bottom - and its corners' radii,
    /// across and down, top left first.
    rect: [4]i32 = .{ 0, 0, 0, 0 },
    radii: [4][2]i32 = .{ .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } },
    /// An ellipse's centre and radii.
    cx: i32 = 0,
    cy: i32 = 0,
    rx: i32 = 0,
    ry: i32 = 0,
    /// A polygon's corners, in order.
    points: []const [2]i32 = &.{},
};

/// A basic shape `so` on `box`'s reference box `which`, its margin box's
/// corner at (`x`, `y`): for `clip-path` (CSS Masking 1) and
/// `offset-path` (CSS Motion Path 1), which lay the shapes of CSS Shapes
/// on a box; a float's lines wrap around an `Exclusion` (`of`). Null for
/// one not taken.
pub fn shapeOf(l: *flow.Layout, box: *const Box, so: css.ShapeOutside, which: css.ShapeBox, x: i32, y: i32) ?*Shape {
    if (so.kind == .none or so.kind == .path or so.kind == .shape or so.kind == .image) return null;
    const mw = box.margin[left] + box.width + box.margin[right];
    const mh = box.margin[top] + box.height + box.margin[bottom];
    const clip = [4]i32{ x, y, x + mw, y + mh };
    // The reference box.
    var ref = clip;
    if (which != .margin_box) {
        ref = .{ x + box.margin[left], y + box.margin[top], x + box.margin[left] + box.width, y + box.margin[top] + box.height };
        if (which == .padding_box or which == .content_box) {
            ref[0] += box.border[left];
            ref[1] += box.border[top];
            ref[2] -= box.border[right];
            ref[3] -= box.border[bottom];
        }
        if (which == .content_box) {
            ref[0] += box.padding[left];
            ref[1] += box.padding[top];
            ref[2] -= box.padding[right];
            ref[3] -= box.padding[bottom];
        }
    }
    return shapeIn(l, box, so, which, clip, ref);
}

/// A basic shape `so` laid on the reference box `ref` (left, top, right,
/// bottom) of `box`, `clip` its margin box: `shapeOf`'s, and a
/// `border-shape`'s on any box (since 1.73) - `which` naming the box a
/// box alone takes the radii of. Null for one not taken.
pub fn shapeIn(l: *flow.Layout, box: *const Box, so: css.ShapeOutside, which: css.ShapeBox, clip: [4]i32, ref: [4]i32) ?*Shape {
    if (so.kind == .none or so.kind == .path or so.kind == .shape or so.kind == .image) return null;
    const rw = @max(0, ref[2] - ref[0]);
    const rh = @max(0, ref[3] - ref[1]);
    const s = l.pool.create(Shape) orelse return null;
    s.* = .{ .kind = .rect, .clip = clip, .margin = @max(0, l.length(box.style.layout.shape_margin, box.width)) };
    switch (so.kind) {
        .box => {
            s.rect = ref;
            s.radii = boxRadii(l, box, which);
        },
        .inset => {
            s.rect = .{
                ref[0] + l.length(so.lengths[left], rw),
                ref[1] + l.length(so.lengths[top], rh),
                ref[2] - l.length(so.lengths[right], rw),
                ref[3] - l.length(so.lengths[bottom], rh),
            };
            if (so.round_given) {
                for (&s.radii, so.round) |*r, given| {
                    r.* = .{ @max(0, l.length(given.horizontal, rw)), @max(0, l.length(given.vertical, rh)) };
                }
            }
        },
        .circle, .ellipse => {
            s.kind = .ellipse;
            s.cx = ref[0] + l.length(so.at[0], rw);
            s.cy = ref[1] + l.length(so.at[1], rh);
            const cx = s.cx - ref[0];
            const cy = s.cy - ref[1];
            if (so.kind == .circle) {
                // A percentage of the reference box's diagonal over the
                // root of two.
                const diagonal: i32 = @intFromFloat(@sqrt(@as(f64, @floatFromInt(rw)) * @as(f64, @floatFromInt(rw)) + @as(f64, @floatFromInt(rh)) * @as(f64, @floatFromInt(rh))) / std.math.sqrt2);
                const r = radiusOf(l, so.radius[0], so.lengths[0], diagonal, .{ cx, rw - cx, cy, rh - cy }, true);
                s.rx = r;
                s.ry = r;
            } else {
                // Its sides' distances along its axis first, the other
                // axis's after for the corners (since 1.73: the corners
                // were the axis's side's).
                s.rx = radiusOf(l, so.radius[0], so.lengths[0], rw, .{ cx, rw - cx, cy, rh - cy }, false);
                s.ry = radiusOf(l, so.radius[1], so.lengths[1], rh, .{ cy, rh - cy, cx, rw - cx }, false);
            }
        },
        .polygon => {
            s.kind = .polygon;
            const count = so.point_count;
            const given = so.points orelse return null;
            const pts = l.pool.alloc([2]i32, count) orelse return null;
            for (pts, 0..) |*p, i| p.* = .{ ref[0] + l.length(given[2 * i], rw), ref[1] + l.length(given[2 * i + 1], rh) };
            s.points = pts;
        },
        else => return null,
    }
    return s;
}

/// A radius of `circle()` or `ellipse()`: a length-percentage of
/// `basis`, or a side of the reference box - the distances from the
/// centre to its sides being `sides`, left, right, top, bottom; a
/// circle's from all four, an ellipse's from its two.
fn radiusOf(l: *flow.Layout, kind: css.ShapeRadius, value: css.LengthPercentage, basis: i32, sides: [4]i32, circle: bool) i32 {
    const n: usize = if (circle) 4 else 2;
    var least: i32 = std.math.maxInt(i32);
    var most: i32 = 0;
    for (sides[0..n]) |d| {
        least = @min(least, magnitude(d));
        most = @max(most, magnitude(d));
    }
    return switch (kind) {
        .length => @max(0, l.length(value, basis)),
        .closest_side => least,
        .farthest_side => most,
        // The corners: the sides' distances put together.
        .closest_corner, .farthest_corner => blk: {
            const x0 = magnitude(sides[0]);
            const x1 = magnitude(sides[1]);
            const y0 = magnitude(sides[2]);
            const y1 = magnitude(sides[3]);
            const a: f64 = @floatFromInt(if (kind == .closest_corner) @min(x0, x1) else @max(x0, x1));
            const b: f64 = @floatFromInt(if (kind == .closest_corner) @min(y0, y1) else @max(y0, y1));
            break :blk @intFromFloat(@sqrt(a * a + b * b));
        },
    };
}

fn magnitude(d: i32) i32 {
    return if (d < 0) -d else d;
}

/// A box's corners' radii on the reference box `which`: its border
/// radii, grown by its margins for the margin box and shrunk by its
/// borders and paddings for the boxes inside (CSS Backgrounds 3's 5.2).
fn boxRadii(l: *flow.Layout, box: *const Box, which: css.ShapeBox) [4][2]i32 {
    var out: [4][2]i32 = undefined;
    const radius = box.style.edges.radius;
    // The corners' sides, across and down: top left, top right, bottom
    // right, bottom left.
    const across = [4]usize{ left, right, right, left };
    const down = [4]usize{ top, top, bottom, bottom };
    for (&out, 0..) |*r, i| {
        var rx: i32 = @max(0, l.length(radius[i].horizontal, box.width));
        var ry: i32 = @max(0, l.length(radius[i].vertical, box.height));
        switch (which) {
            .margin_box => if (rx > 0 and ry > 0) {
                rx += box.margin[across[i]];
                ry += box.margin[down[i]];
            },
            .border_box => {},
            .padding_box, .content_box => {
                rx = @max(0, rx - box.border[across[i]]);
                ry = @max(0, ry - box.border[down[i]]);
                if (which == .content_box) {
                    rx = @max(0, rx - box.padding[across[i]]);
                    ry = @max(0, ry - box.padding[down[i]]);
                }
            },
        }
        r.* = .{ rx, ry };
    }
    return out;
}

// --- What lines wrap around (since 1.73) ---

/// A float's shape for the lines beside it (CSS Shapes 1's 3.1), as
/// Blink's `ShapeOutsideInfo` makes it: in pixels from the corner of
/// the reference box, grown by `shape-margin` all round where asked.
pub const Exclusion = struct {
    pub const Form = enum(u8) { box, ellipse, polygon, raster };
    kind: Form,
    /// The float's margin box, in its formatting context's 64ths: left,
    /// top, right, bottom.
    clip: [4]i32,
    /// The reference box's corner there, and its height, in 64ths.
    ref: [2]i32,
    ref_height: i32,
    /// `shape-margin`, in pixels.
    margin: f32 = 0,
    /// A box (`BoxShape`): left, top, width, height, and its corners'
    /// radii across and down, top left first round to bottom left.
    rect: [4]f32 = .{ 0, 0, 0, 0 },
    radii: [4][2]f32 = .{ .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } },
    /// Its corners' curvature, in `radii`'s order: the exponent of the
    /// superellipse `corner-shape` makes of each, 2 for a round one
    /// (Blink's `CornerCurvature`).
    curvature: [4]f32 = .{ 2, 2, 2, 2 },
    /// An ellipse's centre and radii.
    cx: f32 = 0,
    cy: f32 = 0,
    rx: f32 = 0,
    ry: f32 = 0,
    /// A polygon's corners, in order.
    points: []const [2]f32 = &.{},
    /// A picture's or a path's runs, a row a pixel (`RasterShape`).
    raster: ?*const Raster = null,

    /// How far the shape reaches across the band from `t` to `b` of
    /// the formatting context: its right-most edge there for a float
    /// at the left (`from_left`), its left-most for one at the right;
    /// null where it excludes nothing there. Blink's `ExcludedSegment`:
    /// the band from the reference box's top, no taller than that box,
    /// and the stretch cut to the margin box.
    pub fn reach(e: *const Exclusion, t: i32, b: i32, from_left: bool) ?i32 {
        if (b <= e.clip[1] or t >= e.clip[3]) return null;
        const offset = t -| e.ref[1];
        const size = @max(0, b -| t);
        if (!e.overlapsBounds(offset, size)) return null;
        const seg = e.excluded(offset, @min(size, e.ref_height)) orelse return null;
        const shift = e.ref[0] - e.clip[0];
        const width = e.clip[2] - e.clip[0];
        const lo = std.math.clamp(seg[0] +| shift, 0, @max(0, width)) +| e.clip[0];
        const hi = std.math.clamp(seg[1] +| shift, 0, @max(0, width)) +| e.clip[0];
        return if (from_left) hi else lo;
    }

    /// Blink's `LineOverlapsShapeMarginBounds`: the band from `from`,
    /// `size` tall, meets the box the shape and its margin lie in.
    fn overlapsBounds(e: *const Exclusion, from: i32, size: i32) bool {
        const bb = e.bounds();
        if (bb[2] <= 0 or bb[3] <= 0) return false;
        return (from < bb[1] +| bb[3] and from +| size > bb[1]) or (size == 0 and from == bb[1]);
    }

    /// The box the shape and its margin lie in, in 64ths from the
    /// reference box's corner: left, top, width, height (Blink's
    /// `ShapeMarginLogicalBoundingBox`).
    fn bounds(e: *const Exclusion) [4]i32 {
        const m = e.margin;
        switch (e.kind) {
            .box => {
                const r = e.rect;
                const grow: f32 = if (m > 0) m else 0;
                // `LogicalRect::EnclosingRect`.
                const x0 = floorUnit(r[0] - grow);
                const y0 = floorUnit(r[1] - grow);
                const x1 = ceilUnit(r[0] + r[2] + grow);
                const y1 = ceilUnit(r[1] + r[3] + grow);
                return .{ x0, y0, x1 - x0, y1 - y0 };
            },
            .ellipse => {
                const rx = e.rx + m;
                const ry = e.ry + m;
                return .{ unit(e.cx - rx), unit(e.cy - ry), unit(rx * 2), unit(ry * 2) };
            },
            .polygon => {
                if (e.points.len < 3) return .{ 0, 0, 0, 0 };
                var lo = e.points[0];
                var hi = e.points[0];
                for (e.points) |q| {
                    lo = .{ @min(lo[0], q[0]), @min(lo[1], q[1]) };
                    hi = .{ @max(hi[0], q[0]), @max(hi[1], q[1]) };
                }
                return .{ unit(lo[0] - m), unit(lo[1] - m), unit(hi[0] - lo[0] + 2 * m), unit(hi[1] - lo[1] + 2 * m) };
            },
            .raster => {
                const r = e.raster orelse return .{ 0, 0, 0, 0 };
                const bb = r.bounds;
                return .{ bb[0] *| seam.unit, bb[1] *| seam.unit, bb[2] *| seam.unit, bb[3] *| seam.unit };
            },
        }
    }

    /// The stretch the shape excludes across the band from `from`,
    /// `size` tall, both in 64ths from the reference box's corner:
    /// left and right, in 64ths, each cut to a 64th towards zero as
    /// Blink's `LineSegment` keeps them; null for none.
    pub fn excluded(e: *const Exclusion, from: i32, size: i32) ?[2]i32 {
        const y1 = toPxF(from);
        const y2 = toPxF(from +| size);
        const seg: [2]f32 = switch (e.kind) {
            .box => e.boxExcluded(from, size, y1, y2) orelse return null,
            .ellipse => e.ellipseExcluded(y1, y2) orelse return null,
            .polygon => e.polygonExcluded(y1, y2) orelse return null,
            .raster => return e.rasterExcluded(from, size),
        };
        return .{ unit(seg[0]), unit(seg[1]) };
    }

    fn boxExcluded(e: *const Exclusion, from: i32, size: i32, y1: f32, y2: f32) ?[2]f32 {
        var r = e.rect;
        var radii = e.radii;
        if (e.margin > 0) {
            // `FloatRoundedRect::OutsetForShapeMargin`: every corner's
            // radii grown by the margin, square ones too.
            r = .{ r[0] - e.margin, r[1] - e.margin, r[2] + 2 * e.margin, r[3] + 2 * e.margin };
            for (&radii) |*c| c.* = .{ c[0] + e.margin, c[1] + e.margin };
        }
        if (r[2] <= 0 or r[3] <= 0 or !e.overlapsBounds(from, size)) return null;
        const x0 = r[0];
        const x1 = r[0] + r[2];
        var curved = false;
        for (radii) |c| {
            if (c[0] > 0 or c[1] > 0) curved = true;
        }
        if (!curved) return .{ x0, x1 };
        // The corners' boxes: top left, top right, bottom right, bottom
        // left; each left, top, width, height.
        const tl = [4]f32{ x0, r[1], radii[0][0], radii[0][1] };
        const tr = [4]f32{ x1 - radii[1][0], r[1], radii[1][0], radii[1][1] };
        const br = [4]f32{ x1 - radii[2][0], r[1] + r[3] - radii[2][1], radii[2][0], radii[2][1] };
        const bl = [4]f32{ x0, r[1] + r[3] - radii[3][1], radii[3][0], radii[3][1] };
        const top_corner_max_y = @max(tl[1] + tl[3], tr[1] + tr[3]);
        const bottom_corner_min_y = @min(bl[1], br[1]);
        if (top_corner_max_y <= bottom_corner_min_y and y1 <= top_corner_max_y and y2 >= bottom_corner_min_y) return .{ x0, x1 };
        var lo = x1;
        var hi = x0;
        if (y1 <= tl[1] + tl[3] and y2 >= bl[1]) lo = x0;
        if (y1 <= tr[1] + tr[3] and y2 >= br[1]) hi = x1;
        for ([2]f32{ y1, y2 }) |y| {
            if (interceptsAt(r, tl, tr, br, bl, e.curvature, y)) |xs| {
                lo = @min(lo, xs[0]);
                hi = @max(hi, xs[1]);
            }
        }
        return .{ lo, hi };
    }

    fn ellipseExcluded(e: *const Exclusion, y1: f32, y2: f32) ?[2]f32 {
        const rx = e.rx + e.margin;
        const ry = e.ry + e.margin;
        if (rx == 0 or ry == 0) return null;
        const t = e.cy - ry;
        const b = e.cy + ry;
        if (y2 < t or y1 >= b) return null;
        var x = rx;
        if (y1 > e.cy or y2 < e.cy) {
            const y = if (y1 > e.cy) y1 - e.cy else y2 - e.cy;
            x = rx * @sqrt(1 - (y * y) / (ry * ry));
        }
        return .{ e.cx - x, e.cx + x };
    }

    fn polygonExcluded(e: *const Exclusion, y1: f32, y2: f32) ?[2]f32 {
        const pts = e.points;
        if (pts.len < 3) return null;
        const m = e.margin;
        var lo = pts[0];
        var hi = pts[0];
        for (pts) |q| {
            lo = .{ @min(lo[0], q[0]), @min(lo[1], q[1]) };
            hi = .{ @max(hi[0], q[0]), @max(hi[1], q[1]) };
        }
        // Blink's `OverlapsYRange` of the polygon's bounds.
        if (!(hi[0] - lo[0] > 0 and hi[1] - lo[1] > 0)) return null;
        if (!(y2 + m >= y1 - m and y2 + m >= lo[1] and y1 - m <= hi[1])) return null;
        var out = Interval{};
        for (pts, 0..) |p, i| {
            const q = pts[(i + 1) % pts.len];
            if (p[1] == q[1]) continue;
            // The edges whose rows meet the band grown by the margin.
            if (@max(p[1], q[1]) < y1 - m or @min(p[1], q[1]) > y2 + m) continue;
            if (m == 0) {
                out.unite(clippedEdge(p, q, .{ 0, 0 }, y1, y2));
            } else {
                const n = inwardNormal(p, q);
                out.unite(clippedEdge(p, q, .{ -n[0] * m, -n[1] * m }, y1, y2));
                out.unite(clippedEdge(p, q, .{ n[0] * m, n[1] * m }, y1, y2));
                out.unite(clippedCircle(p, m, y1, y2));
                out.unite(clippedCircle(q, m, y1, y2));
            }
        }
        if (out.empty()) return null;
        return .{ out.x1, out.x2 };
    }

    fn rasterExcluded(e: *const Exclusion, from: i32, size: i32) ?[2]i32 {
        const r = e.raster orelse return null;
        if (r.bounds[2] <= 0 or r.bounds[3] <= 0) return null;
        // `LayoutUnit::ToInt`: towards zero.
        var y1 = @divTrunc(from, seam.unit);
        var y2 = @divTrunc(from +| size, seam.unit);
        if (y2 < r.bounds[1] or y1 >= r.bounds[1] + r.bounds[3]) return null;
        y1 = @max(y1, r.bounds[1]);
        y2 = @min(y2, r.bounds[1] + r.bounds[3]);
        var out = RunI{};
        if (y1 == y2) {
            out = r.at(y1);
        } else {
            var y = y1;
            while (y < y2) : (y += 1) out.unite(r.at(y));
        }
        if (out.undefinedRun()) return .{ 0, 0 };
        return .{ out.x1 *| seam.unit, out.x2 *| seam.unit };
    }
};

/// A picture's or a path's shape (Blink's `RasterShapeIntervals`): a
/// run of pixels a row - from the first inside to past the last -,
/// rows from `-offset` on, and the box they lie in (left, top, width,
/// height), in whole pixels from the reference box's corner.
pub const Raster = struct {
    rows: []RunI,
    offset: i32,
    bounds: [4]i32 = .{ 0, 0, 0, 0 },
    /// The margin box's size it was made for, in whole pixels (Blink's
    /// `margin_rect_size_`), which bounds how far a margin grows it.
    size: [2]i32 = .{ 0, 0 },

    pub fn at(r: *const Raster, y: i32) RunI {
        const i = y + r.offset;
        if (i < 0 or i >= r.rows.len) return .{};
        return r.rows[@intCast(i)];
    }

    /// `InitializeBounds`: the box the rows that hold a run lie in.
    pub fn fitBounds(r: *Raster) void {
        var any = false;
        var x0: i32 = 0;
        var x1: i32 = 0;
        var y0: i32 = 0;
        var y1: i32 = 0;
        for (r.rows, 0..) |run, i| {
            if (run.emptyRun()) continue;
            const y = @as(i32, @intCast(i)) - r.offset;
            if (!any) {
                x0 = run.x1;
                x1 = run.x2;
                y0 = y;
                any = true;
            }
            x0 = @min(x0, run.x1);
            x1 = @max(x1, run.x2);
            y1 = y + 1;
        }
        r.bounds = if (any) .{ x0, y0, x1 - x0, y1 - y0 } else .{ 0, 0, 0, 0 };
    }

    /// The rows grown by `margin` whole pixels all round (Blink's
    /// `ComputeShapeMarginIntervals`), in `pool`.
    pub fn grown(r: *const Raster, pool: anytype, margin: i32) ?*Raster {
        const size: i32 = @intCast(r.rows.len);
        const out_size: i32 = if (r.offset > margin) size else size - r.offset * 2 + margin * 2;
        const out = pool.create(Raster) orelse return null;
        const rows = pool.alloc(RunI, @intCast(@max(0, out_size))) orelse return null;
        @memset(rows, RunI{});
        out.* = .{ .rows = rows, .offset = @max(margin, r.offset), .size = r.size };
        // `MarginIntervalGenerator`: how far the margin's circle reaches
        // across at each row from its centre.
        const reach_across = pool.alloc(i32, @intCast(margin + 1)) orelse return null;
        for (reach_across, 0..) |*d, k| {
            const kk: i64 = @intCast(k);
            d.* = @intFromFloat(@sqrt(@as(f64, @floatFromInt(@as(i64, margin) * margin - kk * kk))));
        }
        const min_y = -r.offset;
        const max_y = -r.offset + size;
        const b = r.bounds;
        var y = b[1];
        while (y < b[1] + b[3]) : (y += 1) {
            const run = r.at(y);
            if (run.emptyRun()) continue;
            const y0 = @max(min_y, y - margin);
            const y1 = @min(max_y, y + margin + 1);
            var my = y - 1;
            while (my >= y0) : (my -= 1) {
                if (my > b[1] and r.at(my).contains(run)) break;
                out.uniteAt(my, grownRun(run, reach_across, my - y));
            }
            out.uniteAt(y, grownRun(run, reach_across, 0));
            my = y + 1;
            while (my < y1) : (my += 1) {
                if (my < b[1] + b[3] and r.at(my).contains(run)) break;
                out.uniteAt(my, grownRun(run, reach_across, my - y));
            }
        }
        out.fitBounds();
        return out;
    }

    fn uniteAt(r: *Raster, y: i32, run: RunI) void {
        const i = y + r.offset;
        if (i < 0 or i >= r.rows.len) return;
        r.rows[@intCast(i)].unite(run);
    }
};

fn grownRun(run: RunI, reach_across: []const i32, dy: i32) RunI {
    const k: usize = @intCast(if (dy < 0) -dy else dy);
    const d: i32 = if (k >= reach_across.len) 0 else reach_across[k];
    return .{ .x1 = run.x1 - d, .x2 = run.x2 + d };
}

/// A run of whole pixels (`IntShapeInterval`): undefined where `x2` is
/// before `x1`.
pub const RunI = struct {
    x1: i32 = -1,
    x2: i32 = -2,

    fn undefinedRun(r: RunI) bool {
        return r.x2 < r.x1;
    }
    fn emptyRun(r: RunI) bool {
        return r.undefinedRun() or r.x1 == r.x2;
    }
    fn contains(r: RunI, o: RunI) bool {
        if (r.undefinedRun() or o.undefinedRun()) return false;
        return r.x1 <= o.x1 and r.x2 >= o.x2;
    }
    fn unite(r: *RunI, o: RunI) void {
        if (o.undefinedRun()) return;
        if (r.undefinedRun()) {
            r.* = o;
        } else {
            r.* = .{ .x1 = @min(r.x1, o.x1), .x2 = @max(r.x2, o.x2) };
        }
    }
};

/// `FloatShapeInterval`.
const Interval = struct {
    x1: f32 = -1,
    x2: f32 = -2,
    fn undefinedRun(r: Interval) bool {
        return r.x2 < r.x1;
    }
    fn empty(r: Interval) bool {
        return r.undefinedRun() or r.x1 == r.x2;
    }
    fn unite(r: *Interval, o: Interval) void {
        if (o.undefinedRun()) return;
        if (r.undefinedRun()) {
            r.* = o;
        } else {
            r.* = .{ .x1 = @min(r.x1, o.x1), .x2 = @max(r.x2, o.x2) };
        }
    }
};

/// Blink's `ContouredRect::XInterceptsAtY` of a rounded rectangle `r`
/// (left, top, width, height) with its corners' boxes.
fn interceptsAt(r: [4]f32, tl: [4]f32, tr: [4]f32, br: [4]f32, bl: [4]f32, k: [4]f32, y: f32) ?[2]f32 {
    if (y < r[1] or y > r[1] + r[3]) return null;
    const corner = struct {
        fn empty(c: [4]f32) bool {
            return !(c[2] > 0 and c[3] > 0);
        }
    };
    var lo = r[0];
    if (!corner.empty(tl) and y >= tl[1] and y < tl[1] + tl[3]) {
        lo = tl[0] + tl[2] - cornerIntercept(tl[1] + tl[3] - y, tl[2], tl[3], k[0]);
    } else if (!corner.empty(bl) and y >= bl[1] and y <= bl[1] + bl[3]) {
        lo = bl[0] + bl[2] - cornerIntercept(y - bl[1], bl[2], bl[3], k[3]);
    }
    var hi = r[0] + r[2];
    if (!corner.empty(tr) and y >= tr[1] and y <= tr[1] + tr[3]) {
        hi = tr[0] + cornerIntercept(tr[1] + tr[3] - y, tr[2], tr[3], k[1]);
    } else if (!corner.empty(br) and y >= br[1] and y <= br[1] + br[3]) {
        hi = br[0] + cornerIntercept(y - br[1], br[2], br[3], k[2]);
    }
    return .{ lo, hi };
}

/// How far across a corner `w` by `h` of curvature `k` its curve is,
/// `d` from its far edge down (Blink's `CornerRectIntercept`): an
/// ellipse's for a round one, a superellipse's else - a concave one the
/// convex one's mirror.
fn cornerIntercept(d: f32, w: f32, h: f32, k: f32) f32 {
    if (k == 2) return w * @sqrt(1 - (d * d) / (h * h));
    if (k < 1) return w - cornerIntercept(h - d, w, h, 1 / k);
    return w * std.math.pow(f32, 1 - std.math.pow(f32, d / h, k), 1 / k);
}

/// Blink's `InwardEdgeNormal` of the edge from `p` to `q`.
fn inwardNormal(p: [2]f32, q: [2]f32) [2]f32 {
    const dx = q[0] - p[0];
    const dy = q[1] - p[1];
    if (dx == 0) return .{ if (dy > 0) -1 else 1, 0 };
    if (dy == 0) return .{ 0, if (dx > 0) 1 else -1 };
    const len = @sqrt(dx * dx + dy * dy);
    return .{ -dy / len, dx / len };
}

/// Blink's `OffsetPolygonEdge::ClippedEdgeXRange`: the edge from `p` to
/// `q` moved by `d`, across the rows `y1` to `y2`; an edge that only
/// touches the band at one end is none of it.
fn clippedEdge(p0: [2]f32, q0: [2]f32, d: [2]f32, y1: f32, y2: f32) Interval {
    const p = [2]f32{ p0[0] + d[0], p0[1] + d[1] };
    const q = [2]f32{ q0[0] + d[0], q0[1] + d[1] };
    const min_y = @min(p[1], q[1]);
    const max_y = @max(p[1], q[1]);
    const min_x = @min(p[0], q[0]);
    const max_x = @max(p[0], q[0]);
    if (!(y2 >= min_y and y1 <= max_y) or (y1 == max_y and min_y <= y1) or (y2 == min_y and max_y >= y2)) return .{};
    if (y1 <= min_y and y2 >= max_y) return .{ .x1 = min_x, .x2 = max_x };
    const upper = if (p[1] < q[1]) p else q;
    const lower = if (p[1] < q[1]) q else p;
    const xa = if (upper[1] < y1) xIntercept(p, q, y1) else upper[0];
    const xb = if (lower[1] > y2) xIntercept(p, q, y2) else lower[0];
    return .{ .x1 = @min(xa, xb), .x2 = @max(xa, xb) };
}

/// `OffsetPolygonEdge::XIntercept`.
fn xIntercept(p: [2]f32, q: [2]f32, y: f32) f32 {
    if (p[1] == q[1] or p[0] == q[0]) return @min(p[0], q[0]);
    const min_y = @min(p[1], q[1]);
    const max_y = @max(p[1], q[1]);
    if (y == min_y) return if (p[1] < q[1]) p[0] else q[0];
    if (y == max_y) return if (p[1] > q[1]) p[0] else q[0];
    return p[0] + ((y - p[1]) * (q[0] - p[0]) / (q[1] - p[1]));
}

/// Blink's `ClippedCircleXRange`.
fn clippedCircle(c: [2]f32, radius: f32, y1: f32, y2: f32) Interval {
    if (y1 >= c[1] + radius or y2 <= c[1] - radius) return .{};
    if (c[1] >= y1 and c[1] <= y2) return .{ .x1 = c[0] - radius, .x2 = c[0] + radius };
    const y = (if (y2 < c[1]) y2 else y1) - c[1];
    const xi = radius * @sqrt(1 - (y * y) / (radius * radius));
    return .{ .x1 = c[0] - xi, .x2 = c[0] + xi };
}

fn toPxF(v: i32) f32 {
    return @as(f32, @floatFromInt(v)) / seam.unit;
}

/// Pixels to 64ths as Blink's `LayoutUnit(float)`: towards zero,
/// saturated.
fn unit(v: f32) i32 {
    const f = v * seam.unit;
    if (!(f == f)) return 0;
    if (f >= 2147483647.0) return std.math.maxInt(i32);
    if (f <= -2147483648.0) return std.math.minInt(i32);
    return @intFromFloat(f);
}

fn floorUnit(v: f32) i32 {
    return unit(@floor(v * seam.unit) / seam.unit);
}

fn ceilUnit(v: f32) i32 {
    return unit(@ceil(v * seam.unit) / seam.unit);
}

/// A length-percentage in pixels, a percentage of `basis` pixels, in
/// floating point as Blink's `FloatValueForLength`.
fn lengthPx(l: *flow.Layout, value: css.LengthPercentage, basis: f32) f32 {
    return switch (value.kind) {
        .expression => if (value.expression) |e| l.styler.vtable.calc(l.styler.context, e, basis) else 0,
        .length => value.px,
        else => value.px + value.percent * basis / 100,
    };
}

/// The shape a float wraps its lines around: `box` laid out, its margin
/// box placed at (`x`, `y`) in its formatting context - in the frame
/// `f` it is laid out in (`frame.zig`): x along the lines, y along the
/// blocks -, `basis` the width its containing block gives
/// `shape-margin`'s percentages (Blink's `SetPercentageResolution
/// InlineSize`); null where it has none, or one not taken. Kept in
/// `pool`. The shape's values are physical, as written: taken on the
/// reference box as it stands on the page, then turned into the frame,
/// as Blink's `Shape::CreateShape` turns them with its
/// `WritingModeConverter`.
pub fn of(l: *flow.Layout, box: *const Box, x: i32, y: i32, basis: i32, f: Frame) ?*Exclusion {
    const so = box.style.layout.shape_outside;
    if (so.kind == .none) return null;
    // A picture lies on the content box (Blink's `ShapeValue` of an
    // image).
    const which: css.ShapeBox = if (so.kind == .image) .content_box else so.box;
    const mw = box.margin[left] + box.width + box.margin[right];
    const mh = box.margin[top] + box.height + box.margin[bottom];
    const clip = [4]i32{ x, y, x + @max(0, mw), y + @max(0, mh) };
    var ref = clip;
    if (which != .margin_box) {
        ref = .{ x + box.margin[left], y + box.margin[top], x + box.margin[left] + box.width, y + box.margin[top] + box.height };
        if (which == .padding_box or which == .content_box) {
            ref[0] += box.border[left];
            ref[1] += box.border[top];
            ref[2] -= box.border[right];
            ref[3] -= box.border[bottom];
        }
        if (which == .content_box) {
            ref[0] += box.padding[left];
            ref[1] += box.padding[top];
            ref[2] -= box.padding[right];
            ref[3] -= box.padding[bottom];
        }
    }
    const rw_u = @max(0, ref[2] - ref[0]);
    const rh_u = @max(0, ref[3] - ref[1]);
    // The reference box in the frame, and as it stands on the page.
    const lw = toPxF(rw_u);
    const lh = toPxF(rh_u);
    const vertical = f.vertical();
    const pw = if (vertical) lh else lw;
    const ph = if (vertical) lw else lh;
    const e = l.pool.create(Exclusion) orelse return null;
    e.* = .{ .kind = .box, .clip = clip, .ref = .{ ref[0], ref[1] }, .ref_height = rh_u, .margin = @max(0, lengthPx(l, box.style.layout.shape_margin, toPxF(basis))) };
    switch (so.kind) {
        .box => {
            var radii: [4][2]f32 = undefined;
            for (&radii, box.style.edges.radius) |*r, given| r.* = .{ @max(0, lengthPx(l, given.horizontal, pw)), @max(0, lengthPx(l, given.vertical, ph)) };
            // `corner-shape` (Blink's `ContouredBorder`): a corner all
            // but square has no radii; the others' curvature the
            // superellipse's exponent, 2 raised to its parameter.
            var curvature: [4]f32 = .{ 2, 2, 2, 2 };
            if (l.corner_shape) {
                for (&radii, &curvature, box.style.edges.corner_shape) |*r, *k, given| {
                    if (given >= 16) r.* = .{ 0, 0 };
                    if (r[0] > 0 and r[1] > 0) k.* = std.math.pow(f32, 2, std.math.clamp(given, -16, 16));
                }
            }
            constrainRadii(&radii, pw, ph);
            // And smaller still where a corner not convex reaches into
            // the one opposite it (Blink's `RadiiConstraintFactorFor
            // OppositeCorners`).
            if (l.corner_shape) {
                const factor = fx_mod.oppositeCornersFactor(pw, ph, radii, box.style.edges.corner_shape);
                if (factor < 1) for (&radii) |*r| {
                    r.* = .{ r[0] * factor, r[1] * factor };
                };
            }
            e.rect = .{ 0, 0, lw, lh };
            e.radii = turnedRadii(radii, f);
            const turned_k = turnedRadii(.{ .{ curvature[0], 0 }, .{ curvature[1], 0 }, .{ curvature[2], 0 }, .{ curvature[3], 0 } }, f);
            for (&e.curvature, turned_k) |*k, t| k.* = @max(t[0], t[1]);
        },
        .inset => {
            const t = lengthPx(l, so.lengths[top], ph);
            const r = lengthPx(l, so.lengths[right], pw);
            const b = lengthPx(l, so.lengths[bottom], ph);
            const lf = lengthPx(l, so.lengths[left], pw);
            const rect = [4]f32{ lf, t, @max(pw - lf - r, 0), @max(ph - t - b, 0) };
            var radii: [4][2]f32 = @splat(.{ 0, 0 });
            if (so.round_given) {
                for (&radii, so.round) |*rr, given| rr.* = .{ @max(0, lengthPx(l, given.horizontal, pw)), @max(0, lengthPx(l, given.vertical, ph)) };
                constrainRadii(&radii, rect[2], rect[3]);
            }
            e.rect = turnedRect(rect, f, pw, ph);
            e.radii = turnedRadii(radii, f);
        },
        .circle, .ellipse => {
            e.kind = .ellipse;
            const cx = lengthPx(l, so.at[0], pw);
            const cy = lengthPx(l, so.at[1], ph);
            var rx: f32 = 0;
            var ry: f32 = 0;
            if (so.kind == .circle) {
                rx = circleRadius(l, so.radius[0], so.lengths[0], cx, cy, pw, ph);
                ry = rx;
            } else {
                rx = ellipseRadius(l, so.radius[0], so.lengths[0], cx, cy, pw, ph, true);
                ry = ellipseRadius(l, so.radius[1], so.lengths[1], cx, cy, pw, ph, false);
            }
            const c = turnedPoint(.{ cx, cy }, f, pw, ph);
            e.cx = c[0];
            e.cy = c[1];
            e.rx = if (vertical) ry else rx;
            e.ry = if (vertical) rx else ry;
        },
        .polygon => {
            e.kind = .polygon;
            const given = so.points orelse return null;
            const pts = l.pool.alloc([2]f32, so.point_count) orelse return null;
            for (pts, 0..) |*p, i| p.* = turnedPoint(.{ lengthPx(l, given[2 * i], pw), lengthPx(l, given[2 * i + 1], ph) }, f, pw, ph);
            e.points = pts;
        },
        .path, .shape => {
            e.kind = .raster;
            e.raster = pathRaster(l, so, box.zoom, f, pw, ph) orelse return null;
        },
        .image => {
            e.kind = .raster;
            // The margin box from the content box's corner, in whole
            // pixels (`ToPixelSnappedLogicalRect`).
            const mbp_l = box.margin[left] + box.border[left] + box.padding[left];
            const mbp_t = box.margin[top] + box.border[top] + box.padding[top];
            const margin_rect = snapped(-mbp_l, -mbp_t, @max(0, mw), @max(0, mh));
            e.raster = imageRaster(l, box, f, pw, ph, rh_u, margin_rect) orelse return null;
        },
        else => return null,
    }
    if (e.raster) |r| {
        // `RasterShape::MarginIntervals`: grown by the margin in whole
        // pixels, no more than the margin box's diagonal.
        if (e.margin > 0) {
            const most: f32 = @floatFromInt(@max(r.size[0], r.size[1]));
            const m: i32 = @intFromFloat(@min(@ceil(e.margin), most * std.math.sqrt2));
            e.raster = r.grown(l.pool, @max(0, m)) orelse return null;
        }
        e.margin = 0;
    }
    return e;
}

/// A rectangle of 64ths snapped to whole pixels as Blink's
/// `ToPixelSnappedLogicalRect`: left, top, width, height.
fn snapped(x: i32, y: i32, w: i32, h: i32) [4]i32 {
    const x0 = rounded(x);
    const y0 = rounded(y);
    return .{ x0, y0, rounded(x +| w) - x0, rounded(y +| h) - y0 };
}

/// 64ths to whole pixels as `LayoutUnit::Round`: the half up.
fn rounded(v: i32) i32 {
    return @intCast(@divFloor(@as(i64, v) + seam.unit / 2, seam.unit));
}

/// What alpha a raster is scanned from: a buffer of a picture's pixels
/// as it stands on the page, `width` by `height`, a byte each.
const Alpha = struct { bytes: []u8, width: i32, height: i32 };

/// The runs of `alpha` laid on the reference box in frame `f` (Blink's
/// `ExtractIntervalsFromImageData`): the picture at `image` and the
/// margin box at `margin_rect` - left, top, width, height in whole
/// pixels of the frame from the reference box's corner -, rows no lower
/// than `block` pixels, a pixel inside where its alpha is above
/// `threshold` of 255.
fn extract(l: *flow.Layout, alpha: Alpha, image: [4]i32, margin_rect: [4]i32, block: i32, threshold: f32, f: Frame) ?*Raster {
    const t: u8 = @intFromFloat(std.math.clamp(threshold, 0, 1) * 255);
    const min_y = @max(0, @max(margin_rect[1], image[1]));
    const max_y = @min(block, @min(image[1] + image[3], margin_rect[1] + margin_rect[3]));
    const r = l.pool.create(Raster) orelse return null;
    const rows = l.pool.alloc(RunI, @intCast(@max(0, margin_rect[3]))) orelse return null;
    @memset(rows, RunI{});
    r.* = .{ .rows = rows, .offset = -margin_rect[1], .size = .{ margin_rect[2], margin_rect[3] } };
    var y = min_y;
    while (y < max_y) : (y += 1) {
        const b = y - image[1];
        var start: i32 = std.math.maxInt(i32);
        var end: i32 = std.math.minInt(i32);
        var inside = false;
        var x = image[0];
        while (x < image[0] + image[2]) : (x += 1) {
            const i = x - image[0];
            // `LogicalPixelScanner`: the pixel of the picture as it
            // stands on the page.
            const at: [2]i32 = switch (f) {
                .horizontal => .{ i, b },
                .rl => .{ alpha.width - b - 1, i },
                .lr => .{ b, i },
                .lr_up => .{ b, alpha.height - i - 1 },
            };
            var a: u8 = 0;
            if (at[0] >= 0 and at[1] >= 0 and at[0] < alpha.width and at[1] < alpha.height) a = alpha.bytes[@intCast(at[1] * alpha.width + at[0])];
            const above = a > t;
            if (above != inside) {
                if (!inside) start = @min(x, start) else end = x;
            }
            inside = above;
        }
        if (inside) end = image[0] + image[2];
        if (start < end) r.uniteAt(y, .{ .x1 = start, .x2 = end });
    }
    r.fitBounds();
    return r;
}

/// The most pixels a raster shape is made from; a larger one is none,
/// as Blink makes none past its largest picture.
const most_pixels = 1 << 24;

/// A picture's shape - an address's, a gradient's, a colour's - on a
/// float's content box physically `pw` by `ph` pixels (its block size
/// `block` 64ths in frame `f`) and its margin box `margin_rect`, as
/// Blink's `CreateShapeForImage`: the picture at its natural size from
/// the content box's corner - a replaced element's as it shows it -, a
/// gradient as large as the content box.
fn imageRaster(l: *flow.Layout, box: *const Box, f: Frame, pw: f32, ph: f32, block: i32, margin_rect: [4]i32) ?*Raster {
    // Of a `-webkit-cross-fade()` the picture it shows more of (since
    // 1.75, `sources.ofImageSet`).
    const given = box.style.effects.shape_outside_image;
    const image = if (given.kind == .cross_fade) ((sources.ofImageSet(given) orelse return null).image) else given;
    var picture: ?*const pictures_mod.Picture = null;
    // Its size as it stands on the page, in 64ths, and its corner.
    const room = [2]i32{ @intFromFloat(@round(pw * seam.unit)), @intFromFloat(@round(ph * seam.unit)) };
    var size = room;
    var corner = [2]i32{ 0, 0 };
    switch (image.kind) {
        .url => {
            const pictures = l.pictures orelse return null;
            const address = std.mem.span(image.url orelse return null);
            const base: ?[]const u8 = if (image.base) |b| std.mem.span(b) else null;
            // Fetched in CORS mode (1.74): one of another origin its
            // server does not allow the page gives no shape, as Chrome's.
            const had = (pictures.findCors(address, base) catch return null) orelse return null;
            picture = had;
            const as_file = box.style.effects.image_orientation_none;
            size = pictures_mod.concrete(had.naturalAt(as_file, 1), null, null, room);
            if (box.picture != null) {
                const fit = replacedRect(l, box, had, room);
                corner = .{ fit[0], fit[1] };
                size = .{ fit[2], fit[3] };
            }
        },
        .gradient, .colour => {},
        else => return null,
    }
    // Whole pixels (`PhysicalSize::FromSizeFRound`, snapped).
    const phys = snapped(corner[0], corner[1], size[0], size[1]);
    const w = phys[2];
    const h = phys[3];
    if (w <= 0 or h <= 0 or @as(i64, w) * h > most_pixels) return null;
    const bytes = l.memory.alloc(u8, @intCast(w * h)) orelse return null;
    defer l.memory.free(u8, bytes);
    @memset(bytes, 0);
    switch (image.kind) {
        .url => {
            const pictures = l.pictures.?;
            const p = picture.?;
            for (0..@intCast(h)) |yy| for (0..@intCast(w)) |xx| {
                const px: i32 = @intCast(xx);
                const py: i32 = @intCast(yy);
                bytes[yy * @as(usize, @intCast(w)) + xx] = pictures.alphaAt(p, w * seam.unit, h * seam.unit, px * seam.unit + seam.unit / 2, py * seam.unit + seam.unit / 2);
            };
        },
        .colour => @memset(bytes, @intCast(image.colour.argb >> 24)),
        .gradient => gradientAlpha(l, image.gradient orelse return null, bytes, w, h) catch return null,
        else => return null,
    }
    // The picture's rectangle in the frame, from the content box's
    // corner (`WritingModeConverter::ToLogical`).
    const pwi: i32 = rounded(room[0]);
    const phi: i32 = rounded(room[1]);
    const at: [4]i32 = switch (f) {
        .horizontal => phys,
        .rl => .{ phys[1], pwi - phys[0] - w, h, w },
        .lr => .{ phys[1], phys[0], h, w },
        .lr_up => .{ phi - phys[1] - h, phys[0], h, w },
    };
    return extract(l, .{ .bytes = bytes, .width = w, .height = h }, at, margin_rect, @divFloor(block, seam.unit), box.style.layout.shape_image_threshold, f);
}

/// Where a replaced element shows `shown` in its content box `room`
/// (64ths, as it stands on the page): left, top, width, height from the
/// content box's corner, as `object-fit` and `object-position` place it
/// (`Painter.pictureIn`; Blink's `ReplacedContentRect`).
fn replacedRect(l: *flow.Layout, box: *const Box, shown: *const pictures_mod.Picture, room: [2]i32) [4]i32 {
    const e = box.style.effects;
    const w = room[0];
    const h = room[1];
    var size = room;
    const n = shown.naturalAt(e.image_orientation_none, box.density / box.zoom);
    if (n.width > 0 and n.height > 0 and w > 0 and h > 0) {
        const sx = @as(f64, @floatFromInt(w)) / @as(f64, @floatFromInt(n.width));
        const sy = @as(f64, @floatFromInt(h)) / @as(f64, @floatFromInt(n.height));
        const by = struct {
            fn of(v: i32, k: f64) i32 {
                return @intFromFloat(@round(@as(f64, @floatFromInt(v)) * k));
            }
        }.of;
        const contain = [2]i32{ by(n.width, @min(sx, sy)), by(n.height, @min(sx, sy)) };
        const cover = [2]i32{ by(n.width, @max(sx, sy)), by(n.height, @max(sx, sy)) };
        const natural = [2]i32{ n.width, n.height };
        size = switch (e.object_fit) {
            .fill => room,
            .contain => contain,
            .cover => cover,
            .none => natural,
            .scale_down => if (n.width <= contain[0]) natural else contain,
            .cover_scale_down => if (n.width <= cover[0]) natural else cover,
        };
    }
    return .{ l.length(e.object_position.x, w -| size[0]), l.length(e.object_position.y, h -| size[1]), size[0], size[1] };
}

/// A gradient's alpha drawn `w` by `h` pixels into `bytes`: each pixel's
/// at its centre, rounded to a byte, as Skia draws one.
fn gradientAlpha(l: *flow.Layout, g: *const css.Gradient, bytes: []u8, w: i32, h: i32) !void {
    var store = fx_mod.Store{};
    defer store.deinit(l.memory);
    const lengths = struct {
        lay: *flow.Layout,
        pub fn px(s: @This(), value: css.LengthPercentage, basis: f32) f32 {
            return lengthPx(s.lay, value, basis);
        }
    }{ .lay = l };
    const fw: f32 = @floatFromInt(w);
    const fh: f32 = @floatFromInt(h);
    // Not inlined: its frame is the painter's, not this one's.
    const r = try @call(.never_inline, fx_mod.resolveGradient, .{ l.memory, &store, g, fw, fh, lengths });
    const stops = store.stopsOf(r);
    for (0..@intCast(h)) |yy| for (0..@intCast(w)) |xx| {
        const x = @as(f32, @floatFromInt(xx)) + 0.5;
        const y = @as(f32, @floatFromInt(yy)) + 0.5;
        var a: f32 = 0;
        if (r.flat) |pen| {
            a = @as(f32, @floatFromInt(pen >> 24)) / 255;
        } else if (stops.len > 0) {
            var t: f32 = switch (r.kind) {
                .linear => blk: {
                    const dx = r.x2 - r.x1;
                    const dy = r.y2 - r.y1;
                    const len2 = dx * dx + dy * dy;
                    break :blk if (len2 > 0) ((x - r.x1) * dx + (y - r.y1) * dy) / len2 else 0;
                },
                .radial => blk: {
                    if (r.rx <= 0 or r.ry <= 0) break :blk 0;
                    const dx = x - r.cx;
                    const dy = (y - r.cy) * r.rx / r.ry;
                    const d = @sqrt(dx * dx + dy * dy);
                    break :blk if (r.rx - r.r0 > 0) (d - r.r0) / (r.rx - r.r0) else 0;
                },
                .conic => blk: {
                    var deg = std.math.atan2(x - r.cx, -(y - r.cy)) * 180 / std.math.pi;
                    if (deg < 0) deg += 360;
                    const span = r.end - r.start;
                    if (span <= 0) break :blk 0;
                    var rel = deg - r.start;
                    rel -= 360 * @floor(rel / 360);
                    break :blk rel / span;
                },
            };
            if (r.repeating) t -= @floor(t) else t = std.math.clamp(t, 0, 1);
            a = stops[0].colour.a;
            if (t >= stops[stops.len - 1].offset) {
                a = stops[stops.len - 1].colour.a;
            } else for (stops[1..], 1..) |s, k| {
                if (t < s.offset) {
                    const p = stops[k - 1];
                    const span = s.offset - p.offset;
                    a = if (span > 0 and t > p.offset) p.colour.a + (s.colour.a - p.colour.a) * (t - p.offset) / span else p.colour.a;
                    break;
                }
            }
        }
        bytes[yy * @as(usize, @intCast(w)) + xx] = @intFromFloat(@round(std.math.clamp(a, 0, 1) * 255));
    };
}

/// `path()`'s or `shape()`'s shape on a reference box physically `pw`
/// by `ph` pixels, in frame `f`, as Blink's `CreateRasterShapeFromPath`:
/// filled with its fill rule into pixels from the box's corner to the
/// path's far edges, a pixel inside where the path covers any of it;
/// `path()`'s data in CSS pixels, by the box's `zoom` (Blink's
/// `CreateShape` passes the effective zoom), `shape()`'s computed.
fn pathRaster(l: *flow.Layout, so: css.ShapeOutside, zoom: f32, f: Frame, pw: f32, ph: f32) ?*Raster {
    // `shape()` written as path data first, in a room of the heap's.
    const room = l.memory.alloc(u8, 16384) orelse return null;
    defer l.memory.free(u8, room);
    const text: []const u8 = if (so.kind == .path)
        std.mem.span(so.path orelse return null)
    else
        (motion.commandsOutline(l, so, .{ .x = 0, .y = 0, .width = pw, .height = ph }, room) orelse return null).text;
    var poly = Poly{};
    defer poly.deinit(l.memory);
    poly.read(l.memory, text) catch return null;
    if (poly.points.len == 0) return null;
    if (so.kind == .path and zoom != 1) {
        for (poly.points.items()) |*q| q.* = .{ q[0] * zoom, q[1] * zoom };
    }
    var hi = [2]f32{ -std.math.inf(f32), -std.math.inf(f32) };
    for (poly.points.items()) |q| hi = .{ @max(hi[0], q[0]), @max(hi[1], q[1]) };
    const w: i32 = @intFromFloat(@max(0, @ceil(hi[0])));
    const h: i32 = @intFromFloat(@max(0, @ceil(hi[1])));
    if (w <= 0 or h <= 0 or @as(i64, w) * h > most_pixels) return null;
    const bytes = l.memory.alloc(u8, @intCast(w * h)) orelse return null;
    defer l.memory.free(u8, bytes);
    @memset(bytes, 0);
    const crossings = l.memory.alloc(Crossing, 1024) orelse return null;
    defer l.memory.free(Crossing, crossings);
    poly.fill(bytes, w, h, so.fill_rule == .evenodd, crossings);
    const lw = if (f.vertical()) h else w;
    const lh = if (f.vertical()) w else h;
    const rect = [4]i32{ 0, 0, lw, lh };
    return extract(l, .{ .bytes = bytes, .width = w, .height = h }, rect, rect, lh, 0, f);
}

/// A path's contours flattened into lines, in pixels.
const Poly = struct {
    points: List([2]f32) = .{},
    /// Where each contour starts in `points`.
    starts: List(u32) = .{},

    fn deinit(p: *Poly, memory: Memory) void {
        p.points.deinit(memory);
        p.starts.deinit(memory);
    }

    fn moveTo(p: *Poly, memory: Memory, q: [2]f32) !void {
        try p.starts.append(memory, @intCast(p.points.len));
        try p.points.append(memory, q);
    }

    fn lineTo(p: *Poly, memory: Memory, q: [2]f32) !void {
        if (p.starts.len == 0) try p.starts.append(memory, @intCast(p.points.len));
        try p.points.append(memory, q);
    }

    /// SVG path data read and flattened: curves and arcs in short lines.
    fn read(p: *Poly, memory: Memory, text: []const u8) !void {
        var r = Reader{ .s = text };
        var cur = [2]f32{ 0, 0 };
        var start = cur;
        var last_control: ?[2]f32 = null;
        var last_quad: ?[2]f32 = null;
        var cmd: u8 = 0;
        while (true) {
            r.skip();
            if (r.i >= r.s.len) break;
            const c = r.s[r.i];
            if (std.ascii.isAlphabetic(c)) {
                cmd = c;
                r.i += 1;
            } else if (cmd == 0) return error.Bad;
            const rel = std.ascii.isLower(cmd);
            const base = if (rel) cur else [2]f32{ 0, 0 };
            var control: ?[2]f32 = null;
            var quad: ?[2]f32 = null;
            switch (std.ascii.toUpper(cmd)) {
                'M' => {
                    const q = try r.pair(base);
                    try p.moveTo(memory, q);
                    cur = q;
                    start = q;
                    // Pairs after a move are lines.
                    cmd = if (rel) 'l' else 'L';
                },
                'L' => {
                    cur = try r.pair(base);
                    try p.lineTo(memory, cur);
                },
                'H' => {
                    cur[0] = base[0] + try r.number();
                    try p.lineTo(memory, cur);
                },
                'V' => {
                    cur[1] = base[1] + try r.number();
                    try p.lineTo(memory, cur);
                },
                'C', 'S' => {
                    const c1 = if (std.ascii.toUpper(cmd) == 'C') try r.pair(base) else if (last_control) |lc| [2]f32{ 2 * cur[0] - lc[0], 2 * cur[1] - lc[1] } else cur;
                    const c2 = try r.pair(base);
                    const to = try r.pair(base);
                    try p.cubic(memory, cur, c1, c2, to);
                    control = c2;
                    cur = to;
                },
                'Q', 'T' => {
                    const c1 = if (std.ascii.toUpper(cmd) == 'Q') try r.pair(base) else if (last_quad) |lq| [2]f32{ 2 * cur[0] - lq[0], 2 * cur[1] - lq[1] } else cur;
                    const to = try r.pair(base);
                    // As a cubic.
                    const a = [2]f32{ cur[0] + 2.0 / 3.0 * (c1[0] - cur[0]), cur[1] + 2.0 / 3.0 * (c1[1] - cur[1]) };
                    const b = [2]f32{ to[0] + 2.0 / 3.0 * (c1[0] - to[0]), to[1] + 2.0 / 3.0 * (c1[1] - to[1]) };
                    try p.cubic(memory, cur, a, b, to);
                    quad = c1;
                    cur = to;
                },
                'A' => {
                    const rx = @abs(try r.number());
                    const ry = @abs(try r.number());
                    const turn = try r.number();
                    const large = try r.flag();
                    const sweep = try r.flag();
                    const to = try r.pair(base);
                    try p.arc(memory, cur, rx, ry, turn, large, sweep, to);
                    cur = to;
                },
                'Z' => {
                    cur = start;
                    try p.lineTo(memory, cur);
                    // A path goes on from its start after a close.
                    if (p.points.len > 0) try p.moveTo(memory, cur);
                },
                else => return error.Bad,
            }
            last_control = control;
            last_quad = quad;
        }
    }

    fn cubic(p: *Poly, memory: Memory, a: [2]f32, b: [2]f32, c: [2]f32, d: [2]f32) !void {
        const n = 32;
        for (1..n + 1) |k| {
            const t = @as(f32, @floatFromInt(k)) / n;
            const u = 1 - t;
            try p.lineTo(memory, .{
                u * u * u * a[0] + 3 * u * u * t * b[0] + 3 * u * t * t * c[0] + t * t * t * d[0],
                u * u * u * a[1] + 3 * u * u * t * b[1] + 3 * u * t * t * c[1] + t * t * t * d[1],
            });
        }
    }

    /// SVG's arc from `from` to `to` (SVG 2's B.2.4: its centre found
    /// from its ends).
    fn arc(p: *Poly, memory: Memory, from: [2]f32, rx_in: f32, ry_in: f32, turn: f32, large: bool, sweep: bool, to: [2]f32) !void {
        if (rx_in == 0 or ry_in == 0 or (from[0] == to[0] and from[1] == to[1])) return p.lineTo(memory, to);
        const phi = turn * std.math.pi / 180;
        const cs = @cos(phi);
        const sn = @sin(phi);
        const dx = (from[0] - to[0]) / 2;
        const dy = (from[1] - to[1]) / 2;
        const x1 = cs * dx + sn * dy;
        const y1 = -sn * dx + cs * dy;
        var rx = rx_in;
        var ry = ry_in;
        const lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry);
        if (lambda > 1) {
            rx *= @sqrt(lambda);
            ry *= @sqrt(lambda);
        }
        const num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1;
        const den = rx * rx * y1 * y1 + ry * ry * x1 * x1;
        var k = if (den > 0) @sqrt(@max(0, num / den)) else 0;
        if (large == sweep) k = -k;
        const cxp = k * rx * y1 / ry;
        const cyp = -k * ry * x1 / rx;
        const cx = cs * cxp - sn * cyp + (from[0] + to[0]) / 2;
        const cy = sn * cxp + cs * cyp + (from[1] + to[1]) / 2;
        const angle = struct {
            fn of(ux: f32, uy: f32, vx: f32, vy: f32) f32 {
                const a = std.math.atan2(ux * vy - uy * vx, ux * vx + uy * vy);
                return a;
            }
        }.of;
        const t1 = angle(1, 0, (x1 - cxp) / rx, (y1 - cyp) / ry);
        var dt = angle((x1 - cxp) / rx, (y1 - cyp) / ry, (-x1 - cxp) / rx, (-y1 - cyp) / ry);
        if (!sweep and dt > 0) dt -= 2 * std.math.pi;
        if (sweep and dt < 0) dt += 2 * std.math.pi;
        const n: usize = @max(4, @as(usize, @intFromFloat(@ceil(@abs(dt) / (@as(f32, std.math.pi) / 64)))));
        for (1..n + 1) |i| {
            const t = t1 + dt * @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n));
            const ex = rx * @cos(t);
            const ey = ry * @sin(t);
            try p.lineTo(memory, if (i == n) to else .{ cs * ex - sn * ey + cx, sn * ex + cs * ey + cy });
        }
    }

    /// The contours filled into `bytes`, `w` by `h`: 255 at each pixel
    /// any of whose square the fill covers - looked for along sixteen
    /// lines a row -, by the nonzero rule or the even-odd one.
    fn fill(p: *const Poly, bytes: []u8, w: i32, h: i32, evenodd: bool, crossings: []Crossing) void {
        const pts = p.points.items();
        const starts = p.starts.items();
        for (0..@intCast(h)) |row| {
            const ry: f32 = @floatFromInt(row);
            for (0..16) |sub| {
                const y = ry + (@as(f32, @floatFromInt(sub)) + 0.5) / 16;
                var n: usize = 0;
                for (starts, 0..) |s, ci| {
                    const e = if (ci + 1 < starts.len) starts[ci + 1] else @as(u32, @intCast(pts.len));
                    if (e <= s + 1) continue;
                    var i = s;
                    while (i < e) : (i += 1) {
                        const a = pts[i];
                        const b = if (i + 1 < e) pts[i + 1] else pts[s];
                        if (a[1] == b[1]) continue;
                        const lo = @min(a[1], b[1]);
                        const hi = @max(a[1], b[1]);
                        if (y < lo or y >= hi) continue;
                        if (n == crossings.len) break;
                        crossings[n] = .{ .x = a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1]), .dir = if (b[1] > a[1]) 1 else -1 };
                        n += 1;
                    }
                }
                // In order across.
                var k: usize = 1;
                while (k < n) : (k += 1) {
                    const v = crossings[k];
                    var j = k;
                    while (j > 0 and crossings[j - 1].x > v.x) : (j -= 1) crossings[j] = crossings[j - 1];
                    crossings[j] = v;
                }
                var wind: i32 = 0;
                for (crossings[0..n], 0..) |cr, ci| {
                    wind += cr.dir;
                    const in = if (evenodd) @mod(wind, 2) != 0 else wind != 0;
                    if (!in or ci + 1 >= n) continue;
                    const x0 = cr.x;
                    const x1 = crossings[ci + 1].x;
                    if (!(x1 > x0)) continue;
                    var from: i32 = @intFromFloat(@max(0, @floor(x0)));
                    const to: i32 = @intFromFloat(@min(@as(f32, @floatFromInt(w)), @ceil(x1)));
                    while (from < to) : (from += 1) bytes[row * @as(usize, @intCast(w)) + @as(usize, @intCast(from))] = 255;
                }
            }
        }
    }
};

/// Where a row crosses a contour's line, and which way the line goes.
const Crossing = struct { x: f32, dir: i32 };

/// SVG path data read number by number.
const Reader = struct {
    s: []const u8,
    i: usize = 0,

    fn skip(r: *Reader) void {
        while (r.i < r.s.len and (std.ascii.isWhitespace(r.s[r.i]) or r.s[r.i] == ',')) r.i += 1;
    }

    fn number(r: *Reader) !f32 {
        r.skip();
        const from = r.i;
        if (r.i < r.s.len and (r.s[r.i] == '+' or r.s[r.i] == '-')) r.i += 1;
        var dot = false;
        while (r.i < r.s.len) : (r.i += 1) {
            const c = r.s[r.i];
            if (std.ascii.isDigit(c)) continue;
            if (c == '.' and !dot) {
                dot = true;
                continue;
            }
            break;
        }
        if (r.i < r.s.len and (r.s[r.i] == 'e' or r.s[r.i] == 'E')) {
            const keep = r.i;
            r.i += 1;
            if (r.i < r.s.len and (r.s[r.i] == '+' or r.s[r.i] == '-')) r.i += 1;
            if (r.i < r.s.len and std.ascii.isDigit(r.s[r.i])) {
                while (r.i < r.s.len and std.ascii.isDigit(r.s[r.i])) r.i += 1;
            } else r.i = keep;
        }
        if (r.i == from) return error.Bad;
        return std.fmt.parseFloat(f32, r.s[from..r.i]) catch error.Bad;
    }

    fn flag(r: *Reader) !bool {
        r.skip();
        if (r.i >= r.s.len) return error.Bad;
        const c = r.s[r.i];
        if (c != '0' and c != '1') return error.Bad;
        r.i += 1;
        return c == '1';
    }

    fn pair(r: *Reader, base: [2]f32) ![2]f32 {
        const x = try r.number();
        const y = try r.number();
        return .{ base[0] + x, base[1] + y };
    }
};

/// A point on a reference box physically `pw` by `ph` seen in frame
/// `f`: along its lines from their line-left end, along its blocks from
/// their start (Blink's `WritingModeConverter::ToLogical`).
fn turnedPoint(p: [2]f32, f: Frame, pw: f32, ph: f32) [2]f32 {
    return switch (f) {
        .horizontal => p,
        .rl => .{ p[1], pw - p[0] },
        .lr => .{ p[1], p[0] },
        .lr_up => .{ ph - p[1], p[0] },
    };
}

/// A rectangle - left, top, width, height - so seen.
fn turnedRect(r: [4]f32, f: Frame, pw: f32, ph: f32) [4]f32 {
    return switch (f) {
        .horizontal => r,
        .rl => .{ r[1], pw - r[0] - r[2], r[3], r[2] },
        .lr => .{ r[1], r[0], r[3], r[2] },
        .lr_up => .{ ph - r[1] - r[3], r[0], r[3], r[2] },
    };
}

/// A box's corners' radii - top left round to bottom left, across and
/// down - so seen (Blink's `BoxShape::ToLogical`).
fn turnedRadii(r: [4][2]f32, f: Frame) [4][2]f32 {
    const tl = r[0];
    const tr = r[1];
    const br = r[2];
    const bl = r[3];
    const t = struct {
        fn of(c: [2]f32) [2]f32 {
            return .{ c[1], c[0] };
        }
    }.of;
    // Top left, top right, bottom right, bottom left of the frame.
    return switch (f) {
        .horizontal => r,
        .lr => .{ t(tl), t(bl), t(br), t(tr) },
        .rl => .{ t(tr), t(br), t(bl), t(tl) },
        .lr_up => .{ t(bl), t(tl), t(tr), t(br) },
    };
}

/// `FloatRoundedRect::ConstrainRadii`: radii too large for the box all
/// made smaller by as much.
fn constrainRadii(radii: *[4][2]f32, w: f32, h: f32) void {
    var factor: f32 = 1;
    const across = @max(radii[0][0] + radii[1][0], radii[3][0] + radii[2][0]);
    if (across > w) factor = @min(w / across, factor);
    const down = @max(radii[0][1] + radii[3][1], radii[1][1] + radii[2][1]);
    if (down > h) factor = @min(h / down, factor);
    if (factor == 1) return;
    for (radii) |*c| c.* = .{ c[0] * factor, c[1] * factor };
}

/// Blink's `BasicShapeCircle::FloatValueForRadiusInBox`.
fn circleRadius(l: *flow.Layout, kind: css.ShapeRadius, value: css.LengthPercentage, cx: f32, cy: f32, w: f32, h: f32) f32 {
    return switch (kind) {
        .length => @max(0, lengthPx(l, value, @sqrt(w * w + h * h) / std.math.sqrt2)),
        .closest_corner => toCorner(cx, cy, w, h, true),
        .farthest_corner => toCorner(cx, cy, w, h, false),
        .closest_side => @min(@min(@abs(cx), @abs(w - cx)), @min(@abs(cy), @abs(h - cy))),
        .farthest_side => @max(@max(cx, @abs(w - cx)), @max(cy, @abs(h - cy))),
    };
}

/// Blink's `BasicShapeEllipse::ResolveRadii`, across (`across`) or down.
fn ellipseRadius(l: *flow.Layout, kind: css.ShapeRadius, value: css.LengthPercentage, cx: f32, cy: f32, w: f32, h: f32, across: bool) f32 {
    const c = if (across) cx else cy;
    const d = if (across) w else h;
    return switch (kind) {
        .length => @max(0, lengthPx(l, value, d)),
        .closest_corner => toCorner(cx, cy, w, h, true),
        .farthest_corner => toCorner(cx, cy, w, h, false),
        .closest_side => @min(@abs(c), @abs(d - c)),
        .farthest_side => @max(c, @abs(d - c)),
    };
}

/// Blink's `RadiusToCorner`.
fn toCorner(cx: f32, cy: f32, w: f32, h: f32, closest: bool) f32 {
    const dx = if (closest) @min(cx, w - cx) else @max(cx, w - cx);
    const dy = if (closest) @min(cy, h - cy) else @max(cy, h - cy);
    return @sqrt(dx * dx + dy * dy);
}
