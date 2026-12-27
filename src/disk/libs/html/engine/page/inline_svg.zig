// SPDX-License-Identifier: MPL-2.0
//! An `<svg>` in a page, shown as a picture (row 8): its subtree written
//! out as an SVG file, made through the picture seam from a `data:`
//! address as an `<img>`'s SVG file is, and drawn by svg.datatype at the
//! size of its box.
//!
//! **What is written.** The elements of SVG's namespace with their
//! attributes - XLink's and XML's under their prefixes - and their text;
//! `<style>` is left out, its rules already the page's (`page.zig`), and
//! so is what a `<foreignObject>` or an element of another namespace
//! holds. Each element is styled in the page's cascade as any other,
//! its presentation attributes as hints (`hintsOf`), and given its
//! computed SVG properties as its `style` in place of its own: those it
//! inherits where they differ from its parent's - the root's from CSS's
//! initial values, so what it takes from the page reaches the picture -,
//! the others where they differ from the initial ones, and any it has an
//! attribute for - since 1.70 its `text-spacing-trim` too, inherited,
//! which svg.datatype 1.24 sets a text by as Chrome 159 does. The root keeps its `width`, `height` and `viewBox` for
//! the picture's natural size; its opacity, filter, clip and mask are its
//! box's, and are not written into the picture again. A root without a
//! `viewBox` is written without its `width` and `height` (since 1.61):
//! it is drawn a unit a pixel at whatever size its box is, as Chrome
//! draws an inline svg, where svg.datatype stretches a picture from
//! them as Chrome stretches an `<img>`'s; its natural size is then its
//! attributes' as the page reads them (`svg_space.natural`).
//!
//! **References.** An element outside the subtree named by a `#` address
//! - a `<use>` of a sprite's `<symbol>`, a gradient of another `<svg>` -
//! is copied into a `<defs>` at the end, with what it holds, its
//! attributes as they are (`Out.referenced`).
//!
//! **foreignObjects** (since 1.59; `Svg`). Each is written empty; one
//! that is drawn - as Chrome 158 draws one: a part of the rendered tree,
//! its conditions and those of what it is in holding - has its content
//! laid out by the page as boxes of their own, placed by `svg_space`. A
//! `<switch>` whose choice holds one - or is one svg.datatype would pass
//! over, as an unknown element of SVG's: a `<math>` the HTML parser put
//! there - is decided here and written as a `<g>` with that choice
//! alone. An svg that draws one is drawn as SVG
//! paints, in document order: the stretches of its graphics between its
//! foreignObjects as slices - the file again with the graphics of the
//! other stretches not displayed -, each foreignObject between them, and
//! the opacity, blending and isolation of a group around one drawn by the
//! page around them, taken out of the slices - since 1.61 its clip, mask
//! and filter too, and a foreignObject's own, as Chrome 158 draws them
//! on all the group holds at once (`Svg.Group`). Without one, the file
//! is written as before 1.59, but for those switches. A foreignObject's
//! `width`, `height` and `text-overflow` attributes are hints, as an
//! outermost `<svg>`'s width and height are (`hintsOf`).
//!
//! **What the pointer finds** (since 1.62; `Svg.Written.hit`, `hitAt`):
//! the graphic it is on, as Chrome 159 finds it - a shape by its fill
//! and its stroke as `pointer-events`, `visibility`, `fill` and `stroke`
//! say, clipped as it is drawn, its markers, mask, filter and opacity
//! not counted; a `<text>` and an `<image>` by their boxes, a `<use>` by
//! what it draws, found as itself -, not the svg. The file is written
//! again with each such graphic drawn in a colour of its own, every
//! edge sharp, the rest in none (`hit_sheet`), moved so that a pixel's
//! middle is a point's place - twice, a 32nd of a pixel up and left and
//! down and right, as Chrome finds a point on an edge on either side -;
//! the colour of the pixel at the point names it. What is painted alone
//! - a colour, an opacity, a filter - is left out of that file
//! (`hitStyleInto`): a hover that only colours a graphic finds the
//! pictures of the file as they were, not drawn again.
//!
//! A group of `pointer-events: bounding-box` is found in its box where
//! none of what it holds is. A point on a square corner of a graphic
//! exactly is on it (since 1.64), found by the pixels round it
//! (`cornerAt`). Not yet: a `<tspan>` is found as its `<text>`; what a
//! `<use>` draws is found where it is drawn opaque; a point on a sharper
//! corner exactly is not on its graphic.
//!
//! **Animated** (since 1.62): its elements' CSS animations run as an
//! element's of a box do (`animate.zig`), each frame writing the file
//! again; the pictures of frames past given back (`sweep`). Since 1.64
//! their transitions too, started from the style each was last styled
//! with (`animate.Motions.styledInSvg`).
//!
//! Not yet: a graphic blended (`mix-blend-mode`) in a slice blends with
//! what that slice draws alone, a slice being a picture of its own; a
//! group's filter that holds a primitive the page does not run
//! (`svg_filter.takes`: `feImage`, a lighting) is drawn in each slice of
//! what it holds apart, and does not reach the foreignObjects in it;
//! past `Svg.max_slices` slices, all the graphics are drawn first and
//! the foreignObjects after them, out of SVG's order.

const std = @import("std");
const mem = std.mem;
const numeral = @import("numeral");
const sdk = @import("sdk");
const css = sdk.css;

const tree = @import("../tree.zig");
const states = @import("../states.zig");
const memory_mod = @import("../memory.zig");
const box_mod = @import("box.zig");
const pictures_mod = @import("pictures.zig");
const svg_filter = @import("svg_filter.zig");
const css_lists = @import("css_lists.zig");
const svg_space = @import("svg_space.zig");
const external_mod = @import("external.zig");
const langfont = @import("langfont.zig");
const trim = @import("trim.zig");

const Node = tree.Node;
const Memory = memory_mod.Memory;
const Error = memory_mod.Error;
const List = memory_mod.List;

/// The presentation attributes SVG 1.1 and 2 have, which svg.datatype
/// reads (`styles.zig`'s `hint_names`): each the property it is a hint
/// of, by the same name. `pointer-events` too (since 1.59), which only
/// the page reads, where it finds what a point hits. Since 1.69 not
/// `text-orientation` and `glyph-orientation-vertical`, which Chrome 159
/// reads from no attribute, as svg.datatype 1.23. Since 1.79
/// `vector-effect`, which SVG 2 makes one: a `non-scaling-stroke` the
/// attribute gave was written over by the cascade's `none`.
const presentation = [_][]const u8{
    "fill",                        "fill-opacity",        "fill-rule",               "stroke",
    "stroke-width",                "stroke-opacity",      "stroke-linecap",          "stroke-linejoin",
    "stroke-miterlimit",           "stroke-dasharray",    "stroke-dashoffset",       "opacity",
    "color",                       "display",             "visibility",              "stop-color",
    "stop-opacity",                "filter",              "clip-path",               "mask",
    "clip-rule",                   "mask-type",           "overflow",                "font-family",
    "font-size",                   "font-weight",         "font-style",              "text-anchor",
    "letter-spacing",              "word-spacing",        "text-decoration",         "white-space",
    "flood-opacity",               "paint-order",         "lighting-color",          "flood-color",
    "color-interpolation-filters", "color-interpolation", "image-rendering",         "shape-rendering",
    "marker-start",                "marker-mid",          "marker-end",              "dominant-baseline",
    "alignment-baseline",          "baseline-shift",      "writing-mode",            "text-rendering",
    "font-variant",                "font-stretch",        "font-variation-settings", "font-optical-sizing",
    "kerning",                     "direction",           "unicode-bidi",            "transform-origin",
    "pointer-events",              "vector-effect",
};

pub const max_hints = 24;

/// The hints an SVG element's presentation attributes give the cascade
/// - `xml:space` as `white-space` -, as many as `into` holds; the
/// outermost `<svg>`'s `width` and `height` too, as Blink maps them onto
/// its box's - one straight in a `<foreignObject>` is outermost too
/// (since 1.59) -, and a `<foreignObject>`'s `width`, `height` and
/// `text-overflow` (since 1.59), as Blink maps them: its `x` and `y`
/// are its attributes alone. SVG 2's geometry properties (`isGeometry`)
/// and a rect's and an image's `width` and `height` too (since 1.79),
/// their style written back into the file (`Out.geometryInto`) - a
/// `calc()` drawn as Chrome 159 draws it.
pub fn hintsOf(node: *const Node, into: *[max_hints]css.Hint) usize {
    const outer = tree.isNamed(node, tree.NS_SVG, "svg") and (node.parent == null or node.parent.?.space != tree.NS_SVG or tree.isNamed(node.parent.?, tree.NS_SVG, "foreignObject"));
    const foreign = tree.isNamed(node, tree.NS_SVG, "foreignObject");
    var n: usize = 0;
    for (tree.attributesOf(node)) |*a| {
        if (n == into.len) break;
        const name = mem.span(a.name);
        if (a.space == tree.NS_XML and mem.eql(u8, name, "space")) {
            const word = mem.trim(u8, a.value[0..a.length], " \t\n\r\x0C");
            const space: []const u8 = if (mem.eql(u8, word, "preserve")) "pre" else if (mem.eql(u8, word, "default")) "normal" else continue;
            into[n] = .{ .name = "white-space", .value = space.ptr, .length = space.len };
            n += 1;
            continue;
        }
        if (a.space != tree.NS_NONE) continue;
        // A foreignObject's `x` and `y` too, geometry properties
        // Chrome 159 places it by (`svg_space.place`, since 1.79).
        if ((outer or foreign) and (mem.eql(u8, name, "width") or mem.eql(u8, name, "height")) or
            foreign and (mem.eql(u8, name, "x") or mem.eql(u8, name, "y")) or
            foreign and mem.eql(u8, name, "text-overflow") or
            node.space == tree.NS_SVG and !foreign and (isGeometry(tree.nameOf(node), name) or isSizeOfShape(tree.nameOf(node), name)))
        {
            into[n] = .{ .name = a.name, .value = a.value, .length = a.length };
            n += 1;
            continue;
        }
        for (presentation) |p| {
            if (!mem.eql(u8, p, name)) continue;
            into[n] = .{ .name = a.name, .value = a.value, .length = a.length };
            n += 1;
            break;
        }
    }
    return n;
}

/// Whether an element of SVG's namespace is written out with what it
/// holds: not a `<style>`, and nothing a `<foreignObject>` holds.
pub fn isWritten(node: *const Node) bool {
    if (node.space != tree.NS_SVG) return false;
    return !tree.isNamed(node, tree.NS_SVG, "style");
}

/// Whether what an element holds is written: not a `<foreignObject>`'s.
pub fn holdsWritten(node: *const Node) bool {
    return !tree.isNamed(node, tree.NS_SVG, "foreignObject");
}

const initial_painting = css.Painting{};
const initial_shape = css.Shape{};

/// The file being written.
pub const Out = struct {
    memory: Memory,
    bytes: List(u8) = .{},
    /// The ids the subtree has and those it names with a `#` address,
    /// slices of the page's attributes.
    ids: List([]const u8) = .{},
    named: List([]const u8) = .{},
    /// Where the last start tag's `style` attribute ends, before its
    /// closing quote; 0 where it has none (since 1.59).
    style_end: usize = 0,
    /// What the lengths written are divided by: the root's effective
    /// zoom as it is written (since 1.62) - its style's lengths zoomed,
    /// its file's in user units -, else 1; what it holds is styled in
    /// user units (css.library 1.33).
    unzoom: f32 = 1,
    /// Whether the styles keep SVG 2's geometry properties (css.library
    /// 1.49, since 1.79): a shape's `x`, `y`, `cx`, `cy`, `r`, `rx`,
    /// `ry` and `d` written as its style has them (`geometryInto`);
    /// false, its attributes as they are.
    geometry: bool = false,
    /// What CSS's units of the page - of its root's font, of its
    /// viewport - are worth (since 1.64), for the lengths of the
    /// attributes written (`lengthsInto`); none, and they are written as
    /// they are.
    units: ?Units = null,
    /// The root's `zoom` as it is written: its effective zoom where it
    /// has no `viewBox` and the page sizes it (`svg_space.sizedByPage`),
    /// which svg.datatype zooms its user units by (since 1.64), else 1.
    root_zoom: f32 = 1,
    /// The SVG documents of other files the page's `url()`s name
    /// (since 1.79), and the elements of theirs the file names: each
    /// copied into a `<defs>` as `__extN`, N its place here, its own ids
    /// left out - a `#` address in it of its own file's another such
    /// copy -, which its addresses name in place of theirs.
    external: ?*external_mod.Documents = null,
    foreign: List(Foreign) = .{},
    /// The copy being written, of `foreign`; null for the page's own.
    in_foreign: ?u32 = null,
    /// An SVG element's `mask` of another file is named: nothing shows
    /// of it, as Chrome 159 draws it (`nothing_mask`).
    no_mask: bool = false,

    const Foreign = struct {
        node: *const Node,
        /// Its file's address, as the page names it.
        file: []const u8,
    };

    /// The id of the empty `<mask>` an SVG element's `mask` of another
    /// file is written as (`no_mask`).
    const nothing_mask = "__ext_nothing";

    pub fn deinit(o: *Out) void {
        o.bytes.deinit(o.memory);
        o.ids.deinit(o.memory);
        o.named.deinit(o.memory);
        o.foreign.deinit(o.memory);
    }

    /// Where `url` - an address in a `url()` or an `href` - names an
    /// element of another file that is there, its copy's place in
    /// `foreign`, made the first time; null for one of the page's -
    /// `#id` outside a copy -, or none.
    fn foreignOf(o: *Out, url: []const u8) Error!?u32 {
        const d = o.external orelse return null;
        const text = mem.trim(u8, url, " \t\n\r\x0C");
        const hash = mem.lastIndexOfScalar(u8, text, '#') orelse return null;
        if (hash + 1 >= text.len) return null;
        var file = text[0..hash];
        if (file.len == 0) {
            // In a copy: of its own file.
            const in = o.in_foreign orelse return null;
            file = o.foreign.items()[in].file;
        }
        if (o.foreign.len >= max_referenced) return null;
        const doc = d.documentOf(file) orelse return null;
        const found = tree.findId(doc.public.node, text[hash + 1 ..]) orelse return null;
        for (o.foreign.items(), 0..) |f, i| {
            if (f.node == found) return @intCast(i);
        }
        try o.foreign.append(o.memory, .{ .node = found, .file = file });
        return @intCast(o.foreign.len - 1);
    }

    /// Whether `url` names an element of another file - not `#id` -, or
    /// in a copy any.
    fn isForeign(o: *const Out, url: []const u8) bool {
        const text = mem.trim(u8, url, " \t\n\r\x0C");
        if (o.in_foreign != null) return text.len > 0;
        return text.len > 0 and text[0] != '#';
    }

    /// An attribute's value as written: its addresses of another file's
    /// elements - in a copy, of its own - those of their copies (since
    /// 1.79); an SVG element's `mask` of another file the empty mask.
    fn attributeValue(o: *Out, local: []const u8, value: []const u8) Error!void {
        if (o.external == null) return o.escaped(value, true);
        if (mem.eql(u8, local, "href")) {
            if (o.isForeign(value)) {
                if (try o.foreignOf(value)) |n| return o.print("#__ext{d}", .{n});
            }
            return o.escaped(value, true);
        }
        if (mem.indexOf(u8, value, "url(") == null) return o.escaped(value, true);
        var from: usize = 0;
        var at: usize = 0;
        while (mem.indexOfPos(u8, value, at, "url(")) |start| {
            const end = mem.indexOfScalarPos(u8, value, start, ')') orelse break;
            at = end;
            const inside = mem.trim(u8, value[start + 4 .. end], " \t\n\r\x0C\"'");
            if (!o.isForeign(inside)) continue;
            try o.escaped(value[from..start], true);
            from = end + 1;
            if (o.in_foreign == null and mem.eql(u8, local, "mask")) {
                o.no_mask = true;
                try o.raw("url(#" ++ nothing_mask ++ ")");
            } else if (try o.foreignOf(inside)) |n| {
                try o.print("url(#__ext{d})", .{n});
            } else if (mem.eql(u8, local, "filter")) {
                // A filter of none there: the list left out, as Chrome
                // 159 draws it.
                return o.raw("none");
            } else try o.raw("url(#__ext_none)");
        }
        try o.escaped(value[from..], true);
    }

    /// The copies of the elements of other files the file names, in a
    /// `<defs>` (since 1.79), and the empty mask where one is named.
    fn foreignCopies(o: *Out) Error!void {
        if (o.foreign.len == 0 and !o.no_mask) return;
        try o.raw("<defs>");
        var i: u32 = 0;
        while (i < o.foreign.len) : (i += 1) {
            o.in_foreign = i;
            defer o.in_foreign = null;
            try o.subtree(o.foreign.items()[i].node);
        }
        if (o.no_mask) try o.raw("<mask id=\"" ++ nothing_mask ++ "\"/>");
        try o.raw("</defs>");
    }

    fn raw(o: *Out, text: []const u8) Error!void {
        try o.bytes.appendSlice(o.memory, text);
    }

    /// The numbers written by numeral.library: a float in the fewest
    /// digits that read back as it, or a number of them after the point
    /// - written into the file, which is first given room for the
    /// longest they may be (`roomFor`): none cut off (since 1.55; a
    /// `matrix()` of six floats near 1e-45, 48 bytes each, was dropped
    /// whole from 96 bytes of room).
    fn print(o: *Out, comptime format: []const u8, args: anytype) Error!void {
        var most: usize = format.len;
        inline for (args) |arg| most += roomFor(arg);
        try o.bytes.reserve(o.memory, most);
        const text = numeral.bufPrint(o.bytes.room[o.bytes.len..], format, args) orelse unreachable;
        o.bytes.len += text.len;
    }

    /// The most bytes numeral.library's `bufPrint` writes for `arg`: a
    /// float's every digit - a double's 327, as its own room has it -, a
    /// text's own length, a whole number's 64.
    fn roomFor(arg: anytype) usize {
        const T = @TypeOf(arg);
        if (T == f32 or T == f64) return 330;
        if (@typeInfo(T) == .pointer) return arg.len;
        return 64;
    }

    fn escaped(o: *Out, text: []const u8, attribute: bool) Error!void {
        var from: usize = 0;
        for (text, 0..) |c, i| {
            const replacement: []const u8 = switch (c) {
                '&' => "&amp;",
                '<' => "&lt;",
                '>' => "&gt;",
                '"' => if (attribute) "&quot;" else continue,
                else => continue,
            };
            try o.raw(text[from..i]);
            try o.raw(replacement);
            from = i + 1;
        }
        try o.raw(text[from..]);
    }

    /// An element's start tag: its attributes but `style`, the root's
    /// effects and the namespaces' declarations, and its computed
    /// properties (`style` null: its attributes alone, `style` too).
    pub fn open(o: *Out, node: *const Node, style: ?*const css.Style, parent: ?*const css.Style, root: bool) Error!void {
        return o.openAs(node, tree.nameOf(node), style, parent, root, false);
    }

    /// The same, the element named `name` - a `<switch>` decided here
    /// written as a `<g>` (`Svg`) -, its conditional processing
    /// attributes left out where `chosen` (since 1.59). Where its
    /// `style` attribute's closing quote is written is kept in
    /// `style_end`.
    fn openAs(o: *Out, node: *const Node, name: []const u8, style: ?*const css.Style, parent: ?*const css.Style, root: bool, chosen: bool) Error!void {
        o.style_end = 0;
        try o.raw("<");
        try o.raw(name);
        if (root) try o.raw(" xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\"");
        // A root without a `viewBox` drawn a unit a pixel, as Chrome
        // draws an inline svg: without its `width` and `height`, which
        // svg.datatype stretches a picture from (since 1.61).
        const unsized = root and svg_space.sizedByPage(node);
        // `width` and `height` as CSS gives them - geometry properties,
        // which Chrome takes for a rect, an image, a foreignObject and
        // an svg inside: written as the attributes (since 1.74).
        const sized = if (root) [2]?css.LengthPercentage{ null, null } else geometryOf(name, style);
        var sized_written = [2]bool{ false, false };
        // The geometry properties as its style has them (since 1.79): a
        // sheet's over the attribute's hint, a length in a unit of the
        // font's worked out, an invalid one's initial value.
        const shaped = if (o.geometry and !root) style else null;
        for (tree.attributesOf(node)) |*a| {
            const local = mem.span(a.name);
            const value = a.value[0..a.length];
            switch (a.space) {
                tree.NS_NONE => {
                    if (o.in_foreign) |in| if (mem.eql(u8, local, "id")) {
                        if (o.foreign.items()[in].node == node) try o.print(" id=\"__ext{d}\"", .{in});
                        continue;
                    };
                    if (style != null and mem.eql(u8, local, "style")) continue;
                    if (shaped) |s| if (geometryWritten(name, local, s)) continue;
                    if (root and isEffect(local)) continue;
                    if (unsized and (mem.eql(u8, local, "width") or mem.eql(u8, local, "height"))) continue;
                    if (chosen and isConditional(local)) continue;
                    // Where its attribute stands, as its style gives it.
                    const side: ?usize = if (mem.eql(u8, local, "width")) 0 else if (mem.eql(u8, local, "height")) 1 else null;
                    if (side) |i| if (sized[i] != null) {
                        try o.geometryAttribute(local, sized[i].?);
                        sized_written[i] = true;
                        continue;
                    };
                    try o.raw(" ");
                    try o.raw(local);
                },
                tree.NS_XLINK => {
                    try o.raw(" xlink:");
                    try o.raw(local);
                },
                tree.NS_XML => {
                    try o.raw(" xml:");
                    try o.raw(local);
                },
                else => continue,
            }
            try o.raw("=\"");
            // A length in a unit of the element's font, the root's or
            // the viewport's in user units (since 1.64).
            const resolved = if (a.space == tree.NS_NONE and !root and isLengthAttribute(tree.nameOf(node), local)) if (o.units) |u| if (style) |own| try o.lengthsInto(value, &u, own) else false else false else false;
            if (!resolved) try o.attributeValue(local, value);
            try o.raw("\"");
            if (o.in_foreign == null) try o.noteAttribute(a.space, local, value);
        }
        for (sized, sized_written, [2][]const u8{ "width", "height" }) |given, written, attribute| {
            if (!written) if (given) |lp| try o.geometryAttribute(attribute, lp);
        }
        if (shaped) |s| try o.geometryInto(name, s);
        if (style) |s| {
            // Its own declarations first, for what is not written here
            // - `text-decoration`, `display: contents` -, the computed
            // values after them, which win.
            const mark = o.bytes.len;
            try o.raw(" style=\"");
            const own = if (root) null else tree.attributeValue(node, "style");
            if (own) |text| {
                try o.escaped(text, true);
                try o.raw(";");
            }
            const before = o.bytes.len;
            try o.declarations(node, s, parent, root);
            if (o.bytes.len == before and own == null) {
                o.bytes.len = mark;
            } else {
                o.style_end = o.bytes.len;
                try o.raw("\"");
            }
        }
        try o.raw(">");
    }

    /// A geometry property its style gives an element (`geometryOf`)
    /// written as its attribute `name`: in user units, or a percentage.
    fn geometryAttribute(o: *Out, name: []const u8, lp: css.LengthPercentage) Error!void {
        try o.raw(" ");
        try o.raw(name);
        try o.raw("=\"");
        switch (lp.kind) {
            .percentage => try o.print("{d}%", .{lp.percent}),
            // A percentage and a length (since 1.79): as svg.datatype
            // reads the geometry properties' hints.
            .both => try o.print("calc({d}% + {d}px)", .{ lp.percent, lp.px / o.unzoom }),
            else => try o.print("{d}", .{lp.px / o.unzoom}),
        }
        try o.raw("\"");
    }

    /// The geometry properties of an element `name` its style `s` gives
    /// (since 1.79), as its attributes, for svg.datatype to read as
    /// their hints: those not at their initial value - `x`, `y`, `cx`,
    /// `cy` and `r` of 0, `rx` and `ry` of `auto` (one of 0 written), `d`
    /// of `none` -, and
    /// none of `calc()` of more than a percentage and a length, whose
    /// attribute is written as it is.
    fn geometryInto(o: *Out, name: []const u8, s: *const css.Style) Error!void {
        const sh = s.shape;
        inline for (.{ "x", "y", "cx", "cy", "r", "rx", "ry" }) |field| {
            // A radius of 0 written too: none would be `auto`, the other's.
            const radius = comptime field[0] == 'r' and field.len == 2;
            const auto = if (comptime mem.eql(u8, field, "rx")) sh.rx_auto else if (comptime mem.eql(u8, field, "ry")) sh.ry_auto else false;
            if (!auto and geometryWritten(name, field, s)) {
                const lp = @field(sh, field);
                if (radius or lp.kind != .length or lp.px != 0) try o.geometryAttribute(field, lp);
            }
        }
        if (geometryWritten(name, "d", s)) if (sh.d) |data| {
            try o.raw(" d=\"");
            try o.escaped(mem.span(data), true);
            try o.raw("\"");
        };
    }

    /// The lengths of an attribute's `value`, by spaces or commas, each
    /// in a unit of the element's font - `em`, `ex`, `cap`, `ch`, `ic`,
    /// `lh` -, the root's - `rem`, `rex`, `rcap`, `rch`, `ric`, `rlh` -
    /// or the viewport's - `vw`, `vh`, `vi`, `vb`, `vmin`, `vmax` and
    /// their `s`, `l` and `d` kinds - written in user units, as Chrome
    /// 159 works them out of the element's style `style` (`Units`), the
    /// rest as they are; false, and nothing written, where none is in
    /// such a unit or one is not a length.
    fn lengthsInto(o: *Out, value: []const u8, units: *const Units, style: *const css.Style) Error!bool {
        var any = false;
        var it = mem.tokenizeAny(u8, value, " \t\n\r\x0C,");
        while (it.next()) |token| {
            const length = Length.of(token) orelse return false;
            if (units.factor(length.unit, style) != null) any = true;
        }
        if (!any) return false;
        it.reset();
        var first = true;
        while (it.next()) |token| {
            if (!first) try o.raw(" ");
            first = false;
            const length = Length.of(token).?;
            if (units.factor(length.unit, style)) |f| {
                try o.print("{d}", .{length.number * f});
            } else try o.escaped(token, true);
        }
        return true;
    }

    pub fn close(o: *Out, node: *const Node) Error!void {
        try o.raw("</");
        try o.raw(tree.nameOf(node));
        try o.raw(">");
    }

    pub fn characters(o: *Out, node: *const Node) Error!void {
        const t = node.text orelse return;
        try o.escaped(t[0..node.length], false);
    }

    /// An attribute's id, or the ids its `#` addresses name.
    fn noteAttribute(o: *Out, space: u32, local: []const u8, value: []const u8) Error!void {
        if (space == tree.NS_NONE and mem.eql(u8, local, "id")) {
            try o.ids.append(o.memory, value);
            return;
        }
        if (mem.eql(u8, local, "href")) {
            const v = mem.trim(u8, value, " \t\n\r\x0C");
            if (v.len > 1 and v[0] == '#') try o.named.append(o.memory, v[1..]);
            return;
        }
        // `url(#id)`s in any other attribute: fill, clip-path, marker-end.
        var at: usize = 0;
        while (mem.indexOfPos(u8, value, at, "url(")) |start| {
            const end = mem.indexOfScalarPos(u8, value, start, ')') orelse break;
            at = end;
            const inside = mem.trim(u8, value[start + 4 .. end], " \t\n\r\x0C\"'");
            // The page's own alone: one of another file is its copy
            // (since 1.79; before, the page's of its id).
            if (inside.len > 1 and inside[0] == '#') try o.named.append(o.memory, inside[1..]);
        }
    }

    /// The elements outside the subtree its `#` addresses name, found in
    /// the page from `top` and written into a `<defs>` with what they
    /// hold - and those they name in turn, up to `max_referenced`; by
    /// the page's index of ids, where given (since 1.62).
    pub fn referenced(o: *Out, ids: ?*svg_filter.Ids, top: *const Node) Error!void {
        try o.referencedOfPage(ids, top);
        try o.foreignCopies();
    }

    fn referencedOfPage(o: *Out, ids: ?*svg_filter.Ids, top: *const Node) Error!void {
        var written: usize = 0;
        var i: usize = 0;
        var opened = false;
        while (i < o.named.len and written < max_referenced) : (i += 1) {
            const id = o.named.items()[i];
            if (o.has(id)) continue;
            const found = (if (ids) |index| index.find(top, id) else byId(top, id)) orelse {
                // Not looked for again.
                try o.ids.append(o.memory, id);
                continue;
            };
            if (found.space != tree.NS_SVG) {
                try o.ids.append(o.memory, id);
                continue;
            }
            if (!opened) try o.raw("<defs>");
            opened = true;
            try o.subtree(found);
            written += 1;
        }
        if (opened) try o.raw("</defs>");
    }

    fn has(o: *const Out, id: []const u8) bool {
        for (o.ids.items()) |one| {
            if (mem.eql(u8, one, id)) return true;
        }
        return false;
    }

    /// `node` and what it holds, attributes as they are.
    fn subtree(o: *Out, node: *const Node) Error!void {
        var at: *const Node = node;
        while (true) {
            var down = false;
            if (at.kind == tree.ELEMENT and isWritten(at)) {
                try o.open(at, null, null, false);
                if (holdsWritten(at) and at.first != null) {
                    at = at.first.?;
                    down = true;
                } else try o.close(at);
            } else if (at.kind == tree.TEXT) {
                try o.characters(at);
            }
            if (down) continue;
            // The next node: a sibling, or one of an element above's,
            // each element left on the way closed.
            while (true) {
                if (at == node) return;
                if (at.next) |n| {
                    at = n;
                    break;
                }
                at = at.parent.?;
                try o.close(at);
            }
        }
    }

    /// The file as a `data:` address, in base64; the caller frees it.
    pub fn address(o: *Out) Error![]u8 {
        return addressOf(o.memory, o.bytes.items());
    }

    // --- the properties ----------------------------------------------------

    fn declarations(o: *Out, node: *const Node, s: *const css.Style, parent: ?*const css.Style, root: bool) Error!void {
        const p = s.painting;
        const up = if (parent) |q| q.painting else &initial_painting;
        const given = struct {
            fn of(n: *const Node, name: []const u8) bool {
                return tree.attributeValue(n, name) != null;
            }
        }.of;
        // Inherited: against the parent's.
        if (!samePaint(p.fill, up.fill) or given(node, "fill")) try o.writePaint("fill", p.fill);
        if (p.fill_opacity != up.fill_opacity or given(node, "fill-opacity")) try o.writeNumber("fill-opacity", p.fill_opacity);
        if (p.fill_rule != up.fill_rule or given(node, "fill-rule")) try o.writeKeyword("fill-rule", @tagName(p.fill_rule));
        if (!samePaint(p.stroke, up.stroke) or given(node, "stroke")) try o.writePaint("stroke", p.stroke);
        if (!sameLength(p.stroke_width, up.stroke_width) or given(node, "stroke-width")) try o.writeLength("stroke-width", p.stroke_width);
        if (p.stroke_opacity != up.stroke_opacity or given(node, "stroke-opacity")) try o.writeNumber("stroke-opacity", p.stroke_opacity);
        if (p.stroke_linecap != up.stroke_linecap or given(node, "stroke-linecap")) try o.writeKeyword("stroke-linecap", @tagName(p.stroke_linecap));
        if (p.stroke_linejoin != up.stroke_linejoin or given(node, "stroke-linejoin")) try o.writeKeyword("stroke-linejoin", @tagName(p.stroke_linejoin));
        if (p.stroke_miterlimit != up.stroke_miterlimit or given(node, "stroke-miterlimit")) try o.writeNumber("stroke-miterlimit", p.stroke_miterlimit);
        if (!sameDashes(p, up) or given(node, "stroke-dasharray")) try o.dashes(p);
        if (!sameLength(p.stroke_dashoffset, up.stroke_dashoffset) or given(node, "stroke-dashoffset")) try o.writeLength("stroke-dashoffset", p.stroke_dashoffset);
        if (!samePaintOrder(p, up) or given(node, "paint-order")) try o.paintOrder(p);
        if (p.text_anchor != up.text_anchor or given(node, "text-anchor")) try o.writeKeyword("text-anchor", @tagName(p.text_anchor));
        if (p.dominant_baseline != up.dominant_baseline or given(node, "dominant-baseline")) try o.writeKeyword("dominant-baseline", @tagName(p.dominant_baseline));
        if (p.clip_rule != up.clip_rule or given(node, "clip-rule")) try o.writeKeyword("clip-rule", @tagName(p.clip_rule));
        const colour = s.text.color;
        if (parent == null or colour.argb != parent.?.text.color.argb or given(node, "color")) try o.colourOf("color", colour);
        if (parent == null and s.text.visibility != .visible or parent != null and s.text.visibility != parent.?.text.visibility or given(node, "visibility"))
            try o.writeKeyword("visibility", @tagName(s.text.visibility));
        if (parent == null or !sameFont(s.font, parent.?.font) or given(node, "font-family") or given(node, "font-size") or given(node, "font-weight") or given(node, "font-style"))
            try o.writeFont(s.font);
        // `text-spacing-trim` (since 1.70), which svg.datatype 1.24 sets
        // a text by as Chrome 159 does: from the page's sheets too.
        const spacing = trim.valueOf(s);
        if (spacing != if (parent) |q| trim.valueOf(q) else .normal) try o.writeKeyword("text-spacing-trim", @tagName(spacing));
        // `text-shadow` (since 1.73), which svg.datatype 1.25 paints a
        // text's shadows by as Chrome 159 does.
        const shadows = shadowsOf(s);
        if (!sameShadows(shadows, if (parent) |q| shadowsOf(q) else &.{})) try o.textShadows(shadows);
        if (root) {
            // Its user units zoomed by svg.datatype (since 1.64; a group
            // scaled by it before), its viewport's percentages theirs.
            if (o.root_zoom != 1) {
                try o.property("zoom");
                try o.print("{d}", .{o.root_zoom});
            }
            return;
        }
        // Not inherited: against the initial values.
        const sh = s.shape;
        if (sh.stop_color.argb != initial_shape.stop_color.argb or given(node, "stop-color")) try o.colourOf("stop-color", sh.stop_color);
        if (sh.stop_opacity != 1 or given(node, "stop-opacity")) try o.writeNumber("stop-opacity", sh.stop_opacity);
        if (sh.flood_color.argb != initial_shape.flood_color.argb or given(node, "flood-color")) try o.taintingColourOf("flood-color", sh.flood_color);
        if (sh.flood_opacity != 1 or given(node, "flood-opacity")) try o.writeNumber("flood-opacity", sh.flood_opacity);
        if (sh.lighting_color.argb != initial_shape.lighting_color.argb or given(node, "lighting-color")) try o.taintingColourOf("lighting-color", sh.lighting_color);
        if (s.box.opacity != 1 or given(node, "opacity")) try o.writeNumber("opacity", s.box.opacity);
        if (s.box.display.box == .none) try o.writeKeyword("display", "none");
        if (sh.vector_effect != .none or given(node, "vector-effect")) try o.writeKeyword("vector-effect", @tagName(sh.vector_effect));
        if (s.box.mix_blend_mode != .normal) try o.writeKeyword("mix-blend-mode", @tagName(s.box.mix_blend_mode));
        if (s.box.isolation != .auto) try o.writeKeyword("isolation", @tagName(s.box.isolation));
        // Its transform: CSS's, over its attribute, which is written as
        // it is; the origin an element of SVG's has, 0 0, as `look.svg`
        // gives it.
        const e = s.effects;
        // Its `clip-path` and its `mask` by an address as the cascade
        // gives them - the page's sheets' too, which svg.datatype does
        // not read -, as Chrome 159 clips and masks it (css-masking's
        // svg-clip-path-fixed-values; since 1.78: its attributes and
        // its own `style` alone): over its attributes, which are hints
        // a sheet's rule outweighs - `none` where the cascade has none
        // and an attribute says otherwise, nothing where an attribute
        // the cascade dropped (`foo(`) is there alone. An attribute that
        // names the address the cascade gives is left as it is, the file
        // as before 1.78.
        if (e.clip_path.kind != .none) {
            if (!(e.clip_path.kind == .url and namesAddress(node, "clip-path", localAddress(e.clip_path.url)))) try o.clipPath(e.clip_path);
        } else if (given(node, "clip-path")) try o.writeKeyword("clip-path", "none");
        if (maskAddress(s)) |a| {
            if (!namesAddress(node, "mask", a)) {
                try o.property("mask");
                try o.raw("url(&quot;");
                try o.escaped(a, true);
                try o.raw("&quot;)");
                try o.named.append(o.memory, a[1..]);
            }
        } else if (o.external != null and foreignMask(s)) {
            // Another file's `<mask>`: nothing of it shows, as Chrome
            // 159 draws an SVG element's (since 1.79).
            o.no_mask = true;
            try o.property("mask");
            try o.raw("url(&quot;#" ++ nothing_mask ++ "&quot;)");
        } else if (given(node, "mask") and noMask(s)) try o.writeKeyword("mask", "none");
        if (s.box.transform_count != 0) try o.transforms(s.box.transforms.?[0..s.box.transform_count]);
        const origin = s.box.transform_origin;
        if (!isZero(origin.x) or !isZero(origin.y) or given(node, "transform-origin")) {
            try o.property("transform-origin");
            try o.lengthValue(origin.x);
            try o.raw(" ");
            try o.lengthValue(origin.y);
        }
        if (e.transform_box != .view_box) try o.writeKeyword("transform-box", @tagName(e.transform_box));
        if (!e.translate.none) {
            try o.property("translate");
            try o.lengthValue(e.translate.x);
            try o.raw(" ");
            try o.lengthValue(e.translate.y);
        }
        if (!e.rotate.none) {
            try o.property("rotate");
            const a = e.rotate.axis;
            if (a[0] != 0 or a[1] != 0) try o.print("{d} {d} {d} ", .{ a[0], a[1], a[2] }) else if (a[2] < 0) try o.raw("0 0 -1 ");
            try o.print("{d}deg", .{e.rotate.angle});
        }
        if (!e.scale.none) {
            try o.property("scale");
            try o.print("{d} {d}", .{ e.scale.factors[0], e.scale.factors[1] });
        }
    }

    /// A `clip-path` as computed (since 1.78): an address in the page,
    /// a basic shape and its box, or a box alone. Another file's address
    /// and a `shape()` are not written (not yet).
    fn clipPath(o: *Out, cp: css.ClipPath) Error!void {
        switch (cp.kind) {
            .none => return,
            .url => {
                const a = localAddress(cp.url) orelse {
                    // Another file's (since 1.79): its copy's.
                    const url = mem.span(cp.url orelse return);
                    if (!o.isForeign(url)) return;
                    const n = (try o.foreignOf(url)) orelse return;
                    try o.property("clip-path");
                    try o.print("url(&quot;#__ext{d}&quot;)", .{n});
                    return;
                };
                try o.property("clip-path");
                try o.raw("url(&quot;");
                try o.escaped(a, true);
                try o.raw("&quot;)");
                try o.named.append(o.memory, a[1..]);
                return;
            },
            .box => {
                try o.property("clip-path");
                return o.boxKeyword(cp.box);
            },
            .shape => {},
        }
        const so = &cp.shape;
        switch (so.kind) {
            .inset, .circle, .ellipse, .polygon, .path => {},
            else => return,
        }
        try o.property("clip-path");
        switch (so.kind) {
            .inset => {
                try o.raw("inset(");
                for (so.lengths, 0..) |l, i| {
                    if (i > 0) try o.raw(" ");
                    try o.lengthValue(l);
                }
                if (so.round_given) {
                    try o.raw(" round");
                    for (so.round) |r| {
                        try o.raw(" ");
                        try o.lengthValue(r.horizontal);
                    }
                    try o.raw(" /");
                    for (so.round) |r| {
                        try o.raw(" ");
                        try o.lengthValue(r.vertical);
                    }
                }
            },
            .circle, .ellipse => {
                try o.raw(if (so.kind == .circle) "circle(" else "ellipse(");
                const n: usize = if (so.kind == .circle) 1 else 2;
                for (0..n) |i| {
                    if (i > 0) try o.raw(" ");
                    switch (so.radius[i]) {
                        .length => try o.lengthValue(so.lengths[i]),
                        else => |k| try o.keyword(@tagName(k)),
                    }
                }
                try o.raw(" at ");
                try o.lengthValue(so.at[0]);
                try o.raw(" ");
                try o.lengthValue(so.at[1]);
            },
            .polygon => {
                try o.raw("polygon(");
                if (so.fill_rule == .evenodd) try o.raw("evenodd,");
                const points = if (so.points) |p| p[0 .. 2 * so.point_count] else &[_]css.LengthPercentage{};
                var i: usize = 0;
                while (i + 1 < points.len) : (i += 2) {
                    if (i > 0) try o.raw(",");
                    try o.lengthValue(points[i]);
                    try o.raw(" ");
                    try o.lengthValue(points[i + 1]);
                }
            },
            .path => {
                try o.raw("path(");
                if (so.fill_rule == .evenodd) try o.raw("evenodd,");
                try o.raw("'");
                for (if (so.path) |d| mem.span(d) else "") |c| {
                    if (c == '\'' or c == '\\' or c < 0x20) continue;
                    try o.escaped(&.{c}, true);
                }
                try o.raw("'");
            },
            else => unreachable,
        }
        try o.raw(")");
        if (cp.box_given) {
            try o.raw(" ");
            try o.boxKeyword(cp.box);
        }
    }

    fn boxKeyword(o: *Out, box: css.GeometryBox) Error!void {
        try o.keyword(@tagName(box));
    }

    /// A keyword from its tag, `-` for each `_`.
    fn keyword(o: *Out, word: []const u8) Error!void {
        for (word) |c| try o.bytes.append(o.memory, if (c == '_') '-' else c);
    }

    fn transforms(o: *Out, list: []const css.Transform) Error!void {
        try o.property("transform");
        for (list, 0..) |f, i| {
            if (i > 0) try o.raw(" ");
            const v = f.values;
            switch (f.kind) {
                .matrix => try o.print("matrix({d},{d},{d},{d},{d},{d})", .{ v[0], v[1], v[2], v[3], v[4], v[5] }),
                .translate => {
                    try o.raw("translate(");
                    try o.lengthValue(f.x);
                    try o.raw(",");
                    try o.lengthValue(f.y);
                    try o.raw(")");
                },
                .scale => try o.print("scale({d},{d})", .{ v[0], v[1] }),
                .rotate => try o.print("rotate({d}deg)", .{v[0]}),
                .skew => try o.print("skew({d}deg,{d}deg)", .{ v[0], v[1] }),
                // SVG's own transforms have no depth: those with it are
                // not passed on (not yet).
                else => {},
            }
        }
    }

    fn property(o: *Out, name: []const u8) Error!void {
        const last = o.bytes.items()[o.bytes.len - 1];
        if (last != '"' and last != ';') try o.raw(";");
        try o.raw(name);
        try o.raw(":");
    }

    fn writeKeyword(o: *Out, name: []const u8, word: []const u8) Error!void {
        try o.property(name);
        for (word) |c| try o.bytes.append(o.memory, if (c == '_') '-' else c);
    }

    fn writeNumber(o: *Out, name: []const u8, v: f32) Error!void {
        try o.property(name);
        try o.print("{d}", .{v});
    }

    /// `text-shadow`: each shadow's colour, offsets and blur (1.73).
    fn textShadows(o: *Out, list: []const css.Shadow) Error!void {
        try o.property("text-shadow");
        if (list.len == 0) return o.raw("none");
        for (list, 0..) |sh, i| {
            if (i > 0) try o.raw(",");
            if (sh.colour.current) try o.raw("currentcolor") else try o.writeColour(sh.colour);
            try o.print(" {d}px {d}px {d}px", .{ sh.x, sh.y, sh.blur });
        }
    }

    fn colourOf(o: *Out, name: []const u8, c: css.Colour) Error!void {
        try o.property(name);
        try o.writeColour(c);
    }

    /// A filter primitive's colour, which taints what it makes when it
    /// is made from `currentcolor` (svg.datatype 1.26): `currentcolor`
    /// itself, or one made from it at any depth as a mix of none of it,
    /// so that the picture has it as the page does - the colour as it
    /// came out, tainted.
    fn taintingColourOf(o: *Out, name: []const u8, c: css.Colour) Error!void {
        if (c.current) {
            try o.property(name);
            return o.raw("currentcolor");
        }
        if (!c.via_current) return o.colourOf(name, c);
        try o.property(name);
        try o.raw("color-mix(in srgb,currentcolor 0%,");
        try o.writeColour(c);
        try o.raw(")");
    }

    fn writeColour(o: *Out, c: css.Colour) Error!void {
        const a: u8 = @truncate(c.argb >> 24);
        const r: u8 = @truncate(c.argb >> 16);
        const g: u8 = @truncate(c.argb >> 8);
        const b: u8 = @truncate(c.argb);
        if (a == 255) {
            try o.print("#{x:0>2}{x:0>2}{x:0>2}", .{ r, g, b });
        } else {
            try o.print("rgba({d},{d},{d},{d:.4})", .{ r, g, b, @as(f32, @floatFromInt(a)) / 255 });
        }
    }

    fn writePaint(o: *Out, name: []const u8, p: css.Paint) Error!void {
        try o.property(name);
        switch (p.kind) {
            .none => try o.raw("none"),
            .colour => try o.writeColour(p.colour),
            .context_fill => try o.raw("context-fill"),
            .context_stroke => try o.raw("context-stroke"),
            .url => {
                const url = if (p.url) |u| mem.span(u) else "";
                // Another file's element: its copy's (since 1.79); one
                // not there its fallback, as Chrome 159 paints it, else
                // none.
                if (o.external != null and o.isForeign(url)) {
                    if (try o.foreignOf(url)) |n| {
                        try o.print("url(&quot;#__ext{d}&quot;)", .{n});
                    } else if (p.fallback != .colour) {
                        try o.raw("none");
                        return;
                    }
                    switch (p.fallback) {
                        .not_given => {},
                        .none => try o.raw(" none"),
                        .colour => {
                            try o.raw(" ");
                            try o.writeColour(p.colour);
                        },
                    }
                    return;
                }
                // The fragment alone: the address the page read it
                // against is not the picture's.
                const hash = mem.indexOfScalar(u8, url, '#') orelse url.len;
                // Quoted, in the attribute's own quotes' entity.
                try o.raw("url(&quot;");
                for (url[hash..]) |c| {
                    if (c == '"' or c == '\\' or c < 0x20) continue;
                    try o.escaped(&.{c}, true);
                }
                try o.raw("&quot;)");
                switch (p.fallback) {
                    .not_given => {},
                    .none => try o.raw(" none"),
                    .colour => {
                        try o.raw(" ");
                        try o.writeColour(p.colour);
                    },
                }
                if (hash + 1 < url.len) try o.named.append(o.memory, url[hash + 1 ..]);
            },
        }
    }

    fn lengthValue(o: *Out, lp: css.LengthPercentage) Error!void {
        switch (lp.kind) {
            .length, .expression => try o.print("{d}px", .{lp.px / o.unzoom}),
            .percentage => try o.print("{d}%", .{lp.percent}),
            .both => try o.print("calc({d}px + {d}%)", .{ lp.px / o.unzoom, lp.percent }),
        }
    }

    fn writeLength(o: *Out, name: []const u8, lp: css.LengthPercentage) Error!void {
        try o.property(name);
        try o.lengthValue(lp);
    }

    fn dashes(o: *Out, p: *const css.Painting) Error!void {
        try o.property("stroke-dasharray");
        if (p.dash_count == 0) return o.raw("none");
        for (p.stroke_dasharray.?[0..p.dash_count], 0..) |d, i| {
            if (i > 0) try o.raw(" ");
            try o.lengthValue(d);
        }
    }

    fn paintOrder(o: *Out, p: *const css.Painting) Error!void {
        try o.property("paint-order");
        if (p.paint_order_normal) return o.raw("normal");
        for (p.paint_order, 0..) |part, i| {
            if (i > 0) try o.raw(" ");
            try o.raw(@tagName(part));
        }
    }

    /// A font's properties; its families those Chrome takes in the
    /// language of the `<svg>` (`Units.script`, since 1.65).
    fn writeFont(o: *Out, given: *const css.Font) Error!void {
        var room: [script_families]css.Family = undefined;
        const font = fontIn(given, if (o.units) |u| u.script else .none, &room);
        const f = &font;
        try o.property("font-family");
        for (f.families[0..f.family_count], 0..) |family, i| {
            if (i > 0) try o.raw(",");
            if (family.generic != .none) {
                for (@tagName(family.generic)) |c| try o.bytes.append(o.memory, if (c == '_') '-' else c);
                continue;
            }
            // Quoted: &quot; in the attribute, a backslash before its own.
            try o.raw("&quot;");
            for (mem.span(family.name)) |c| {
                if (c == '\\' or c == '"') try o.raw("\\");
                try o.escaped(&.{c}, true);
            }
            try o.raw("&quot;");
        }
        try o.raw(";font-size:");
        try o.print("{d}px", .{f.size / o.unzoom});
        try o.raw(";font-weight:");
        try o.print("{d}", .{f.weight});
        try o.raw(";font-style:");
        try o.raw(@tagName(f.style.kind));
        if (f.style.kind == .oblique and f.style.angle_given) try o.print(" {d}deg", .{f.style.angle});
    }
};

/// One inline `<svg>` written out as the builder walks what it holds
/// (since 1.59), its drawn `<foreignObject>`s found on the way and what
/// it draws around them cut into slices.
///
/// The walk: `init` with the root; for each element under it `admits`,
/// before it is styled - false: neither it nor what it holds is styled
/// or written, and the walk passes over it -; the element styled,
/// `enter`; when the walk leaves it, `leave`; its text `text`. `enter`
/// gives `.foreign` for a drawn foreignObject: the builder makes its box
/// and the boxes of what it holds, which this walk passes over, then
/// calls `leave` for it. `finish` at the end.
///
/// **Which foreignObjects are drawn**, as Chrome 158 draws them: those
/// that are a part of the rendered tree - each element they are in an
/// `<svg>`, `<g>`, `<a>` or `<switch>`, none of them nor they `display:
/// none` (`display: contents` on the foreignObject too), the
/// conditional processing attributes of each holding (`conditionsHold`)
/// -, and in a `<switch>` its first child of SVG's that holds them,
/// whatever its `display`. One in a `<defs>`, `<symbol>`, `<pattern>`,
/// `<mask>`, `<clipPath>`, `<marker>`, `<text>`, a shape, `<title>`,
/// `<desc>`, `<metadata>` or `<view>` is not, and what a `<use>` draws
/// of one draws nothing of it. A `<switch>` whose choice holds one, or
/// is no element svg.datatype draws (`isGraphic`, a foreignObject) -
/// which it would pass over for the next -, is decided here, not by
/// svg.datatype: written as a `<g>` with that child alone, its
/// conditional processing attributes left out. Every
/// foreignObject is written empty.
///
/// **Slices.** Where it has drawn foreignObjects, the svg is drawn as
/// SVG paints, in document order: each foreignObject one item between
/// the graphics before and after it (`Written.items`). The graphics of
/// a stretch of document order between two foreignObjects - or before
/// the first, after the last, or where a group around one begins or
/// ends - are a slice: the whole file with each graphic of the other
/// stretches wrapped in a `<g style="display:none">` (wrapping, not
/// hiding the graphic itself, keeps a `<use>` of it drawing); a stretch
/// without graphics has none. An element that holds a foreignObject and
/// is less opaque, blended or isolated is drawn as a group by the page
/// (`.open`, `.close`) around what it holds, and has its `opacity`,
/// `mix-blend-mode` and `isolation` undone in the slices. Past
/// `max_slices` slices, all graphics are one slice - the whole file -
/// drawn first, the foreignObjects after it in their groups.
///
/// **Clips, masks and filters** (since 1.61). Such an element's - and a
/// foreignObject's own - `clip-path` and `mask` by a `#` address and a
/// `filter` list the page runs are drawn by the page too, around all it
/// holds (`Group`): its filter list as primitives (`svg_filter`), its
/// clip, mask and filter region as a coverage file - the file again,
/// that element flooded white and all else not drawn -, whose alpha
/// masks the group, and undone in the slices.
pub const Svg = struct {
    out: Out,
    root: *const Node,
    /// The user's languages (`init`).
    languages: []const u8,
    /// The page's index of ids, what the file names found by (since
    /// 1.62); none, and the tree is walked for each.
    ids: ?*svg_filter.Ids = null,
    /// The elements open, the root first.
    frames: List(Frame) = .{},
    /// The SVG elements open but the root, as `ancestors` gives them.
    chain: List(box_mod.SvgAncestor) = .{},
    /// The root and every element written straight into a group drawn,
    /// in document order.
    records: List(Record) = .{},
    /// How many foreignObjects `enter` gave `.foreign` for.
    foreigns: u32 = 0,
    whole: ?[]u8 = null,
    slices: List([]u8) = .{},
    /// The groups' coverage files (`Group.coverage`).
    coverages: List([]u8) = .{},
    items: List(Item) = .{},
    /// The filter primitives and `<filter>`s walked, as they were styled:
    /// what their colours are (`Group.styled`, since 1.61).
    styled: List(box_mod.SvgAncestor) = .{},
    /// The file the pointer finds the graphics in, and those graphics
    /// (`Written.hit`, since 1.62).
    hit_bytes: List(u8) = .{},
    hit_targets: List(pictures_mod.SvgHit.Target) = .{},
    /// The shapes written outside the groups drawn - in a `<defs>`, a
    /// `<symbol>` -, which a use may draw: where their start tags are,
    /// and how they are styled (`hitFile`, since 1.67).
    referenced: List(Referenced) = .{},

    const Referenced = struct { start: usize, tag_end: usize, style: *const css.Style };

    /// The most slices an svg is cut into: past it, all its graphics
    /// are drawn first, its foreignObjects after them.
    pub const max_slices = 8;

    pub const Entered = enum {
        /// Written; what it holds is walked.
        written,
        /// A drawn foreignObject: written empty; what it holds is the
        /// builder's (`ancestors`).
        foreign,
    };

    /// What `finish` gives: the walk's, given back with `deinit`.
    pub const Written = struct {
        /// The whole file as a `data:` address: every graphic drawn,
        /// every foreignObject empty - the svg box's `picture`.
        whole: []u8,
        /// What the svg draws, in order (`box.SvgItem`), where it has
        /// drawn foreignObjects; empty where it has none.
        items: []const Item = &.{},
        /// The file the pointer finds its graphics in (since 1.62).
        hit: Hit,
    };

    /// The file the pointer finds an svg's graphics in (`Written.hit`,
    /// since 1.62): the file written again, each graphic the pointer may
    /// be on - a shape, a `<text>`, an `<image>`, a `<use>` straight in
    /// the root or in a group drawn - drawn in a colour of its own that
    /// names it (`hitColour`), as `pointer-events` says where it is
    /// found: a shape's fill and stroke where they are, a `<text>`'s and
    /// an `<image>`'s box - and a shape's of `bounding-box` - flooded,
    /// what a `<use>` draws flooded where it draws; the rest in none
    /// (`hit_sheet`). Raw: `file[0..split]` the root's start tag and the
    /// sheet, `file[close..]` its end tag, between them what is drawn
    /// moved (`hitAt`). `targets` the graphics, the first
    /// named by the colour numbered 1.
    pub const Hit = struct {
        file: []const u8,
        split: usize,
        close: usize,
        targets: []const pictures_mod.SvgHit.Target,
    };

    pub const Item = union(enum) {
        /// A stretch of the graphics as a `data:` address: the file with
        /// the graphics of the other stretches not drawn. `whole` itself
        /// past `max_slices`.
        slice: []u8,
        /// The foreignObject `enter` gave `.foreign` for this many times
        /// before it, counted from 0.
        foreign: u32,
        /// An element that holds foreignObjects, or a foreignObject
        /// (since 1.61), with effects the page draws (`Group`): what
        /// follows, up to the `close` that matches it, drawn as one
        /// group of them.
        open: Group,
        close,
    };

    /// The effects of an SVG element the page draws around what it
    /// draws of it (`Item.open`, since 1.61), as Chrome 158 draws them
    /// on a group, all it holds - its graphics and the foreignObjects'
    /// content - as one: an element that holds a drawn foreignObject
    /// its `opacity`, `mix-blend-mode` and `isolation`; that element, or
    /// a drawn foreignObject, its `clip-path` and `mask` - a `<clipPath>`
    /// or `<mask>` by its `#` address, a group's basic shape as well -
    /// and a `filter` list that names a `<filter>` the page runs
    /// (`svg_filter.takes`) - a group's list of filter functions as well.
    /// Taken by the page, they are undone in the slices.
    pub const Group = struct {
        /// The element's style, as `enter` was given it.
        style: *const css.Style,
        /// Where it clips, masks or its last `<filter>`'s region cuts
        /// what it draws, as a `data:` address of an SVG file drawn as
        /// the slices are: the element flooded white and the rest not
        /// drawn - its alpha what shows. Null where none does.
        coverage: ?[]u8 = null,
        /// The coverage is its clip alone: what the pointer finds in it
        /// is cut by it too.
        clips: bool = false,
        /// Its `filter` list is the page's.
        filter: bool = false,
        /// A foreignObject's own: its box draws its opacity, blending
        /// and isolation, and its filter functions.
        foreign_object: bool = false,
        /// The foreignObject it is - or the first it holds -, by the
        /// count `Item.foreign` has, and its place among the SVG
        /// elements that one is in (`ancestors`), outermost 0; that
        /// one's count of them for itself: where its user space is
        /// (`svg_space.userSpace`).
        foreign: u32 = 0,
        depth: u32 = 0,
        /// The filter primitives walked, as styled.
        styled: []const box_mod.SvgAncestor = &.{},
    };

    /// What of an element's effects the page draws (`Group`).
    const Taken = packed struct {
        clip: bool = false,
        mask: bool = false,
        filter: bool = false,

        fn any(t: Taken) bool {
            return t.clip or t.mask or t.filter;
        }
    };

    const none = std.math.maxInt(u32);

    const Frame = struct {
        node: *const Node,
        /// What it holds may be drawn: it is a group drawn
        /// (`isGroup`), in one.
        group: bool = false,
        /// A text drawn, or a span in one: its spans have records, for
        /// the pointer to find each (since 1.65).
        text: bool = false,
        /// A drawn foreignObject.
        foreign: bool = false,
        /// A `<switch>` drawn: its child drawn, the first of SVG's whose
        /// conditions hold, or null; decided here where that holds a
        /// foreignObject or is none svg.datatype draws, and written as
        /// a `<g>`.
        switching: bool = false,
        chosen: ?*const Node = null,
        decided: bool = false,
        /// Its record, or `none`.
        record: u32 = none,
    };

    const Record = struct {
        node: *const Node,
        style: *const css.Style,
        /// The record of the group it is in; `none` for the root's.
        parent: u32,
        /// Its bytes in the file, where its `style` attribute ends, and
        /// where its start tag's `>` is.
        start: usize,
        end: usize = 0,
        style_end: usize,
        tag_end: usize = 0,
        /// Its place in `chain`.
        depth: u32 = 0,
        /// A graphic, which a slice of another stretch wraps.
        graphic: bool,
        /// A group less opaque, blended, isolated or with effects the
        /// page takes (`taken`): drawn as a group by the page where it
        /// holds a foreignObject.
        effects: bool,
        /// What of its clip, mask and filter the page draws: for a group,
        /// where it holds a foreignObject; for a foreignObject, always.
        taken: Taken = .{},
        /// It holds a drawn foreignObject.
        holds: bool = false,
        /// The foreignObject's number, or `none`.
        foreign: u32 = none,
        /// The slice it is drawn in, or `none`.
        stretch: u32 = none,
    };

    /// `root`, styled `style`, begun. `languages`: the user's, by
    /// commas, most wanted first, which `systemLanguage` is held
    /// against (`seam.Settings.languages`). `zoom`: its effective zoom
    /// (`Box.zoom`, since 1.62) - one without a `viewBox`, drawn a unit
    /// a pixel, has it as its `zoom` (`Out.root_zoom`, since 1.64; until
    /// then what it holds was in a group scaled by it, its percentages
    /// of its viewport unzoomed), as Chrome 159 draws its user units
    /// zoomed.
    pub fn init(memory: Memory, root: *const Node, style: *const css.Style, languages: []const u8, zoom: f32) Error!Svg {
        var s = Svg{ .out = .{ .memory = memory, .unzoom = zoom }, .root = root, .languages = languages };
        errdefer s.deinit();
        if (zoom != 1 and svg_space.sizedByPage(root)) s.out.root_zoom = zoom;
        try s.out.open(root, style, null, true);
        s.out.unzoom = 1;
        try s.records.append(memory, .{ .node = root, .style = style, .parent = none, .start = 0, .style_end = 0, .tag_end = s.out.bytes.len - 1, .graphic = false, .effects = false });
        // A root whose conditions do not hold draws nothing.
        try s.frames.append(memory, .{ .node = root, .group = conditionsHold(root, languages), .record = 0 });
        return s;
    }

    pub fn deinit(s: *Svg) void {
        const memory = s.out.memory;
        if (s.whole) |w| memory.free(u8, w);
        for (s.slices.items()) |one| memory.free(u8, one);
        s.slices.deinit(memory);
        for (s.coverages.items()) |one| memory.free(u8, one);
        s.coverages.deinit(memory);
        s.styled.deinit(memory);
        s.hit_bytes.deinit(memory);
        s.hit_targets.deinit(memory);
        s.referenced.deinit(memory);
        s.items.deinit(memory);
        s.records.deinit(memory);
        s.chain.deinit(memory);
        s.frames.deinit(memory);
        s.out.deinit();
    }

    fn top(s: *const Svg) Frame {
        return s.frames.items()[s.frames.len - 1];
    }

    /// Whether `node`, an element in the element entered last, is
    /// styled and written: one of SVG's but a `<style>`, not in a
    /// foreignObject, and in a `<switch>` decided here its choice.
    pub fn admits(s: *Svg, node: *const Node) bool {
        if (!isWritten(node) or !holdsWritten(node.parent.?)) return false;
        const up = s.top();
        return !up.decided or up.node != node.parent or node == up.chosen;
    }

    /// An element `admits` let in, styled `style` in its parent's
    /// `parent`: `.foreign` where it is a foreignObject drawn.
    pub fn enter(s: *Svg, node: *const Node, style: *const css.Style, parent: *const css.Style) Error!Entered {
        const memory = s.out.memory;
        const up = s.top();
        const display = style.box.display.box;
        // In a group drawn, its conditions holding - a switch's choice
        // alone in a switch -, not `display: none`.
        const in_group = up.group and up.node == node.parent;
        // A span of a text drawn (since 1.65).
        const in_text = up.text and up.node == node.parent and isSpan(node);
        const holds = if (up.switching) node == up.chosen else conditionsHold(node, s.languages);
        const drawn = in_group and holds and display != .none;
        var frame = Frame{ .node = node };
        frame.text = (drawn and tree.isNamed(node, tree.NS_SVG, "text")) or (in_text and display != .none);
        frame.foreign = drawn and display != .contents and tree.isNamed(node, tree.NS_SVG, "foreignObject");
        frame.group = drawn and isGroup(node);
        if (frame.group and tree.isNamed(node, tree.NS_SVG, "switch")) {
            frame.switching = true;
            frame.chosen = choiceOf(node, s.languages);
            // svg.datatype chooses as Chrome does but for an element it
            // does not draw - a `<math>`, a `<title>` -, which Chrome
            // chooses and draws nothing of.
            frame.decided = if (frame.chosen) |c| holdsForeign(c) or !isGraphic(c) else false;
        }
        const start = s.out.bytes.len;
        try s.out.openAs(node, if (frame.decided) "g" else tree.nameOf(node), style, parent, false, up.decided);
        if (in_group or in_text) {
            frame.record = @intCast(s.records.len);
            const taken = if (frame.group or frame.foreign) takenOf(s.ids, s.root, style, frame.foreign) else Taken{};
            try s.records.append(memory, .{
                .node = node,
                .style = style,
                .parent = up.record,
                .start = start,
                .style_end = s.out.style_end,
                .tag_end = s.out.bytes.len - 1,
                .depth = @intCast(s.chain.len),
                .graphic = !in_text and isGraphic(node),
                .effects = frame.group and (hasEffects(style) or taken.any()),
                .taken = taken,
                .foreign = if (frame.foreign) s.foreigns else none,
            });
        } else if (targetKind(node) == .shape) {
            try s.referenced.append(memory, .{ .start = start, .tag_end = s.out.bytes.len - 1, .style = style });
        }
        // A filter's primitives' colours are as their styles say.
        if (isFilterPart(node)) try s.styled.append(memory, .{ .node = node, .style = style });
        try s.frames.append(memory, frame);
        try s.chain.append(memory, .{ .node = node, .style = style });
        if (!frame.foreign) return .written;
        s.foreigns += 1;
        // Each group it is in holds it.
        const records = s.records.items();
        var at = up.record;
        while (at != none and !records[at].holds) : (at = records[at].parent) records[at].holds = true;
        return .foreign;
    }

    pub fn leave(s: *Svg, node: *const Node) Error!void {
        const frame = s.frames.pop().?;
        _ = s.chain.pop();
        if (frame.decided) try s.out.raw("</g>") else try s.out.close(node);
        if (frame.record != none) s.records.items()[frame.record].end = s.out.bytes.len;
    }

    pub fn text(s: *Svg, node: *const Node) Error!void {
        if (holdsWritten(node.parent.?)) try s.out.characters(node);
    }

    /// The SVG elements open between the root and the foreignObject
    /// `enter` gave `.foreign` for last, outermost first, each with the
    /// style `enter` was given: good until the next `enter` or `leave`.
    pub fn ancestors(s: *Svg) []const box_mod.SvgAncestor {
        const all = s.chain.items();
        return if (s.top().foreign) all[0 .. all.len - 1] else all;
    }

    /// The file finished: what it names outside the root copied in, and
    /// where it has drawn foreignObjects, its slices.
    pub fn finish(s: *Svg) Error!Written {
        try s.out.referenced(s.ids, topOf(s.root));
        try s.out.close(s.root);
        s.whole = try s.out.address();
        if (s.foreigns > 0) try s.cut();
        const hit = try s.hitFile();
        return .{ .whole = s.whole.?, .items = s.items.items(), .hit = hit };
    }

    /// The file the pointer finds the graphics in (`Hit`): the file
    /// with the sheet after the root's start tag, each graphic of a
    /// record given its colour - or none -, the filters that flood the
    /// boxes and what the uses draw before the root's end tag.
    fn hitFile(s: *Svg) Error!Hit {
        const memory = s.out.memory;
        const whole = s.out.bytes.items();
        const records = s.records.items();
        const bytes = &s.hit_bytes;
        bytes.clear();
        s.hit_targets.clear();
        try bytes.reserve(memory, whole.len + whole.len / 4 + hit_sheet.len + 64);
        const root_end = records[0].tag_end + 1;
        var from: usize = 0;
        try hitStyleInto(memory, bytes, whole, &from, 0, records[0].tag_end, "");
        try bytes.appendSlice(memory, whole[from..root_end]);
        from = root_end;
        try bytes.appendSlice(memory, "<style>" ++ hit_sheet ++ "</style>");
        const split = bytes.len;
        var filters: List(u8) = .{};
        defer filters.deinit(memory);
        var own: List(u8) = .{};
        defer own.deinit(memory);
        // The shapes a use may draw, in order with the records.
        const referenced = s.referenced.items();
        var next_referenced: usize = 0;
        for (records[1..]) |*r| {
            while (next_referenced < referenced.len and referenced[next_referenced].start < r.start) : (next_referenced += 1) {
                try referencedInto(memory, bytes, whole, &from, referenced[next_referenced]);
            }
            if (r.foreign != none) continue;
            own.clear();
            const kind = targetKind(r.node);
            // A group is found by its box alone, and drawn as it is
            // otherwise.
            if (kind != .none and (kind != .group or hitParts(r.style, kind).box)) {
                try s.hitDeclarations(&own, &filters, r.node, r.style, kind);
            }
            try hitStyleInto(memory, bytes, whole, &from, r.start, r.tag_end, own.items());
        }
        for (referenced[next_referenced..]) |one| try referencedInto(memory, bytes, whole, &from, one);
        const close_at = whole.len - (tree.nameOf(s.root).len + 3);
        try bytes.appendSlice(memory, whole[from..close_at]);
        try bytes.appendSlice(memory, filters.items());
        const close = bytes.len;
        try bytes.appendSlice(memory, whole[close_at..]);
        return .{ .file = bytes.items(), .split = split, .close = close, .targets = s.hit_targets.items() };
    }

    /// A graphic's declarations in the file the pointer finds it in,
    /// into `own`, each after a `;`: its colour where the pointer finds
    /// it - its number the next in `hit_targets` -, its filter into
    /// `filters` where its box or what it draws is flooded; where it is
    /// not found, nothing of it drawn.
    fn hitDeclarations(s: *Svg, own: *List(u8), filters: *List(u8), node: *const Node, style: *const css.Style, kind: TargetKind) Error!void {
        const memory = s.out.memory;
        const parts = hitParts(style, kind);
        const n = s.hit_targets.len + 1;
        if (!(parts.fill or parts.stroke or parts.box) or n > max_targets) {
            // A text's spans not found are drawn as nothing, in their
            // places, a span in them found as itself.
            try own.appendSlice(memory, switch (kind) {
                .shape, .text, .span => ";fill:none!important;stroke:none!important",
                else => ";display:none!important",
            });
            return;
        }
        try s.hit_targets.append(memory, .{ .node = node, .style = style });
        var room: [7]u8 = undefined;
        const colour = hitColour(@intCast(n), &room);
        var number: [12]u8 = undefined;
        const id = std.fmt.bufPrint(&number, "{d}", .{n}) catch unreachable;
        if (kind == .span) {
            // Its glyphs' cells, in its own colour, in a picture made so.
            try own.appendSlice(memory, ";visibility:visible!important;fill:");
            try own.appendSlice(memory, colour);
            try own.appendSlice(memory, "!important;stroke:none!important");
            return;
        }
        if (kind == .shape and !parts.box) {
            try own.appendSlice(memory, ";visibility:visible!important;fill:");
            try own.appendSlice(memory, if (parts.fill) colour else "none");
            try own.appendSlice(memory, "!important;stroke:");
            try own.appendSlice(memory, if (parts.stroke) colour else "none");
            try own.appendSlice(memory, "!important");
            return;
        }
        // Its box flooded whatever it draws: drawn in the colour, so that
        // it is drawn at all.
        if (kind == .shape or kind == .text) {
            try own.appendSlice(memory, ";fill:");
            try own.appendSlice(memory, colour);
            try own.appendSlice(memory, "!important;stroke:none!important");
        }
        // A group's own visibility its graphics inherit: left as it is.
        try own.appendSlice(memory, if (kind == .use or kind == .group) ";filter:url(#" ++ hit_id else ";visibility:visible!important;filter:url(#" ++ hit_id);
        try own.appendSlice(memory, id);
        try own.appendSlice(memory, ")!important");
        try filters.appendSlice(memory, "<filter id=\"" ++ hit_id);
        try filters.appendSlice(memory, id);
        // A box flooded: the box of what it draws; what a use draws
        // flooded where it draws, in a region past all it may draw.
        try filters.appendSlice(memory, if (kind == .use)
            "\" filterUnits=\"userSpaceOnUse\" x=\"-1000000\" y=\"-1000000\" width=\"2000000\" height=\"2000000\" color-interpolation-filters=\"sRGB\"><feFlood flood-opacity=\"1\" flood-color=\""
        else
            "\" x=\"0\" y=\"0\" width=\"1\" height=\"1\" color-interpolation-filters=\"sRGB\"><feFlood flood-opacity=\"1\" flood-color=\"");
        try filters.appendSlice(memory, colour);
        // A group's box under what it holds.
        try filters.appendSlice(memory, switch (kind) {
            .use => "\"/><feComposite in2=\"SourceAlpha\" operator=\"in\"/></filter>",
            .group => "\"/><feMerge><feMergeNode/><feMergeNode in=\"SourceGraphic\"/></feMerge></filter>",
            else => "\"/></filter>",
        });
    }

    /// What is drawn in order, before its slices are made: a group by
    /// its record.
    const Step = union(enum) { slice: u32, foreign: u32, open: u32, close };

    /// The items: the graphics given their stretches, the groups that
    /// hold foreignObjects opened and closed around what they hold.
    fn cut(s: *Svg) Error!void {
        const memory = s.out.memory;
        var steps: List(Step) = .{};
        defer steps.deinit(memory);
        var count = try s.plan(&steps, true);
        if (count > max_slices) {
            // All in one, the foreignObjects after it.
            steps.clear();
            count = try s.plan(&steps, false);
            try s.items.append(memory, .{ .slice = s.whole.? });
        } else {
            var j: u32 = 0;
            while (j < count) : (j += 1) {
                const one = try s.sliceOf(j);
                s.slices.append(memory, one) catch |err| {
                    memory.free(u8, one);
                    return err;
                };
            }
        }
        for (steps.items()) |step| try s.items.append(memory, switch (step) {
            .slice => |j| .{ .slice = s.slices.items()[j] },
            .foreign => |i| .{ .foreign = i },
            .open => |r| .{ .open = try s.groupOf(r) },
            .close => .close,
        });
    }

    /// The group of record `i`, its coverage file made where it needs
    /// one.
    fn groupOf(s: *Svg, i: u32) Error!Group {
        const memory = s.out.memory;
        const records = s.records.items();
        const r = records[i];
        var g = Group{ .style = r.style, .filter = r.taken.filter, .foreign_object = r.foreign != none, .depth = r.depth, .styled = s.styled.items() };
        // The first foreignObject it is or holds.
        var k = i;
        while (k < records.len and (k == i or records[k].start < r.end)) : (k += 1) {
            if (records[k].foreign != none) {
                g.foreign = records[k].foreign;
                break;
            }
        }
        const top_node = topOf(s.root);
        const cut_by_filter = r.taken.filter and svg_filter.lastNamed(s.ids, top_node, filterList(s.ids, r.style)) != null;
        if (r.taken.clip or r.taken.mask or cut_by_filter) {
            const one = try s.coverageOf(i);
            s.coverages.append(memory, one) catch |err| {
                memory.free(u8, one);
                return err;
            };
            g.coverage = one;
            g.clips = r.taken.clip and !r.taken.mask and !cut_by_filter;
        }
        return g;
    }

    /// The steps, `sliced` with the stretches of graphics between them;
    /// how many stretches have graphics.
    fn plan(s: *Svg, steps: *List(Step), sliced: bool) Error!u32 {
        const memory = s.out.memory;
        const records = s.records.items();
        // The groups open that hold foreignObjects, the root first.
        var open: List(u32) = .{};
        defer open.deinit(memory);
        try open.append(memory, 0);
        var count: u32 = 0;
        var graphics = false;
        for (records[1..], 1..) |*r, i| {
            // What a graphic holds is drawn with it.
            if (!records[r.parent].holds) continue;
            while (open.last().? != r.parent) {
                const done = open.pop().?;
                if (!records[done].effects) continue;
                try s.endStretch(steps, &count, &graphics);
                try steps.append(memory, .close);
            }
            if (r.foreign != none) {
                try s.endStretch(steps, &count, &graphics);
                // Its own clip, mask and filter around it.
                const own = r.taken.any();
                if (own) try steps.append(memory, .{ .open = @intCast(i) });
                try steps.append(memory, .{ .foreign = r.foreign });
                if (own) try steps.append(memory, .close);
            } else if (r.holds) {
                if (r.effects) {
                    try s.endStretch(steps, &count, &graphics);
                    try steps.append(memory, .{ .open = @intCast(i) });
                }
                try open.append(memory, @intCast(i));
            } else if (r.graphic and sliced) {
                r.stretch = count;
                graphics = true;
            }
        }
        while (open.len > 1) {
            const done = open.pop().?;
            if (!records[done].effects) continue;
            try s.endStretch(steps, &count, &graphics);
            try steps.append(memory, .close);
        }
        try s.endStretch(steps, &count, &graphics);
        return count;
    }

    fn endStretch(s: *Svg, steps: *List(Step), count: *u32, graphics: *bool) Error!void {
        if (!graphics.*) return;
        try steps.append(s.out.memory, .{ .slice = count.* });
        count.* += 1;
        graphics.* = false;
    }

    /// Slice `j` as a `data:` address: the file with the graphics of the
    /// other stretches wrapped in a group not displayed, and the groups
    /// the page draws given none of their effects.
    fn sliceOf(s: *Svg, j: u32) Error![]u8 {
        const memory = s.out.memory;
        const whole = s.out.bytes.items();
        var bytes: List(u8) = .{};
        defer bytes.deinit(memory);
        try bytes.reserve(memory, whole.len + whole.len / 4);
        var from: usize = 0;
        for (s.records.items()[1..]) |*r| {
            if (r.holds and r.effects) {
                var undo: List(u8) = .{};
                defer undo.deinit(memory);
                try undone(memory, &undo, r, r.taken);
                try styleInto(memory, &bytes, whole, &from, r, undo.items());
            } else if (r.stretch != none and r.stretch != j) {
                try bytes.appendSlice(memory, whole[from..r.start]);
                try bytes.appendSlice(memory, "<g style=\"display:none\">");
                try bytes.appendSlice(memory, whole[r.start..r.end]);
                try bytes.appendSlice(memory, "</g>");
                from = r.end;
            }
        }
        try bytes.appendSlice(memory, whole[from..]);
        return addressOf(memory, bytes.items());
    }

    /// The id of the filter a coverage file floods its element with.
    const cover_id = "poweros-cover";

    /// Record `e`'s coverage file as a `data:` address (`Group.coverage`):
    /// the file with the element flooded white by a filter whose region
    /// is that of the last `<filter>` its list names, where the page runs
    /// it, else one past all it draws - a foreignObject, which draws
    /// nothing in a picture, as a group of a rectangle of its box -,
    /// clipped and masked as it is where the page takes those; the
    /// elements it is in drawn with none of their effects, and the
    /// graphics not in it nor holding it not at all.
    fn coverageOf(s: *Svg, e: u32) Error![]u8 {
        const memory = s.out.memory;
        const whole = s.out.bytes.items();
        const records = s.records.items();
        const element = &records[e];
        var bytes: List(u8) = .{};
        defer bytes.deinit(memory);
        try bytes.reserve(memory, whole.len + whole.len / 4 + 512);
        var own: List(u8) = .{};
        defer own.deinit(memory);
        try ownCover(memory, &own, element);
        var from: usize = 0;
        for (records[1..], 1..) |*r, i| {
            if (r.start < from) continue;
            if (i == e) {
                if (element.foreign == none) {
                    try styleInto(memory, &bytes, whole, &from, r, own.items());
                    continue;
                }
                // The foreignObject as a group of its attributes - its
                // transform, its clip, its mask - around a rectangle of
                // its box.
                try bytes.appendSlice(memory, whole[from..r.start]);
                try bytes.appendSlice(memory, "<g");
                const attributes = r.start + 1 + tree.nameOf(r.node).len;
                if (r.style_end > 0) {
                    try bytes.appendSlice(memory, whole[attributes..r.style_end]);
                    try bytes.appendSlice(memory, own.items());
                    try bytes.appendSlice(memory, whole[r.style_end..r.tag_end]);
                } else {
                    try bytes.appendSlice(memory, whole[attributes..r.tag_end]);
                    try bytes.appendSlice(memory, " style=\"");
                    try bytes.appendSlice(memory, own.items()[1..]);
                    try bytes.appendSlice(memory, "\"");
                }
                try bytes.appendSlice(memory, "><rect");
                try rectOf(memory, &bytes, r.node, r.style);
                try bytes.appendSlice(memory, " style=\"fill:#fff;stroke:none;opacity:1;visibility:visible;display:inline\"/></g>");
                from = r.end;
                continue;
            }
            // Those it is in: none of their effects.
            if (r.start <= element.start and element.end <= r.end) {
                var undo: List(u8) = .{};
                defer undo.deinit(memory);
                try undone(memory, &undo, r, .{ .clip = true, .mask = true, .filter = true });
                try styleInto(memory, &bytes, whole, &from, r, undo.items());
                continue;
            }
            // What it holds: flooded with it.
            if (element.start <= r.start and r.end <= element.end) continue;
            if (!r.graphic) continue;
            try bytes.appendSlice(memory, whole[from..r.start]);
            try bytes.appendSlice(memory, "<g style=\"display:none\">");
            try bytes.appendSlice(memory, whole[r.start..r.end]);
            try bytes.appendSlice(memory, "</g>");
            from = r.end;
        }
        // The flood, in the root before its end tag.
        const close_at = whole.len - (tree.nameOf(s.root).len + 3);
        try bytes.appendSlice(memory, whole[from..close_at]);
        try bytes.appendSlice(memory, "<filter id=\"" ++ cover_id ++ "\"");
        const top_node = topOf(s.root);
        const last = if (element.taken.filter) svg_filter.lastNamed(s.ids, top_node, filterList(s.ids, element.style)) else null;
        if (last) |f| {
            for ([_][]const u8{ "x", "y", "width", "height", "filterUnits" }) |name| {
                const value = tree.attributeValue(f, name) orelse continue;
                try bytes.appendSlice(memory, " ");
                try bytes.appendSlice(memory, name);
                try bytes.appendSlice(memory, "=\"");
                try escapeInto(memory, &bytes, value);
                try bytes.appendSlice(memory, "\"");
            }
        } else try bytes.appendSlice(memory, " filterUnits=\"userSpaceOnUse\" x=\"-1000000\" y=\"-1000000\" width=\"2000000\" height=\"2000000\"");
        try bytes.appendSlice(memory, "><feFlood flood-color=\"#fff\" flood-opacity=\"1\"/></filter>");
        try bytes.appendSlice(memory, whole[close_at..]);
        return addressOf(memory, bytes.items());
    }
};

/// The `width` and `height` an SVG element `name` is given by its style,
/// where it is one they are geometry properties of - a rect, an image,
/// a foreignObject, an svg - and they are a length or a percentage (not
/// `auto`, which leaves its attribute's); null for the others.
fn geometryOf(name: []const u8, style: ?*const css.Style) [2]?css.LengthPercentage {
    const none = [2]?css.LengthPercentage{ null, null };
    const s = style orelse return none;
    for ([_][]const u8{ "rect", "image", "foreignObject", "svg" }) |one| {
        if (mem.eql(u8, name, one)) break;
    } else return none;
    var out = none;
    for ([2]css.Size{ s.box.width, s.box.height }, 0..) |size, i| {
        if (size.kind != .length_percentage) continue;
        if (size.value.kind == .length or size.value.kind == .percentage) out[i] = size.value;
    }
    return out;
}

/// Whether an attribute `attribute` of an SVG element `element` is one
/// of SVG 2's geometry properties (since 1.79), as Chrome 159 maps them
/// - and svg.datatype 1.28 (`styles.zig`'s `isGeometry`): `x` and `y`
/// of a rect, an image, a foreignObject, an svg and a use, `cx` and `cy`
/// of a circle and an ellipse, `r` of a circle, `rx` and `ry` of a rect
/// and an ellipse, `d` of a path.
fn isGeometry(element: []const u8, attribute: []const u8) bool {
    const Of = struct { []const u8, []const []const u8 };
    const table = [_]Of{
        .{ "x", &.{ "rect", "image", "foreignObject", "svg", "use" } },
        .{ "y", &.{ "rect", "image", "foreignObject", "svg", "use" } },
        .{ "cx", &.{ "circle", "ellipse" } },
        .{ "cy", &.{ "circle", "ellipse" } },
        .{ "r", &.{"circle"} },
        .{ "rx", &.{ "rect", "ellipse" } },
        .{ "ry", &.{ "rect", "ellipse" } },
        .{ "d", &.{"path"} },
    };
    for (table) |entry| {
        if (!mem.eql(u8, entry[0], attribute)) continue;
        for (entry[1]) |one| {
            if (mem.eql(u8, one, element)) return true;
        }
        return false;
    }
    return false;
}

/// Whether an attribute `attribute` of an SVG element `element` is a
/// rect's or an image's `width` or `height` (since 1.79): a hint as
/// Chrome 159 maps it, written back as its style has it (`geometryOf`).
fn isSizeOfShape(element: []const u8, attribute: []const u8) bool {
    return (mem.eql(u8, element, "rect") or mem.eql(u8, element, "image")) and (mem.eql(u8, attribute, "width") or mem.eql(u8, attribute, "height"));
}

/// Whether the file is given a geometry property of an element `element`
/// its style `s` has (`Out.geometryInto`) in place of its attribute: one
/// of a shape, an image or a use - not of a foreignObject, which the page
/// places by its attributes (`svg_space.zig`), nor of an svg inside, which
/// Chrome 159 draws by its attributes too -, and not
/// `calc()` of more than a percentage and a length.
fn geometryWritten(element: []const u8, attribute: []const u8, s: *const css.Style) bool {
    if (!isGeometry(element, attribute) or mem.eql(u8, element, "foreignObject") or mem.eql(u8, element, "svg")) return false;
    const sh = s.shape;
    const lp = if (mem.eql(u8, attribute, "x")) sh.x else if (mem.eql(u8, attribute, "y")) sh.y else if (mem.eql(u8, attribute, "cx")) sh.cx else if (mem.eql(u8, attribute, "cy")) sh.cy else if (mem.eql(u8, attribute, "r")) sh.r else if (mem.eql(u8, attribute, "rx")) (if (sh.rx_auto) return true else sh.rx) else if (mem.eql(u8, attribute, "ry")) (if (sh.ry_auto) return true else sh.ry) else return true;
    return lp.kind != .expression;
}

/// The attributes of an SVG element `element` that are lengths, or
/// lists of them, whose units `Out.lengthsInto` works out: of a filter
/// primitive its subregion's alone - its `dx` and `dy`, and a light
/// source's `x` and `y`, are numbers, a unit making them none.
fn isLengthAttribute(element: []const u8, name: []const u8) bool {
    if (mem.startsWith(u8, element, "fe")) {
        if (mem.eql(u8, element, "fePointLight") or mem.eql(u8, element, "feSpotLight")) return false;
        for ([_][]const u8{ "x", "y", "width", "height" }) |one| {
            if (mem.eql(u8, name, one)) return true;
        }
        return false;
    }
    for ([_][]const u8{ "x", "y", "width", "height", "rx", "ry", "cx", "cy", "r", "x1", "y1", "x2", "y2", "fx", "fy", "fr", "dx", "dy", "refX", "refY", "markerWidth", "markerHeight", "startOffset", "textLength" }) |one| {
        if (mem.eql(u8, name, one)) return true;
    }
    return false;
}

/// A length as an attribute writes it: its number and its unit, empty
/// for none.
const Length = struct {
    number: f32,
    unit: []const u8,

    fn of(token: []const u8) ?Length {
        var end: usize = 0;
        if (end < token.len and (token[end] == '+' or token[end] == '-')) end += 1;
        while (end < token.len and (std.ascii.isDigit(token[end]) or token[end] == '.')) end += 1;
        // An exponent, where a digit follows its `e`: not `em`, `ex`.
        if (end + 1 < token.len and (token[end] == 'e' or token[end] == 'E')) {
            var at = end + 1;
            if (token[at] == '+' or token[at] == '-') at += 1;
            if (at < token.len and std.ascii.isDigit(token[at])) {
                end = at;
                while (end < token.len and std.ascii.isDigit(token[end])) end += 1;
            }
        }
        const number = std.fmt.parseFloat(f32, token[0..end]) catch return null;
        if (!std.math.isFinite(number)) return null;
        return .{ .number = number, .unit = token[end..] };
    }
};

/// What CSS's units of the page are worth in an inline `<svg>`'s
/// attributes (`Out.units`, since 1.64), in CSS pixels unzoomed - its
/// user units, the root's `zoom` zooming them (`Out.root_zoom`): the root
/// element's font's, the viewport's; an element's own font's measures
/// asked of the page's fonts (`font_hook`), as css.library asks them -
/// since 1.65 in the families of the language's script, and its normal
/// line its face's (`css.FontMetrics.line_spacing`), as Chrome has them.
pub const Units = struct {
    /// The root element's font: `rem`, `rex`, `rcap`, `rch`, `ric` and
    /// `rlh` - its size, its measures - unzoomed.
    rem: f32 = 16,
    root_measures: [4]f32 = .{ 8, 11.2, 8, 16 },
    rlh: f32 = 19.2,
    /// The viewport's width and height.
    viewport: [2]f32 = .{ 0, 0 },
    font_hook: ?*const css.FontHook = null,
    /// The script of the `<svg>`'s language (`langfont.zig`, since 1.65):
    /// its text is written in the families Chrome takes for it
    /// (`Out.writeFont`), and its units of a font measured in them.
    script: langfont.Script = .none,

    /// Units for a page: its root element's style `root` - unzoomed by
    /// its own `zoom`, its effective zoom -, its viewport; `scripts` the
    /// root element's language's and the `<svg>`'s.
    pub fn of(root: ?*const css.Style, viewport: [2]f32, font_hook: ?*const css.FontHook, scripts: [2]langfont.Script) Units {
        var u = Units{ .viewport = viewport, .font_hook = font_hook, .script = scripts[1] };
        const r = root orelse return u;
        const z: f32 = if (r.box.zoom > 0) r.box.zoom else 1;
        u.rem = r.font.size / z;
        const m = u.measuresIn(r.font, scripts[0]);
        u.rlh = m[4] / z;
        for (&u.root_measures, m[0..4]) |*one, v| one.* = v / z;
        return u;
    }

    /// `ex`, `cap`, `ch`, `ic` and `lh` of a font in the families of
    /// `script`, as the page's fonts measure it; as css.library has them
    /// where they cannot.
    fn measuresIn(u: *const Units, font: *const css.Font, script: langfont.Script) [5]f32 {
        const size = font.size;
        var out = [5]f32{ size / 2, size * 0.7, size / 2, size, lineHeightOf(font, 0) };
        const hook = u.font_hook orelse return out;
        var room: [script_families]css.Family = undefined;
        const asked = fontIn(font, script, &room);
        var got = css.FontMetrics{};
        if (!hook.function(hook, &asked, size, &got)) return out;
        if (got.x_height > 0) out[0] = got.x_height;
        if (got.cap_height > 0) out[1] = got.cap_height;
        if (got.zero_advance > 0) out[2] = got.zero_advance;
        if (got.ideograph_advance > 0) out[3] = got.ideograph_advance;
        out[4] = lineHeightOf(font, got.line_spacing);
        return out;
    }

    /// What one of `unit` is worth in an element styled `style`; null
    /// for a unit svg.datatype takes as it is - none, `%`, `px` and the
    /// other absolute ones - or one not known.
    fn factor(u: *const Units, unit: []const u8, style: *const css.Style) ?f32 {
        const eq = std.ascii.eqlIgnoreCase;
        const font = style.font;
        if (eq(unit, "em")) return font.size;
        if (eq(unit, "lh")) return u.measuresIn(font, u.script)[4];
        if (eq(unit, "rem")) return u.rem;
        if (eq(unit, "rlh")) return u.rlh;
        const own_names = [_][]const u8{ "ex", "cap", "ch", "ic" };
        for (own_names, 0..) |name, k| {
            if (eq(unit, name)) return u.measuresIn(font, u.script)[k];
        }
        const root_names = [_][]const u8{ "rex", "rcap", "rch", "ric" };
        for (root_names, 0..) |name, k| {
            if (eq(unit, name)) return u.root_measures[k];
        }
        // The viewport's, the small, large and dynamic alike.
        var view = unit;
        if (view.len == 3 or view.len == 5) {
            if (std.ascii.toLower(view[0]) == 's' or std.ascii.toLower(view[0]) == 'l' or std.ascii.toLower(view[0]) == 'd') view = view[1..];
        }
        const w = u.viewport[0] / 100;
        const h = u.viewport[1] / 100;
        const vertical = style.text.writing_mode != .horizontal_tb;
        if (eq(view, "vw")) return w;
        if (eq(view, "vh")) return h;
        if (eq(view, "vi")) return if (vertical) h else w;
        if (eq(view, "vb")) return if (vertical) w else h;
        if (eq(view, "vmin")) return @min(w, h);
        if (eq(view, "vmax")) return @max(w, h);
        return null;
    }
};

/// A font's line height, as css.library works `lh` out: for `normal`
/// its face's normal line `spacing` (since 1.65), 1.2 times its size
/// where that is not known (0).
fn lineHeightOf(font: *const css.Font, spacing: f32) f32 {
    return switch (font.line_height.kind) {
        .normal => if (spacing > 0) spacing else font.size * 1.2,
        .number => font.size * font.line_height.value,
        .length => font.line_height.value,
    };
}

/// The most families of a font taken into the families of a script
/// (`fontIn`): those past them are left out.
const script_families = 33;

/// `font` with the families Chrome takes for it in a language of
/// `script` (`langfont.familiesFor`), in `room`; `font` itself for none.
fn fontIn(font: *const css.Font, script: langfont.Script, room: *[script_families]css.Family) css.Font {
    var own = font.*;
    if (script == .none) return own;
    const families = font.families[0..@min(font.family_count, (script_families - 1) / 2)];
    own.families = room;
    own.family_count = @intCast(langfont.familiesFor(families, script, room));
    return own;
}

/// The most graphics the pointer finds in one svg: as many as the
/// colours `hitColour` gives.
pub const max_targets = (1 << 15) - 1;

/// The id of the filters of the file the pointer finds the graphics in,
/// before each one's number.
const hit_id = "poweros-hit-";

/// What every element of the file the pointer finds the graphics in is
/// drawn with (`Svg.Hit`): opaque, unfiltered, unmasked, unblended, with
/// no markers - Chrome 159 finds none of those -, every edge sharp, so
/// that a pixel is one graphic's colour or none.
pub const hit_sheet = "*{opacity:1!important;fill-opacity:1!important;stroke-opacity:1!important;filter:none!important;" ++
    "mask:none!important;mix-blend-mode:normal!important;isolation:auto!important;marker-start:none!important;" ++
    "marker-mid:none!important;marker-end:none!important;shape-rendering:crispEdges!important;text-rendering:optimizeSpeed!important}";

/// How the pointer finds a graphic (`Svg.Hit`): a shape by its fill and
/// stroke; a text and an image by their boxes; a span of a text - a
/// `tspan`, a `textPath`, a `tref`, an `a` in a text - by its glyphs'
/// cells, as svg.datatype 1.21 draws them (`PDTA_HitBoxes`, since 1.65);
/// a use by what it draws; a group by its box, where it is of
/// `pointer-events: bounding-box`.
const TargetKind = enum { none, shape, text, span, image, use, group };

fn targetKind(node: *const Node) TargetKind {
    const name = tree.nameOf(node);
    for ([_][]const u8{ "rect", "circle", "ellipse", "line", "polyline", "polygon", "path" }) |one| {
        if (mem.eql(u8, name, one)) return .shape;
    }
    if (mem.eql(u8, name, "text")) return .text;
    for ([_][]const u8{ "tspan", "textPath", "tref" }) |one| {
        if (mem.eql(u8, name, one)) return .span;
    }
    if (mem.eql(u8, name, "a") and inText(node)) return .span;
    if (mem.eql(u8, name, "image")) return .image;
    if (mem.eql(u8, name, "use")) return .use;
    return if (isGroup(node)) .group else .none;
}

/// Whether an SVG element is one a text's characters are laid out in -
/// a span of a text, where it is in one.
fn isSpan(node: *const Node) bool {
    if (node.kind != tree.ELEMENT or node.space != tree.NS_SVG) return false;
    const name = tree.nameOf(node);
    for ([_][]const u8{ "tspan", "textPath", "tref", "a" }) |one| {
        if (mem.eql(u8, name, one)) return true;
    }
    return false;
}

/// Whether an element is in a `<text>` of its svg.
fn inText(node: *const Node) bool {
    var at = node.parent;
    while (at) |up| : (at = up.parent) {
        if (up.kind != tree.ELEMENT or up.space != tree.NS_SVG) return false;
        const name = tree.nameOf(up);
        if (mem.eql(u8, name, "text")) return true;
        if (mem.eql(u8, name, "svg")) return false;
    }
    return false;
}

/// What of a graphic the pointer finds, as Chrome 159 has its
/// `pointer-events` (Blink's `PointerEventsHitRules`): its fill, its
/// stroke, or its box. A text and an image are found by their boxes
/// where either part is; an image's parts whatever its paints, a use's
/// wherever it is not `none`.
const Parts = struct { fill: bool = false, stroke: bool = false, box: bool = false };

fn hitParts(style: *const css.Style, kind: TargetKind) Parts {
    const visible = style.text.visibility == .visible;
    const p = style.painting;
    const image = kind == .image or kind == .use;
    const fill_painted = image or p.fill.kind != .none;
    const stroke_painted = image or p.stroke.kind != .none;
    var out: Parts = switch (style.layout.pointer_events) {
        .none => return .{},
        .bounding_box => return .{ .box = true },
        .auto, .visiblepainted => .{ .fill = visible and fill_painted, .stroke = visible and stroke_painted },
        .visiblefill => .{ .fill = visible },
        .visiblestroke => .{ .stroke = visible },
        .visible => .{ .fill = visible, .stroke = visible },
        .painted => .{ .fill = fill_painted, .stroke = stroke_painted },
        .fill => .{ .fill = true },
        .stroke => .{ .stroke = true },
        .all => .{ .fill = true, .stroke = true },
    };
    if (kind == .group) {
        // By its box alone.
        out = .{};
    } else if (kind == .use) {
        // What it draws is found as it is drawn.
        out = .{ .box = true };
    } else if (kind != .shape) {
        out = .{ .box = out.fill or out.stroke };
    }
    return out;
}

/// The colour numbered `n` - 1 up to `max_targets` -, as `#rrggbb`: five
/// bits of the number in each of red, green and blue, each the middle of
/// eight values, so that a value a little off still names it
/// (`numberOf`).
pub fn hitColour(n: u32, room: *[7]u8) []const u8 {
    const digits = "0123456789abcdef";
    room[0] = '#';
    for (0..3) |i| {
        const shift: u5 = @intCast(10 - 5 * i);
        const v: u8 = @intCast(((n >> shift) & 31) * 8 + 4);
        room[1 + 2 * i] = digits[v >> 4];
        room[2 + 2 * i] = digits[v & 15];
    }
    return room;
}

/// The number of the colour of a pixel - alpha, red, green, blue, not
/// premultiplied -, as `hitColour` gave it; null for a pixel less than
/// half opaque, and for none.
pub fn numberOf(argb: u32) ?u32 {
    if (argb >> 24 < 128) return null;
    const r = (argb >> 16) & 0xFF;
    const g = (argb >> 8) & 0xFF;
    const b = argb & 0xFF;
    const n = (r >> 3) << 10 | (g >> 3) << 5 | (b >> 3);
    return if (n == 0) null else n;
}

/// The graphic of an inline `<svg>` at (`x`, `y`) of its content box,
/// `width` by `height`, all in 64ths, as Chrome 159 finds it
/// (`Svg.Hit`, since 1.62): the one whose colour the pixel there is in
/// the file `hit` keeps, drawn at that size moved - its user units
/// through its `viewBox` - so that a pixel's middle is the point's
/// place, of the two pictures (`hit_slack`) the one drawn later where
/// both have one. Made the first time it is looked in at a size and a
/// place in a pixel, by `pictures`; null where the point is on none, or
/// the file cannot be drawn.
pub fn hitAt(memory: Memory, pictures: *pictures_mod.Pictures, hit: *pictures_mod.SvgHit, width: i32, height: i32, x: i32, y: i32) ?pictures_mod.SvgHit.Target {
    if (hit.targets.len == 0 or width <= 0 or height <= 0) return null;
    const phase = [2]i32{ @mod(x, 64), @mod(y, 64) };
    if (hit.size[0] != width or hit.size[1] != height or hit.phase[0] != phase[0] or hit.phase[1] != phase[1]) {
        hit.size = .{ width, height };
        hit.phase = phase;
        for (&hit.pictures, [2]f32{ -hit_slack, hit_slack }) |*picture, slack| {
            picture.* = hitPicture(memory, pictures, hit, width, height, phase, slack) catch null;
        }
    }
    // Of the graphics either finds there, the one drawn last.
    var found: u32 = 0;
    for (numbersAt(pictures, hit, width, height, x, y)) |n| found = @max(found, n);
    // None: a point on a graphic's corner exactly - which Chrome finds
    // it at, its edges all holding their points - is in neither
    // picture, a pixel there being a quarter covered; the graphic whose
    // corner it is found by the pixels round it (since 1.64).
    if (found == 0) found = cornerAt(pictures, hit, width, height, x, y);
    // Nor is the point of a sharper corner, an eighth covered at 45
    // degrees (since 1.67).
    if (found == 0) found = wedgeAt(pictures, hit, width, height, x, y);
    if (found == 0) return null;
    return hit.targets[found - 1];
}

/// The graphics `hit`'s two pictures find at (`x`, `y`), in 64ths: the
/// numbers of their colours there, 0 for none.
fn numbersAt(pictures: *pictures_mod.Pictures, hit: *pictures_mod.SvgHit, width: i32, height: i32, x: i32, y: i32) [2]u32 {
    var out: [2]u32 = .{ 0, 0 };
    for (hit.pictures, &out) |one, *n| {
        const picture = one orelse continue;
        const got = numberOf(pictures.pixelAt(picture, width, height, x, y)) orelse continue;
        if (got <= hit.targets.len) n.* = got;
    }
    return out;
}

/// The graphic whose corner is at (`x`, `y`), in 64ths, the point found
/// in neither of `hit`'s pictures - a pixel there a quarter covered, an
/// edge's half; 0 for none. A graphic that reaches right of a point and
/// down from it, its square corner there, has the pixels right of the
/// point's, below it and between them covered past half in one picture
/// or the other - each axis's edge moved towards the point in one
/// (`hit_slack`) -, and not those two right and one up, nor one left and
/// two down, which a straight edge past the point would have; and so for
/// each of the four ways: the graphic found so, the one drawn last of
/// those that are. A sharper corner is not found.
fn cornerAt(pictures: *pictures_mod.Pictures, hit: *pictures_mod.SvgHit, width: i32, height: i32, x: i32, y: i32) u32 {
    var found: u32 = 0;
    for ([2]i32{ -64, 64 }) |dx| {
        for ([2]i32{ -64, 64 }) |dy| {
            const across = numbersAt(pictures, hit, width, height, x + dx, y);
            const down = numbersAt(pictures, hit, width, height, x, y + dy);
            const both = numbersAt(pictures, hit, width, height, x + dx, y + dy);
            const far_across = numbersAt(pictures, hit, width, height, x + 2 * dx, y - dy);
            const far_down = numbersAt(pictures, hit, width, height, x - dx, y + 2 * dy);
            for (across) |n| {
                if (n == 0 or n <= found) continue;
                const has = struct {
                    fn of(pair: [2]u32, one: u32) bool {
                        return pair[0] == one or pair[1] == one;
                    }
                }.of;
                if (has(down, n) and has(both, n) and !has(far_across, n) and !has(far_down, n)) found = n;
            }
        }
    }
    return found;
}

/// The graphic whose corner of 45 degrees is at (`x`, `y`), in 64ths,
/// the point found in neither of `hit`'s pictures; 0 for none. Its two
/// edges go from the point one of the 8 ways round - left - and the next
/// - down and left -: of the 8 pixels round the point's, those two
/// found, as points on an edge are, and no other; of the 16 round them,
/// those two steps along each edge and the one between, inside, and no
/// other - as none is where the point is a step off an edge, beside
/// another corner. The one drawn last of those found so. Chrome finds a
/// graphic at every point of its edges (Skia's `SkPath::contains`), its
/// corners too (since 1.67).
fn wedgeAt(pictures: *pictures_mod.Pictures, hit: *pictures_mod.SvgHit, width: i32, height: i32, x: i32, y: i32) u32 {
    const ways = [8][2]i32{ .{ 1, 0 }, .{ 1, 1 }, .{ 0, 1 }, .{ -1, 1 }, .{ -1, 0 }, .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 } };
    const has = struct {
        fn of(pair: [2]u32, one: u32) bool {
            return pair[0] == one or pair[1] == one;
        }
    }.of;
    var near: [8][2]u32 = undefined;
    for (ways, &near) |w, *n| n.* = numbersAt(pictures, hit, width, height, x + 64 * w[0], y + 64 * w[1]);
    var far: [16][2]u32 = undefined;
    var far_at: [16][2]i32 = undefined;
    var count: usize = 0;
    var dy: i32 = -2;
    while (dy <= 2) : (dy += 1) {
        var dx: i32 = -2;
        while (dx <= 2) : (dx += 1) {
            if (@max(@abs(dx), @abs(dy)) != 2) continue;
            far_at[count] = .{ dx, dy };
            far[count] = numbersAt(pictures, hit, width, height, x + 64 * dx, y + 64 * dy);
            count += 1;
        }
    }
    var found: u32 = 0;
    for (0..8) |k| {
        const kb = (k + 1) % 8;
        const a = ways[k];
        const b = ways[kb];
        candidates: for (near[k]) |n| {
            if (n == 0 or n <= found) continue;
            for (near, 0..) |pair, i| {
                if (has(pair, n) != (i == k or i == kb)) continue :candidates;
            }
            for (far, far_at) |pair, d| {
                const along = (d[0] == 2 * a[0] and d[1] == 2 * a[1]) or (d[0] == 2 * b[0] and d[1] == 2 * b[1]) or (d[0] == a[0] + b[0] and d[1] == a[1] + b[1]);
                if (has(pair, n) != along) continue :candidates;
            }
            found = n;
        }
    }
    return found;
}

/// How far each of a hit's two pictures has what it draws moved from
/// where its pixels' middles are the points looked for, in pixels: one
/// up and left, one down and right, an edge on such a point found on
/// both sides (`hitAt`). More than vector.library's unsmoothed edges
/// are moved (1/256).
const hit_slack: f32 = 1.0 / 32.0;

/// The picture of `hit`'s file drawn into a content box `width` by
/// `height`, in 64ths, what it draws moved so that each pixel's middle
/// is a point `phase` 64ths right of and below a corner of a pixel of
/// the box, and by `slack` pixels more.
fn hitPicture(memory: Memory, pictures: *pictures_mod.Pictures, hit: *const pictures_mod.SvgHit, width: i32, height: i32, phase: [2]i32, slack: f32) Error!?*const pictures_mod.Picture {
    const content = [2]f32{ @as(f32, @floatFromInt(width)) / 64, @as(f32, @floatFromInt(height)) / 64 };
    const m = svg_space.outerMatrix(hit.root, content);
    const det = m.a * m.d - m.b * m.c;
    // The move in pixels, in the root's user space.
    const by = [2]f32{
        0.5 - @as(f32, @floatFromInt(phase[0])) / 64 + slack,
        0.5 - @as(f32, @floatFromInt(phase[1])) / 64 + slack,
    };
    var shift = [2]f32{ 0, 0 };
    if (det != 0 and std.math.isFinite(det)) {
        shift = .{ (m.d * by[0] - m.c * by[1]) / det, (m.a * by[1] - m.b * by[0]) / det };
        if (!std.math.isFinite(shift[0]) or !std.math.isFinite(shift[1])) shift = .{ 0, 0 };
    }
    var bytes: List(u8) = .{};
    defer bytes.deinit(memory);
    try bytes.reserve(memory, hit.file.len + 96);
    try bytes.appendSlice(memory, hit.file[0..hit.split]);
    var room: [160]u8 = undefined;
    try bytes.appendSlice(memory, numeral.bufPrint(&room, "<g transform=\"translate({d},{d})\">", .{ shift[0], shift[1] }) orelse "<g>");
    try bytes.appendSlice(memory, hit.file[hit.split..hit.close]);
    try bytes.appendSlice(memory, "</g>");
    try bytes.appendSlice(memory, hit.file[hit.close..]);
    const address = try addressOf(memory, bytes.items());
    defer memory.free(u8, address);
    return pictures.findHits(address);
}

/// Whether an element is a link SVG's way: an `<a>` with an `href` -
/// XLink's too (since 1.62), as Chrome 159 follows it.
pub fn isLink(node: *const Node) bool {
    return states.svgLinkAddress(node) != null;
}

/// The pictures the page wrote that no box has, and the `SvgHit`s,
/// given back after it is painted (`pictures.Pictures.sweep`), the
/// boxes from `root` looked through for those they have; none where
/// that cannot be done.
pub fn sweep(memory: Memory, pictures: *pictures_mod.Pictures, root: ?*const box_mod.Box) void {
    if (!pictures.unswept) return;
    var used: memory_mod.PointerMap(u8) = .{};
    defer used.deinit(memory);
    var stack: List(*const box_mod.Box) = .{};
    defer stack.deinit(memory);
    if (root) |top| {
        markUsed(memory, top, &used, &stack) catch return;
    }
    pictures.sweep(&used);
}

/// The pictures and `SvgHit`s the boxes from `top` have, into `used`.
fn markUsed(memory: Memory, top: *const box_mod.Box, used: *memory_mod.PointerMap(u8), stack: *List(*const box_mod.Box)) Error!void {
    try stack.append(memory, top);
    while (stack.pop()) |b| {
        if (b.picture) |p| try used.put(memory, p, 1);
        for (b.svg_items) |item| switch (item) {
            .slice => |p| try used.put(memory, p, 1),
            .open => |g| if (g.coverage) |p| try used.put(memory, p, 1),
            else => {},
        };
        if (b.svg_hit) |h| {
            try used.put(memory, h, 1);
            for (h.pictures) |one| if (one) |p| try used.put(memory, p, 1);
        }
        if (b.marker) |m| try stack.append(memory, m);
        var child = b.first;
        while (child) |c| : (child = c.next) try stack.append(memory, c);
    }
}

/// What undoes an element's effects in a file - its opacity, blending
/// and isolation, and of its clip, mask and filter those `taken` says -,
/// as declarations each after a `;`, into `out`.
fn undone(memory: Memory, out: *List(u8), r: anytype, taken: anytype) Error!void {
    const box = r.style.box;
    if (box.opacity != 1) try out.appendSlice(memory, ";opacity:1!important");
    if (box.mix_blend_mode != .normal) try out.appendSlice(memory, ";mix-blend-mode:normal!important");
    if (box.isolation != .auto) try out.appendSlice(memory, ";isolation:auto!important");
    if (taken.clip) try out.appendSlice(memory, ";clip-path:none!important");
    if (taken.mask) try out.appendSlice(memory, ";mask:none!important");
    if (taken.filter) try out.appendSlice(memory, ";filter:none!important");
}

/// The declarations that make a coverage file's element (`coverageOf`)
/// its flood: none of its opacity, blending, isolation, nor of the clip
/// and mask the page does not take; shown; its clip and mask as they
/// were computed where they name an element of the page by its address.
fn ownCover(memory: Memory, out: *List(u8), r: anytype) Error!void {
    try out.appendSlice(memory, ";opacity:1!important;mix-blend-mode:normal!important;isolation:auto!important;visibility:visible!important");
    try out.appendSlice(memory, ";filter:url(#" ++ Svg.cover_id ++ ")!important");
    const e = r.style.effects;
    if (!r.taken.clip) {
        try out.appendSlice(memory, ";clip-path:none!important");
    } else if (e.clip_path.kind == .url) {
        if (localAddress(e.clip_path.url)) |a| {
            try out.appendSlice(memory, ";clip-path:url(");
            try escapeInto(memory, out, a);
            try out.appendSlice(memory, ")!important");
        }
    }
    if (!r.taken.mask) {
        try out.appendSlice(memory, ";mask:none!important");
    } else if (maskAddress(r.style)) |a| {
        try out.appendSlice(memory, ";mask:url(");
        try escapeInto(memory, out, a);
        try out.appendSlice(memory, ")!important");
    }
}

/// A foreignObject's box as a rectangle's attributes: its `x` and `y`
/// as they are written, its `width` and `height` as computed.
fn rectOf(memory: Memory, out: *List(u8), node: *const Node, style: *const css.Style) Error!void {
    for ([_][]const u8{ "x", "y" }) |name| {
        const value = tree.attributeValue(node, name) orelse continue;
        try out.appendSlice(memory, " ");
        try out.appendSlice(memory, name);
        try out.appendSlice(memory, "=\"");
        try escapeInto(memory, out, value);
        try out.appendSlice(memory, "\"");
    }
    const sizes = [2]css.Size{ style.box.width, style.box.height };
    for (sizes, [_][]const u8{ " width=\"", " height=\"" }) |size, name| {
        try out.appendSlice(memory, name);
        var room: [64]u8 = undefined;
        const lp = size.value;
        const text: []const u8 = if (size.kind != .length_percentage)
            "0"
        else switch (lp.kind) {
            .percentage => numeral.bufPrint(&room, "{d}%", .{lp.percent}) orelse "0",
            else => numeral.bufPrint(&room, "{d}", .{@max(lp.px, 0)}) orelse "0",
        };
        try out.appendSlice(memory, text);
        try out.appendSlice(memory, "\"");
    }
}

/// Declarations - each after a `;` - put into record `r`'s `style`
/// attribute, or into its start tag as one where it has none: the file
/// up to there copied from `from` into `bytes` first.
fn styleInto(memory: Memory, bytes: *List(u8), whole: []const u8, from: *usize, r: anytype, text: []const u8) Error!void {
    if (text.len == 0) return;
    if (r.style_end > 0) {
        try bytes.appendSlice(memory, whole[from.*..r.style_end]);
        try bytes.appendSlice(memory, text);
        from.* = r.style_end;
    } else {
        try bytes.appendSlice(memory, whole[from.*..r.tag_end]);
        try bytes.appendSlice(memory, " style=\"");
        try bytes.appendSlice(memory, text[1..]);
        try bytes.appendSlice(memory, "\"");
        from.* = r.tag_end;
    }
}

/// `whole` from `from` to the end of the `style` of the element whose
/// start tag is `whole[start..tag_end]` - its `>` at `tag_end` - into
/// `bytes`, its declarations of what is painted alone left out
/// (`withoutPaints`), then `own`'s, each after a `;`: the file the
/// pointer finds the graphics in, the same whatever colour a state
/// gives one, its pictures found again (`Svg.Hit`, since 1.62).
fn hitStyleInto(memory: Memory, bytes: *List(u8), whole: []const u8, from: *usize, start: usize, tag_end: usize, own: []const u8) Error!void {
    // Its `style` is its last attribute, a quote never in a value.
    const tag = whole[start..tag_end];
    if (mem.lastIndexOf(u8, tag, " style=\"")) |at| {
        const value = start + at + 8;
        const end = tag_end - 1;
        if (end >= value and whole[end] == '"' and value >= from.*) {
            try bytes.appendSlice(memory, whole[from.*..value]);
            const before = bytes.len;
            try withoutPaints(memory, bytes, whole[value..end]);
            if (own.len > 0) try bytes.appendSlice(memory, if (bytes.len == before) own[1..] else own);
            from.* = end;
            return;
        }
    }
    if (own.len == 0) return;
    try bytes.appendSlice(memory, whole[from.*..tag_end]);
    try bytes.appendSlice(memory, " style=\"");
    try bytes.appendSlice(memory, own[1..]);
    try bytes.appendSlice(memory, "\"");
    from.* = tag_end;
}

/// A shape a use may draw (`Svg.referenced`) into the file the pointer
/// finds the graphics in: drawn opaque where its fill and its stroke
/// are found - a fill of `transparent` too -, nothing where they are
/// not, so that the use that draws it is found where Chrome 159 finds
/// it, by its shapes' geometry, not by what they show (since 1.67).
fn referencedInto(memory: Memory, bytes: *List(u8), whole: []const u8, from: *usize, one: Svg.Referenced) Error!void {
    if (one.start < from.*) return;
    const parts = hitParts(one.style, .shape);
    const own = if (parts.fill and parts.stroke)
        ";fill:#000!important;stroke:#000!important"
    else if (parts.fill)
        ";fill:#000!important;stroke:none!important"
    else if (parts.stroke)
        ";fill:none!important;stroke:#000!important"
    else
        ";fill:none!important;stroke:none!important";
    try hitStyleInto(memory, bytes, whole, from, one.start, one.tag_end, own);
}

/// The properties of what is painted alone, the shapes as they are
/// whatever they say: left out of the file the pointer finds the
/// graphics in (`hitStyleInto`).
const paint_only = [_][]const u8{
    "fill",            "stroke",         "color",        "fill-opacity",  "stroke-opacity",      "opacity",
    "stop-color",      "stop-opacity",   "flood-color",  "flood-opacity", "lighting-color",      "mix-blend-mode",
    "isolation",       "filter",         "mask",         "paint-order",   "color-interpolation", "color-interpolation-filters",
    "shape-rendering", "text-rendering", "marker-start", "marker-mid",    "marker-end",
};

/// A `style` value as a file has it - escaped - into `out`, its
/// declarations of `paint_only` left out: each to a `;` outside brackets
/// and quotes, an entity - `&quot;` - whole.
fn withoutPaints(memory: Memory, out: *List(u8), text: []const u8) Error!void {
    var at: usize = 0;
    var first = true;
    while (at < text.len) {
        var end = at;
        var depth: u32 = 0;
        var quoted: u8 = 0;
        while (end < text.len) {
            const c = text[end];
            if (c == '&') {
                const semi = mem.indexOfScalarPos(u8, text, end, ';') orelse text.len - 1;
                if (mem.startsWith(u8, text[end..], "&quot;")) {
                    if (quoted == 0) quoted = '"' else if (quoted == '"') quoted = 0;
                }
                end = semi + 1;
                continue;
            }
            if (quoted != 0) {
                if (c == quoted) quoted = 0;
            } else switch (c) {
                '\'' => quoted = '\'',
                '(' => depth += 1,
                ')' => depth -|= 1,
                ';' => if (depth == 0) break,
                else => {},
            }
            end += 1;
        }
        const one = text[at..@min(end, text.len)];
        if (!isPaintOnly(one)) {
            if (!first) try out.append(memory, ';');
            try out.appendSlice(memory, one);
            first = false;
        }
        at = end + 1;
    }
}

fn isPaintOnly(declaration: []const u8) bool {
    const colon = mem.indexOfScalar(u8, declaration, ':') orelse return false;
    const name = mem.trim(u8, declaration[0..colon], " \t\n\r\x0C");
    for (paint_only) |one| {
        if (std.ascii.eqlIgnoreCase(name, one)) return true;
    }
    return false;
}

fn escapeInto(memory: Memory, out: *List(u8), text: []const u8) Error!void {
    for (text) |c| switch (c) {
        '&' => try out.appendSlice(memory, "&amp;"),
        '<' => try out.appendSlice(memory, "&lt;"),
        '>' => try out.appendSlice(memory, "&gt;"),
        '"' => try out.appendSlice(memory, "&quot;"),
        else => try out.append(memory, c),
    };
}

/// An address that names an element of the page, `#id`; null for none
/// or another file's.
fn localAddress(url: ?[*:0]const u8) ?[]const u8 {
    const text = mem.span(url orelse return null);
    return if (text.len >= 2 and text[0] == '#') text else null;
}

/// Whether a mask layer's address names another file's element (since
/// 1.79).
fn foreignMask(style: *const css.Style) bool {
    const e = style.effects;
    const list = (e.mask_images orelse return false)[0..e.mask_image_count];
    for (list) |image| {
        if (image.kind != .url) continue;
        const text = mem.span(image.url orelse continue);
        if (text.len > 0 and text[0] != '#' and mem.indexOfScalar(u8, text, '#') != null) return true;
    }
    return false;
}

/// The first mask layer's address that names an element of the page; null
/// where none does.
fn maskAddress(style: *const css.Style) ?[]const u8 {
    const e = style.effects;
    const list = (e.mask_images orelse return null)[0..e.mask_image_count];
    for (list) |image| {
        if (image.kind != .url) continue;
        if (localAddress(image.url)) |a| return a;
    }
    return null;
}

/// Whether `node`'s attribute `name` is `url(#id)` of `address`
/// (`#id`), quoted or not.
fn namesAddress(node: *const Node, name: []const u8, address: ?[]const u8) bool {
    const want = address orelse return false;
    var v = mem.trim(u8, tree.attributeValue(node, name) orelse return false, " \t\n\r\x0c");
    if (v.len < 5 or !std.ascii.eqlIgnoreCase(v[0..4], "url(") or v[v.len - 1] != ')') return false;
    v = mem.trim(u8, v[4 .. v.len - 1], " \t\n\r\x0c");
    if (v.len >= 2 and (v[0] == '"' or v[0] == '\'') and v[v.len - 1] == v[0]) v = v[1 .. v.len - 1];
    return mem.eql(u8, v, want);
}

/// Whether no mask layer has an image.
fn noMask(style: *const css.Style) bool {
    const e = style.effects;
    const list = (e.mask_images orelse return true)[0..e.mask_image_count];
    for (list) |image| {
        if (image.kind != .none) return false;
    }
    return true;
}

/// Read as the css.library that made them lays them out (`css_lists`,
/// since 1.79).
fn filterList(ids: ?*svg_filter.Ids, style: *const css.Style) css_lists.Filters {
    const b = style.box;
    return css_lists.Filters.of(b.filters, b.filter_count, if (ids) |i| i.wide_filters else true);
}

/// What of an element's clip, mask and filter the page draws around what
/// it draws (`Svg.Group`): a foreignObject's - `foreign_object` -
/// `clip-path` and `mask` by a `#` address, a group's any `clip-path`
/// and `mask` by one; a `filter` list that names `<filter>`s the page
/// runs, a group's list of functions alone as well.
fn takenOf(ids: ?*svg_filter.Ids, root: *const Node, style: *const css.Style, foreign_object: bool) Svg.Taken {
    const clip = style.effects.clip_path;
    var t = Svg.Taken{};
    t.clip = switch (clip.kind) {
        .none => false,
        .url => localAddress(clip.url) != null,
        else => !foreign_object,
    };
    t.mask = maskAddress(style) != null;
    const list = filterList(ids, style);
    if (list.len > 0) {
        const named = for (0..list.len) |i| {
            if (list.at(i).kind == .url) break true;
        } else false;
        t.filter = if (named) svg_filter.takesAll(ids, topOf(root), list, foreign_object) else !foreign_object;
    }
    return t;
}

/// A `<filter>` or a filter primitive, whose style the page reads.
fn isFilterPart(node: *const Node) bool {
    if (node.kind != tree.ELEMENT or node.space != tree.NS_SVG) return false;
    const name = tree.nameOf(node);
    return mem.eql(u8, name, "filter") or (name.len > 2 and mem.startsWith(u8, name, "fe"));
}

/// Bytes as a `data:` address of an SVG file, in base64; the caller
/// frees it.
fn addressOf(memory: Memory, body: []const u8) Error![]u8 {
    const head = "data:image/svg+xml;base64,";
    const encoder = std.base64.standard.Encoder;
    const out = memory.alloc(u8, head.len + encoder.calcSize(body.len)) orelse return error.OutOfMemory;
    @memcpy(out[0..head.len], head);
    _ = encoder.encode(out[head.len..], body);
    return out;
}

/// The elements a foreignObject in them is drawn in, as in a group:
/// `<svg>`, `<g>`, `<a>`, `<switch>`.
fn isGroup(node: *const Node) bool {
    if (node.kind != tree.ELEMENT or node.space != tree.NS_SVG) return false;
    const name = tree.nameOf(node);
    for ([_][]const u8{ "svg", "g", "a", "switch" }) |one| {
        if (mem.eql(u8, name, one)) return true;
    }
    return false;
}

/// The elements svg.datatype draws by themselves, where they are: the
/// shapes, `<text>`, `<image>`, `<use>` and the groups.
fn isGraphic(node: *const Node) bool {
    if (isGroup(node)) return true;
    const name = tree.nameOf(node);
    for ([_][]const u8{ "rect", "circle", "ellipse", "line", "polyline", "polygon", "path", "text", "image", "use" }) |one| {
        if (mem.eql(u8, name, one)) return true;
    }
    return false;
}

/// Whether a group is drawn as one by the page where it holds a
/// foreignObject: less opaque, blended or isolated.
fn hasEffects(style: *const css.Style) bool {
    const b = style.box;
    return b.opacity != 1 or b.mix_blend_mode != .normal or b.isolation != .auto;
}

/// Whether `node` is a foreignObject, or a group that holds one in its
/// groups.
fn holdsForeign(node: *const Node) bool {
    if (tree.isNamed(node, tree.NS_SVG, "foreignObject")) return true;
    if (!isGroup(node)) return false;
    var at = node.first;
    while (at) |n| {
        if (tree.isNamed(n, tree.NS_SVG, "foreignObject")) return true;
        if (isGroup(n) and n.first != null) {
            at = n.first;
            continue;
        }
        // The next: a sibling, or one of a group's above.
        var up: *const Node = n;
        at = null;
        while (up != node) : (up = up.parent.?) {
            if (up.next) |next| {
                at = next;
                break;
            }
        }
    }
    return false;
}

/// A `<switch>`'s child drawn, as Chrome 158 chooses it: its first child
/// of SVG's whose conditions hold - those of one that has them
/// (`isTested`; since 1.61, before any's) -, whatever its `display` and
/// whether or not it is one that draws; text and elements of other
/// namespaces passed over. Null where none.
pub fn choiceOf(node: *const Node, languages: []const u8) ?*const Node {
    var at = node.first;
    while (at) |n| : (at = n.next) {
        if (n.kind != tree.ELEMENT or n.space != tree.NS_SVG) continue;
        if (!isTested(n) or conditionsHold(n, languages)) return n;
    }
    return null;
}

/// Whether Chrome 158 reads an SVG element's conditional processing
/// attributes where a `<switch>` chooses (its `SVGTests`): the graphics
/// and the groups, `<defs>`, `<symbol>`, `<foreignObject>`, a text's
/// parts, `<mask>`, `<pattern>` and the animation elements - not a
/// gradient's, a `<clipPath>`'s, a `<marker>`'s, a `<title>`'s, an
/// unknown one's (since 1.61), as svg.datatype 1.19 has it.
fn isTested(node: *const Node) bool {
    const name = tree.nameOf(node);
    const tested = [_][]const u8{ "svg", "g", "a", "switch", "defs", "symbol", "use", "path", "rect", "circle", "ellipse", "line", "polyline", "polygon", "image", "text", "tspan", "textPath", "foreignObject", "mask", "pattern", "animate", "set", "animateMotion", "animateTransform" };
    for (tested) |one| {
        if (mem.eql(u8, name, one)) return true;
    }
    return false;
}

/// The namespaces `requiredExtensions` may name as Chrome 158 has them:
/// XHTML's and MathML's.
const extensions = [_][]const u8{ "http://www.w3.org/1999/xhtml", "http://www.w3.org/1998/Math/MathML" };

const space_characters = " \t\n\r\x0C";

/// Whether an element's conditional processing attributes hold (SVG 2's
/// 5.7, as Chrome 158 has them): `requiredExtensions` none, or a list
/// of XHTML's and MathML's namespaces - their addresses exactly -, an
/// empty one not; `systemLanguage` none, or a list by commas of which a
/// language's primary subtag is one of `languages`', in any case, an
/// empty one not; `requiredFeatures` whatever it says (since 1.59).
pub fn conditionsHold(node: *const Node, languages: []const u8) bool {
    if (tree.attributeValue(node, "requiredExtensions")) |list| {
        var words = mem.tokenizeAny(u8, list, space_characters);
        var any = false;
        while (words.next()) |word| {
            if (!mem.eql(u8, word, extensions[0]) and !mem.eql(u8, word, extensions[1])) return false;
            any = true;
        }
        if (!any) return false;
    }
    const list = tree.attributeValue(node, "systemLanguage") orelse return true;
    var tags = mem.splitScalar(u8, list, ',');
    while (tags.next()) |tag| {
        if (speaks(languages, mem.trim(u8, tag, space_characters))) return true;
    }
    return false;
}

/// Whether one of `languages` - by commas - has `tag`'s primary subtag.
fn speaks(languages: []const u8, tag: []const u8) bool {
    const wanted = primarySubtag(tag);
    if (wanted.len == 0) return false;
    var own = mem.splitScalar(u8, languages, ',');
    while (own.next()) |one| {
        if (std.ascii.eqlIgnoreCase(primarySubtag(mem.trim(u8, one, space_characters)), wanted)) return true;
    }
    return false;
}

fn primarySubtag(tag: []const u8) []const u8 {
    return tag[0 .. mem.indexOfScalar(u8, tag, '-') orelse tag.len];
}

/// The conditional processing attributes, left out of a `<switch>`'s
/// choice that is written in a `<g>`.
fn isConditional(name: []const u8) bool {
    return mem.eql(u8, name, "requiredExtensions") or mem.eql(u8, name, "systemLanguage") or mem.eql(u8, name, "requiredFeatures");
}

/// The most elements outside the subtree copied in for its references.
pub const max_referenced = 64;

/// The root's attributes that are its box's: drawn by the page around
/// the picture, not again in it.
fn isEffect(name: []const u8) bool {
    const effects = [_][]const u8{ "opacity", "filter", "clip-path", "mask", "style" };
    for (effects) |e| {
        if (mem.eql(u8, e, name)) return true;
    }
    return false;
}

fn samePaint(a: css.Paint, b: css.Paint) bool {
    if (a.kind != b.kind) return false;
    return switch (a.kind) {
        .colour => a.colour.argb == b.colour.argb,
        .url => a.fallback == b.fallback and a.colour.argb == b.colour.argb and
            (a.url == null and b.url == null or a.url != null and b.url != null and mem.eql(u8, mem.span(a.url.?), mem.span(b.url.?))),
        else => true,
    };
}

fn isZero(lp: css.LengthPercentage) bool {
    return lp.px == 0 and lp.percent == 0 and lp.expression == null;
}

fn sameLength(a: css.LengthPercentage, b: css.LengthPercentage) bool {
    return a.kind == b.kind and a.px == b.px and a.percent == b.percent and a.expression == b.expression;
}

fn sameDashes(a: *const css.Painting, b: *const css.Painting) bool {
    if (a.dash_count != b.dash_count) return false;
    if (a.dash_count == 0) return true;
    for (a.stroke_dasharray.?[0..a.dash_count], b.stroke_dasharray.?[0..b.dash_count]) |x, y| {
        if (!sameLength(x, y)) return false;
    }
    return true;
}

fn samePaintOrder(a: *const css.Painting, b: *const css.Painting) bool {
    return a.paint_order_normal == b.paint_order_normal and mem.eql(css.PaintOrderPart, &a.paint_order, &b.paint_order);
}

fn sameFont(a: *const css.Font, b: *const css.Font) bool {
    if (a == b) return true;
    if (a.size != b.size or a.weight != b.weight or a.style.kind != b.style.kind or a.style.angle != b.style.angle) return false;
    if (a.family_count != b.family_count) return false;
    for (a.families[0..a.family_count], b.families[0..b.family_count]) |x, y| {
        if (x.generic != y.generic or !mem.eql(u8, mem.span(x.name), mem.span(y.name))) return false;
    }
    return true;
}

/// The element of the page from `top` whose id is `id`, in the page's
/// order, the tree walked; null where there is none.
pub const byId = svg_filter.byId;

/// The region of an SVG `<mask>` laid on an HTML box `width` by `height`
/// CSS pixels (`maskFile`): its `x`, `y`, `width` and `height` - of the
/// box, or in its pixels with `maskUnits="userSpaceOnUse"`; -10 %, -10 %,
/// 120 % and 120 % of the box where not given -, from its border box's
/// corner: across, down, wide, high, 4096 pixels each way at most.
pub fn maskRegion(mask: *const Node, width: f32, height: f32) [4]f32 {
    const user = std.ascii.eqlIgnoreCase(mem.trim(u8, tree.attributeValue(mask, "maskUnits") orelse "", " \t\r\n"), "userSpaceOnUse");
    const names = [4][]const u8{ "x", "y", "width", "height" };
    const defaults = [4]f32{ -0.1, -0.1, 1.2, 1.2 };
    var out: [4]f32 = undefined;
    for (names, defaults, 0..) |name, default, i| {
        const side = if (i % 2 == 0) width else height;
        out[i] = default * side;
        const text = mem.trim(u8, tree.attributeValue(mask, name) orelse continue, " \t\r\n");
        if (mem.endsWith(u8, text, "%")) {
            const v = std.fmt.parseFloat(f32, text[0 .. text.len - 1]) catch continue;
            out[i] = v / 100 * side;
        } else {
            const v = std.fmt.parseFloat(f32, if (mem.endsWith(u8, text, "px")) text[0 .. text.len - 2] else text) catch continue;
            out[i] = if (user) v else v * side;
        }
        if (!std.math.isFinite(out[i])) out[i] = default * side;
    }
    out[2] = std.math.clamp(out[2], 0, 4096);
    out[3] = std.math.clamp(out[3], 0, 4096);
    out[0] = std.math.clamp(out[0], -4096, 4096);
    out[1] = std.math.clamp(out[1], -4096, 4096);
    return out;
}

/// The file of an SVG `<mask>` of the page laid on an HTML box
/// (`mask-image: url(#id)`, since 1.74) over its region `region`
/// (`maskRegion`), as a `data:` address the caller frees: a white
/// rectangle over the region masked by it - the mask, with what it
/// names, written as the page has it -, its user units the box's pixels
/// from its border box's corner, its bounding box the border box (CSS
/// Masking 1's for a box that is not SVG's); as `luminance` says where
/// given (a layer's `mask-mode`), else as its `mask-type` says. What it
/// shows is the mask's coverage.
pub fn maskFile(memory: Memory, ids: ?*svg_filter.Ids, mask: *const Node, id: []const u8, region: [4]f32, luminance: ?bool) Error![]u8 {
    var o = Out{ .memory = memory };
    defer o.deinit();
    try o.print("<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"{d}\" height=\"{d}\" viewBox=\"{d} {d} {d} {d}\">", .{ region[2], region[3], region[0], region[1], region[2], region[3] });
    if (luminance) |l| {
        try o.raw("<style>mask{mask-type:");
        try o.raw(if (l) "luminance" else "alpha");
        try o.raw(" !important}</style>");
    }
    try o.raw("<defs>");
    try o.subtree(mask);
    try o.raw("</defs>");
    try o.referenced(ids, topOf(mask));
    try o.print("<rect x=\"{d}\" y=\"{d}\" width=\"{d}\" height=\"{d}\" fill=\"#fff\" mask=\"url(#", .{ region[0], region[1], region[2], region[3] });
    try o.escaped(id, true);
    try o.raw(")\"/></svg>");
    return o.address();
}

/// The page's top: the node above every other `node` is in.
pub fn topOf(node: *const Node) *const Node {
    var at = node;
    while (at.parent) |p| at = p;
    return at;
}

test "numbers written in full however long they are (1.55): a matrix of six floats near 1e-45, 48 bytes each, kept whole, not dropped from too little room" {
    var o = Out{ .memory = memory_mod.test_memory };
    defer o.deinit();
    try o.raw("x");
    const tiny: f32 = -1e-45;
    try o.print("matrix({d},{d},{d},{d},{d},{d})", .{ tiny, tiny, tiny, tiny, tiny, tiny });
    const one = "-0." ++ "0" ** 44 ++ "1";
    try std.testing.expectEqualStrings("xmatrix(" ++ one ++ "," ++ one ++ "," ++ one ++ "," ++ one ++ "," ++ one ++ "," ++ one ++ ")", o.bytes.items());
    try o.print("{d}%", .{@as(f64, 1e-300)});
    try std.testing.expect(std.mem.endsWith(u8, o.bytes.items(), "1%") and o.bytes.len > 300);
}

/// A style's `text-shadow` list (`Out.textShadows`).
fn shadowsOf(s: *const css.Style) []const css.Shadow {
    const e = s.effects;
    return if (e.text_shadows) |list| list[0..e.text_shadow_count] else &.{};
}

fn sameShadows(a: []const css.Shadow, b: []const css.Shadow) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (!std.meta.eql(x, y)) return false;
    }
    return true;
}
