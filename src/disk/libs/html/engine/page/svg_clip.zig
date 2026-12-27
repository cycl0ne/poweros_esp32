// SPDX-License-Identifier: MPL-2.0
//! An HTML element's `clip-path: url(...)` that names an SVG
//! `<clipPath>` (since 1.79), as Chrome 159 clips one: the page's own
//! (`#id`) or one of another file (`other.svg#id`, `external.zig`), its
//! shapes - `path`, `rect` (its corners rounded too), `circle`,
//! `ellipse`, `polyline`, `polygon`, and a `use` of one - each with its
//! own `transform`, the clip's `transform` around them, in user units
//! that are the border box's CSS pixels from its corner, or that box
//! itself for `clipPathUnits="objectBoundingBox"`. The shapes are laid
//! as one path (`fx.ClipShape.parts`), moved into the clip's units by
//! vector.library 1.11's `TransformPath`.
//!
//! Lengths are SVG's (`svg_space.lengthOf`); a percentage is of the
//! border box - of 1 in the box's units -, an em 16 pixels. A shape the
//! attribute `display="none"` or `visibility="hidden"` leaves out is no
//! part of it. A `<clipPath>` with none is empty: nothing shows.
//!
//! A shape of the page's is as its style has it where its style has the
//! geometry properties (css.library 1.49): `x`, `y`, `width`, `height`,
//! `rx`, `ry`, `cx`, `cy`, `r` and `d` as a sheet without a `class` or
//! a `style` gives them too (`Shapes`, kept as the inline svgs are
//! styled); what `motion.zig`'s `offset-path: url()` takes as well.
//!
//! Not yet: a `<text>` in it (nothing is clipped then, as before 1.79),
//! the clip's own `clip-path`, styles of the page's sheets on a clip
//! of the page's - one whose shapes have a `style` or a `class` is not
//! taken, as before -; the shapes' rules are one: even-odd where all of
//! them say so.

const std = @import("std");
const mem = std.mem;
const numeral = @import("numeral");
const sdk = @import("sdk");
const css = sdk.css;
const vector = sdk.vector;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const tree = @import("../tree.zig");
const box_mod = @import("box.zig");
const fx_mod = @import("fx.zig");
const svg_filter = @import("svg_filter.zig");
const svg_space = @import("svg_space.zig");
const paint_mod = @import("paint.zig");

const Node = tree.Node;
const Box = box_mod.Box;
const Matrix = vector.Matrix;

pub const Error = memory_mod.Error;

/// So many shapes at most a clip is made of.
pub const most_parts = 64;

/// An SVG shape's geometry properties as its style computed them (since
/// 1.79): what a clip of the page's and an `offset-path: url()` take
/// over its attributes. Its lengths are its style's, zoomed by `zoom`.
pub const Geometry = struct {
    x: css.LengthPercentage = .{},
    y: css.LengthPercentage = .{},
    width: css.Size = .{},
    height: css.Size = .{},
    cx: css.LengthPercentage = .{},
    cy: css.LengthPercentage = .{},
    r: css.LengthPercentage = .{},
    rx: css.LengthPercentage = .{},
    ry: css.LengthPercentage = .{},
    rx_auto: bool = true,
    ry_auto: bool = true,
    /// `d`: where its text starts in `Shapes.texts`, and how long it
    /// is; null for `none`.
    d: ?[2]u32 = null,
    zoom: f32 = 1,

    /// A length of it in user units, a percentage of `basis`.
    pub fn at(g: *const Geometry, lp: css.LengthPercentage, basis: f32) f32 {
        const z = if (g.zoom > 0) g.zoom else 1;
        return switch (lp.kind) {
            .length, .expression => lp.px / z,
            .percentage, .both => lp.px / z + lp.percent * basis / 100,
        };
    }

    /// Its `width` or `height` in user units: 0 for `auto`.
    pub fn sizeAt(g: *const Geometry, size: css.Size, basis: f32) f32 {
        if (size.kind != .length_percentage) return 0;
        return @max(0, g.at(size.value, basis));
    }
};

/// The geometry of the page's inline svgs' shapes a clip or a `url()`
/// may take (`Geometry`): each `rect`, `circle`, `ellipse`, `path` and
/// `use` in a `<clipPath>` or with an `id`, kept as the svgs are styled
/// where their styles have the geometry properties (`Builder.
/// svg_geometry`); none, and their attributes say. Made again as the
/// page is styled whole, an svg styled again putting its own over.
pub const Shapes = struct {
    map: memory_mod.PointerMap(Geometry) = .{},
    texts: memory_mod.List(u8) = .{},

    pub fn deinit(s: *Shapes, memory: Memory) void {
        s.map.deinit(memory);
        s.texts.deinit(memory);
    }

    pub fn clear(s: *Shapes) void {
        s.map.clear();
        s.texts.clear();
    }

    /// `node`, styled `style`, kept where it is a shape that may be
    /// named.
    pub fn keep(s: *Shapes, memory: Memory, node: *const Node, style: *const css.Style) Error!void {
        if (node.space != tree.NS_SVG) return;
        const name = mem.span(node.name orelse return);
        if (!isShape(name)) return;
        const in_clip = if (node.parent) |p| tree.isNamed(p, tree.NS_SVG, "clipPath") else false;
        if (!in_clip and tree.attributeValue(node, "id") == null) return;
        const sh = style.shape;
        var g = Geometry{
            .x = sh.x,
            .y = sh.y,
            .width = style.box.width,
            .height = style.box.height,
            .cx = sh.cx,
            .cy = sh.cy,
            .r = sh.r,
            .rx = sh.rx,
            .ry = sh.ry,
            .rx_auto = sh.rx_auto,
            .ry_auto = sh.ry_auto,
            .zoom = style.box.effective_zoom,
        };
        if (sh.d) |d| {
            const text = mem.span(d);
            // The text it had kept where it was: an svg styled again
            // and again not growing the texts.
            const was: ?[2]u32 = if (s.map.get(node)) |old| old.d else null;
            if (was) |w| if (w[0] + w[1] <= s.texts.len and mem.eql(u8, s.texts.items()[w[0]..][0..w[1]], text)) {
                g.d = w;
            };
            if (g.d == null) {
                const start = s.texts.len;
                try s.texts.appendSlice(memory, text);
                g.d = .{ @intCast(start), @intCast(text.len) };
            }
        }
        try s.map.put(memory, node, g);
    }

    /// The geometry kept for `node`; null for none.
    pub fn of(s: *const Shapes, node: *const Node) ?*const Geometry {
        return s.map.get(node);
    }

    /// Its `d`'s text; null for `none`.
    pub fn pathOf(s: *const Shapes, g: *const Geometry) ?[]const u8 {
        const d = g.d orelse return null;
        if (d[0] + d[1] > s.texts.len) return null;
        return s.texts.items()[d[0]..][0..d[1]];
    }

    fn isShape(name: []const u8) bool {
        for ([_][]const u8{ "rect", "circle", "ellipse", "path", "use" }) |n| {
            if (mem.eql(u8, n, name)) return true;
        }
        return false;
    }
};

/// The clip of `box`'s `clip-path: url()`, its border box's corner at
/// (`cx`, `cy`) pixels from its group's, kept in `store`; null for an
/// address that names no `<clipPath>` - nothing is clipped, as Chrome
/// has it -, or one not taken here.
pub fn clipOf(memory: Memory, store: *fx_mod.Store, ids: ?*svg_filter.Ids, box: *const Box, cx: f32, cy: f32) Error!?fx_mod.ClipShape {
    const own = box.node orelse return null;
    if (own.space != tree.NS_HTML or box.foreign != null) return null;
    const url = mem.trim(u8, mem.span(box.style.effects.clip_path.url orelse return null), " \t\r\n");
    if (url.len < 2) return null;
    var external = false;
    const clip: *const Node = blk: {
        if (url[0] == '#') {
            const top = topOf(own);
            const id = url[1..];
            break :blk (if (ids) |index| index.find(top, id) else tree.findId(top, id)) orelse return null;
        }
        const index = ids orelse return null;
        const d = index.external orelse return null;
        external = true;
        // Read against its sheet's address (css.library 1.49's
        // `Box.clip_path_base`), as Chrome does.
        const base: ?[]const u8 = if (index.wide_filters) (if (box.style.box.clip_path_base) |b| mem.span(b) else null) else null;
        break :blk d.elementAt(url, base) orelse return null;
    };
    if (!tree.isNamed(clip, tree.NS_SVG, "clipPath")) return null;
    if (!external and styled(clip)) return null;
    const z = if (box.zoom > 0) box.zoom else 1;
    const w = paint_mod.toPx(box.width) / z;
    const h = paint_mod.toPx(box.height) / z;
    const boxed = isWord(tree.attributeValue(clip, "clipPathUnits"), "objectBoundingBox");
    var m = transformOf(clip);
    if (boxed) m = m.then(.{ .a = w, .d = h });
    const viewport: [2]f32 = if (boxed) .{ 1, 1 } else .{ w, h };
    const inherited_rule = tree.attributeValue(clip, "clip-rule");
    const text_start: u32 = @intCast(store.texts.len);
    const parts_start: u32 = @intCast(store.clip_parts.len);
    errdefer {
        store.texts.len = text_start;
        store.clip_parts.len = parts_start;
    }
    var all_evenodd = true;
    var count: u32 = 0;
    var child = clip.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != tree.ELEMENT or c.space != tree.NS_SVG) continue;
        if (hidden(c)) continue;
        if (!external and styled(c)) {
            store.texts.len = text_start;
            store.clip_parts.len = parts_start;
            return null;
        }
        var shape = c;
        var own_m = transformOf(c);
        if (tree.isNamed(c, tree.NS_SVG, "use")) {
            const href = tree.attributeValue(c, "href") orelse tree.attributeValue(c, "xlink:href") orelse continue;
            const h_text = mem.trim(u8, href, " \t\r\n");
            if (h_text.len < 2 or h_text[0] != '#') continue;
            shape = tree.findId(topOf(c), h_text[1..]) orelse continue;
            if (shape.space != tree.NS_SVG or hidden(shape)) continue;
            const kept = shapesOf(ids, external, c);
            const ux = if (kept) |g| g.at(g.x, viewport[0]) else length(c, "x", .x, viewport) orelse 0;
            const uy = if (kept) |g| g.at(g.y, viewport[1]) else length(c, "y", .y, viewport) orelse 0;
            own_m = own_m.then(Matrix.translate(ux, uy)).then(transformOf(shape));
        }
        const name = mem.span(shape.name orelse continue);
        if (mem.eql(u8, name, "text")) {
            // Not yet: glyphs of a clip.
            store.texts.len = text_start;
            store.clip_parts.len = parts_start;
            return null;
        }
        // The most it keeps: those after it left out, their text not
        // written either.
        if (count == most_parts) break;
        const begin = store.texts.len;
        if (!try outline(memory, store, shape, name, viewport, if (ids) |i| &i.shapes else null, shapesOf(ids, external, shape))) {
            store.texts.len = begin;
            continue;
        }
        const rule = tree.attributeValue(shape, "clip-rule") orelse tree.attributeValue(c, "clip-rule") orelse inherited_rule;
        if (!isWord(rule, "evenodd")) all_evenodd = false;
        try store.clip_parts.append(memory, .{ .text = .{ @intCast(begin), @intCast(store.texts.len - begin) }, .matrix = m.then(own_m) });
        count += 1;
    }
    if (count == 0) {
        // None: nothing shows.
        store.texts.len = text_start;
        return .{ .kind = .path, .text = .{ text_start, 0 }, .scale = box.zoom, .cx = cx, .cy = cy, .bounds = .{ 0, 0, 0, 0 } };
    }
    // One shape not moved: its data alone, as a path() is.
    const first = store.clip_parts.items()[parts_start];
    if (count == 1 and first.matrix.isIdentity()) {
        store.clip_parts.len = parts_start;
        return .{ .kind = .path, .text = first.text, .scale = box.zoom, .cx = cx, .cy = cy, .evenodd = all_evenodd, .bounds = .{ -1e5, -1e5, 2e5, 2e5 } };
    }
    return .{ .kind = .path, .parts = .{ parts_start, count }, .scale = box.zoom, .cx = cx, .cy = cy, .evenodd = all_evenodd, .bounds = .{ -1e5, -1e5, 2e5, 2e5 } };
}

/// The geometry its style gave a shape of the page's (`Shapes`); null
/// for one of another file, or one not kept.
fn shapesOf(ids: ?*svg_filter.Ids, external: bool, n: *const Node) ?*const Geometry {
    if (external) return null;
    return (ids orelse return null).shapes.of(n);
}

/// Whether the page's sheets may style it otherwise than its
/// attributes say: a `style` or a `class` of its own.
fn styled(n: *const Node) bool {
    return tree.attributeValue(n, "style") != null or tree.attributeValue(n, "class") != null;
}

/// Left out of a clip by its attributes.
fn hidden(n: *const Node) bool {
    return isWord(tree.attributeValue(n, "display"), "none") or
        isWord(tree.attributeValue(n, "visibility"), "hidden") or
        isWord(tree.attributeValue(n, "visibility"), "collapse");
}

fn isWord(text: ?[]const u8, word: []const u8) bool {
    return mem.eql(u8, mem.trim(u8, text orelse return false, " \t\r\n\x0C"), word);
}

fn transformOf(n: *const Node) Matrix {
    const text = tree.attributeValue(n, "transform") orelse return .{};
    return svg_space.parseTransform(text) orelse .{};
}

fn topOf(node: *const Node) *const Node {
    var at = node;
    while (at.parent) |p| at = p;
    return at;
}

const Axis = enum { x, y, both };

/// A length attribute in user units: a percentage of `viewport`'s side,
/// or of its normalised diagonal for `both`; null for none or one in
/// error.
fn length(n: *const Node, name: []const u8, axis: Axis, viewport: [2]f32) ?f32 {
    const l = svg_space.lengthOf(tree.attributeValue(n, name) orelse return null) orelse return null;
    if (l.unit == .percent) {
        const side = switch (axis) {
            .x => viewport[0],
            .y => viewport[1],
            .both => @sqrt((viewport[0] * viewport[0] + viewport[1] * viewport[1]) / 2),
        };
        return l.value * side / 100;
    }
    return l.resolve(.x, viewport, 16);
}

/// A shape's outline as path data appended to the store's texts, in its
/// own units, its geometry `kept`'s where its style gave it one (kept
/// in `shapes`); false for one that has none.
fn outline(memory: Memory, store: *fx_mod.Store, n: *const Node, name: []const u8, viewport: [2]f32, shapes: ?*const Shapes, kept: ?*const Geometry) Error!bool {
    var room: [512]u8 = undefined;
    if (kept) |g| if (!mem.eql(u8, name, "polyline") and !mem.eql(u8, name, "polygon")) {
        const text = geometryText(&room, name, g, if (shapes) |s| s else return false, viewport) orelse return false;
        try store.texts.appendSlice(memory, text);
        return text.len > 0;
    };
    if (mem.eql(u8, name, "path")) {
        const d = tree.attributeValue(n, "d") orelse return false;
        try store.texts.appendSlice(memory, d);
        return d.len > 0;
    }
    if (mem.eql(u8, name, "polyline") or mem.eql(u8, name, "polygon")) {
        const points = tree.attributeValue(n, "points") orelse return false;
        try store.texts.appendSlice(memory, "M ");
        try store.texts.appendSlice(memory, points);
        try store.texts.appendSlice(memory, " Z");
        return true;
    }
    const text: []const u8 = if (mem.eql(u8, name, "rect")) blk: {
        const x = length(n, "x", .x, viewport) orelse 0;
        const y = length(n, "y", .y, viewport) orelse 0;
        const w = length(n, "width", .x, viewport) orelse 0;
        const h = length(n, "height", .y, viewport) orelse 0;
        if (!(w > 0) or !(h > 0)) return false;
        var rx = length(n, "rx", .x, viewport);
        var ry = length(n, "ry", .y, viewport);
        if (rx == null) rx = ry;
        if (ry == null) ry = rx;
        const a = @min(@max(rx orelse 0, 0), w / 2);
        const b = @min(@max(ry orelse 0, 0), h / 2);
        if (a > 0 and b > 0) {
            break :blk numeral.bufPrint(&room, "M {d} {d} H {d} A {d} {d} 0 0 1 {d} {d} V {d} A {d} {d} 0 0 1 {d} {d} H {d} A {d} {d} 0 0 1 {d} {d} V {d} A {d} {d} 0 0 1 {d} {d} Z", .{
                x + a, y, x + w - a, a, b, x + w, y + b, y + h - b, a, b, x + w - a, y + h, x + a, a, b, x, y + h - b, y + b, a, b, x + a, y,
            }) orelse return false;
        }
        break :blk numeral.bufPrint(&room, "M {d} {d} H {d} V {d} H {d} Z", .{ x, y, x + w, y + h, x }) orelse return false;
    } else if (mem.eql(u8, name, "circle") or mem.eql(u8, name, "ellipse")) blk: {
        const circle = name.len == "circle".len;
        const ccx = length(n, "cx", .x, viewport) orelse 0;
        const ccy = length(n, "cy", .y, viewport) orelse 0;
        // An ellipse's `rx` or `ry` it has not is `auto`: the other's,
        // as Chrome 159 takes it.
        var rx: f32 = 0;
        var ry: f32 = 0;
        if (circle) {
            rx = length(n, "r", .both, viewport) orelse 0;
            ry = rx;
        } else {
            const ax = length(n, "rx", .x, viewport);
            const ay = length(n, "ry", .y, viewport);
            rx = ax orelse ay orelse 0;
            ry = ay orelse ax orelse 0;
        }
        if (!(rx > 0) or !(ry > 0)) return false;
        break :blk numeral.bufPrint(&room, "M {d} {d} A {d} {d} 0 1 1 {d} {d} A {d} {d} 0 1 1 {d} {d} Z", .{ ccx + rx, ccy, rx, ry, ccx - rx, ccy, rx, ry, ccx + rx, ccy }) orelse return false;
    } else return false;
    try store.texts.appendSlice(memory, text);
    return true;
}

/// A shape's outline as path data from the geometry its style gave it,
/// in `room` (a path's `d` its own text); null for none.
pub fn geometryText(room: []u8, name: []const u8, g: *const Geometry, shapes: *const Shapes, viewport: [2]f32) ?[]const u8 {
    if (mem.eql(u8, name, "path")) return shapes.pathOf(g);
    if (mem.eql(u8, name, "rect")) {
        const x = g.at(g.x, viewport[0]);
        const y = g.at(g.y, viewport[1]);
        const w = g.sizeAt(g.width, viewport[0]);
        const h = g.sizeAt(g.height, viewport[1]);
        if (!(w > 0) or !(h > 0)) return null;
        // `auto` the other's, both `auto` 0 (SVG 2's 10.2).
        const ax: ?f32 = if (g.rx_auto) null else g.at(g.rx, viewport[0]);
        const ay: ?f32 = if (g.ry_auto) null else g.at(g.ry, viewport[1]);
        const a = @min(@max(ax orelse ay orelse 0, 0), w / 2);
        const b = @min(@max(ay orelse ax orelse 0, 0), h / 2);
        if (a > 0 and b > 0) {
            return numeral.bufPrint(room, "M {d} {d} H {d} A {d} {d} 0 0 1 {d} {d} V {d} A {d} {d} 0 0 1 {d} {d} H {d} A {d} {d} 0 0 1 {d} {d} V {d} A {d} {d} 0 0 1 {d} {d} Z", .{
                x + a, y, x + w - a, a, b, x + w, y + b, y + h - b, a, b, x + w - a, y + h, x + a, a, b, x, y + h - b, y + b, a, b, x + a, y,
            });
        }
        return numeral.bufPrint(room, "M {d} {d} H {d} V {d} H {d} Z", .{ x, y, x + w, y + h, x });
    }
    const circle = mem.eql(u8, name, "circle");
    if (!circle and !mem.eql(u8, name, "ellipse")) return null;
    const cx = g.at(g.cx, viewport[0]);
    const cy = g.at(g.cy, viewport[1]);
    var rx: f32 = 0;
    var ry: f32 = 0;
    if (circle) {
        rx = g.at(g.r, @sqrt((viewport[0] * viewport[0] + viewport[1] * viewport[1]) / 2));
        ry = rx;
    } else {
        const ax: ?f32 = if (g.rx_auto) null else g.at(g.rx, viewport[0]);
        const ay: ?f32 = if (g.ry_auto) null else g.at(g.ry, viewport[1]);
        rx = ax orelse ay orelse 0;
        ry = ay orelse ax orelse 0;
    }
    if (!(rx > 0) or !(ry > 0)) return null;
    return numeral.bufPrint(room, "M {d} {d} A {d} {d} 0 1 1 {d} {d} A {d} {d} 0 1 1 {d} {d} Z", .{ cx + rx, cy, rx, ry, cx - rx, cy, rx, ry, cx + rx, cy });
}
