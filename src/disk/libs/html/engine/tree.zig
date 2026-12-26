// SPDX-License-Identifier: MIT
//! The tree: a document and its pool, nodes made in it, attributes set,
//! nodes put in and taken out, and the names HTML's elements and the
//! namespaces are known by. The nodes are sdk.html's, which a program
//! reads; everything here keeps their lists and parents true.

const std = @import("std");
const mem = std.mem;
const sdk_html = @import("sdk").html;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const Pool = memory_mod.Pool;

pub const Node = sdk_html.Node;
pub const Attribute = sdk_html.Attribute;
pub const Document = sdk_html.Document;
pub const Tag = sdk_html.Tag;

pub const ELEMENT = sdk_html.HTML_ELEMENT;
pub const TEXT = sdk_html.HTML_TEXT;
pub const PI = sdk_html.HTML_PI;
pub const COMMENT = sdk_html.HTML_COMMENT;
pub const DOCUMENT = sdk_html.HTML_DOCUMENT;
pub const DOCTYPE = sdk_html.HTML_DOCTYPE;
pub const FRAGMENT = sdk_html.HTML_FRAGMENT;

pub const NS_NONE = sdk_html.HTMLNS_NONE;
pub const NS_HTML = sdk_html.HTMLNS_HTML;
pub const NS_SVG = sdk_html.HTMLNS_SVG;
pub const NS_MATHML = sdk_html.HTMLNS_MATHML;
pub const NS_XLINK = sdk_html.HTMLNS_XLINK;
pub const NS_XML = sdk_html.HTMLNS_XML;
pub const NS_XMLNS = sdk_html.HTMLNS_XMLNS;
pub const NS_OTHER = sdk_html.HTMLNS_OTHER;

/// The namespaces' addresses, by `HTMLNS_*`.
pub const addresses = [_]?[:0]const u8{
    null,
    "http://www.w3.org/1999/xhtml",
    "http://www.w3.org/2000/svg",
    "http://www.w3.org/1998/Math/MathML",
    "http://www.w3.org/1999/xlink",
    "http://www.w3.org/XML/1998/namespace",
    "http://www.w3.org/2000/xmlns/",
};

/// A namespace's number for its address: `NS_OTHER` for one not in the
/// list, `NS_NONE` for none.
pub fn spaceOf(address: ?[]const u8) u32 {
    const a = address orelse return NS_NONE;
    if (a.len == 0) return NS_NONE;
    for (addresses[1..], 1..) |known, i| {
        if (mem.eql(u8, known.?, a)) return @intCast(i);
    }
    return NS_OTHER;
}

/// The names of HTML's elements, by `Tag`: "" for `other`.
pub const tag_names = blk: {
    const fields = @typeInfo(Tag).@"enum".fields;
    var names: [fields.len][:0]const u8 = undefined;
    for (fields) |f| names[f.value] = if (f.value == 0) "" else f.name;
    break :blk names;
};

const tag_map = blk: {
    const fields = @typeInfo(Tag).@"enum".fields;
    var list: [fields.len - 1]struct { []const u8, Tag } = undefined;
    for (fields[1..], 0..) |f, i| list[i] = .{ f.name, @enumFromInt(f.value) };
    break :blk std.StaticStringMap(Tag).initComptime(list);
};

/// The element an HTML element's name - in lower case - is, or `other`.
pub fn tagOf(name: []const u8) Tag {
    return tag_map.get(name) orelse .other;
}

pub inline fn isElement(node: *const Node) bool {
    return node.kind == ELEMENT;
}

/// Whether `node` is the HTML element `tag`.
pub inline fn isHtml(node: *const Node, tag: Tag) bool {
    return node.kind == ELEMENT and node.space == NS_HTML and node.tag == @intFromEnum(tag);
}

pub inline fn tagIn(node: *const Node) Tag {
    return if (node.kind == ELEMENT and node.space == NS_HTML) @enumFromInt(node.tag) else .other;
}

/// Whether `node` is an element of the namespace `space` named `name`.
pub fn isNamed(node: *const Node, space: u32, name: []const u8) bool {
    if (node.kind != ELEMENT or node.space != space) return false;
    return mem.eql(u8, mem.span(node.name.?), name);
}

pub fn nameOf(node: *const Node) []const u8 {
    return if (node.name) |n| mem.span(n) else "";
}

/// A document: the public part a program reads, the pool its nodes
/// come from, and the memory the pool takes its chunks from.
pub const Doc = struct {
    public: Document,
    pool: Pool,
    memory: Memory,
    /// Counted up by each change a program makes through the DOM's
    /// calls (`dom.zig`) - an attribute set or taken away, a node put in
    /// or taken out -: a page styled at another count is styled again
    /// (`Page.layOutAsked`, since 1.77).
    changes: u32 = 0,

    pub fn of(document: *const Document) *Doc {
        return @constCast(@as(*const Doc, @fieldParentPtr("public", document)));
    }

    /// An empty document: its node of the kind `kind` (`DOCUMENT`, or
    /// `FRAGMENT` for a fragment read in an element).
    pub fn create(memory: Memory, kind: u32) ?*Doc {
        const doc = memory.create(Doc) orelse return null;
        doc.* = .{ .public = undefined, .pool = Pool.init(memory), .memory = memory };
        const node = doc.pool.create(Node) orelse {
            memory.destroy(Doc, doc);
            return null;
        };
        node.* = .{ .kind = kind, .document = &doc.public };
        doc.public = .{ .node = node, .charset = "UTF-8" };
        return doc;
    }

    pub fn destroy(doc: *Doc) void {
        const memory = doc.memory;
        doc.pool.deinit();
        memory.destroy(Doc, doc);
    }

    pub fn dupeZ(doc: *Doc, text: []const u8) ?[:0]u8 {
        return doc.pool.dupeZ(text);
    }

    pub fn newNode(doc: *Doc, kind: u32) ?*Node {
        const node = doc.pool.create(Node) orelse return null;
        node.* = .{ .kind = kind, .document = &doc.public };
        return node;
    }

    /// An element named `name` in the namespace `space` (`address`, its
    /// address, where `space` is `NS_OTHER`); a template of HTML's with
    /// its content's fragment. The name is kept as given: an HTML
    /// element's must be in lower case already.
    pub fn newElement(doc: *Doc, name: []const u8, space: u32, address: ?[]const u8) ?*Node {
        const node = doc.newNode(ELEMENT) orelse return null;
        node.space = space;
        if (space == NS_HTML) {
            const tag = tagOf(name);
            node.tag = @intFromEnum(tag);
            if (tag != .other) node.name = tag_names[@intFromEnum(tag)].ptr;
            if (tag == .template) {
                const content = doc.newNode(FRAGMENT) orelse return null;
                content.host = node;
                node.content = content;
            }
        }
        if (node.name == null) node.name = (doc.dupeZ(name) orelse return null).ptr;
        if (space != NS_NONE) {
            if (space < addresses.len) {
                node.namespace = addresses[space].?.ptr;
            } else if (address) |a| {
                node.namespace = (doc.dupeZ(a) orelse return null).ptr;
            }
        }
        return node;
    }

    /// Text, a comment: `text` copied.
    pub fn newText(doc: *Doc, kind: u32, text: []const u8) ?*Node {
        const node = doc.newNode(kind) orelse return null;
        const copy = doc.dupeZ(text) orelse return null;
        node.text = copy.ptr;
        node.length = @intCast(copy.len);
        return node;
    }

    /// A processing instruction: its target and its data.
    pub fn newPi(doc: *Doc, target: []const u8, data: []const u8) ?*Node {
        const node = doc.newText(PI, data) orelse return null;
        node.name = (doc.dupeZ(target) orelse return null).ptr;
        return node;
    }

    /// `more` added to the end of a text node's text.
    pub fn appendText(doc: *Doc, node: *Node, more: []const u8) bool {
        if (more.len == 0) return true;
        const old = node.text.?[0..node.length];
        const room = doc.pool.alloc(u8, old.len + more.len + 1) orelse return false;
        @memcpy(room[0..old.len], old);
        @memcpy(room[old.len..][0..more.len], more);
        room[old.len + more.len] = 0;
        node.text = room[0 .. old.len + more.len :0].ptr;
        node.length = @intCast(old.len + more.len);
        return true;
    }

    /// An element's attributes set to copies of `list`, as they are.
    pub fn setAttributes(doc: *Doc, node: *Node, list: []const Attribute) bool {
        const room = doc.pool.alloc(Attribute, list.len) orelse return false;
        for (list, room) |a, *b| {
            const name = doc.dupeZ(mem.span(a.name)) orelse return false;
            const value = doc.dupeZ(a.value[0..a.length]) orelse return false;
            b.* = .{ .name = name.ptr, .value = value.ptr, .length = a.length, .space = a.space };
            if (a.prefix) |p| b.prefix = (doc.dupeZ(mem.span(p)) orelse return false).ptr;
            if (a.space != NS_NONE) {
                if (a.space < addresses.len) {
                    b.namespace = addresses[a.space].?.ptr;
                } else if (a.namespace) |n| {
                    b.namespace = (doc.dupeZ(mem.span(n)) orelse return false).ptr;
                }
            }
        }
        node.attributes = room.ptr;
        node.attribute_count = @intCast(room.len);
        return true;
    }

    /// An attribute in no namespace set: its value replaced where the
    /// element has it, else added after the others; taken away where
    /// `value` is null.
    pub fn setAttribute(doc: *Doc, node: *Node, name: []const u8, value: ?[]const u8) bool {
        const list = attributesOf(node);
        for (list, 0..) |*a, i| {
            if (a.space != NS_NONE or !mem.eql(u8, mem.span(a.name), name)) continue;
            if (value) |v| {
                const copy = doc.dupeZ(v) orelse return false;
                const editable: *Attribute = @constCast(a);
                editable.value = copy.ptr;
                editable.length = @intCast(copy.len);
            } else {
                const editable: [*]Attribute = @constCast(list.ptr);
                var j = i;
                while (j + 1 < list.len) : (j += 1) editable[j] = editable[j + 1];
                node.attribute_count -= 1;
            }
            return true;
        }
        const v = value orelse return true;
        const room = doc.pool.alloc(Attribute, list.len + 1) orelse return false;
        @memcpy(room[0..list.len], list);
        const name_copy = doc.dupeZ(name) orelse return false;
        const value_copy = doc.dupeZ(v) orelse return false;
        room[list.len] = .{ .name = name_copy.ptr, .value = value_copy.ptr, .length = @intCast(value_copy.len) };
        node.attributes = room.ptr;
        node.attribute_count = @intCast(room.len);
        return true;
    }

    /// A copy of `node` in this document, with its children's copies
    /// where `deep`; a template's content copied with it.
    pub fn clone(doc: *Doc, node: *const Node, deep: bool) ?*Node {
        const copy = doc.newNode(node.kind) orelse return null;
        copy.flags = node.flags;
        copy.space = node.space;
        copy.tag = node.tag;
        copy.namespace = node.namespace;
        copy.prefix = node.prefix;
        if (node.name) |n| {
            copy.name = if (node.kind == ELEMENT and node.space == NS_HTML and node.tag != 0) n else (doc.dupeZ(mem.span(n)) orelse return null).ptr;
        }
        if (node.text) |t| {
            const text = doc.dupeZ(t[0..node.length]) orelse return null;
            copy.text = text.ptr;
            copy.length = node.length;
        }
        if (node.system_id) |s| copy.system_id = (doc.dupeZ(mem.span(s)) orelse return null).ptr;
        if (node.kind == ELEMENT) {
            if (!doc.setAttributes(copy, attributesOf(node))) return null;
            // A template's content comes along when its children do; a
            // shadow root that may be cloned always does, all of it.
            if (node.content) |content| {
                const content_copy = (if (deep) doc.clone(content, true) else doc.newNode(FRAGMENT)) orelse return null;
                content_copy.host = copy;
                copy.content = content_copy;
            }
            if (node.shadow) |shadow| {
                if (shadow.flags & sdk_html.HTMLNF_CLONABLE != 0) {
                    const shadow_copy = doc.clone(shadow, true) orelse return null;
                    shadow_copy.host = copy;
                    copy.shadow = shadow_copy;
                }
            }
        }
        if (deep) {
            var child = node.first;
            while (child) |c| : (child = c.next) {
                const child_copy = doc.clone(c, true) orelse return null;
                append(copy, child_copy);
            }
        }
        return copy;
    }
};

pub fn attributesOf(node: *const Node) []const Attribute {
    const list = node.attributes orelse return &.{};
    return list[0..node.attribute_count];
}

/// An attribute in no namespace of an element, by its name.
pub fn attribute(node: *const Node, name: []const u8) ?*const Attribute {
    for (attributesOf(node)) |*a| {
        if (a.space == NS_NONE and mem.eql(u8, mem.span(a.name), name)) return a;
    }
    return null;
}

pub fn attributeValue(node: *const Node, name: []const u8) ?[]const u8 {
    const a = attribute(node, name) orelse return null;
    return a.value[0..a.length];
}

/// `node`, which is in no tree, put under `parent` before `before`, or
/// last where it is null.
pub fn insertBefore(parent: *Node, node: *Node, before: ?*Node) void {
    node.parent = parent;
    if (before) |b| {
        node.next = b;
        node.prev = b.prev;
        if (b.prev) |p| p.next = node else parent.first = node;
        b.prev = node;
    } else {
        node.next = null;
        node.prev = parent.last;
        if (parent.last) |l| l.next = node else parent.first = node;
        parent.last = node;
    }
}

pub fn append(parent: *Node, node: *Node) void {
    insertBefore(parent, node, null);
}

/// `node` taken out of the tree it is in, with its children.
pub fn detach(node: *Node) void {
    const parent = node.parent orelse return;
    if (node.prev) |p| p.next = node.next else parent.first = node.next;
    if (node.next) |n| n.prev = node.prev else parent.last = node.prev;
    node.parent = null;
    node.next = null;
    node.prev = null;
}

/// Every child of `from` moved to the end of `to`'s, in order.
pub fn moveChildren(from: *Node, to: *Node) void {
    while (from.first) |child| {
        detach(child);
        append(to, child);
    }
}

/// The node after `node` in tree order, staying under `root`; null past
/// the last.
pub fn nextInTree(node: *const Node, root: *const Node) ?*Node {
    if (node.first) |f| return f;
    var at: *const Node = node;
    while (at != root) {
        if (at.next) |n| return n;
        at = at.parent orelse return null;
    }
    return null;
}

/// The node after `node` in tree order, its children passed over.
pub fn nextSkipping(node: *const Node, root: *const Node) ?*Node {
    var at: *const Node = node;
    while (at != root) {
        if (at.next) |n| return n;
        at = at.parent orelse return null;
    }
    return null;
}

/// The first element under `root` whose `id` is `id`, in tree order.
pub fn findId(root: *const Node, id: []const u8) ?*Node {
    var at = root.first;
    while (at) |node| : (at = nextInTree(node, root)) {
        if (node.kind != ELEMENT) continue;
        if (attributeValue(node, "id")) |v| {
            if (mem.eql(u8, v, id)) return node;
        }
    }
    return null;
}

/// Whether `ancestor` is `node` or holds it.
pub fn isInclusiveAncestor(ancestor: *const Node, node: *const Node) bool {
    var at: ?*const Node = node;
    while (at) |n| : (at = n.parent) {
        if (n == ancestor) return true;
    }
    return false;
}

/// Whether `a` comes before `b` in the order of the page: earlier in
/// the tree, or holding it. False for the same node, and for two that
/// are in different trees.
pub fn precedes(a: *const Node, b: *const Node) bool {
    if (a == b) return false;
    var depth_a: usize = 0;
    var depth_b: usize = 0;
    var at: ?*const Node = a.parent;
    while (at) |n| : (at = n.parent) depth_a += 1;
    at = b.parent;
    while (at) |n| : (at = n.parent) depth_b += 1;
    var x = a;
    var y = b;
    var i = depth_a;
    var j = depth_b;
    while (i > j) : (i -= 1) x = x.parent.?;
    while (j > i) : (j -= 1) y = y.parent.?;
    // One holds the other: the one that holds it comes first.
    if (x == y) return depth_a < depth_b;
    while (x.parent != y.parent) {
        x = x.parent orelse return false;
        y = y.parent orelse return false;
    }
    if (x.parent == null) return false;
    var next = x.next;
    while (next) |n| : (next = n.next) {
        if (n == y) return true;
    }
    return false;
}

/// The node a node's tree hangs from: the document's, a fragment's, or
/// the topmost of a tree in nothing.
pub fn rootOf(node: *const Node) *const Node {
    var at: *const Node = node;
    while (at.parent) |p| at = p;
    return at;
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_mod.test_memory;

test "elements named, attributes set and taken away, nodes put in and out" {
    const doc = Doc.create(test_memory, DOCUMENT).?;
    defer doc.destroy();
    const div = doc.newElement("div", NS_HTML, null).?;
    try testing.expect(isHtml(div, .div));
    try testing.expectEqualStrings("http://www.w3.org/1999/xhtml", mem.span(div.namespace.?));
    const custom = doc.newElement("my-thing", NS_HTML, null).?;
    try testing.expectEqual(@as(u32, 0), custom.tag);
    try testing.expectEqualStrings("my-thing", nameOf(custom));
    const template = doc.newElement("template", NS_HTML, null).?;
    try testing.expect(template.content != null);
    try testing.expectEqual(FRAGMENT, template.content.?.kind);
    try testing.expectEqual(Tag.@"var", tagOf("var"));

    try testing.expect(doc.setAttribute(div, "id", "a"));
    try testing.expect(doc.setAttribute(div, "class", "b"));
    try testing.expect(doc.setAttribute(div, "id", "c"));
    try testing.expectEqualStrings("c", attributeValue(div, "id").?);
    try testing.expect(doc.setAttribute(div, "id", null));
    try testing.expectEqual(@as(?[]const u8, null), attributeValue(div, "id"));
    try testing.expectEqualStrings("b", attributeValue(div, "class").?);

    const root = doc.public.node;
    append(root, div);
    const text = doc.newText(TEXT, "one").?;
    append(div, text);
    insertBefore(div, custom, text);
    try testing.expect(div.first == custom and div.last == text and custom.next == text and text.prev == custom);
    try testing.expect(doc.appendText(text, " two"));
    try testing.expectEqualStrings("one two", text.text.?[0..text.length]);
    detach(custom);
    try testing.expect(div.first == text and text.prev == null and custom.parent == null);

    const copy = doc.clone(div, true).?;
    try testing.expectEqualStrings("one two", copy.first.?.text.?[0..copy.first.?.length]);
    try testing.expectEqualStrings("b", attributeValue(copy, "class").?);
    try testing.expect(nextInTree(root, root) == div);
    try testing.expect(nextInTree(div, root) == text);
    try testing.expect(nextInTree(text, root) == null);
}

test "the order of the page: earlier in the tree, or holding" {
    const doc = Doc.create(test_memory, DOCUMENT).?;
    defer doc.destroy();
    const root = doc.public.node;
    const body = doc.newElement("body", NS_HTML, null).?;
    const p = doc.newElement("p", NS_HTML, null).?;
    const em = doc.newElement("em", NS_HTML, null).?;
    const one = doc.newText(TEXT, "one").?;
    const two = doc.newText(TEXT, "two").?;
    const three = doc.newText(TEXT, "three").?;
    append(root, body);
    append(body, p);
    append(p, one);
    append(p, em);
    append(em, two);
    append(body, three);
    try testing.expect(precedes(one, two) and !precedes(two, one));
    try testing.expect(precedes(two, three) and !precedes(three, two));
    try testing.expect(precedes(p, two) and !precedes(two, p));
    try testing.expect(precedes(em, three));
    try testing.expect(!precedes(one, one));
    const loose = doc.newText(TEXT, "loose").?;
    try testing.expect(!precedes(loose, one) and !precedes(one, loose));
}
