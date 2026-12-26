// SPDX-License-Identifier: MIT
//! The DOM's operations on a tree, as html.library's calls make them: an
//! attribute found by its qualified name, set and taken away
//! (`getAttribute`, `setAttribute`, `removeAttribute`), an element and
//! text made (`createElement`, `createTextNode`), a node put in where the
//! DOM's checks before an insertion let it (`insertBefore`) and taken out
//! (`remove`). Names are checked as the DOM checks them now - an
//! element's and an attribute's "valid local name" -, and text is UTF-8
//! without a NUL, as the tree holds it. A node goes into a tree of its
//! own document only: its memory is that document's.
//!
//! What the DOM does besides, a script's business, is not done: a
//! `select` whose options change does not choose again, nor does its
//! `selectedcontent` follow.

const std = @import("std");
const mem = std.mem;
const tree = @import("tree.zig");
const sdk_html = @import("sdk").html;

const Node = tree.Node;
const Doc = tree.Doc;
const Attribute = tree.Attribute;

/// Whether the element's names are matched in lower case: an HTML
/// element in a document read as HTML.
pub fn foldsCase(node: *const Node) bool {
    if (node.kind != tree.ELEMENT or node.space != tree.NS_HTML) return false;
    const document = node.document orelse return true;
    return document.flags & sdk_html.HTMLDF_XML == 0;
}

/// Whether an attribute's qualified name - `prefix:name`, or its name -
/// is `name`, the letters of `name` taken in lower case where `fold`.
pub fn qualifiedIs(a: *const Attribute, name: []const u8, fold: bool) bool {
    const local = mem.span(a.name);
    var rest = name;
    if (a.prefix) |p| {
        const prefix = mem.span(p);
        if (rest.len != prefix.len + 1 + local.len) return false;
        if (!sameName(prefix, rest[0..prefix.len], fold) or rest[prefix.len] != ':') return false;
        rest = rest[prefix.len + 1 ..];
    }
    return sameName(local, rest, fold);
}

fn sameName(held: []const u8, asked: []const u8, fold: bool) bool {
    if (held.len != asked.len) return false;
    for (held, asked) |h, a| {
        const c = if (fold) std.ascii.toLower(a) else a;
        if (h != c) return false;
    }
    return true;
}

/// `getAttribute()`: the first of the element's attributes whose
/// qualified name is `name`, in lower case on an HTML element of an HTML
/// document; null for none and for a node that is no element.
pub fn getAttribute(node: *const Node, name: []const u8) ?*const Attribute {
    if (node.kind != tree.ELEMENT) return null;
    const fold = foldsCase(node);
    for (tree.attributesOf(node)) |*a| {
        if (qualifiedIs(a, name, fold)) return a;
    }
    return null;
}

/// Whether `name` is a valid attribute local name: one character or
/// more, none of them ASCII white space, NUL, `/`, `=` or `>`.
pub fn isAttributeName(name: []const u8) bool {
    if (name.len == 0) return false;
    for (name) |c| switch (c) {
        0, '\t', '\n', 0x0C, '\r', ' ', '/', '=', '>' => return false,
        else => {},
    };
    return std.unicode.utf8ValidateSlice(name);
}

/// Whether `name` is a valid element local name: one starting with an
/// ASCII letter holds no ASCII white space, NUL, `/` or `>`; any other
/// starts with `:`, `_` or a character past ASCII, and holds only ASCII
/// letters and digits, `-`, `.`, `:`, `_` and characters past ASCII.
pub fn isElementName(name: []const u8) bool {
    if (name.len == 0 or !std.unicode.utf8ValidateSlice(name)) return false;
    if (std.ascii.isAlphabetic(name[0])) {
        for (name) |c| switch (c) {
            0, '\t', '\n', 0x0C, '\r', ' ', '/', '>' => return false,
            else => {},
        };
        return true;
    }
    if (name[0] != ':' and name[0] != '_' and name[0] < 0x80) return false;
    for (name[1..]) |c| {
        if (c >= 0x80 or std.ascii.isAlphanumeric(c)) continue;
        if (c != '-' and c != '.' and c != ':' and c != '_') return false;
    }
    return true;
}

/// Whether `text` may stand in the tree: UTF-8, without a NUL.
pub fn isText(text: []const u8) bool {
    return mem.indexOfScalar(u8, text, 0) == null and std.unicode.utf8ValidateSlice(text);
}

/// `setAttribute()`: the first attribute whose qualified name is `name`
/// given `value`, or one in no namespace added after the others, named
/// in lower case on an HTML element of an HTML document. False for a
/// name no attribute can have, a value that is not text, and without the
/// memory.
pub fn setAttribute(doc: *Doc, node: *Node, name: []const u8, value: []const u8) bool {
    if (node.kind != tree.ELEMENT or !isAttributeName(name) or !isText(value)) return false;
    doc.changes +%= 1;
    if (getAttribute(node, name)) |found| {
        const copy = doc.dupeZ(value) orelse return false;
        const editable: *Attribute = @constCast(found);
        editable.value = copy.ptr;
        editable.length = @intCast(copy.len);
        return true;
    }
    if (!foldsCase(node)) return doc.setAttribute(node, name, value);
    const lower = doc.pool.alloc(u8, name.len) orelse return false;
    for (name, lower) |c, *l| l.* = std.ascii.toLower(c);
    return doc.setAttribute(node, lower, value);
}

/// `removeAttribute()`: the first attribute whose qualified name is
/// `name` taken away; nothing where there is none.
pub fn removeAttribute(node: *Node, name: []const u8) void {
    const found = getAttribute(node, name) orelse return;
    changed(node);
    const list = tree.attributesOf(node);
    const editable: [*]Attribute = @constCast(list.ptr);
    var i: usize = (@intFromPtr(found) - @intFromPtr(list.ptr)) / @sizeOf(Attribute);
    while (i + 1 < list.len) : (i += 1) editable[i] = editable[i + 1];
    node.attribute_count -= 1;
}

/// `createElement()`: an element of HTML's placed nowhere yet, its name
/// in lower case in an HTML document and as given in one read as XML (an
/// XHTML page's); a `template` with its content. Null for a name no
/// element can have, and without the memory.
pub fn createElement(doc: *Doc, name: []const u8) ?*Node {
    if (!isElementName(name)) return null;
    if (doc.public.flags & sdk_html.HTMLDF_XML != 0) return doc.newElement(name, tree.NS_HTML, null);
    var room: [64]u8 = undefined;
    const lower = if (name.len <= room.len) room[0..name.len] else (doc.pool.alloc(u8, name.len) orelse return null);
    for (name, lower) |c, *l| l.* = std.ascii.toLower(c);
    return doc.newElement(lower, tree.NS_HTML, null);
}

/// `createTextNode()`: text placed nowhere yet; null where it is not
/// text, and without the memory.
pub fn createTextNode(doc: *Doc, text: []const u8) ?*Node {
    if (!isText(text)) return null;
    return doc.newText(tree.TEXT, text);
}

/// Whether `a` is `node`, an ancestor of it, or a shadow root's or a
/// template content's host above it, as the DOM's "host-including
/// inclusive ancestor" has it.
fn holds(a: *const Node, node: *const Node) bool {
    var at: ?*const Node = node;
    while (at) |n| {
        if (n == a) return true;
        at = n.parent orelse n.host;
    }
    return false;
}

fn hasChild(parent: *const Node, kind: u32, except: ?*const Node) bool {
    var child = parent.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == kind and c != except) return true;
    }
    return false;
}

/// Whether a node of the kind follows `from`, `from` itself among them.
fn kindFrom(from: ?*const Node, kind: u32) bool {
    var at = from;
    while (at) |n| : (at = n.next) {
        if (n.kind == kind) return true;
    }
    return false;
}

fn kindBefore(node: *const Node, kind: u32) bool {
    var at = node.prev;
    while (at) |n| : (at = n.prev) {
        if (n.kind == kind) return true;
    }
    return false;
}

/// Whether the DOM lets `node` go into `parent` before `before` (its
/// "ensure pre-insert validity"), and a node of this document goes into
/// one of this document's trees.
pub fn mayInsert(parent: *const Node, node: *const Node, before: ?*const Node) bool {
    switch (parent.kind) {
        tree.DOCUMENT, tree.FRAGMENT, tree.ELEMENT => {},
        else => return false,
    }
    if (node.document != parent.document) return false;
    if (holds(node, parent)) return false;
    if (before) |b| if (b.parent != parent) return false;
    switch (node.kind) {
        tree.FRAGMENT, tree.DOCTYPE, tree.ELEMENT, tree.TEXT, tree.PI, tree.COMMENT => {},
        else => return false,
    }
    if (node.kind == tree.TEXT and parent.kind == tree.DOCUMENT) return false;
    if (node.kind == tree.DOCTYPE and parent.kind != tree.DOCUMENT) return false;
    if (parent.kind != tree.DOCUMENT) return true;
    switch (node.kind) {
        tree.FRAGMENT => {
            var elements: u32 = 0;
            var child = node.first;
            while (child) |c| : (child = c.next) {
                if (c.kind == tree.TEXT) return false;
                if (c.kind == tree.ELEMENT) elements += 1;
            }
            if (elements > 1) return false;
            if (elements == 1) {
                if (hasChild(parent, tree.ELEMENT, null)) return false;
                if (before) |b| if (kindFrom(b, tree.DOCTYPE)) return false;
            }
        },
        tree.ELEMENT => {
            if (hasChild(parent, tree.ELEMENT, null)) return false;
            if (before) |b| if (kindFrom(b, tree.DOCTYPE)) return false;
        },
        tree.DOCTYPE => {
            if (hasChild(parent, tree.DOCTYPE, null)) return false;
            if (before) |b| {
                if (kindBefore(b, tree.ELEMENT)) return false;
            } else if (hasChild(parent, tree.ELEMENT, null)) return false;
        },
        else => {},
    }
    return true;
}

/// The document's root element again, after its node's children changed.
fn findRoot(node: *const Node) void {
    if (node.kind != tree.DOCUMENT) return;
    const document = node.document orelse return;
    if (document.node != node) return;
    document.root = null;
    var child = node.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == tree.ELEMENT) {
            document.root = c;
            return;
        }
    }
}

/// `insertBefore()`: `node` put in `parent` before `before`, or last for
/// null, taken from where it was; a fragment's children in its place,
/// in order. False where the DOM refuses it (`mayInsert`).
pub fn insertBefore(parent: *Node, node: *Node, before: ?*Node) bool {
    if (!mayInsert(parent, node, before)) return false;
    changed(parent);
    var reference = before;
    if (reference == node) reference = node.next;
    if (node.kind == tree.FRAGMENT) {
        while (node.first) |child| {
            tree.detach(child);
            tree.insertBefore(parent, child, reference);
        }
    } else {
        const old = node.parent;
        tree.detach(node);
        tree.insertBefore(parent, node, reference);
        if (old) |o| findRoot(o);
    }
    findRoot(parent);
    return true;
}

/// `remove()`: `node` taken out of its parent, with what it holds.
pub fn remove(node: *Node) void {
    const parent = node.parent orelse return;
    changed(parent);
    tree.detach(node);
    findRoot(parent);
}

/// A change made in `node`'s document counted (`Doc.changes`).
fn changed(node: *const Node) void {
    const document = node.document orelse return;
    Doc.of(document).changes +%= 1;
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const memory_mod = @import("memory.zig");
const parse = @import("parse.zig");

fn written(node: *const Node) ![]u8 {
    const serialize = @import("serialize.zig");
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(testing.allocator);
    const Sink = struct {
        out: *std.ArrayList(u8),
        pub fn put(s: @This(), bytes: []const u8) void {
            s.out.appendSlice(testing.allocator, bytes) catch @panic("out of memory");
        }
    };
    try serialize.serialize(memory_mod.test_memory, Sink{ .out = &out }, node, .{});
    return out.toOwnedSlice(testing.allocator);
}

fn expectWritten(node: *const Node, expected: []const u8) !void {
    const got = try written(node);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

test "attributes found by their qualified names, set and taken away" {
    const parsed = try parse.parse(memory_mod.test_memory, "<p id=a CLASS=x><svg xlink:href=#y viewBox='0 0 1 1'></svg>", .{});
    defer parsed.doc.destroy();
    const doc = parsed.doc;
    const p = tree.findId(doc.public.node, "a").?;
    const svg = p.first.?;
    try testing.expectEqualStrings("x", mem.span(getAttribute(p, "Class").?.value));
    try testing.expectEqualStrings("#y", mem.span(getAttribute(svg, "xlink:href").?.value));
    try testing.expect(getAttribute(svg, "href") == null);
    // An SVG element's names are not folded.
    try testing.expect(getAttribute(svg, "viewbox") == null);
    try testing.expect(getAttribute(svg, "viewBox") != null);

    try testing.expect(setAttribute(doc, p, "TITLE", "t"));
    try testing.expect(setAttribute(doc, p, "class", "y z"));
    try testing.expect(setAttribute(doc, svg, "xlink:href", "#z"));
    try testing.expect(!setAttribute(doc, p, "a b", "v"));
    try testing.expect(!setAttribute(doc, p, "", "v"));
    try testing.expect(!setAttribute(doc, p, "a=", "v"));
    try testing.expect(!setAttribute(doc, p, "ok", "bad\xFF"));
    try expectWritten(p, "<p id=\"a\" class=\"y z\" title=\"t\"><svg xlink:href=\"#z\" viewBox=\"0 0 1 1\"></svg></p>");
    removeAttribute(p, "ID");
    removeAttribute(p, "none");
    removeAttribute(svg, "xlink:href");
    try expectWritten(p, "<p class=\"y z\" title=\"t\"><svg viewBox=\"0 0 1 1\"></svg></p>");
}

test "elements and text made, put in and taken out as the DOM lets them" {
    const parsed = try parse.parse(memory_mod.test_memory, "<!DOCTYPE html><title>T</title><p id=p>a</p>", .{});
    defer parsed.doc.destroy();
    const doc = parsed.doc;
    const document = doc.public.node;
    const p = tree.findId(document, "p").?;
    const body = p.parent.?;

    const div = createElement(doc, "DIV").?;
    try testing.expect(tree.isHtml(div, .div));
    const custom = createElement(doc, "My-Thing").?;
    try testing.expectEqualStrings("my-thing", tree.nameOf(custom));
    try testing.expect(createElement(doc, "") == null);
    try testing.expect(createElement(doc, "a b") == null);
    try testing.expect(createElement(doc, "1a") == null);
    try testing.expect(createElement(doc, "_x.y") != null);
    try testing.expect(createElement(doc, "\xC3\xA9t\xC3\xA9") != null);
    const template = createElement(doc, "template").?;
    try testing.expect(template.content != null);
    const text = createTextNode(doc, "b & c").?;
    try testing.expect(createTextNode(doc, "a\x00b") == null);
    try testing.expect(createTextNode(doc, "\xC3") == null);

    try testing.expect(insertBefore(body, div, p));
    try testing.expect(insertBefore(div, text, null));
    try testing.expect(insertBefore(p, custom, p.first));
    try expectWritten(body, "<body><div>b &amp; c</div><p id=\"p\"><my-thing></my-thing>a</p></body>");
    // Moved, before itself: where it was.
    try testing.expect(insertBefore(body, div, div));
    try testing.expect(insertBefore(body, div, null));
    try expectWritten(body, "<body><p id=\"p\"><my-thing></my-thing>a</p><div>b &amp; c</div></body>");
    // Not into what it holds, not before another parent's child, not
    // text into the document, nor a second element.
    try testing.expect(!insertBefore(div, body, null));
    try testing.expect(!insertBefore(div, body.parent.?, null));
    try testing.expect(!insertBefore(div, custom, p.first));
    try testing.expect(!insertBefore(document, createTextNode(doc, "x").?, null));
    try testing.expect(!insertBefore(document, createElement(doc, "x").?, null));
    try testing.expect(!insertBefore(text, custom, null));
    // A template's content gives its children.
    try testing.expect(insertBefore(template.content.?, createElement(doc, "i").?, null));
    try testing.expect(insertBefore(template.content.?, createElement(doc, "b").?, null));
    try testing.expect(insertBefore(div, template.content.?, text));
    try expectWritten(div, "<div><i></i><b></b>b &amp; c</div>");
    try testing.expect(template.content.?.first == null);
    // Nothing from another document.
    const other = try parse.parse(memory_mod.test_memory, "<p>", .{});
    defer other.doc.destroy();
    try testing.expect(!insertBefore(body, other.doc.public.root.?, null));

    // The root element taken out and put back.
    const html = doc.public.root.?;
    remove(html);
    try testing.expect(doc.public.root == null);
    try testing.expect(html.parent == null);
    remove(html);
    try testing.expect(insertBefore(document, html, null));
    try testing.expect(doc.public.root == html);
    // No doctype after the element, nor a second one.
    const doctype = document.first.?;
    remove(doctype);
    try testing.expect(!insertBefore(document, doctype, null));
    try testing.expect(insertBefore(document, doctype, html));
    try testing.expect(!insertBefore(document, doctype, null));
}
