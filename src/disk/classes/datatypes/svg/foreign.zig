// SPDX-License-Identifier: MIT
//! A file whose `foreignObject` holds something, drawn by html.library
//! (since 1.18; `svg.zig`): which html.library draws one, how many such
//! pages a task makes inside one another, and the root's edits - its
//! `viewBox` written as text, the links taken off.
//!
//! What is here is what can be told without the libraries: the datatype
//! asks it, and the host's tests try it.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;

/// html.library 1.59, which lays out a `foreignObject`'s content as
/// Chrome does, and lays no ground under a page whose root is SVG's
/// `svg`.
pub const html_revision = 59;

/// Whether html.library of `version` and `revision` draws a file whose
/// `foreignObject` holds something: 1.59, or a later version.
pub fn usable(version: u16, revision: u16) bool {
    return version > html.HTML_VERSION or (version == html.HTML_VERSION and revision >= html_revision);
}

/// How many pages of such files a task makes inside one another: an SVG
/// picture a `foreignObject`'s content names, made while its page is,
/// is one more. Past it a file is drawn as one without html.library is.
pub const max_depth = 2;

/// The tasks making such pages, and how many each makes inside one
/// another; past `max_tasks` at once a task makes none. A task claims
/// a free slot with a compare-and-swap and alone changes its depth, so
/// nothing is locked.
pub const Depths = struct {
    pub const max_tasks = 16;

    tasks: [max_tasks]?*anyopaque = @splat(null),
    depths: [max_tasks]u8 = @splat(0),

    /// One page more for `task`; false where it makes `max_depth`
    /// already, or every slot is another's.
    pub fn enter(d: *Depths, task: *anyopaque) bool {
        for (&d.tasks, &d.depths) |*slot, *depth| {
            if (@atomicLoad(?*anyopaque, slot, .acquire) != task) continue;
            if (depth.* >= max_depth) return false;
            depth.* += 1;
            return true;
        }
        for (&d.tasks, &d.depths) |*slot, *depth| {
            if (@cmpxchgStrong(?*anyopaque, slot, null, task, .acq_rel, .acquire) != null) continue;
            depth.* = 1;
            return true;
        }
        return false;
    }

    /// The page `enter` let `task` make made: its slot given back with
    /// the last.
    pub fn leave(d: *Depths, task: *anyopaque) void {
        for (&d.tasks, &d.depths) |*slot, *depth| {
            if (@atomicLoad(?*anyopaque, slot, .acquire) != task) continue;
            depth.* -= 1;
            if (depth.* == 0) @atomicStore(?*anyopaque, slot, null, .release);
            return;
        }
    }
};

/// A `viewBox` as an attribute's text, four numbers, into `room` with a
/// NUL after it; null where it does not fit.
pub fn viewBoxText(x: f32, y: f32, width: f32, height: f32, room: []u8) ?[:0]const u8 {
    return std.fmt.bufPrintZ(room, "{d} {d} {d} {d}", .{ x, y, width, height }) catch null;
}

/// The longest qualified name of an attribute `unlink` takes away.
const most_name = 64;

/// The links of the tree under `root` taken off, as Chrome shows a
/// picture's (C17): every `a`'s `href` - XLink's too -, of any
/// namespace, through `set` (an element, a qualified name, null to take
/// it away: html.library's `SetHTMLAttribute`, the engine's on the
/// host), so its text is drawn as text, not as a link. The tree is
/// walked without recursion. False where an attribute could not be
/// taken away.
pub fn unlink(root: *html.Node, context: anytype, comptime set: fn (@TypeOf(context), *html.Node, [*:0]const u8, ?[*:0]const u8) bool) bool {
    var node: *html.Node = root;
    while (true) {
        if (node.kind == html.HTML_ELEMENT and isLink(node)) {
            if (!unlinkOne(node, context, set)) return false;
        }
        if (node.first) |first| {
            node = first;
            continue;
        }
        while (node != root and node.next == null) node = node.parent orelse return true;
        if (node == root) return true;
        node = node.next.?;
    }
}

fn isLink(node: *const html.Node) bool {
    const name = node.name orelse return false;
    return std.mem.eql(u8, std.mem.span(name), "a") and (node.space == html.HTMLNS_HTML or node.space == html.HTMLNS_SVG);
}

/// `node`'s `href`s taken away, one at a time: the list changes under
/// each.
fn unlinkOne(node: *html.Node, context: anytype, comptime set: fn (@TypeOf(context), *html.Node, [*:0]const u8, ?[*:0]const u8) bool) bool {
    var guard: u32 = 0;
    while (guard < 8) : (guard += 1) {
        var room: [most_name + 1]u8 = undefined;
        const name = hrefOf(node, &room) orelse return true;
        if (!set(context, node, name, null)) return false;
    }
    return true;
}

/// The qualified name of `node`'s first `href` - in no namespace, or
/// XLink's -, into `room`; null for none.
fn hrefOf(node: *const html.Node, room: *[most_name + 1]u8) ?[*:0]const u8 {
    const list = node.attributes orelse return null;
    for (list[0..node.attribute_count]) |a| {
        if (!std.mem.eql(u8, std.mem.span(a.name), "href")) continue;
        if (a.space != html.HTMLNS_NONE and a.space != html.HTMLNS_XLINK) continue;
        const prefix = if (a.prefix) |p| std.mem.span(p) else "";
        const written = if (prefix.len != 0)
            std.fmt.bufPrintZ(room, "{s}:href", .{prefix}) catch continue
        else
            std.fmt.bufPrintZ(room, "href", .{}) catch continue;
        return written.ptr;
    }
    return null;
}
