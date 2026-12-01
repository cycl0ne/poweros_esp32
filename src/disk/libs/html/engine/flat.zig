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
