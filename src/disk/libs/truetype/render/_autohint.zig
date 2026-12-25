// SPDX-License-Identifier: FTL
//! Heights hinted as Chrome's text has them on Linux: FreeType's
//! autofitter in its light mode, which Skia asks for a TrueType font
//! with hinting "slight" (`FT_LOAD_TARGET_LIGHT`).
//!
//! This is a port of the vertical half of FreeType 2.15's Latin
//! autofitter (src/autofit/aflatin.c and afhints.c, the FreeType
//! Project License; see THIRD_PARTY_NOTICES.md), in its numbers -
//! 26.6 pixels and 16.16 scales, rounded as FreeType rounds them - so
//! that a glyph's rows come out as FreeType's do:
//!
//! - Per font (`init`): the Latin blue zones - capital top and bottom,
//!   the top of `f i j k d b h`, the small letters' top and bottom, the
//!   descender - from the extremes of the letters FreeType measures,
//!   each a flat and a round height; the standard stem height from the
//!   `o`; and which glyphs are Latin (the characters FreeType's Latin
//!   script has, and glyphs no character maps to).
//! - Per size (`size`): the vertical scale raised or lowered so that
//!   the small letters' round top lands on a row's edge, rounding up
//!   from 0.375 of a row (FreeType's x-height increase), kept only when
//!   it moves no height of the font by 2 pixels or more; each blue zone
//!   less than 3/4 of a row tall snapped to a row.
//! - Per glyph (`hint`): its horizontal segments and edges found,
//!   linked into stems; an edge near a blue zone put on it, the other
//!   stems' edges rounded, their heights kept (light mode quantizes no
//!   stem); then the points between moved as the edges are, as
//!   TrueType's IP and IUP move them. Nothing moves across: no column,
//!   no advance changes.
//!
//! FreeType 2.14's diacritics adjustments (afadjust.c: an accent kept a
//! row clear of its letter, a tilde stretched) are not ported: Chrome
//! 159 draws its accents without them - its glyphs measured are
//! FreeType's with them off.
//!
//! A font of cubic curves (`CFF `, `CFF2`) is not hinted here - FreeType
//! hints those with Adobe's engine -, and neither is a glyph of another
//! script than Latin: both keep `Scale`'s fitted heights.

const _outline = @import("../outline/_outline.zig");
const Font = _outline.Font;
const Point = _outline.Point;
const Contours = _outline.Contours;

pub const max_blues = 6;
const max_widths = 16;

const blue_top: u8 = 1 << 1;
const blue_adjustment: u8 = 1 << 4;
const blue_bottom: u8 = 1 << 5;
const blue_bottom_small: u8 = 1 << 6;

/// One blue zone in font units: the flat height (`ref`), the round one
/// (`shoot`), and the highest and lowest point of its letters.
pub const Blue = struct {
    ref: i32 = 0,
    shoot: i32 = 0,
    ascender: i32 = 0,
    descender: i32 = 0,
    flags: u8 = 0,
};

/// What a font is hinted with, in its units; kept in its `Font`.
pub const Globals = struct {
    on: bool = false,
    units_per_em: i32 = 0,
    blues: [max_blues]Blue = [_]Blue{.{}} ** max_blues,
    blue_count: u32 = 0,
    widths: [max_widths]i32 = [_]i32{0} ** max_widths,
    width_count: u32 = 0,
    standard_width: i32 = 0,
    edge_distance_threshold: i32 = 0,
    /// Four bits a glyph (`latin_mapped`, `other_mapped`, `nonbase`), the
    /// caller's memory; null: every glyph is a Latin base glyph.
    coverage: ?[*]u8 = null,
};

/// What a size is hinted with.
pub const Sized = struct {
    on: bool = false,
    /// The vertical scale, 16.16, from units to 26.6 pixels: the size's,
    /// or the x-height's adjusted one.
    scale: i64 = 0,
    /// The size's own scale, which `x` is at.
    x_scale: i64 = 0,
    ref_fit: [max_blues]i64 = [_]i64{0} ** max_blues,
    shoot_fit: [max_blues]i64 = [_]i64{0} ** max_blues,
    active: [max_blues]bool = [_]bool{false} ** max_blues,
};

const latin_mapped: u8 = 1;
const other_mapped: u8 = 2;
const nonbase: u8 = 4;

/// The bytes `Globals.coverage` takes for a font of `glyphs` glyphs.
pub fn coverageBytes(glyphs: u32) usize {
    return (@as(usize, glyphs) + 1) / 2;
}

fn coverageOf(g: *const Globals, glyph: u32) u8 {
    const bytes = g.coverage orelse return latin_mapped;
    const byte = bytes[glyph / 2];
    return if (glyph & 1 == 0) byte & 0xF else byte >> 4;
}

fn mark(bytes: [*]u8, count: u32, glyph: u32, bits: u8) void {
    if (glyph == 0 or glyph >= count) return;
    bytes[glyph / 2] |= if (glyph & 1 == 0) bits else bits << 4;
}

// --- FreeType's arithmetic -------------------------------------------

fn mulFix(a: i64, b: i64) i64 {
    const ab = a * b;
    return (ab + 0x8000 - @as(i64, @intFromBool(ab < 0))) >> 16;
}

fn divFix(a: i64, b: i64) i64 {
    const neg = (a < 0) != (b < 0);
    const ua: i64 = @intCast(@abs(a));
    const ub: i64 = @intCast(@abs(b));
    const q: i64 = if (ub > 0) @divTrunc((ua << 16) + (ub >> 1), ub) else 0x7FFFFFFF;
    return if (neg) -q else q;
}

fn mulDiv(a: i64, b: i64, c: i64) i64 {
    const neg = ((a < 0) != (b < 0)) != (c < 0);
    const ua: i64 = @intCast(@abs(a));
    const ub: i64 = @intCast(@abs(b));
    const uc: i64 = @intCast(@abs(c));
    const d: i64 = if (uc > 0) @divTrunc(ua * ub + (uc >> 1), uc) else 0x7FFFFFFF;
    return if (neg) -d else d;
}

fn pixRound(x: i64) i64 {
    return (x + 32) & ~@as(i64, 63);
}

fn abs(x: i64) i64 {
    return if (x < 0) -x else x;
}

fn hypot(x0: i64, y0: i64) i64 {
    const x = abs(x0);
    const y = abs(y0);
    return if (x > y) x + ((3 * y) >> 3) else y + ((3 * x) >> 3);
}

fn cornerIsFlat(in_x: i64, in_y: i64, out_x: i64, out_y: i64) bool {
    const d_in = hypot(in_x, in_y);
    const d_out = hypot(out_x, out_y);
    const d_hypot = hypot(in_x + out_x, in_y + out_y);
    return (d_in + d_out - d_hypot) < (d_hypot >> 4);
}

// --- Points, segments, edges -------------------------------------------

const dir_none: i8 = 4;
const dir_right: i8 = 1;
const dir_left: i8 = -1;
const dir_up: i8 = 2;
const dir_down: i8 = -2;

fn directionOf(dx: i64, dy: i64) i8 {
    var dir: i8 = undefined;
    var ll: i64 = undefined;
    var ss: i64 = undefined;
    if (dy >= dx) {
        if (dy >= -dx) {
            dir = dir_up;
            ll = dy;
            ss = dx;
        } else {
            dir = dir_left;
            ll = -dx;
            ss = dy;
        }
    } else {
        if (dy >= -dx) {
            dir = dir_right;
            ll = dx;
            ss = dy;
        } else {
            dir = dir_down;
            ll = -dy;
            ss = dx;
        }
    }
    if (ll <= 14 * abs(ss)) dir = dir_none;
    return dir;
}

const flag_conic: u16 = 1 << 0;
const flag_cubic: u16 = 1 << 1;
const flag_control: u16 = flag_conic | flag_cubic;
const flag_touch: u16 = 1 << 3;
const flag_weak: u16 = 1 << 4;

const edge_round: u8 = 1 << 0;
const edge_serif: u8 = 1 << 1;
const edge_done: u8 = 1 << 2;

const none: u32 = 0xFFFF_FFFF;

const HP = struct {
    fx: i64,
    fy: i64,
    x: i64,
    oy: i64,
    y: i64,
    u: i64,
    v: i64,
    flags: u16,
    in_dir: i8,
    out_dir: i8,
    prev: u32,
    next: u32,
};

const Segment = struct {
    flags: u8 = 0,
    dir: i8 = 0,
    pos: i64 = 0,
    delta: i64 = 0,
    min_coord: i64 = 0,
    max_coord: i64 = 0,
    height: i64 = 0,
    score: i64 = 32000,
    link: u32 = none,
    serif: u32 = none,
    edge_next: u32 = none,
    first: u32 = 0,
    last: u32 = 0,
    edge: u32 = none,
};

const Edge = struct {
    fpos: i64 = 0,
    opos: i64 = 0,
    pos: i64 = 0,
    flags: u8 = 0,
    dir: i8 = 0,
    scale: i64 = 0,
    link: u32 = none,
    serif: u32 = none,
    /// The fitted height of the blue zone the edge lies in.
    blue: ?i64 = null,
    first: u32 = none,
    last: u32 = none,
};

/// The bytes `hint` and `init` work in for a glyph of `points` points
/// and `contours` contours.
pub fn roomOf(points: u32, contours: u32) usize {
    const n: usize = points;
    return n * (@sizeOf(HP) + @sizeOf(Segment) + @sizeOf(Edge)) + @as(usize, contours) * 4 + 8;
}

/// The glyph being hinted: its points, contours, segments and edges.
const Hints = struct {
    p: []HP,
    contours: []u32,
    segments: []Segment,
    segment_count: u32 = 0,
    edges: []Edge,
    edge_count: u32 = 0,
    /// The direction outer contours run along a horizontal stroke's bottom
    /// (left for TrueType's clockwise contours).
    major_dir: i8 = dir_left,
    scale: i64,
    x_scale: i64,
    units_per_em: i64,

    fn of(room: []u8, points: u32, contours: u32, scale: i64, x_scale: i64, units_per_em: i64) ?Hints {
        if (room.len < roomOf(points, contours)) return null;
        const base = @intFromPtr(room.ptr);
        var at = (base + 7) & ~@as(usize, 7);
        const p: [*]HP = @ptrFromInt(at);
        at += @as(usize, points) * @sizeOf(HP);
        const s: [*]Segment = @ptrFromInt(at);
        at += @as(usize, points) * @sizeOf(Segment);
        const e: [*]Edge = @ptrFromInt(at);
        at += @as(usize, points) * @sizeOf(Edge);
        const c: [*]u32 = @ptrFromInt(at);
        return .{
            .p = p[0..points],
            .contours = c[0..contours],
            .segments = s[0..points],
            .edges = e[0..points],
            .scale = scale,
            .x_scale = x_scale,
            .units_per_em = units_per_em,
        };
    }

    /// The outline's points read in (`af_glyph_hints_reload`): their
    /// neighbours, directions and which are weak.
    fn reload(h: *Hints, points: []const Point, ends: []const u32) void {
        const n: u32 = @intCast(points.len);
        var start: u32 = 0;
        var k: u32 = 0;
        for (ends) |end| {
            if (end <= start) continue;
            h.contours[k] = start;
            k += 1;
            var i = start;
            while (i < end) : (i += 1) {
                const q = points[i];
                h.p[i] = .{
                    .fx = unitOf(q.x),
                    .fy = unitOf(q.y),
                    .x = 0,
                    .oy = 0,
                    .y = 0,
                    .u = 0,
                    .v = 0,
                    .flags = if (q.on) 0 else if (q.cubic) flag_cubic else flag_conic,
                    .in_dir = dir_none,
                    .out_dir = dir_none,
                    .prev = if (i == start) end - 1 else i - 1,
                    .next = if (i + 1 == end) start else i + 1,
                };
                h.p[i].oy = mulFix(h.p[i].fy, h.scale);
                h.p[i].x = mulFix(h.p[i].fx, h.x_scale);
                h.p[i].y = h.p[i].oy;
            }
            start = end;
        }
        h.contours = h.contours[0..k];
        h.p = h.p[0..n];

        // The orientation, by the polygon of all points.
        h.major_dir = if (orientationIsPostScript(h)) dir_right else dir_left;

        const near_limit: i64 = @divTrunc(20 * h.units_per_em, 2048);
        const near_limit2 = 2 * near_limit - 1;
        const P = h.p;
        for (h.contours) |contour_first| {
            var point: u32 = contour_first;
            var prev: u32 = P[contour_first].prev;
            while (prev != contour_first) {
                const ox = P[point].fx - P[prev].fx;
                const oy = P[point].fy - P[prev].fy;
                if (abs(ox) + abs(oy) >= near_limit2) break;
                point = prev;
                prev = P[prev].prev;
            }
            const first = point;
            var curr = first;
            P[curr].u = @as(i64, first) - @as(i64, curr);
            P[first].v = -P[curr].u;
            var out_x: i64 = 0;
            var out_y: i64 = 0;
            var next = first;
            while (true) {
                point = next;
                next = P[point].next;
                out_x += P[next].fx - P[point].fx;
                out_y += P[next].fy - P[point].fy;
                if (abs(out_x) + abs(out_y) < near_limit) {
                    P[next].flags |= flag_weak;
                    if (next == first) break;
                    continue;
                }
                P[curr].u = @as(i64, next) - @as(i64, curr);
                P[next].v = -P[curr].u;
                const out_dir = directionOf(out_x, out_y);
                P[curr].out_dir = out_dir;
                curr = P[curr].next;
                while (curr != next) : (curr = P[curr].next) {
                    P[curr].in_dir = out_dir;
                    P[curr].out_dir = out_dir;
                }
                P[next].in_dir = out_dir;
                P[curr].u = @as(i64, first) - @as(i64, curr);
                P[first].v = -P[curr].u;
                out_x = 0;
                out_y = 0;
                if (next == first) break;
            }
        }

        for (P, 0..) |*pt, idx| {
            if (pt.flags & flag_weak != 0) continue;
            if (pt.in_dir == dir_none and pt.out_dir == dir_none) {
                const next_u: usize = @intCast(@as(i64, @intCast(idx)) + pt.u);
                const prev_v: usize = @intCast(@as(i64, @intCast(idx)) + pt.v);
                const in_x = pt.fx - P[prev_v].fx;
                const in_y = pt.fy - P[prev_v].fy;
                const out_x = P[next_u].fx - pt.fx;
                const out_y = P[next_u].fy - pt.fy;
                if ((in_x ^ out_x) >= 0 and (in_y ^ out_y) >= 0) {
                    pt.flags |= flag_weak;
                    P[prev_v].u = @as(i64, @intCast(next_u)) - @as(i64, @intCast(prev_v));
                    P[next_u].v = -P[prev_v].u;
                }
            }
        }

        for (P, 0..) |*pt, idx| {
            if (pt.flags & flag_weak != 0) continue;
            if (pt.flags & flag_control != 0) {
                pt.flags |= flag_weak;
            } else if (pt.out_dir == pt.in_dir) {
                if (pt.out_dir != dir_none) {
                    pt.flags |= flag_weak;
                    continue;
                }
                const next_u: usize = @intCast(@as(i64, @intCast(idx)) + pt.u);
                const prev_v: usize = @intCast(@as(i64, @intCast(idx)) + pt.v);
                if (cornerIsFlat(pt.fx - P[prev_v].fx, pt.fy - P[prev_v].fy, P[next_u].fx - pt.fx, P[next_u].fy - pt.fy)) {
                    P[prev_v].u = @as(i64, @intCast(next_u)) - @as(i64, @intCast(prev_v));
                    P[next_u].v = -P[prev_v].u;
                    pt.flags |= flag_weak;
                }
            } else if (pt.in_dir == -pt.out_dir) {
                pt.flags |= flag_weak;
            }
        }
    }

    fn orientationIsPostScript(h: *const Hints) bool {
        var x_min: i64 = 0;
        var x_max: i64 = 0;
        var y_min: i64 = 0;
        var y_max: i64 = 0;
        for (h.p, 0..) |pt, i| {
            if (i == 0) {
                x_min = pt.fx;
                x_max = pt.fx;
                y_min = pt.fy;
                y_max = pt.fy;
            }
            x_min = @min(x_min, pt.fx);
            x_max = @max(x_max, pt.fx);
            y_min = @min(y_min, pt.fy);
            y_max = @max(y_max, pt.fy);
        }
        if (x_min == x_max or y_min == y_max) return false;
        const xs: u32 = @intCast(@as(u64, @intCast(@abs(x_max) | @abs(x_min))));
        const xshift: u6 = @intCast(@max(@as(i32, 31 - @as(i32, @clz(@max(xs, 1)))) - 14, 0));
        const ys: u32 = @intCast(y_max - y_min);
        const yshift: u6 = @intCast(@max(@as(i32, 31 - @as(i32, @clz(@max(ys, 1)))) - 14, 0));
        var area: i64 = 0;
        for (h.contours) |first| {
            var last = first;
            while (h.p[last].next != first) last = h.p[last].next;
            var prev_x = h.p[last].fx >> xshift;
            var prev_y = h.p[last].fy >> yshift;
            var i = first;
            while (true) {
                const cx = h.p[i].fx >> xshift;
                const cy = h.p[i].fy >> yshift;
                area +%= (cy - prev_y) * (cx + prev_x);
                prev_x = cx;
                prev_y = cy;
                if (i == last) break;
                i = h.p[i].next;
            }
        }
        return area > 0;
    }

    /// The horizontal segments of every contour
    /// (`af_latin_hints_compute_segments`, vertical dimension).
    fn computeSegments(h: *Hints) void {
        const flat_threshold = @divTrunc(h.units_per_em, 14);
        const major: i8 = 1;
        var segment_dir: i8 = major;
        h.segment_count = 0;
        const P = h.p;
        for (P) |*pt| {
            pt.u = pt.fy;
            pt.v = pt.fx;
        }
        for (h.contours) |contour_first| {
            var point: u32 = contour_first;
            var last: u32 = P[point].prev;
            var on_edge = false;
            var min_pos: i64 = 32000;
            var max_pos: i64 = -32000;
            var min_coord: i64 = 32000;
            var max_coord: i64 = -32000;
            var min_flags: u16 = 0;
            var max_flags: u16 = 0;
            var min_on_coord: i64 = 32000;
            var max_on_coord: i64 = -32000;
            var segment: u32 = none;
            var prev_segment: u32 = none;
            var prev_min_pos = min_pos;
            var prev_max_pos = max_pos;
            var prev_min_coord = min_coord;
            var prev_max_coord = max_coord;
            var prev_min_flags = min_flags;
            var prev_max_flags = max_flags;
            var prev_min_on_coord = min_on_coord;
            var prev_max_on_coord = max_on_coord;

            if (absDir(P[last].out_dir) == major and absDir(P[point].out_dir) == major) {
                last = point;
                while (true) {
                    point = P[point].prev;
                    if (absDir(P[point].out_dir) != major) {
                        point = P[point].next;
                        break;
                    }
                    if (point == last) break;
                }
            }
            last = point;
            var passed = false;
            while (true) {
                if (on_edge) {
                    const u = P[point].u;
                    if (u < min_pos) min_pos = u;
                    if (u > max_pos) max_pos = u;
                    const v = P[point].v;
                    if (v < min_coord) {
                        min_coord = v;
                        min_flags = P[point].flags;
                    }
                    if (v > max_coord) {
                        max_coord = v;
                        max_flags = P[point].flags;
                    }
                    if (P[point].flags & flag_control == 0) {
                        if (v < min_on_coord) min_on_coord = v;
                        if (v > max_on_coord) max_on_coord = v;
                    }
                    if (P[point].out_dir != segment_dir or point == last) {
                        const seg = &h.segments[segment];
                        if (prev_segment == none or seg.first != h.segments[prev_segment].last) {
                            seg.last = point;
                            seg.pos = short((min_pos + max_pos) >> 1);
                            seg.delta = short((max_pos - min_pos) >> 1);
                            if ((min_flags | max_flags) & flag_control != 0 and (max_on_coord - min_on_coord) < flat_threshold)
                                seg.flags |= edge_round;
                            seg.min_coord = short(min_coord);
                            seg.max_coord = short(max_coord);
                            seg.height = seg.max_coord - seg.min_coord;
                            prev_segment = segment;
                            prev_min_pos = min_pos;
                            prev_max_pos = max_pos;
                            prev_min_coord = min_coord;
                            prev_max_coord = max_coord;
                            prev_min_flags = min_flags;
                            prev_max_flags = max_flags;
                            prev_min_on_coord = min_on_coord;
                            prev_max_on_coord = max_on_coord;
                        } else {
                            const ps = &h.segments[prev_segment];
                            if (P[ps.last].in_dir == P[point].in_dir) {
                                if (prev_min_pos < min_pos) min_pos = prev_min_pos;
                                if (prev_max_pos > max_pos) max_pos = prev_max_pos;
                                if (prev_min_coord < min_coord) {
                                    min_coord = prev_min_coord;
                                    min_flags = prev_min_flags;
                                }
                                if (prev_max_coord > max_coord) {
                                    max_coord = prev_max_coord;
                                    max_flags = prev_max_flags;
                                }
                                if (prev_min_on_coord < min_on_coord) min_on_coord = prev_min_on_coord;
                                if (prev_max_on_coord > max_on_coord) max_on_coord = prev_max_on_coord;
                                ps.last = point;
                                ps.pos = short((min_pos + max_pos) >> 1);
                                ps.delta = short((max_pos - min_pos) >> 1);
                                if ((min_flags | max_flags) & flag_control != 0 and (max_on_coord - min_on_coord) < flat_threshold)
                                    ps.flags |= edge_round
                                else
                                    ps.flags &= ~edge_round;
                                ps.min_coord = short(min_coord);
                                ps.max_coord = short(max_coord);
                                ps.height = ps.max_coord - ps.min_coord;
                            } else {
                                if (abs(prev_max_coord - prev_min_coord) > abs(max_coord - min_coord)) {
                                    if (min_pos < prev_min_pos) prev_min_pos = min_pos;
                                    if (max_pos > prev_max_pos) prev_max_pos = max_pos;
                                    ps.last = point;
                                    ps.pos = short((prev_min_pos + prev_max_pos) >> 1);
                                    ps.delta = short((prev_max_pos - prev_min_pos) >> 1);
                                } else {
                                    if (prev_min_pos < min_pos) min_pos = prev_min_pos;
                                    if (prev_max_pos > max_pos) max_pos = prev_max_pos;
                                    seg.last = point;
                                    seg.pos = short((min_pos + max_pos) >> 1);
                                    seg.delta = short((max_pos - min_pos) >> 1);
                                    if ((min_flags | max_flags) & flag_control != 0 and (max_on_coord - min_on_coord) < flat_threshold)
                                        seg.flags |= edge_round;
                                    seg.min_coord = short(min_coord);
                                    seg.max_coord = short(max_coord);
                                    seg.height = seg.max_coord - seg.min_coord;
                                    ps.* = seg.*;
                                    prev_min_pos = min_pos;
                                    prev_max_pos = max_pos;
                                    prev_min_coord = min_coord;
                                    prev_max_coord = max_coord;
                                    prev_min_flags = min_flags;
                                    prev_max_flags = max_flags;
                                    prev_min_on_coord = min_on_coord;
                                    prev_max_on_coord = max_on_coord;
                                }
                            }
                            h.segment_count -= 1;
                        }
                        on_edge = false;
                        segment = none;
                    }
                }
                if (point == last) {
                    if (passed) break;
                    passed = true;
                }
                if (!on_edge and (absDir(P[point].out_dir) == major or point == P[point].prev)) {
                    if (h.segment_count > 1000 or h.segment_count >= h.segments.len) {
                        h.segment_count = 0;
                        return;
                    }
                    segment_dir = P[point].out_dir;
                    segment = h.segment_count;
                    h.segment_count += 1;
                    if (prev_segment != none) prev_segment = segment - 1;
                    const seg = &h.segments[segment];
                    seg.* = .{ .dir = segment_dir, .first = point, .last = point };
                    min_pos = P[point].u;
                    max_pos = min_pos;
                    min_coord = P[point].v;
                    max_coord = min_coord;
                    min_flags = P[point].flags;
                    max_flags = min_flags;
                    if (P[point].flags & flag_control != 0) {
                        min_on_coord = 32000;
                        max_on_coord = -32000;
                    } else {
                        min_on_coord = P[point].v;
                        max_on_coord = min_on_coord;
                    }
                    on_edge = true;
                    if (point == P[point].prev) {
                        seg.pos = short(min_pos);
                        if (P[point].flags & flag_control != 0) seg.flags |= edge_round;
                        seg.min_coord = short(P[point].v);
                        seg.max_coord = seg.min_coord;
                        seg.height = 0;
                        on_edge = false;
                        segment = none;
                    }
                }
                point = P[point].next;
            }
        }
        for (h.segments[0..h.segment_count]) |*seg| {
            const first = &P[seg.first];
            const last = &P[seg.last];
            const first_v = first.v;
            const last_v = last.v;
            if (first_v < last_v) {
                const a = &P[first.prev];
                if (a.v < first_v) seg.height = short(seg.height + ((first_v - a.v) >> 1));
                const b = &P[last.next];
                if (b.v > last_v) seg.height = short(seg.height + ((b.v - last_v) >> 1));
            } else {
                const a = &P[first.prev];
                if (a.v > first_v) seg.height = short(seg.height + ((a.v - first_v) >> 1));
                const b = &P[last.next];
                if (b.v < last_v) seg.height = short(seg.height + ((last_v - b.v) >> 1));
            }
        }
    }

    /// Stems and serifs (`af_latin_hints_link_segments`).
    fn linkSegments(h: *Hints, widths: []const i32) void {
        const segs = h.segments[0..h.segment_count];
        const max_width: i64 = if (widths.len > 0) widths[widths.len - 1] else 0;
        var len_threshold: i64 = latinConstant(h.units_per_em, 8);
        if (len_threshold == 0) len_threshold = 1;
        const len_score: i64 = latinConstant(h.units_per_em, 6000);
        const dist_score: i64 = 3000;
        for (segs, 0..) |*seg1, ia| {
            if (seg1.dir != h.major_dir) continue;
            for (segs, 0..) |*seg2, ib| {
                const pos1 = seg1.pos;
                const pos2 = seg2.pos;
                if (seg1.dir + seg2.dir == 0 and pos2 > pos1) {
                    const min = @max(seg1.min_coord, seg2.min_coord);
                    const max = @min(seg1.max_coord, seg2.max_coord);
                    const len = max - min;
                    if (len >= len_threshold) {
                        const dist = pos2 - pos1;
                        var dist_demerit: i64 = undefined;
                        if (max_width != 0) {
                            const delta = @divTrunc(dist << 10, max_width) - (1 << 10);
                            if (delta > 10000) {
                                dist_demerit = 32000;
                            } else if (delta > 0) {
                                dist_demerit = @divTrunc(delta * delta, dist_score);
                            } else dist_demerit = 0;
                        } else dist_demerit = dist;
                        const score = dist_demerit + @divTrunc(len_score, len);
                        if (score < seg1.score) {
                            seg1.score = score;
                            seg1.link = @intCast(ib);
                        }
                        if (score < seg2.score) {
                            seg2.score = score;
                            seg2.link = @intCast(ia);
                        }
                    }
                }
            }
        }
        for (segs, 0..) |*seg1, ia| {
            const l = seg1.link;
            if (l != none) {
                if (segs[l].link != ia) {
                    seg1.link = none;
                    seg1.serif = segs[l].link;
                }
            }
        }
    }

    /// The edges: segments at about one height together
    /// (`af_latin_hints_compute_edges`, vertical dimension).
    fn computeEdges(h: *Hints, edge_distance_threshold_units: i64) void {
        const scale = h.scale;
        const segs = h.segments[0..h.segment_count];
        h.edge_count = 0;
        const segment_length_threshold: i64 = 0;
        const segment_width_threshold = divFix(32, scale);
        var edt = mulFix(edge_distance_threshold_units, scale);
        if (edt > 64 / 4) edt = 64 / 4;
        const edge_distance_threshold = divFix(edt, scale);

        for (segs, 0..) |*seg, si| {
            if (seg.height < segment_length_threshold or seg.delta > segment_width_threshold or seg.dir == dir_none) continue;
            if (seg.serif != none and 2 * seg.height < 3 * segment_length_threshold) continue;
            var found: u32 = none;
            for (h.edges[0..h.edge_count], 0..) |*edge, ee| {
                const dist = abs(seg.pos - edge.fpos);
                if (dist < edge_distance_threshold and edge.dir == seg.dir) {
                    found = @intCast(ee);
                    break;
                }
            }
            if (found == none) {
                // A new edge, kept sorted by position; of one position the
                // minor direction's first.
                var e = h.edge_count;
                while (e > 0) {
                    const before = h.edges[e - 1];
                    if (before.fpos < seg.pos) break;
                    if (before.fpos == seg.pos and seg.dir == h.major_dir) break;
                    h.edges[e] = before;
                    e -= 1;
                }
                h.edge_count += 1;
                h.edges[e] = .{
                    .first = @intCast(si),
                    .last = @intCast(si),
                    .dir = seg.dir,
                    .fpos = seg.pos,
                    .opos = mulFix(seg.pos, scale),
                };
                h.edges[e].pos = h.edges[e].opos;
                seg.edge_next = @intCast(si);
            } else {
                const edge = &h.edges[found];
                seg.edge_next = edge.first;
                segs[edge.last].edge_next = @intCast(si);
                edge.last = @intCast(si);
            }
        }
        for (segs, 0..) |*seg, si| {
            if (seg.dir != dir_none) continue;
            var found: u32 = none;
            for (h.edges[0..h.edge_count], 0..) |*edge, ee| {
                const dist = abs(seg.pos - edge.fpos);
                if (dist < edge_distance_threshold) {
                    found = @intCast(ee);
                    break;
                }
            }
            if (found != none) {
                const edge = &h.edges[found];
                seg.edge_next = edge.first;
                segs[edge.last].edge_next = @intCast(si);
                edge.last = @intCast(si);
            }
        }

        const edges = h.edges[0..h.edge_count];
        for (edges, 0..) |*edge, ei| {
            var s = edge.first;
            if (s != none) while (true) {
                segs[s].edge = @intCast(ei);
                s = segs[s].edge_next;
                if (s == edge.first) break;
            };
        }
        for (edges, 0..) |*edge, ei| {
            var is_round: i32 = 0;
            var is_straight: i32 = 0;
            var s = edge.first;
            while (true) {
                const seg = &segs[s];
                if (seg.flags & edge_round != 0) is_round += 1 else is_straight += 1;
                const is_serif = seg.serif != none and segs[seg.serif].edge != none and segs[seg.serif].edge != ei;
                if ((seg.link != none and segs[seg.link].edge != none) or is_serif) {
                    var edge2: u32 = edge.link;
                    var seg2: u32 = seg.link;
                    if (is_serif) {
                        seg2 = seg.serif;
                        edge2 = edge.serif;
                    }
                    if (edge2 != none) {
                        const edge_delta = abs(edge.fpos - edges[edge2].fpos);
                        const seg_delta = abs(seg.pos - segs[seg2].pos);
                        if (seg_delta < edge_delta) edge2 = segs[seg2].edge;
                    } else edge2 = segs[seg2].edge;
                    if (is_serif) {
                        edge.serif = edge2;
                        edges[edge2].flags |= edge_serif;
                    } else edge.link = edge2;
                }
                s = seg.edge_next;
                if (s == edge.first) break;
            }
            edge.flags = 0;
            if (is_round > 0 and is_round >= is_straight) edge.flags |= edge_round;
            if (edge.serif != none and edge.link != none) edge.serif = none;
        }
    }

    /// Each edge's nearest blue zone (`af_latin_hints_compute_blue_edges`).
    fn computeBlueEdges(h: *Hints, g: *const Globals, s: *const Sized) void {
        const scale = s.scale;
        for (h.edges[0..h.edge_count]) |*edge| {
            var best: ?i64 = null;
            var best_dist = mulFix(@divTrunc(g.units_per_em, 40), scale);
            if (best_dist > 64 / 2) best_dist = 64 / 2;
            for (g.blues[0..g.blue_count], 0..) |blue, bb| {
                if (!s.active[bb]) continue;
                const is_top = blue.flags & blue_top != 0;
                const is_major = edge.dir == h.major_dir;
                if (is_top != is_major) {
                    var dist = mulFix(abs(edge.fpos - blue.ref), scale);
                    if (dist < best_dist) {
                        best_dist = dist;
                        best = s.ref_fit[bb];
                    }
                    if (edge.flags & edge_round != 0 and dist != 0) {
                        const is_under_ref = edge.fpos < blue.ref;
                        if (is_top != is_under_ref) {
                            dist = mulFix(abs(edge.fpos - blue.shoot), scale);
                            if (dist < best_dist) {
                                best_dist = dist;
                                best = s.shoot_fit[bb];
                            }
                        }
                    }
                }
            }
            edge.blue = best;
        }
    }

    fn alignLinkedEdge(h: *Hints, base: u32, stem: u32) void {
        const e = h.edges;
        // Light mode keeps a stem's height as it is.
        const dist = e[stem].opos - e[base].opos;
        e[stem].pos = e[base].pos + dist;
    }

    /// The edges put on the grid (`af_latin_hint_edges`, vertical, light).
    fn hintEdges(h: *Hints) void {
        const edges = h.edges[0..h.edge_count];
        var anchor: u32 = none;
        var has_serifs: u32 = 0;

        for (edges, 0..) |*edge, ei| {
            if (edge.flags & edge_done != 0) continue;
            var edge1: u32 = none;
            var edge2: u32 = edge.link;
            var blue: ?i64 = edge.blue;
            if (blue != null) {
                edge1 = @intCast(ei);
            } else if (edge2 != none and edges[edge2].blue != null) {
                blue = edges[edge2].blue;
                edge1 = edge2;
                edge2 = @intCast(ei);
            }
            if (edge1 == none) continue;
            edges[edge1].pos = blue.?;
            edges[edge1].flags |= edge_done;
            if (edge2 != none and edges[edge2].blue == null) {
                h.alignLinkedEdge(edge1, edge2);
                edges[edge2].flags |= edge_done;
            }
            if (anchor == none) anchor = @intCast(ei);
        }

        for (edges, 0..) |*edge, ei| {
            if (edge.flags & edge_done != 0) continue;
            const edge2 = edge.link;
            if (edge2 == none) {
                has_serifs += 1;
                continue;
            }
            if (edges[edge2].blue != null) {
                h.alignLinkedEdge(edge2, @intCast(ei));
                edge.flags |= edge_done;
                continue;
            }
            if (anchor == none) {
                const org_len = edges[edge2].opos - edge.opos;
                const cur_len = org_len;
                var u_off: i64 = undefined;
                var d_off: i64 = undefined;
                if (cur_len <= 64) {
                    u_off = 32;
                    d_off = 32;
                } else {
                    u_off = 38;
                    d_off = 26;
                }
                if (cur_len < 96) {
                    const org_center = edge.opos + (org_len >> 1);
                    var cur_pos1 = pixRound(org_center);
                    const error1 = abs(org_center - (cur_pos1 - u_off));
                    const error2 = abs(org_center - (cur_pos1 + d_off));
                    if (error1 < error2) cur_pos1 -= u_off else cur_pos1 += d_off;
                    edge.pos = cur_pos1 - @divTrunc(cur_len, 2);
                    edges[edge2].pos = edge.pos + cur_len;
                } else edge.pos = pixRound(edge.opos);
                anchor = @intCast(ei);
                edge.flags |= edge_done;
                h.alignLinkedEdge(@intCast(ei), edge2);
            } else {
                var org_pos = edges[anchor].pos + (edge.opos - edges[anchor].opos);
                var org_len = edges[edge2].opos - edge.opos;
                var org_center = org_pos + (org_len >> 1);
                var cur_len = org_len;
                if (edges[edge2].flags & edge_done != 0) {
                    edge.pos = edges[edge2].pos - cur_len;
                } else if (cur_len < 96) {
                    var cur_pos1 = pixRound(org_center);
                    var u_off: i64 = undefined;
                    var d_off: i64 = undefined;
                    if (cur_len <= 64) {
                        u_off = 32;
                        d_off = 32;
                    } else {
                        u_off = 38;
                        d_off = 26;
                    }
                    const delta1 = abs(org_center - (cur_pos1 - u_off));
                    const delta2 = abs(org_center - (cur_pos1 + d_off));
                    if (delta1 < delta2) cur_pos1 -= u_off else cur_pos1 += d_off;
                    edge.pos = cur_pos1 - @divTrunc(cur_len, 2);
                    edges[edge2].pos = cur_pos1 + @divTrunc(cur_len, 2);
                } else {
                    org_pos = edges[anchor].pos + (edge.opos - edges[anchor].opos);
                    org_len = edges[edge2].opos - edge.opos;
                    org_center = org_pos + (org_len >> 1);
                    cur_len = org_len;
                    const cur_pos1 = pixRound(org_pos);
                    const delta1 = abs(cur_pos1 + (cur_len >> 1) - org_center);
                    const cur_pos2 = pixRound(org_pos + org_len) - cur_len;
                    const delta2 = abs(cur_pos2 + (cur_len >> 1) - org_center);
                    edge.pos = if (delta1 < delta2) cur_pos1 else cur_pos2;
                    edges[edge2].pos = edge.pos + cur_len;
                }
                edge.flags |= edge_done;
                edges[edge2].flags |= edge_done;
                if (ei > 0 and edge.pos < edges[ei - 1].pos) {
                    if (edge.link != none and abs(edges[edge.link].pos - edges[ei - 1].pos) > 16) edge.pos = edges[ei - 1].pos;
                }
            }
        }

        if (has_serifs != 0 or anchor == none) {
            for (edges, 0..) |*edge, ei| {
                if (edge.flags & edge_done != 0) continue;
                var delta: i64 = 1000;
                if (edge.serif != none) {
                    // A real serif: no edge between it and its stem
                    // overlaps them across (an accent near its letter
                    // may look like one).
                    delta = edges[edge.serif].opos - edge.opos;
                    var top: usize = undefined;
                    var bottom: usize = undefined;
                    if (delta < 0) {
                        delta = -delta;
                        top = ei;
                        bottom = edge.serif;
                    } else {
                        top = edge.serif;
                        bottom = ei;
                    }
                    if (delta < 64 + 32) {
                        const ends = h.acrossOf(&edges[top]);
                        const base = h.acrossOf(&edges[bottom]);
                        const min_pos = @min(ends[0], base[0]);
                        const max_pos = @max(ends[1], base[1]);
                        var e = bottom + 1;
                        while (e < top) : (e += 1) {
                            const ex = h.acrossOf(&edges[e]);
                            if (!((ex[0] < min_pos and ex[1] < min_pos) or (ex[0] > max_pos and ex[1] > max_pos))) {
                                delta = 1000;
                                break;
                            }
                        }
                        if (delta == 1000) continue;
                    }
                }
                if (delta < 64 + 16) {
                    edge.pos = edges[edge.serif].pos + (edge.opos - edges[edge.serif].opos);
                } else if (anchor == none) {
                    edge.pos = pixRound(edge.opos);
                    anchor = @intCast(ei);
                } else {
                    var before: isize = @as(isize, @intCast(ei)) - 1;
                    while (before >= 0) : (before -= 1) if (edges[@intCast(before)].flags & edge_done != 0) break;
                    var after: usize = ei + 1;
                    while (after < edges.len) : (after += 1) if (edges[after].flags & edge_done != 0) break;
                    if (before >= 0 and after < edges.len) {
                        const b = &edges[@intCast(before)];
                        const a = &edges[after];
                        if (a.opos == b.opos) {
                            edge.pos = b.pos;
                        } else edge.pos = b.pos + mulDiv(edge.opos - b.opos, a.pos - b.pos, a.opos - b.opos);
                    } else {
                        edge.pos = edges[anchor].pos + ((edge.opos - edges[anchor].opos + 16) & ~@as(i64, 31));
                    }
                }
                edge.flags |= edge_done;
                if (ei > 0 and edge.pos < edges[ei - 1].pos) {
                    if (edge.link != none and abs(edges[edge.link].pos - edges[ei - 1].pos) > 16) edge.pos = edges[ei - 1].pos;
                }
                if (ei + 1 < edges.len and edges[ei + 1].flags & edge_done != 0 and edge.pos > edges[ei + 1].pos) {
                    if (edge.link != none and ei > 0 and abs(edges[edge.link].pos - edges[ei - 1].pos) > 16) edge.pos = edges[ei + 1].pos;
                }
            }
        }
    }

    /// The least and most of where an edge's first and last segments
    /// start and end across (`v`, the units of x).
    fn acrossOf(h: *const Hints, edge: *const Edge) [2]i64 {
        const segs = h.segments;
        const P = h.p;
        const a = P[segs[edge.first].first].v;
        const b = P[segs[edge.first].last].v;
        const c = P[segs[edge.last].first].v;
        const d = P[segs[edge.last].last].v;
        return .{ @min(@min(a, b), @min(c, d)), @max(@max(a, b), @max(c, d)) };
    }

    fn alignEdgePoints(h: *Hints) void {
        const P = h.p;
        for (h.segments[0..h.segment_count]) |seg| {
            if (seg.edge == none) continue;
            const pos = h.edges[seg.edge].pos;
            var point = seg.first;
            while (true) {
                P[point].y = pos;
                P[point].flags |= flag_touch;
                if (point == seg.last) break;
                point = P[point].next;
            }
        }
    }

    fn alignStrongPoints(h: *Hints) void {
        const edges = h.edges[0..h.edge_count];
        if (edges.len == 0) return;
        for (h.p) |*point| {
            if (point.flags & flag_touch != 0) continue;
            if (point.flags & flag_weak != 0) continue;
            var u = point.fy;
            const ou = point.oy;
            const fu = u;
            store: {
                const first = &edges[0];
                if (first.fpos - u >= 0) {
                    u = first.pos - (first.opos - ou);
                    break :store;
                }
                const last = &edges[edges.len - 1];
                if (u - last.fpos >= 0) {
                    u = last.pos + (ou - last.opos);
                    break :store;
                }
                var min: usize = 0;
                var max: usize = edges.len;
                if (max <= 8) {
                    var nn: usize = 0;
                    while (nn < max) : (nn += 1) if (edges[nn].fpos >= u) break;
                    if (edges[nn].fpos == u) {
                        u = edges[nn].pos;
                        break :store;
                    }
                    min = nn;
                } else {
                    while (min < max) {
                        const mid = (max + min) >> 1;
                        const fpos = edges[mid].fpos;
                        if (u < fpos) {
                            max = mid;
                        } else if (u > fpos) {
                            min = mid + 1;
                        } else {
                            u = edges[mid].pos;
                            break :store;
                        }
                    }
                }
                const before = &edges[min - 1];
                const after = &edges[min];
                if (before.scale == 0) before.scale = divFix(after.pos - before.pos, after.fpos - before.fpos);
                u = before.pos + mulFix(fu - before.fpos, before.scale);
            }
            point.y = u;
            point.flags |= flag_touch;
        }
    }

    fn iupShift(h: *Hints, p1: u32, p2: u32, ref: u32) void {
        const P = h.p;
        const delta = P[ref].u - P[ref].v;
        if (delta == 0) return;
        var p = p1;
        while (p < ref) : (p += 1) P[p].u = P[p].v + delta;
        p = ref + 1;
        while (p <= p2) : (p += 1) P[p].u = P[p].v + delta;
    }

    fn iupInterp(h: *Hints, p1: u32, p2: u32, ref1_in: u32, ref2_in: u32) void {
        if (p1 > p2) return;
        const P = h.p;
        var ref1 = ref1_in;
        var ref2 = ref2_in;
        if (P[ref1].v > P[ref2].v) {
            const t = ref1;
            ref1 = ref2;
            ref2 = t;
        }
        const va = P[ref1].v;
        const vb = P[ref2].v;
        const ua = P[ref1].u;
        const ub = P[ref2].u;
        const d1 = ua - va;
        const d2 = ub - vb;
        var p = p1;
        if (ua == ub or va == vb) {
            while (p <= p2) : (p += 1) {
                var u = P[p].v;
                if (u <= va) {
                    u += d1;
                } else if (u >= vb) {
                    u += d2;
                } else u = ua;
                P[p].u = u;
            }
        } else {
            const scale = divFix(ub - ua, vb - va);
            while (p <= p2) : (p += 1) {
                var u = P[p].v;
                if (u <= va) {
                    u += d1;
                } else if (u >= vb) {
                    u += d2;
                } else u = ua + mulFix(u - va, scale);
                P[p].u = u;
            }
        }
    }

    fn alignWeakPoints(h: *Hints) void {
        const P = h.p;
        for (P) |*point| {
            point.u = point.y;
            point.v = point.oy;
        }
        for (h.contours) |contour_first| {
            var point = contour_first;
            const end_point = P[contour_first].prev;
            const first_point = point;
            while (true) {
                if (point > end_point) break;
                if (P[point].flags & flag_touch != 0) break;
                point += 1;
            }
            if (point > end_point) continue;
            const first_touched = point;
            var last_touched: u32 = undefined;
            outer: while (true) {
                while (point < end_point and P[point + 1].flags & flag_touch != 0) point += 1;
                last_touched = point;
                point += 1;
                while (true) {
                    if (point > end_point) break :outer;
                    if (P[point].flags & flag_touch != 0) break;
                    point += 1;
                }
                h.iupInterp(last_touched + 1, point - 1, last_touched, point);
            }
            if (last_touched == first_touched) {
                h.iupShift(first_point, end_point, first_touched);
            } else {
                if (last_touched < end_point) h.iupInterp(last_touched + 1, end_point, last_touched, first_touched);
                if (first_touched > 0) h.iupInterp(first_point, first_touched - 1, last_touched, first_touched);
            }
        }
        for (P) |*point| point.y = point.u;
    }

};

fn absDir(d: i8) i8 {
    return if (d < 0) -d else d;
}

fn short(x: i64) i64 {
    const t: i16 = @truncate(x);
    return t;
}

fn latinConstant(units_per_em: i64, c: i64) i64 {
    return @divTrunc(c * units_per_em, 2048);
}

fn unitOf(v: f32) i64 {
    if (!(v > -32768 and v < 32767)) return 0;
    return @intFromFloat(@round(v));
}

// --- Per font --------------------------------------------------------

const BlueString = struct { chars: []const u8, top: bool, flags: u8 };
const blue_strings = [_]BlueString{
    .{ .chars = "THEZOCQS", .top = true, .flags = blue_top },
    .{ .chars = "HEZLOCUS", .top = false, .flags = blue_bottom },
    .{ .chars = "fijkdbh", .top = true, .flags = blue_top },
    .{ .chars = "uvxzoesc", .top = true, .flags = blue_top | blue_adjustment },
    .{ .chars = "nrxzoesc", .top = false, .flags = blue_bottom_small },
    .{ .chars = "pqgjy", .top = false, .flags = 0 },
};

const Range = struct { first: u32, last: u32 };
const latin_ranges = [_]Range{
    .{ .first = 0x0020, .last = 0x007F }, .{ .first = 0x00A0, .last = 0x00A9 }, .{ .first = 0x00AB, .last = 0x00B1 },
    .{ .first = 0x00B4, .last = 0x00B8 }, .{ .first = 0x00BB, .last = 0x00FF }, .{ .first = 0x0100, .last = 0x017F },
    .{ .first = 0x0180, .last = 0x024F }, .{ .first = 0x0250, .last = 0x02AF }, .{ .first = 0x02B9, .last = 0x02DF },
    .{ .first = 0x02E5, .last = 0x02FF }, .{ .first = 0x0300, .last = 0x036F }, .{ .first = 0x1AB0, .last = 0x1ABE },
    .{ .first = 0x1D00, .last = 0x1D2B }, .{ .first = 0x1D6B, .last = 0x1D77 }, .{ .first = 0x1D79, .last = 0x1D7F },
    .{ .first = 0x1D80, .last = 0x1D9A }, .{ .first = 0x1DC0, .last = 0x1DFF }, .{ .first = 0x1E00, .last = 0x1EFF },
    .{ .first = 0x2000, .last = 0x206F }, .{ .first = 0x20A0, .last = 0x20B8 }, .{ .first = 0x20BA, .last = 0x20CF },
    .{ .first = 0x2150, .last = 0x218F }, .{ .first = 0x2C60, .last = 0x2C7B }, .{ .first = 0x2C7E, .last = 0x2C7F },
    .{ .first = 0x2E00, .last = 0x2E7F }, .{ .first = 0xA720, .last = 0xA76F }, .{ .first = 0xA771, .last = 0xA7F7 },
    .{ .first = 0xA7FA, .last = 0xA7FF }, .{ .first = 0xAB30, .last = 0xAB5B }, .{ .first = 0xAB60, .last = 0xAB6F },
    .{ .first = 0xFB00, .last = 0xFB06 }, .{ .first = 0x1D400, .last = 0x1D7FF },
};
const nonbase_ranges = [_]Range{
    .{ .first = 0x005E, .last = 0x0060 }, .{ .first = 0x007E, .last = 0x007E }, .{ .first = 0x00A8, .last = 0x00A9 },
    .{ .first = 0x00AE, .last = 0x00B0 }, .{ .first = 0x00B4, .last = 0x00B4 }, .{ .first = 0x00B8, .last = 0x00B8 },
    .{ .first = 0x00BC, .last = 0x00BE }, .{ .first = 0x02B9, .last = 0x02DF }, .{ .first = 0x02E5, .last = 0x02FF },
    .{ .first = 0x0300, .last = 0x036F }, .{ .first = 0x1AB0, .last = 0x1ABE }, .{ .first = 0x1DC0, .last = 0x1DFF },
    .{ .first = 0x2017, .last = 0x2017 }, .{ .first = 0x203E, .last = 0x203E }, .{ .first = 0xA788, .last = 0xA788 },
    .{ .first = 0xA7F8, .last = 0xA7FA },
};

fn inRanges(ranges: []const Range, code: u32) bool {
    for (ranges) |r| if (code >= r.first and code <= r.last) return true;
    return false;
}

fn readGlyph(font: *const Font, glyph: u32, c: *Contours) bool {
    c.point_count = 0;
    c.end_count = 0;
    c.part_count = 0;
    c.short = false;
    return _outline.contours(font, glyph, c, .{ 1, 0, 0, 1, 0, 0 }, 0);
}

/// Room a glyph's hinting is worked out in, lent by the caller: `get`
/// answers at least `bytes` (`roomOf` the glyph's points), or null
/// without memory.
pub const Room = struct {
    context: *anyopaque,
    get: *const fn (context: *anyopaque, bytes: usize) ?[]u8,

    /// The room of `slice`, as long as it is.
    pub fn within(slice: *[]u8) Room {
        return .{ .context = @ptrCast(slice), .get = &fixed };
    }

    fn fixed(context: *anyopaque, bytes: usize) ?[]u8 {
        const slice: *[]u8 = @ptrCast(@alignCast(context));
        return if (slice.len >= bytes) slice.* else null;
    }
};

/// Whether `font` may be hinted here: not opened plain, of outlines, and
/// of quadratic curves.
pub fn hintable(font: *const Font) bool {
    return !font.plain and _outline.hasOutlines(font) and !_outline.isCubic(font);
}

/// What `font` is hinted with, found from its glyphs, kept in
/// `font.hint`: read with `c`, the points of one glyph, and worked out
/// in `room`; `coverage`, `coverageBytes` long, says which glyphs are
/// Latin (null: all are). A font hinted otherwise - one of cubic
/// curves, of pictures, opened plain, of no Latin letters - is left
/// with `on` false.
pub fn init(font: *Font, c: *Contours, room: Room, coverage: ?[]u8) void {
    font.hint = .{};
    if (!hintable(font)) return;
    const g = &font.hint;
    g.units_per_em = @intCast(font.units_per_em);
    const upem: i64 = g.units_per_em;

    // The standard stem height, from the first of `o O 0` the font has.
    g.width_count = 0;
    for ("oO0") |ch| {
        const glyph = _outline.glyphIndex(font, ch);
        if (glyph == 0) continue;
        if (!readGlyph(font, glyph, c) or c.point_count == 0) break;
        const bytes = room.get(room.context, roomOf(c.point_count, c.end_count)) orelse break;
        var h = Hints.of(bytes, c.point_count, c.end_count, 0x10000, 0x10000, upem) orelse break;
        h.reload(c.points[0..c.point_count], c.ends[0..c.end_count]);
        h.computeSegments();
        h.linkSegments(&.{});
        var n: u32 = 0;
        for (h.segments[0..h.segment_count], 0..) |seg, si| {
            const l = seg.link;
            if (l != none and h.segments[l].link == si and l > si) {
                if (n < max_widths) {
                    g.widths[n] = @intCast(abs(seg.pos - h.segments[l].pos));
                    n += 1;
                }
            }
        }
        sortAndQuantize(&g.widths, &n, @divTrunc(upem, 100));
        g.width_count = n;
        break;
    }
    const stdw: i64 = if (g.width_count > 0) g.widths[0] else latinConstant(upem, 50);
    g.edge_distance_threshold = @intCast(@divTrunc(stdw, 5));
    g.standard_width = @intCast(stdw);

    initBlues(font, g, c);
    if (g.blue_count == 0) return;

    if (coverage) |bytes| {
        if (bytes.len >= coverageBytes(font.glyph_count)) {
            @memset(bytes[0..coverageBytes(font.glyph_count)], 0);
            markCoverage(font, bytes.ptr);
            g.coverage = bytes.ptr;
        }
    }
    g.on = true;
}

fn sortAndQuantize(table: *[max_widths]i32, count: *u32, threshold: i64) void {
    if (count.* <= 1) return;
    const n = count.*;
    var i: u32 = 1;
    while (i < n) : (i += 1) {
        var j = i;
        while (j > 0) : (j -= 1) {
            if (table[j] >= table[j - 1]) break;
            const t = table[j];
            table[j] = table[j - 1];
            table[j - 1] = t;
        }
    }
    var cur_idx: u32 = 0;
    var cur_val: i64 = table[0];
    i = 1;
    while (i < n) : (i += 1) {
        if (table[i] - cur_val > threshold or i == n - 1) {
            var sum: i64 = 0;
            if (table[i] - cur_val <= threshold and i == n - 1) i += 1;
            var j = cur_idx;
            while (j < i) : (j += 1) {
                sum += table[j];
                table[j] = 0;
            }
            table[cur_idx] = @intCast(@divTrunc(sum, @as(i64, j)));
            if (i < n - 1) {
                cur_idx = i + 1;
                cur_val = table[cur_idx];
            }
        }
    }
    cur_idx = 1;
    i = 1;
    while (i < n) : (i += 1) {
        if (table[i] != 0) {
            table[cur_idx] = table[i];
            cur_idx += 1;
        }
    }
    count.* = cur_idx;
}

fn initBlues(font: *const Font, g: *Globals, c: *Contours) void {
    const flat_threshold = @divTrunc(@as(i64, g.units_per_em), 14);
    g.blue_count = 0;
    for (blue_strings) |bs| {
        var flats: [16]i64 = undefined;
        var rounds: [16]i64 = undefined;
        var num_flats: usize = 0;
        var num_rounds: usize = 0;
        var ascender: i64 = 0;
        var descender: i64 = 0;
        for (bs.chars) |ch| {
            const glyph = _outline.glyphIndex(font, ch);
            if (glyph == 0) continue;
            if (!readGlyph(font, glyph, c) or c.point_count <= 2) continue;
            const pts = c.points[0..c.point_count];
            var best_point: i64 = -1;
            var best_contour_first: i64 = -1;
            var best_contour_last: i64 = -1;
            var best_y: i64 = 0;
            var last: i64 = -1;
            for (c.ends[0..c.end_count]) |end| {
                const first = last + 1;
                last = @as(i64, end) - 1;
                if (last <= first) continue;
                var pp = first;
                while (pp <= last) : (pp += 1) {
                    const y = unitOf(pts[@intCast(pp)].y);
                    if (bs.top) {
                        if (best_point < 0 or y > best_y) {
                            best_point = pp;
                            best_y = y;
                            ascender = @max(ascender, best_y);
                        } else descender = @min(descender, y);
                    } else {
                        if (best_point < 0 or y < best_y) {
                            best_point = pp;
                            best_y = y;
                            descender = @min(descender, best_y);
                        } else ascender = @max(ascender, y);
                    }
                }
                if (best_point > best_contour_last) {
                    best_contour_first = first;
                    best_contour_last = last;
                }
            }
            if (best_point < 0) continue;
            const bp: usize = @intCast(best_point);
            const best_x = unitOf(pts[bp].x);
            var seg_first: i64 = best_point;
            var seg_last: i64 = best_point;
            var on_first: i64 = if (pts[bp].on) best_point else -1;
            var on_last: i64 = on_first;
            var prev = best_point;
            var next = prev;
            while (true) {
                if (prev > best_contour_first) prev -= 1 else prev = best_contour_last;
                const q = pts[@intCast(prev)];
                const dist = abs(unitOf(q.y) - best_y);
                if (dist > 5) if (abs(unitOf(q.x) - best_x) <= 20 * dist) break;
                seg_first = prev;
                if (q.on) {
                    on_first = prev;
                    if (on_last < 0) on_last = prev;
                }
                if (prev == best_point) break;
            }
            while (true) {
                if (next < best_contour_last) next += 1 else next = best_contour_first;
                const q = pts[@intCast(next)];
                const dist = abs(unitOf(q.y) - best_y);
                if (dist > 5) if (abs(unitOf(q.x) - best_x) <= 20 * dist) break;
                seg_last = next;
                if (q.on) {
                    on_last = next;
                    if (on_first < 0) on_first = next;
                }
                if (next == best_point) break;
            }
            var round: bool = undefined;
            if (on_first >= 0 and on_last >= 0 and abs(unitOf(pts[@intCast(on_last)].x) - unitOf(pts[@intCast(on_first)].x)) > flat_threshold) {
                round = false;
            } else round = !pts[@intCast(seg_first)].on or !pts[@intCast(seg_last)].on;
            if (round) {
                rounds[num_rounds] = best_y;
                num_rounds += 1;
            } else {
                flats[num_flats] = best_y;
                num_flats += 1;
            }
        }
        if (num_flats == 0 and num_rounds == 0) continue;
        sortPos(rounds[0..num_rounds]);
        sortPos(flats[0..num_flats]);
        const blue = &g.blues[g.blue_count];
        g.blue_count += 1;
        var ref: i64 = undefined;
        var shoot: i64 = undefined;
        if (num_flats == 0) {
            ref = rounds[num_rounds / 2];
            shoot = ref;
        } else if (num_rounds == 0) {
            ref = flats[num_flats / 2];
            shoot = ref;
        } else {
            ref = flats[num_flats / 2];
            shoot = rounds[num_rounds / 2];
        }
        if (shoot != ref) {
            const over_ref = shoot > ref;
            if (bs.top != over_ref) {
                ref = @divTrunc(shoot + ref, 2);
                shoot = ref;
            }
        }
        blue.* = .{
            .ref = @intCast(ref),
            .shoot = @intCast(shoot),
            .ascender = @intCast(ascender),
            .descender = @intCast(descender),
            .flags = bs.flags,
        };
    }
    if (g.blue_count == 0) return;
    // Zones in order, bottom to top; a top zone's overshoot no higher
    // than the next zone.
    var sorted: [max_blues]u32 = undefined;
    for (0..g.blue_count) |i| sorted[i] = @intCast(i);
    const bottom = struct {
        fn of(b: Blue) i32 {
            return if (b.flags & blue_top != 0) b.ref else b.shoot;
        }
    }.of;
    var i: u32 = 1;
    while (i < g.blue_count) : (i += 1) {
        var j = i;
        while (j > 0) : (j -= 1) {
            if (bottom(g.blues[sorted[j]]) >= bottom(g.blues[sorted[j - 1]])) break;
            const t = sorted[j];
            sorted[j] = sorted[j - 1];
            sorted[j - 1] = t;
        }
    }
    i = 0;
    while (i + 1 < g.blue_count) : (i += 1) {
        const a = &g.blues[sorted[i]];
        const b = &g.blues[sorted[i + 1]];
        const a_val = if (a.flags & blue_top != 0) &a.shoot else &a.ref;
        const b_val = if (b.flags & blue_top != 0) b.shoot else b.ref;
        if (a_val.* > b_val) a_val.* = b_val;
    }
}

fn sortPos(t: []i64) void {
    var i: usize = 1;
    while (i < t.len) : (i += 1) {
        var j = i;
        while (j > 0) : (j -= 1) {
            if (t[j] >= t[j - 1]) break;
            const s = t[j];
            t[j] = t[j - 1];
            t[j - 1] = s;
        }
    }
}

/// Which glyphs the character map gives which script.
fn markCoverage(font: *const Font, bytes: [*]u8) void {
    const count = font.glyph_count;
    const Mark = struct {
        fn code(f: *const Font, b: [*]u8, n: u32, ch: u32, glyph: u32) void {
            _ = f;
            if (inRanges(&latin_ranges, ch)) {
                mark(b, n, glyph, latin_mapped | (if (inRanges(&nonbase_ranges, ch)) nonbase else 0));
            } else mark(b, n, glyph, other_mapped);
        }
    };
    const map = font.cmap;
    if (!font.cmap_roman and font.cmap_format == 4) {
        const said: u32 = _outline.wordIn(font, map, 6) / 2;
        const segments: u32 = @min(said, (map.len -| 16) / 8);
        const ends: u32 = 14;
        const starts = ends + segments * 2 + 2;
        const deltas = starts + segments * 2;
        const offsets = deltas + segments * 2;
        var s: u32 = 0;
        while (s < segments) : (s += 1) {
            const end: u32 = _outline.wordIn(font, map, ends + s * 2);
            const start: u32 = _outline.wordIn(font, map, starts + s * 2);
            const delta: u32 = _outline.wordIn(font, map, deltas + s * 2);
            const offset: u32 = _outline.wordIn(font, map, offsets + s * 2);
            if (start > end) continue;
            var ch = start;
            while (ch <= end) : (ch += 1) {
                var glyph: u32 = undefined;
                if (offset == 0) {
                    glyph = (ch + delta) & 0xFFFF;
                } else {
                    const raw: u32 = _outline.wordIn(font, map, offsets + s * 2 + offset + (ch - start) * 2);
                    glyph = if (raw == 0) 0 else (raw + delta) & 0xFFFF;
                }
                Mark.code(font, bytes, count, ch, glyph);
                if (ch == 0xFFFF) break;
            }
        }
        return;
    }
    if (!font.cmap_roman and (font.cmap_format == 12 or font.cmap_format == 13)) {
        const groups: u32 = @min(_outline.longIn(font, map, 12), (map.len -| 16) / 12);
        var gi: u32 = 0;
        while (gi < groups) : (gi += 1) {
            const at = 16 + gi * 12;
            const first = _outline.longIn(font, map, at);
            const last = @min(_outline.longIn(font, map, at + 4), 0x10FFFF);
            const glyph0 = _outline.longIn(font, map, at + 8);
            if (first > last) continue;
            var ch = first;
            while (ch <= last) : (ch += 1) {
                const glyph = if (font.cmap_format == 13) glyph0 else glyph0 +| (ch - first);
                if (glyph >= count and font.cmap_format == 12) break;
                Mark.code(font, bytes, count, ch, glyph);
            }
        }
        return;
    }
    var ch: u32 = 0;
    while (ch <= 0xFFFF) : (ch += 1) {
        const glyph = _outline.glyphIndex(font, ch);
        if (glyph != 0) Mark.code(font, bytes, count, ch, glyph);
    }
}

// --- Per size --------------------------------------------------------

/// The hinting of `font` at a vertical scale of `y_scale`, 16.16 from
/// units to 26.6 pixels.
pub fn size(g: *const Globals, y_scale: i64) Sized {
    var s = Sized{};
    if (!g.on or y_scale <= 0) return s;
    var scale = y_scale;
    for (g.blues[0..g.blue_count]) |blue| {
        if (blue.flags & blue_adjustment == 0) continue;
        const scaled = mulFix(blue.shoot, scale);
        const fitted = (scaled + 40) & ~@as(i64, 63);
        if (scaled != fitted and scaled != 0) {
            const new_scale = mulDiv(scale, fitted, scaled);
            var max_height: i64 = g.units_per_em;
            for (g.blues[0..g.blue_count]) |b| {
                max_height = @max(max_height, b.ascender);
                max_height = @max(max_height, -@as(i64, b.descender));
            }
            const dist = mulFix(max_height, new_scale - scale);
            if (-128 < dist and dist < 128) scale = new_scale;
        }
        break;
    }
    s.scale = scale;
    s.x_scale = y_scale;
    for (g.blues[0..g.blue_count], 0..) |blue, nn| {
        const ref_cur = mulFix(blue.ref, scale);
        const shoot_cur = mulFix(blue.shoot, scale);
        s.ref_fit[nn] = ref_cur;
        s.shoot_fit[nn] = shoot_cur;
        const dist = mulFix(@as(i64, blue.ref) - blue.shoot, scale);
        if (dist <= 48 and dist >= -48) {
            var delta2 = abs(dist);
            if (delta2 < 32) {
                delta2 = 0;
            } else if (delta2 < 48) {
                delta2 = 32;
            } else delta2 = 64;
            if (dist < 0) delta2 = -delta2;
            s.ref_fit[nn] = pixRound(ref_cur);
            s.shoot_fit[nn] = s.ref_fit[nn] - delta2;
            s.active[nn] = true;
        }
    }
    s.on = true;
    return s;
}

// --- Per glyph -------------------------------------------------------

/// Whether `glyph` is hinted here: a Latin glyph of a font hinted.
pub fn hints(g: *const Globals, s: *const Sized, glyph: u32) bool {
    // The missing glyph is no script's: FreeType's fallback style hints it.
    if (!s.on or !g.on or glyph == 0) return false;
    const cov = coverageOf(g, glyph);
    return !(cov & other_mapped != 0 and cov & latin_mapped == 0);
}

/// `glyph`'s points in `c` hinted at `s`: each one's height replaced by
/// the hinted one, in units of `factor` pixels (the size's unhinted
/// scale), so that `y * factor` is its height in pixels above the
/// baseline. False, `c` as it was, for a glyph hinted otherwise
/// (`hints`) or one `room` (`roomOf` its points) is too small for.
pub fn hint(g: *const Globals, s: *const Sized, glyph: u32, c: *Contours, factor: f32, room: []u8) bool {
    if (!hints(g, s, glyph) or !(factor > 0)) return false;
    if (c.point_count == 0) return true;
    var h = Hints.of(room, c.point_count, c.end_count, s.scale, s.x_scale, g.units_per_em) orelse return false;
    h.reload(c.points[0..c.point_count], c.ends[0..c.end_count]);

    h.computeSegments();
    h.linkSegments(g.widths[0..g.width_count]);
    h.computeEdges(g.edge_distance_threshold);

    if (coverageOf(g, glyph) & nonbase == 0) h.computeBlueEdges(g, s);
    h.hintEdges();
    h.alignEdgePoints();
    h.alignStrongPoints();
    h.alignWeakPoints();
    const per_unit = 1.0 / (64.0 * factor);
    for (c.points[0..c.point_count], h.p) |*p, q| p.y = @as(f32, @floatFromInt(q.y)) * per_unit;
    return true;
}
