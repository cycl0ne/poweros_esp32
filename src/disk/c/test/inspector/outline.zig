// SPDX-License-Identifier: MIT
//! The document the Inspector styles while there is no html.library to
//! read one: an outline, one element a line, each indented under its
//! parent and written as a CSS compound selector is.
//!
//!   html[lang=en]
//!     body.page
//!       h1#top "A heading"
//!       ul
//!         li.odd:hover "one"
//!         li "two"
//!       svg|svg[viewBox="0 0 10 10"]
//!         svg|circle[r=4]
//!
//! - A line's indent against the lines before it says where it goes:
//!   deeper than the line before, it is that one's child; as deep as an
//!   earlier one, that one's sibling. A space and a tab count one each.
//! - The element is its name - `svg|` or `math|` before it puts it in
//!   SVG's or MathML's namespace, an HTML one's is put in lower case -,
//!   then any of `#id`, `.class`, `[name]`, `[name=value]`,
//!   `[name="value"]`, `:state` (a state selectors ask about: `:hover`,
//!   `:focus-visible`, `:checked` ...) and `:state(name)`, a custom state.
//! - `"text"` after it is text in the element, which is then not
//!   `:empty`; the text is not styled.
//! - `[lang=...]` is also the element's language, `[dir=rtl]` makes it
//!   and what is in it right to left (`[dir=ltr]` left to right again),
//!   and `[style="..."]` holds its style attribute's declarations. An
//!   `a` or `area` with an `href` is a `:link`.
//! - A line whose first character after the indent is `//` is a comment,
//!   and an empty line is nothing.
//!
//! Pure: what it reads goes into memory from the allocator it is given,
//! all of it given back with the allocator's.

const std = @import("std");
const css = @import("sdk").css;

pub const svg_namespace = "http://www.w3.org/2000/svg";
pub const mathml_namespace = "http://www.w3.org/1998/Math/MathML";

/// The pseudo-elements a node's style is asked for, in `Pseudo`'s order.
pub const pseudo_count = @typeInfo(css.Pseudo).@"enum".fields.len;

/// One element of the outline, and what the walk leaves on it.
pub const Node = struct {
    element: css.Element,
    /// The line as written, from its name to the end of its selector
    /// part.
    label: []const u8,
    /// Its text, empty when it has none.
    text: []const u8 = "",
    /// `style`'s declarations as written, empty when it has none.
    style_text: []const u8 = "",
    parent: ?*Node = null,
    first: ?*Node = null,
    next: ?*Node = null,
    /// 0 at the top.
    depth: u16 = 0,
    /// The line it is on, from 1.
    line: u32 = 0,
    /// The style the walk made, and its pseudo-elements' that have one.
    style: ?*const css.Style = null,
    pseudo: [pseudo_count]?*const css.Style = @splat(null),
    /// The selector being tried matches it.
    matched: bool = false,
};

pub const Document = struct {
    /// Every element in document order: a node's children follow it.
    nodes: []Node,

    /// The first element at the top; the others at the top follow it as
    /// its `next`.
    pub fn first(d: Document) ?*Node {
        return if (d.nodes.len > 0) &d.nodes[0] else null;
    }
};

/// Where the outline cannot be read, and why.
pub const Problem = struct {
    line: u32 = 0,
    column: u32 = 0,
    what: []const u8 = "",
};

pub const Error = error{ OutOfMemory, Syntax };

/// The most classes, attributes or custom states one element may have.
const most = 64;

/// The outline `text` read into a document. On `error.Syntax` `problem`
/// says where and why.
pub fn read(allocator: std.mem.Allocator, text: []const u8, problem: *Problem) Error!Document {
    var lines: usize = 1;
    for (text) |c| {
        if (c == '\n') lines += 1;
    }
    const nodes = try allocator.alloc(Node, lines);
    var count: usize = 0;
    // The open elements, each with its indent.
    var open: [256]struct { indent: usize, node: *Node } = undefined;
    var depth: usize = 0;
    var line_number: u32 = 0;
    var last_top: ?*Node = null;
    var each = std.mem.splitScalar(u8, text, '\n');
    while (each.next()) |line| {
        line_number += 1;
        var indent: usize = 0;
        while (indent < line.len and (line[indent] == ' ' or line[indent] == '\t')) indent += 1;
        const content = std.mem.trimEnd(u8, line[indent..], " \t\r");
        if (content.len == 0 or std.mem.startsWith(u8, content, "//")) continue;
        while (depth > 0 and open[depth - 1].indent >= indent) depth -= 1;
        if (depth == open.len) {
            problem.* = .{ .line = line_number, .column = @intCast(indent + 1), .what = "nested too deep" };
            return error.Syntax;
        }
        const node = &nodes[count];
        count += 1;
        node.* = .{ .element = .{ .name = "" }, .label = content, .line = line_number, .depth = @intCast(depth) };
        try readElement(allocator, node, content, indent, problem);
        if (depth > 0) {
            const parent = open[depth - 1].node;
            node.parent = parent;
            appendChild(parent, node);
        } else {
            if (last_top) |previous| previous.next = node;
            last_top = node;
        }
        open[depth] = .{ .indent = indent, .node = node };
        depth += 1;
    }
    const document = Document{ .nodes = nodes[0..count] };
    finish(document);
    return document;
}

fn appendChild(parent: *Node, child: *Node) void {
    if (parent.first) |first_child| {
        var last = first_child;
        while (last.next) |next| last = next;
        last.next = child;
    } else {
        parent.first = child;
    }
}

/// What the lines alone do not say: each element's place among its
/// siblings, whether it is empty, the root, its direction.
fn finish(document: Document) void {
    if (document.first()) |top| {
        top.element.flags.root = true;
        places(top);
    }
    for (document.nodes) |*node| {
        if (node.first) |child| places(child);
        node.element.flags.empty = node.first == null and node.text.len == 0;
        // dir: its own, or its parent's.
        var rtl = if (node.parent) |p| p.element.flags.rtl else false;
        if (attribute(node, "dir")) |dir| {
            if (std.ascii.eqlIgnoreCase(dir, "rtl")) rtl = true;
            if (std.ascii.eqlIgnoreCase(dir, "ltr")) rtl = false;
        }
        node.element.flags.rtl = rtl;
    }
}

/// The places of `first` and the siblings after it: among all of them,
/// and among those of their name.
fn places(first: *Node) void {
    var count: u32 = 0;
    var walk: ?*Node = first;
    while (walk) |node| : (walk = node.next) count += 1;
    var index: u32 = 0;
    walk = first;
    while (walk) |node| : (walk = node.next) {
        index += 1;
        node.element.index = index;
        node.element.count = count;
        var type_index: u32 = 0;
        var type_count: u32 = 0;
        var other: ?*Node = first;
        while (other) |o| : (other = o.next) {
            if (!sameName(o, node)) continue;
            type_count += 1;
            if (o == node) type_index = type_count;
        }
        node.element.type_index = type_index;
        node.element.type_count = type_count;
    }
}

fn sameName(a: *const Node, b: *const Node) bool {
    if (!std.mem.eql(u8, std.mem.span(a.element.name), std.mem.span(b.element.name))) return false;
    const na: []const u8 = if (a.element.namespace) |n| std.mem.span(n) else "";
    const nb: []const u8 = if (b.element.namespace) |n| std.mem.span(n) else "";
    return std.mem.eql(u8, na, nb);
}

/// The value of the attribute `name` on `node`, if it has it.
pub fn attribute(node: *const Node, name: []const u8) ?[]const u8 {
    const list = node.element.attributes orelse return null;
    for (list[0..node.element.attribute_count]) |a| {
        if (std.mem.eql(u8, std.mem.span(a.name), name)) return std.mem.span(a.value);
    }
    return null;
}

const Reader = struct {
    text: []const u8,
    at: usize = 0,
    /// Where the text starts on its line, for the columns.
    indent: usize,
    problem: *Problem,
    line: u32,

    fn more(r: *const Reader) bool {
        return r.at < r.text.len;
    }

    fn peek(r: *const Reader) u8 {
        return if (r.at < r.text.len) r.text[r.at] else 0;
    }

    fn fail(r: *Reader, what: []const u8) Error {
        r.problem.* = .{ .line = r.line, .column = @intCast(r.indent + r.at + 1), .what = what };
        return error.Syntax;
    }

    /// A name: letters, digits, `-`, `_` and anything not ASCII.
    fn name(r: *Reader) Error![]const u8 {
        const start = r.at;
        while (r.more()) {
            const c = r.text[r.at];
            if (std.ascii.isAlphanumeric(c) or c == '-' or c == '_' or c >= 0x80) {
                r.at += 1;
            } else break;
        }
        if (r.at == start) return r.fail("a name was expected");
        return r.text[start..r.at];
    }

    /// A value in an attribute: quoted, or up to the `]`.
    fn value(r: *Reader) Error![]const u8 {
        if (r.peek() == '"' or r.peek() == '\'') {
            const quote = r.text[r.at];
            r.at += 1;
            const start = r.at;
            while (r.more() and r.text[r.at] != quote) r.at += 1;
            if (!r.more()) return r.fail("the quote is not closed");
            const v = r.text[start..r.at];
            r.at += 1;
            return v;
        }
        const start = r.at;
        while (r.more() and r.text[r.at] != ']') r.at += 1;
        return std.mem.trim(u8, r.text[start..r.at], " \t");
    }
};

fn readElement(allocator: std.mem.Allocator, node: *Node, content: []const u8, indent: usize, problem: *Problem) Error!void {
    var r = Reader{ .text = content, .indent = indent, .problem = problem, .line = node.line };
    var classes: [most][*:0]const u8 = undefined;
    var class_count: usize = 0;
    var attributes: [most]css.Attribute = undefined;
    var attribute_count: usize = 0;
    var states: [most][*:0]const u8 = undefined;
    var state_count: usize = 0;
    const e = &node.element;

    var local = try r.name();
    var html = true;
    if (r.peek() == '|') {
        r.at += 1;
        const prefix = local;
        local = try r.name();
        if (std.mem.eql(u8, prefix, "svg")) {
            e.namespace = svg_namespace;
        } else if (std.mem.eql(u8, prefix, "math")) {
            e.namespace = mathml_namespace;
        } else if (!std.mem.eql(u8, prefix, "html")) {
            return r.fail("the namespaces are svg, math and html");
        }
        html = e.namespace == null;
    }
    e.flags.not_html = !html;
    e.name = if (html) try lowerZ(allocator, local) else try allocator.dupeZ(u8, local);

    while (r.more()) {
        switch (r.peek()) {
            '#' => {
                r.at += 1;
                e.id = try allocator.dupeZ(u8, try r.name());
            },
            '.' => {
                r.at += 1;
                if (class_count == most) return r.fail("too many classes");
                classes[class_count] = try allocator.dupeZ(u8, try r.name());
                class_count += 1;
            },
            '[' => {
                r.at += 1;
                const attr = try r.name();
                var v: []const u8 = "";
                if (r.peek() == '=') {
                    r.at += 1;
                    v = try r.value();
                }
                if (r.peek() != ']') return r.fail("a ] was expected");
                r.at += 1;
                if (attribute_count == most) return r.fail("too many attributes");
                const attr_name = if (html) try lowerZ(allocator, attr) else try allocator.dupeZ(u8, attr);
                const attr_value = try allocator.dupeZ(u8, v);
                attributes[attribute_count] = .{ .name = attr_name, .value = attr_value };
                attribute_count += 1;
                if (std.mem.eql(u8, attr_name, "lang")) e.lang = attr_value;
                if (std.mem.eql(u8, attr_name, "style")) node.style_text = v;
            },
            ':' => {
                r.at += 1;
                const start = r.at;
                const state = try r.name();
                if (std.mem.eql(u8, state, "state") and r.peek() == '(') {
                    r.at += 1;
                    const custom = try r.name();
                    if (r.peek() != ')') return r.fail("a ) was expected");
                    r.at += 1;
                    if (state_count == most) return r.fail("too many custom states");
                    states[state_count] = try allocator.dupeZ(u8, custom);
                    state_count += 1;
                } else if (!setState(&e.state, state)) {
                    r.at = start;
                    return r.fail("no such state");
                }
            },
            ' ', '\t' => break,
            else => return r.fail("#id, .class, [attribute] or :state was expected"),
        }
    }
    node.label = content[0..r.at];
    // Text, quoted, after a space.
    while (r.peek() == ' ' or r.peek() == '\t') r.at += 1;
    if (r.more()) {
        if (r.peek() != '"') return r.fail("text is written in quotes");
        r.at += 1;
        const start = r.at;
        while (r.more() and r.text[r.at] != '"') r.at += 1;
        if (!r.more()) return r.fail("the quote is not closed");
        node.text = content[start..r.at];
        r.at += 1;
        if (r.more()) return r.fail("nothing goes after the text");
    }

    if (class_count > 0) {
        e.classes = (try allocator.dupe([*:0]const u8, classes[0..class_count])).ptr;
        e.class_count = @intCast(class_count);
    }
    if (attribute_count > 0) {
        e.attributes = (try allocator.dupe(css.Attribute, attributes[0..attribute_count])).ptr;
        e.attribute_count = @intCast(attribute_count);
    }
    if (state_count > 0) {
        e.custom_states = (try allocator.dupe([*:0]const u8, states[0..state_count])).ptr;
        e.custom_state_count = @intCast(state_count);
    }
    // A link: an `a` or `area` with an address.
    if (html and (std.mem.eql(u8, local, "a") or std.mem.eql(u8, local, "area")) and attribute(node, "href") != null) {
        e.state.link = true;
    }
}

fn lowerZ(allocator: std.mem.Allocator, text: []const u8) Error![:0]u8 {
    const copy = try allocator.dupeZ(u8, text);
    for (copy) |*c| c.* = std.ascii.toLower(c.*);
    return copy;
}

/// The names of the states, as selectors write them, in the order of
/// `css.ElementState`'s bits.
const state_names = names: {
    const fields = @typeInfo(css.ElementState).@"struct".fields;
    var names: [fields.len][]const u8 = undefined;
    for (fields, 0..) |field, i| {
        var name: [field.name.len]u8 = field.name[0..field.name.len].*;
        for (&name) |*c| {
            if (c.* == '_') c.* = '-';
        }
        const kept = name;
        names[i] = &kept;
    }
    break :names names;
};

/// The state written `name` (`focus-visible`) set in `state`; false when
/// there is none of that name.
fn setState(state: *css.ElementState, name: []const u8) bool {
    for (state_names, 0..) |known, bit| {
        if (known.len == 1 or !std.ascii.eqlIgnoreCase(known, name)) continue;
        var bits: u64 = @bitCast(state.*);
        bits |= @as(u64, 1) << @intCast(bit);
        state.* = @bitCast(bits);
        return true;
    }
    return false;
}

test "an outline read into a tree" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var problem = Problem{};
    const text =
        \\// a page
        \\HTML[lang=de]
        \\  body.page.wide
        \\    h1#top "Hello"
        \\    ul
        \\      li.odd:hover "one"
        \\      li:state(fancy)
        \\    a[href="/x y"]
        \\
        \\    svg|svg[viewBox="0 0 10 10"][dir=rtl]
        \\      svg|foreignObject
    ;
    const d = try read(arena.allocator(), text, &problem);
    try std.testing.expectEqual(@as(usize, 9), d.nodes.len);
    const html = d.first().?;
    try std.testing.expectEqualStrings("html", std.mem.span(html.element.name));
    try std.testing.expect(html.element.flags.root);
    try std.testing.expectEqualStrings("de", std.mem.span(html.element.lang.?));
    const body = html.first.?;
    try std.testing.expectEqual(@as(u32, 2), body.element.class_count);
    try std.testing.expectEqualStrings("wide", std.mem.span(body.element.classes.?[1]));
    const h1 = body.first.?;
    try std.testing.expectEqualStrings("top", std.mem.span(h1.element.id.?));
    try std.testing.expectEqualStrings("Hello", h1.text);
    try std.testing.expect(!h1.element.flags.empty);
    const ul = h1.next.?;
    const li1 = ul.first.?;
    const li2 = li1.next.?;
    try std.testing.expect(li1.element.state.hover);
    try std.testing.expectEqual(@as(u32, 2), li2.element.index);
    try std.testing.expectEqual(@as(u32, 2), li2.element.type_count);
    try std.testing.expect(li2.element.flags.empty);
    try std.testing.expectEqualStrings("fancy", std.mem.span(li2.element.custom_states.?[0]));
    const a = ul.next.?;
    try std.testing.expect(a.element.state.link);
    try std.testing.expectEqualStrings("/x y", attribute(a, "href").?);
    try std.testing.expectEqual(@as(u32, 3), a.element.index);
    try std.testing.expectEqual(@as(u32, 1), a.element.type_index);
    const svg = a.next.?;
    try std.testing.expect(svg.element.flags.not_html);
    try std.testing.expect(svg.element.flags.rtl);
    try std.testing.expectEqualStrings(svg_namespace, std.mem.span(svg.element.namespace.?));
    const fo = svg.first.?;
    try std.testing.expectEqualStrings("foreignObject", std.mem.span(fo.element.name));
    try std.testing.expect(fo.element.flags.rtl);
    try std.testing.expectEqual(@as(u16, 3), fo.depth);
}

test "an outline that cannot be read says where" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var problem = Problem{};
    try std.testing.expectError(error.Syntax, read(arena.allocator(), "html\n  body:hovr", &problem));
    try std.testing.expectEqual(@as(u32, 2), problem.line);
    try std.testing.expectEqual(@as(u32, 8), problem.column);
    try std.testing.expectError(error.Syntax, read(arena.allocator(), "p \"open", &problem));
    try std.testing.expectEqual(@as(u32, 1), problem.line);
}
