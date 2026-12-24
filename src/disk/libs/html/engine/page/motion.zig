// SPDX-License-Identifier: MPL-2.0
//! A box moved along a path (CSS Motion 1): its offset transform, which
//! puts its anchor point where `offset-distance` comes to along
//! `offset-path` and turns it about that point as `offset-rotate` says -
//! the way the path goes there for `auto`, and the angle more. It comes
//! after `translate`, `rotate` and `scale` and before `transform`'s
//! functions (CSS Transforms 2's 7).
//!
//! The paths, as Blink lays them:
//!
//! - `ray()`: a line from where it starts at its angle - 0 up, turning
//!   clockwise -, as long as its size says, measured in the reference
//!   box: to its nearest or farthest side or corner, or to the side it
//!   meets (`sides`). It starts where `at` says in the reference box,
//!   else where `offset-position` does - the middle of it for `normal`,
//!   where the anchor point is laid out for `auto`.
//! - `path()`, and `url()` naming an SVG shape in the page - a `path`,
//!   `line`, `polyline`, `polygon`, `rect`, `circle` or `ellipse` -: its
//!   coordinates from the box's border box's corner as laid out.
//! - A basic shape or a box alone, on the reference box: a circle or an
//!   ellipse from its right going clockwise, a rectangle from its top
//!   left corner's end (radii too large made smaller as for a border), a
//!   polygon from its first point.
//! - `shape()`: its commands in the reference box, from where `from`
//!   says.
//!
//! The reference box is the containing block's - the box it is the
//! padding box of for one positioned absolutely, else the box the box
//! is in, the viewport for the initial containing block -, its border
//! box unless the path names another. Path data is measured through the
//! host (`seam.Paths`, vector.library's `PathLength` and `PathPointAt`);
//! rectangles, ellipses and polygons here, of lines and arcs measured
//! exactly, as Blink's are. A closed path goes round again, an open one
//! is held to its ends; a ray goes on. `ray()`'s `contain` shortens it
//! by half the box's longer side, as Blink does (and WPT's references
//! reckon), to nothing at the least.
//!
//! Not yet: an SVG element moved along a path (svg.datatype's).

const std = @import("std");
const mem = std.mem;
const numeral = @import("numeral");
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const seam = @import("seam.zig");
const shape_mod = @import("shape.zig");
const fx_mod = @import("fx.zig");
const position = @import("position.zig");
const tree = @import("../tree.zig");

const Box = box_mod.Box;
const Node = tree.Node;

const left = box_mod.left;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;

fn toPx(v: i32) f32 {
    return @as(f32, @floatFromInt(v)) / @as(f32, @floatFromInt(seam.unit));
}

/// A rectangle in pixels from the box's border box's corner.
pub const Rect = struct { x: f32, y: f32, width: f32, height: f32 };

/// A path to move along: SVG path data, closed or not, measured by the
/// host; or a closed one of lines and arcs of ellipses, measured here.
/// Built in place by those that make it (`shapeOutline`, `svgOutline`):
/// 2 KB of pieces, not answered by value - each answer was another 2 KB
/// on the stack of `offsetOf` (since 1.57).
const Outline = union(enum) {
    data: Data,
    pieces: Pieces,

    pub const Data = struct { text: []const u8, closed: bool };
};

/// Where an outline is built (`alongOutline`): its path data's room and
/// the outline, taken from the page's memory (since 1.62).
const OutlineRoom = struct {
    room: [8192]u8,
    outline: Outline,
};

/// A line from `a` to `b`, or an arc of the ellipse round `a` with the
/// radii `b`, from the angle `t[0]` to `t[1]` (clockwise, y down).
const Piece = struct {
    arc: bool = false,
    a: [2]f32,
    b: [2]f32,
    t: [2]f32 = .{ 0, 0 },

    fn line(from: [2]f32, to: [2]f32) Piece {
        return .{ .a = from, .b = to };
    }

    fn ellipse(centre: [2]f32, radii: [2]f32, from: f32, to: f32) Piece {
        return .{ .arc = true, .a = centre, .b = radii, .t = .{ from, to } };
    }

    /// Steps an arc is measured in: as many as a full turn's 720 share.
    fn steps(p: Piece) usize {
        return @max(8, @as(usize, @intFromFloat(@ceil(@abs(p.t[1] - p.t[0]) / (2 * std.math.pi) * 720))));
    }

    fn speed(p: Piece, t: f32) f32 {
        return std.math.hypot(p.b[0] * @sin(t), p.b[1] * @cos(t));
    }

    /// How long it is - an arc's by Simpson's rule over its steps -, and
    /// for an arc, the angle where `along` of that comes to.
    fn measure(p: Piece, along: ?f32) struct { length: f32, t: f32 } {
        if (!p.arc) return .{ .length = std.math.hypot(p.b[0] - p.a[0], p.b[1] - p.a[1]), .t = 0 };
        // A circle's length is its angle times its radius.
        if (p.b[0] == p.b[1]) {
            const length = @abs(p.t[1] - p.t[0]) * @abs(p.b[0]);
            const t = if (along) |d| p.t[0] + (if (p.b[0] != 0) d / @abs(p.b[0]) else 0) else p.t[1];
            return .{ .length = length, .t = t };
        }
        const n = p.steps();
        const dt = (p.t[1] - p.t[0]) / @as(f32, @floatFromInt(n));
        var sum: f32 = 0;
        for (0..n) |i| {
            const t0 = p.t[0] + dt * @as(f32, @floatFromInt(i));
            const step = @abs(dt) / 6 * (p.speed(t0) + 4 * p.speed(t0 + dt / 2) + p.speed(t0 + dt));
            if (along) |d| {
                if (sum + step >= d) return .{ .length = sum + step, .t = t0 + dt * (if (step > 0) (d - sum) / step else 0) };
            }
            sum += step;
        }
        return .{ .length = sum, .t = p.t[1] };
    }

    /// The place `along` it, and the way it goes there.
    fn placeAt(p: Piece, along: f32) seam.Paths.Place {
        if (!p.arc) {
            const length = std.math.hypot(p.b[0] - p.a[0], p.b[1] - p.a[1]);
            const share = if (length > 0) along / length else 0;
            return .{
                .x = p.a[0] + (p.b[0] - p.a[0]) * share,
                .y = p.a[1] + (p.b[1] - p.a[1]) * share,
                .angle = std.math.atan2(p.b[1] - p.a[1], p.b[0] - p.a[0]) * 180 / std.math.pi,
            };
        }
        const t = p.measure(along).t;
        return .{
            .x = p.a[0] + p.b[0] * @cos(t),
            .y = p.a[1] + p.b[1] * @sin(t),
            .angle = std.math.atan2(p.b[1] * @cos(t), -p.b[0] * @sin(t)) * 180 / std.math.pi,
        };
    }
};

/// A closed path of pieces, each where the last ends.
const Pieces = struct {
    list: [most]Piece = undefined,
    len: usize = 0,

    const most = 72;

    fn add(ps: *Pieces, p: Piece) bool {
        if (ps.len == most) return false;
        ps.list[ps.len] = p;
        ps.len += 1;
        return true;
    }

    /// Where `distance` comes to along them, round again past their end;
    /// at the end of a piece, the way it goes in.
    fn placeAlong(ps: *const Pieces, l: *flow.Layout, distance: css.LengthPercentage) seam.Paths.Place {
        const list = ps.list[0..ps.len];
        var whole: f32 = 0;
        for (list) |p| whole += p.measure(null).length;
        var along = toPx(l.length(distance, @intFromFloat(@round(whole * seam.unit))));
        if (whole > 0) along = @mod(along, whole) else along = 0;
        var last: ?seam.Paths.Place = null;
        for (list) |p| {
            const length = p.measure(null).length;
            if (length <= 0) continue;
            if (along <= length) {
                var place = p.placeAt(along);
                place.length = whole;
                return place;
            }
            along -= length;
            last = p.placeAt(length);
        }
        var place = last orelse if (list.len > 0) seam.Paths.Place{ .x = list[0].a[0], .y = list[0].a[1] } else seam.Paths.Place{};
        place.length = whole;
        return place;
    }
};

/// The reference box, and the containing block's box it is of - null
/// for the initial containing block - with its border box's corner, in
/// 64ths from the box's.
const Reference = struct { rect: Rect, holder: ?*const Box, corner: [2]i32 };

/// The box's offset transform, in pixels from its border box's corner,
/// its anchor point by `offset-anchor` or else `origin` - its transform
/// origin -: null where it has none, or its path cannot be had. The
/// viewport `viewport` wide and high, in 64ths.
pub fn offsetOf(l: *flow.Layout, paths: ?seam.Paths, box: *const Box, origin: [2]f32, viewport: [2]i32) ?vector.Matrix {
    const e = box.style.effects;
    const op = e.offset_path;
    if (op.kind == .none) return null;
    const w = box.width;
    const h = box.height;
    const anchor: [2]f32 = if (e.offset_anchor.kind == .position)
        .{ toPx(l.length(e.offset_anchor.x, w)), toPx(l.length(e.offset_anchor.y, h)) }
    else
        origin;
    const ref = referenceOf(box, op, viewport);
    const reference = ref.rect;
    var place: [2]f32 = undefined;
    var way: f32 = 0;
    switch (op.kind) {
        .none => return null,
        .ray => {
            const start = startOf(l, box, op, reference);
            const angle = op.ray_angle * std.math.pi / 180;
            const dir = [2]f32{ @sin(angle), -@cos(angle) };
            var length = rayLength(op.ray_size, start, dir, reference);
            // `contain`: shorter by half the box's longer side, as Blink
            // keeps it within - none where that is more.
            if (op.ray_contain) length = @max(0, length - @max(toPx(w), toPx(h)) / 2);
            const along = toPx(l.length(e.offset_distance, @intFromFloat(@round(length * seam.unit))));
            place = .{ start[0] + dir[0] * along, start[1] + dir[1] * along };
            way = op.ray_angle - 90;
        },
        .url, .shape, .box => {
            const found = alongOutline(l, paths, box, ref) orelse return null;
            place = found.place;
            way = found.way;
        },
    }
    const turn = if (e.offset_rotate_auto) way + e.offset_rotate else e.offset_rotate;
    return vector.Matrix.translate(place[0], place[1])
        .then(vector.Matrix.rotate(turn))
        .then(vector.Matrix.translate(-anchor[0], -anchor[1]));
}

/// Where `box`'s `offset-distance` comes to along the outline its
/// `offset-path` - a `url()`, a shape or a box - draws in `ref`, and
/// which way it goes there: null where there is none - nor where the
/// room for the outline cannot be had. Apart from `offsetOf`, which every
/// box with a transform goes through; the room for the outline, 4 KB,
/// taken from the page's memory, not from the stack - a program's, where
/// it hit-tests a page (since 1.62; its frame was some 6 KB).
noinline fn alongOutline(l: *flow.Layout, paths: ?seam.Paths, box: *const Box, ref: Reference) ?struct { place: [2]f32, way: f32 } {
    const e = box.style.effects;
    const op = e.offset_path;
    const reference = ref.rect;
    const scratch = l.memory.create(OutlineRoom) orelse return null;
    defer l.memory.destroy(OutlineRoom, scratch);
    const room = &scratch.room;
    const outline = &scratch.outline;
    // From the box's corner but for `url()`'s, from the reference box's.
    var from = [2]f32{ 0, 0 };
    switch (op.kind) {
        .url => {
            const element = elementOf(box, op.url) orelse return null;
            // What is no SVG shape is as `path("m 0 0")`.
            if (svgOutline(element, room, outline)) {
                from = .{ reference.x, reference.y };
            } else outline.* = .{ .data = .{ .text = "M 0 0", .closed = false } };
        },
        .shape => {
            if (op.shape.kind == .path) {
                const text = mem.span(op.shape.path orelse return null);
                outline.* = .{ .data = .{ .text = text, .closed = isClosed(text) } };
            } else if (op.shape.kind == .shape) {
                outline.* = .{ .data = commandsOutline(l, op.shape, reference, room) orelse return null };
            } else if (!shapeOutline(l, box, shapeAt(box, op.shape, reference), op.box, ref, room, outline)) return null;
        },
        else => if (!shapeOutline(l, box, .{ .kind = .box }, op.box, ref, room, outline)) return null,
    }
    const found = switch (outline.*) {
        .data => |d| measure(l, paths orelse return null, d.text, e.offset_distance, d.closed) orelse return null,
        .pieces => |*ps| ps.placeAlong(l, e.offset_distance),
    };
    return .{ .place = .{ from[0] + found.x, from[1] + found.y }, .way = found.angle };
}

/// Where `offset-distance` comes to along the path `data` draws.
fn measure(l: *flow.Layout, paths: seam.Paths, data: []const u8, distance: css.LengthPercentage, closed: bool) ?seam.Paths.Place {
    if (distance.expression == null and distance.px == 0) return paths.measure(data, distance.percent / 100, true, closed);
    if (distance.expression == null and distance.percent == 0) return paths.measure(data, distance.px, false, closed);
    // A length and a share of the path's: its length first.
    const whole = paths.measure(data, 0, false, closed) orelse return null;
    const along = toPx(l.length(distance, @intFromFloat(@round(whole.length * seam.unit))));
    return paths.measure(data, along, false, closed);
}

/// The reference box: the containing block's box the path names, its
/// border box by default.
fn referenceOf(box: *const Box, op: css.OffsetPath, viewport: [2]i32) Reference {
    const holder: ?*const Box = switch (box.out) {
        .absolute, .fixed => position.containingBlockOf(box),
        else => position.containerOf(box),
    };
    const cb = holder orelse {
        // The initial containing block: the viewport at the page's top.
        const at = position.originIn(box, null);
        return .{ .rect = .{ .x = -toPx(at[0]), .y = -toPx(at[1]), .width = toPx(viewport[0]), .height = toPx(viewport[1]) }, .holder = null, .corner = .{ -at[0], -at[1] } };
    };
    const at = position.originIn(box, cb);
    var r = [4]i32{ 0, 0, cb.width, cb.height };
    switch (op.box) {
        .padding_box, .content_box, .fill_box => {
            r[0] += cb.border[left];
            r[1] += cb.border[top];
            r[2] -= cb.border[left] + cb.border[right];
            r[3] -= cb.border[top] + cb.border[bottom];
            if (op.box != .padding_box) {
                r[0] += cb.padding[left];
                r[1] += cb.padding[top];
                r[2] -= cb.padding[left] + cb.padding[right];
                r[3] -= cb.padding[top] + cb.padding[bottom];
            }
        },
        .margin_box => {
            r[0] -= cb.margin[left];
            r[1] -= cb.margin[top];
            r[2] += cb.margin[left] + cb.margin[right];
            r[3] += cb.margin[top] + cb.margin[bottom];
        },
        else => {},
    }
    return .{ .rect = .{ .x = toPx(r[0] - at[0]), .y = toPx(r[1] - at[1]), .width = toPx(@max(0, r[2])), .height = toPx(@max(0, r[3])) }, .holder = cb, .corner = .{ -at[0], -at[1] } };
}

/// Where a ray starts: `at`, or `offset-position` - the reference box's
/// middle for `normal`, the box's corner as laid out for `auto`.
fn startOf(l: *flow.Layout, box: *const Box, op: css.OffsetPath, r: Rect) [2]f32 {
    const pos = box.style.effects.offset_position;
    const given: ?[2]css.LengthPercentage = if (op.ray_at_given) op.ray_at else switch (pos.kind) {
        .position => .{ pos.x, pos.y },
        .auto => return .{ 0, 0 },
        .normal => .{ .{ .percent = 50, .kind = .percentage }, .{ .percent = 50, .kind = .percentage } },
    };
    const g = given.?;
    return .{
        r.x + toPx(l.length(g[0], @intFromFloat(@round(r.width * seam.unit)))),
        r.y + toPx(l.length(g[1], @intFromFloat(@round(r.height * seam.unit)))),
    };
}

/// How long a ray from `start` the way `dir` goes is, by its size in
/// the reference box.
fn rayLength(size: css.RaySize, start: [2]f32, dir: [2]f32, r: Rect) f32 {
    const sides = [4]f32{ @abs(start[1] - r.y), @abs(r.x + r.width - start[0]), @abs(r.y + r.height - start[1]), @abs(start[0] - r.x) };
    switch (size) {
        .closest_side => return @min(@min(sides[0], sides[1]), @min(sides[2], sides[3])),
        .farthest_side => return @max(@max(sides[0], sides[1]), @max(sides[2], sides[3])),
        .closest_corner, .farthest_corner => {
            var near = std.math.inf(f32);
            var far: f32 = 0;
            for ([_][2]f32{ .{ r.x, r.y }, .{ r.x + r.width, r.y }, .{ r.x + r.width, r.y + r.height }, .{ r.x, r.y + r.height } }) |c| {
                const d = std.math.hypot(c[0] - start[0], c[1] - start[1]);
                near = @min(near, d);
                far = @max(far, d);
            }
            return if (size == .closest_corner) near else far;
        },
        .sides => {
            // From inside the box to the side the ray leaves it by;
            // nothing from outside it.
            if (start[0] < r.x or start[0] > r.x + r.width or start[1] < r.y or start[1] > r.y + r.height) return 0;
            var t = std.math.inf(f32);
            if (dir[0] > 1e-6) t = @min(t, (r.x + r.width - start[0]) / dir[0]);
            if (dir[0] < -1e-6) t = @min(t, (r.x - start[0]) / dir[0]);
            if (dir[1] > 1e-6) t = @min(t, (r.y + r.height - start[1]) / dir[1]);
            if (dir[1] < -1e-6) t = @min(t, (r.y - start[1]) / dir[1]);
            return if (std.math.isInf(t)) 0 else t;
        },
    }
}

/// A circle or an ellipse with no `at` of its own centred where
/// `offset-position` says: in the reference box, at the box's corner
/// for `auto`, in the middle of the reference box for `normal`.
fn shapeAt(box: *const Box, so: css.ShapeOutside, r: Rect) css.ShapeOutside {
    if (so.at_given or (so.kind != .circle and so.kind != .ellipse)) return so;
    var placed = so;
    const pos = box.style.effects.offset_position;
    switch (pos.kind) {
        .normal => {},
        .position => placed.at = .{ pos.x, pos.y },
        .auto => placed.at = .{ .{ .px = -r.x }, .{ .px = -r.y } },
    }
    return placed;
}

/// A basic shape `so` - or a box alone - laid on the reference box, in
/// `into`: as pieces, or as SVG path data in pixels from the box's
/// border box's corner, into `room`; false where it has none.
fn shapeOutline(l: *flow.Layout, box: *const Box, so_given: css.ShapeOutside, which_given: css.GeometryBox, ref: Reference, room: []u8, into: *Outline) bool {
    const which: css.ShapeBox = switch (which_given) {
        .padding_box => .padding_box,
        .content_box, .fill_box => .content_box,
        .margin_box => .margin_box,
        else => .border_box,
    };
    // The initial containing block's box alone: a rectangle.
    var so = so_given;
    if (so.kind == .box and ref.holder == null) so = .{ .kind = .inset };
    const found = if (so.kind == .box) blk: {
        // A box alone: the holder's, its corners rounded as they are.
        const h = ref.holder.?;
        break :blk shape_mod.shapeOf(l, h, so, which, ref.corner[0] - h.margin[left], ref.corner[1] - h.margin[top]);
    } else blk: {
        // A shape on a box as large as the reference box, at its place.
        const r = ref.rect;
        var stand = Box{ .kind = .block, .style = box.style };
        stand.width = @intFromFloat(@round(r.width * seam.unit));
        stand.height = @intFromFloat(@round(r.height * seam.unit));
        break :blk shape_mod.shapeOf(l, &stand, so, .border_box, @intFromFloat(@round(r.x * seam.unit)), @intFromFloat(@round(r.y * seam.unit)));
    };
    const s = found orelse return false;
    into.* = .{ .pieces = .{} };
    const ps = &into.pieces;
    switch (s.kind) {
        .rect => {
            const x0 = toPx(s.rect[0]);
            const y0 = toPx(s.rect[1]);
            const x1 = toPx(s.rect[2]);
            const y1 = toPx(s.rect[3]);
            var rad: [4][2]f32 = undefined;
            for (&rad, s.radii) |*c, given| c.* = .{ toPx(given[0]), toPx(given[1]) };
            // Radii too large for a side all made smaller by as much
            // (CSS Backgrounds 3's 5.5).
            var f: f32 = 1;
            const across = x1 - x0;
            const down = y1 - y0;
            for ([_][3]f32{ .{ across, rad[0][0], rad[1][0] }, .{ across, rad[3][0], rad[2][0] }, .{ down, rad[0][1], rad[3][1] }, .{ down, rad[1][1], rad[2][1] } }) |side| {
                if (side[1] + side[2] > 0) f = @min(f, side[0] / (side[1] + side[2]));
            }
            if (f < 1) {
                for (&rad) |*c| c.* = .{ c[0] * f, c[1] * f };
            }
            // A box's corners shaped (`corner-shape`, since 1.73): its
            // outline as they draw it, from the top left corner's end.
            if (so.kind == .box and l.corner_shape) {
                const h = ref.holder.?;
                const round = fx_mod.Round{ .x = x0, .y = y0, .width = across, .height = down, .radii = rad, .shape = h.style.edges.corner_shape };
                if (round.isShaped()) {
                    // In memory, not on the stack.
                    const pts = l.memory.alloc([2]f32, 256) orelse return false;
                    defer l.memory.free([2]f32, pts);
                    const n = fx_mod.contourPoints(round, pts);
                    var out = Writer{ .room = room };
                    for (pts[0..n], 0..) |q, i| out.print("{s} {d:.3} {d:.3} ", .{ if (i == 0) "M" else "L", q[0], q[1] });
                    out.print("Z", .{});
                    into.* = .{ .data = .{ .text = out.written() orelse return false, .closed = true } };
                    return true;
                }
            }
            const pi: f32 = std.math.pi;
            // From the top left corner's end, clockwise.
            _ = ps.add(.line(.{ x0 + rad[0][0], y0 }, .{ x1 - rad[1][0], y0 }));
            _ = ps.add(.ellipse(.{ x1 - rad[1][0], y0 + rad[1][1] }, rad[1], -pi / 2, 0));
            _ = ps.add(.line(.{ x1, y0 + rad[1][1] }, .{ x1, y1 - rad[2][1] }));
            _ = ps.add(.ellipse(.{ x1 - rad[2][0], y1 - rad[2][1] }, rad[2], 0, pi / 2));
            _ = ps.add(.line(.{ x1 - rad[2][0], y1 }, .{ x0 + rad[3][0], y1 }));
            _ = ps.add(.ellipse(.{ x0 + rad[3][0], y1 - rad[3][1] }, rad[3], pi / 2, pi));
            _ = ps.add(.line(.{ x0, y1 - rad[3][1] }, .{ x0, y0 + rad[0][1] }));
            _ = ps.add(.ellipse(.{ x0 + rad[0][0], y0 + rad[0][1] }, rad[0], pi, 3 * pi / 2));
        },
        .ellipse => _ = ps.add(.ellipse(.{ toPx(s.cx), toPx(s.cy) }, .{ toPx(s.rx), toPx(s.ry) }, 0, 2 * std.math.pi)),
        .polygon => {
            if (s.points.len + 1 > Pieces.most) {
                // Too many for pieces: as path data, measured by the host.
                var out = Writer{ .room = room };
                for (s.points, 0..) |q, i| out.print("{s} {d} {d} ", .{ if (i == 0) "M" else "L", toPx(q[0]), toPx(q[1]) });
                out.print("Z", .{});
                into.* = .{ .data = .{ .text = out.written() orelse return false, .closed = true } };
                return true;
            }
            for (s.points, 0..) |q, i| {
                const next = s.points[(i + 1) % s.points.len];
                _ = ps.add(.line(.{ toPx(q[0]), toPx(q[1]) }, .{ toPx(next[0]), toPx(next[1]) }));
            }
        },
    }
    return true;
}

/// `shape()`'s commands as SVG path data, its points in the reference
/// box `r` - across of its width, down of its height -, `to` from its
/// corner, `by` from where the last ended.
pub fn commandsOutline(l: *flow.Layout, so: css.ShapeOutside, r: Rect, room: []u8) ?Outline.Data {
    const commands = (so.commands orelse return null)[0..so.command_count];
    const w: i32 = @intFromFloat(@round(r.width * seam.unit));
    const h: i32 = @intFromFloat(@round(r.height * seam.unit));
    const diagonal: i32 = @intFromFloat(@round(std.math.hypot(r.width, r.height) / std.math.sqrt2 * seam.unit));
    const across = struct {
        fn of(lay: *flow.Layout, v: css.LengthPercentage, basis: i32) f32 {
            return toPx(lay.length(v, basis));
        }
    }.of;
    var out = Writer{ .room = room };
    // Where `from` puts its start.
    var at = [2]f32{ r.x, r.y };
    if (so.point_count >= 1) {
        const from = (so.points orelse return null)[0..2];
        at = .{ r.x + across(l, from[0], w), r.y + across(l, from[1], h) };
    }
    out.print("M {d} {d} ", .{ at[0], at[1] });
    var start = at;
    var closed = false;
    for (commands) |c| {
        closed = false;
        const from = at;
        var to = at;
        switch (c.verb) {
            .hline => to[0] = (if (c.by) from[0] else r.x) + across(l, c.point[0], w),
            .vline => to[1] = (if (c.by) from[1] else r.y) + across(l, c.point[0], h),
            .close => {},
            else => {
                const base = if (c.by) from else [2]f32{ r.x, r.y };
                to = .{ base[0] + across(l, c.point[0], w), base[1] + across(l, c.point[1], h) };
            },
        }
        // A control point: a position in the box, or from the start, the
        // end or the box's corner.
        var controls: [2][2]f32 = undefined;
        for (0..c.control_count) |i| {
            const base: [2]f32 = if (c.control_absolute[i]) .{ r.x, r.y } else switch (c.control_anchor[i]) {
                .start => from,
                .end => to,
                .origin => .{ r.x, r.y },
            };
            controls[i] = .{ base[0] + across(l, c.control[2 * i], w), base[1] + across(l, c.control[2 * i + 1], h) };
        }
        switch (c.verb) {
            .move => {
                out.print("M {d} {d} ", .{ to[0], to[1] });
                start = to;
            },
            .line, .hline, .vline => out.print("L {d} {d} ", .{ to[0], to[1] }),
            .curve => if (c.control_count >= 2)
                out.print("C {d} {d} {d} {d} {d} {d} ", .{ controls[0][0], controls[0][1], controls[1][0], controls[1][1], to[0], to[1] })
            else
                out.print("Q {d} {d} {d} {d} ", .{ controls[0][0], controls[0][1], to[0], to[1] }),
            .smooth => if (c.control_count >= 1)
                out.print("S {d} {d} {d} {d} ", .{ controls[0][0], controls[0][1], to[0], to[1] })
            else
                out.print("T {d} {d} ", .{ to[0], to[1] }),
            .arc => {
                const rx = across(l, c.radius[0], if (c.radius_two) w else diagonal);
                const ry = if (c.radius_two) across(l, c.radius[1], h) else rx;
                out.print("A {d} {d} {d} {d} {d} {d} {d} ", .{ rx, ry, c.rotate, @intFromBool(c.large), @intFromBool(c.clockwise), to[0], to[1] });
            },
            .close => {
                out.print("Z ", .{});
                to = start;
                closed = true;
            },
        }
        at = to;
    }
    return .{ .text = out.written() orelse return null, .closed = closed };
}

/// Path data written into a room of the caller's; nothing where it does
/// not fit.
const Writer = struct {
    room: []u8,
    len: usize = 0,
    full: bool = false,

    /// The numbers in the fewest digits that read back as them, by
    /// numeral.library.
    fn print(w: *Writer, comptime format: []const u8, args: anytype) void {
        if (w.full) return;
        const done = numeral.bufPrint(w.room[w.len..], format, args) orelse {
            w.full = true;
            return;
        };
        w.len += done.len;
    }

    fn written(w: *const Writer) ?[]const u8 {
        return if (w.full) null else w.room[0..w.len];
    }
};

/// Whether path data ends its last contour by closing it.
fn isClosed(data: []const u8) bool {
    const kept = mem.trimEnd(u8, data, " \t\r\n\x0C");
    return kept.len > 0 and (kept[kept.len - 1] == 'z' or kept[kept.len - 1] == 'Z');
}

/// The outline of the SVG `<clipPath>` a box's `clip-path: url(#id)`
/// names, as path data in its user space - the box's border box's
/// pixels from its corner, as Blink lays a box's clip path out - into
/// `room`, and whether it is filled even-odd (`clip-rule`; since 1.73).
/// Only an HTML element's, and a `<clipPath>` of user space units with
/// one shape in it, a path, a line, a polyline, a polygon or a
/// rectangle, neither of them transformed nor styled; null for any
/// other.
pub fn clipPathData(box: *const Box, room: []u8) ?struct { text: []const u8, evenodd: bool } {
    // An HTML element's: an SVG one's (a foreignObject) is in its
    // svg's user space.
    const own = box.node orelse return null;
    if (own.space != tree.NS_HTML or box.foreign != null) return null;
    const element = elementOf(box, box.style.effects.clip_path.url) orelse return null;
    if (element.space != tree.NS_SVG or !mem.eql(u8, mem.span(element.name orelse return null), "clipPath")) return null;
    if (tree.attributeValue(element, "transform") != null or tree.attributeValue(element, "style") != null) return null;
    if (tree.attributeValue(element, "clipPathUnits")) |units| {
        if (!mem.eql(u8, mem.trim(u8, units, " \t\r\n"), "userSpaceOnUse")) return null;
    }
    var only: ?*const Node = null;
    var child = element.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != tree.ELEMENT) continue;
        if (only != null) return null;
        only = c;
    }
    const shape = only orelse return null;
    for ([_][]const u8{ "transform", "style", "class", "id" }) |name| {
        if (tree.attributeValue(shape, name) != null) return null;
    }
    var outline: Outline = undefined;
    if (!svgOutline(shape, room, &outline)) return null;
    const data = switch (outline) {
        .data => |d| d,
        .pieces => return null,
    };
    const rule = mem.trim(u8, tree.attributeValue(shape, "clip-rule") orelse "nonzero", " \t\r\n");
    return .{ .text = data.text, .evenodd = mem.eql(u8, rule, "evenodd") };
}

/// The element `url(#id)` names in the box's document.
fn elementOf(box: *const Box, url: ?[*:0]const u8) ?*const Node {
    const address = mem.trim(u8, mem.span(url orelse return null), " ");
    if (address.len < 2 or address[0] != '#') return null;
    var root: *const Node = box.node orelse return null;
    while (root.parent) |p| root = p;
    return tree.findId(root, address[1..]);
}

/// An SVG shape element's outline, in its own units taken as pixels, in
/// `into`; false for none.
fn svgOutline(n: *const Node, room: []u8, into: *Outline) bool {
    if (n.space != tree.NS_SVG) return false;
    const name = mem.span(n.name orelse return false);
    var out = Writer{ .room = room };
    var closed = true;
    if (mem.eql(u8, name, "path")) {
        const d = tree.attributeValue(n, "d") orelse return false;
        into.* = .{ .data = .{ .text = d, .closed = isClosed(d) } };
        return true;
    } else if (mem.eql(u8, name, "line")) {
        closed = false;
        out.print("M {d} {d} L {d} {d}", .{ number(n, "x1"), number(n, "y1"), number(n, "x2"), number(n, "y2") });
    } else if (mem.eql(u8, name, "polyline") or mem.eql(u8, name, "polygon")) {
        const points = tree.attributeValue(n, "points") orelse return false;
        closed = name.len == "polygon".len;
        out.print("M {s}", .{points});
        if (closed) out.print(" Z", .{});
    } else if (mem.eql(u8, name, "rect")) {
        const x = number(n, "x");
        const y = number(n, "y");
        out.print("M {d} {d} H {d} V {d} H {d} Z", .{ x, y, x + number(n, "width"), y + number(n, "height"), x });
    } else if (mem.eql(u8, name, "circle") or mem.eql(u8, name, "ellipse")) {
        const rx = if (name.len == "circle".len) number(n, "r") else number(n, "rx");
        const ry = if (name.len == "circle".len) rx else number(n, "ry");
        into.* = .{ .pieces = .{} };
        _ = into.pieces.add(.ellipse(.{ number(n, "cx"), number(n, "cy") }, .{ rx, ry }, 0, 2 * std.math.pi));
        return true;
    } else return false;
    into.* = .{ .data = .{ .text = out.written() orelse return false, .closed = closed } };
    return true;
}

/// An attribute's number, 0 where it has none.
fn number(n: *const Node, name: []const u8) f32 {
    const text = mem.trim(u8, tree.attributeValue(n, name) orelse return 0, " \t\r\n");
    const unitless = mem.trimEnd(u8, text, "px");
    return numeral.readSingle(unitless) orelse 0;
}
