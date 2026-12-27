// SPDX-License-Identifier: MPL-2.0
//! An SVG `<filter>` element made into vector.library's primitives
//! (since 1.61), run by the page over what an SVG element that holds a
//! drawn `<foreignObject>` draws - its graphics and the foreignObject's
//! content as one -, or over a foreignObject's own content, as Chrome
//! 158 filters them (`fx.Filter.graph`). svg.datatype makes the same
//! primitives of the same elements for the graphics it draws alone
//! (`filter.zig`): this follows it, so the two meet.
//!
//! **The region** is in the units of the box of what the element draws
//! (`objectBoundingBox`) unless `filterUnits` says the user's, by
//! default a tenth of the box more each way; its primitives' `x`, `y`,
//! `width` and `height`, and their lengths, are in the user's units
//! unless `primitiveUnits` says the box's. A primitive's subregion not
//! given is the union of those of the results it reads, or the filter's
//! region where it reads the element or nothing.
//!
//! **Inputs**: `SourceGraphic` and `SourceAlpha`; `BackgroundImage`,
//! `BackgroundAlpha`, `FillPaint` and `StrokePaint` are read as the
//! element. One not given, or naming no result before it, reads the
//! result before it, or the element for the first.
//!
//! **Primitives**: `feBlend`, `feColorMatrix`, `feComponentTransfer`,
//! `feComposite`, `feConvolveMatrix`, `feDisplacementMap`,
//! `feDropShadow`, `feFlood`, `feGaussianBlur`, `feMerge`,
//! `feMorphology`, `feOffset`, `feTile`, `feTurbulence` and the
//! lightings (since 1.76), each in
//! linear light unless `color-interpolation-filters` says sRGB; their
//! `flood-color` and `flood-opacity` as the cascade computed them where
//! the element was styled (`Styles`), else as its attributes say. A
//! filter that holds another - `feImage` -, more than
//! `fx.most_primitives`, or that takes its primitives from another by
//! its `href`, is not taken (`takes`): svg.datatype draws it in each
//! slice of the graphics, and the foreignObject's content is drawn
//! unfiltered.
//!
//! **Pixels**: the regions go through the element's matrix, as the box
//! round each, and a length is stretched as much as the matrix stretches
//! its way: across by its first row, down by its second.

const std = @import("std");
const mem = std.mem;
const sdk = @import("sdk");
const css = sdk.css;
const vector = sdk.vector;

const tree = @import("../tree.zig");
const memory_mod = @import("../memory.zig");
const box_mod = @import("box.zig");
const fx_mod = @import("fx.zig");
const svg_space = @import("svg_space.zig");
const external_mod = @import("external.zig");
const svg_clip = @import("svg_clip.zig");
const css_lists = @import("css_lists.zig");

const Node = tree.Node;
const Memory = memory_mod.Memory;
const Error = memory_mod.Error;
const Matrix = vector.Matrix;

/// A rectangle: x, y, width, height.
pub const Rect = [4]f32;

/// The SVG elements of the page styled where their `<svg>` was walked
/// (`inline_svg.Svg`), with their styles: a primitive's colours and
/// colour space are those its style has.
pub const Styles = []const box_mod.SvgAncestor;

/// What a filter is run on: the SVG element that names it.
pub const Element = struct {
    /// Its user units into the group's pixels, from the group's corner.
    space: Matrix,
    /// What percentages of the user's units are of: its viewport's size.
    viewport: [2]f32,
    /// The box of what it draws, in its user units; null for none.
    box: ?Rect,
    /// Its `color`, a `currentcolor` flood's.
    colour: u32 = 0xFF000000,
    styles: Styles = &.{},
    /// What it is drawn as is tainted (since 1.74): a filter of its list
    /// before this one made it from `currentcolor`.
    tainted: bool = false,
    /// The filter is in an svg that is drawn - not under `display:
    /// none` -: where nothing says, its colour space is linear light;
    /// in sRGB where it is not, as Chrome has a filter it styles not
    /// (since 1.74).
    rendered: bool = true,
};

/// The `<filter>` element of the page `url` names - `#id` -, found by
/// the page's index of ids where there is one (`Ids`); null where it
/// names none. One of another file - `other.svg#id` - is that file's
/// (`external.zig`, since 1.79), where the page has its documents.
pub fn filterNamed(ids: ?*Ids, top: *const Node, url: ?[*:0]const u8) ?*const Node {
    return filterNamedAt(ids, top, url, null);
}

/// As `filterNamed`, another file's address read against `base` - the
/// address of the sheet it was written in (`css.Filter.base`, since
/// 1.79) -, the page's where null.
pub fn filterNamedAt(ids: ?*Ids, top: *const Node, url: ?[*:0]const u8, base: ?[*:0]const u8) ?*const Node {
    const text = mem.span(url orelse return null);
    if (text.len >= 2 and text[0] != '#') {
        // Of another file (since 1.79): its `<filter>`, as Chrome runs.
        const index = ids orelse return null;
        const d = index.external orelse return null;
        const found = d.elementAt(text, if (base) |b| mem.span(b) else null) orelse return null;
        return if (tree.isNamed(found, tree.NS_SVG, "filter")) found else null;
    }
    if (text.len < 2 or text[0] != '#') return null;
    const found = (if (ids) |index| index.find(top, text[1..]) else byId(top, text[1..])) orelse return null;
    return if (tree.isNamed(found, tree.NS_SVG, "filter")) found else null;
}

/// The page's elements by their `id`s, made the first time one is
/// looked for after the page is laid out or styled again - not each
/// time a filter is painted, its tree walked from the top (since 1.62).
/// A node, not its id, is kept, by its id's hash: an id changed since
/// is not found by its old name.
pub const Ids = struct {
    /// None until the page sets it: each id looked for in the tree.
    memory: ?Memory = null,
    /// The top the ids are of; null where there are none.
    top: ?*const Node = null,
    /// By hash, those of a hash in the page's order.
    entries: memory_mod.List(Entry) = .{},
    /// The SVG documents of other files the page's `url()`s name
    /// (since 1.79); null for none to be had.
    external: ?*external_mod.Documents = null,
    /// Whether css.library's filters are of this `css.Filter` - 1.49
    /// and later, since 1.79 -; an older one's end before `base`
    /// (`css_lists`), and its `css.Box` before `clip_path_base`
    /// (`svg_clip`).
    wide_filters: bool = true,
    /// The geometry the page's inline svgs' shapes are styled with, which
    /// a clip of the page's and an `offset-path: url()` take (since 1.79,
    /// `svg_clip.Shapes`).
    shapes: svg_clip.Shapes = .{},

    const Entry = struct {
        hash: u64,
        order: u32,
        node: *const Node,

        fn before(_: void, a: Entry, b: Entry) bool {
            return if (a.hash != b.hash) a.hash < b.hash else a.order < b.order;
        }
    };

    pub fn deinit(ids: *Ids) void {
        if (ids.memory) |memory| {
            ids.entries.deinit(memory);
            ids.shapes.deinit(memory);
        }
        ids.top = null;
    }

    /// The page laid out or styled again, in `memory`: the ids made
    /// again when one is next looked for.
    pub fn forget(ids: *Ids, memory: Memory) void {
        ids.memory = memory;
        ids.top = null;
    }

    /// The element of the page from `top` whose id is `id`, the first in
    /// the page's order; null for none.
    pub fn find(ids: *Ids, top: *const Node, id: []const u8) ?*const Node {
        if (ids.top != top) ids.make(top) catch return byId(top, id);
        const hash = std.hash.Wyhash.hash(0, id);
        const all = ids.entries.items();
        var low: usize = 0;
        var high = all.len;
        while (low < high) {
            const middle = low + (high - low) / 2;
            if (all[middle].hash < hash) low = middle + 1 else high = middle;
        }
        while (low < all.len and all[low].hash == hash) : (low += 1) {
            const n = all[low].node;
            if (tree.attributeValue(n, "id")) |v| {
                if (mem.eql(u8, v, id)) return n;
            }
        }
        return null;
    }

    fn make(ids: *Ids, top: *const Node) Error!void {
        const memory = ids.memory orelse return error.OutOfMemory;
        ids.top = null;
        ids.entries.clear();
        var order: u32 = 0;
        var at: ?*const Node = top;
        while (at) |n| {
            if (n.kind == tree.ELEMENT) {
                if (tree.attributeValue(n, "id")) |v| {
                    try ids.entries.append(memory, .{ .hash = std.hash.Wyhash.hash(0, v), .order = order, .node = n });
                    order +%= 1;
                }
            }
            at = following(top, n);
        }
        // No two alike: sorted in place.
        std.sort.heap(Entry, ids.entries.items(), {}, Entry.before);
        ids.top = top;
    }
};

/// The node after `n` in the page's order from `top`; null past the
/// last.
fn following(top: *const Node, n: *const Node) ?*const Node {
    if (n.first) |child| return child;
    var up: ?*const Node = n;
    while (up) |u| : (up = u.parent) {
        if (u == top) return null;
        if (u.next) |next| return next;
    }
    return null;
}

/// Whether the page runs `filter` itself for an element: each primitive
/// it holds one of those it makes (`supported`), no more than
/// `fx.most_primitives`, and at least one - none taken from another
/// filter by its `href` -; its primitives' units not those of the box
/// of what the element draws, unless that is known here (`boxed`: a
/// foreignObject's own box).
pub fn takes(filter: *const Node, boxed: bool) bool {
    if (!boxed and isWord(tree.attributeValue(filter, "primitiveUnits"), "objectBoundingBox")) return false;
    var count: usize = 0;
    var at = filter.first;
    while (at) |n| : (at = n.next) {
        if (n.kind != tree.ELEMENT or n.space != tree.NS_SVG) continue;
        const name = tree.nameOf(n);
        if (!mem.startsWith(u8, name, "fe")) continue;
        if (!supported(name)) return false;
        count += 1;
    }
    return count > 0 and count <= fx_mod.most_primitives;
}

/// Whether an element's `filter` list is run by the page, as a list
/// that names a `<filter>`: each entry a filter function, or a
/// `<filter>` it takes (`takes`), and one at least of those; false for
/// none, or one that names an address of another file or no filter.
pub fn takesAll(ids: ?*Ids, top: *const Node, list: css_lists.Filters, boxed: bool) bool {
    var any = false;
    for (0..list.len) |i| {
        const f = list.at(i);
        if (f.kind != .url) continue;
        const filter = filterNamedAt(ids, top, f.url, f.base) orelse return false;
        if (!takes(filter, boxed)) return false;
        any = true;
    }
    return any;
}

/// The last `<filter>` an element's `filter` list names, whose region
/// cuts what the list makes (`inline_svg`'s coverage); null for none.
pub fn lastNamed(ids: ?*Ids, top: *const Node, list: css_lists.Filters) ?*const Node {
    var i = list.len;
    while (i > 0) {
        i -= 1;
        const f = list.at(i);
        if (f.kind == .url) return filterNamedAt(ids, top, f.url, f.base);
    }
    return null;
}

const primitives_made = [_][]const u8{
    "feBlend",            "feColorMatrix", "feComponentTransfer", "feComposite",    "feConvolveMatrix",
    "feDisplacementMap",  "feDropShadow",  "feFlood",             "feGaussianBlur", "feMerge",
    "feMorphology",       "feOffset",      "feTile",              "feTurbulence",   "feDiffuseLighting",
    "feSpecularLighting",
};

fn supported(name: []const u8) bool {
    for (primitives_made) |one| {
        if (mem.eql(u8, one, name)) return true;
    }
    return false;
}

/// The most results by name a filter keeps track of.
const most_names = fx_mod.most_primitives;

/// `filter` made into primitives in `store` for `element`: the filter
/// of a group's list (`fx.Filter`, `kind` .url). A region of no size -
/// in the units of the box of an element of none - gives a filter that
/// leaves nothing; one whose primitives come to none, one run as none.
pub fn build(memory: Memory, store: *fx_mod.Store, filter: *const Node, element: Element) Error!fx_mod.Filter {
    var out = fx_mod.Filter{ .kind = .url };
    const box_units = !isWord(tree.attributeValue(filter, "filterUnits"), "userSpaceOnUse");
    const primitive_box = isWord(tree.attributeValue(filter, "primitiveUnits"), "objectBoundingBox");
    // The region, in user units.
    var region: Rect = undefined;
    const defaults = [4]svg_space.Length{
        .{ .value = -10, .unit = .percent },
        .{ .value = -10, .unit = .percent },
        .{ .value = 120, .unit = .percent },
        .{ .value = 120, .unit = .percent },
    };
    const names = [4][]const u8{ "x", "y", "width", "height" };
    const start: u32 = @intCast(store.primitives.len);
    const em = emOf(filter, element.styles);
    for (names, defaults, 0..) |name, default, i| {
        // An em of the filter's font size, a `calc()` of lengths and
        // percentages too (since 1.76), as Chrome 159 takes them.
        const side = (if (tree.attributeValue(filter, name)) |t| sideOf(t, em) else null) orelse Side{ .percent = default.value };
        region[i] = if (box_units) blk: {
            // Of a box not known here - a group's -: as far as the layer
            // reaches, the region cut by the coverage (`SvgGroup`).
            const box = element.box orelse break :blk unbounded[i];
            break :blk inBox(.{ .value = side.px + side.percent / 100, .unit = .px }, box, i);
        } else side.px + side.percent * element.viewport[i % 2] / 100;
    }
    if (!(region[2] > 0) or !(region[3] > 0)) return nothing(memory, store, start);
    const pixels = through(element.space, region);
    out.region = pixels;
    var b = Builder{
        .memory = memory,
        .store = store,
        .element = element,
        .region = region,
        .start = start,
        .primitive_box = primitive_box,
        .scale = if (primitive_box) (if (element.box) |box| .{ box[2], box[3] } else .{ 0, 0 }) else .{ 1, 1 },
        .stretch = stretchOf(element.space),
        .linear = colourSpaceOf(filter, element.styles, inheritedSpace(filter, element.styles, element.rendered)),
    };
    var at = filter.first;
    while (at) |n| : (at = n.next) {
        if (n.kind != tree.ELEMENT or n.space != tree.NS_SVG) continue;
        const name = tree.nameOf(n);
        if (!mem.startsWith(u8, name, "fe") or !supported(name)) continue;
        if (b.count == fx_mod.most_primitives) break;
        const rect = b.subregionOf(n, name) orelse {
            // A subregion of no size ends the list there.
            break;
        };
        const sub = through(element.space, rect);
        var primitive = vector.FilterPrimitive{ .region = .{ .x = sub[0], .y = sub[1], .width = sub[2], .height = sub[3] }, .flags = if (colourSpaceOf(n, element.styles, b.linear)) vector.FILTERF_LINEARRGB else 0 };
        var extra = fx_mod.Primitive{ .p = undefined };
        if (!try b.make(n, name, rect, &primitive, &extra)) {
            primitive = .{ .kind = vector.FILTER_FLOOD, .region = primitive.region, .flags = primitive.flags, .as = .{ .flood = .{ .colour = .{ .a = 0 } } } };
        }
        extra.p = primitive;
        try store.primitives.append(memory, extra);
        b.tainted[b.count] = b.taintOf(n, name, &extra);
        b.names[b.count] = tree.attributeValue(n, "result");
        b.rects[b.count] = rect;
        b.count += 1;
    }
    out.graph = .{ start, b.count };
    out.tainted = b.count != 0 and b.tainted[b.count - 1];
    return out;
}

/// A side of a filter's region as given: so many user units and so
/// many percent.
const Side = struct { px: f32 = 0, percent: f32 = 0 };

/// A side of a filter's region (`Side`): a length - an em `em` user
/// units -, a percentage, or a `calc()` that adds and takes away such;
/// null for another value.
fn sideOf(text: []const u8, em: f32) ?Side {
    const t = mem.trim(u8, text, space_characters);
    if (t.len > 6 and std.ascii.startsWithIgnoreCase(t, "calc(") and t[t.len - 1] == ')') {
        var out = Side{};
        var sign: f32 = 1;
        var term = true;
        var it = mem.tokenizeAny(u8, t[5 .. t.len - 1], space_characters);
        while (it.next()) |one| {
            if (term) {
                const v = sideOf(one, em) orelse return null;
                out.px += sign * v.px;
                out.percent += sign * v.percent;
            } else if (mem.eql(u8, one, "+")) {
                sign = 1;
            } else if (mem.eql(u8, one, "-")) {
                sign = -1;
            } else return null;
            term = !term;
        }
        return if (term) null else out;
    }
    const l = svg_space.lengthOf(t) orelse return null;
    return if (l.unit == .percent) .{ .percent = l.value } else .{ .px = l.resolve(.x, .{ 0, 0 }, em) };
}

/// A filter element's font size: its style's, else its `font-size`
/// attribute's in pixels, else 16.
fn emOf(node: *const Node, styles: Styles) f32 {
    if (styleOf(styles, node)) |st| return st.font.size;
    const l = svg_space.lengthOf(tree.attributeValue(node, "font-size") orelse return 16) orelse return 16;
    return if (l.unit == .px) l.value else 16;
}

/// A region in user units past any layer's reach.
const unbounded = Rect{ -1e6, -1e6, 2e6, 2e6 };

/// A filter that leaves nothing of what it is run on: one clear flood,
/// its region of no size.
fn nothing(memory: Memory, store: *fx_mod.Store, start: u32) Error!fx_mod.Filter {
    store.primitives.len = start;
    try store.primitives.append(memory, .{ .p = .{ .kind = vector.FILTER_FLOOD, .as = .{ .flood = .{ .colour = .{ .a = 0 } } } } });
    return .{ .kind = .url, .graph = .{ start, 1 }, .region = .{ 0, 0, 0, 0 } };
}

/// A length in the units of `box`: a number its sides, a percentage a
/// hundredth of that; side `i` - x, y, width, height.
fn inBox(l: svg_space.Length, box: Rect, i: usize) f32 {
    const v = if (l.unit == .percent) l.value / 100 else l.value;
    return switch (i) {
        0 => box[0] + v * box[2],
        1 => box[1] + v * box[3],
        2 => v * box[2],
        else => v * box[3],
    };
}

/// How much a matrix stretches across and down: the lengths of its rows,
/// as svg.datatype has it (`filter.stretchOf`).
pub fn stretchOf(m: Matrix) [2]f32 {
    return .{ @sqrt(m.a * m.a + m.c * m.c), @sqrt(m.b * m.b + m.d * m.d) };
}

/// The box round a rectangle through a matrix, an edge within a hair of
/// a whole pixel put on it: what floats make of a region Chrome takes
/// whole - 120% of 100 pixels from -10% is 120 pixels, not 121. The
/// layer takes a region from the pixel its left and top edges are in to
/// the one its right and bottom edges are in, an edge within 1/1000 of a
/// pixel's side on it (vector.library 1.9, as Chrome 159).
pub fn through(m: Matrix, r: Rect) [4]f32 {
    const corners = [4]vector.Point{
        m.apply(.{ .x = r[0], .y = r[1] }),
        m.apply(.{ .x = r[0] + r[2], .y = r[1] }),
        m.apply(.{ .x = r[0], .y = r[1] + r[3] }),
        m.apply(.{ .x = r[0] + r[2], .y = r[1] + r[3] }),
    };
    var lo = [2]f32{ corners[0].x, corners[0].y };
    var hi = lo;
    for (corners[1..]) |c| {
        lo = .{ @min(lo[0], c.x), @min(lo[1], c.y) };
        hi = .{ @max(hi[0], c.x), @max(hi[1], c.y) };
    }
    lo = .{ snapped(lo[0]), snapped(lo[1]) };
    hi = .{ snapped(hi[0]), snapped(hi[1]) };
    return .{ lo[0], lo[1], hi[0] - lo[0], hi[1] - lo[1] };
}

/// `v` put on the whole pixel it is within 1/1024 of; else as it is.
fn snapped(v: f32) f32 {
    const whole = @round(v);
    return if (@abs(v - whole) < 1.0 / 1024.0) whole else v;
}

fn isWord(text: ?[]const u8, word: []const u8) bool {
    return mem.eql(u8, mem.trim(u8, text orelse return false, space_characters), word);
}

const space_characters = " \t\n\r\x0C";

/// The style the walk gave `node`; null where it was not styled.
fn styleOf(styles: Styles, node: *const Node) ?*const css.Style {
    for (styles) |s| {
        if (s.node == node) return s.style;
    }
    return null;
}

/// Whether `node` works in linear light (`color-interpolation-filters`,
/// inherited): its style's, else its attribute's, else `inherited`.
fn colourSpaceOf(node: *const Node, styles: Styles, inherited: bool) bool {
    if (styleOf(styles, node)) |st| return st.painting.color_interpolation_filters != .srgb;
    const given = mem.trim(u8, tree.attributeValue(node, "color-interpolation-filters") orelse return inherited, space_characters);
    if (std.ascii.eqlIgnoreCase(given, "sRGB")) return false;
    if (std.ascii.eqlIgnoreCase(given, "linearRGB")) return true;
    return inherited;
}

/// The colour space a `<filter>` inherits (`colourSpaceOf`): that its
/// nearest SVG element above it says - by its style, else its
/// attribute (since 1.76) -, else `rendered`'s.
fn inheritedSpace(filter: *const Node, styles: Styles, rendered: bool) bool {
    var at = filter.parent;
    while (at) |n| : (at = n.parent) {
        if (n.kind != tree.ELEMENT or n.space != tree.NS_SVG) break;
        if (styleOf(styles, n)) |st| return st.painting.color_interpolation_filters != .srgb;
        const given = mem.trim(u8, tree.attributeValue(n, "color-interpolation-filters") orelse continue, space_characters);
        if (std.ascii.eqlIgnoreCase(given, "sRGB")) return false;
        if (std.ascii.eqlIgnoreCase(given, "linearRGB")) return true;
    }
    return rendered;
}

const Builder = struct {
    memory: Memory,
    store: *fx_mod.Store,
    element: Element,
    /// The filter's region in user units.
    region: Rect,
    /// Where its primitives start in the store, and how many so far,
    /// each's `result` and subregion in user units.
    start: u32,
    count: u32 = 0,
    names: [most_names]?[]const u8 = undefined,
    rects: [most_names]Rect = undefined,
    /// Each result tainted, as Chrome taints one (Filter Effects'
    /// "tainted filter primitives"): made from `currentcolor`, or from
    /// a result that is (since 1.74).
    tainted: [most_names]bool = undefined,
    primitive_box: bool,
    /// The primitives' units in user units each way.
    scale: [2]f32,
    /// User units into pixels each way.
    stretch: [2]f32,
    /// The filter's colour space: linear light.
    linear: bool,

    /// A primitive's subregion in user units; null for one of no size.
    fn subregionOf(b: *const Builder, node: *const Node, name: []const u8) ?Rect {
        const default = b.defaultSubregion(node, name);
        var sides = default;
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (names, 0..) |attribute, i| {
            const l = svg_space.lengthOf(tree.attributeValue(node, attribute) orelse continue) orelse continue;
            sides[i] = if (b.primitive_box) inBox(l, b.element.box orelse return null, i) else l.resolve(if (i % 2 == 0) .x else .y, b.element.viewport, 16);
        }
        if (!(sides[2] > 0) or !(sides[3] > 0)) return null;
        return sides;
    }

    /// The union of the subregions of the results a primitive reads; the
    /// filter's region where it reads the element, or nothing.
    fn defaultSubregion(b: *const Builder, node: *const Node, name: []const u8) Rect {
        const two = mem.eql(u8, name, "feBlend") or mem.eql(u8, name, "feComposite") or mem.eql(u8, name, "feDisplacementMap");
        const one = two or !(mem.eql(u8, name, "feFlood") or mem.eql(u8, name, "feTile") or mem.eql(u8, name, "feTurbulence") or mem.eql(u8, name, "feMerge"));
        var all: ?Rect = null;
        if (mem.eql(u8, name, "feMerge")) {
            var at = node.first;
            while (at) |c| : (at = c.next) {
                if (!tree.isNamed(c, tree.NS_SVG, "feMergeNode")) continue;
                const input = b.inputOf(c, "in");
                if (input < 0) return b.region;
                all = unite(all, b.rects[@intCast(input)]);
            }
        }
        if (one) {
            const input = b.inputOf(node, "in");
            if (input < 0) return b.region;
            all = unite(all, b.rects[@intCast(input)]);
        }
        if (two) {
            const input = b.inputOf(node, "in2");
            if (input < 0) return b.region;
            all = unite(all, b.rects[@intCast(input)]);
        }
        const found = all orelse return b.region;
        if (!(found[2] > 0) or !(found[3] > 0)) return b.region;
        return found;
    }

    /// Whether the input `input` names is tainted: the element as the
    /// filter before this one left it, or a tainted result.
    fn readsTainted(b: *const Builder, input: i32) bool {
        if (input < 0) return b.element.tainted;
        const at: u32 = @intCast(input);
        return at < b.count and b.tainted[at];
    }

    /// Whether a colour of `node` - its style's, else its attribute
    /// `name`'s - is made from `currentcolor`, at any depth.
    fn colourTainted(b: *const Builder, node: *const Node, name: []const u8) bool {
        if (styleOf(b.element.styles, node)) |st| {
            const c = if (mem.eql(u8, name, "flood-color")) st.shape.flood_color else st.shape.lighting_color;
            return c.current or c.via_current;
        }
        return std.ascii.indexOfIgnoreCase(tree.attributeValue(node, name) orelse "", "currentcolor") != null;
    }

    /// Whether the primitive `node` made as `made` is tainted: a flood
    /// or a shadow of a `flood-color`, a lighting of a `lighting-color`,
    /// made from `currentcolor`, or one that reads a tainted result.
    fn taintOf(b: *const Builder, node: *const Node, name: []const u8, made: *const fx_mod.Primitive) bool {
        const p = made.p;
        if (mem.eql(u8, name, "feFlood") or mem.eql(u8, name, "feDropShadow")) {
            if (b.colourTainted(node, "flood-color")) return true;
        } else if (mem.eql(u8, name, "feDiffuseLighting") or mem.eql(u8, name, "feSpecularLighting")) {
            if (b.colourTainted(node, "lighting-color")) return true;
        }
        if (mem.eql(u8, name, "feFlood") or mem.eql(u8, name, "feImage") or mem.eql(u8, name, "feTurbulence")) return false;
        if (mem.eql(u8, name, "feMerge")) {
            const inputs = b.store.inputs.items()[made.inputs[0]..][0..made.inputs[1]];
            for (inputs) |input| {
                if (b.readsTainted(input)) return true;
            }
            return false;
        }
        if (mem.eql(u8, name, "feBlend") or mem.eql(u8, name, "feComposite") or mem.eql(u8, name, "feDisplacementMap"))
            return b.readsTainted(p.in) or b.readsTainted(p.in2);
        return b.readsTainted(p.in);
    }

    /// What a primitive's `in` or `in2` names: `FILTERIN_*`, or the
    /// latest result by that name before it. Not given, or naming none,
    /// the one before it, or the element for the first.
    fn inputOf(b: *const Builder, node: *const Node, name: []const u8) i32 {
        const previous: i32 = if (b.count == 0) vector.FILTERIN_SOURCE else @intCast(b.count - 1);
        const text = mem.trim(u8, tree.attributeValue(node, name) orelse return previous, space_characters);
        if (mem.eql(u8, text, "SourceAlpha")) return vector.FILTERIN_SOURCEALPHA;
        for ([_][]const u8{ "SourceGraphic", "BackgroundImage", "BackgroundAlpha", "FillPaint", "StrokePaint" }) |known| {
            if (mem.eql(u8, text, known)) return vector.FILTERIN_SOURCE;
        }
        var i = b.count;
        while (i > 0) {
            i -= 1;
            if (b.names[i]) |kept| {
                if (mem.eql(u8, mem.trim(u8, kept, space_characters), text)) return @intCast(i);
            }
        }
        return previous;
    }

    fn numberOf(node: *const Node, name: []const u8, default: f32) f32 {
        var s = svg_space.Scanner{ .text = tree.attributeValue(node, name) orelse return default };
        const n = s.number() orelse return default;
        return if (s.done()) n else default;
    }

    fn word(node: *const Node, name: []const u8) []const u8 {
        return mem.trim(u8, tree.attributeValue(node, name) orelse "", space_characters);
    }

    /// Up to `room.len` numbers of a list into `room`; how many there
    /// were, which may be more than it holds; null for a list in error.
    fn listOf(text: []const u8, room: []f32) ?usize {
        var s = svg_space.Scanner{ .text = text };
        var count: usize = 0;
        while (true) {
            s.skipSeparator();
            if (s.at >= s.text.len) return count;
            const n = s.number() orelse return null;
            if (count < room.len) room[count] = n;
            count += 1;
        }
    }

    /// A list of numbers kept in the store's: where it starts, how many;
    /// none for a list in error or one past `most`.
    fn keepList(b: *Builder, text: []const u8, most: usize) Error![2]u32 {
        const at: u32 = @intCast(b.store.numbers.len);
        var s = svg_space.Scanner{ .text = text };
        var count: u32 = 0;
        while (true) {
            s.skipSeparator();
            if (s.at >= s.text.len) break;
            const n = s.number() orelse {
                b.store.numbers.len = at;
                return .{ at, 0 };
            };
            if (count == most) {
                b.store.numbers.len = at;
                return .{ at, 0 };
            }
            try b.store.numbers.append(b.memory, n);
            count += 1;
        }
        return .{ at, count };
    }

    /// A `stdDeviation` - one number for both ways, or two - in user
    /// units; 0 both ways for one in error or below 0.
    fn deviationOf(b: *const Builder, node: *const Node, default: f32) [2]f32 {
        var d = [2]f32{ default, default };
        if (tree.attributeValue(node, "stdDeviation")) |text| {
            var list: [2]f32 = undefined;
            const count = listOf(text, &list) orelse 0;
            d = if (count == 2) list else if (count == 1) .{ list[0], list[0] } else .{ 0, 0 };
        }
        return .{ @max(d[0] * b.scale[0], 0), @max(d[1] * b.scale[1], 0) };
    }

    /// A primitive's flood colour and opacity, as its style has them -
    /// else its attributes -, in sRGB.
    fn floodOf(b: *const Builder, node: *const Node) vector.Colour {
        var argb: u32 = 0xFF000000;
        var opacity: f32 = 1;
        if (styleOf(b.element.styles, node)) |st| {
            argb = st.shape.flood_color.argb;
            opacity = std.math.clamp(st.shape.flood_opacity, 0, 1);
        } else {
            if (tree.attributeValue(node, "flood-color")) |text| argb = colourOf(text, b.element.colour) orelse argb;
            opacity = std.math.clamp(numberOf(node, "flood-opacity", 1), 0, 1);
        }
        var c = fx_mod.colourOf(argb);
        c.a *= opacity;
        return c;
    }

    /// A lighting's `lighting-color`, as its style has it - else its
    /// attribute -, in sRGB; white where none says.
    fn lightingOf(b: *const Builder, node: *const Node) vector.Colour {
        var argb: u32 = 0xFFFFFFFF;
        if (styleOf(b.element.styles, node)) |st| {
            argb = st.shape.lighting_color.argb;
        } else if (tree.attributeValue(node, "lighting-color")) |text| argb = colourOf(text, b.element.colour) orelse argb;
        return fx_mod.colourOf(argb);
    }

    /// A lighting's light - its first child that is one - in pixels;
    /// null for none.
    fn lightOf(b: *const Builder, node: *const Node) ?vector.FilterLight {
        var at = node.first;
        while (at) |c| : (at = c.next) {
            if (c.kind != tree.ELEMENT or c.space != tree.NS_SVG) continue;
            const tag = tree.nameOf(c);
            const distant = mem.eql(u8, tag, "feDistantLight");
            const point = mem.eql(u8, tag, "fePointLight");
            if (!distant and !point and !mem.eql(u8, tag, "feSpotLight")) continue;
            if (distant) return .{
                .kind = vector.LIGHT_DISTANT,
                .azimuth = numberOf(c, "azimuth", 0),
                .elevation = numberOf(c, "elevation", 0),
            };
            const space = b.element.space;
            const depth = @sqrt(space.a * space.a + space.d * space.d) / std.math.sqrt2;
            const xy = space.apply(.{ .x = numberOf(c, "x", 0), .y = numberOf(c, "y", 0) });
            var light = vector.FilterLight{
                .kind = if (point) vector.LIGHT_POINT else vector.LIGHT_SPOT,
                .x = xy.x,
                .y = xy.y,
                .z = numberOf(c, "z", 0) * depth,
            };
            if (!point) {
                const to = space.apply(.{ .x = numberOf(c, "pointsAtX", 0), .y = numberOf(c, "pointsAtY", 0) });
                light.at_x = to.x;
                light.at_y = to.y;
                light.at_z = numberOf(c, "pointsAtZ", 0) * depth;
                const exponent = numberOf(c, "specularExponent", 1);
                light.spot_exponent = if (exponent >= 0) exponent else 1;
                if (tree.attributeValue(c, "limitingConeAngle") != null) {
                    const angle = numberOf(c, "limitingConeAngle", std.math.nan(f32));
                    if (!std.math.isNan(angle)) light.cone = @max(@abs(angle), 1e-4);
                }
            }
            return light;
        }
        return null;
    }

    /// A primitive's parameters; false for one that makes its region
    /// clear.
    fn make(b: *Builder, node: *const Node, name: []const u8, rect: Rect, p: *vector.FilterPrimitive, extra: *fx_mod.Primitive) Error!bool {
        const stretch = b.stretch;
        p.in = b.inputOf(node, "in");
        if (mem.eql(u8, name, "feBlend")) {
            p.kind = vector.FILTER_BLEND;
            p.in2 = b.inputOf(node, "in2");
            const mode = blendMode(word(node, "mode")) orelse vector.BLEND_NORMAL;
            p.as = .{ .blend = .{ .mode = if (mode == vector.BLEND_PLUS_LIGHTER) vector.BLEND_NORMAL else mode } };
        } else if (mem.eql(u8, name, "feColorMatrix")) {
            p.kind = vector.FILTER_COLOUR_MATRIX;
            p.as = .{ .colour_matrix = .{} };
            const kind = word(node, "type");
            var list: [20]f32 = undefined;
            const count = if (tree.attributeValue(node, "values")) |text| listOf(text, &list) else null;
            if (mem.eql(u8, kind, "saturate")) {
                if (count) |n| p.as.colour_matrix.values = saturation(if (n == 0) 1 else @min(@max(list[0], 0), 1));
            } else if (mem.eql(u8, kind, "hueRotate")) {
                if (count) |n| p.as.colour_matrix.values = hueRotation(if (n == 0) 0 else list[0]);
            } else if (mem.eql(u8, kind, "luminanceToAlpha")) {
                p.as.colour_matrix.values = luminance_to_alpha;
            } else if (count) |n| {
                if (n == 20) p.as.colour_matrix.values = list;
            }
        } else if (mem.eql(u8, name, "feComponentTransfer")) {
            p.kind = vector.FILTER_COMPONENT_TRANSFER;
            var transfer = vector.FilterComponentTransfer{};
            var at = node.first;
            while (at) |c| : (at = c.next) {
                if (c.kind != tree.ELEMENT or c.space != tree.NS_SVG) continue;
                const funcs = [4][]const u8{ "feFuncR", "feFuncG", "feFuncB", "feFuncA" };
                const channel = for (funcs, 0..) |f, i| {
                    if (mem.eql(u8, tree.nameOf(c), f)) break i;
                } else continue;
                if (try b.transferOf(c, &extra.tables[channel])) |function| transfer.functions[channel] = function;
            }
            p.as = .{ .transfer = transfer };
        } else if (mem.eql(u8, name, "feComposite")) {
            p.kind = vector.FILTER_COMPOSITE;
            p.in2 = b.inputOf(node, "in2");
            const operator = word(node, "operator");
            var composite = vector.FilterComposite{};
            const operators = [_]struct { name: []const u8, value: u32 }{
                .{ .name = "in", .value = vector.COMPOSITE_IN },
                .{ .name = "out", .value = vector.COMPOSITE_OUT },
                .{ .name = "atop", .value = vector.COMPOSITE_ATOP },
                .{ .name = "xor", .value = vector.COMPOSITE_XOR },
                .{ .name = "lighter", .value = vector.COMPOSITE_LIGHTER },
                .{ .name = "arithmetic", .value = vector.COMPOSITE_ARITHMETIC },
            };
            for (operators) |known| {
                if (mem.eql(u8, operator, known.name)) composite.operator = known.value;
            }
            if (composite.operator == vector.COMPOSITE_ARITHMETIC) {
                composite.k = .{ numberOf(node, "k1", 0), numberOf(node, "k2", 0), numberOf(node, "k3", 0), numberOf(node, "k4", 0) };
            }
            p.as = .{ .composite = composite };
        } else if (mem.eql(u8, name, "feConvolveMatrix")) {
            return b.convolve(node, p, extra);
        } else if (mem.eql(u8, name, "feDisplacementMap")) {
            p.kind = vector.FILTER_DISPLACEMENT_MAP;
            p.in2 = b.inputOf(node, "in2");
            // A map that is tainted moves nothing: `in` passed on as it
            // is (since 1.74), as Chrome passes it.
            if (b.readsTainted(p.in2)) {
                p.kind = vector.FILTER_OFFSET;
                p.as = .{ .offset = .{} };
                return true;
            }
            const scale = numberOf(node, "scale", 0) * (b.scale[0] + b.scale[1]) / 2;
            p.as = .{ .displacement = .{
                .scale_x = scale * stretch[0],
                .scale_y = scale * stretch[1],
                .x_channel = channelOf(word(node, "xChannelSelector")),
                .y_channel = channelOf(word(node, "yChannelSelector")),
            } };
        } else if (mem.eql(u8, name, "feDropShadow")) {
            p.kind = vector.FILTER_DROP_SHADOW;
            const d = b.deviationOf(node, 2);
            p.as = .{ .drop_shadow = .{
                .dx = numberOf(node, "dx", 2) * b.scale[0] * stretch[0],
                .dy = numberOf(node, "dy", 2) * b.scale[1] * stretch[1],
                .deviation_x = d[0] * stretch[0],
                .deviation_y = d[1] * stretch[1],
                .colour = b.floodOf(node),
            } };
        } else if (mem.eql(u8, name, "feFlood")) {
            p.kind = vector.FILTER_FLOOD;
            p.as = .{ .flood = .{ .colour = b.floodOf(node) } };
        } else if (mem.eql(u8, name, "feDiffuseLighting") or mem.eql(u8, name, "feSpecularLighting")) {
            // As svg.datatype lights one (since 1.76): one with no
            // light, or a shine whose exponent is not 1 to 128, makes
            // its region clear.
            const specular = mem.eql(u8, name, "feSpecularLighting");
            p.kind = if (specular) vector.FILTER_SPECULAR_LIGHTING else vector.FILTER_DIFFUSE_LIGHTING;
            var lighting = vector.FilterLighting{
                .surface_scale = numberOf(node, "surfaceScale", 1),
                .constant = numberOf(node, if (specular) "specularConstant" else "diffuseConstant", 1),
            };
            if (specular) {
                lighting.exponent = numberOf(node, "specularExponent", 1);
                if (!(lighting.exponent >= 1 and lighting.exponent <= 128)) return false;
            }
            lighting.colour = b.lightingOf(node);
            lighting.colour.a = 1;
            lighting.light = b.lightOf(node) orelse return false;
            p.as = .{ .lighting = lighting };
        } else if (mem.eql(u8, name, "feGaussianBlur")) {
            p.kind = vector.FILTER_GAUSSIAN_BLUR;
            const d = b.deviationOf(node, 0);
            p.as = .{ .blur = .{ .deviation_x = d[0] * stretch[0], .deviation_y = d[1] * stretch[1] } };
        } else if (mem.eql(u8, name, "feMerge")) {
            p.kind = vector.FILTER_MERGE;
            const at: u32 = @intCast(b.store.inputs.len);
            var count: u32 = 0;
            var c = node.first;
            while (c) |one| : (c = one.next) {
                if (!tree.isNamed(one, tree.NS_SVG, "feMergeNode")) continue;
                try b.store.inputs.append(b.memory, b.inputOf(one, "in"));
                count += 1;
            }
            extra.inputs = .{ at, count };
            p.as = .{ .merge = .{} };
        } else if (mem.eql(u8, name, "feMorphology")) {
            p.kind = vector.FILTER_MORPHOLOGY;
            var radius = [2]f32{ b.scale[0], b.scale[1] };
            if (tree.attributeValue(node, "radius")) |text| {
                var list: [2]f32 = undefined;
                var rx: f32 = 0;
                var ry: f32 = 0;
                if (listOf(text, &list)) |n| {
                    if (n == 2) {
                        rx = list[0];
                        ry = list[1];
                    } else if (n == 1) {
                        rx = list[0];
                        ry = list[0];
                    }
                }
                if (rx == 0) rx = 1;
                if (ry == 0) ry = 1;
                if (rx > 0 and ry > 0) radius = .{ rx * b.scale[0], ry * b.scale[1] };
            }
            p.as = .{ .morphology = .{
                .operator = if (mem.eql(u8, word(node, "operator"), "dilate")) vector.MORPHOLOGY_DILATE else vector.MORPHOLOGY_ERODE,
                .radius_x = radius[0] * stretch[0],
                .radius_y = radius[1] * stretch[1],
            } };
        } else if (mem.eql(u8, name, "feOffset")) {
            p.kind = vector.FILTER_OFFSET;
            p.as = .{ .offset = .{
                .dx = numberOf(node, "dx", 0) * b.scale[0] * stretch[0],
                .dy = numberOf(node, "dy", 0) * b.scale[1] * stretch[1],
            } };
        } else if (mem.eql(u8, name, "feTile")) {
            p.kind = vector.FILTER_TILE;
        } else if (mem.eql(u8, name, "feTurbulence")) {
            p.kind = vector.FILTER_TURBULENCE;
            var t = vector.FilterTurbulence{};
            if (tree.attributeValue(node, "baseFrequency")) |text| {
                var list: [2]f32 = undefined;
                if (listOf(text, &list)) |n| {
                    const f = if (n == 2) list else if (n == 1) [2]f32{ list[0], list[0] } else [2]f32{ 0, 0 };
                    if (f[0] >= 0 and f[1] >= 0) {
                        t.base_x = f[0];
                        t.base_y = f[1];
                    }
                }
            }
            const octaves = @max(numberOf(node, "numOctaves", 1), 0);
            t.octaves = @intFromFloat(@min(@round(octaves), 64));
            t.seed = @trunc(numberOf(node, "seed", 0));
            t.fractal = @intFromBool(mem.eql(u8, word(node, "type"), "fractalNoise"));
            t.stitch = @intFromBool(mem.eql(u8, word(node, "stitchTiles"), "stitch"));
            // User units into pixels: stretched, and moved, not turned.
            t.matrix = .{ .a = stretch[0], .d = stretch[1], .e = b.element.space.e, .f = b.element.space.f };
            t.tile_x = rect[0];
            t.tile_y = rect[1];
            t.tile_width = rect[2];
            t.tile_height = rect[3];
            p.as = .{ .turbulence = t };
        } else return false;
        return true;
    }

    fn transferOf(b: *Builder, node: *const Node, table: *[2]u32) Error!?vector.FilterTransfer {
        const kind = word(node, "type");
        if (mem.eql(u8, kind, "identity")) return .{};
        const is_table = mem.eql(u8, kind, "table");
        if (is_table or mem.eql(u8, kind, "discrete")) {
            const function = vector.FilterTransfer{ .kind = if (is_table) vector.TRANSFER_TABLE else vector.TRANSFER_DISCRETE };
            const text = tree.attributeValue(node, "tableValues") orelse return function;
            table.* = try b.keepList(text, 1024);
            return function;
        }
        if (mem.eql(u8, kind, "linear")) return .{
            .kind = vector.TRANSFER_LINEAR,
            .slope = numberOf(node, "slope", 1),
            .intercept = numberOf(node, "intercept", 0),
        };
        if (mem.eql(u8, kind, "gamma")) return .{
            .kind = vector.TRANSFER_GAMMA,
            .amplitude = numberOf(node, "amplitude", 1),
            .exponent = numberOf(node, "exponent", 1),
            .offset = numberOf(node, "offset", 0),
        };
        return null;
    }

    /// `feConvolveMatrix`; false for one that makes its region clear.
    fn convolve(b: *Builder, node: *const Node, p: *vector.FilterPrimitive, extra: *fx_mod.Primitive) Error!bool {
        p.kind = vector.FILTER_CONVOLVE;
        var order = [2]i32{ 3, 3 };
        if (tree.attributeValue(node, "order")) |text| {
            var list: [2]f32 = undefined;
            const count = listOf(text, &list) orelse 0;
            const x: i32 = if (count >= 1) @intFromFloat(@min(@max(@trunc(list[0]), -1e6), 1e6)) else 3;
            const y: i32 = if (count >= 2) @intFromFloat(@min(@max(@trunc(list[1]), -1e6), 1e6)) else x;
            if (x > 0 and y > 0) order = .{ x, y };
        }
        const count: usize = @intCast(@as(i64, order[0]) * order[1]);
        if (count > 1024) return false;
        const kernel = try b.keepList(tree.attributeValue(node, "kernelMatrix") orelse "", count);
        if (kernel[1] != count) return false;
        extra.tables[0] = kernel;
        var sum: f32 = 0;
        for (b.store.numbers.items()[kernel[0]..][0..count]) |weight| sum += weight;
        sum = @round(sum * 1_000_000) / 1_000_000;
        if (sum == 0) sum = 1;
        // A divisor of 0 is the default, as Chrome 159 takes it (1.76).
        var divisor = numberOf(node, "divisor", sum);
        if (divisor == 0) divisor = sum;
        var target: [2]i32 = undefined;
        for ([2][]const u8{ "targetX", "targetY" }, 0..) |name, axis| {
            const default: f32 = @floor(@as(f32, @floatFromInt(order[axis])) / 2);
            const read = @trunc(numberOf(node, name, default));
            if (!(read >= 0) or read >= @as(f32, @floatFromInt(order[axis]))) return false;
            target[axis] = @intFromFloat(read);
        }
        const edge = word(node, "edgeMode");
        p.as = .{ .convolve = .{
            .order_x = @intCast(order[0]),
            .order_y = @intCast(order[1]),
            .divisor = divisor,
            .bias = numberOf(node, "bias", 0),
            .target_x = target[0],
            .target_y = target[1],
            .edge = if (mem.eql(u8, edge, "none")) vector.EDGE_NONE else if (mem.eql(u8, edge, "wrap")) vector.EDGE_WRAP else vector.EDGE_DUPLICATE,
            .preserve_alpha = @intFromBool(mem.eql(u8, word(node, "preserveAlpha"), "true")),
        } };
        return true;
    }
};

fn unite(one: ?Rect, other: Rect) Rect {
    const a = one orelse return other;
    const x0 = @min(a[0], other[0]);
    const y0 = @min(a[1], other[1]);
    const x1 = @max(a[0] + a[2], other[0] + other[2]);
    const y1 = @max(a[1] + a[3], other[1] + other[3]);
    return .{ x0, y0, x1 - x0, y1 - y0 };
}

fn channelOf(text: []const u8) u32 {
    if (mem.eql(u8, text, "R")) return vector.CHANNEL_R;
    if (mem.eql(u8, text, "G")) return vector.CHANNEL_G;
    if (mem.eql(u8, text, "B")) return vector.CHANNEL_B;
    return vector.CHANNEL_A;
}

/// A blend mode by its CSS name (`feBlend`'s `mode`); null for none
/// known.
fn blendMode(text: []const u8) ?u32 {
    const modes = [_]struct { name: []const u8, mode: u32 }{
        .{ .name = "normal", .mode = vector.BLEND_NORMAL },
        .{ .name = "multiply", .mode = vector.BLEND_MULTIPLY },
        .{ .name = "screen", .mode = vector.BLEND_SCREEN },
        .{ .name = "overlay", .mode = vector.BLEND_OVERLAY },
        .{ .name = "darken", .mode = vector.BLEND_DARKEN },
        .{ .name = "lighten", .mode = vector.BLEND_LIGHTEN },
        .{ .name = "color-dodge", .mode = vector.BLEND_COLOUR_DODGE },
        .{ .name = "color-burn", .mode = vector.BLEND_COLOUR_BURN },
        .{ .name = "hard-light", .mode = vector.BLEND_HARD_LIGHT },
        .{ .name = "soft-light", .mode = vector.BLEND_SOFT_LIGHT },
        .{ .name = "difference", .mode = vector.BLEND_DIFFERENCE },
        .{ .name = "exclusion", .mode = vector.BLEND_EXCLUSION },
        .{ .name = "hue", .mode = vector.BLEND_HUE },
        .{ .name = "saturation", .mode = vector.BLEND_SATURATION },
        .{ .name = "color", .mode = vector.BLEND_COLOUR },
        .{ .name = "luminosity", .mode = vector.BLEND_LUMINOSITY },
        .{ .name = "plus-lighter", .mode = vector.BLEND_PLUS_LIGHTER },
    };
    for (modes) |known| {
        if (mem.eql(u8, text, known.name)) return known.mode;
    }
    return null;
}

/// `feColorMatrix type="saturate"`'s matrix, as svg.datatype has it.
fn saturation(s: f32) [20]f32 {
    return .{
        0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0,
        0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0,
        0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s, 0, 0,
        0,                 0,                 0,                 1, 0,
    };
}

/// `type="hueRotate"`'s, the angle in degrees.
fn hueRotation(degrees: f32) [20]f32 {
    const r = degrees * std.math.pi / 180;
    const c = @cos(r);
    const s = @sin(r);
    return .{
        0.213 + c * 0.787 - s * 0.213, 0.715 - c * 0.715 - s * 0.715, 0.072 - c * 0.072 + s * 0.928, 0, 0,
        0.213 - c * 0.213 + s * 0.143, 0.715 + c * 0.285 + s * 0.140, 0.072 - c * 0.072 - s * 0.283, 0, 0,
        0.213 - c * 0.213 - s * 0.787, 0.715 - c * 0.715 + s * 0.715, 0.072 + c * 0.928 + s * 0.072, 0, 0,
        0,                             0,                             0,                             1, 0,
    };
}

const luminance_to_alpha = [20]f32{
    0,      0,      0,      0, 0,
    0,      0,      0,      0, 0,
    0,      0,      0,      0, 0,
    0.2125, 0.7154, 0.0721, 0, 0,
};

/// A colour attribute of an element not styled: `#rgb`, `#rrggbb`,
/// `rgb()` of numbers, `currentColor` (`current`), or one of the
/// commonest names; null for another.
fn colourOf(text: []const u8, current: u32) ?u32 {
    const t = mem.trim(u8, text, space_characters);
    if (std.ascii.eqlIgnoreCase(t, "currentColor")) return current;
    if (t.len > 0 and t[0] == '#') {
        const hex = t[1..];
        if (hex.len == 3) {
            var v: u32 = 0xFF000000;
            for (hex, 0..) |c, i| {
                const d = std.fmt.charToDigit(c, 16) catch return null;
                v |= @as(u32, d * 17) << @intCast(16 - 8 * i);
            }
            return v;
        }
        if (hex.len == 6) return 0xFF000000 | (std.fmt.parseInt(u32, hex, 16) catch return null);
        return null;
    }
    if (std.ascii.startsWithIgnoreCase(t, "rgb(") and t[t.len - 1] == ')') {
        var list: [3]f32 = undefined;
        const n = Builder.listOf(t[4 .. t.len - 1], &list) orelse return null;
        if (n != 3) return null;
        var v: u32 = 0xFF000000;
        for (list, 0..) |c, i| v |= @as(u32, @intFromFloat(std.math.clamp(@round(c), 0, 255))) << @intCast(16 - 8 * i);
        return v;
    }
    const names = [_]struct { name: []const u8, argb: u32 }{
        .{ .name = "black", .argb = 0xFF000000 },   .{ .name = "white", .argb = 0xFFFFFFFF },
        .{ .name = "red", .argb = 0xFFFF0000 },     .{ .name = "green", .argb = 0xFF008000 },
        .{ .name = "blue", .argb = 0xFF0000FF },    .{ .name = "yellow", .argb = 0xFFFFFF00 },
        .{ .name = "lime", .argb = 0xFF00FF00 },    .{ .name = "aqua", .argb = 0xFF00FFFF },
        .{ .name = "cyan", .argb = 0xFF00FFFF },    .{ .name = "magenta", .argb = 0xFFFF00FF },
        .{ .name = "fuchsia", .argb = 0xFFFF00FF }, .{ .name = "gray", .argb = 0xFF808080 },
        .{ .name = "grey", .argb = 0xFF808080 },    .{ .name = "silver", .argb = 0xFFC0C0C0 },
        .{ .name = "maroon", .argb = 0xFF800000 },  .{ .name = "navy", .argb = 0xFF000080 },
        .{ .name = "olive", .argb = 0xFF808000 },   .{ .name = "purple", .argb = 0xFF800080 },
        .{ .name = "teal", .argb = 0xFF008080 },    .{ .name = "orange", .argb = 0xFFFFA500 },
        .{ .name = "transparent", .argb = 0 },
    };
    for (names) |one| {
        if (std.ascii.eqlIgnoreCase(t, one.name)) return one.argb;
    }
    return null;
}

/// The element of the page from `top` whose id is `id`, in the page's
/// order, the tree walked; null where there is none.
pub fn byId(top: *const Node, id: []const u8) ?*const Node {
    var at: ?*const Node = top;
    while (at) |n| : (at = following(top, n)) {
        if (n.kind == tree.ELEMENT) {
            if (tree.attributeValue(n, "id")) |v| {
                if (mem.eql(u8, v, id)) return n;
            }
        }
    }
    return null;
}
