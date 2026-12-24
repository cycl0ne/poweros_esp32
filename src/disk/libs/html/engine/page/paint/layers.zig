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
/// (`x`, `y`). How many.
pub fn openSplitGroups(p: *Painter, box: *const Box, x: i32, y: i32) Error!usize {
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
    try p.add(.{ .kind = .ungroup, .box = box, .x = 0, .y = 0 });
    store.blending = after;
}

/// A box's `clip-path` - a basic shape, or a box alone - in pixels
/// from its group's corner, its border box's at (`x`, `y`). None for
/// one that names a clip path by its address, which a page has none
/// of, or a shape not taken yet (`path()`, `shape()`).
pub fn clipPathOf(p: *Painter, store: *fx_mod.Store, box: *const Box, x: i32, y: i32) Error!?fx_mod.ClipShape {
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
/// A picture that cannot be had is a layer of nothing. None at all
/// where a layer names a mask in the page (`url(#id)`), which is
/// not drawn: the box is then shown whole.
pub fn masksOf(p: *Painter, store: *fx_mod.Store, box: *const Box, x: i32, y: i32) Error![2]u32 {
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
pub fn viewBoxIn(box: *const Box, x: i32, y: i32, which: css.GeometryBox) ?Area {
    if (which != .view_box or box.foreign == null) return null;
    const r = foreignViewBox(box) orelse return null;
    return .{ .x = x +| r.x, .y = y +| r.y, .width = r.width, .height = r.height };
}

/// A list of filter functions - `filter`'s, `backdrop-filter`'s -
/// kept in the store: where they start, and how many. None for a list
/// that names a filter by its address, which a page has none of - the
/// whole list is then not run.
pub fn filtersOf(p: *Painter, store: *fx_mod.Store, given: ?[*]const css.Filter, count: u32, st: *const css.Style) Error![2]u32 {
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
pub fn openFaded(p: *Painter, block: *const Box, st: *const css.Style, x: i32, y: i32) Error!bool {
    const store = p.fx orelse return false;
    const opacity = std.math.clamp(st.box.opacity, 0, 1);
    if (opacity >= 1) return false;
    const index = try store.add(p.memory, .{ .group = .{ .opacity = opacity } });
    try p.add(.{ .kind = .group, .box = block, .x = fx_mod.pixels(x) * seam.unit, .y = fx_mod.pixels(y) * seam.unit, .effect = index });
    return true;
}
