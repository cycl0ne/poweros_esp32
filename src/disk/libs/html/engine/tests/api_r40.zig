// SPDX-License-Identifier: MIT
//! Round 40's APIs as the engine has them (html.library 1.78 with
//! css.library 1.48), each value Chrome 159's: `:visited` through the
//! program's answer (`page.Options.visited`) - a visited link's colours
//! its `:visited` rules', with the unvisited alpha, its other
//! properties the unvisited ones, `:link` no longer matching it, what
//! it holds inheriting the visited colours, a link whose `href` is
//! empty visited without asking, each link asked once per styling -;
//! and the marker of a `::before` and an `::after` that is a list item
//! styled by `::before::marker` and `::after::marker` alone, not by
//! `::marker`, inheriting from its pseudo-element.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Box = box_mod.Box;

/// The program's history: the addresses that end in "seen", counted
/// as asked.
const History = struct {
    asked: u32 = 0,

    fn visited(context: *anyopaque, address: []const u8, base: ?[]const u8) bool {
        _ = base;
        const h: *History = @ptrCast(@alignCast(context));
        h.asked += 1;
        return std.mem.endsWith(u8, address, "seen");
    }
};

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    history: History = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8, ask: bool) !void {
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .visited = if (ask) .{ .context = &l.history, .visited = History.visited } else null,
        });
        errdefer l.page.destroy();
        try l.page.layOut(800, 600);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
    }

    fn box(l: *const Laid, id: []const u8, pseudo: box_mod.Pseudo) !*const Box {
        const n = tree.findId(l.doc.public.node, id) orelse return error.NoNode;
        return find(l.page.root.?, n, pseudo) orelse error.NoBox;
    }

    fn find(b: *const Box, n: *const tree.Node, pseudo: box_mod.Pseudo) ?*const Box {
        if (b.node == n and b.pseudo == pseudo) return b;
        var at = b.first;
        while (at) |c| : (at = c.next) {
            if (find(c, n, pseudo)) |f| return f;
        }
        return null;
    }

    /// The marker of a list item: a `::before`'s or `::after`'s own.
    fn markerIn(b: *const Box) ?*const Box {
        return b.marker;
    }
};

const visited_html =
    \\<!DOCTYPE html><style>
    \\body { margin: 0 }
    \\a { display: block; color: rgba(255, 0, 0, 0.5); background-color: rgb(0, 0, 255); width: 100px; height: 10px }
    \\a:link { outline-color: rgb(0, 128, 0) }
    \\a:visited { color: rgb(0, 128, 0); background-color: rgba(255, 255, 0, 0.25); width: 300px }
    \\</style>
    \\<a id=s href="https://example.org/seen"><span id=in>x</span></a>
    \\<a id=n href="https://example.org/new">y</a>
    \\<a id=e href="">z</a>
;

test "a visited link takes its :visited colours, with the unvisited alpha, and nothing else" {
    var l = Laid{};
    try l.init(visited_html, true);
    defer l.deinit();
    const s = try l.box("s", .none);
    const n = try l.box("n", .none);
    // Green with the unvisited half alpha; yellow at blue's full alpha.
    try testing.expectEqual(@as(u32, 0x80008000), s.style.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFFFFFF00), s.style.background.color.argb);
    try testing.expectEqual(@as(u32, 0x80FF0000), n.style.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF0000FF), n.style.background.color.argb);
    // The width is no colour: the unvisited one.
    try testing.expectEqual(n.width, s.width);
    // What it holds inherits the visited colour.
    try testing.expectEqual(@as(u32, 0x80008000), (try l.box("in", .none)).style.text.color.argb);
    // The empty address is the page itself: visited, the program not
    // asked of it.
    try testing.expectEqual(@as(u32, 0x80008000), (try l.box("e", .none)).style.text.color.argb);
    try testing.expectEqual(@as(u32, 2), l.history.asked);
}

test "a visited link matches :visited, not :link, and the answers are kept until the page is styled anew" {
    var l = Laid{};
    try l.init(visited_html, true);
    defer l.deinit();
    const asked = l.history.asked;
    // Styled anew: each asked again, once.
    try l.page.layOut(600, 600);
    try testing.expectEqual(2 * asked, l.history.asked);
}

test "without the program's answer only the empty address is visited" {
    var l = Laid{};
    try l.init(visited_html, false);
    defer l.deinit();
    try testing.expectEqual(@as(u32, 0x80FF0000), (try l.box("s", .none)).style.text.color.argb);
    try testing.expectEqual(@as(u32, 0x80008000), (try l.box("e", .none)).style.text.color.argb);
}

test "::before::marker and ::after::marker style a pseudo-element's marker, ::marker does not" {
    var l = Laid{};
    try l.init(
        \\<!DOCTYPE html><style>
        \\body { margin: 0 }
        \\div::before, div::after { display: list-item; content: "x"; list-style-position: inside; color: rgb(0, 0, 255) }
        \\::marker { color: rgb(255, 0, 0) }
        \\div::before::marker { color: rgb(0, 128, 0) }
        \\#b::after::marker { font-size: 20px }
        \\</style>
        \\<div id=a>a</div><div id=b>b</div>
    , false);
    defer l.deinit();
    const before = Laid.markerIn(try l.box("a", .before)) orelse return error.NoMarker;
    try testing.expectEqual(@as(u32, 0xFF008000), before.style.text.color.argb);
    // The `::after`'s: its own colour inherited, `::marker`'s not.
    const after = Laid.markerIn(try l.box("b", .after)) orelse return error.NoMarker;
    try testing.expectEqual(@as(u32, 0xFF0000FF), after.style.text.color.argb);
    try testing.expectEqual(@as(f32, 20), after.style.font.size);
    const plain = Laid.markerIn(try l.box("a", .after)) orelse return error.NoMarker;
    try testing.expectEqual(@as(u32, 0xFF0000FF), plain.style.text.color.argb);
}
