// SPDX-License-Identifier: MIT
//! The elements of a tree walked in the order of the page, as
//! css.library's walk takes them: each entered with its place among its
//! siblings, and left once what it holds is walked (`Walk`); and each
//! described as `css.Element` has it (`Describer`). QueryHTML's walk and
//! a page's styling go through it.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("tree.zig");
const states = @import("states.zig");
const forms_mod = @import("page/forms.zig");
const top_mod = @import("page/top.zig");
const animate = @import("page/animate.zig");

const Node = tree.Node;

pub const Error = memory_mod.Error;

/// An element's place among its parent's elements, from 1, and among
/// those of its name and namespace, as `css.Element` takes it.
pub const Place = struct { index: u32, count: u32, type_index: u32, type_count: u32 };

/// A list of siblings being walked.
pub const Frame = struct {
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
pub const Walk = struct {
    memory: Memory,
    frames: List(Frame) = .{},
    places: List(Place) = .{},
    kinds: List(Kind) = .{},
    /// The element entered last, whose children come next.
    descend: ?*const Node = null,
    /// Text nodes are handed out too, each in its place among the
    /// elements (`text`); a query's walk takes elements only.
    with_text: bool = false,

    const Kind = struct { node: *const Node, count: u32 };

    pub const Event = union(enum) {
        enter: struct { node: *const Node, place: Place },
        leave: *const Node,
        text: *const Node,
    };

    /// A walk of `top`'s elements; of `top` itself where it is an
    /// element placed nowhere.
    pub fn init(memory: Memory, top: *const Node) Error!Walk {
        var w = Walk{ .memory = memory };
        errdefer w.deinit();
        try w.push(if (top.kind == tree.ELEMENT) top else top.first, null);
        return w;
    }

    /// A walk of what `top` holds, `top` itself not entered: no leaving
    /// comes for it (an inline `<svg>`'s, styled while it is entered).
    pub fn initUnder(memory: Memory, top: *const Node) Error!Walk {
        var w = Walk{ .memory = memory };
        errdefer w.deinit();
        try w.push(top.first, null);
        return w;
    }

    pub fn deinit(w: *Walk) void {
        w.frames.deinit(w.memory);
        w.places.deinit(w.memory);
        w.kinds.deinit(w.memory);
    }

    /// The element entered last walked without what it holds: no leaving
    /// comes for it.
    pub fn skipChildren(w: *Walk) void {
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

    pub fn next(w: *Walk) Error!?Event {
        if (w.descend) |node| {
            w.descend = null;
            try w.push(node.first, node);
        }
        while (w.frames.len > 0) {
            const top = &w.frames.room[w.frames.len - 1];
            while (top.at) |n| {
                top.at = n.next;
                if (n.kind != tree.ELEMENT) {
                    if (w.with_text and n.kind == tree.TEXT) return .{ .text = n };
                    continue;
                }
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
pub fn countElements(node: *const Node) usize {
    var n: usize = @intFromBool(node.kind == tree.ELEMENT);
    var at = node.first;
    while (at) |c| : (at = tree.nextInTree(c, node)) {
        if (c.kind == tree.ELEMENT) n += 1;
    }
    return n;
}

/// The states a user or a program gives elements (html.library's
/// `SetNodeState`), each held by one element at a time: the element
/// pointed at, the one pressed, the one with the focus, the one gone to.
/// The elements it is in have a part of it too: `:hover` and `:active`
/// are theirs as well, and `:focus-within` and `:target-within`.
pub const UserStates = struct {
    hover: ?*const Node = null,
    active: ?*const Node = null,
    focus: ?*const Node = null,
    target: ?*const Node = null,
    /// The focus is shown: `focus` matches `:focus-visible` (since 1.42).
    focus_visible: bool = false,
};

/// The size containers laid out, by their elements: the content box of
/// each, in pixels.
pub const ContainerSizes = memory_mod.PointerMap([2]f32);

/// Elements described as `css.Element` has them, in room reused for
/// each: css.library copies what it keeps.
pub const Describer = struct {
    memory: Memory,
    /// The document was read as HTML: its HTML elements' names are
    /// matched in any case.
    html_document: bool,
    /// What a page's program has given its elements.
    user: UserStates = .{},
    /// What was done to a page's fields: their checkedness, options,
    /// values and validity; none, and they are as the page was read.
    forms: ?*const forms_mod.Forms = null,
    /// The page's top layer: its modal dialogs (`:modal`) and its
    /// popovers showing (`:popover-open`); none.
    top: ?*const top_mod.TopLayer = null,
    /// The size containers as the page's last layout laid them out
    /// (CSS Conditional 5's container queries): each one's content box,
    /// in pixels, which `@container` and the `cq` units of what it holds
    /// ask; none, and none is laid out.
    containers: ?*const ContainerSizes = null,
    /// The page's animations and transitions (`page/animate.zig`), at
    /// `time`: each element's times and transitions told the cascade;
    /// none, and none runs.
    motions: ?*animate.Motions = null,
    time: f64 = 0,
    /// Room for a field's value as its states are found.
    scratch: List(u8) = .{},
    bytes: List(u8) = .{},
    classes: List([*:0]const u8) = .{},
    attributes: List(css.Attribute) = .{},

    pub fn deinit(d: *Describer) void {
        d.scratch.deinit(d.memory);
        d.bytes.deinit(d.memory);
        d.classes.deinit(d.memory);
        d.attributes.deinit(d.memory);
    }

    /// An element's states: those of its own, those its fields have as
    /// they were used, and those the program gave it or an element in it.
    fn stateOf(d: *Describer, node: *const Node) Error!css.ElementState {
        var state = states.of(node);
        if (node.kind == tree.ELEMENT) try forms_mod.adjust(d.forms, node, &state, &d.scratch, d.memory);
        if (d.top) |t| {
            state.modal = t.isModal(node);
            state.popover_open = t.isPopoverOpen(node);
        }
        const u = d.user;
        if (u.hover) |n| state.hover = tree.isInclusiveAncestor(node, n);
        if (u.active) |n| state.active = tree.isInclusiveAncestor(node, n);
        if (u.focus) |n| {
            state.focus = n == node;
            state.focus_within = tree.isInclusiveAncestor(node, n);
            state.focus_visible = u.focus_visible and n == node;
        }
        if (u.target) |n| {
            state.target = n == node;
            state.target_within = tree.isInclusiveAncestor(node, n);
        }
        return state;
    }

    pub fn describe(d: *Describer, node: *const Node, place: Place, marks: ?[*]u32) Error!css.Element {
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
        const laid: ?*const [2]f32 = if (d.containers) |c| c.get(node) else null;
        var e = css.Element{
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
            .state = try d.stateOf(node),
            .index = place.index,
            .count = place.count,
            .type_index = place.type_index,
            .type_count = place.type_count,
            .container_width = if (laid) |size| size[0] else 0,
            .container_height = if (laid) |size| size[1] else 0,
            .flags = .{
                .not_html = !(node.space == tree.NS_HTML and d.html_document),
                .root = if (node.parent) |p| p.kind == tree.DOCUMENT else false,
                .empty = isEmpty(node),
                .rtl = states.isRightToLeft(node),
                .container_laid = laid != null,
            },
            .marks = marks,
        };
        if (d.motions) |ms| try ms.describe(d.memory, node, d.time, &e);
        return e;
    }
};

/// `:empty`: no element and no text in it; comments and processing
/// instructions do not count.
pub fn isEmpty(node: *const Node) bool {
    var child = node.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == tree.ELEMENT or (c.kind == tree.TEXT and c.length > 0)) return false;
    }
    return true;
}
