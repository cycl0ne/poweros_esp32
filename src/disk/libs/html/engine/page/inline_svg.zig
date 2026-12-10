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
//! box's, and are not written into the picture again.
//!
//! **References.** An element outside the subtree named by a `#` address
//! - a `<use>` of a sprite's `<symbol>`, a gradient of another `<svg>` -
//! is copied into a `<defs>` at the end, with what it holds, its
//! attributes as they are (`Out.referenced`).

const std = @import("std");
const mem = std.mem;
const numeral = @import("numeral");
const sdk = @import("sdk");
const css = sdk.css;

const tree = @import("../tree.zig");
const memory_mod = @import("../memory.zig");

const Node = tree.Node;
const Memory = memory_mod.Memory;
const Error = memory_mod.Error;
const List = memory_mod.List;

/// The presentation attributes SVG 1.1 and 2 have, which svg.datatype
/// reads (`styles.zig`'s `hint_names`): each the property it is a hint
/// of, by the same name.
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
    "glyph-orientation-vertical",  "transform-origin",
};

pub const max_hints = 24;

/// The hints an SVG element's presentation attributes give the cascade
/// - `xml:space` as `white-space` -, as many as `into` holds; the
/// outermost `<svg>`'s `width` and `height` too, as Blink maps them onto
/// its box's.
pub fn hintsOf(node: *const Node, into: *[max_hints]css.Hint) usize {
    const outer = tree.isNamed(node, tree.NS_SVG, "svg") and (node.parent == null or node.parent.?.space != tree.NS_SVG);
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
        if (outer and (mem.eql(u8, name, "width") or mem.eql(u8, name, "height"))) {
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
        const name = tree.nameOf(node);
        try o.raw("<");
        try o.raw(name);
        if (root) try o.raw(" xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\"");
        for (tree.attributesOf(node)) |*a| {
            const local = mem.span(a.name);
            const value = a.value[0..a.length];
            switch (a.space) {
                tree.NS_NONE => {
                    if (style != null and mem.eql(u8, local, "style")) continue;
                    if (root and isEffect(local)) continue;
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
            if (o.bytes.len == before and own == null) o.bytes.len = mark else try o.raw("\"");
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
        const head = "data:image/svg+xml;base64,";
        const encoder = std.base64.standard.Encoder;
        const body = o.bytes.items();
        const out = o.memory.alloc(u8, head.len + encoder.calcSize(body.len)) orelse return error.OutOfMemory;
        @memcpy(out[0..head.len], head);
        _ = encoder.encode(out[head.len..], body);
        return out;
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
