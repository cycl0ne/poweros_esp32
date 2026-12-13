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
//! attribute for. The root keeps its `width`, `height` and `viewBox` for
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
const memory_mod = @import("../memory.zig");
const box_mod = @import("box.zig");
const svg_filter = @import("svg_filter.zig");
const svg_space = @import("svg_space.zig");

const Node = tree.Node;
const Memory = memory_mod.Memory;
const Error = memory_mod.Error;
const List = memory_mod.List;

/// The presentation attributes SVG 1.1 and 2 have, which svg.datatype
/// reads (`styles.zig`'s `hint_names`): each the property it is a hint
/// of, by the same name. `pointer-events` too (since 1.59), which only
/// the page reads, where it finds what a point hits.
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
    "kerning",                     "direction",           "unicode-bidi",            "text-orientation",
    "glyph-orientation-vertical",  "transform-origin",    "pointer-events",
};

pub const max_hints = 24;

/// The hints an SVG element's presentation attributes give the cascade
/// - `xml:space` as `white-space` -, as many as `into` holds; the
/// outermost `<svg>`'s `width` and `height` too, as Blink maps them onto
/// its box's - one straight in a `<foreignObject>` is outermost too
/// (since 1.59) -, and a `<foreignObject>`'s `width`, `height` and
/// `text-overflow` (since 1.59), as Blink maps them: its `x` and `y`
/// are its attributes alone.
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
        if ((outer or foreign) and (mem.eql(u8, name, "width") or mem.eql(u8, name, "height")) or
            foreign and mem.eql(u8, name, "text-overflow"))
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

    pub fn deinit(o: *Out) void {
        o.bytes.deinit(o.memory);
        o.ids.deinit(o.memory);
        o.named.deinit(o.memory);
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
        for (tree.attributesOf(node)) |*a| {
            const local = mem.span(a.name);
            const value = a.value[0..a.length];
            switch (a.space) {
                tree.NS_NONE => {
                    if (style != null and mem.eql(u8, local, "style")) continue;
                    if (root and isEffect(local)) continue;
                    if (unsized and (mem.eql(u8, local, "width") or mem.eql(u8, local, "height"))) continue;
                    if (chosen and isConditional(local)) continue;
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
            try o.escaped(value, true);
            try o.raw("\"");
            try o.noteAttribute(a.space, local, value);
        }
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
            if (mem.indexOfScalar(u8, inside, '#')) |hash| {
                if (hash + 1 < inside.len) try o.named.append(o.memory, inside[hash + 1 ..]);
            }
        }
    }

    /// The elements outside the subtree its `#` addresses name, found in
    /// the page from `top` and written into a `<defs>` with what they
    /// hold - and those they name in turn, up to `max_referenced`.
    pub fn referenced(o: *Out, top: *const Node) Error!void {
        var written: usize = 0;
        var i: usize = 0;
        var opened = false;
        while (i < o.named.len and written < max_referenced) : (i += 1) {
            const id = o.named.items()[i];
            if (o.has(id)) continue;
            const found = byId(top, id) orelse {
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
        if (root) return;
        // Not inherited: against the initial values.
        const sh = s.shape;
        if (sh.stop_color.argb != initial_shape.stop_color.argb or given(node, "stop-color")) try o.colourOf("stop-color", sh.stop_color);
        if (sh.stop_opacity != 1 or given(node, "stop-opacity")) try o.writeNumber("stop-opacity", sh.stop_opacity);
        if (sh.flood_color.argb != initial_shape.flood_color.argb or given(node, "flood-color")) try o.colourOf("flood-color", sh.flood_color);
        if (sh.flood_opacity != 1 or given(node, "flood-opacity")) try o.writeNumber("flood-opacity", sh.flood_opacity);
        if (sh.lighting_color.argb != initial_shape.lighting_color.argb or given(node, "lighting-color")) try o.colourOf("lighting-color", sh.lighting_color);
        if (s.box.opacity != 1 or given(node, "opacity")) try o.writeNumber("opacity", s.box.opacity);
        if (s.box.display.box == .none) try o.writeKeyword("display", "none");
        if (sh.vector_effect != .none or given(node, "vector-effect")) try o.writeKeyword("vector-effect", @tagName(sh.vector_effect));
        if (s.box.mix_blend_mode != .normal) try o.writeKeyword("mix-blend-mode", @tagName(s.box.mix_blend_mode));
        if (s.box.isolation != .auto) try o.writeKeyword("isolation", @tagName(s.box.isolation));
        // Its transform: CSS's, over its attribute, which is written as
        // it is; the origin an element of SVG's has, 0 0, as `look.svg`
        // gives it.
        const e = s.effects;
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

    fn colourOf(o: *Out, name: []const u8, c: css.Colour) Error!void {
        try o.property(name);
        try o.writeColour(c);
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
                // The fragment alone: the address the page read it
                // against is not the picture's.
                const url = if (p.url) |u| mem.span(u) else "";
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
            .length, .expression => try o.print("{d}px", .{lp.px}),
            .percentage => try o.print("{d}%", .{lp.percent}),
            .both => try o.print("calc({d}px + {d}%)", .{ lp.px, lp.percent }),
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

    fn writeFont(o: *Out, f: *const css.Font) Error!void {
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
        try o.print("{d}px", .{f.size});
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
    /// against (`seam.Settings.languages`).
    pub fn init(memory: Memory, root: *const Node, style: *const css.Style, languages: []const u8) Error!Svg {
        var s = Svg{ .out = .{ .memory = memory }, .root = root, .languages = languages };
        errdefer s.deinit();
        try s.out.open(root, style, null, true);
        try s.records.append(memory, .{ .node = root, .style = style, .parent = none, .start = 0, .style_end = 0, .graphic = false, .effects = false });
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
        const holds = if (up.switching) node == up.chosen else conditionsHold(node, s.languages);
        const drawn = in_group and holds and display != .none;
        var frame = Frame{ .node = node };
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
        if (in_group) {
            frame.record = @intCast(s.records.len);
            const taken = if (frame.group or frame.foreign) takenOf(s.root, style, frame.foreign) else Taken{};
            try s.records.append(memory, .{
                .node = node,
                .style = style,
                .parent = up.record,
                .start = start,
                .style_end = s.out.style_end,
                .tag_end = s.out.bytes.len - 1,
                .depth = @intCast(s.chain.len),
                .graphic = isGraphic(node),
                .effects = frame.group and (hasEffects(style) or taken.any()),
                .taken = taken,
                .foreign = if (frame.foreign) s.foreigns else none,
            });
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
        try s.out.referenced(topOf(s.root));
        try s.out.close(s.root);
        s.whole = try s.out.address();
        if (s.foreigns > 0) try s.cut();
        return .{ .whole = s.whole.?, .items = s.items.items() };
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
        const cut_by_filter = r.taken.filter and svg_filter.lastNamed(top_node, filterList(r.style)) != null;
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
        const last = if (element.taken.filter) svg_filter.lastNamed(top_node, filterList(element.style)) else null;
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

fn filterList(style: *const css.Style) []const css.Filter {
    const b = style.box;
    return (b.filters orelse return &.{})[0..b.filter_count];
}

/// What of an element's clip, mask and filter the page draws around what
/// it draws (`Svg.Group`): a foreignObject's - `foreign_object` -
/// `clip-path` and `mask` by a `#` address, a group's any `clip-path`
/// and `mask` by one; a `filter` list that names `<filter>`s the page
/// runs, a group's list of functions alone as well.
fn takenOf(root: *const Node, style: *const css.Style, foreign_object: bool) Svg.Taken {
    const clip = style.effects.clip_path;
    var t = Svg.Taken{};
    t.clip = switch (clip.kind) {
        .none => false,
        .url => localAddress(clip.url) != null,
        else => !foreign_object,
    };
    t.mask = maskAddress(style) != null;
    const list = filterList(style);
    if (list.len > 0) {
        const named = for (list) |f| {
            if (f.kind == .url) break true;
        } else false;
        t.filter = if (named) svg_filter.takesAll(topOf(root), list, foreign_object) else !foreign_object;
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
/// order; null where there is none.
pub fn byId(top: *const Node, id: []const u8) ?*const Node {
    var at: ?*const Node = top;
    while (at) |n| {
        if (n.kind == tree.ELEMENT) {
            if (tree.attributeValue(n, "id")) |v| {
                if (mem.eql(u8, v, id)) return n;
            }
        }
        if (n.first) |child| {
            at = child;
            continue;
        }
        var up: ?*const Node = n;
        at = null;
        while (up) |u| : (up = u.parent) {
            if (u == top) break;
            if (u.next) |next| {
                at = next;
                break;
            }
        }
    }
    return null;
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
