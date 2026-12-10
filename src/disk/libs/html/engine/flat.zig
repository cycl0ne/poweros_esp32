// SPDX-License-Identifier: MIT
//! A walk of the flat tree (CSS Scoping §2.2): a shadow host's children
//! are its shadow root's, a slot's are the nodes assigned to it - its
//! host's children whose `slot` names it, the first slot of that name in
//! tree order taking them - or, with none, its own. A template's content
//! is not walked. The walk keeps its place in memory of its own, not on
//! the stack.
//!
//! `next` hands out entering a node and, once its children are walked,
//! leaving it; `skipChildren` after entering one leaves its children out,
//! and then no leaving comes for it.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("tree.zig");
const sdk_html = @import("sdk").html;

const Node = tree.Node;

pub const Error = memory_mod.Error;

pub const Event = union(enum) { enter: *const Node, leave: *const Node };

const Frame = struct {
    /// The node to hand out next; null when the list is done.
    at: ?*const Node,
    /// Left when the list is done; null for the walk's root, handed out
    /// alone.
    owner: ?*const Node,
    /// The shadow host whose shadow tree holds the list's nodes; null
    /// for a document's own tree.
    host: ?*const Node,
    /// A slot's assigned nodes: `at` walks `light`'s children, those
    /// assigned to `slot`.
    slot: ?*const Node = null,
    light: ?*const Node = null,
};

pub const Walker = struct {
    memory: Memory,
    frames: List(Frame) = .{},
    /// The node last entered, whose children come next.
    descend: ?*const Node = null,

    pub fn init(memory: Memory, root: *const Node) Error!Walker {
        var w: Walker = .{ .memory = memory };
        try w.frames.append(memory, .{ .at = root, .owner = null, .host = treeHost(root) });
        return w;
    }

    pub fn deinit(w: *Walker) void {
        w.frames.deinit(w.memory);
    }

    pub fn skipChildren(w: *Walker) void {
        w.descend = null;
    }

    pub fn next(w: *Walker) Error!?Event {
        if (w.descend) |node| {
            w.descend = null;
            try w.pushChildren(node);
        }
        while (w.frames.len > 0) {
            const top = &w.frames.room[w.frames.len - 1];
            const node = top.at orelse {
                const done = w.frames.pop().?;
                if (done.owner) |owner| return .{ .leave = owner };
                continue;
            };
            top.at = if (top.owner == null) null else if (top.slot) |slot| nextAssigned(top.light.?, slot, node.next) else node.next;
            if (node.kind == tree.ELEMENT or node.kind == tree.DOCUMENT or node.kind == tree.FRAGMENT) w.descend = node;
            return .{ .enter = node };
        }
        return null;
    }

    fn pushChildren(w: *Walker, node: *const Node) Error!void {
        const context = w.frames.room[w.frames.len - 1].host;
        if (node.kind == tree.ELEMENT) {
            if (node.shadow) |shadow| {
                return w.frames.append(w.memory, .{ .at = shadow.first, .owner = node, .host = node });
            }
            if (tree.isHtml(node, .slot)) {
                if (context) |host| {
                    if (nextAssigned(host, node, host.first)) |first| {
                        return w.frames.append(w.memory, .{ .at = first, .owner = node, .host = treeHost(host), .slot = node, .light = host });
                    }
                }
            }
            if (tree.isHtml(node, .template)) return w.frames.append(w.memory, .{ .at = null, .owner = node, .host = context });
        }
        // A shadow root walked as the root: its host's tree is the root's.
        try w.frames.append(w.memory, .{ .at = node.first, .owner = node, .host = context });
    }
};

/// The shadow host whose shadow tree `node` is in; null for a node in a
/// document's own tree, in a template's content, or placed nowhere.
pub fn treeHost(node: *const Node) ?*const Node {
    var at = node;
    while (at.parent) |p| at = p;
    const host = at.host orelse return null;
    return if (host.shadow == at) host else null;
}

/// The shadow root `node` is, where it is one: a fragment its host
/// holds as `shadow`.
pub fn isShadowRoot(node: *const Node) bool {
    const host = node.host orelse return false;
    return node.kind == tree.FRAGMENT and host.shadow == node;
}

/// A node's parent in the flat tree: a shadow root's top nodes' is its
/// host, a host's child's the slot it is assigned to - none where it is
/// in none, and it is not in the flat tree -, any other's its parent.
pub fn parentOf(node: *const Node) ?*const Node {
    const p = node.parent orelse return null;
    if (isShadowRoot(p)) return p.host;
    if (p.kind == tree.ELEMENT and p.shadow != null) return assignedSlot(p, node);
    return p;
}

/// Whether `node` is assigned to a slot: a host's child its shadow tree
/// puts in one.
pub fn isSlotted(node: *const Node) bool {
    const p = node.parent orelse return false;
    if (p.kind != tree.ELEMENT or p.shadow == null) return false;
    return assignedSlot(p, node) != null;
}

/// Whether `ancestor` is `node` or holds it in the flat tree.
pub fn isInclusiveAncestor(ancestor: *const Node, node: *const Node) bool {
    var at: ?*const Node = node;
    while (at) |n| : (at = parentOf(n)) {
        if (n == ancestor) return true;
    }
    return false;
}

/// Whether `a` comes before `b` in the order of the flat tree - as a
/// page shows them -: earlier, or holding it. False for the same node,
/// and for two not in one flat tree. The children of a node in the flat
/// tree are siblings in a tree - a shadow root's, a host's -, so their
/// order is theirs there.
pub fn precedes(a: *const Node, b: *const Node) bool {
    if (a == b) return false;
    var depth_a: usize = 0;
    var depth_b: usize = 0;
    var at: ?*const Node = parentOf(a);
    while (at) |n| : (at = parentOf(n)) depth_a += 1;
    at = parentOf(b);
    while (at) |n| : (at = parentOf(n)) depth_b += 1;
    var x = a;
    var y = b;
    var i = depth_a;
    var j = depth_b;
    while (i > j) : (i -= 1) x = parentOf(x).?;
    while (j > i) : (j -= 1) y = parentOf(y).?;
    // One holds the other: the one that holds it comes first.
    if (x == y) return depth_a < depth_b;
    while (parentOf(x) != parentOf(y)) {
        x = parentOf(x) orelse return false;
        y = parentOf(y) orelse return false;
    }
    if (parentOf(x) == null) return false;
    var next = x.next;
    while (next) |n| : (next = n.next) {
        if (n == y) return true;
    }
    return false;
}

/// Whether `node` is in the shadow tree of `host`, or of a host in it,
/// down any depth: a shadow-including descendant through shadow roots.
pub fn inShadowOf(host: *const Node, node: *const Node) bool {
    var at = treeHost(node);
    while (at) |h| : (at = treeHost(h)) {
        if (h == host) return true;
    }
    return false;
}

/// Whether `slot` takes nodes of its host's: a slot in a shadow tree
/// that assigns by name, the first of its name there, and a child of the
/// host named for it. Its own children show where it does not.
pub fn slotAssigns(host: *const Node, slot: *const Node) bool {
    const shadow = host.shadow orelse return false;
    if (shadow.flags & sdk_html.HTMLNF_MANUAL_SLOTS != 0) return false;
    const name = nameOfSlot(slot);
    var at = shadow.first;
    while (at) |n| : (at = tree.nextInTree(n, shadow)) {
        if (tree.isHtml(n, .slot) and mem.eql(u8, nameOfSlot(n), name)) {
            if (n != slot) return false;
            break;
        }
    } else return false;
    var child = host.first;
    while (child) |c| : (child = c.next) {
        if (assignedByName(c, name)) return true;
    }
    return false;
}

/// Whether `node`, a child of a host, is assigned to `slot`, which is the
/// first slot named `name` in the host's shadow tree and assigns by name.
pub fn assignedByName(node: *const Node, name: []const u8) bool {
    if (node.kind != tree.ELEMENT and node.kind != tree.TEXT) return false;
    return mem.eql(u8, slotName(node), name);
}

/// A slot's name, as the slottables name it: its `name`, else "".
pub fn nameOfSlot(slot: *const Node) []const u8 {
    return tree.attributeValue(slot, "name") orelse "";
}

/// A slottable's slot name: an element's `slot`, else "".
fn slotName(node: *const Node) []const u8 {
    if (node.kind != tree.ELEMENT) return "";
    return tree.attributeValue(node, "slot") orelse "";
}

/// The slot a host's child is assigned to: the first slot in its shadow
/// tree named as the child's slot name. None where the shadow root
/// assigns by hand, which only a script does.
pub fn assignedSlot(host: *const Node, child: *const Node) ?*const Node {
    if (child.kind != tree.ELEMENT and child.kind != tree.TEXT) return null;
    const shadow = host.shadow orelse return null;
    if (shadow.flags & sdk_html.HTMLNF_MANUAL_SLOTS != 0) return null;
    const name = slotName(child);
    var at = shadow.first;
    while (at) |n| : (at = tree.nextInTree(n, shadow)) {
        if (tree.isHtml(n, .slot) and mem.eql(u8, tree.attributeValue(n, "name") orelse "", name)) return n;
    }
    return null;
}

/// From `from` on among `host`'s children, the first assigned to `slot`.
fn nextAssigned(host: *const Node, slot: *const Node, from: ?*const Node) ?*const Node {
    var at = from;
    while (at) |c| : (at = c.next) {
        if (assignedSlot(host, c) == slot) return c;
    }
    return null;
}

fn expectWalk(root: *const Node, expected: []const u8) !void {
    var w = try Walker.init(memory_mod.test_memory, root);
    defer w.deinit();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(std.testing.allocator);
    while (try w.next()) |e| switch (e) {
        .enter => |n| if (n.kind == tree.TEXT) try out.appendSlice(std.testing.allocator, n.text.?[0..n.length]) else if (n.kind == tree.ELEMENT) try out.print(std.testing.allocator, "<{s}>", .{tree.nameOf(n)}),
        .leave => |n| if (n.kind == tree.ELEMENT) try out.print(std.testing.allocator, "</{s}>", .{tree.nameOf(n)}),
    };
    try std.testing.expectEqualStrings(expected, out.items);
}

test "the flat tree: a shadow root in place of its host's children, slots filled" {
    const parse = @import("parse.zig");
    const parsed = try parse.parse(memory_mod.test_memory,
        \\<div id=h><template shadowrootmode=open><b>[<slot name=t>no title</slot>]</b><slot>none</slot><i><slot name=x>fallback</slot><slot name=t>second</slot></i><p id=in><slot name=t></slot></p></template><span slot=t>T</span>a<em>e</em></div><p>after</p>
    , .{});
    defer parsed.doc.destroy();
    const host = tree.findId(parsed.doc.public.node, "h").?;
    // The walk keeps to its root, and the second slot named `t` gets
    // nothing: its own children show.
    try expectWalk(host, "<div><b>[<slot><span>T</span></slot>]</b><slot>a<em>e</em></slot><i><slot>fallback</slot><slot>second</slot></i><p><slot></slot></p></div>");
    // A walk begun in the shadow tree fills its slots from the host.
    const shadow = host.shadow.?;
    try std.testing.expect(treeHost(shadow.first.?) == host);
    try expectWalk(shadow.first.?, "<b>[<slot><span>T</span></slot>]</b>");
    try expectWalk(shadow, "<b>[<slot><span>T</span></slot>]</b><slot>a<em>e</em></slot><i><slot>fallback</slot><slot>second</slot></i><p><slot></slot></p>");
    try std.testing.expect(treeHost(host) == null);
}

test "the flat tree's parents and order: a slotted node's parent its slot, a shadow root's top nodes' its host" {
    const parse = @import("parse.zig");
    const parsed = try parse.parse(memory_mod.test_memory,
        \\<p id=before>b</p><div id=h><template shadowrootmode=open shadowrootdelegatesfocus><b id=sb><slot name=t></slot></b><slot id=sd></slot></template><i id=i>x</i><span id=s slot=t>T</span><u id=u slot=gone>u</u></div><p id=after>a</p>
    , .{});
    defer parsed.doc.destroy();
    const top = parsed.doc.public.node;
    const host = tree.findId(top, "h").?;
    const shadow = host.shadow.?;
    try std.testing.expect(isShadowRoot(shadow) and !isShadowRoot(host));
    try std.testing.expect(shadow.flags & sdk_html.HTMLNF_DELEGATES_FOCUS != 0);
    const sb = tree.findId(shadow, "sb").?;
    const sd = tree.findId(shadow, "sd").?;
    const i = tree.findId(top, "i").?;
    const s = tree.findId(top, "s").?;
    const u = tree.findId(top, "u").?;
    try std.testing.expect(parentOf(sb) == host);
    try std.testing.expect(parentOf(s) == sb.first.?);
    try std.testing.expect(parentOf(i) == sd);
    try std.testing.expect(parentOf(u) == null);
    try std.testing.expect(isSlotted(s) and isSlotted(i) and !isSlotted(u) and !isSlotted(sb));
    try std.testing.expect(isInclusiveAncestor(host, s) and isInclusiveAncestor(sb, s) and !isInclusiveAncestor(sd, s));
    try std.testing.expect(inShadowOf(host, sb) and !inShadowOf(host, s));
    try std.testing.expect(slotAssigns(host, sb.first.?) and slotAssigns(host, sd));
    // In the flat tree `T` comes before `x`, which the tree has after it.
    try std.testing.expect(precedes(s, i) and !precedes(i, s));
    try std.testing.expect(!tree.precedes(s, i));
    try std.testing.expect(precedes(tree.findId(top, "before").?, sb) and precedes(sb, tree.findId(top, "after").?));
    try std.testing.expect(precedes(host, s) and !precedes(s, host));
    // `u` is in no flat tree.
    try std.testing.expect(!precedes(u, i) and !precedes(i, u));
}
