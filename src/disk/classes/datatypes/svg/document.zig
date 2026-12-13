// SPDX-License-Identifier: MIT
//! An SVG file's elements as a tree, in one block of the caller's.
//!
//! The file is read twice: once to count its elements, attributes and
//! ids (`count`), and once, into a block of the size that gives
//! (`bytesFor`), to build them (`build`). Nothing is copied: an element
//! knows its kind, where it is in the tree, and its attributes, whose
//! names are known by number and whose values are slices of the file -
//! their references undone in place, so the file is the caller's to
//! keep as long as the document.
//!
//! An element in a namespace other than SVG's - `inkscape:`,
//! `sodipodi:`, `rdf:` and the rest - is an element of no kind, which is
//! never drawn and nor is anything in it; one of SVG's this reader has
//! no use for - `title`, a name SVG does not have - is never drawn
//! either, but is an element of SVG's (`#unknown`, since 1.19), which a
//! `switch` may choose, as are the animation elements (`#animation`).
//! Since 1.7 a name's namespace
//! is the one its prefix is bound to by the `xmlns` attributes of the
//! elements it is in (`Namespaces`): `s:rect` is a `rect` where `s` is
//! bound to SVG's, and a `rect` is none where the default namespace is
//! another. A prefix bound nowhere is taken at its word - `svg:` is
//! SVG's, `xlink:` XLink's - and so is a name without one in a file that
//! binds no default. Of an attribute's names both `href` and XLink's
//! `href` are known - an element with both is `href`'s - and one in
//! another namespace is not.
//!
//! **A `foreignObject`** (since 1.18) is an element of its kind, what it
//! holds - HTML, MathML - of none; `count` says whether one in the tree
//! that is drawn holds anything (`Counts.foreign`): the file is then
//! one html.library lays out and draws, where it is there.
//!
//! **A `style` element's text** - its CSS, a CDATA section's as it is,
//! the rest with its references undone - is kept as attributes of it
//! named `text`, one for each piece between tags, in the order they
//! come (since 1.2): an attribute of no other element has that name.
//!
//! **A `text` element's characters** (since 1.3) are nodes of their own
//! among its children and its `tspan`s', a node of the kind `#text` for
//! each piece between tags, holding it - decoded, or a CDATA section's as
//! it is - as its one attribute, `#text`. They are in the tree where
//! they are in the file, so a `tspan` is between the pieces before and
//! after it.
//!
//! **A file that is not well formed** is read as far as it is: closing
//! tags close the element open, whatever they name, and the file's end
//! closes them all. Its first element has to be `svg`.

const std = @import("std");
const Hook = @import("sdk").utility.Hook;
const xml = @import("xml.zig");

/// What an element is, as far as drawing goes.
pub const Tag = enum(u8) {
    other,
    svg,
    g,
    a,
    @"switch",
    defs,
    symbol,
    use,
    path,
    rect,
    circle,
    ellipse,
    line,
    polyline,
    polygon,
    linearGradient,
    radialGradient,
    stop,
    clipPath,
    mask,
    pattern,
    marker,
    image,
    text,
    style,
    filter,
    // Since 1.3.
    tspan,
    textPath,
    /// Since 1.7.
    tref,
    feGaussianBlur,
    feFlood,
    feBlend,
    /// A filter primitive of any other kind.
    feOther,
    // Since 1.7: every filter primitive, and what goes inside them.
    feColorMatrix,
    feComponentTransfer,
    feComposite,
    feConvolveMatrix,
    feDiffuseLighting,
    feDisplacementMap,
    feDropShadow,
    feImage,
    feMerge,
    feMergeNode,
    feMorphology,
    feOffset,
    feSpecularLighting,
    feTile,
    feTurbulence,
    feFuncR,
    feFuncG,
    feFuncB,
    feFuncA,
    feDistantLight,
    fePointLight,
    feSpotLight,
    /// An ICC profile the colours of `icc-color` are given in (since 1.7).
    @"color-profile",
    /// A piece of a `text` element's characters, not an element.
    @"#text",
    /// A box of another document's content - HTML, MathML - laid out by
    /// html.library (since 1.18): a `switch`'s choice, drawing nothing by
    /// itself; what it holds is of other namespaces, of no kind.
    foreignObject,
    /// An element of SVG's this reader draws nothing of, nor of what it
    /// holds - `title`, `desc`, `metadata`, `script`, `view`, `mpath`, a
    /// name SVG has none of - (since 1.19; before, one of no kind): a
    /// `switch`'s choice all the same, as Chrome chooses one.
    @"#unknown",
    /// An animation element - `animate`, `set`, `animateMotion`,
    /// `animateTransform` - (since 1.19), not run: the picture is still.
    /// A `switch`'s choice where its conditions hold.
    @"#animation",
};

/// The attributes and properties read, by number.
pub const Name = enum(u8) {
    other,
    id,
    href,
    style,
    transform,
    d,
    x,
    y,
    width,
    height,
    rx,
    ry,
    cx,
    cy,
    r,
    fx,
    fy,
    fr,
    x1,
    y1,
    x2,
    y2,
    points,
    viewBox,
    preserveAspectRatio,
    offset,
    gradientUnits,
    gradientTransform,
    spreadMethod,
    fill,
    @"fill-opacity",
    @"fill-rule",
    stroke,
    @"stroke-width",
    @"stroke-opacity",
    @"stroke-linecap",
    @"stroke-linejoin",
    @"stroke-miterlimit",
    @"stroke-dasharray",
    @"stroke-dashoffset",
    opacity,
    color,
    display,
    visibility,
    @"stop-color",
    @"stop-opacity",
    filter,
    @"clip-path",
    mask,
    // Since 1.2.
    class,
    @"clip-rule",
    clipPathUnits,
    maskUnits,
    maskContentUnits,
    @"mask-type",
    overflow,
    /// A `style` element's text, or a piece of a `text` element's: not an
    /// attribute.
    @"#text",
    // Since 1.3.
    font,
    @"font-family",
    @"font-size",
    @"font-weight",
    @"font-style",
    @"text-anchor",
    @"letter-spacing",
    @"word-spacing",
    @"text-decoration",
    @"white-space",
    @"xml:space",
    /// The root's colour under what it draws (since 1.7).
    @"background-color",
    /// `xlink:href`, which `get(.href)` answers for when there is no
    /// `href` (since 1.7).
    @"xlink:href",
    /// The language a text is in (`xml:lang`, or `lang`): since 1.6.
    lang,
    dx,
    dy,
    filterUnits,
    primitiveUnits,
    stdDeviation,
    in,
    in2,
    result,
    mode,
    @"flood-opacity",
    @"paint-order",
    // Since 1.7: filters' attributes and properties.
    type,
    values,
    tableValues,
    slope,
    intercept,
    amplitude,
    exponent,
    k1,
    k2,
    k3,
    k4,
    operator,
    order,
    kernelMatrix,
    divisor,
    bias,
    targetX,
    targetY,
    edgeMode,
    preserveAlpha,
    surfaceScale,
    diffuseConstant,
    specularConstant,
    specularExponent,
    @"lighting-color",
    azimuth,
    elevation,
    z,
    pointsAtX,
    pointsAtY,
    pointsAtZ,
    limitingConeAngle,
    scale,
    xChannelSelector,
    yChannelSelector,
    baseFrequency,
    numOctaves,
    seed,
    stitchTiles,
    radius,
    @"flood-color",
    @"color-interpolation-filters",
    // Painting and compositing.
    @"color-interpolation",
    @"mix-blend-mode",
    isolation,
    @"image-rendering",
    @"shape-rendering",
    @"transform-origin",
    // Markers.
    marker,
    @"marker-start",
    @"marker-mid",
    @"marker-end",
    markerWidth,
    markerHeight,
    markerUnits,
    refX,
    refY,
    orient,
    // Patterns.
    patternUnits,
    patternContentUnits,
    patternTransform,
    // Text.
    rotate,
    textLength,
    lengthAdjust,
    startOffset,
    method,
    spacing,
    side,
    path,
    @"dominant-baseline",
    @"alignment-baseline",
    @"baseline-shift",
    @"writing-mode",
    @"text-rendering",
    @"font-variant",
    @"font-stretch",
    @"font-variation-settings",
    @"font-optical-sizing",
    @"font-kerning",
    kerning,
    direction,
    @"unicode-bidi",
    @"text-orientation",
    @"glyph-orientation-vertical",
    /// Conditions an element is drawn on (since 1.7).
    requiredExtensions,
    systemLanguage,
    /// A `color-profile`'s name, and how its colours are taken to the
    /// screen's (since 1.7).
    name,
    @"rendering-intent",
    /// The media a `style` element's sheet is for (since 1.9).
    media,
};

pub const none: u32 = std.math.maxInt(u32);

pub const Node = struct {
    tag: Tag,
    parent: u32,
    first_child: u32 = none,
    next: u32 = none,
    /// Its attributes: `attributes[first_attribute..][0..attribute_count]`.
    first_attribute: u32,
    attribute_count: u32,
};

pub const Attribute = struct {
    name: Name,
    value: []const u8,
};

/// An id and the element that has it, sorted by the id.
pub const Id = struct {
    value: []const u8,
    node: u32,
};

pub const Counts = struct {
    nodes: u32 = 0,
    attributes: u32 = 0,
    ids: u32 = 0,
    /// A `foreignObject` in the tree that is drawn holds something - an
    /// element, or text that is not all blanks - (since 1.18): the file
    /// is one html.library draws, where it is there (`Foreign`).
    foreign: bool = false,
};

pub const Document = struct {
    nodes: []Node,
    attributes: []Attribute,
    ids: []Id,
    /// The sort it was built with, which the documents it draws are
    /// built with too.
    sorter: Sorter,

    pub fn attributesOf(doc: *const Document, node: u32) []const Attribute {
        const n = doc.nodes[node];
        return doc.attributes[n.first_attribute..][0..n.attribute_count];
    }

    /// The value of an element's attribute, or null.
    pub fn get(doc: *const Document, node: u32, name: Name) ?[]const u8 {
        for (doc.attributesOf(node)) |a| if (a.name == name) return a.value;
        if (name == .href) return doc.get(node, .@"xlink:href");
        return null;
    }

    /// The element with this id, the first of them when there are two.
    pub fn byId(doc: *const Document, id: []const u8) ?u32 {
        var low: usize = 0;
        var high: usize = doc.ids.len;
        while (low < high) {
            const mid = (low + high) / 2;
            switch (std.mem.order(u8, doc.ids[mid].value, id)) {
                .lt => low = mid + 1,
                .gt => high = mid,
                .eq => {
                    var first = mid;
                    while (first > 0 and std.mem.eql(u8, doc.ids[first - 1].value, id)) first -= 1;
                    return doc.ids[first].node;
                },
            }
        }
        return null;
    }

    /// The element an `href` names, `#id` within the file; null for any
    /// other, which this reader never goes to.
    pub fn byHref(doc: *const Document, href: []const u8) ?u32 {
        const trimmed = std.mem.trim(u8, href, " \t\r\n");
        if (trimmed.len < 2 or trimmed[0] != '#') return null;
        return doc.byId(trimmed[1..]);
    }
};

/// How much there is of it; null when it is not XML whose first element
/// is `svg`.
pub fn count(text: []u8) ?Counts {
    var counts = Counts{};
    var in_style = false;
    var texts = Texts{};
    var foreign = Foreign{};
    var r = xml.Reader{ .text = text };
    var spaces = Namespaces{};
    while (r.next() catch return null) |event| switch (event) {
        .open => |open| {
            spaces.open(open.attributes);
            defer if (open.empty) spaces.close();
            const tag = spaces.elementTag(open.name);
            if (counts.nodes == 0 and tag != .svg) return null;
            counts.nodes += 1;
            if (counts.nodes == none) return null;
            var attributes = xml.Attributes{ .text = open.attributes };
            while (attributes.next() catch return null) |a| {
                const name = spaces.attributeName(a.name);
                if (name == .other) continue;
                counts.attributes += 1;
                if (name == .id) counts.ids += 1;
            }
            in_style = !open.empty and tag == .style;
            texts.open(tag, open.empty);
            foreign.open(tag, open.empty);
        },
        .close => {
            in_style = false;
            texts.close();
            foreign.close();
            spaces.close();
        },
        .text => |piece| {
            foreign.text(piece);
            if (in_style) {
                counts.attributes += 1;
            } else if (texts.inside()) {
                counts.nodes += 1;
                counts.attributes += 1;
                if (counts.nodes == none) return null;
            }
        },
    };
    if (counts.nodes == 0) return null;
    counts.foreign = foreign.holds;
    return counts;
}

/// Whether the reader is in a `foreignObject` of the tree that is drawn
/// (since 1.18) - inside the root through `svg`, `g`, `a` and `switch`
/// alone, as Chrome renders one: not in `defs`, a `symbol`, a `pattern`,
/// a `mask`, a `clipPath`, a `marker`, a `text`, a shape, nor an
/// element of another namespace -, and whether one such holds anything:
/// an element, or text that is not all blanks. Conditions and `display`
/// are not looked at: html.library, which draws the file, decides them.
const Foreign = struct {
    depth: u32 = 0,
    /// How deep the first element the tree drawn does not go into starts.
    hidden_at: u32 = none,
    /// How deep the drawn `foreignObject` the reader is in starts.
    at: u32 = none,
    holds: bool = false,

    fn open(f: *Foreign, tag: Tag, empty: bool) void {
        if (f.at != none) {
            f.holds = true;
            if (!empty) f.depth += 1;
            return;
        }
        if (empty) return;
        f.depth += 1;
        if (f.hidden_at != none) return;
        switch (tag) {
            .svg, .g, .a, .@"switch" => {},
            .foreignObject => f.at = f.depth,
            else => f.hidden_at = f.depth,
        }
    }

    fn close(f: *Foreign) void {
        if (f.depth == f.at) f.at = none;
        if (f.depth == f.hidden_at) f.hidden_at = none;
        f.depth -|= 1;
    }

    fn text(f: *Foreign, piece: []const u8) void {
        if (f.at == none) return;
        for (piece) |c| {
            if (!xml.isSpace(c)) f.holds = true;
        }
    }
};

/// Whether the reader is inside a `text` element: how deep it is in the
/// tree, and how deep the `text` element it is in starts.
const Texts = struct {
    depth: u32 = 0,
    text_at: u32 = none,

    fn open(t: *Texts, tag: Tag, empty: bool) void {
        if (empty) return;
        t.depth += 1;
        if (tag == .text and t.text_at == none) t.text_at = t.depth;
    }

    fn close(t: *Texts) void {
        if (t.depth == t.text_at) t.text_at = none;
        t.depth -|= 1;
    }

    fn inside(t: *const Texts) bool {
        return t.text_at != none;
    }
};

/// The bytes a document of these counts takes.
pub fn bytesFor(counts: Counts) usize {
    return @as(usize, counts.nodes) * @sizeOf(Node) +
        @as(usize, counts.attributes) * @sizeOf(Attribute) +
        @as(usize, counts.ids) * @sizeOf(Id);
}

/// How `build` puts the ids in order, as utility.library's SortArray
/// takes it: the `length` elements of `size` bytes at `array` in place,
/// `hook` called with one element as its object and another as its
/// message and answering - read as an `isize` - below 0 when the object
/// goes before the message. The datatype's is SortArray, a heap sort that
/// takes no memory and little stack.
pub const Sorter = struct {
    context: ?*anyopaque = null,
    sortFn: *const fn (context: ?*anyopaque, array: [*]u8, length: usize, size: usize, hook: *Hook) void,
};

/// SortArray's heap sort written again, for the host, where there is no
/// utility.library to call: svgcompare's, and the tests'.
pub const host_sorter = Sorter{ .sortFn = hostSort };

fn hostSort(context: ?*anyopaque, array: [*]u8, length: usize, size: usize, hook: *Hook) void {
    _ = context;
    const Heap = struct {
        array: [*]u8,
        size: usize,
        hook: *Hook,

        fn before(h: @This(), a: usize, b: usize) bool {
            const answer: isize = @bitCast(h.hook.entry.?(h.hook, h.array + a * h.size, h.array + b * h.size));
            return answer < 0;
        }

        fn swap(h: @This(), a: usize, b: usize) void {
            for (h.array[a * h.size ..][0..h.size], h.array[b * h.size ..][0..h.size]) |*x, *y| std.mem.swap(u8, x, y);
        }

        /// The element at `root` moved down the heap below `end` until
        /// neither of its children goes after it.
        fn siftDown(h: @This(), root: usize, end: usize) void {
            var parent = root;
            while (true) {
                var child = parent * 2 + 1;
                if (child >= end) return;
                if (child + 1 < end and h.before(child, child + 1)) child += 1;
                if (!h.before(parent, child)) return;
                h.swap(parent, child);
                parent = child;
            }
        }
    };
    if (length < 2 or size == 0) return;
    const heap = Heap{ .array = array, .size = size, .hook = hook };
    var first = length / 2;
    while (first > 0) {
        first -= 1;
        heap.siftDown(first, length);
    }
    var end = length;
    while (end > 1) {
        end -= 1;
        heap.swap(0, end);
        heap.siftDown(0, end);
    }
}

/// The document built in `block`, `bytesFor(counts)` long, from the same
/// text `count` counted, its ids put in order by `sorter`. References in
/// the values are undone in the text.
pub fn build(text: []u8, counts: Counts, block: []align(8) u8, sorter: Sorter) Document {
    const node_bytes = @as(usize, counts.nodes) * @sizeOf(Node);
    const attribute_bytes = @as(usize, counts.attributes) * @sizeOf(Attribute);
    const nodes: []Node = @as([*]Node, @ptrCast(@alignCast(block.ptr)))[0..counts.nodes];
    const attributes: []Attribute = @as([*]Attribute, @ptrCast(@alignCast(block.ptr + node_bytes)))[0..counts.attributes];
    const ids: []Id = @as([*]Id, @ptrCast(@alignCast(block.ptr + node_bytes + attribute_bytes)))[0..counts.ids];
    var doc = Document{ .nodes = nodes, .attributes = attributes, .ids = ids, .sorter = sorter };

    var n: u32 = 0;
    var a: u32 = 0;
    var i: u32 = 0;
    // The element open, and the last child of each open one.
    var open_node: u32 = none;
    var last_child: u32 = none;
    // A `style` element open, its text to be kept: right after its
    // attributes, nothing between.
    var in_style = false;
    var texts = Texts{};
    var r = xml.Reader{ .text = text };
    var spaces = Namespaces{};
    while (r.next() catch null) |event| switch (event) {
        .open => |open| {
            if (n == counts.nodes) break;
            spaces.open(open.attributes);
            defer if (open.empty) spaces.close();
            const node = n;
            n += 1;
            nodes[node] = .{ .tag = spaces.elementTag(open.name), .parent = open_node, .first_attribute = a, .attribute_count = 0 };
            var list = xml.Attributes{ .text = open.attributes };
            while (list.next() catch null) |attribute| {
                const name = spaces.attributeName(attribute.name);
                if (name == .other or a == counts.attributes) continue;
                const value = xml.decode(attribute.value);
                attributes[a] = .{ .name = name, .value = value };
                a += 1;
                nodes[node].attribute_count += 1;
                if (name == .id and i < counts.ids) {
                    ids[i] = .{ .value = std.mem.trim(u8, value, " \t\r\n"), .node = node };
                    i += 1;
                }
            }
            // Linked in after the last child of the element it is in.
            if (open_node != none) {
                if (last_child == none) nodes[open_node].first_child = node else nodes[last_child].next = node;
            }
            if (open.empty) {
                last_child = node;
            } else {
                open_node = node;
                last_child = none;
            }
            in_style = !open.empty and nodes[node].tag == .style;
            texts.open(nodes[node].tag, open.empty);
            if (open_node == none) break; // the root closed itself
        },
        .close => {
            in_style = false;
            texts.close();
            spaces.close();
            if (open_node == none) break;
            last_child = open_node;
            open_node = nodes[open_node].parent;
            if (open_node == none) break; // past the root: the rest is not the picture's
        },
        .text => |piece| if (in_style and a < counts.attributes) {
            attributes[a] = .{ .name = .@"#text", .value = textOf(text, piece) };
            a += 1;
            nodes[open_node].attribute_count += 1;
        } else if (texts.inside() and open_node != none and n < counts.nodes and a < counts.attributes) {
            // A piece of a text's characters: a node of its own, after
            // the last child.
            const node = n;
            n += 1;
            nodes[node] = .{ .tag = .@"#text", .parent = open_node, .first_attribute = a, .attribute_count = 1 };
            attributes[a] = .{ .name = .@"#text", .value = textOf(text, piece) };
            a += 1;
            if (last_child == none) nodes[open_node].first_child = node else nodes[last_child].next = node;
            last_child = node;
        },
    };
    doc.nodes = nodes[0..n];
    doc.attributes = attributes[0..a];
    doc.ids = ids[0..i];
    sortIds(doc.ids, sorter);
    return doc;
}

/// The ids by their values, and those of the same value by where their
/// elements are: each has a place of its own, so the sort need not keep
/// alike ones in their order.
fn sortIds(ids: []Id, sorter: Sorter) void {
    if (ids.len < 2) return;
    const Compare = struct {
        fn compare(_: *Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
            const x: *const Id = @ptrCast(@alignCast(object.?));
            const y: *const Id = @ptrCast(@alignCast(message.?));
            const answer: isize = if (idBefore(x, y)) -1 else 0;
            return @bitCast(answer);
        }
    };
    var hook: Hook = .{ .entry = Compare.compare };
    sorter.sortFn(sorter.context, @ptrCast(ids.ptr), ids.len, @sizeOf(Id), &hook);
}

/// A piece of text between tags: a CDATA section's as it is - it starts
/// after the `[` that opens it, where any other starts after a `>` - and
/// any other with its references undone.
fn textOf(text: []u8, piece: []u8) []const u8 {
    const at = @intFromPtr(piece.ptr) - @intFromPtr(text.ptr);
    const cdata = at > 0 and text[at - 1] == '[';
    return if (cdata) piece else xml.decode(piece);
}

fn idBefore(x: *const Id, y: *const Id) bool {
    return switch (std.mem.order(u8, x.value, y.value)) {
        .lt => true,
        .gt => false,
        .eq => x.node < y.node,
    };
}

/// SVG's namespace and XLink's.
pub const svg_namespace = "http://www.w3.org/2000/svg";
pub const xlink_namespace = "http://www.w3.org/1999/xlink";

/// The namespaces bound where the reader is: each `xmlns` and
/// `xmlns:prefix` of the elements open, the innermost last. Past
/// `max_bindings` a binding is not kept, and its prefix is taken at its
/// word.
const Namespaces = struct {
    const max_bindings = 32;
    const Binding = struct { prefix: []const u8, uri: []const u8, depth: u32 };
    bindings: [max_bindings]Binding = undefined,
    count: u32 = 0,
    depth: u32 = 0,

    /// An element opened: the namespaces its attributes bind, bound.
    fn open(ns: *Namespaces, attributes: []u8) void {
        ns.depth += 1;
        var list = xml.Attributes{ .text = attributes };
        while (list.next() catch null) |attribute| {
            const prefix = if (std.mem.eql(u8, attribute.name, "xmlns"))
                ""
            else if (std.mem.startsWith(u8, attribute.name, "xmlns:"))
                attribute.name[6..]
            else
                continue;
            if (ns.count == max_bindings) continue;
            ns.bindings[ns.count] = .{ .prefix = prefix, .uri = std.mem.trim(u8, attribute.value, " \t\r\n"), .depth = ns.depth };
            ns.count += 1;
        }
    }

    /// The element closed: what it bound, unbound.
    fn close(ns: *Namespaces) void {
        while (ns.count > 0 and ns.bindings[ns.count - 1].depth == ns.depth) ns.count -= 1;
        ns.depth -|= 1;
    }

    /// The namespace a prefix is bound to, "" the default's; null for
    /// one bound nowhere.
    fn uriOf(ns: *const Namespaces, prefix: []const u8) ?[]const u8 {
        var index = ns.count;
        while (index > 0) {
            index -= 1;
            if (std.mem.eql(u8, ns.bindings[index].prefix, prefix)) return ns.bindings[index].uri;
        }
        return null;
    }

    /// An element's kind by its name, in the namespace it is in.
    fn elementTag(ns: *const Namespaces, full: []const u8) Tag {
        const colon = std.mem.indexOfScalar(u8, full, ':');
        const prefix = if (colon) |at| full[0..at] else "";
        const local = if (colon) |at| full[at + 1 ..] else full;
        const uri = ns.uriOf(prefix) orelse
            (if (prefix.len == 0 or std.mem.eql(u8, prefix, "svg")) svg_namespace else return .other);
        if (!std.mem.eql(u8, uri, svg_namespace)) return .other;
        return tagOf(local);
    }

    /// An attribute's name: one of no prefix as it is, `xml:`'s, and
    /// XLink's `href`; any other in a namespace is none.
    fn attributeName(ns: *const Namespaces, full: []const u8) Name {
        const colon = std.mem.indexOfScalar(u8, full, ':') orelse return nameOf(full);
        const prefix = full[0..colon];
        if (std.mem.eql(u8, prefix, "xml")) return nameOf(full);
        const uri = ns.uriOf(prefix) orelse
            (if (std.mem.eql(u8, prefix, "xlink")) xlink_namespace else return .other);
        if (std.mem.eql(u8, uri, xlink_namespace) and std.mem.eql(u8, full[colon + 1 ..], "href")) return .@"xlink:href";
        return .other;
    }
};

/// An element's kind by its name, `svg:` before it or not.
pub fn tagOf(full: []const u8) Tag {
    const name = if (std.mem.startsWith(u8, full, "svg:")) full[4..] else full;
    if (std.mem.indexOfScalar(u8, name, ':') != null) return .other;
    // `#text` and the other kinds of `#` are no element's.
    if (name.len == 0 or name[0] == '#') return .other;
    if (std.meta.stringToEnum(Tag, name)) |tag| return if (tag == .other) .@"#unknown" else tag;
    // A filter primitive this reader does not make.
    if (name.len > 2 and name[0] == 'f' and name[1] == 'e' and std.ascii.isUpper(name[2])) return .feOther;
    for ([_][]const u8{ "animate", "set", "animateMotion", "animateTransform" }) |one| {
        if (std.mem.eql(u8, name, one)) return .@"#animation";
    }
    return .@"#unknown";
}

/// An attribute's or a property's name by number.
pub fn nameOf(full: []const u8) Name {
    if (std.mem.eql(u8, full, "xlink:href")) return .@"xlink:href";
    if (std.mem.eql(u8, full, "xml:space")) return .@"xml:space";
    if (std.mem.eql(u8, full, "xml:lang")) return .lang;
    if (std.mem.indexOfScalar(u8, full, ':') != null) return .other;
    return std.meta.stringToEnum(Name, full) orelse .other;
}

/// Whether the first element of a text is `svg`: past a byte order
/// mark, spaces, the declaration, comments, processing instructions and
/// a DOCTYPE. Only the start of the element is looked at, so a text cut
/// off inside it still says.
pub fn startsSvg(text: []const u8) bool {
    var i: usize = 0;
    if (text.len >= 3 and text[0] == 0xEF and text[1] == 0xBB and text[2] == 0xBF) i = 3;
    while (i < text.len) {
        const c = text[i];
        if (xml.isSpace(c)) {
            i += 1;
            continue;
        }
        if (c != '<') return false;
        const rest = text[i..];
        if (startsWith(rest, "<!--")) {
            i = after(text, i + 4, "-->") orelse return false;
        } else if (startsWith(rest, "<?")) {
            i = after(text, i + 2, "?>") orelse return false;
        } else if (startsWith(rest, "<!")) {
            i = afterDeclaration(text, i + 2) orelse return false;
        } else {
            const name = if (startsWith(rest, "<svg:svg")) "<svg:svg" else "<svg";
            if (!startsWith(rest, name) or rest.len == name.len) return false;
            const next = rest[name.len];
            return xml.isSpace(next) or next == '>' or next == '/';
        }
    }
    return false;
}

fn startsWith(text: []const u8, prefix: []const u8) bool {
    return text.len >= prefix.len and xml.eql(text[0..prefix.len], prefix);
}

fn after(text: []const u8, from: usize, end: []const u8) ?usize {
    var i = from;
    while (i + end.len <= text.len) : (i += 1) {
        if (startsWith(text[i..], end)) return i + end.len;
    }
    return null;
}

fn afterDeclaration(text: []const u8, from: usize) ?usize {
    var depth: u32 = 0;
    var quote: u8 = 0;
    var i = from;
    while (i < text.len) : (i += 1) {
        const c = text[i];
        if (quote != 0) {
            if (c == quote) quote = 0;
        } else switch (c) {
            '"', '\'' => quote = c,
            '[' => depth += 1,
            ']' => depth -|= 1,
            '>' => if (depth == 0) return i + 1,
            else => {},
        }
    }
    return null;
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;

fn parse(text: []u8, block: []align(8) u8) !Document {
    const counts = count(text) orelse return error.NotSvg;
    if (bytesFor(counts) > block.len) return error.TooBig;
    return build(text, counts, block[0..bytesFor(counts)], host_sorter);
}

test "a tree of elements, namespaced ones of no kind, ids looked up" {
    var text =
        \\<?xml version="1.0"?>
        \\<svg xmlns="http://www.w3.org/2000/svg" width="48" inkscape:version="0.46">
        \\  <defs><linearGradient id="b" xlink:href="#a"/><linearGradient id="a"><stop offset="0"/></linearGradient></defs>
        \\  <sodipodi:namedview id="view"><inkscape:grid/></sodipodi:namedview>
        \\  <g id="layer1" style="fill:red"><svg:rect width="1" height="2"/><path d="M0 0" id="b"/></g>
        \\</svg>
        \\<!-- after -->
    .*;
    var block: [4096]u8 align(8) = undefined;
    const doc = try parse(&text, &block);
    try testing.expectEqual(@as(usize, 10), doc.nodes.len);
    try testing.expectEqual(Tag.svg, doc.nodes[0].tag);
    try testing.expectEqualStrings("48", doc.get(0, .width).?);
    // The defs, the view, the group: the root's three children.
    const defs = doc.nodes[0].first_child;
    try testing.expectEqual(Tag.defs, doc.nodes[defs].tag);
    const view = doc.nodes[defs].next;
    try testing.expectEqual(Tag.other, doc.nodes[view].tag);
    const group = doc.nodes[view].next;
    try testing.expectEqual(Tag.g, doc.nodes[group].tag);
    try testing.expectEqual(none, doc.nodes[group].next);
    const rect = doc.nodes[group].first_child;
    try testing.expectEqual(Tag.rect, doc.nodes[rect].tag);
    try testing.expectEqual(group, doc.nodes[rect].parent);
    try testing.expectEqualStrings("2", doc.get(rect, .height).?);
    // Two elements with the id "b": the first of them is the one.
    const b = doc.byId("b").?;
    try testing.expectEqual(Tag.linearGradient, doc.nodes[b].tag);
    try testing.expectEqualStrings("#a", doc.get(b, .href).?);
    try testing.expectEqual(doc.byId("a").?, doc.byHref("#a").?);
    try testing.expect(doc.byId("nothing") == null);
    try testing.expect(doc.byHref("other.svg#a") == null);
}

test "ids in order, those of the same value by where they are, through a sort that does not keep alike ones in theirs" {
    // Forty elements, their ids five values written round in another
    // order than theirs.
    var text: [2048]u8 = undefined;
    var at: usize = 0;
    const head = "<svg xmlns=\"http://www.w3.org/2000/svg\">";
    @memcpy(text[at..][0..head.len], head);
    at += head.len;
    const values = [_][]const u8{ "d", "b", "e", "a", "c" };
    for (0..40) |k| {
        const element = std.fmt.bufPrint(text[at..], "<g id=\"{s}\"/>", .{values[(k * 3) % values.len]}) catch unreachable;
        at += element.len;
    }
    const tail = "</svg>";
    @memcpy(text[at..][0..tail.len], tail);
    at += tail.len;
    var block: [8192]u8 align(8) = undefined;
    const doc = try parse(text[0..at], &block);
    try testing.expectEqual(@as(usize, 40), doc.ids.len);
    for (doc.ids[0 .. doc.ids.len - 1], doc.ids[1..]) |x, y| {
        try testing.expect(std.mem.order(u8, x.value, y.value) != .gt);
        if (std.mem.eql(u8, x.value, y.value)) try testing.expect(x.node < y.node);
    }
    // Each value's first element in the file is the one its id names.
    for (values) |value| {
        var first: u32 = none;
        for (doc.nodes, 0..) |_, node| {
            if (std.mem.eql(u8, doc.get(@intCast(node), .id) orelse continue, value)) {
                first = @intCast(node);
                break;
            }
        }
        try testing.expectEqual(first, doc.byId(value).?);
    }
}

test "namespaces by their bindings: a bound prefix, a default of another, XLink's href by any prefix, href first" {
    var text =
        \\<svg xmlns="http://www.w3.org/2000/svg" xmlns:k="http://www.w3.org/1999/xlink">
        \\  <s:g xmlns="http://example.org/other" xmlns:s="http://www.w3.org/2000/svg">
        \\    <s:rect/><rect/>
        \\  </s:g>
        \\  <use k:href="#a"/><use xlink:href="#b" href="#c"/>
        \\  <a xmlns:xlink="http://example.org/notxlink" xlink:href="#d"/>
        \\</svg>
    .*;
    var block: [4096]u8 align(8) = undefined;
    const doc = try parse(&text, &block);
    const group = doc.nodes[0].first_child;
    try testing.expectEqual(Tag.g, doc.nodes[group].tag);
    const inner = doc.nodes[group].first_child;
    try testing.expectEqual(Tag.rect, doc.nodes[inner].tag);
    try testing.expectEqual(Tag.other, doc.nodes[doc.nodes[inner].next].tag);
    const first_use = doc.nodes[group].next;
    try testing.expectEqualStrings("#a", doc.get(first_use, .href).?);
    const second_use = doc.nodes[first_use].next;
    try testing.expectEqualStrings("#c", doc.get(second_use, .href).?);
    const link = doc.nodes[second_use].next;
    try testing.expectEqual(Tag.a, doc.nodes[link].tag);
    try testing.expect(doc.get(link, .href) == null);
}

test "a style element's text kept as its own, CDATA as it is" {
    var text =
        \\<svg><style type="text/css">.a{fill:red} b&gt;c{}<![CDATA[ .b>.c{fill:&amp;} ]]></style><rect class="a"/></svg>
    .*;
    var block: [4096]u8 align(8) = undefined;
    const doc = try parse(&text, &block);
    const style = doc.nodes[0].first_child;
    try testing.expectEqual(Tag.style, doc.nodes[style].tag);
    const kept = doc.attributesOf(style);
    try testing.expectEqual(@as(usize, 3), kept.len);
    try testing.expectEqual(Name.type, kept[0].name);
    try testing.expectEqual(Name.@"#text", kept[1].name);
    try testing.expectEqualStrings(".a{fill:red} b>c{}", kept[1].value);
    try testing.expectEqualStrings(" .b>.c{fill:&amp;} ", kept[2].value);
    const rect = doc.nodes[style].next;
    try testing.expectEqualStrings("a", doc.get(rect, .class).?);
    try testing.expectEqual(none, doc.nodes[rect].first_child);
}

test "a text's characters as nodes among its tspans, in the order they come" {
    var text =
        \\<svg><text x="1">Hello, <tspan font-weight="bold">big</tspan> <![CDATA[w<o>rld]]> &amp; you</text><g>no</g><text/><feTile/><feFancy/></svg>
    .*;
    var block: [4096]u8 align(8) = undefined;
    const doc = try parse(&text, &block);
    const t = doc.nodes[0].first_child;
    try testing.expectEqual(Tag.text, doc.nodes[t].tag);
    const first = doc.nodes[t].first_child;
    try testing.expectEqual(Tag.@"#text", doc.nodes[first].tag);
    try testing.expectEqualStrings("Hello, ", doc.get(first, .@"#text").?);
    const span = doc.nodes[first].next;
    try testing.expectEqual(Tag.tspan, doc.nodes[span].tag);
    try testing.expectEqualStrings("big", doc.get(doc.nodes[span].first_child, .@"#text").?);
    const space = doc.nodes[span].next;
    try testing.expectEqualStrings(" ", doc.get(space, .@"#text").?);
    try testing.expectEqualStrings("w<o>rld", doc.get(doc.nodes[space].next, .@"#text").?);
    const last = doc.nodes[doc.nodes[space].next].next;
    try testing.expectEqualStrings(" & you", doc.get(last, .@"#text").?);
    try testing.expectEqual(none, doc.nodes[last].next);
    // Text outside a text element is no node; nor is an empty text's.
    const g = doc.nodes[t].next;
    try testing.expectEqual(none, doc.nodes[g].first_child);
    const empty = doc.nodes[g].next;
    try testing.expectEqual(none, doc.nodes[empty].first_child);
    const tile = doc.nodes[empty].next;
    try testing.expectEqual(Tag.feTile, doc.nodes[tile].tag);
    try testing.expectEqual(Tag.feOther, doc.nodes[doc.nodes[tile].next].tag);
    try testing.expectEqual(Tag.other, tagOf("#text"));
}

test "a foreignObject an element of its kind, what it holds of none; whether one drawn holds anything" {
    var text =
        \\<svg xmlns="http://www.w3.org/2000/svg"><g><switch><foreignObject requiredExtensions="http://www.w3.org/1999/xhtml">
        \\<div xmlns="http://www.w3.org/1999/xhtml">Hi</div></foreignObject><text>T</text></switch></g></svg>
    .*;
    var block: [4096]u8 align(8) = undefined;
    const counts = count(&text).?;
    try testing.expect(counts.foreign);
    const doc = try parse(&text, &block);
    const sw = doc.nodes[doc.nodes[0].first_child].first_child;
    try testing.expectEqual(Tag.@"switch", doc.nodes[sw].tag);
    const fo = doc.nodes[sw].first_child;
    try testing.expectEqual(Tag.foreignObject, doc.nodes[fo].tag);
    try testing.expectEqual(Tag.other, doc.nodes[doc.nodes[fo].first_child].tag);
    try testing.expectEqualStrings("http://www.w3.org/1999/xhtml", doc.get(fo, .requiredExtensions).?);
    try testing.expectEqual(Tag.foreignObject, tagOf("svg:foreignObject"));
    // Of SVG's all the same: one this reader has no use for (1.19).
    try testing.expectEqual(Tag.@"#unknown", tagOf("foreignobject"));
    try testing.expectEqual(Tag.@"#unknown", tagOf("title"));
    try testing.expectEqual(Tag.@"#unknown", tagOf("other"));
    try testing.expectEqual(Tag.@"#animation", tagOf("set"));
    try testing.expectEqual(Tag.other, tagOf("#unknown"));
    try testing.expectEqual(Tag.other, tagOf("inkscape:grid"));

    // Text that is not all blanks, straight in it, is something; blanks
    // and comments are not, nor is one empty or closed on itself.
    const cases = [_]struct { file: []const u8, holds: bool }{
        .{ .file = "<svg><foreignObject>Bare text</foreignObject></svg>", .holds = true },
        .{ .file = "<svg><a><svg><foreignObject><![CDATA[x]]></foreignObject></svg></a></svg>", .holds = true },
        .{ .file = "<svg><foreignObject> \n\t<!-- none --> </foreignObject></svg>", .holds = false },
        .{ .file = "<svg><foreignObject/><foreignObject></foreignObject><rect/></svg>", .holds = false },
        // Not in the tree that is drawn: in `defs`, a `symbol`, a
        // `pattern`, a `mask`, a `text`, a shape, another namespace's
        // element; a `foreignObject` of another namespace is none.
        .{ .file = "<svg><defs><foreignObject><p>x</p></foreignObject></defs></svg>", .holds = false },
        .{ .file = "<svg><symbol id='s'><foreignObject>x</foreignObject></symbol><use href='#s'/></svg>", .holds = false },
        .{ .file = "<svg><pattern><foreignObject>x</foreignObject></pattern><mask><foreignObject>x</foreignObject></mask></svg>", .holds = false },
        .{ .file = "<svg><text><foreignObject>x</foreignObject></text><rect><foreignObject>x</foreignObject></rect></svg>", .holds = false },
        .{ .file = "<svg xmlns:o='urn:other'><o:g><foreignObject>x</foreignObject></o:g><o:foreignObject>x</o:foreignObject></svg>", .holds = false },
        // After what is not drawn, the tree drawn again.
        .{ .file = "<svg><defs><g/></defs><g><foreignObject><b/></foreignObject></g></svg>", .holds = true },
    };
    for (cases) |case| {
        var room: [256]u8 = undefined;
        @memcpy(room[0..case.file.len], case.file);
        try testing.expectEqual(case.holds, count(room[0..case.file.len]).?.foreign);
    }
}

test "not an SVG file, and one that is cut short" {
    var html = "<html><svg/></html>".*;
    try testing.expect(count(&html) == null);
    var cut = "<svg><g><rect width='5' height='&amp;5'/><path d='M 0".*;
    var block: [1024]u8 align(8) = undefined;
    try testing.expect(count(&cut) == null);
    // Cut between tags, it is read as far as it goes.
    var short = "<svg><g><rect width='5' height='&#53;'/>".*;
    const doc = try parse(&short, &block);
    try testing.expectEqual(@as(usize, 3), doc.nodes.len);
    try testing.expectEqualStrings("5", doc.get(2, .height).?);
}

test "an SVG file known by its first element, past what may come before it" {
    try testing.expect(startsSvg("<svg/>"));
    try testing.expect(startsSvg("\xEF\xBB\xBF<?xml version='1.0'?>\n<!-- by hand -->\n" ++
        "<!DOCTYPE svg PUBLIC \"-//W3C//DTD SVG 1.1//EN\" \"x\" [ <!ENTITY ns \"a>b\"> ]>\n<svg\n width='1'"));
    try testing.expect(startsSvg("<svg:svg xmlns:svg='http://www.w3.org/2000/svg'>"));
    try testing.expect(!startsSvg("<svgx/>"));
    try testing.expect(!startsSvg("<html><svg/></html>"));
    try testing.expect(!startsSvg("{\"w\": 1}"));
    try testing.expect(!startsSvg("<!-- never ends <svg>"));
    try testing.expect(!startsSvg("<svg"));
}
