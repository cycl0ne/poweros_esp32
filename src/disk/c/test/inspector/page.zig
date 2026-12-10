// SPDX-License-Identifier: MIT
//! The document the Inspector styles when it is a page: read by
//! html.library, and its elements made into outline.zig's nodes, in the
//! page's order - names, namespaces, ids, classes and attributes as the
//! page has them, the `style` attribute's declarations, a line of the
//! element's own text, its place among its siblings, `:empty`, its
//! language and direction, and the states a page nobody has touched
//! gives it (`:link`, `:checked`, `:disabled`, `:open` ...).
//!
//! A template's content and a shadow root are not walked, as the
//! cascade's walk of a document does not enter them; the page's `<style>`
//! sheets are not read (put their text in the sheet's editor).
//!
//! The nodes point into the page: it is given back after them.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const html = sdk.html;
const outline = @import("outline.zig");

const Node = outline.Node;
const HTMLBase = sdk.interface.html.HTMLBase;

/// Whether the text is a page rather than an outline: its first
/// character, past white space and a byte order mark, is a `<`.
pub fn isPage(text: []const u8) bool {
    var rest = text;
    if (std.mem.startsWith(u8, rest, "\xEF\xBB\xBF")) rest = rest[3..];
    const trimmed = std.mem.trimStart(u8, rest, " \t\r\n");
    return trimmed.len > 0 and trimmed[0] == '<';
}

/// Whether the page is read as XML: its name ends in `.xhtml`, `.xht`,
/// `.xml` or `.svg`, or it begins with an XML declaration.
pub fn isXml(name: []const u8, text: []const u8) bool {
    for ([_][]const u8{ ".xhtml", ".xht", ".xml", ".svg" }) |end| {
        if (name.len >= end.len and std.ascii.eqlIgnoreCase(name[name.len - end.len ..], end)) return true;
    }
    return std.mem.startsWith(u8, text, "<?xml ");
}

/// Each element of the page under `top` in the page's order, as
/// `visit(context, node, depth)` is told of them, not entering a
/// template's content or a shadow root.
fn walk(top: *const html.Node, context: anytype, comptime visit: fn (@TypeOf(context), *const html.Node, u16) void) void {
    var depth: u16 = 0;
    var at: ?*const html.Node = top.first;
    while (at) |n| {
        if (n.kind == html.HTML_ELEMENT) {
            visit(context, n, depth);
            if (n.first) |child| {
                depth += 1;
                at = child;
                continue;
            }
        }
        var up: ?*const html.Node = n;
        at = null;
        while (up) |u| {
            if (u.next) |next| {
                at = next;
                break;
            }
            up = u.parent;
            if (up == top or up == null) break;
            depth -= 1;
        }
    }
}

/// How many elements the page's tree has, and the room their copies
/// take besides the nodes: their labels, classes and attributes.
pub fn measure(document: *const html.Document) struct { elements: usize, bytes: usize } {
    const Count = struct {
        elements: usize = 0,
        bytes: usize = 0,
        fn visit(c: *@This(), n: *const html.Node, _: u16) void {
            c.elements += 1;
            c.bytes += label_room + n.attribute_count * @sizeOf(css.Attribute);
            for (attributesOf(n)) |a| c.bytes += 2 * a.length + 16;
        }
    };
    var count = Count{};
    walk(document.node, &count, Count.visit);
    return .{ .elements = count.elements, .bytes = count.bytes };
}

fn attributesOf(n: *const html.Node) []const html.Attribute {
    const list = n.attributes orelse return &.{};
    return list[0..n.attribute_count];
}

/// An attribute in no namespace, by its name as the page has it.
fn plain(n: *const html.Node, name: []const u8) ?*const html.Attribute {
    for (attributesOf(n)) |*a| {
        if (a.space == html.HTMLNS_NONE and std.mem.eql(u8, std.mem.span(a.name), name)) return a;
    }
    return null;
}

fn has(n: *const html.Node, name: []const u8) bool {
    return plain(n, name) != null;
}

fn isHtml(n: *const html.Node, tag: html.Tag) bool {
    return n.kind == html.HTML_ELEMENT and n.space == html.HTMLNS_HTML and n.tag == @intFromEnum(tag);
}

/// The states selectors ask about that the page's markup gives: no
/// pointer, focus or script is there to give the others.
fn stateOf(n: *const html.Node) css.ElementState {
    var state = css.ElementState{};
    if (n.space == html.HTMLNS_SVG) {
        state.link = std.mem.eql(u8, std.mem.span(n.name.?), "a") and has(n, "href");
        return state;
    }
    if (n.space != html.HTMLNS_HTML) return state;
    if (isHtml(n, .a) or isHtml(n, .area)) state.link = has(n, "href");
    if (isHtml(n, .input) or isHtml(n, .button) or isHtml(n, .select) or isHtml(n, .textarea) or isHtml(n, .option) or isHtml(n, .optgroup) or isHtml(n, .fieldset)) {
        state.disabled = has(n, "disabled");
        state.enabled = !state.disabled;
    }
    if (isHtml(n, .input)) {
        const kind = if (plain(n, "type")) |t| std.mem.span(t.value) else "text";
        if (std.ascii.eqlIgnoreCase(kind, "checkbox") or std.ascii.eqlIgnoreCase(kind, "radio")) state.checked = has(n, "checked");
        state.required = has(n, "required");
        state.optional = !state.required;
    }
    if (isHtml(n, .option)) state.checked = has(n, "selected");
    if (isHtml(n, .details) or isHtml(n, .dialog)) state.open = has(n, "open");
    return state;
}

/// The element's own language: `xml:lang`, else `lang` on an HTML or an
/// SVG element.
fn languageOf(n: *const html.Node) ?[*:0]const u8 {
    for (attributesOf(n)) |a| {
        if (a.space == html.HTMLNS_XML and std.mem.eql(u8, std.mem.span(a.name), "lang")) return a.value;
    }
    if (n.space != html.HTMLNS_HTML and n.space != html.HTMLNS_SVG) return null;
    return if (plain(n, "lang")) |a| a.value else null;
}

/// The first of the element's own text that is not white space, on one
/// line.
fn ownText(n: *const html.Node) []const u8 {
    var child = n.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != html.HTML_TEXT or c.text == null) continue;
        const text = std.mem.trim(u8, c.text.?[0..c.length], " \t\r\n\x0C");
        if (text.len == 0) continue;
        const end = std.mem.indexOfAny(u8, text, "\r\n") orelse text.len;
        return text[0..end];
    }
    return "";
}

fn isEmpty(n: *const html.Node) bool {
    var child = n.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == html.HTML_ELEMENT or (c.kind == html.HTML_TEXT and c.length > 0)) return false;
    }
    return true;
}

/// The most a label of a page's element takes: what is longer is cut.
const label_room = 120;

const Label = struct {
    room: []u8,
    len: usize = 0,

    fn add(l: *Label, bytes: []const u8) void {
        const n = @min(bytes.len, l.room.len - l.len);
        @memcpy(l.room[l.len..][0..n], bytes[0..n]);
        l.len += n;
    }

    fn slice(l: *const Label) []const u8 {
        return l.room[0..l.len];
    }
};

const Builder = struct {
    allocator: std.mem.Allocator,
    nodes: []Node,
    count: usize = 0,
    /// The page was read as HTML: its HTML elements are matched in any
    /// case.
    html_document: bool,
    /// The open elements, by depth.
    open: [512]*Node = undefined,
    last_top: ?*Node = null,
    failed: bool = false,

    fn visit(b: *Builder, n: *const html.Node, depth: u16) void {
        // An element deeper than the room for its ancestors is left out,
        // with what it holds.
        if (b.failed or depth >= b.open.len) return;
        b.add(n, depth) catch {
            b.failed = true;
        };
    }

    fn add(b: *Builder, n: *const html.Node, depth: u16) !void {
        const node = &b.nodes[b.count];
        b.count += 1;
        // The label: its name, id and classes as a compound selector
        // writes them, cut to the room for it.
        var room: [label_room]u8 = undefined;
        var label = Label{ .room = &room };
        if (n.prefix) |prefix| {
            label.add(std.mem.span(prefix));
            label.add(":");
        }
        label.add(std.mem.span(n.name.?));
        var id: ?[*:0]const u8 = null;
        if (plain(n, "id")) |a| {
            if (a.length > 0) {
                id = a.value;
                label.add("#");
                label.add(std.mem.span(a.value));
            }
        }
        const white = " \t\r\n\x0C";
        var class_count: usize = 0;
        const class_value: []const u8 = if (plain(n, "class")) |a| std.mem.span(a.value) else "";
        var count_it = std.mem.tokenizeAny(u8, class_value, white);
        while (count_it.next()) |_| class_count += 1;
        const classes = try b.allocator.alloc([*:0]const u8, class_count);
        var it = std.mem.tokenizeAny(u8, class_value, white);
        for (classes) |*class| {
            const name = it.next().?;
            class.* = (try b.allocator.dupeZ(u8, name)).ptr;
            label.add(".");
            label.add(name);
        }
        const attributes = try b.allocator.alloc(css.Attribute, n.attribute_count);
        for (attributesOf(n), attributes) |a, *to| to.* = .{ .name = a.name, .namespace = a.namespace, .value = a.value };
        node.* = .{
            .element = .{
                .name = n.name.?,
                .namespace = switch (n.space) {
                    html.HTMLNS_HTML => null,
                    html.HTMLNS_NONE => "",
                    else => n.namespace,
                },
                .id = id,
                .classes = if (classes.len > 0) classes.ptr else null,
                .class_count = @intCast(classes.len),
                .attributes = if (attributes.len > 0) attributes.ptr else null,
                .attribute_count = @intCast(attributes.len),
                .lang = languageOf(n),
                .state = stateOf(n),
                .flags = .{
                    .not_html = !(n.space == html.HTMLNS_HTML and b.html_document),
                    .root = if (n.parent) |p| p.kind == html.HTML_DOCUMENT else false,
                    .empty = isEmpty(n),
                },
            },
            .label = try b.allocator.dupe(u8, label.slice()),
            .text = ownText(n),
            .style_text = if (plain(n, "style")) |a| std.mem.span(a.value) else "",
            .depth = depth,
        };
        if (depth > 0) {
            const parent = b.open[depth - 1];
            node.parent = parent;
            if (parent.first) |first| {
                var last = first;
                while (last.next) |next| last = next;
                last.next = node;
            } else parent.first = node;
        } else {
            if (b.last_top) |previous| previous.next = node;
            b.last_top = node;
        }
        b.open[depth] = node;
    }
};

/// The page's elements as an outline's nodes, in memory from
/// `allocator`; the room `measure` says is enough.
pub fn read(allocator: std.mem.Allocator, document: *const html.Document) outline.Error!outline.Document {
    const size = measure(document);
    var b = Builder{
        .allocator = allocator,
        .nodes = try allocator.alloc(Node, size.elements),
        .html_document = document.flags & html.HTMLDF_XML == 0,
    };
    walk(document.node, &b, Builder.visit);
    if (b.failed) return error.OutOfMemory;
    const result = outline.Document{ .nodes = b.nodes[0..b.count] };
    for (result.nodes) |*node| {
        if (node.first) |child| places(child);
        // dir: its own, or its parent's.
        var rtl = if (node.parent) |p| p.element.flags.rtl else false;
        if (outline.attribute(node, "dir")) |dir| {
            if (std.ascii.eqlIgnoreCase(dir, "rtl")) rtl = true;
            if (std.ascii.eqlIgnoreCase(dir, "ltr")) rtl = false;
        }
        node.element.flags.rtl = rtl;
    }
    if (result.first()) |top| places(top);
    return result;
}

/// The places of `first` and the siblings after it: among all of them,
/// and among those of their name and namespace.
fn places(first: *Node) void {
    var count: u32 = 0;
    var walk_at: ?*Node = first;
    while (walk_at) |node| : (walk_at = node.next) count += 1;
    var index: u32 = 0;
    walk_at = first;
    while (walk_at) |node| : (walk_at = node.next) {
        index += 1;
        node.element.index = index;
        node.element.count = count;
        var type_index: u32 = 0;
        var type_count: u32 = 0;
        var other: ?*Node = first;
        while (other) |o| : (other = o.next) {
            if (!sameType(o, node)) continue;
            type_count += 1;
            if (o == node) type_index = type_count;
        }
        node.element.type_index = type_index;
        node.element.type_count = type_count;
    }
}

fn sameType(a: *const Node, b: *const Node) bool {
    if (!std.mem.eql(u8, std.mem.span(a.element.name), std.mem.span(b.element.name))) return false;
    const na: []const u8 = if (a.element.namespace) |n| std.mem.span(n) else "-";
    const nb: []const u8 = if (b.element.namespace) |n| std.mem.span(n) else "-";
    return std.mem.eql(u8, na, nb);
}
