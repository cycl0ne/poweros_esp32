// SPDX-License-Identifier: MIT
//! Round 39's scroll markers and scroll buttons (html.library 1.77,
//! `page/scroll_boxes.zig`) as Chrome 159 makes them: a button after
//! its scroller, `:disabled` at its scroller's end, a press scrolling by
//! 87.5 % of the scrollport; the group beside the scroller, a marker
//! `:target-current` where its target is scrolled to and a press on it
//! scrolling there.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const scrolling = @import("../page/scrolling.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8) !void {
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer l.page.destroy();
        try l.page.layOut(800, 600);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
    }

    fn node(l: *const Laid, id: []const u8) !*const tree.Node {
        return tree.findId(l.doc.public.node, id) orelse error.NoNode;
    }

    /// How far the element `id` is scrolled down, in pixels.
    fn scrolled(l: *Laid, id: []const u8) !i32 {
        const sc = scrolling.scrollerOf(l.page, try l.node(id)) orelse return error.NoScroller;
        return @divFloor(sc.at[1], unit);
    }

    /// A press at (`x`, `y`), in pixels, on what is there.
    fn press(l: *Laid, x: i32, y: i32) !void {
        const hit = l.page.hit(x * unit, y * unit);
        _ = try l.page.activate(if (hit) |h| h.node else null, x * unit, y * unit);
        try l.page.layOut(800, 600);
    }

    /// The colour the box of `pseudo` of the element `id` is drawn in.
    fn colourOf(l: *const Laid, id: []const u8, pseudo: box_mod.Pseudo) !u32 {
        const n = try l.node(id);
        const b = find(l.page.root.?, n, pseudo) orelse return error.NoBox;
        return b.style.text.color.argb;
    }

    fn find(box: *const box_mod.Box, n: *const tree.Node, pseudo: box_mod.Pseudo) ?*const box_mod.Box {
        if (box.node == n and box.pseudo == pseudo) return box;
        var at = box.first;
        while (at) |c| : (at = c.next) {
            if (find(c, n, pseudo)) |f| return f;
        }
        return null;
    }
};

const page_html =
    \\<!DOCTYPE html><style>
    \\body { margin: 0 }
    \\#s { width: 100px; height: 100px; overflow: auto; scroll-marker-group: after }
    \\#s > div { height: 100px }
    \\#s > div::scroll-marker { content: ""; display: block; width: 100px; height: 10px; color: red }
    \\#s > div::scroll-marker:target-current { color: lime }
    \\#s::scroll-button(block-end) { content: ""; display: block; width: 100px; height: 20px; padding: 0; border: 0; color: green }
    \\#s::scroll-button(block-end):disabled { color: gray }
    \\#s::scroll-marker-group { display: block }
    \\</style>
    \\<div id=s><div id=a></div><div id=b></div><div id=c></div><div id=d></div><div id=e></div></div>
;

test "a scroll button scrolls its scroller by 87.5 % of its scrollport and is disabled at the end" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    try testing.expectEqual(@as(i32, 0), try l.scrolled("s"));
    try testing.expectEqual(@as(u32, 0xFF008000), try l.colourOf("s", .scroll_button_block_end));
    // The button after the scroller, at 100 to 120.
    try l.press(50, 110);
    try testing.expectEqual(@as(i32, 87), try l.scrolled("s"));
    for (0..5) |_| try l.press(50, 110);
    try testing.expectEqual(@as(i32, 400), try l.scrolled("s"));
    try testing.expectEqual(@as(u32, 0xFF808080), try l.colourOf("s", .scroll_button_block_end));
}

test "a scroll marker is current where its target is scrolled to, and a press on one scrolls there" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    try testing.expectEqual(@as(u32, 0xFF00FF00), try l.colourOf("a", .scroll_marker));
    try testing.expectEqual(@as(u32, 0xFFFF0000), try l.colourOf("c", .scroll_marker));
    // The group after the button: the third marker at 140 to 150, hit
    // as its target's, as Chrome 159 hits a pseudo-element.
    try testing.expectEqual(try l.node("c"), l.page.hit(50 * unit, 145 * unit).?.node);
    try l.press(50, 145);
    try testing.expectEqual(@as(i32, 200), try l.scrolled("s"));
    try testing.expectEqual(@as(u32, 0xFFFF0000), try l.colourOf("a", .scroll_marker));
    try testing.expectEqual(@as(u32, 0xFF00FF00), try l.colourOf("c", .scroll_marker));
}

const columns_html =
    \\<!DOCTYPE html><style>
    \\body { margin: 0 }
    \\#m { width: 200px; height: 50px; overflow: auto; columns: 2; column-gap: 0; scroll-marker-group: before }
    \\#m > div { height: 50px }
    \\#m::scroll-marker-group { display: block; height: 20px }
    \\#m::column::scroll-marker { content: "x"; font-size: 20px; line-height: 20px; color: red }
    \\#m::column::scroll-marker:target-current { color: lime }
    \\</style>
    \\<div id=m><div></div><div></div><div></div><div></div><div></div><div></div></div>
;

/// The column markers of the element `id` that are current, as bits by
/// their order.
fn currentColumns(l: *const Laid, id: []const u8) !u32 {
    const n = try l.node(id);
    var bits: u32 = 0;
    var count: u5 = 0;
    collect(l.page.root.?, n, &bits, &count);
    if (count == 0) return error.NoBox;
    return bits;
}

fn collect(box: *const box_mod.Box, n: *const tree.Node, bits: *u32, count: *u5) void {
    if (box.node == n and box.pseudo == .column_scroll_marker) {
        if (box.style.text.color.argb == 0xFF00FF00) bits.* |= @as(u32, 1) << count.*;
        count.* += 1;
        return;
    }
    var at = box.first;
    while (at) |c| : (at = c.next) collect(c, n, bits, count);
}

test "a column marker scrolls its multi-column scroller to its column" {
    var l: Laid = .{};
    try l.init(columns_html);
    defer l.deinit();
    // Columns of 100px in 200px, 35px high under the scrollbar: the six
    // blocks fill nine (Chrome 159's scrollWidth 900); the first current.
    try testing.expectEqual(@as(u32, 0b000001), try currentColumns(&l, "m"));
    // The third marker, at 20 to 30 in the group before the scroller -
    // inline, its "x" half its 20px across, pressed on its line.
    try l.press(25, 5);
    const sc = scrolling.scrollerOf(l.page, try l.node("m")) orelse return error.NoScroller;
    try testing.expectEqual(@as(i32, 200), @divFloor(sc.at[0], unit));
    try testing.expectEqual(@as(u32, 0b000100), try currentColumns(&l, "m"));
    // The fifth's at 400, as Chrome 159 has it there.
    try l.press(45, 5);
    const at = scrolling.scrollerOf(l.page, try l.node("m")).?;
    try testing.expectEqual(@as(i32, 400), @divFloor(at.at[0], unit));
    try testing.expectEqual(@as(u32, 0b000010000), try currentColumns(&l, "m"));
}
