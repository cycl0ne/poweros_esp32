// SPDX-License-Identifier: MIT
//! Which of a page's links were visited, for `:visited` (since 1.78):
//! the program's answer for each link's address, asked once per link
//! and kept until the page is styled anew (`Page.style`, which a
//! change of the program's settings comes to as well), and a link whose
//! address is empty always - as Blink's `VisitedLinkState` has it, such
//! a link is the document itself, which is open, so visited.
//!
//! What a visited link changes is its colours alone, the visited
//! rules' red, green and blue with the unvisited ones' alpha
//! (css.library 1.48, `css.ElementState.visited`): what the page could
//! measure stays as if no link were visited. A link visited, or no
//! more, since the page was styled changes its colours at once, with
//! no transition (`flipped`), as Chrome 159 paints it (since 1.79).

const std = @import("std");
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const Error = memory_mod.Error;
const tree = @import("../tree.zig");
const states = @import("../states.zig");

const Node = tree.Node;

/// How the program is asked: whether the link's address, as the page
/// has it, read against `base` - the page's `<base>`, else a frame's
/// own address, else for null the document's - was visited.
pub const Ask = struct {
    context: *anyopaque,
    visited: *const fn (context: *anyopaque, address: []const u8, base: ?[]const u8) bool,
};

pub const Visited = struct {
    /// None, and only the empty addresses are visited.
    ask: ?Ask = null,
    /// Each link asked about since the page was last styled anew.
    answers: memory_mod.PointerMap(bool) = .{},
    /// What the addresses are read against (`Ask`), as the page was
    /// last styled.
    base: ?[]const u8 = null,
    /// The links whose answer, asked again (`askAgain`), is not what it
    /// was as the page was last styled - true -, until it is styled
    /// again (`settled`): their colours change with no transition
    /// started, as Chrome 159 keeps both a link's colours in its style
    /// and only paints the other (since 1.79).
    flipped: memory_mod.PointerMap(bool) = .{},

    pub fn deinit(v: *Visited, memory: Memory) void {
        v.answers.deinit(memory);
        v.flipped.deinit(memory);
    }

    /// Whether `node`'s answer changed since the page was last styled
    /// (`flipped`).
    pub fn flippedSince(v: *const Visited, node: *const Node) bool {
        return if (v.flipped.get(node)) |f| f.* else false;
    }

    /// The page styled with the answers: none flipped any more.
    pub fn settled(v: *Visited) void {
        v.flipped.clear();
    }

    /// The answers forgotten: each link asked again as it is styled.
    pub fn forget(v: *Visited) void {
        v.answers.clear();
    }

    /// Each link answered for asked again (`Page.visitedAgain`, since
    /// 1.78): whether an answer is not what it was, the new ones kept.
    pub fn askAgain(v: *Visited, memory: Memory) Error!bool {
        const ask = v.ask orelse return false;
        var changed = false;
        for (v.answers.room) |*e| {
            if (e.key == 0) continue;
            const node: *const Node = @ptrFromInt(e.key);
            const address = linkAddress(node) orelse continue;
            const answer = ask.visited(ask.context, address, v.base);
            if (answer != e.value) {
                changed = true;
                if (v.flipped.get(node)) |f| f.* = !f.* else try v.flipped.put(memory, node, true);
            }
            e.value = answer;
        }
        return changed;
    }

    /// Whether `node`, a link (`css.ElementState.link`), was visited.
    pub fn of(v: *Visited, memory: Memory, node: *const Node) Error!bool {
        const address = linkAddress(node) orelse return false;
        if (address.len == 0) return true;
        const ask = v.ask orelse return false;
        if (v.answers.get(node)) |known| return known.*;
        const answer = ask.visited(ask.context, address, v.base);
        try v.answers.put(memory, node, answer);
        return answer;
    }
};

/// The address of a link as `css.ElementState.link` finds it: an HTML
/// `<a>`'s or `<area>`'s `href`, an SVG `<a>`'s.
pub fn linkAddress(node: *const Node) ?[]const u8 {
    if (node.kind != tree.ELEMENT) return null;
    if (node.space == tree.NS_SVG) return states.svgLinkAddress(node);
    if (tree.isHtml(node, .a) or tree.isHtml(node, .area)) return tree.attributeValue(node, "href");
    return null;
}

test "an empty address is visited, others as the program says" {
    const testing = std.testing;
    const parse = @import("../parse.zig");
    const memory = memory_mod.test_memory;
    const doc = (try parse.parse(memory, "<a href=''>a</a><a href='seen'>b</a><a href='new'>c</a>", .{})).doc;
    defer doc.destroy();
    const Counter = struct {
        asked: u32 = 0,
        seen_new: bool = false,
        fn visited(context: *anyopaque, address: []const u8, base: ?[]const u8) bool {
            _ = base;
            const c: *@This() = @ptrCast(@alignCast(context));
            c.asked += 1;
            return std.mem.eql(u8, address, "seen") or (c.seen_new and std.mem.eql(u8, address, "new"));
        }
    };
    var counter = Counter{};
    var v = Visited{ .ask = .{ .context = &counter, .visited = Counter.visited } };
    defer v.deinit(memory);
    var links: [3]*const Node = undefined;
    var n: usize = 0;
    var at: ?*const Node = doc.public.node;
    while (at) |node| : (at = tree.nextInTree(node, doc.public.node)) {
        if (tree.isHtml(node, .a)) {
            links[n] = node;
            n += 1;
        }
    }
    try testing.expectEqual(@as(usize, 3), n);
    try testing.expect(try v.of(memory, links[0]));
    try testing.expect(try v.of(memory, links[1]));
    try testing.expect(!try v.of(memory, links[2]));
    try testing.expect(try v.of(memory, links[1]));
    // Asked once per link; the empty one not at all.
    try testing.expectEqual(@as(u32, 2), counter.asked);
    v.forget();
    _ = try v.of(memory, links[1]);
    try testing.expectEqual(@as(u32, 3), counter.asked);
    // Asked again: the same answer, no change; "new" visited since, one.
    _ = try v.of(memory, links[2]);
    try testing.expect(!try v.askAgain(memory));
    counter.seen_new = true;
    try testing.expect(try v.askAgain(memory));
    try testing.expect(try v.of(memory, links[2]));
    try testing.expect(!try v.askAgain(memory));
    // Flipped until styled again (since 1.79); flipped back, not.
    try testing.expect(v.flippedSince(links[2]));
    try testing.expect(!v.flippedSince(links[1]));
    v.settled();
    try testing.expect(!v.flippedSince(links[2]));
    counter.seen_new = false;
    try testing.expect(try v.askAgain(memory));
    try testing.expect(v.flippedSince(links[2]));
    counter.seen_new = true;
    try testing.expect(try v.askAgain(memory));
    try testing.expect(!v.flippedSince(links[2]));
}
