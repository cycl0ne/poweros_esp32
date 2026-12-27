// SPDX-License-Identifier: MIT
//! Scroll bars drawn by their parts' styles (html.library 1.79,
//! `page/custom_bars.zig`) as Chrome 159 lays them out and finds their
//! parts: thickness from `::-webkit-scrollbar`, buttons at the ends only
//! where they are styled (four with `display: block`), the thumb as
//! long of the track as is seen, `display: none` hiding the bars but
//! not the scrolling, and the standard properties winning.

const std = @import("std");
const testing = std.testing;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const paint = @import("../page/paint.zig");
const custom_bars = @import("../page/custom_bars.zig");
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

    fn box(l: *const Laid, id: []const u8) !*box_mod.Box {
        const n = tree.findId(l.doc.public.node, id) orelse return error.NoNode;
        return find(l.page.root.?, n) orelse error.NoBox;
    }

    fn find(b: *box_mod.Box, n: *const tree.Node) ?*box_mod.Box {
        if (b.node == n and b.pseudo == .none) return b;
        var at = b.first;
        while (at) |c| : (at = c.next) {
            if (find(c, n)) |f| return f;
        }
        return null;
    }
};

/// A page of a 200 pixels square scroller holding 1000 by 600, with
/// `rules`.
fn pageOf(comptime rules: []const u8) []const u8 {
    return "<!DOCTYPE html><style>body { margin: 0 } #b { width: 200px; height: 200px; overflow: scroll } #b > div { width: 1000px; height: 600px }" ++
        rules ++ "</style><div id=b><div></div></div>";
}

/// A bar's parts in whole pixels: buttons at its start, the thumb's
/// start and length.
fn partsOf(b: *const box_mod.Box, vertical: bool) [3]i32 {
    const places = paint.barPlaces(b);
    const a = (if (vertical) places.v else places.h).?;
    const p = paint.barParts(b, vertical, if (vertical) a.height else a.width, if (vertical) a.width else a.height);
    return .{ @divTrunc(p.button, unit), @divTrunc(p.thumb_at, unit), @divTrunc(p.thumb, unit) };
}

test "a bar as thick as its ::-webkit-scrollbar, its buttons 15 pixels, its thumb as Chrome 159 has it" {
    var l: Laid = .{};
    try l.init(pageOf("#b::-webkit-scrollbar { width: 20px; height: 12px; background: #ccc } #b::-webkit-scrollbar-button { background: red } #b::-webkit-scrollbar-thumb { background: blue }"));
    defer l.deinit();
    const b = try l.box("b");
    try testing.expect(b.custom_bars != null);
    try testing.expectEqual(@as(i32, 20 * unit), b.scroll.?.bar_v);
    try testing.expectEqual(@as(i32, 12 * unit), b.scroll.?.bar_h);
    // Chrome 159: buttons 15 long, the vertical thumb 50 from 15, the
    // horizontal one 27.
    try testing.expectEqual([3]i32{ 15, 15, 50 }, partsOf(b, true));
    try testing.expectEqual(@as(i32, 27), partsOf(b, false)[2]);
    const c = b.custom_bars.?;
    try testing.expectEqual(sdk_html.HTMLHP_ARROW_UP, custom_bars.partAt(c, b, true, 188, 20, 5));
    try testing.expectEqual(sdk_html.HTMLHP_THUMB_V, custom_bars.partAt(c, b, true, 188, 20, 30));
    try testing.expectEqual(sdk_html.HTMLHP_TRACK_V, custom_bars.partAt(c, b, true, 188, 20, 100));
    try testing.expectEqual(sdk_html.HTMLHP_ARROW_DOWN, custom_bars.partAt(c, b, true, 188, 20, 180));
}

test "no buttons without a rule for them, four as blocks" {
    {
        var l: Laid = .{};
        try l.init(pageOf("#b::-webkit-scrollbar { width: 12px; height: 12px; background: #ccc } #b::-webkit-scrollbar-thumb { background: blue }"));
        defer l.deinit();
        // 188 long, no buttons: 188 / 600 of it.
        try testing.expectEqual([3]i32{ 0, 0, 59 }, partsOf(try l.box("b"), true));
    }
    {
        var l: Laid = .{};
        try l.init(pageOf("#b::-webkit-scrollbar { background: #ccc } #b::-webkit-scrollbar-button { display: block; width: 7px; height: 9px; background: red } #b::-webkit-scrollbar-thumb { background: blue }"));
        defer l.deinit();
        const b = try l.box("b");
        try testing.expectEqual(@as(i32, 15 * unit), b.scroll.?.bar_v);
        try testing.expectEqual([3]i32{ 18, 18, 46 }, partsOf(b, true));
        try testing.expectEqual([3]i32{ 14, 14, 29 }, partsOf(b, false));
    }
}

test "display: none hides the bars, the box still scrolls; scrollbar-width wins" {
    {
        var l: Laid = .{};
        try l.init(pageOf("#b::-webkit-scrollbar { display: none }"));
        defer l.deinit();
        const s = (try l.box("b")).scroll.?;
        try testing.expectEqual(@as(i32, 0), s.bar_v);
        try testing.expectEqual(@as(i32, 0), s.bar_h);
        try testing.expect(s.along_y);
    }
    {
        var l: Laid = .{};
        try l.init(pageOf("#b { scrollbar-width: thin } #b::-webkit-scrollbar { width: 30px }"));
        defer l.deinit();
        const b = try l.box("b");
        try testing.expect(b.custom_bars == null);
        try testing.expectEqual(@as(i32, 10 * unit), b.scroll.?.bar_v);
    }
    {
        // The system's sheets name no part: the system's bars.
        var l: Laid = .{};
        try l.init(pageOf(""));
        defer l.deinit();
        try testing.expect((try l.box("b")).custom_bars == null);
    }
}

test "the thumb drawn in its :hover and :active styles as it is hovered and pressed" {
    var l: Laid = .{};
    try l.init(pageOf("#b::-webkit-scrollbar { width: 10px; height: 10px } #b::-webkit-scrollbar-thumb { background: blue; min-height: 40px } #b::-webkit-scrollbar-thumb:hover { background: lime } #b::-webkit-scrollbar-thumb:active { background: red } #b::-webkit-scrollbar-track:hover { background: gray }"));
    defer l.deinit();
    const b = try l.box("b");
    const c = b.custom_bars.?;
    const thumb = @intFromEnum(custom_bars.Part.thumb);
    const track = @intFromEnum(custom_bars.Part.track);
    var g = custom_bars.geometry(c, b, true, 190, 10);
    try testing.expectEqual(@as(u32, 0xFF0000FF), g.styles[thumb].?.background.color.argb);
    try testing.expect(g.styles[track] == null);
    // 190 / 600 of 190 is 60, more than its least.
    try testing.expectEqual(@as(i32, 60), g.thumb.len);
    b.scroll.?.hovered = sdk_html.HTMLHP_THUMB_V;
    g = custom_bars.geometry(c, b, true, 190, 10);
    try testing.expectEqual(@as(u32, 0xFF00FF00), g.styles[thumb].?.background.color.argb);
    // The track hovered with the thumb.
    try testing.expectEqual(@as(u32, 0xFF808080), g.styles[track].?.background.color.argb);
    b.scroll.?.pressed = sdk_html.HTMLHP_THUMB_V;
    g = custom_bars.geometry(c, b, true, 190, 10);
    try testing.expectEqual(@as(u32, 0xFFFF0000), g.styles[thumb].?.background.color.argb);
    // The horizontal bar's thumb is not the one hovered.
    g = custom_bars.geometry(c, b, false, 190, 10);
    try testing.expectEqual(@as(u32, 0xFF0000FF), g.styles[thumb].?.background.color.argb);
}

test "the thumb no shorter than its min-height" {
    var l: Laid = .{};
    try l.init("<!DOCTYPE html><style>body { margin: 0 } #b { width: 200px; height: 200px; overflow-y: scroll } #b > div { height: 100000px } #b::-webkit-scrollbar { width: 10px } #b::-webkit-scrollbar-thumb { background: blue; min-height: 40px }</style><div id=b><div></div></div>");
    defer l.deinit();
    try testing.expectEqual(@as(i32, 40), partsOf(try l.box("b"), true)[2]);
}
