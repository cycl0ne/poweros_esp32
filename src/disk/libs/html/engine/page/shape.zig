// SPDX-License-Identifier: MIT
//! The shapes lines wrap around beside a float (CSS Shapes 1's
//! `shape-outside` and `shape-margin`): a reference box alone, with its
//! corners rounded as the box's are; `inset()` - and `rect()` and
//! `xywh()`, which compute to it -, `circle()`, `ellipse()` and
//! `polygon()` laid on one. Each is held in its float's margin box
//! (Shapes 1's 3.1), and grown by `shape-margin` all round.
//!
//! A shape is kept in its formatting context's coordinates, in 64ths,
//! and asked one thing: how far it reaches across a band of a line's
//! height (`reach`). Where it reaches nothing in a band, the float takes
//! no room from the line there.
//!
//! Not yet: `path()`, `shape()` and a picture's alpha, whose floats
//! keep their margin boxes.

const std = @import("std");
const css = @import("sdk").css;
const box_mod = @import("box.zig");
const flow = @import("flow.zig");

const Box = box_mod.Box;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

pub const Kind = enum(u8) { rect, ellipse, polygon };

pub const Shape = struct {
    kind: Kind,
    /// The float's margin box, which the shape is held in: left, top,
    /// right, bottom.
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

    /// How far the shape reaches across the band from `t` to `b`: its
    /// right-most edge there for a float at the left (`from_left`), its
    /// left-most for one at the right; null where it is not in the band.
    pub fn reach(s: *const Shape, t: i32, b: i32, from_left: bool) ?i32 {
        if (b <= s.clip[1] or t >= s.clip[3]) return null;
        const edge = switch (s.kind) {
            .rect => s.rectReach(t, b, from_left),
            .ellipse => s.ellipseReach(t, b, from_left),
            .polygon => s.polygonReach(t, b, from_left),
        } orelse return null;
        // Held in the margin box.
        return if (from_left) @min(edge, s.clip[2]) else @max(edge, s.clip[0]);
    }

    fn rectReach(s: *const Shape, t: i32, b: i32, from_left: bool) ?i32 {
        const m = s.margin;
        const x0 = s.rect[0] - m;
        const y0 = s.rect[1] - m;
        const x1 = s.rect[2] + m;
        const y1 = s.rect[3] + m;
        if (b <= y0 or t >= y1 or x1 <= x0) return null;
        // The corners on the side lines meet: a left float's right ones.
        const upper = if (from_left) s.radii[1] else s.radii[0];
        const lower = if (from_left) s.radii[2] else s.radii[3];
        const ru = [2]i32{ if (upper[0] > 0 or m > 0) upper[0] + m else 0, if (upper[1] > 0 or m > 0) upper[1] + m else 0 };
        const rl = [2]i32{ if (lower[0] > 0 or m > 0) lower[0] + m else 0, if (lower[1] > 0 or m > 0) lower[1] + m else 0 };
        const tt = @max(t, y0);
        const bb = @min(b, y1);
        // The straight part of the side, where the band holds any of it.
        const straight_top = y0 + ru[1];
        const straight_bottom = y1 - rl[1];
        var inset: i32 = 0;
        if (bb > straight_top and tt < straight_bottom) {
            inset = 0;
        } else if (bb <= straight_top) {
            // In the upper corner: nearest its centre at the band's
            // bottom.
            inset = cornerInset(ru, straight_top - bb);
        } else {
            inset = cornerInset(rl, tt - straight_bottom);
        }
        return if (from_left) x1 - inset else x0 + inset;
    }

    fn ellipseReach(s: *const Shape, t: i32, b: i32, from_left: bool) ?i32 {
        const rx = s.rx + s.margin;
        const ry = s.ry + s.margin;
        if (rx <= 0 or ry <= 0) return null;
        if (b <= s.cy - ry or t >= s.cy + ry) return null;
        const y = std.math.clamp(s.cy, t, b);
        const dy = @as(f64, @floatFromInt(y - s.cy)) / @as(f64, @floatFromInt(ry));
        const dx: i32 = @intFromFloat(@as(f64, @floatFromInt(rx)) * @sqrt(@max(0, 1 - dy * dy)));
        return if (from_left) s.cx + dx else s.cx - dx;
    }

    fn polygonReach(s: *const Shape, t_in: i32, b_in: i32, from_left: bool) ?i32 {
        const pts = s.points;
        if (pts.len < 3) return null;
        const t = t_in - s.margin;
        const b = b_in + s.margin;
        var best: ?i32 = null;
        for (pts, 0..) |p, i| {
            const q = pts[(i + 1) % pts.len];
            const lo = @min(p[1], q[1]);
            const hi = @max(p[1], q[1]);
            // The band holds its top, not its bottom: an edge lying
            // along the bottom is the next band's.
            if (hi < t or lo >= b) continue;
            // The edge's part in the band: its ends there.
            const ends = [2]i32{ @max(lo, t), @min(hi, b) };
            for (ends) |y| {
                const x = if (q[1] == p[1]) (if (from_left) @max(p[0], q[0]) else @min(p[0], q[0])) else blk: {
                    const f = @as(f64, @floatFromInt(y - p[1])) / @as(f64, @floatFromInt(q[1] - p[1]));
                    break :blk p[0] + @as(i32, @intFromFloat(f * @as(f64, @floatFromInt(q[0] - p[0]))));
                };
                if (best == null or (from_left and x > best.?) or (!from_left and x < best.?)) best = x;
            }
        }
        const edge = best orelse return null;
        return if (from_left) edge + s.margin else edge - s.margin;
    }
};

/// How far in a rounded corner of radii `r` is from its straight side,
/// `d` above (or below) where its curve meets the straight part.
fn cornerInset(r: [2]i32, d: i32) i32 {
    if (r[0] <= 0 or r[1] <= 0) return 0;
    if (d >= r[1]) return r[0];
    const f = @as(f64, @floatFromInt(d)) / @as(f64, @floatFromInt(r[1]));
    return r[0] - @as(i32, @intFromFloat(@as(f64, @floatFromInt(r[0])) * @sqrt(@max(0, 1 - f * f))));
}

/// The shape of a float laid out, its margin box placed at (`x`, `y`)
/// in its formatting context; null where it has none of its own, or
/// one not drawn yet. Kept in `pool`.
pub fn of(l: *flow.Layout, box: *const Box, x: i32, y: i32) ?*Shape {
    const so = box.style.layout.shape_outside;
    return shapeOf(l, box, so, so.box, x, y);
}

/// A basic shape `so` on `box`'s reference box `which`, its margin box's
/// corner at (`x`, `y`): for `shape-outside`, and for `clip-path`
/// (CSS Masking 1), which lays the same shapes on a box. Null for one
/// not taken yet.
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
                s.rx = radiusOf(l, so.radius[0], so.lengths[0], rw, .{ cx, rw - cx, 0, 0 }, false);
                s.ry = radiusOf(l, so.radius[1], so.lengths[1], rh, .{ cy, rh - cy, 0, 0 }, false);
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
