// SPDX-License-Identifier: MIT
//! The elements of a tree walked in the order of the page, as
//! css.library's walk takes them: each entered with its place among its
//! siblings, and left once what it holds is walked (`Walk`); and each
//! described as `css.Element` has it (`Describer`). QueryHTML's walk and
//! a page's styling go through it: the query's in the document's tree
//! alone, the page's in the flat tree, its shadow trees in their hosts'
//! places (`Walk.initFlat`), each numbered as its sheets are (`Trees`).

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
const media_mod = @import("page/media.zig");
const scroll_boxes = @import("page/scroll_boxes.zig");
const visited_mod = @import("page/visited.zig");
const flat = @import("flat.zig");

const Node = tree.Node;

pub const Error = memory_mod.Error;

/// An element's place among its parent's elements, from 1, and among
/// those of its name and namespace, as `css.Element` takes it; an
/// element a flat walk hands out from a slot has its place among its
/// host's children, and is `slotted`.
pub const Place = struct { index: u32, count: u32, type_index: u32, type_count: u32, slotted: bool = false };

/// A list of siblings being walked.
pub const Frame = struct {
    /// The next of its nodes to look at.
    at: ?*const Node = null,
    /// Its elements' places, from `places[first]` on.
    first: usize = 0,
    /// Its elements handed out so far.
    done: u32 = 0,
    /// The element whose children it holds; null for the tree's top.
    owner: ?*const Node = null,
    /// A flat walk's: the shadow host whose shadow tree holds the
    /// list's nodes; null for the document's own tree.
    context: ?*const Node = null,
    /// The list is a shadow root's children: `leave_shadow` comes for
    /// its host before the host is left.
    shadow: bool = false,
    /// The list is a host's children, of which those assigned to the
    /// slot `owner` alone - those named `slot_name` - are handed out.
    slotted: bool = false,
    slot_name: []const u8 = "",
    /// The walk's top alone, not its siblings.
    alone: bool = false,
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
///
/// A flat walk (`initFlat`) walks the flat tree (CSS Scoping 1 §2.2,
/// `flat.zig`), as the page is rendered: a shadow host's shadow root's
/// children in place of its own - after `enter_shadow` for it, and
/// before `leave_shadow` for it, which come before it is left -, a
/// slot's assigned nodes in place of its own children - each element
/// with its place among its host's children, `slotted` -, and a host's
/// children assigned to no slot not at all. A walk of the document's
/// tree alone - QueryHTML's - goes into no shadow root.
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
    /// The flat tree is walked (`initFlat`).
    flat: bool = false,
    /// The host to leave next, after its `leave_shadow`.
    leaving: ?*const Node = null,

    const Kind = struct { node: *const Node, count: u32 };

    pub const Event = union(enum) {
        enter: struct { node: *const Node, place: Place },
        leave: *const Node,
        text: *const Node,
        /// A flat walk's: the shadow tree of the host entered last is
        /// walked next; and it was walked, the host to be left next.
        enter_shadow: *const Node,
        leave_shadow: *const Node,
    };

    /// A walk of `top`'s elements; of `top` itself where it is an
    /// element placed nowhere.
    pub fn init(memory: Memory, top: *const Node) Error!Walk {
        var w = Walk{ .memory = memory };
        errdefer w.deinit();
        try w.push(if (top.kind == tree.ELEMENT) top else top.first, null, .{});
        return w;
    }

    /// A walk of what `top` holds, `top` itself not entered: no leaving
    /// comes for it (an inline `<svg>`'s, styled while it is entered).
    pub fn initUnder(memory: Memory, top: *const Node) Error!Walk {
        var w = Walk{ .memory = memory };
        errdefer w.deinit();
        try w.push(top.first, null, .{});
        return w;
    }

    /// A walk of the flat tree from `top`: what a document's node holds,
    /// or an element and what it holds - its siblings not -, its slots
    /// filled from the host of the shadow tree it is in.
    pub fn initFlat(memory: Memory, top: *const Node) Error!Walk {
        var w = Walk{ .memory = memory, .flat = true };
        errdefer w.deinit();
        const context = flat.treeHost(top);
        if (top.kind == tree.ELEMENT) {
            try w.places.append(memory, .{ .index = 1, .count = 1, .type_index = 1, .type_count = 1 });
            try w.frames.append(memory, .{ .at = top, .first = 0, .owner = null, .context = context, .alone = true });
        } else try w.push(top.first, null, .{ .context = context });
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
    fn push(w: *Walk, first: ?*const Node, owner: ?*const Node, how: Frame) Error!void {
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
        var frame = how;
        frame.at = first;
        frame.first = start;
        frame.owner = owner;
        try w.frames.append(w.memory, frame);
    }

    /// What `node`, entered last, holds pushed: in a flat walk its shadow
    /// root's children or its slot's assigned nodes where it has them.
    /// True where they are a shadow tree's.
    fn pushChildren(w: *Walk, node: *const Node) Error!bool {
        if (!w.flat) {
            try w.push(node.first, node, .{});
            return false;
        }
        const context = w.frames.room[w.frames.len - 1].context;
        if (node.kind == tree.ELEMENT) {
            if (node.shadow) |shadow| {
                try w.push(shadow.first, node, .{ .context = node, .shadow = true });
                return true;
            }
            if (tree.isHtml(node, .slot)) if (context) |host| {
                if (flat.slotAssigns(host, node)) {
                    try w.push(host.first, node, .{ .context = flat.treeHost(host), .slotted = true, .slot_name = flat.nameOfSlot(node) });
                    return false;
                }
            };
        }
        try w.push(node.first, node, .{ .context = context });
        return false;
    }

    pub fn next(w: *Walk) Error!?Event {
        if (w.leaving) |host| {
            w.leaving = null;
            return .{ .leave = host };
        }
        if (w.descend) |node| {
            w.descend = null;
            if (try w.pushChildren(node)) return .{ .enter_shadow = node };
        }
        while (w.frames.len > 0) {
            const top = &w.frames.room[w.frames.len - 1];
            while (top.at) |n| {
                top.at = if (top.alone) null else n.next;
                if (n.kind != tree.ELEMENT) {
                    if (w.with_text and n.kind == tree.TEXT) {
                        if (top.slotted and !flat.assignedByName(n, top.slot_name)) continue;
                        return .{ .text = n };
                    }
                    continue;
                }
                var place = w.places.room[top.first + top.done];
                top.done += 1;
                if (top.slotted) {
                    if (!flat.assignedByName(n, top.slot_name)) continue;
                    place.slotted = true;
                }
                w.descend = n;
                return .{ .enter = .{ .node = n, .place = place } };
            }
            const done = w.frames.pop().?;
            w.places.len = done.first;
            if (done.owner) |owner| {
                if (done.shadow) {
                    w.leaving = owner;
                    return .{ .leave_shadow = owner };
                }
                return .{ .leave = owner };
            }
        }
        return null;
    }
};

/// How many elements a flat walk of `node` enters: it, where it is one,
/// and those it holds in the flat tree.
pub fn countFlat(memory: Memory, node: *const Node) Error!usize {
    // Most hold no host and no slot of a shadow tree: counted in the
    // tree as it is.
    const in_shadow = flat.treeHost(node) != null;
    var plain = true;
    var count: usize = 0;
    var at: ?*const Node = node;
    while (at) |c| : (at = tree.nextInTree(c, node)) {
        if (c.kind != tree.ELEMENT) continue;
        count += 1;
        if (c.shadow != null or (in_shadow and tree.isHtml(c, .slot))) {
            plain = false;
            break;
        }
    }
    if (plain) return count;
    var w = try Walk.initFlat(memory, node);
    defer w.deinit();
    var n: usize = 0;
    while (try w.next()) |e| {
        if (e == .enter) n += 1;
    }
    return n;
}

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

/// A document's shadow trees, by their roots: each numbered from 1 in
/// shadow-including tree order (DOM's: a host's shadow root before its
/// children), as a page reads their sheets (`numberTrees`).
pub const Trees = memory_mod.PointerMap(u32);

/// The node after `node` in shadow-including tree order under `root`: a
/// host's shadow tree before its children - a template's content is
/// not walked.
pub fn nextIncludingShadows(node: *const Node, root: *const Node) ?*const Node {
    if (node.kind == tree.ELEMENT) {
        if (node.shadow) |shadow| {
            if (shadow.first) |f| return f;
        }
    }
    if (node.first) |f| return f;
    var at: *const Node = node;
    while (at != root) {
        if (at.next) |n| return n;
        const p = at.parent orelse return null;
        if (flat.isShadowRoot(p)) {
            // Its shadow tree walked, the host's children follow.
            const host = p.host.?;
            if (host.first) |f| return f;
            at = host;
            continue;
        }
        at = p;
    }
    return null;
}

/// The shadow roots under `top` numbered from 1 in shadow-including tree
/// order into `trees`; how many.
pub fn numberTrees(memory: Memory, top: *const Node, trees: *Trees) Error!u32 {
    var count: u32 = 0;
    var at: ?*const Node = top;
    while (at) |n| : (at = nextIncludingShadows(n, top)) {
        if (n.kind != tree.ELEMENT) continue;
        const shadow = n.shadow orelse continue;
        count += 1;
        try trees.put(memory, shadow, count);
    }
    return count;
}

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
    /// The page's films and sounds (`page/media.zig`, since 1.58): a
    /// media element's states (`:playing`, `:paused` ...) its player's.
    /// None, and each is paused.
    media: ?*const media_mod.Players = null,
    /// What the page found of its scroll markers laid out last
    /// (`page/scroll_boxes.zig`, since 1.77): a link of a `scroll-target-
    /// group: auto` element `:target-current` where it is current.
    scroll_marks: ?*const scroll_boxes.Marks = null,
    /// The page's shadow trees by their roots, numbered as their sheets
    /// were read (`CSSA_Tree`): a host is described with its tree's
    /// number. None, and no element hosts one the cascade knows.
    trees: ?*const Trees = null,
    /// Which of the page's links were visited (`page/visited.zig`,
    /// since 1.78): a link of them `css.ElementState.visited`. None, and
    /// none was.
    visited: ?*visited_mod.Visited = null,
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
        if (d.media) |ms| if (ms.of(node)) |p| p.stateInto(&state);
        if (d.top) |t| {
            state.modal = t.isModal(node);
            state.popover_open = t.isPopoverOpen(node);
        }
        const u = d.user;
        // The chains go up the flat tree: a slot holds what is put in it,
        // a host what its shadow tree shows (as Blink's
        // `FlatTreeTraversal`); a host has the focus where an element in
        // its shadow tree has it, but shows none (`:focus-visible`).
        if (u.hover) |n| state.hover = flat.isInclusiveAncestor(node, n);
        if (u.active) |n| state.active = flat.isInclusiveAncestor(node, n);
        if (u.focus) |n| {
            state.focus = n == node or (node.shadow != null and flat.inShadowOf(node, n));
            state.focus_within = flat.isInclusiveAncestor(node, n);
            state.focus_visible = u.focus_visible and n == node;
        }
        if (u.target) |n| {
            state.target = n == node;
            state.target_within = flat.isInclusiveAncestor(node, n);
        }
        if (d.scroll_marks) |marks| if (marks.count > 0) {
            if (marks.get(node)) |m| state.target_current = m.link and m.current;
        };
        if (state.link) if (d.visited) |v| {
            state.visited = try v.of(d.memory, node);
        };
        return state;
    }

    /// The number of the shadow tree `node` hosts; 0 for none.
    pub fn treeOf(d: *const Describer, node: *const Node) u32 {
        const shadow = node.shadow orelse return 0;
        const trees = d.trees orelse return 0;
        return if (trees.get(shadow)) |n| n.* else 0;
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
                .slotted = place.slotted,
            },
            .marks = marks,
            .shadow_tree = d.treeOf(node),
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

fn expectFlatWalk(top: *const Node, expected: []const u8) !void {
    var w = try Walk.initFlat(memory_mod.test_memory, top);
    defer w.deinit();
    w.with_text = true;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(std.testing.allocator);
    const a = std.testing.allocator;
    while (try w.next()) |e| switch (e) {
        .enter => |x| if (x.place.slotted)
            try out.print(a, "<{s}@{d}/{d}>", .{ tree.nameOf(x.node), x.place.index, x.place.count })
        else
            try out.print(a, "<{s}>", .{tree.nameOf(x.node)}),
        .leave => |n| try out.print(a, "</{s}>", .{tree.nameOf(n)}),
        .text => |n| try out.appendSlice(a, n.text.?[0..n.length]),
        .enter_shadow => try out.append(a, '{'),
        .leave_shadow => try out.append(a, '}'),
    };
    try std.testing.expectEqualStrings(expected, out.items);
}

test "a flat walk: a host's shadow tree in place of its children, its slots filled, each slotted element in its place among the host's children" {
    const parse = @import("parse.zig");
    const parsed = try parse.parse(memory_mod.test_memory,
        \\<div id=h><template shadowrootmode=open><b>[<slot name=t>no</slot>]</b><slot>none</slot><slot name=zz>left</slot></template><i>x</i><span slot=t>T</span>a<em>e</em><u slot=gone>u</u></div><p>after</p>
    , .{});
    defer parsed.doc.destroy();
    const top = parsed.doc.public.node;
    // `u` names no slot: it is not walked, and `zz`'s fallback shows.
    try expectFlatWalk(top, "<html><head></head><body><div>{<b>[<slot><span@2/4>T</span></slot>]</b><slot><i@1/4>x</i>a<em@3/4>e</em></slot><slot>left</slot>}</div><p>after</p></body></html>");
    try std.testing.expectEqual(@as(usize, 12), try countFlat(memory_mod.test_memory, top));
    // A walk from the host, or from an element in its shadow tree.
    const host = tree.findId(top, "h").?;
    try expectFlatWalk(host, "<div>{<b>[<slot><span@2/4>T</span></slot>]</b><slot><i@1/4>x</i>a<em@3/4>e</em></slot><slot>left</slot>}</div>");
    try expectFlatWalk(host.shadow.?.first.?, "<b>[<slot><span@2/4>T</span></slot>]</b>");
    try std.testing.expectEqual(@as(usize, 3), try countFlat(memory_mod.test_memory, host.shadow.?.first.?));
    // A query's walk stays in the document's tree.
    var w = try Walk.init(memory_mod.test_memory, top);
    defer w.deinit();
    var names: std.ArrayList(u8) = .empty;
    defer names.deinit(std.testing.allocator);
    while (try w.next()) |e| if (e == .enter) try names.appendSlice(std.testing.allocator, tree.nameOf(e.enter.node));
    try std.testing.expectEqualStrings("htmlheadbodydivispanemup", names.items);
}

test "shadow trees numbered in shadow-including tree order: a host's before its children's" {
    const parse = @import("parse.zig");
    const parsed = try parse.parse(memory_mod.test_memory,
        \\<div id=a><template shadowrootmode=open><div id=b><template shadowrootmode=open>x</template></div></template><div id=c><template shadowrootmode=open>y</template></div></div><span id=d><template shadowrootmode=closed>z</template></span>
    , .{});
    defer parsed.doc.destroy();
    const top = parsed.doc.public.node;
    var trees: Trees = .{};
    defer trees.deinit(memory_mod.test_memory);
    try std.testing.expectEqual(@as(u32, 4), try numberTrees(memory_mod.test_memory, top, &trees));
    const a = tree.findId(top, "a").?;
    const b = tree.findId(a.shadow.?, "b").?;
    try std.testing.expectEqual(@as(u32, 1), trees.get(a.shadow.?).?.*);
    try std.testing.expectEqual(@as(u32, 2), trees.get(b.shadow.?).?.*);
    try std.testing.expectEqual(@as(u32, 3), trees.get(tree.findId(top, "c").?.shadow.?).?.*);
    try std.testing.expectEqual(@as(u32, 4), trees.get(tree.findId(top, "d").?.shadow.?).?.*);
    var d = Describer{ .memory = memory_mod.test_memory, .html_document = true, .trees = &trees };
    defer d.deinit();
    const e = try d.describe(b, .{ .index = 1, .count = 1, .type_index = 1, .type_count = 1 }, null);
    try std.testing.expectEqual(@as(u32, 2), e.shadow_tree);
    try std.testing.expect(!e.flags.slotted);
}
