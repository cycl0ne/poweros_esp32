// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

//! What a scroll bar's part (`custom_bars`) is painted with beyond its
//! background colour and its borders, a pixel at a time as the bar is
//! drawn (since 1.79, r41's review): its background's gradients, its
//! box shadows - outside it and inset -, its outline. As Chrome 159
//! paints a part (`LayoutCustomScrollbarPart`, a box painted as any
//! box is): its `opacity` and its `filter` not, a part being no layer.
//! What is drawn outside the bar is cut off at the bar's edges: the
//! bar is drawn again alone where it changes.

const std = @import("std");
const css = @import("sdk").css;

/// A rectangle with its corners rounded, in pixels: each corner's
/// horizontal and vertical radius, top left, top right, bottom right,
/// bottom left.
pub const Rounded = struct {
    x: f32,
    y: f32,
    w: f32,
    h: f32,
    r: [4][2]f32,

    pub fn inside(s: *const Rounded, px: f32, py: f32) bool {
        if (px < s.x or py < s.y or px >= s.x + s.w or py >= s.y + s.h) return false;
        const cx = [4]f32{ s.x + s.r[0][0], s.x + s.w - s.r[1][0], s.x + s.w - s.r[2][0], s.x + s.r[3][0] };
        const cy = [4]f32{ s.y + s.r[0][1], s.y + s.r[1][1], s.y + s.h - s.r[2][1], s.y + s.h - s.r[3][1] };
        const out_x = [4]bool{ px < cx[0], px > cx[1], px > cx[2], px < cx[3] };
        const out_y = [4]bool{ py < cy[0], py < cy[1], py > cy[2], py > cy[3] };
        for (0..4) |i| {
            if (!out_x[i] or !out_y[i] or s.r[i][0] <= 0 or s.r[i][1] <= 0) continue;
            const dx = (px - cx[i]) / s.r[i][0];
            const dy = (py - cy[i]) / s.r[i][1];
            if (dx * dx + dy * dy > 1) return false;
        }
        return true;
    }

    /// Of 16 points in the pixel at (`px`, `py`), how many are in it.
    pub fn cover(s: *const Rounded, px: i32, py: i32) u32 {
        const x0: f32 = @floatFromInt(px);
        const y0: f32 = @floatFromInt(py);
        if (x0 + 1 <= s.x or y0 + 1 <= s.y or x0 >= s.x + s.w or y0 >= s.y + s.h) return 0;
        // Wholly in it, clear of its corners: all.
        const left_r = @max(s.r[0][0], s.r[3][0]);
        const right_r = @max(s.r[1][0], s.r[2][0]);
        const top_r = @max(s.r[0][1], s.r[1][1]);
        const bottom_r = @max(s.r[2][1], s.r[3][1]);
        if (x0 >= s.x and y0 >= s.y and x0 + 1 <= s.x + s.w and y0 + 1 <= s.y + s.h) {
            const clear_x = x0 >= s.x + left_r and x0 + 1 <= s.x + s.w - right_r;
            const clear_y = y0 >= s.y + top_r and y0 + 1 <= s.y + s.h - bottom_r;
            if (clear_x or clear_y) return 16;
        }
        var n: u32 = 0;
        for (0..4) |i| {
            for (0..4) |j| {
                const fx = x0 + (@as(f32, @floatFromInt(i)) + 0.5) / 4;
                const fy = y0 + (@as(f32, @floatFromInt(j)) + 0.5) / 4;
                if (s.inside(fx, fy)) n += 1;
            }
        }
        return n;
    }

    /// It `by` in on each side - top, right, bottom, left -, each radius
    /// less the sides it is between.
    pub fn inset(s: Rounded, by: [4]f32) Rounded {
        var o = Rounded{ .x = s.x + by[3], .y = s.y + by[0], .w = @max(0, s.w - by[1] - by[3]), .h = @max(0, s.h - by[0] - by[2]), .r = s.r };
        const hx = [4]usize{ 3, 1, 1, 3 };
        const vy = [4]usize{ 0, 0, 2, 2 };
        for (0..4) |i| {
            o.r[i][0] = @max(0, s.r[i][0] - by[hx[i]]);
            o.r[i][1] = @max(0, s.r[i][1] - by[vy[i]]);
        }
        return o;
    }

    /// It `d` out on every side (in for `d` below 0), moved by (`dx`,
    /// `dy`): a shadow's spread, an outline's offset - its rounded
    /// corners as much rounder, the square ones square (CSS
    /// Backgrounds 3 §7.1.1).
    pub fn grown(s: Rounded, d: f32, dx: f32, dy: f32) Rounded {
        var o = Rounded{ .x = s.x - d + dx, .y = s.y - d + dy, .w = @max(0, s.w + 2 * d), .h = @max(0, s.h + 2 * d), .r = s.r };
        for (&o.r) |*r| {
            if (r[0] <= 0 or r[1] <= 0) continue;
            r[0] = @max(0, r[0] + d);
            r[1] = @max(0, r[1] + d);
        }
        return o;
    }

    /// How far a point is outside it, in pixels: less than 0 inside -
    /// its corners taken as circles of their smaller radius.
    fn distance(s: *const Rounded, px: f32, py: f32) f32 {
        const left = px < s.x + s.w / 2;
        const top = py < s.y + s.h / 2;
        const i: usize = if (top) (if (left) 0 else 1) else (if (left) 3 else 2);
        const rad = @min(@min(s.r[i][0], s.r[i][1]), @min(s.w, s.h) / 2);
        const hw = s.w / 2 - rad;
        const hh = s.h / 2 - rad;
        const qx = @abs(px - (s.x + s.w / 2)) - hw;
        const qy = @abs(py - (s.y + s.h / 2)) - hh;
        const out = @sqrt(@max(qx, 0) * @max(qx, 0) + @max(qy, 0) * @max(qy, 0));
        return out + @min(@max(qx, qy), 0) - rad;
    }

    /// How much of the pixel at (`px`, `py`) it covers, 0 to 1, blurred
    /// by `blur` pixels - a Gaussian of half that, as Skia blurs a
    /// shadow.
    pub fn blurred(s: *const Rounded, px: i32, py: i32, blur: f32) f32 {
        if (blur <= 0) return @as(f32, @floatFromInt(s.cover(px, py))) / 16;
        const sigma = blur / 2;
        if (s.w <= 0 or s.h <= 0) return 0;
        const fx = @as(f32, @floatFromInt(px)) + 0.5;
        const fy = @as(f32, @floatFromInt(py)) + 0.5;
        const square = for (s.r) |r| {
            if (r[0] > 0 and r[1] > 0) break false;
        } else true;
        if (square) {
            // A rectangle's blur: the two directions' apart.
            return along(fx, s.x, s.x + s.w, sigma) * along(fy, s.y, s.y + s.h, sigma);
        }
        const d = s.distance(fx, fy);
        return 0.5 * (1 - erf(d / (sigma * std.math.sqrt2)));
    }
};

fn along(p: f32, a: f32, b: f32, sigma: f32) f32 {
    const k = sigma * std.math.sqrt2;
    return @max(0, 0.5 * (erf((b - p) / k) - erf((a - p) / k)));
}

/// The error function, within 1.5e-7 (Abramowitz and Stegun 7.1.26).
fn erf(x: f32) f32 {
    const sign: f32 = if (x < 0) -1 else 1;
    const a = @abs(x);
    const t = 1 / (1 + 0.3275911 * a);
    const y = 1 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * @exp(-a * a);
    return sign * y;
}

/// A colour, its alpha with its components (`over`'s), from 0 to 1.
pub const Premul = struct {
    r: f32 = 0,
    g: f32 = 0,
    b: f32 = 0,
    a: f32 = 0,

    pub fn of(c: u32) Premul {
        const a: f32 = @as(f32, @floatFromInt(c >> 24)) / 255;
        return .{
            .r = @as(f32, @floatFromInt((c >> 16) & 0xFF)) / 255 * a,
            .g = @as(f32, @floatFromInt((c >> 8) & 0xFF)) / 255 * a,
            .b = @as(f32, @floatFromInt(c & 0xFF)) / 255 * a,
            .a = a,
        };
    }

    pub fn scaled(p: Premul, k: f32) Premul {
        return .{ .r = p.r * k, .g = p.g * k, .b = p.b * k, .a = p.a * k };
    }

    /// `top` over it.
    pub fn under(p: Premul, top: Premul) Premul {
        const k = 1 - top.a;
        return .{ .r = top.r + p.r * k, .g = top.g + p.g * k, .b = top.b + p.b * k, .a = top.a + p.a * k };
    }

    fn mix(p: Premul, q: Premul, t: f32) Premul {
        return .{ .r = p.r + (q.r - p.r) * t, .g = p.g + (q.g - p.g) * t, .b = p.b + (q.b - p.b) * t, .a = p.a + (q.a - p.a) * t };
    }

    pub fn argb(p: Premul) u32 {
        if (p.a <= 0) return 0;
        const a = @min(p.a, 1);
        const ch = struct {
            fn of(v: f32, alpha: f32) u32 {
                return @intFromFloat(@round(std.math.clamp(v / alpha, 0, 1) * 255));
            }
        };
        const a8: u32 = @intFromFloat(@round(a * 255));
        return a8 << 24 | ch.of(p.r, a) << 16 | ch.of(p.g, a) << 8 | ch.of(p.b, a);
    }
};

fn colourOf(style: *const css.Style, c: css.Colour) u32 {
    return if (c.current) style.text.color.argb else c.argb;
}

/// The most stops of a gradient read; those after are left out.
const most_stops = 32;

/// A gradient laid out on a box `w` by `h` pixels: its stops where they
/// are on its line - as shares of the line's length -, the line.
pub const Laid = struct {
    g: *const css.Gradient,
    count: u32 = 0,
    at: [most_stops]f32 = undefined,
    w: f32,
    h: f32,
    /// A linear one's direction and its line's length; a radial one's
    /// centre and radii; a conic one's centre.
    dir: [2]f32 = .{ 0, 1 },
    length: f32 = 1,
    centre: [2]f32 = .{ 0, 0 },
    radii: [2]f32 = .{ 1, 1 },

    pub fn init(g: *const css.Gradient, w: f32, h: f32) Laid {
        var l = Laid{ .g = g, .w = w, .h = h };
        switch (g.kind) {
            .linear => {
                const deg: f32 = if (g.corner == .none) g.angle else blk: {
                    const diag = std.math.radiansToDegrees(std.math.atan2(h, w));
                    break :blk switch (g.corner) {
                        .top_right => diag,
                        .bottom_right => 180 - diag,
                        .bottom_left => 180 + diag,
                        .top_left => 360 - diag,
                        .none => unreachable,
                    };
                };
                const rad = std.math.degreesToRadians(deg);
                l.dir = .{ @sin(rad), -@cos(rad) };
                l.length = @abs(w * @sin(rad)) + @abs(h * @cos(rad));
                l.centre = .{ w / 2, h / 2 };
            },
            .radial => {
                const cx = g.at[0].of(w);
                const cy = g.at[1].of(h);
                l.centre = .{ cx, cy };
                const sx = [2]f32{ @abs(cx), @abs(w - cx) };
                const sy = [2]f32{ @abs(cy), @abs(h - cy) };
                const near = [2]f32{ @min(sx[0], sx[1]), @min(sy[0], sy[1]) };
                const far = [2]f32{ @max(sx[0], sx[1]), @max(sy[0], sy[1]) };
                if (g.circle) {
                    const r = switch (g.extent) {
                        .closest_side => @min(near[0], near[1]),
                        .farthest_side => @max(far[0], far[1]),
                        .closest_corner => @sqrt(near[0] * near[0] + near[1] * near[1]),
                        .farthest_corner => @sqrt(far[0] * far[0] + far[1] * far[1]),
                        .size => g.size[0].of(0),
                    };
                    l.radii = .{ r, r };
                } else {
                    l.radii = switch (g.extent) {
                        .closest_side => near,
                        .farthest_side => far,
                        .closest_corner => .{ near[0] * std.math.sqrt2, near[1] * std.math.sqrt2 },
                        .farthest_corner => .{ far[0] * std.math.sqrt2, far[1] * std.math.sqrt2 },
                        .size => .{ g.size[0].of(w), g.size[1].of(h) },
                    };
                }
                l.length = l.radii[0];
            },
            .conic => {
                l.centre = .{ g.at[0].of(w), g.at[1].of(h) };
                l.length = 1;
            },
        }
        l.place();
        return l;
    }

    /// Each stop's place on the line (CSS Images 3 §3.4.3): the first
    /// at its start, the last at its end where they have none, none
    /// before the one before it, those with none spread between.
    fn place(l: *Laid) void {
        const stops = l.g.stops orelse return;
        l.count = @min(l.g.stop_count, most_stops);
        if (l.count == 0) return;
        const len = if (l.length > 0) l.length else 1;
        for (0..l.count) |i| {
            const s = stops[i];
            if (!s.given) {
                l.at[i] = std.math.nan(f32);
                continue;
            }
            l.at[i] = if (l.g.kind == .conic) s.position.percent / 100 + s.position.px / 360 else s.position.of(len) / len;
        }
        if (std.math.isNan(l.at[0])) l.at[0] = 0;
        if (std.math.isNan(l.at[l.count - 1])) l.at[l.count - 1] = 1;
        var most: f32 = l.at[0];
        for (1..l.count) |i| {
            if (!std.math.isNan(l.at[i])) {
                l.at[i] = @max(l.at[i], most);
                most = l.at[i];
            }
        }
        var i: usize = 1;
        while (i < l.count) {
            if (!std.math.isNan(l.at[i])) {
                i += 1;
                continue;
            }
            var j = i;
            while (std.math.isNan(l.at[j])) j += 1;
            const from = l.at[i - 1];
            const to = l.at[j];
            const n: f32 = @floatFromInt(j - i + 1);
            for (i..j) |k| l.at[k] = from + (to - from) * @as(f32, @floatFromInt(k - i + 1)) / n;
            i = j;
        }
    }

    /// Where on the line the pixel centre (`px`, `py`) is, as a share
    /// of it.
    fn tOf(l: *const Laid, px: f32, py: f32) f32 {
        switch (l.g.kind) {
            .linear => return ((px - l.centre[0]) * l.dir[0] + (py - l.centre[1]) * l.dir[1]) / @max(l.length, 1e-6) + 0.5,
            .radial => {
                const rx = @max(l.radii[0], 1e-6);
                const ry = @max(l.radii[1], 1e-6);
                const dx = (px - l.centre[0]) / rx;
                const dy = (py - l.centre[1]) / ry;
                return @sqrt(dx * dx + dy * dy);
            },
            .conic => {
                const deg = std.math.radiansToDegrees(std.math.atan2(px - l.centre[0], -(py - l.centre[1])));
                return @mod(deg - l.g.angle, 360) / 360;
            },
        }
    }

    /// Its colour at the pixel (`px`, `py`), from its box's top left.
    pub fn at_(l: *const Laid, style: *const css.Style, px: f32, py: f32) Premul {
        const stops = l.g.stops orelse return .{};
        if (l.count == 0) return .{};
        var t = l.tOf(px, py);
        const first = l.at[0];
        const last = l.at[l.count - 1];
        if (l.g.repeating) {
            const span = last - first;
            if (span <= 1e-6) {
                // A repeating gradient of no length: its stops' average
                // colour, as Blink paints it - the last one's here.
                return Premul.of(colourOf(style, stops[l.count - 1].colour));
            }
            t = first + @mod(t - first, span);
        }
        // Before the first stop the first colour, after the last the
        // last; the hints' colours not.
        var before: ?usize = null;
        var after: ?usize = null;
        var hint: ?f32 = null;
        for (0..l.count) |i| {
            if (stops[i].hint) continue;
            if (l.at[i] <= t) {
                before = i;
                hint = null;
            } else {
                after = i;
                break;
            }
        }
        // The hint between the two stops around `t`.
        if (before) |b| if (after) |a| {
            for (b + 1..a) |i| if (stops[i].hint) {
                hint = l.at[i];
            };
        };
        const b = before orelse {
            const a = after orelse return .{};
            return Premul.of(colourOf(style, stops[a].colour));
        };
        const a = after orelse return Premul.of(colourOf(style, stops[b].colour));
        const p0 = l.at[b];
        const p1 = l.at[a];
        var k: f32 = if (p1 - p0 > 1e-6) (t - p0) / (p1 - p0) else 1;
        if (hint) |hp| {
            const h = if (p1 - p0 > 1e-6) (hp - p0) / (p1 - p0) else 0.5;
            k = if (h <= 0) 1 else if (h >= 1) 0 else std.math.pow(f32, k, @log(0.5) / @log(h));
        }
        return Premul.of(colourOf(style, stops[b].colour)).mix(Premul.of(colourOf(style, stops[a].colour)), std.math.clamp(k, 0, 1));
    }
};

/// The gradients of a part's background, each laid out on the box its
/// `background-origin` names (the padding box, `area`), repeated across
/// it: the colour they paint at the pixel (`px`, `py`) over `ground`.
pub fn ground(style: *const css.Style, laid: []const Laid, area: [4]f32, px: i32, py: i32, base: Premul) Premul {
    var out = base;
    // The last layer at the bottom.
    var i = laid.len;
    while (i > 0) {
        i -= 1;
        const l = &laid[i];
        if (l.w <= 0 or l.h <= 0) continue;
        const fx = @mod(@as(f32, @floatFromInt(px)) + 0.5 - area[0], l.w);
        const fy = @mod(@as(f32, @floatFromInt(py)) + 0.5 - area[1], l.h);
        out = out.under(l.at_(style, fx, fy));
    }
    return out;
}

/// A part's gradients laid out on its padding box, `w` by `h` (the
/// first `most` layers' of its `background-image`s; pictures from
/// addresses are not drawn on a part).
pub fn layOut(style: *const css.Style, w: f32, h: f32, out: []Laid) usize {
    const fx = style.effects;
    const images = fx.background_images orelse return 0;
    var n: usize = 0;
    for (0..fx.background_image_count) |i| {
        if (n == out.len) break;
        const image = &images[i];
        if (image.kind != .gradient) continue;
        const g = image.gradient orelse continue;
        out[n] = Laid.init(g, w, h);
        n += 1;
    }
    return n;
}

/// Whether a part has more than its colour and borders to paint: a
/// gradient, a shadow, an outline.
pub fn fancy(style: *const css.Style) bool {
    const fx = style.effects;
    if (fx.box_shadow_count > 0) return true;
    if (fx.outline_style != .none and fx.outline_width > 0) return true;
    if (fx.background_images) |images| for (0..fx.background_image_count) |i| {
        if (images[i].kind == .gradient) return true;
    };
    return false;
}

/// How far beyond a part its shadows and its outline reach, each side.
pub fn reach(style: *const css.Style) f32 {
    const fx = style.effects;
    var most: f32 = 0;
    if (fx.box_shadows) |shadows| for (0..fx.box_shadow_count) |i| {
        const s = shadows[i];
        if (s.inset) continue;
        most = @max(most, @max(@abs(s.x), @abs(s.y)) + s.spread + s.blur * 1.5);
    };
    if (fx.outline_style != .none) most = @max(most, fx.outline_width + @max(fx.outline_offset, 0));
    return @ceil(most);
}

/// The outer shadows' colour at the pixel (`px`, `py`) beside the part
/// whose border box is `outer`: none under the part itself - the first
/// shadow on top.
pub fn outerShadows(style: *const css.Style, outer: *const Rounded, px: i32, py: i32) Premul {
    const fx = style.effects;
    const shadows = fx.box_shadows orelse return .{};
    const under = @as(f32, @floatFromInt(outer.cover(px, py))) / 16;
    if (under >= 1) return .{};
    var out = Premul{};
    var i = fx.box_shadow_count;
    while (i > 0) {
        i -= 1;
        const s = shadows[i];
        if (s.inset) continue;
        const shape = outer.grown(s.spread, s.x, s.y);
        const k = shape.blurred(px, py, s.blur);
        if (k <= 0) continue;
        out = out.under(Premul.of(colourOf(style, s.colour)).scaled(k));
    }
    return out.scaled(1 - under);
}

/// The inset shadows' colour at the pixel (`px`, `py`) within the
/// part's padding box `inner`.
pub fn insetShadows(style: *const css.Style, inner: *const Rounded, px: i32, py: i32) Premul {
    const fx = style.effects;
    const shadows = fx.box_shadows orelse return .{};
    const within = @as(f32, @floatFromInt(inner.cover(px, py))) / 16;
    if (within <= 0) return .{};
    var out = Premul{};
    var i = fx.box_shadow_count;
    while (i > 0) {
        i -= 1;
        const s = shadows[i];
        if (!s.inset) continue;
        const hole = inner.grown(-s.spread, s.x, s.y);
        const k = 1 - hole.blurred(px, py, s.blur);
        if (k <= 0) continue;
        out = out.under(Premul.of(colourOf(style, s.colour)).scaled(k));
    }
    return out.scaled(within);
}

/// The outline's colour at the pixel (`px`, `py`) around the part's
/// border box `outer`: a ring `outline-offset` out, `outline-width`
/// wide, its corners following the box's (Chrome 94 on); each style
/// drawn solid.
pub fn outline(style: *const css.Style, outer: *const Rounded, px: i32, py: i32) Premul {
    const fx = style.effects;
    if (fx.outline_style == .none or fx.outline_width <= 0) return .{};
    const from = outer.grown(fx.outline_offset, 0, 0);
    const to = outer.grown(fx.outline_offset + fx.outline_width, 0, 0);
    const n_out = to.cover(px, py);
    const n_in = from.cover(px, py);
    if (n_out <= n_in) return .{};
    const c = if (fx.outline_color_auto) style.text.color.argb else colourOf(style, fx.outline_color);
    return Premul.of(c).scaled(@as(f32, @floatFromInt(n_out - n_in)) / 16);
}
