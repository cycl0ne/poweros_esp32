// SPDX-License-Identifier: MIT
//! What a page paints beyond squares of colour, text and pictures (the
//! plan's row 8, E39): boxes with rounded corners, gradients, shadows,
//! and groups - what a stacking context with an effect holds, drawn by
//! itself and then laid down as one: less opaque, transformed, cut to
//! its rounded box.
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

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const vector = sdk.vector;
const memory_mod = @import("../memory.zig");
const seam = @import("seam.zig");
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

    pub fn isSquare(r: Round) bool {
        for (r.radii) |c| if (c[0] > 0 and c[1] > 0) return false;
        return true;
    }

    /// The radii made smaller, all by one factor, where two on a side
    /// add up to more than the side (CSS Backgrounds 3 §5.5).
    pub fn fitted(r: Round) Round {
        var out = r;
        var f: f32 = 1;
        const sums = [4]struct { f32, f32 }{
            .{ r.radii[0][0] + r.radii[1][0], r.width },
            .{ r.radii[1][1] + r.radii[2][1], r.height },
            .{ r.radii[2][0] + r.radii[3][0], r.width },
            .{ r.radii[3][1] + r.radii[0][1], r.height },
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
        return out;
    }

    /// Inside borders `widths` wide - top, right, bottom, left -, each
    /// radius less the border's width beside it.
    pub fn inner(r: Round, widths: [4]f32) Round {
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
};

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
    clip: ?Round = null,
};

/// A background's gradient: copies of it, the first with its corner at
/// (`x`, `y`) and the others every `step_x` across and `step_y` down -
/// none more that way where a step is 0 -, each `gradient.width` by
/// `gradient.height`; within `clip` where it is rounded.
pub const Tiles = struct {
    gradient: Gradient,
    x: f32,
    y: f32,
    step_x: f32 = 0,
    step_y: f32 = 0,
    clip: ?Round = null,
};

pub const Effect = union(enum) {
    round: RoundFill,
    tiles: Tiles,
    shadow: Shadow,
    group: Group,
};

/// What the items of a display list draw beyond what an item holds.
pub const Store = struct {
    effects: List(Effect) = .{},
    stops: List(vector.Stop) = .{},

    pub fn clear(s: *Store) void {
        s.effects.clear();
        s.stops.clear();
    }

    pub fn deinit(s: *Store, memory: Memory) void {
        s.effects.deinit(memory);
        s.stops.deinit(memory);
    }

    /// An effect kept: its index.
    pub fn add(s: *Store, memory: Memory, e: Effect) Error!u32 {
        try s.effects.append(memory, e);
        return @intCast(s.effects.len - 1);
    }

    pub fn stopsOf(s: *const Store, g: Gradient) []const vector.Stop {
        return s.stops.items()[g.stops[0]..][0..g.stops[1]];
    }
};

// --- gradients ----------------------------------------------------------------------

fn colourOf(pen: Pen) vector.Colour {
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
            out.start = g.angle + lo;
            out.end = g.angle + hi;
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
                try store.stops.append(memory, .{ .offset = (a.at + span * t - lo) / (hi - lo), .colour = mixed(a.pen, b.pen, mix) });
            }
            continue;
        }
        if (s.hint) continue;
        try store.stops.append(memory, .{ .offset = (s.at - lo) / (hi - lo), .colour = colourOf(s.pen) });
    }
    out.stops = .{ @intCast(start), @intCast(store.stops.len - start) };
    return out;
}

/// `a` and `b` mixed, `t` of `b`, premultiplied as CSS mixes them.
fn mixed(a: Pen, b: Pen, t: f32) vector.Colour {
    const ca = colourOf(a);
    const cb = colourOf(b);
    const alpha = ca.a + (cb.a - ca.a) * t;
    if (alpha <= 0) return .{ .r = 0, .g = 0, .b = 0, .a = 0 };
    return .{
        .r = (ca.r * ca.a + (cb.r * cb.a - ca.r * ca.a) * t) / alpha,
        .g = (ca.g * ca.a + (cb.g * cb.a - ca.g * ca.a) * t) / alpha,
        .b = (ca.b * ca.a + (cb.b * cb.a - ca.b * ca.a) * t) / alpha,
        .a = alpha,
    };
}

fn conicDegrees(lp: css.LengthPercentage) f32 {
    return lp.px + lp.percent * 3.6;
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
    vb.ClearPath(path);
    vb.AddRect(path, &.{ .x = 0, .y = 0, .width = g.width, .height = g.height }, 0, 0);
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
            const turn = g.end - g.start;
            paint.start_angle = 0;
            paint.end_angle = if (turn > 0) turn else 360;
            paint.matrix = vector.Matrix.translate(g.cx, g.cy).then(vector.Matrix.rotate(g.start - 90));
        },
    }
    _ = vb.FillPath(canvas, path, &to_canvas, &paint, vector.RULE_NONZERO);
}

/// The most copies of a gradient drawn for one item.
const most_copies = 4096;

/// A background's gradient drawn on a canvas `width` by `height` pens,
/// its pen (0, 0) at (`ox`, `oy`) from the item's corner: each copy
/// that reaches onto it.
pub fn drawTiles(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, t: Tiles, ox: f32, oy: f32, width: u32, height: u32) void {
    const g = t.gradient;
    if (g.width <= 0 or g.height <= 0) return;
    var clipped = false;
    if (t.clip) |c| {
        vb.ClearPath(path);
        addRound(vb, path, c, ox, oy);
        if (vb.PushClip(canvas, path, null, vector.RULE_NONZERO) != 0) return;
        clipped = true;
    }
    defer if (clipped) vb.PopClip(canvas);
    const across = copies(t.x, t.step_x, g.width, ox, @floatFromInt(width));
    const down = copies(t.y, t.step_y, g.height, oy, @floatFromInt(height));
    var drawn: u32 = 0;
    var j = down[0];
    while (j <= down[1]) : (j += 1) {
        var i = across[0];
        while (i <= across[1]) : (i += 1) {
            if (drawn == most_copies) return;
            drawn += 1;
            const at_x = t.x + @as(f32, @floatFromInt(i)) * t.step_x - ox;
            const at_y = t.y + @as(f32, @floatFromInt(j)) * t.step_y - oy;
            drawGradient(vb, canvas, path, store, g, vector.Matrix.translate(at_x, at_y));
        }
    }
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
pub fn draw(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, store: *const Store, e: Effect, ox: f32, oy: f32, width: u32, height: u32) void {
    switch (e) {
        .round => |f| drawRound(vb, canvas, path, f, ox, oy),
        .tiles => |t| drawTiles(vb, canvas, path, store, t, ox, oy, width, height),
        .shadow => |s| drawShadow(vb, canvas, path, s, ox, oy, width, height),
        .group => {},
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
    const c = r.radii;
    vb.MoveTo(path, x0 + c[0][0], y0);
    vb.LineTo(path, x1 - c[1][0], y0);
    if (c[1][0] > 0 and c[1][1] > 0) vb.CubicTo(path, x1 - c[1][0] * (1 - kappa), y0, x1, y0 + c[1][1] * (1 - kappa), x1, y0 + c[1][1]);
    vb.LineTo(path, x1, y1 - c[2][1]);
    if (c[2][0] > 0 and c[2][1] > 0) vb.CubicTo(path, x1, y1 - c[2][1] * (1 - kappa), x1 - c[2][0] * (1 - kappa), y1, x1 - c[2][0], y1);
    vb.LineTo(path, x0 + c[3][0], y1);
    if (c[3][0] > 0 and c[3][1] > 0) vb.CubicTo(path, x0 + c[3][0] * (1 - kappa), y1, x0, y1 - c[3][1] * (1 - kappa), x0, y1 - c[3][1]);
    vb.LineTo(path, x0, y0 + c[0][1]);
    if (c[0][0] > 0 and c[0][1] > 0) vb.CubicTo(path, x0, y0 + c[0][1] * (1 - kappa), x0 + c[0][0] * (1 - kappa), y0, x0 + c[0][0], y0);
    vb.ClosePath(path);
}

/// A rounded fill drawn on a canvas whose pen (0, 0) is the page's
/// pixel (`ox`, `oy`): a border's sides each within the four corners'
/// diagonals it lies between.
pub fn drawRound(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, f: RoundFill, ox: f32, oy: f32) void {
    const ring = f.inner != null;
    const same = for (f.colours[1..]) |c| {
        if (c != f.colours[0]) break false;
    } else true;
    if (!ring or same) {
        vb.ClearPath(path);
        addRound(vb, path, f.outer, ox, oy);
        if (f.inner) |in| addRound(vb, path, in, ox, oy);
        _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(f.colours[0]) }, vector.RULE_EVENODD);
        return;
    }
    const o = f.outer;
    const in = f.inner.?;
    // Each side's part: between the outer and inner corners' points.
    const outer_pts = [4][2]f32{ .{ o.x, o.y }, .{ o.x + o.width, o.y }, .{ o.x + o.width, o.y + o.height }, .{ o.x, o.y + o.height } };
    const inner_pts = [4][2]f32{ .{ in.x, in.y }, .{ in.x + in.width, in.y }, .{ in.x + in.width, in.y + in.height }, .{ in.x, in.y + in.height } };
    for (0..4) |side| {
        if (f.colours[side] >> 24 == 0) continue;
        const a = side;
        const b = (side + 1) % 4;
        // The diagonals carried on outwards, so a round corner's curve
        // is all inside the part.
        const ca = extend(inner_pts[a], outer_pts[a]);
        const cb = extend(inner_pts[b], outer_pts[b]);
        vb.ClearPath(path);
        vb.MoveTo(path, inner_pts[a][0] - ox, inner_pts[a][1] - oy);
        vb.LineTo(path, ca[0] - ox, ca[1] - oy);
        vb.LineTo(path, cb[0] - ox, cb[1] - oy);
        vb.LineTo(path, inner_pts[b][0] - ox, inner_pts[b][1] - oy);
        vb.ClosePath(path);
        if (vb.PushClip(canvas, path, null, vector.RULE_NONZERO) != 0) continue;
        vb.ClearPath(path);
        addRound(vb, path, o, ox, oy);
        addRound(vb, path, in, ox, oy);
        _ = vb.FillPath(canvas, path, null, &.{ .colour = colourOf(f.colours[side]) }, vector.RULE_EVENODD);
        vb.PopClip(canvas);
    }
}

/// From `from` through `to` and as far again.
fn extend(from: [2]f32, to: [2]f32) [2]f32 {
    return .{ to[0] + (to[0] - from[0]) * 2, to[1] + (to[1] - from[1]) * 2 };
}

// --- shadows ----------------------------------------------------------------------------

/// How far a shadow's blur reaches past its shape, in pixels.
pub fn blurReach(blur: f32) f32 {
    return @ceil(blur * 1.5);
}

/// A shadow drawn on a canvas `width` by `height` pens whose pen (0, 0)
/// is the page's pixel (`ox`, `oy`).
pub fn drawShadow(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, s: Shadow, ox: f32, oy: f32, width: u32, height: u32) void {
    const all = vector.Rect{ .x = 0, .y = 0, .width = @floatFromInt(width), .height = @floatFromInt(height) };
    // Where it is seen: outside the box, or inside it.
    vb.ClearPath(path);
    if (!s.inset) vb.AddRect(path, &all, 0, 0);
    addRound(vb, path, s.box, ox, oy);
    if (vb.PushClip(canvas, path, null, vector.RULE_EVENODD) != 0) return;
    defer vb.PopClip(canvas);
    const blurred = s.blur > 0 and vb.PushLayer(canvas, 1) == 0;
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
    const layered = vb.PushLayer(canvas, 1) == 0;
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

/// A group's pens - `width` by `height`, `bytes_per_row` from one row
/// to the next, their (0, 0) at (`sx`, `sy`) from the group's corner -
/// laid onto `canvas`, whose (0, 0) is at (`ox`, `oy`) from it: cut to
/// its rounded box, transformed, as opaque as it says.
pub fn drawGroup(vb: anytype, canvas: *vector.Canvas, path: *vector.Path, source: [*]const Pen, width: u32, height: u32, bytes_per_row: u32, sx: f32, sy: f32, g: Group, ox: f32, oy: f32) void {
    const to_canvas = vector.Matrix.translate(-ox, -oy).then(g.matrix orelse vector.Matrix{});
    var clipped = false;
    if (g.clip) |c| {
        vb.ClearPath(path);
        addRound(vb, path, c, 0, 0);
        clipped = vb.PushClip(canvas, path, &to_canvas, vector.RULE_NONZERO) == 0;
    }
    defer if (clipped) vb.PopClip(canvas);
    vb.ClearPath(path);
    vb.AddRect(path, &.{ .x = sx, .y = sy, .width = @floatFromInt(width), .height = @floatFromInt(height) }, 0, 0);
    const paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .opacity = g.opacity,
        .image = source,
        .image_width = width,
        .image_height = height,
        .image_bytes_per_row = bytes_per_row,
        .matrix = vector.Matrix.translate(sx, sy),
    };
    _ = vb.FillPath(canvas, path, &to_canvas, &paint, vector.RULE_NONZERO);
}

/// Left, top, right and bottom, in whole pixels.
pub const Span = [4]i32;

/// The part of a group's own pixels that can land within `clip` under
/// its transform, within `reach` - what it may hold at all -, all from
/// the group's corner; null where none can.
pub fn groupSource(g: Group, clip: Span, reach: Span) ?Span {
    var out = clip;
    if (g.matrix) |m| {
        const inv = m.invert() orelse return null;
        out = outward(transformedBounds(inv, @floatFromInt(clip[0]), @floatFromInt(clip[1]), @floatFromInt(clip[2] - clip[0]), @floatFromInt(clip[3] - clip[1])));
    }
    out = .{ @max(out[0], reach[0]), @max(out[1], reach[1]), @min(out[2], reach[2]), @min(out[3], reach[3]) };
    // Nothing past its rounded box shows.
    if (g.clip) |c| {
        const b = outward(.{ c.x, c.y, c.width, c.height });
        out = .{ @max(out[0], b[0]), @max(out[1], b[1]), @min(out[2], b[2]), @min(out[3], b[3]) };
    }
    if (out[2] <= out[0] or out[3] <= out[1]) return null;
    return out;
}

/// Where a group's pixels `source` land, from its corner, within `clip`;
/// null where nowhere.
pub fn groupDestination(g: Group, source: Span, clip: Span) ?Span {
    var out = source;
    if (g.matrix) |m| out = outward(transformedBounds(m, @floatFromInt(source[0]), @floatFromInt(source[1]), @floatFromInt(source[2] - source[0]), @floatFromInt(source[3] - source[1])));
    out = .{ @max(out[0], clip[0]), @max(out[1], clip[1]), @min(out[2], clip[2]), @min(out[3], clip[3]) };
    if (out[2] <= out[0] or out[3] <= out[1]) return null;
    return out;
}

/// The whole pixels a box `x`, `y`, `width` by `height` touches.
fn outward(b: [4]f32) Span {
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
    const source = groupSource(g, .{ 0, 0, 100, 50 }, .{ -1000, -1000, 1000, 1000 }).?;
    try testing.expectEqual(Span{ 0, 0, 50, 25 }, source);
    try testing.expectEqual(Span{ 0, 0, 100, 50 }, groupDestination(g, source, .{ 0, 0, 100, 50 }).?);
    // Cut to its rounded box: nothing past it.
    const cut = Group{ .clip = .{ .x = 10, .y = 10, .width = 20, .height = 20 } };
    try testing.expectEqual(Span{ 10, 10, 30, 30 }, groupSource(cut, .{ 0, 0, 100, 100 }, .{ -1000, -1000, 1000, 1000 }).?);
    // One that flattens the plane shows nothing.
    try testing.expectEqual(@as(?Span, null), groupSource(.{ .matrix = vector.Matrix.scale(0, 1) }, .{ 0, 0, 10, 10 }, .{ -100, -100, 100, 100 }));
}
