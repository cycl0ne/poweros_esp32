// SPDX-License-Identifier: MIT
//! QueryHTML's walk: the elements of the tree a node is in handed to a
//! cascade as css.library walks one - each described as `css.Element`
//! has it, in the order of the page -, and those at or under the node
//! that the cascade's selector matches gathered, in that order.
//!
//! The cascade is any type with the calls css.library's walk is made of
//! (`query` says which): html.library's goes through css.library's jump
//! table, a host test's to the `css` module itself.
//!
//! **Two walks where the selector looks ahead.** `:has()`, and
//! `:nth-last-child()` and `:nth-last-of-type()` with `of`, ask what
//! comes after an element: a first walk over the whole tree answers
//! them, in the words each element is given, and the second reads them.
//! **The second walk is short.** What it gathers lies at or under the
//! node, and a selector looks at nothing of an element but the elements
//! above it and the siblings before them: the walk enters the node's
//! ancestors, the siblings before each - not what they hold -, and the
//! node with all it holds, and stops when it leaves the node. The node
//! is `:scope` while it is open.
//!
//! What it walks is the tree the node is in: a document's, a template's
//! content, a shadow root's, or one placed nowhere. A template's content
//! and a shadow root are trees of their own, which a walk does not
//! enter, as `querySelector()` does not.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("tree.zig");
const states = @import("states.zig");

const Node = tree.Node;

pub const Error = memory_mod.Error;

/// An element's place among its parent's elements, from 1, and among
/// those of its name and namespace, as `css.Element` takes it.
const Place = struct { index: u32, count: u32, type_index: u32, type_count: u32 };

/// A list of siblings being walked.
const Frame = struct {
    /// The next of its nodes to look at.
    at: ?*const Node,
    /// Its elements' places, from `places[first]` on.
    first: usize,
    /// Its elements handed out so far.
    done: u32 = 0,
    /// The element whose children it holds; null for the tree's top.
    owner: ?*const Node,
};

/// Elements of the same type: the same name in the same namespace.
fn sameType(a: *const Node, b: *const Node) bool {
    if (a.space != b.space or a.tag != b.tag) return false;
    if (a.tag != 0) return true;
    if (!mem.eql(u8, tree.nameOf(a), tree.nameOf(b))) return false;
    if (a.space != tree.NS_OTHER) return true;
    const x = a.namespace orelse return b.namespace == null;
    const y = b.namespace orelse return false;
    return mem.eql(u8, mem.span(x), mem.span(y));
}

/// The elements of a tree in the order of the page, each entered and,
/// once what it holds is walked, left, with its place among its
/// siblings. Memory of its own keeps its place, not the stack.
const Walk = struct {
    memory: Memory,
    frames: List(Frame) = .{},
    places: List(Place) = .{},
    kinds: List(Kind) = .{},
    /// The element entered last, whose children come next.
    descend: ?*const Node = null,

    const Kind = struct { node: *const Node, count: u32 };

    const Event = union(enum) {
        enter: struct { node: *const Node, place: Place },
        leave: *const Node,
    };

    /// A walk of `top`'s elements; of `top` itself where it is an
    /// element placed nowhere.
    fn init(memory: Memory, top: *const Node) Error!Walk {
        var w = Walk{ .memory = memory };
        errdefer w.deinit();
        try w.push(if (top.kind == tree.ELEMENT) top else top.first, null);
        return w;
    }

    fn deinit(w: *Walk) void {
        w.frames.deinit(w.memory);
        w.places.deinit(w.memory);
        w.kinds.deinit(w.memory);
    }

    /// The element entered last walked without what it holds: no leaving
    /// comes for it.
    fn skipChildren(w: *Walk) void {
        w.descend = null;
    }

    /// The siblings from `first` on, their elements' places worked out.
    fn push(w: *Walk, first: ?*const Node, owner: ?*const Node) Error!void {
        const start = w.places.len;
        w.kinds.clear();
        var count: u32 = 0;
        var at = first;
        while (at) |n| : (at = n.next) {
            if (n.kind != tree.ELEMENT) continue;
            count += 1;
            const k = for (w.kinds.items(), 0..) |kind, i| {
                if (sameType(kind.node, n)) break i;
            } else blk: {
                try w.kinds.append(w.memory, .{ .node = n, .count = 0 });
                break :blk w.kinds.len - 1;
            };
            w.kinds.room[k].count += 1;
            // The kind's number kept in `type_count` until all are counted.
            try w.places.append(w.memory, .{ .index = count, .count = 0, .type_index = w.kinds.room[k].count, .type_count = @intCast(k) });
        }
        for (w.places.items()[start..]) |*p| {
            p.count = count;
            p.type_count = w.kinds.room[p.type_count].count;
        }
        try w.frames.append(w.memory, .{ .at = first, .first = start, .owner = owner });
    }

    fn next(w: *Walk) Error!?Event {
        if (w.descend) |node| {
            w.descend = null;
            try w.push(node.first, node);
        }
        while (w.frames.len > 0) {
            const top = &w.frames.room[w.frames.len - 1];
            while (top.at) |n| {
                top.at = n.next;
                if (n.kind != tree.ELEMENT) continue;
                const place = w.places.room[top.first + top.done];
                top.done += 1;
                w.descend = n;
                return .{ .enter = .{ .node = n, .place = place } };
            }
            const done = w.frames.pop().?;
            w.places.len = done.first;
            if (done.owner) |owner| return .{ .leave = owner };
        }
        return null;
    }
};

/// How many elements a walk of `node` enters: it, where it is one, and
/// those it holds.
fn countElements(node: *const Node) usize {
    var n: usize = @intFromBool(node.kind == tree.ELEMENT);
    var at = node.first;
    while (at) |c| : (at = tree.nextInTree(c, node)) {
        if (c.kind == tree.ELEMENT) n += 1;
    }
    return n;
}

/// Elements described as `css.Element` has them, in room reused for
/// each: css.library copies what it keeps.
const Describer = struct {
    memory: Memory,
    /// The document was read as HTML: its HTML elements' names are
    /// matched in any case.
    html_document: bool,
    bytes: List(u8) = .{},
    classes: List([*:0]const u8) = .{},
    attributes: List(css.Attribute) = .{},

    fn deinit(d: *Describer) void {
        d.bytes.deinit(d.memory);
        d.classes.deinit(d.memory);
        d.attributes.deinit(d.memory);
    }

    fn describe(d: *Describer, node: *const Node, place: Place, marks: ?[*]u32) Error!css.Element {
        d.bytes.clear();
        d.classes.clear();
        d.attributes.clear();
        // The classes, each with a NUL, then where each starts.
        if (tree.attributeValue(node, "class")) |value| {
            var it = mem.tokenizeAny(u8, value, " \t\n\r\x0C");
            while (it.next()) |token| {
                try d.bytes.appendSlice(d.memory, token);
                try d.bytes.append(d.memory, 0);
            }
            const all = d.bytes.items();
            var start: usize = 0;
            for (all, 0..) |c, i| {
                if (c != 0) continue;
                try d.classes.append(d.memory, all[start..i :0].ptr);
                start = i + 1;
            }
        }
        for (tree.attributesOf(node)) |a| {
            try d.attributes.append(d.memory, .{ .name = a.name, .namespace = a.namespace, .value = a.value });
        }
        const id: ?[*:0]const u8 = if (tree.attribute(node, "id")) |a| (if (a.length > 0) a.value else null) else null;
        return .{
            .name = node.name.?,
            .namespace = switch (node.space) {
                tree.NS_HTML => null,
                tree.NS_NONE => "",
                else => node.namespace,
            },
            .id = id,
            .classes = if (d.classes.len > 0) d.classes.items().ptr else null,
            .class_count = @intCast(d.classes.len),
            .attribute_count = @intCast(d.attributes.len),
            .attributes = if (d.attributes.len > 0) d.attributes.items().ptr else null,
            .lang = states.languageOf(node),
            .state = states.of(node),
            .index = place.index,
            .count = place.count,
            .type_index = place.type_index,
            .type_count = place.type_count,
            .flags = .{
                .not_html = !(node.space == tree.NS_HTML and d.html_document),
                .root = if (node.parent) |p| p.kind == tree.DOCUMENT else false,
                .empty = isEmpty(node),
                .rtl = states.isRightToLeft(node),
            },
            .marks = marks,
        };
    }
};

/// `:empty`: no element and no text in it; comments and processing
/// instructions do not count.
fn isEmpty(node: *const Node) bool {
    var child = node.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == tree.ELEMENT or (c.kind == tree.TEXT and c.length > 0)) return false;
    }
    return true;
}

/// What a query found.
pub const Found = struct {
    /// Where the elements found go, the first as many as there is room
    /// for.
    into: []*Node = &.{},
    /// How many were found, also those there was no room for.
    count: u32 = 0,
    /// Whether to stop at the first.
    first_only: bool = false,
};

/// The elements at or under `from` the cascade's selector names, into
/// `found`, in the order of the page. `cascade` answers as css.library's
/// calls do, with its selector added (`AddSelector`):
/// `usesLookAhead() bool` (CascadeUsesHas), `markWords() u32`
/// (CascadeMarkWords), `mark(*const css.Element) bool` (MarkElement),
/// `style(*const css.Element) bool` (StyleElement, true for a style),
/// `scope()` (ScopeElement), `matches() bool` (MatchSelector of the
/// selector), `leave()` (LeaveElement) and `reset()` (ResetCascade).
/// Nothing is found under a node that is no document, fragment or
/// element. OutOfMemory where the walk or the cascade had not the
/// memory: what it found so far is in `found`, and the cascade is left
/// in the walk, to be given back.
pub fn query(memory: Memory, cascade: anytype, from: *const Node, found: *Found) Error!void {
    switch (from.kind) {
        tree.DOCUMENT, tree.FRAGMENT, tree.ELEMENT => {},
        else => return,
    }
    const top = tree.rootOf(from);
    var d = Describer{
        .memory = memory,
        .html_document = if (from.document) |doc| doc.flags & sdk_html.HTMLDF_XML == 0 else true,
    };
    defer d.deinit();

    // The first walk, over the whole tree, where the selector looks
    // ahead.
    var marks: []u32 = &.{};
    defer memory.free(u32, marks);
    var words: u32 = 0;
    if (cascade.usesLookAhead()) {
        words = cascade.markWords();
        marks = memory.alloc(u32, countElements(top) * words) orelse return error.OutOfMemory;
        @memset(marks, 0);
        var w = try Walk.init(memory, top);
        defer w.deinit();
        var order: usize = 0;
        while (try w.next()) |event| switch (event) {
            .enter => |e| {
                const element = try d.describe(e.node, e.place, marks[order * words ..].ptr);
                order += 1;
                if (!cascade.mark(&element)) return error.OutOfMemory;
            },
            .leave => cascade.leave(),
        };
        cascade.reset();
    }

    // The elements above `from`, from the top down.
    var path: List(*const Node) = .{};
    defer path.deinit(memory);
    if (from.kind == tree.ELEMENT) {
        var at: ?*const Node = from;
        while (at) |n| : (at = n.parent) {
            if (n.kind == tree.ELEMENT) try path.append(memory, n);
        }
        mem.reverse(*const Node, path.items());
    }
    const whole = from.kind != tree.ELEMENT;
    var w = try Walk.init(memory, top);
    defer w.deinit();
    var order: usize = 0;
    var depth: usize = 0;
    var inside = whole;
    while (try w.next()) |event| switch (event) {
        .enter => |e| {
            const on_path = !inside and depth < path.len and path.items()[depth] == e.node;
            const element = try d.describe(e.node, e.place, if (words > 0) marks[order * words ..].ptr else null);
            order += 1;
            if (!cascade.style(&element)) return error.OutOfMemory;
            depth += 1;
            if (e.node == from) {
                inside = true;
                cascade.scope();
            }
            if (inside) {
                if (cascade.matches()) {
                    if (found.count < found.into.len) found.into[found.count] = @constCast(e.node);
                    found.count += 1;
                    if (found.first_only) return;
                }
            } else if (!on_path) {
                // A sibling before an ancestor: what it holds is passed
                // over, and its marks with it.
                w.skipChildren();
                order += countElements(e.node) - 1;
                cascade.leave();
                depth -= 1;
            }
        },
        .leave => |node| {
            cascade.leave();
            depth -= 1;
            if (node == from) return;
        },
    };
}
