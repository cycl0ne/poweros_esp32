// SPDX-License-Identifier: MIT
//! A page's top layer (HTML's §6.12 and CSS Position 4's §3): the modal
//! dialogs and the popovers showing, in the order they were shown, each
//! laid out against the viewport and drawn above all the page, after
//! its `::backdrop` (html.library 1.6). What put each there - the
//! button that showed it -, and the element that had the focus before.

const std = @import("std");
const tree = @import("../tree.zig");
const flat = @import("../flat.zig");
const memory_mod = @import("../memory.zig");

const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Node = tree.Node;

pub const Error = memory_mod.Error;

pub const Kind = enum(u8) {
    /// A `<dialog>` shown modal: the rest of the page inert under it.
    modal,
    /// A popover: `auto` ones close each other and are light dismissed,
    /// `manual` ones stay until they are hidden.
    popover_auto,
    popover_manual,
};

pub const Entry = struct {
    node: *const Node,
    kind: Kind,
    /// The button that showed it; none.
    invoker: ?*const Node = null,
    /// The element that had the focus before it was shown, which gets it
    /// back where the focus was in it as it goes.
    focus_before: ?*const Node = null,
};

pub const TopLayer = struct {
    entries: List(Entry) = .{},

    pub fn deinit(t: *TopLayer, memory: Memory) void {
        t.entries.deinit(memory);
    }

    pub fn items(t: *const TopLayer) []const Entry {
        return t.entries.items();
    }

    pub fn indexOf(t: *const TopLayer, node: *const Node) ?usize {
        for (t.entries.items(), 0..) |e, i| {
            if (e.node == node) return i;
        }
        return null;
    }

    pub fn has(t: *const TopLayer, node: *const Node) bool {
        return t.indexOf(node) != null;
    }

    pub fn isModal(t: *const TopLayer, node: *const Node) bool {
        const i = t.indexOf(node) orelse return false;
        return t.entries.items()[i].kind == .modal;
    }

    pub fn isPopoverOpen(t: *const TopLayer, node: *const Node) bool {
        const i = t.indexOf(node) orelse return false;
        return t.entries.items()[i].kind != .modal;
    }

    /// The modal dialog shown last; none.
    pub fn topModal(t: *const TopLayer) ?usize {
        var i = t.entries.len;
        while (i > 0) {
            i -= 1;
            if (t.entries.items()[i].kind == .modal) return i;
        }
        return null;
    }

    pub fn add(t: *TopLayer, memory: Memory, entry: Entry) Error!void {
        try t.entries.append(memory, entry);
    }

    /// The entry of `node` taken out; null where it is not there.
    pub fn remove(t: *TopLayer, node: *const Node) ?Entry {
        const i = t.indexOf(node) orelse return null;
        const all = t.entries.items();
        const e = all[i];
        std.mem.copyForwards(Entry, all[i .. all.len - 1], all[i + 1 ..]);
        t.entries.len -= 1;
        return e;
    }

    /// Whether `node` is inside an element of the top layer from `from`
    /// on - the element or what it holds in the flat tree, its shadow
    /// tree's and its slots' too -, or the button that showed one of
    /// them.
    pub fn holds(t: *const TopLayer, from: usize, node: *const Node) bool {
        for (t.entries.items()[from..]) |e| {
            if (flat.isInclusiveAncestor(e.node, node)) return true;
        }
        return false;
    }
};
