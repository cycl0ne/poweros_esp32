// SPDX-License-Identifier: MIT
//! The layers of a stacking context and the groups a box opens, as the
//! painter has them (moved out of paint.zig): `Layers` and `layersWith`
//! put a context's boxes in the order they are painted; a group is opened
//! for opacity, filters, blending, isolation, `clip-path` and masks.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const memory_mod = @import("../../memory.zig");
const seam = @import("../seam.zig");
const box_mod = @import("../box.zig");
const pictures_mod = @import("../pictures.zig");
const sources = @import("../sources.zig");
const position = @import("../position.zig");
const fx_mod = @import("../fx.zig");
const shape_mod = @import("../shape.zig");
const motion = @import("../motion.zig");
const Box = box_mod.Box;
const Error = memory_mod.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;
const paint = @import("../paint.zig");
const Kind = paint.Kind;
const Item = paint.Item;
const most_shifts = paint.most_shifts;
const Area = paint.Area;
const all_sides = paint.all_sides;
const apart = paint.apart;
const Lengths = paint.Lengths;
const toPx = paint.toPx;
const Placed = paint.Placed;
const Placer = paint.Placer;
const DepthRole = paint.DepthRole;
const depthRole = paint.depthRole;
const Painter = paint.Painter;
const paint_widgets = @import("widgets.zig");
const colourOf = paint_widgets.colourOf;
const backdropRoot = paint_widgets.backdropRoot;
const paint_borders = @import("borders.zig");
const itemOf = paint_borders.itemOf;
const paint_backgrounds = @import("backgrounds.zig");
const svg_filter = @import("../svg_filter.zig");
const css_lists = @import("../css_lists.zig");
const tree = @import("../../tree.zig");
const inline_svg = @import("../inline_svg.zig");
const svg_clip = @import("../svg_clip.zig");
const foreignViewBox = paint_backgrounds.foreignViewBox;
const blendOf = paint_backgrounds.blendOf;
const along = paint_backgrounds.along;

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
pub fn blockRasters(items: []const Item, store: *fx_mod.Store, faces: anytype) void {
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
pub fn zoomRasters(items: []const Item, store: *fx_mod.Store, faces: anytype) bool {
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

/// The pixels of a picture of `width` by `height` that a copy of `tiles`
/// - or a cut-off `picture` - is drawn from (left, top, right, bottom),
/// and where that copy is, in 64ths.
pub const Part = struct { from: [4]i32, tile: paint.Tile };

/// The part of a picture of `width` by `height` that `source` names
/// (`Item.source`), drawn onto `given`, as Blink and Skia draw a part of
/// a picture, within `area` - the item's: left, top, width, height, in
/// 64ths. Where one copy covers the area - drawn once along a side, or
/// repeated with the area within one copy - only what shows of it is
/// drawn, as Blink draws a background its one tile covers
/// (`DrawTiledBackground`, `ComputeSubsetForBackground`) and a picture
/// cut off. A part drawn once (no steps) reaches out to the whole
/// pixels it touches, and its copy grows with it, so its edges mix only
/// with the pixels of that part: a pixel it shows a sliver of, and none
/// past it (Chrome 159). A part repeated is rounded to the nearest
/// pixels. Null where none of it is left.
pub fn partOf(given: paint.Tile, given_source: [4]f32, width: u32, height: u32, area: [4]i32) ?Part {
    const size = [2]f64{ @floatFromInt(width), @floatFromInt(height) };
    var tile = given;
    var source = given_source;
    if (shownOf(given, given_source, area)) |s| {
        tile = s.tile;
        source = s.source;
    }
    const once = tile.step_x == 0 and tile.step_y == 0;
    var from: [4]i32 = undefined;
    var out = tile;
    for (0..2) |axis| {
        const lo = @as(f64, source[axis]) * size[axis];
        const hi = @as(f64, source[axis + 2]) * size[axis];
        // A 256th of a pixel's slack: a share's rounding is no sliver.
        const slack = 1.0 / 256.0;
        const a = std.math.clamp(if (once) @floor(lo + slack) else @round(lo), 0, size[axis]);
        const b = std.math.clamp(if (once) @ceil(hi - slack) else @round(hi), 0, size[axis]);
        if (b <= a) return null;
        from[axis] = @intFromFloat(a);
        from[axis + 2] = @intFromFloat(b);
        if (!once or hi <= lo) continue;
        const start = if (axis == 0) tile.x else tile.y;
        const length: f64 = @floatFromInt(if (axis == 0) tile.width else tile.height);
        const per = length / (hi - lo);
        const most: f64 = std.math.maxInt(i32) / 2;
        const moved: i32 = @intFromFloat(std.math.clamp(@round(@as(f64, @floatFromInt(start)) + (a - lo) * per), -most, most));
        const grown: i32 = @intFromFloat(std.math.clamp(@round((b - a) * per), 1, most));
        if (axis == 0) {
            out.x = moved;
            out.width = grown;
        } else {
            out.y = moved;
            out.height = grown;
        }
    }
    return .{ .from = from, .tile = out };
}

/// What shows of the one copy of `tile` that covers `area` (`partOf`):
/// its part of `source` and where that part is, drawn once; null where
/// two copies show, or all of the copy does.
fn shownOf(tile: paint.Tile, source: [4]f32, area: [4]i32) ?struct { tile: paint.Tile, source: [4]f32 } {
    if (tile.width <= 0 or tile.height <= 0 or area[2] <= 0 or area[3] <= 0) return null;
    var at = [2]i64{ tile.x, tile.y };
    const steps = [2]i64{ tile.step_x, tile.step_y };
    const lengths = [2]i64{ tile.width, tile.height };
    var from: [2]i64 = undefined;
    var to: [2]i64 = undefined;
    for (0..2) |axis| {
        const start: i64 = area[axis];
        const end = start + area[axis + 2];
        if (steps[axis] > 0) {
            // The copy the area starts in, which has to reach its end.
            at[axis] += @divFloor(start - at[axis], steps[axis]) * steps[axis];
            if (at[axis] + lengths[axis] < end) return null;
        }
        from[axis] = @max(at[axis], start);
        to[axis] = @min(at[axis] + lengths[axis], end);
        if (to[axis] <= from[axis]) return null;
    }
    if (from[0] == at[0] and from[1] == at[1] and to[0] == at[0] + lengths[0] and to[1] == at[1] + lengths[1]) return null;
    var shares: [4]f32 = undefined;
    for (0..2) |axis| {
        const l: f64 = @floatFromInt(lengths[axis]);
        const span = @as(f64, source[axis + 2]) - source[axis];
        shares[axis] = @floatCast(source[axis] + @as(f64, @floatFromInt(from[axis] - at[axis])) / l * span);
        shares[axis + 2] = @floatCast(source[axis] + @as(f64, @floatFromInt(to[axis] - at[axis])) / l * span);
    }
    return .{
        .tile = .{ .x = @intCast(from[0]), .y = @intCast(from[1]), .width = @intCast(to[0] - from[0]), .height = @intCast(to[1] - from[1]) },
        .source = shares,
    };
}

/// A rectangle of the page in 64ths - left, top, right, bottom -; null
/// for one with no bounds.
pub const Reach = ?[4]i32;

/// Where a drawing item draws, at its place in the list, in 64ths: its
/// box, and a glyph's ink past its line, as `DrawPage` finds it.
pub fn inkOf(item: *const Item) [4]i32 {
    const past: i32 = switch (item.kind) {
        .text => @divTrunc(item.height, 2) +| 2 * seam.unit,
        .stroke => (@divTrunc(item.height, 2) +| 2 * seam.unit) +| item.stroke,
        else => 0,
    };
    return .{ item.x -| past, item.y -| past, (item.x +| item.width) +| past, (item.y +| item.height) +| past };
}

/// `r` wherever a move within `range` - least and most across, least
/// and most down - takes it.
pub fn movedBy(r: [4]i32, range: ?[4]i32) Reach {
    const m = range orelse return null;
    return .{ r[0] +| m[0], r[1] +| m[1], r[2] +| m[2], r[3] +| m[3] };
}

pub fn meet(a: Reach, b: Reach) Reach {
    const x = a orelse return b;
    const y = b orelse return a;
    return .{ @max(x[0], y[0]), @max(x[1], y[1]), @min(x[2], y[2]), @min(x[3], y[3]) };
}

/// How far a sticky box moves, either way, as what it keeps to scrolls:
/// within its containing block.
pub fn stickyRange(box: *const Box) [4]i32 {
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
pub const Rects = struct {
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
pub fn landingOf(g: *const fx_mod.Group, item: *const Item, range: ?[4]i32, clip: Reach) Reach {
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
pub const Level = struct {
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
pub fn rangeWithin(levels: []const Level, from: usize, to: usize) ?[4]i32 {
    var r = [4]i32{ 0, 0, 0, 0 };
    for (levels[from + 1 .. to + 1]) |l| {
        const m = l.local() orelse return null;
        r = .{ r[0] +| m[0], r[1] +| m[1], r[2] +| m[2], r[3] +| m[3] };
    }
    return r;
}

/// Whether two rectangles meet, as `Rects.meets` has it: anywhere for
/// null, nowhere for an empty `a`.
pub fn reachesMeet(a: Reach, b: Reach) bool {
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
pub const Movers = struct {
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
pub fn joinedReach(a: Reach, b: Reach) Reach {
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
pub const OpenGroup = struct { doing: bool, above: bool, lands: Reach, spreads: bool = false };

/// `layersOf`, the groups that move in boxes that scroll drawn apart
/// with `in_scrolls`, and whether any is put in `scrolled`; read with
/// `room`.
pub fn layersWith(items: []const Item, fx: *const fx_mod.Store, size: [2]i32, port: [2]i32, in_scrolls: bool, scrolled: *bool, room: *LayersRoom) void {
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

/// A stacking context opened as a group, where it is one: less
/// opaque, transformed - not an inline box's parts (`inline`), which
/// no transform moves -, filtered, blended, filtering what is under
/// it, or isolated. Its place in the effects where it is; null.
/// Placed as `given` says where it says - a drawn `<foreignObject>`,
/// where its `<svg>` puts it (since 1.59) -, else by its transform.
pub fn openGroup(p: *Painter, box: *const Box, x: i32, y: i32, @"inline": bool, given: ?Placed) Error!?u32 {
    const store = p.fx orelse return null;
    const st = box.style;
    // A part of an inline box whose effects a run of layers is painted
    // in once (`paint.Shared`, since 1.78): without them.
    const shared = @"inline" and if (p.shared_effects) |of| of.node == box.node else false;
    const opacity = if (shared or (box.parent == null and p.root_faded)) 1 else std.math.clamp(st.box.opacity, 0, 1);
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
    const filters: [2]u32 = if (shared) .{ 0, 0 } else try p.filtersOf(store, st.box.filters, st.box.filter_count, st, box, false);
    // The root's has nothing under it within the root element group.
    const backdrop: [2]u32 = if (box.parent == null) .{ 0, 0 } else try p.filtersOf(store, st.effects.backdrop_filters, st.effects.backdrop_filter_count, st, box, true);
    const blend = if (shared) vector.BLEND_NORMAL else blendOf(st.box.mix_blend_mode);
    // `clip` where no `clip-path` cuts it (1.72).
    // Not inlined: its path data's room and an SVG clipPath's
    // outline would grow this frame past 4 KB.
    const clip_path = try @call(.never_inline, clipPathOf, .{ p, store, box, x, y }) orelse p.clipRectOf(box, x, y);
    const masks = try p.masksOf(store, box, x, y);
    if (opacity >= 1 and matrix == null and placed.seen == null and !placed.turned_away and space_at == 0 and filters[1] == 0 and backdrop[1] == 0 and blend == vector.BLEND_NORMAL and st.box.isolation != .isolate and clip_path == null and masks[1] == 0 and !backdropRoot(st)) return null;
    // What is under it filtered within its border box.
    var shape: ?fx_mod.Round = null;
    if (backdrop[1] > 0) {
        if (@"inline") {
            // An inline box's: the box round its parts on their lines,
            // as Blink's `BackdropFilterReferenceBox` takes its lines'
            // bounding box (since 1.74). From the corner of the block
            // whose lines hold it, where its group is.
            if (linesBoundsOf(box, x, y, false)) |own| {
                if (p.roundOf(box, st, own, all_sides, true)) |r| {
                    shape = r.outer;
                    shape.?.x += @floatFromInt(fx_mod.pixels(own.x) - fx_mod.pixels(x));
                    shape.?.y += @floatFromInt(fx_mod.pixels(own.y) - fx_mod.pixels(y));
                }
            }
        } else {
            const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
            if (p.roundOf(box, st, own, all_sides, true)) |r| shape = r.outer;
        }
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
pub fn turnLink(p: *Painter, box: *const Box, x: i32, y: i32, index: u32) Error!void {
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
pub fn clipLink(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
    if (p.units == null or p.coverage != null) return;
    const area = p.clipRectArea(box, x, y) orelse return;
    try p.context_links.append(p.memory, .{ .box = box, .kind = .clip, .area = area });
}

/// The rectangle a box's `clip` cuts it and what it holds to, its
/// border box at (`x`, `y`) - an `auto` edge the border box's own -;
/// none where its `clip` is `auto`, or the box is not positioned
/// absolutely (1.72).
pub fn clipRectArea(p: *const Painter, box: *const Box, x: i32, y: i32) ?Area {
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
/// (`x`, `y`). How many. `from` the block put out of them, `box` it
/// or a layer in it painted apart (`paint.seenThroughAround`, since
/// 1.78).
pub fn openSplitGroups(p: *Painter, box: *const Box, from: *const Box, x: i32, y: i32) Error!usize {
    if (p.fx == null) return 0;
    var chain: [16]*const Box = undefined;
    var n: usize = 0;
    var at = from.split_from;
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
        try openSplitGroup(p, chain[i].style, box, x, y);
    }
    return n;
}

/// The group of one inline box's effects, `st` its style
/// (`openSplitGroups`), over `box` at (`x`, `y`) - for several layers
/// seen through them, the first of them (`paint.Shared`, since 1.78).
pub fn openSplitGroup(p: *Painter, st: *const css.Style, box: *const Box, x: i32, y: i32) Error!void {
    const store = p.fx orelse return;
    const blend = blendOf(st.box.mix_blend_mode);
    if (blend != vector.BLEND_NORMAL) {
        store.backdrops = true;
        store.blending += 1;
    }
    const filters = try p.filtersOf(store, st.box.filters, st.box.filter_count, st, null, false);
    const index = try store.add(p.memory, .{ .group = .{ .opacity = std.math.clamp(st.box.opacity, 0, 1), .filters = filters, .blend = blend } });
    try p.add(.{ .kind = .group, .box = box, .x = fx_mod.pixels(x) * seam.unit, .y = fx_mod.pixels(y) * seam.unit, .width = box.width, .height = box.height, .effect = index });
}

/// How many groups blend and are not yet within their stacking
/// context's group.
pub fn blending(p: *const Painter) u32 {
    return if (p.fx) |store| store.blending else 0;
}

/// A stacking context's items from `mark` on, where a group within it
/// blends with what is under it - more blend than `before` -, made a
/// group of their own (Compositing 1's §3.2: a box blends with what
/// its stacking context holds, nothing beyond it); `after` blend
/// still.
pub fn isolate(p: *Painter, box: *const Box, x: i32, y: i32, mark: usize, before: u32, after: u32) Error!void {
    if (p.coverage != null) return;
    const store = p.fx orelse return;
    if (store.blending <= before) return;
    const index = try store.add(p.memory, .{ .group = .{} });
    try p.list.insert(p.memory, mark, .{ .kind = .group, .box = box, .x = fx_mod.pixels(x) * seam.unit, .y = fx_mod.pixels(y) * seam.unit, .width = box.width, .height = box.height, .effect = index });
    // The places frames are painted at from there on moved with what is
    // there (`FramePending`): a frame in a group that blends stays in it.
    if (p.frames) |frames| for (frames.items()) |*f| {
        if (f.at >= mark) f.at += 1;
    };
    try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    store.blending = after;
}

/// Whether the effects' group `index`, a stacking context's, does
/// nothing but cut what it holds to its `clip-path` or `clip`: Chrome
/// cuts each thing drawn in it to that path on its own then, as a clip
/// (Blink's path-based `ClipPathClipper` clip), not as a mask laid
/// over all of it once - an outline whose inner edge is the edge cut
/// to is not mixed into the pixels of that edge as much (since 1.74).
pub fn cutsAlone(p: *const Painter, index: u32) bool {
    const g = switch (p.fx.?.effects.items()[index]) {
        .group => |it| it,
        else => return false,
    };
    if (g.clip_path == null or g.backdrop_root or g.isolates) return false;
    var rest = g;
    rest.clip_path = null;
    return fx_mod.isBare(rest);
}

/// A group that cuts what it holds alone (`cutsAlone`), its item `at`,
/// shut, and one cut alike opened after it: what is painted next - a
/// stacking context's outlines - cut on its own, as Chrome cuts each
/// drawing to the path (since 1.74).
pub fn splitForOutlines(p: *Painter, at: Item) Error!void {
    const store = p.fx orelse return;
    const g = store.effects.items()[at.effect].group;
    const index = try store.add(p.memory, .{ .group = g });
    try p.add(.{ .kind = .ungroup, .box = at.box, .x = 0, .y = 0 });
    var again = at;
    again.effect = index;
    try p.add(again);
}

/// A box's `clip-path` - a basic shape, or a box alone - in pixels
/// from its group's corner, its border box's at (`x`, `y`). None for
/// one that names a clip path by its address, which a page has none
/// of, or a shape not taken yet (`path()`, `shape()`).
pub fn clipPathOf(p: *Painter, store: *fx_mod.Store, box: *const Box, x: i32, y: i32) Error!?fx_mod.ClipShape {
    const corner = [2]i32{ fx_mod.pixels(x) * seam.unit, fx_mod.pixels(y) * seam.unit };
    // An inline box's shape or box: of its first part on its lines, as
    // Blink's `BorderBoxRect` takes an inline box's (as Gecko; since
    // 1.74), from the corner of the block whose lines hold it.
    const cp = box.style.effects.clip_path;
    if (box.kind == .@"inline" and (cp.kind == .shape or cp.kind == .box)) {
        if (linesBoundsOf(box, x, y, true)) |b| {
            const whole = p.memory.create(Box) orelse return error.OutOfMemory;
            defer p.memory.destroy(Box, whole);
            whole.* = box.*;
            whole.width = b.width;
            whole.height = b.height;
            return clipPathAt(p, store, whole, b.x, b.y, corner);
        }
    }
    return clipPathAt(p, store, box, x, y, corner);
}

/// `clipPathOf` for a box whose border box is at (`x`, `y`), from the
/// group's corner `corner` (64ths).
fn clipPathAt(p: *Painter, store: *fx_mod.Store, box: *const Box, x: i32, y: i32, corner: [2]i32) Error!?fx_mod.ClipShape {
    const cp = box.style.effects.clip_path;
    // An SVG `<clipPath>` of one shape (since 1.73): its path data
    // from the border box's corner, by the box's zoom.
    // Since 1.79 any of the shapes, transformed, in the box's units too,
    // and one of another file (`svg_clip.zig`).
    if (cp.kind == .url) {
        return @call(.never_inline, svg_clip.clipOf, .{ p.memory, store, p.svg_ids, box, toPx(x - corner[0]), toPx(y - corner[1]) });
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
        const fx0 = toPx(at[0] - corner[0]);
        const fy0 = toPx(at[1] - corner[1]);
        return .{ .kind = .path, .text = .{ start, length }, .scale = scale, .cx = fx0, .cy = fy0, .evenodd = so.fill_rule == .evenodd, .bounds = .{ -1e5, -1e5, 2e5, 2e5 } };
    }
    // A drawn foreignObject's `view-box`: its svg's viewport (since
    // 1.61), a box of no edges of that size.
    const s = if (box.foreign != null and cp.box == .view_box)
        p.foreignViewShape(box, so, x, y) orelse return null
    else if (which == .margin_box) margin: {
        // Its margins as its style gives them where a length does, not
        // as the layout took them up (an over-constrained block's
        // end margin), as Blink's margin box for a shape is.
        const mg = cssMargins(box);
        const edges = [4]i32{ x -| mg[left], y -| mg[top], x +| box.width +| mg[right], y +| box.height +| mg[bottom] };
        break :margin shape_mod.shapeIn(p.layout, box, so, which, edges, edges) orelse return null;
    } else shape_mod.shapeOf(p.layout, box, so, which, x - box.margin[left], y - box.margin[top]) orelse return null;
    // From the group's corner, in pixels.
    const gx = corner[0];
    const gy = corner[1];
    const px = struct {
        fn of(v: i32, from: i32) f32 {
            return toPx(v - from);
        }
    }.of;
    switch (s.kind) {
        .rect => {
            var radii: fx_mod.Corners = undefined;
            for (&radii, s.radii) |*r, given| r.* = .{ toPx(given[0]), toPx(given[1]) };
            // The margin box's: its border radii spread by its margins as
            // a shadow's are (CSS Backgrounds 3's 5.2: a radius less than
            // its margin grows by m * (1 + (r / m - 1)^3)), as Chrome 159
            // clips to it (since 1.76).
            if (which == .margin_box) {
                const mg = cssMargins(box);
                const across = [4]usize{ left, right, right, left };
                const down = [4]usize{ top, top, bottom, bottom };
                for (&radii, 0..) |*r, i| {
                    const m = [2]f32{ toPx(mg[across[i]]), toPx(mg[down[i]]) };
                    for (r, m) |*v, grow| {
                        if (v.* <= 0 or !(grow > 0)) continue;
                        const own = v.* - grow;
                        if (own < grow) {
                            const t = own / grow - 1;
                            v.* = own + grow * (1 + t * t * t);
                        }
                    }
                }
            }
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
            // Corners that meet each way: an oval, drawn as one, as
            // Skia's rounded rectangle of that type is.
            const hw = round.width / 2;
            const hh = round.height / 2;
            var oval = hw > 0 and hh > 0 and !round.isShaped();
            for (round.radii) |r| {
                if (@abs(r[0] - hw) > 0.001 or @abs(r[1] - hh) > 0.001) oval = false;
            }
            if (oval) return .{ .kind = .ellipse, .cx = round.x + hw, .cy = round.y + hh, .rx = hw, .ry = hh, .bounds = .{ round.x, round.y, round.width, round.height } };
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
pub fn clipRectOf(p: *const Painter, box: *const Box, x: i32, y: i32) ?fx_mod.ClipShape {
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
/// A picture that cannot be had is a layer of nothing. A layer that
/// names an SVG `<mask>` of the page (`url(#id)`, since 1.74) is that
/// mask drawn over the border box (`svgMaskOf`) - one that names none a
/// layer of nothing, as Chrome's.
pub fn masksOf(p: *Painter, store: *fx_mod.Store, box: *const Box, x: i32, y: i32) Error![2]u32 {
    const e = box.style.effects;
    const list = (e.mask_images orelse return .{ 0, 0 })[0..e.mask_image_count];
    var any = false;
    for (list) |image| {
        // A drawn foreignObject's `<mask>` is its svg's to draw
        // (`Box.svg_items`).
        if (image.kind == .url and box.foreign != null) {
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
                } else if (address[0] == '#') {
                    // A `<mask>` of the page over the border box, no
                    // size, place nor repeat of its own (CSS Masking 1's
                    // 6.x); its coverage, as its `mask-type` or the
                    // layer's `mask-mode` says.
                    const mode = itemOf(css.MaskMode, e.mask_modes, e.mask_mode_count, at, .match_source);
                    const luminance: ?bool = switch (mode) {
                        .match_source => null,
                        .luminance => true,
                        .alpha => false,
                    };
                    layer.luminance = false;
                    var region: [4]f32 = undefined;
                    if (try @call(.never_inline, svgMaskOf, .{ p, box, address[1..], luminance, &region, null })) |had| {
                        // Its user units zoomed, as the box's lengths are.
                        const z = box.zoom;
                        layer.tiles = .{ .x = toPx(x - gx) + region[0] * z, .y = toPx(y - gy) + region[1] * z, .width = region[2] * z, .height = region[3] * z, .picture = p.pictures.?.in(had, seam.fromPx(region[2] * z), seam.fromPx(region[3] * z)) };
                    } else layer.none = true;
                    try store.masks.append(p.memory, layer);
                    continue;
                } else if (externalMask(p, address, sheet)) |found| {
                    // A `<mask>` of another file (since 1.79), as one of
                    // the page's: Chrome 159's.
                    const mode = itemOf(css.MaskMode, e.mask_modes, e.mask_mode_count, at, .match_source);
                    const luminance: ?bool = switch (mode) {
                        .match_source => null,
                        .luminance => true,
                        .alpha => false,
                    };
                    layer.luminance = false;
                    var region: [4]f32 = undefined;
                    const id = address[mem.lastIndexOfScalar(u8, address, '#').? + 1 ..];
                    if (try @call(.never_inline, svgMaskOf, .{ p, box, id, luminance, &region, found })) |had| {
                        const z = box.zoom;
                        layer.tiles = .{ .x = toPx(x - gx) + region[0] * z, .y = toPx(y - gy) + region[1] * z, .width = region[2] * z, .height = region[3] * z, .picture = p.pictures.?.in(had, seam.fromPx(region[2] * z), seam.fromPx(region[3] * z)) };
                    } else layer.none = true;
                    try store.masks.append(p.memory, layer);
                    continue;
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

/// The `<mask>` of another file `address` names - `other.svg#id`, read
/// against `sheet` -: null for one of the page's, or where it names no
/// mask, which is then the file's picture (since 1.79).
fn externalMask(p: *Painter, address: []const u8, sheet: ?[]const u8) ?*const box_mod.Node {
    const hash = mem.lastIndexOfScalar(u8, address, '#') orelse return null;
    if (hash == 0 or hash + 1 >= address.len) return null;
    const ids = p.svg_ids orelse return null;
    const d = ids.external orelse return null;
    const found = d.elementAt(address, sheet) orelse return null;
    return if (tree.isNamed(found, tree.NS_SVG, "mask")) found else null;
}

/// The picture of the SVG `<mask>` of the page whose id is `id` laid on
/// `box` (`inline_svg.maskFile`): kept by the page as a picture it
/// names; null where the page has no such mask, or it cannot be made.
fn svgMaskOf(p: *Painter, box: *const Box, id: []const u8, luminance: ?bool, region: *[4]f32, external: ?*const box_mod.Node) Error!?*const pictures_mod.Picture {
    const pictures = p.pictures orelse return null;
    const node = box.node orelse return null;
    if (id.len == 0) return null;
    const top_node = inline_svg.topOf(node);
    const found = external orelse (if (p.svg_ids) |index| index.find(top_node, id) else inline_svg.byId(top_node, id)) orelse return null;
    if (!tree.isNamed(found, tree.NS_SVG, "mask")) return null;
    // In user units: the box's CSS pixels unzoomed.
    const z = if (box.zoom > 0) box.zoom else 1;
    const w = toPx(box.width) / z;
    const h = toPx(box.height) / z;
    if (!(w > 0) or !(h > 0)) return null;
    region.* = inline_svg.maskRegion(found, w, h);
    if (!(region[2] > 0) or !(region[3] > 0)) return null;
    // `match-source`: the mask's `mask-type` as the page styles it,
    // which the file written alone has not (since 1.76).
    const typed = luminance orelse if (p.mask_types) |m| (if (m.get(found)) |l| l.* else null) else null;
    // What one of another file names is its own file's, not the page's.
    const address = try inline_svg.maskFile(p.memory, if (external == null) p.svg_ids else null, found, id, region.*, typed);
    defer p.memory.free(u8, address);
    return try pictures.find(address, null);
}

/// A box's margins (64ths) for its margin box as a shape's reference
/// box: each its style's where that is a length, else as laid out.
fn cssMargins(box: *const Box) [4]i32 {
    var mg: [4]i32 = box.margin;
    for (&mg, box.style.edges.margin) |*m, given| {
        if (given.kind == .length_percentage and given.value.kind == .length) m.* = seam.fromPx(given.value.px);
    }
    return mg;
}

/// A drawn `<foreignObject>`'s `view-box` (CSS Masking 1's
/// geometry box, since 1.61): the viewport of the nearest `<svg>` it
/// is in, from its border box's corner at (`x`, `y`), in its own
/// space - its user units, moved by its `x` and `y` -; null for
/// another box or another geometry box.
pub fn viewBoxIn(box: *const Box, x: i32, y: i32, which: css.GeometryBox) ?Area {
    if (which != .view_box or box.foreign == null) return null;
    const r = foreignViewBox(box) orelse return null;
    return .{ .x = x +| r.x, .y = y +| r.y, .width = r.width, .height = r.height };
}

/// A list of filter functions - `filter`'s, `backdrop-filter`'s
/// (`backdrop`) - kept in the store: where they start, and how many.
/// A `url()` of `box` runs the page's `<filter>` it names (since 1.74);
/// none for a list that names an address no filter the page runs is
/// at - the whole list is then not run -, and for any of an inline
/// box's parts (`box` null).
pub fn filtersOf(p: *Painter, store: *fx_mod.Store, given: ?[*]const css.Filter, count: u32, st: *const css.Style, box: ?*const Box, backdrop: bool) Error![2]u32 {
    // As the css.library that made it lays it out (since 1.79).
    const list = css_lists.Filters.of(given orelse return .{ 0, 0 }, count, p.filter_base);
    const start: u32 = @intCast(store.filters.len);
    // What the next `<filter>` of the list reads is tainted - made
    // from `currentcolor` - as Chrome has it; what is under a box
    // always is, a displacement map of it moving nothing.
    var tainted = backdrop;
    for (0..list.len) |i| {
        const f = list.at(i);
        if (f.kind == .drop_shadow and (f.colour.current or f.colour.via_current)) tainted = true;
        if (f.kind == .url) {
            // A `<filter>` of the page run on the box (since 1.74), as
            // Chrome runs one on an HTML element: in the units of its
            // border box, from its corner. One that names no filter, or
            // one the page does not run, leaves the box unfiltered.
            const made = (if (box) |b| try @call(.never_inline, boxFilterOf, .{ p, store, b, st, f.url, f.base, tainted }) else null) orelse {
                store.filters.len = start;
                return .{ 0, 0 };
            };
            try store.filters.append(p.memory, made);
            tainted = made.tainted;
            continue;
        }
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

/// The box round the parts of the inline box `box` on the lines of the
/// block that holds them, its border box at (`x`, `y`): Blink's
/// `PhysicalLinesBoundingBox` - its first part's alone with `first`.
/// Null for one with none. Set down columns, a fragment is across at
/// its `x` and down at its `y` from the content box's corner, as
/// `columnLines` paints it (since 1.76).
fn linesBoundsOf(box: *const Box, x: i32, y: i32, first: bool) ?Area {
    var block = box.parent orelse return null;
    while (block.kind == .@"inline") block = block.parent orelse return null;
    const ls = block.lines orelse return null;
    const down = ls.frame.vertical();
    const cx = x +| block.border[left] +| block.padding[left];
    const cy = y +| block.border[top] +| block.padding[top];
    var lo = [2]i32{ std.math.maxInt(i32), std.math.maxInt(i32) };
    var hi = [2]i32{ std.math.minInt(i32), std.math.minInt(i32) };
    for (ls.lines) |ln| {
        for (ls.fragments[ln.first..][0..ln.count]) |f| {
            if (f.kind != .box or ls.items[f.item].box != box) continue;
            const fx0 = cx +| f.x;
            const fy0 = if (down) cy +| f.y else cy +| ln.top +| f.y;
            lo = .{ @min(lo[0], fx0), @min(lo[1], fy0) };
            hi = .{ @max(hi[0], fx0 +| f.width), @max(hi[1], fy0 +| f.height) };
            if (first) break;
        }
        if (first and hi[0] > lo[0]) break;
    }
    if (hi[0] <= lo[0] or hi[1] <= lo[1]) return null;
    return .{ .x = lo[0], .y = lo[1], .width = hi[0] - lo[0], .height = hi[1] - lo[1] };
}

/// A box's reflection (`-webkit-box-reflect`, as Blink's
/// `PaintLayerPainter` paints one): what it painted - the list from
/// `mark` on -, its border box's corner at (`x`, `y`), painted again in
/// a group mirrored across its border edge on the side its direction
/// names, its offset away, under what it painted; masked by its mask -
/// a picture or a gradient laid over its border box as a
/// `-webkit-mask-box-image` is, in nine parts (`reflectMask`), before
/// it is mirrored, as Chrome's mask of a reflection is laid. Nothing
/// where there are no effects, or css.library keeps no such property.
pub fn reflect(p: *Painter, box: *const Box, x: i32, y: i32, mark: usize) Error!void {
    if (!p.layout.box_reflect or p.coverage != null) return;
    const store = p.fx orelse return;
    const r = box.style.effects.box_reflect;
    if (r.direction == .none) return;
    const end = p.list.len;
    if (end <= mark) return;
    const gx = fx_mod.pixels(x) * seam.unit;
    const gy = fx_mod.pixels(y) * seam.unit;
    const x0 = toPx(x - gx);
    const y0 = toPx(y - gy);
    const w = toPx(box.width);
    const h = toPx(box.height);
    const vertical = r.direction == .above or r.direction == .below;
    const o = toPx(p.layout.length(r.offset, if (vertical) box.height else box.width));
    const m: vector.Matrix = switch (r.direction) {
        .below => .{ .a = 1, .b = 0, .c = 0, .d = -1, .e = 0, .f = 2 * (y0 + h) + o },
        .above => .{ .a = 1, .b = 0, .c = 0, .d = -1, .e = 0, .f = 2 * y0 - o },
        .right => .{ .a = -1, .b = 0, .c = 0, .d = 1, .e = 2 * (x0 + w) + o, .f = 0 },
        .left => .{ .a = -1, .b = 0, .c = 0, .d = 1, .e = 2 * x0 - o, .f = 0 },
        .none => unreachable,
    };
    const masks = try @call(.never_inline, reflectMask, .{ p, store, box, x - gx, y - gy });
    const index = try store.add(p.memory, .{ .group = .{ .matrix = m, .masks = masks } });
    try p.add(.{ .kind = .group, .box = box, .x = gx, .y = gy, .width = box.width, .height = box.height, .effect = index });
    // What it painted, again: copied from the list, which may grow.
    var i = mark;
    while (i < end) : (i += 1) try p.list.append(p.memory, p.list.items()[i]);
    try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    // Under what it painted.
    std.mem.rotate(Item, p.list.items()[mark..], end - mark);
}

/// The mask of a box's reflection (`reflect`) as layers of the group's
/// mask: its picture or gradient cut in nine as Blink's
/// `NinePieceImagePainter` cuts a `-webkit-mask-box-image` - slices,
/// widths (`auto` the slices'), outsets and repeats -, laid over the
/// border box at (`x`, `y`) of the group (64ths), the middle filled
/// (the mask's coverage); where they start in the store, and how many.
/// None where it names no picture or gradient; one that cannot be had
/// a layer of nothing, the reflection unseen, as Chrome's.
fn reflectMask(p: *Painter, store: *fx_mod.Store, box: *const Box, x: i32, y: i32) Error![2]u32 {
    const bi = &box.style.effects.box_reflect.mask;
    const chosen = sources.ofImageSet(bi.source) orelse return .{ 0, 0 };
    const image = chosen.image;
    if (image.kind != .url and image.kind != .gradient) return .{ 0, 0 };
    const start: u32 = @intCast(store.masks.len);
    var had: ?*const pictures_mod.Picture = null;
    if (image.kind == .url) {
        const address = mem.span(image.url orelse "");
        const sheet: ?[]const u8 = if (image.base) |b| mem.span(b) else null;
        had = if (p.pictures != null and address.len > 0) try p.pictures.?.find(address, sheet) else null;
    }
    const g: ?*const css.Gradient = if (image.kind == .gradient) image.gradient else null;
    if (had == null and g == null) {
        try store.masks.append(p.memory, .{ .tiles = .{ .x = 0, .y = 0 }, .none = true });
        return .{ start, 1 };
    }
    const scaled = paint_backgrounds.scaled;
    const b = box.border;
    var grow: [4]i32 = undefined;
    for (0..4) |i| {
        const o = bi.outset[i];
        grow[i] = if (o.length) seam.fromPx(o.value) else scaled(b[i], o.value);
    }
    const area = Area{ .x = x - grow[left], .y = y - grow[top], .width = box.width + grow[left] + grow[right], .height = box.height + grow[top] + grow[bottom] };
    if (area.width <= 0 or area.height <= 0) return .{ 0, 0 };
    const as_file = box.style.effects.image_orientation_none;
    var size = [2]i32{ area.width, area.height };
    if (had) |hp| size = pictures_mod.concrete(hp.naturalAt(as_file, chosen.density / box.zoom), null, null, size);
    if (size[0] <= 0 or size[1] <= 0) return .{ 0, 0 };
    var slice: [4]i32 = undefined;
    for (0..4) |i| {
        const side = if (i == top or i == bottom) size[1] else size[0];
        const sl = bi.slice[i];
        const v = if (sl.percent) scaled(side, sl.value / 100) else seam.fromPx(sl.value);
        slice[i] = std.math.clamp(v, 0, side);
    }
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
    var f: f64 = 1;
    if (width[left] + width[right] > area.width) f = @min(f, @as(f64, @floatFromInt(area.width)) / @as(f64, @floatFromInt(width[left] + width[right])));
    if (width[top] + width[bottom] > area.height) f = @min(f, @as(f64, @floatFromInt(area.height)) / @as(f64, @floatFromInt(width[top] + width[bottom])));
    if (f < 1) {
        for (&width) |*one| one.* = scaled(one.*, f);
    }
    const xs = [4]i32{ area.x, area.x + width[left], area.x + area.width - width[right], area.x + area.width };
    const ys = [4]i32{ area.y, area.y + width[top], area.y + area.height - width[bottom], area.y + area.height };
    const sx = [4]i32{ 0, slice[left], size[0] - slice[right], size[0] };
    const sy = [4]i32{ 0, slice[top], size[1] - slice[bottom], size[1] };
    const middle_x = paint_borders.factorOf(width[top], slice[top]) orelse paint_borders.factorOf(width[bottom], slice[bottom]) orelse 1;
    const middle_y = paint_borders.factorOf(width[left], slice[left]) orelse paint_borders.factorOf(width[right], slice[right]) orelse 1;
    var resolved: ?fx_mod.Gradient = null;
    if (g) |source| resolved = try fx_mod.resolveGradient(p.memory, store, source, toPx(size[0]), toPx(size[1]), Lengths{ .layout = p.layout });
    const handle: ?*anyopaque = if (had) |hp| p.pictures.?.in(hp, size[0], size[1]) else null;
    const turn: u8 = if (had) |hp| hp.turnAs(as_file) else 1;
    for (0..3) |row| {
        for (0..3) |column| {
            // Always filled (Blink's `NinePieceImage::MaskDefaults`).
            const into = Area{ .x = xs[column], .y = ys[row], .width = xs[column + 1] - xs[column], .height = ys[row + 1] - ys[row] };
            const from = [4]i32{ sx[column], sy[row], sx[column + 1], sy[row + 1] };
            if (into.width <= 0 or into.height <= 0 or from[2] <= from[0] or from[3] <= from[1]) continue;
            const from_w: f64 = @floatFromInt(from[2] - from[0]);
            const from_h: f64 = @floatFromInt(from[3] - from[1]);
            var copy_w = into.width;
            var copy_h = into.height;
            if (column == 1 and row != 1) copy_w = scaled(from[2] - from[0], @as(f64, @floatFromInt(into.height)) / from_h);
            if (row == 1 and column != 1) copy_h = scaled(from[3] - from[1], @as(f64, @floatFromInt(into.width)) / from_w);
            if (row == 1 and column == 1) {
                copy_w = scaled(from[2] - from[0], middle_x);
                copy_h = scaled(from[3] - from[1], middle_y);
            }
            const across = if (column == 1) paint_borders.laidAlong(bi.repeat[0], into.x, into.width, copy_w) else paint_borders.Laid{ .start = into.x, .size = into.width };
            const down = if (row == 1) paint_borders.laidAlong(bi.repeat[1], into.y, into.height, copy_h) else paint_borders.Laid{ .start = into.y, .size = into.height };
            if (across.size <= 0 or down.size <= 0) continue;
            var tiles = fx_mod.Tiles{
                .x = toPx(across.start),
                .y = toPx(down.start),
                .width = toPx(across.size),
                .height = toPx(down.size),
                .step_x = toPx(across.step),
                .step_y = toPx(down.step),
                .clip = .{ .x = toPx(into.x), .y = toPx(into.y), .width = toPx(into.width), .height = toPx(into.height) },
                .snap = true,
            };
            if (handle) |hd| {
                const sw: f32 = @floatFromInt(size[0]);
                const sh: f32 = @floatFromInt(size[1]);
                tiles.picture = hd;
                tiles.turn = turn;
                tiles.source = .{ @as(f32, @floatFromInt(from[0])) / sw, @as(f32, @floatFromInt(from[1])) / sh, @as(f32, @floatFromInt(from[2])) / sw, @as(f32, @floatFromInt(from[3])) / sh };
            } else {
                tiles.gradient = resolved.?;
                tiles.source = .{ toPx(from[0]), toPx(from[1]), toPx(from[2]), toPx(from[3]) };
            }
            try store.masks.append(p.memory, .{ .tiles = tiles });
        }
    }
    const count: u32 = @as(u32, @intCast(store.masks.len)) - start;
    if (count == 0) {
        try store.masks.append(p.memory, .{ .tiles = .{ .x = 0, .y = 0 }, .none = true });
        return .{ start, 1 };
    }
    return .{ start, count };
}

/// The `<filter>` `url` names, as its primitives (`svg_filter.build`) run
/// on `box`: its user units the box's CSS pixels from its border box's
/// corner, its bounding box the border box, percentages of that; what
/// reads the box `tainted`. Null for an address that names no filter of
/// the page, or one the page does not run (`svg_filter.takes`). Apart
/// from `filtersOf`, whose frame does not hold a filter's builder.
fn boxFilterOf(p: *Painter, store: *fx_mod.Store, box: *const Box, st: *const css.Style, url: ?[*:0]const u8, base: ?[*:0]const u8, tainted: bool) Error!?fx_mod.Filter {
    const node = box.node orelse return null;
    const filter = svg_filter.filterNamedAt(p.svg_ids, inline_svg.topOf(node), url, base) orelse return null;
    if (!svg_filter.takes(filter, true)) return null;
    const w = toPx(box.width);
    const h = toPx(box.height);
    var made = try svg_filter.build(p.memory, store, filter, .{
        .space = .{},
        .viewport = .{ w, h },
        .box = filterBoxOf(p, box),
        .colour = st.text.color.argb,
        .tainted = tainted,
        .rendered = drawnSvg(box, filter),
    });
    made.scales = fx_mod.graphScales(store, made);
    return made;
}

/// The box a `<filter>` on an HTML box takes its percentages of, as
/// Chrome takes it: its border box with those of the boxes it holds,
/// each where its own transform puts it (Blink's `PaintLayer::
/// LocalBoundingBoxIncludingSelfPaintingDescendants`) - but not what a
/// box that clips its overflow both ways holds, the box's own either
/// (Blink's `KnownToClipSubtreeToPaddingBox`) -, in pixels from its
/// border box's corner: across, down, wide, high.
fn filterBoxOf(p: *Painter, box: *const Box) [4]f32 {
    var lo = [2]f32{ 0, 0 };
    var hi = [2]f32{ toPx(box.width), toPx(box.height) };
    if (clipsBothWays(box)) return .{ 0, 0, hi[0], hi[1] };
    const places = p.placer();
    // The boxes still to look at, from the box's corner; so many at
    // most.
    const Next = struct { b: *const Box, x: i32, y: i32 };
    var stack: [48]Next = undefined;
    var n: usize = 0;
    var c = box.first;
    while (c) |one| : (c = one.next) {
        if (n == stack.len) break;
        stack[n] = .{ .b = one, .x = one.x, .y = one.y };
        n += 1;
    }
    var seen: usize = 0;
    while (n > 0 and seen < 4096) : (seen += 1) {
        n -= 1;
        const at = stack[n];
        const d = at.b;
        if (d.kind != .text and d.kind != .line_break and d.width > 0 and d.height > 0) {
            const x0 = toPx(at.x);
            const y0 = toPx(at.y);
            const dw = toPx(d.width);
            const dh = toPx(d.height);
            const corners = [4][2]f32{ .{ 0, 0 }, .{ dw, 0 }, .{ 0, dh }, .{ dw, dh } };
            const m = places.transformOf(d);
            for (corners) |k| {
                const q = if (m) |t| [2]f32{ t.a * k[0] + t.c * k[1] + t.e, t.b * k[0] + t.d * k[1] + t.f } else k;
                lo = .{ @min(lo[0], x0 + q[0]), @min(lo[1], y0 + q[1]) };
                hi = .{ @max(hi[0], x0 + q[0]), @max(hi[1], y0 + q[1]) };
            }
        }
        if (clipsBothWays(d)) continue;
        var k = d.first;
        while (k) |one| : (k = one.next) {
            if (n == stack.len) break;
            stack[n] = .{ .b = one, .x = at.x +| one.x, .y = at.y +| one.y };
            n += 1;
        }
    }
    return .{ lo[0], lo[1], hi[0] - lo[0], hi[1] - lo[1] };
}

/// Whether a box cuts what it holds to its padding box both ways.
fn clipsBothWays(b: *const Box) bool {
    return b.style.box.overflow_x != .visible and b.style.box.overflow_y != .visible;
}

/// Whether the outermost `<svg>` `node` is in has a box on the page
/// `box` is on: is drawn, not under `display: none`.
fn drawnSvg(box: *const Box, node: *const box_mod.Node) bool {
    var svg: ?*const box_mod.Node = null;
    var at: ?*const box_mod.Node = node;
    while (at) |n| : (at = n.parent) {
        if (n.kind == tree.ELEMENT and n.space == tree.NS_SVG and mem.eql(u8, tree.nameOf(n), "svg")) svg = n;
    }
    const want = svg orelse return false;
    var root = box;
    while (root.parent) |up| root = up;
    // Each box in the tree's order, down first.
    var b: ?*const Box = root;
    while (b) |one| {
        if (one.node == want) return true;
        if (one.first) |down| {
            b = down;
            continue;
        }
        var up: ?*const Box = one;
        b = null;
        while (up) |u| : (up = u.parent) {
            if (u == root) break;
            if (u.next) |n| {
                b = n;
                break;
            }
        }
    }
    return false;
}

/// A line laid down as one, less opaque, where its style says so:
/// `::first-line`'s `opacity`. Whether it is.
pub fn openFaded(p: *Painter, block: *const Box, st: *const css.Style, x: i32, y: i32) Error!bool {
    const store = p.fx orelse return false;
    const opacity = std.math.clamp(st.box.opacity, 0, 1);
    if (opacity >= 1) return false;
    const index = try store.add(p.memory, .{ .group = .{ .opacity = opacity } });
    try p.add(.{ .kind = .group, .box = block, .x = fx_mod.pixels(x) * seam.unit, .y = fx_mod.pixels(y) * seam.unit, .effect = index });
    return true;
}
