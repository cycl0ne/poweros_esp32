// SPDX-License-Identifier: MIT
//! A glyph drawn bolder than its outline (since 1.25, `DFA_Embolden`):
//! the bold a browser makes of a face where the family has no bold.
//!
//! **How much bolder** is Skia's fake bold as Chrome draws it
//! (`SkScalerContextRec::useStrokeForFakeBold`, `SkTextFormatParams.h`):
//! the outline filled and stroked, mitred, by a pen a 24th of the em
//! wide at 9 pixels or less and a 32nd at 36 or more, the share between
//! the two in between (`kStdFakeBoldInterpKeys`, `kStdFakeBoldInterpValues`)
//! - so every edge moves out by half the pen, and the advance is left
//! as it is. Chrome 159 draws it so on Linux, a page's own font and a
//! system's alike: the ink grows by the pen on both sides, 1.25 pixels
//! across a stem at 40 pixels, 0.62 at 16, 0.37 at 9.
//!
//! **How**: the outline, its points brought to pixels by the caller, is
//! made of lines (`flatten`) - a curve as many as keep it within a
//! tenth of a pixel -, and each line of it moved out by the half pen
//! (`embolden`): a corner's point out along the line between its two
//! lines' normals, as far as both lines move - a mitre -, a corner
//! sharper than the mitre's limit of 4 cut off (a bevel, two points),
//! and a corner turned in held back where its lines are shorter than
//! the move, as FreeType's `FT_Outline_EmboldenXY` holds it, so a small
//! notch is closed and not turned inside out. Which side is out is the
//! side the whole outline's area says, as FreeType's
//! `FT_Outline_Get_Orientation` decides it: a hole's lines move into
//! the hole. What comes out is filled (`Area`) by the area each pixel
//! has inside it, as truetype.library fills a glyph (`render/_render.zig`):
//! a line's share of each pixel it passes added into a row, summed from
//! the left, kept in fifteenths.
//!
//! Nothing here allocates or calls a library: the caller gives the room
//! (`roomOf`), so the same code runs in diskfont.library's glyph hook
//! and in tools/htmlcompare on the host.

const std = @import("std");

/// A point in pixels.
pub const P = struct { x: f32, y: f32 };

/// The width of Skia's fake-bold pen, in pixels, for an em of `em`
/// pixels: the em times a 24th at 9 or less, a 32nd at 36 or more, and
/// between the two the share in between (`SkFloatInterpFunc` over
/// `kStdFakeBoldInterpKeys`). Each edge moves out by half of it.
pub fn penOf(em: f32) f32 {
    const keys = [2]f32{ 9, 36 };
    const values = [2]f32{ 1.0 / 24.0, 1.0 / 32.0 };
    if (!(em > keys[0])) return @max(em, 0) * values[0];
    if (em >= keys[1]) return em * values[1];
    const fraction = (em - keys[0]) / (keys[1] - keys[0]);
    return em * (values[0] + fraction * (values[1] - values[0]));
}

/// Closed polygons: `ends[i]` is where contour i stops in `points`, the
/// last point joined back to the first. The arrays are the caller's.
pub const Polygons = struct {
    points: []P,
    ends: []u32,
    point_count: u32 = 0,
    end_count: u32 = 0,
    /// Set when the room was too short: nothing past it was written.
    short: bool = false,

    fn put(poly: *Polygons, p: P) void {
        if (poly.point_count >= poly.points.len) {
            poly.short = true;
            return;
        }
        poly.points[poly.point_count] = p;
        poly.point_count += 1;
    }

    fn close(poly: *Polygons, start: u32) void {
        // A contour of fewer than three points has no area.
        if (poly.point_count < start + 3) {
            poly.point_count = @min(poly.point_count, start);
            return;
        }
        if (poly.end_count >= poly.ends.len) {
            poly.short = true;
            poly.point_count = start;
            return;
        }
        poly.ends[poly.end_count] = poly.point_count;
        poly.end_count += 1;
    }

    /// Contour `i`'s points.
    pub fn contour(poly: *const Polygons, i: u32) []const P {
        const start: u32 = if (i == 0) 0 else poly.ends[i - 1];
        return poly.points[start..poly.ends[i]];
    }
};

// Verbs as vector.library's `AddSegments` takes them, and as
// truetype.library's `GlyphSegments` gives them.
const SEG_MOVE: u8 = 0;
const SEG_LINE: u8 = 1;
const SEG_QUAD: u8 = 2;
const SEG_CUBIC: u8 = 3;
const SEG_CLOSE: u8 = 4;

/// The most lines a curve is made of.
const most_quad_lines = 32;
const most_cubic_lines = 64;

/// What `flatten` and then `embolden` need at most for `verbs`: points
/// - a corner cut off is two - and contours.
pub fn roomOf(verbs: []const u8) struct { points: u32, ends: u32 } {
    var points: u32 = 0;
    var ends: u32 = 0;
    for (verbs) |verb| {
        switch (verb) {
            SEG_MOVE => {
                points += 1;
                ends += 1;
            },
            SEG_LINE => points += 1,
            SEG_QUAD => points += most_quad_lines,
            SEG_CUBIC => points += most_cubic_lines,
            else => {},
        }
    }
    return .{ .points = points * 2, .ends = ends };
}

/// The outline of `verbs` and `points` - already in pixels - as closed
/// polygons into `out`: a curve as lines within a tenth of a pixel of
/// it, a point that repeats the one before it left out, and a contour
/// joined back to where it started.
pub fn flatten(verbs: []const u8, points: []const P, out: *Polygons) void {
    var at: usize = 0;
    var start: u32 = out.point_count;
    var open = false;
    var current = P{ .x = 0, .y = 0 };
    for (verbs) |verb| {
        switch (verb) {
            SEG_MOVE => {
                if (open) finish(out, start);
                if (at >= points.len) return;
                current = points[at];
                at += 1;
                start = out.point_count;
                open = true;
                out.put(current);
            },
            SEG_LINE => {
                if (at >= points.len) return;
                const to = points[at];
                at += 1;
                lineTo(out, start, to);
                current = to;
            },
            SEG_QUAD => {
                if (at + 2 > points.len) return;
                const c = points[at];
                const to = points[at + 1];
                at += 2;
                const dx = current.x - 2 * c.x + to.x;
                const dy = current.y - 2 * c.y + to.y;
                // A quadratic's chord is |d|/4 from it at most; n lines
                // are |d|/(4n^2) from it.
                const steps = stepsOf(@sqrt(dx * dx + dy * dy) * 2.5, most_quad_lines);
                var i: u32 = 1;
                while (i <= steps) : (i += 1) {
                    const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
                    const u = 1 - t;
                    lineTo(out, start, .{
                        .x = u * u * current.x + 2 * t * u * c.x + t * t * to.x,
                        .y = u * u * current.y + 2 * t * u * c.y + t * t * to.y,
                    });
                }
                current = to;
            },
            SEG_CUBIC => {
                if (at + 3 > points.len) return;
                const c1 = points[at];
                const c2 = points[at + 1];
                const to = points[at + 2];
                at += 3;
                const ax = current.x - 2 * c1.x + c2.x;
                const ay = current.y - 2 * c1.y + c2.y;
                const bx = c1.x - 2 * c2.x + to.x;
                const by = c1.y - 2 * c2.y + to.y;
                const dev = @max(@sqrt(ax * ax + ay * ay), @sqrt(bx * bx + by * by));
                const steps = stepsOf(dev * 7.5, most_cubic_lines);
                var i: u32 = 1;
                while (i <= steps) : (i += 1) {
                    const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
                    const u = 1 - t;
                    const b0 = u * u * u;
                    const b1 = 3 * u * u * t;
                    const b2 = 3 * u * t * t;
                    const b3 = t * t * t;
                    lineTo(out, start, .{
                        .x = b0 * current.x + b1 * c1.x + b2 * c2.x + b3 * to.x,
                        .y = b0 * current.y + b1 * c1.y + b2 * c2.y + b3 * to.y,
                    });
                }
                current = to;
            },
            SEG_CLOSE => {
                if (open) finish(out, start);
                open = false;
                start = out.point_count;
            },
            else => return,
        }
    }
    if (open) finish(out, start);
}

/// Lines enough for a curve whose bend is `need` (its steps squared).
fn stepsOf(need: f32, most: u32) u32 {
    if (!(need > 1)) return 1;
    const steps = @ceil(@sqrt(need));
    if (!(steps < @as(f32, @floatFromInt(most)))) return most;
    return @intFromFloat(steps);
}

/// A point of the contour begun at `start`, unless it repeats the one
/// before it.
fn lineTo(out: *Polygons, start: u32, p: P) void {
    if (out.point_count > start) {
        const last = out.points[out.point_count - 1];
        if (last.x == p.x and last.y == p.y) return;
    }
    out.put(p);
}

/// The contour begun at `start` ended: its last point dropped where it
/// is its first again.
fn finish(out: *Polygons, start: u32) void {
    if (out.point_count > start + 1) {
        const first = out.points[start];
        const last = out.points[out.point_count - 1];
        if (first.x == last.x and first.y == last.y) out.point_count -= 1;
    }
    out.close(start);
}

/// Twice the area of the polygons, the sign saying which way round
/// their outline goes: positive where the inside is to the left of the
/// way each line goes, in the polygons' own axes.
pub fn areaOf(poly: *const Polygons) f64 {
    var area: f64 = 0;
    var i: u32 = 0;
    while (i < poly.end_count) : (i += 1) {
        const ps = poly.contour(i);
        var prev = ps[ps.len - 1];
        for (ps) |p| {
            area += @as(f64, prev.x) * p.y - @as(f64, p.x) * prev.y;
            prev = p;
        }
    }
    return area;
}

/// The mitre's limit: a corner whose mitre is more than this many times
/// the half pen is cut off (Skia's default `SkPaint` miter limit).
const miter_limit = 4;

/// `in` grown outward by `half` pixels into `out`, whose room is twice
/// `in`'s points and as many contours: each line moved out by `half`,
/// a corner's point where its two lines moved meet - a corner sharper
/// than the mitre's limit cut off -, a corner turned in held back as
/// FreeType holds it. A polygon of no area, and a `half` of 0 or less,
/// is copied as it is.
pub fn embolden(in: *const Polygons, half: f32, out: *Polygons) void {
    const area = areaOf(in);
    // Out of the inside: right of the way a line goes where the inside
    // is left of it.
    const side: f32 = if (area > 0) 1 else -1;
    const grow = area != 0 and half > 0;
    var c: u32 = 0;
    while (c < in.end_count) : (c += 1) {
        const ps = in.contour(c);
        const start = out.point_count;
        if (!grow) {
            for (ps) |p| out.put(p);
            out.close(start);
            continue;
        }
        const n = ps.len;
        for (ps, 0..) |cur, i| {
            const prev = ps[(i + n - 1) % n];
            const next = ps[(i + 1) % n];
            var a = P{ .x = cur.x - prev.x, .y = cur.y - prev.y };
            var b = P{ .x = next.x - cur.x, .y = next.y - cur.y };
            const la = @sqrt(a.x * a.x + a.y * a.y);
            const lb = @sqrt(b.x * b.x + b.y * b.y);
            if (la == 0 or lb == 0) {
                out.put(cur);
                continue;
            }
            a = .{ .x = a.x / la, .y = a.y / la };
            b = .{ .x = b.x / lb, .y = b.y / lb };
            // The lines' normals, out of the inside.
            const na = P{ .x = side * a.y, .y = -side * a.x };
            const nb = P{ .x = side * b.y, .y = -side * b.x };
            const cos = a.x * b.x + a.y * b.y;
            // How far the way turns towards the inside: positive at a
            // corner that sticks out.
            const turn = side * (a.x * b.y - a.y * b.x);
            const d = 1 + cos;
            if (turn >= 0) {
                if (d * miter_limit * miter_limit < 2) {
                    // Sharper than the mitre's limit: cut off.
                    out.put(.{ .x = cur.x + na.x * half, .y = cur.y + na.y * half });
                    out.put(.{ .x = cur.x + nb.x * half, .y = cur.y + nb.y * half });
                    continue;
                }
                const k = half / d;
                out.put(.{ .x = cur.x + (na.x + nb.x) * k, .y = cur.y + (na.y + nb.y) * k });
                continue;
            }
            // Turned in: where the two lines moved meet, no further
            // than the shorter of them reaches; past a turn of about
            // 160 degrees not moved at all (FreeType's `-0xF000`).
            if (cos <= -0.9375) {
                out.put(cur);
                continue;
            }
            const q = -turn;
            const l = @min(la, lb);
            const k = if (half * q <= l * d) half / d else l / q;
            out.put(.{ .x = cur.x + (na.x + nb.x) * k, .y = cur.y + (na.y + nb.y) * k });
        }
        out.close(start);
    }
}

/// The pixels a polygon's ink may fall in: its points' bounds, an edge
/// a rounding error off a pixel's border on it.
pub const Box = struct {
    left: i32,
    top: i32,
    width: u32,
    rows: u32,
};

/// The box of `poly`'s points; null for none, or a point that is not a
/// number or lies further than `reach` from the origin any way.
pub fn boxOf(poly: *const Polygons, reach: f32) ?Box {
    if (poly.point_count == 0 or poly.end_count == 0) return null;
    var min_x: f32 = 1e30;
    var min_y: f32 = 1e30;
    var max_x: f32 = -1e30;
    var max_y: f32 = -1e30;
    for (poly.points[0..poly.point_count]) |q| {
        if (!(q.x >= -reach and q.x <= reach and q.y >= -reach and q.y <= reach)) return null;
        min_x = @min(min_x, q.x);
        min_y = @min(min_y, q.y);
        max_x = @max(max_x, q.x);
        max_y = @max(max_y, q.y);
    }
    const snap: f32 = 1.0 / 1024.0;
    const left: i32 = @intFromFloat(@floor(min_x + snap));
    const top: i32 = @intFromFloat(@floor(min_y + snap));
    return .{
        .left = left,
        .top = top,
        .width = @intCast(@max(@as(i32, @intFromFloat(@ceil(max_x - snap))) - left, 1)),
        .rows = @intCast(@max(@as(i32, @intFromFloat(@ceil(max_y - snap))) - top, 1)),
    };
}

/// How many floats `fill` works in for `box`: a row two wider than it.
pub fn areaRoom(box: Box) u64 {
    return @as(u64, box.width + 2) * box.rows;
}

/// The ink of a glyph filled: its pixels' coverage in fifteenths, a
/// byte each, cut to the pixels that have any; `width` 0 for none.
pub const Ink = struct {
    left: i32 = 0,
    top: i32 = 0,
    width: u32 = 0,
    rows: u32 = 0,
};

/// `poly` filled into `acc` - `areaRoom(box)` floats, cleared - by the
/// area each pixel of `box` has inside it, the sum over every contour
/// taken as it comes (a pixel covered twice is covered); each pixel's
/// coverage then left in `acc` in fifteenths (0 to 15), and the box of
/// those that have any answered.
pub fn fill(poly: *const Polygons, box: Box, acc: []f32) Ink {
    const stride = box.width + 2;
    var area = Area{ .acc = acc[0 .. @as(usize, stride) * box.rows], .stride = stride, .rows = box.rows };
    const ox: f32 = @floatFromInt(box.left);
    const oy: f32 = @floatFromInt(box.top);
    var c: u32 = 0;
    while (c < poly.end_count) : (c += 1) {
        const ps = poly.contour(c);
        var prev = ps[ps.len - 1];
        for (ps) |p| {
            area.line(.{ .x = prev.x - ox, .y = prev.y - oy }, .{ .x = p.x - ox, .y = p.y - oy });
            prev = p;
        }
    }
    var ink_left: u32 = box.width;
    var ink_right: u32 = 0;
    var ink_top: u32 = box.rows;
    var ink_bottom: u32 = 0;
    for (0..box.rows) |y| {
        var sum: f32 = 0;
        for (0..box.width) |x| {
            sum += area.acc[y * stride + x];
            const cover: f32 = @floatFromInt(@as(u8, @intFromFloat(@min(@abs(sum), 1.0) * 15.0 + 0.5)));
            area.acc[y * stride + x] = cover;
            if (cover == 0) continue;
            ink_left = @min(ink_left, @as(u32, @intCast(x)));
            ink_right = @max(ink_right, @as(u32, @intCast(x)) + 1);
            ink_top = @min(ink_top, @as(u32, @intCast(y)));
            ink_bottom = @max(ink_bottom, @as(u32, @intCast(y)) + 1);
        }
    }
    if (ink_right == 0) return .{};
    return .{
        .left = @as(i32, @intCast(ink_left)),
        .top = @as(i32, @intCast(ink_top)),
        .width = ink_right - ink_left,
        .rows = ink_bottom - ink_top,
    };
}

/// The coverage `fill` left in `acc` for `box`, the pixels of `ink`, as
/// a font image keeps four bits a pixel: two a byte, the left one in
/// the high four bits, each row `pitch` bytes from the next at `out`.
pub fn packAlpha4(acc: []const f32, box: Box, ink: Ink, out: [*]u8, pitch: u32) void {
    const stride = box.width + 2;
    const left: u32 = @intCast(ink.left);
    const top: u32 = @intCast(ink.top);
    for (0..ink.rows) |y| {
        const row = acc[(top + y) * stride + left ..];
        const packed_row = out + y * pitch;
        var x: u32 = 0;
        while (x < ink.width) : (x += 2) {
            const high: u8 = @intFromFloat(row[x]);
            const low: u8 = if (x + 1 < ink.width) @intFromFloat(row[x + 1]) else 0;
            packed_row[x / 2] = high << 4 | low;
        }
    }
}

/// The accumulation buffer: a row of `stride` a pixel wide, two more than
/// the box, so a line on its right edge still has somewhere to put what
/// lies right of it. As truetype.library's (`render/_render.zig`).
const Area = struct {
    acc: []f32,
    stride: u32,
    rows: u32,

    fn add(area: *Area, row_start: usize, x: i32, value: f32) void {
        if (x < 0 or x >= area.stride) return;
        area.acc[row_start + @as(usize, @intCast(x))] += value;
    }

    /// A line's share of each pixel of each row it crosses.
    fn line(area: *Area, p0: P, p1: P) void {
        if (p0.y == p1.y) return;
        const dir: f32 = if (p0.y < p1.y) 1 else -1;
        const a = if (p0.y < p1.y) p0 else p1;
        const b = if (p0.y < p1.y) p1 else p0;
        const dxdy = (b.x - a.x) / (b.y - a.y);
        const rows: f32 = @floatFromInt(area.rows);
        const edge: f32 = @floatFromInt(area.stride);
        var x = a.x;
        var y_top = a.y;
        if (y_top < 0) {
            x -= y_top * dxdy;
            y_top = 0;
        }
        x = @min(@max(x, -1), edge);
        const y_bottom = @min(b.y, rows);
        if (y_top >= y_bottom) return;
        var y: usize = @intFromFloat(@floor(y_top));
        const y_end: usize = @intFromFloat(@ceil(y_bottom));
        while (y < y_end) : (y += 1) {
            const row_start = y * area.stride;
            const yf: f32 = @floatFromInt(y);
            const dy = @min(yf + 1, y_bottom) - @max(yf, y_top);
            const x_next = @min(@max(x + dxdy * dy, -1), edge);
            const d = dy * dir;
            const x0 = @min(x, x_next);
            const x1 = @max(x, x_next);
            const x0_floor = @floor(x0);
            const x0i: i32 = @intFromFloat(x0_floor);
            const x1_ceil = @ceil(x1);
            const x1i: i32 = @intFromFloat(x1_ceil);
            if (x1i <= x0i + 1) {
                const xmf = 0.5 * (x + x_next) - x0_floor;
                area.add(row_start, x0i, d - d * xmf);
                area.add(row_start, x0i + 1, d * xmf);
            } else {
                const s = 1 / (x1 - x0);
                const x0f = x0 - x0_floor;
                const a0 = 0.5 * s * (1 - x0f) * (1 - x0f);
                const x1f = x1 - x1_ceil + 1;
                const am = 0.5 * s * x1f * x1f;
                area.add(row_start, x0i, d * a0);
                if (x1i == x0i + 2) {
                    area.add(row_start, x0i + 1, d * (1 - a0 - am));
                } else {
                    const a1 = s * (1.5 - x0f);
                    area.add(row_start, x0i + 1, d * (a1 - a0));
                    var xi = x0i + 2;
                    while (xi < x1i - 1) : (xi += 1) area.add(row_start, xi, d * s);
                    const a2 = a1 + @as(f32, @floatFromInt(x1i - x0i - 3)) * s;
                    area.add(row_start, x1i - 1, d * (1 - a2 - am));
                }
                area.add(row_start, x1i, d * am);
            }
            x = x_next;
        }
    }
};

/// Where truetype.library puts a point of a glyph rendered at a size
/// (`render/_render.zig`'s `Scale`, an outline not opened plain): x by
/// the scale, y down from the top of the line - the baseline on a row's
/// edge, and the small letters' and the capitals' heights each on the
/// nearest row's, a point between two of them its share of the way.
pub const Fit = extern struct {
    factor: f32 = 0,
    /// Rows from the top of the line to the baseline.
    baseline: f32 = 0,
    fitted: [2]Fitted = .{ .{}, .{} },
    fitted_count: u32 = 0,
    /// How far a glyph may reach from its origin any way, in pixels.
    reach: f32 = 0,

    const Fitted = extern struct { units: f32 = 0, rows: f32 = 0 };

    /// The tallest line, in pixels.
    const most_rows = 4096;
    /// truetype.library's `TTSIZE_EM`.
    const size_em: u32 = 0x8000_0000;

    /// The fit of a size - rows, or `TTSIZE_EM` and the em in 64ths - of
    /// an outline of `units_per_em`, `ascender` and `descender` whose
    /// small letters and capitals are `heights` tall (0 for a height
    /// not fitted); null for a line of no rows or of more than 4096, as
    /// truetype.library refuses one.
    pub fn of(units_per_em: u32, ascender: i32, descender: i32, heights: [2]i32, size: u32) ?Fit {
        const ascender_f: f32 = @floatFromInt(ascender);
        var fit: Fit = undefined;
        if (size & size_em != 0) {
            if (units_per_em == 0) return null;
            const em: i64 = size & ~size_em;
            const per: i64 = 64 * @as(i64, units_per_em);
            const up = @divFloor(@as(i64, ascender) * em + @divFloor(per, 2), per);
            const down = @divFloor(-@as(i64, descender) * em + @divFloor(per, 2), per);
            const rows = up + down;
            if (rows < 1 or rows > most_rows) return null;
            fit = .{
                .factor = @as(f32, @floatFromInt(em)) / @as(f32, @floatFromInt(per)),
                .baseline = @floatFromInt(up),
                .reach = reachOf(@intCast(rows)),
            };
        } else {
            if (size == 0 or size > most_rows or ascender <= descender) return null;
            const units: f32 = @floatFromInt(ascender - descender);
            const factor = @as(f32, @floatFromInt(size)) / units;
            fit = .{
                .factor = factor,
                .baseline = @floor(ascender_f * factor + 0.5),
                .reach = reachOf(size),
            };
        }
        var below = Fitted{};
        for (heights) |height| {
            const height_units: f32 = @floatFromInt(height);
            if (height_units <= below.units) continue;
            below = .{ .units = height_units, .rows = @max(@floor(height_units * fit.factor + 0.5), below.rows + 1) };
            fit.fitted[fit.fitted_count] = below;
            fit.fitted_count += 1;
        }
        return fit;
    }

    fn reachOf(rows: u32) f32 {
        const line: u32 = @min(rows, most_rows);
        return @floatFromInt(@min(line * 16, 16000));
    }

    /// A point of the outline, in its units with y up from the
    /// baseline, in pixels from the origin with y down from the top of
    /// the line.
    pub fn at(fit: Fit, x: f32, y: f32) P {
        return .{ .x = x * fit.factor, .y = fit.baseline - fit.above(y) };
    }

    fn above(fit: Fit, units: f32) f32 {
        if (!(units > 0)) return units * fit.factor;
        var from = Fitted{};
        for (fit.fitted[0..fit.fitted_count]) |to| {
            if (units <= to.units) return from.rows + (units - from.units) * (to.rows - from.rows) / (to.units - from.units);
            from = to;
        }
        return from.rows + (units - from.units) * fit.factor;
    }

    /// An advance of `units` in whole pixels, as truetype.library rounds
    /// a rendered glyph's, held to what a glyph has a number for - a
    /// line whose ascender and descender all but meet scales by more
    /// than an `i32` holds.
    pub fn advanceOf(fit: Fit, units: i32) i32 {
        const v = @as(f32, @floatFromInt(units)) * fit.factor;
        if (!(v < 32767)) return 32767;
        if (!(v > -32767)) return -32767;
        return @intFromFloat(@floor(v + 0.5));
    }
};

test "the pen is Skia's: a 24th of the em at 9 pixels, a 32nd at 36, between them in between" {
    try std.testing.expectApproxEqAbs(@as(f32, 0.375), penOf(9), 1e-6);
    try std.testing.expectApproxEqAbs(@as(f32, 0.25), penOf(6), 1e-6);
    try std.testing.expectApproxEqAbs(@as(f32, 1.25), penOf(40), 1e-6);
    try std.testing.expectApproxEqAbs(@as(f32, 1.125), penOf(36), 1e-6);
    // 16: 1/24 + 7/27 of the way to 1/32.
    try std.testing.expectApproxEqAbs(@as(f32, 16.0 * (1.0 / 24.0 + 7.0 / 27.0 * (1.0 / 32.0 - 1.0 / 24.0))), penOf(16), 1e-6);
}

test "a square grown by half a pen each way: mitred corners, its hole shrunk, both sides alike" {
    // A 10 by 10 square with a 4 by 4 hole, the hole the other way round.
    const verbs = [_]u8{ SEG_MOVE, SEG_LINE, SEG_LINE, SEG_LINE, SEG_CLOSE, SEG_MOVE, SEG_LINE, SEG_LINE, SEG_LINE, SEG_CLOSE };
    const pts = [_]P{
        .{ .x = 0, .y = 0 },  .{ .x = 10, .y = 0 }, .{ .x = 10, .y = 10 }, .{ .x = 0, .y = 10 },
        .{ .x = 3, .y = 3 },  .{ .x = 3, .y = 7 },  .{ .x = 7, .y = 7 },   .{ .x = 7, .y = 3 },
    };
    const room = roomOf(&verbs);
    var flat_points: [64]P = undefined;
    var flat_ends: [4]u32 = undefined;
    var flat = Polygons{ .points = &flat_points, .ends = &flat_ends };
    try std.testing.expect(room.points <= flat_points.len);
    flatten(&verbs, &pts, &flat);
    try std.testing.expectEqual(@as(u32, 2), flat.end_count);
    try std.testing.expectEqual(@as(u32, 8), flat.point_count);
    var grown_points: [64]P = undefined;
    var grown_ends: [4]u32 = undefined;
    var grown = Polygons{ .points = &grown_points, .ends = &grown_ends };
    embolden(&flat, 0.5, &grown);
    try std.testing.expect(!grown.short);
    const outer = grown.contour(0);
    try std.testing.expectEqual(@as(usize, 4), outer.len);
    try std.testing.expectApproxEqAbs(@as(f32, -0.5), outer[0].x, 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, -0.5), outer[0].y, 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 10.5), outer[2].x, 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 10.5), outer[2].y, 1e-5);
    const hole = grown.contour(1);
    try std.testing.expectApproxEqAbs(@as(f32, 3.5), hole[0].x, 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 3.5), hole[0].y, 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 6.5), hole[2].x, 1e-5);
    // Filled: 11 by 11 less a 3 by 3 hole, the half pixels at the edges
    // half covered.
    const box = boxOf(&grown, 100).?;
    try std.testing.expectEqual(@as(i32, -1), box.left);
    try std.testing.expectEqual(@as(u32, 12), box.width);
    var acc: [14 * 12]f32 = @splat(0);
    const ink = fill(&grown, box, &acc);
    try std.testing.expectEqual(@as(u32, 12), ink.width);
    const stride = box.width + 2;
    // A corner pixel a quarter covered, an edge's half, the inside whole,
    // the hole's middle empty.
    try std.testing.expectEqual(@as(f32, 4), acc[0]);
    try std.testing.expectEqual(@as(f32, 8), acc[5]);
    try std.testing.expectEqual(@as(f32, 15), acc[2 * stride + 2]);
    try std.testing.expectEqual(@as(f32, 0), acc[6 * stride + 6]);
    try std.testing.expectEqual(@as(f32, 8), acc[6 * stride + 4]);
}

test "a corner sharper than the mitre's limit is cut off; one turned in is held to its lines" {
    // A thin spike: its tip turns by more than 151 degrees.
    var pts = [_]P{ .{ .x = 0, .y = 0 }, .{ .x = 20, .y = 1 }, .{ .x = 0, .y = 2 } };
    var ends = [_]u32{3};
    const thin = Polygons{ .points = &pts, .ends = &ends, .point_count = 3, .end_count = 1 };
    var out_points: [8]P = undefined;
    var out_ends: [1]u32 = undefined;
    var out = Polygons{ .points = &out_points, .ends = &out_ends };
    embolden(&thin, 0.5, &out);
    // The tip is two points, the others one each.
    try std.testing.expectEqual(@as(u32, 4), out.point_count);
    // A notch turned in, its lines shorter than the move: held back.
    var notch = [_]P{ .{ .x = 0, .y = 0 }, .{ .x = 10, .y = 0 }, .{ .x = 10, .y = 10 }, .{ .x = 5.1, .y = 10 }, .{ .x = 5, .y = 9.9 }, .{ .x = 4.9, .y = 10 }, .{ .x = 0, .y = 10 } };
    var notch_ends = [_]u32{7};
    const notched = Polygons{ .points = &notch, .ends = &notch_ends, .point_count = 7, .end_count = 1 };
    var grown_points: [14]P = undefined;
    var grown_ends: [1]u32 = undefined;
    var grown = Polygons{ .points = &grown_points, .ends = &grown_ends };
    embolden(&notched, 0.5, &grown);
    const bottom = grown.points[4];
    // No further than its lines reach.
    try std.testing.expect(bottom.y > 9.9 and bottom.y < 10.11);
}
