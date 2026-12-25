// SPDX-License-Identifier: MIT
//! Round 37's nested browsing contexts and small behaviours (html.library
//! 1.75), each number Chrome 159's (FRAMES probes): an `<iframe srcdoc>`
//! laid out as its own page in a box of 300 by 150, a point on it found
//! in its page; `<frameset>`s nested, their frames' places; `<details
//! name>` groups shut as the parser makes them; a target in shut details
//! opening them; an image map's areas found by a point and given the
//! focus; a `<marquee>`'s content moved as the page's time goes on.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const data = @import("../data.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const sdk_html = @import("sdk").html;

const unit = seam.unit;
const Node = tree.Node;

/// Pictures of 40 by 20 from `data:` addresses.
const Files = struct {
    held: u8 = 0,

    fn pictures(f: *Files) seam.Pictures {
        return .{ .context = f, .vtable = &.{ .open = open, .close = close, .openIn = openIn } };
    }

    fn open(context: *anyopaque, address: []const u8, _: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
        const f: *Files = @ptrCast(@alignCast(context));
        if (data.room(address) == null) return null;
        size.* = .{ .width = 40 * unit, .height = 20 * unit, .drawn = true };
        return &f.held;
    }

    fn openIn(context: *anyopaque, _: *anyopaque, _: i32, _: i32) ?*anyopaque {
        const f: *Files = @ptrCast(@alignCast(context));
        return &f.held;
    }

    fn close(_: *anyopaque, _: *anyopaque) void {}
};

/// The page's time, as a test sets it.
var clock: f64 = 0;

fn now(_: ?*anyopaque) f64 {
    return clock;
}

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    files: Files = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8, width: u32, height: u32) !void {
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = l.files.pictures(),
            .seconds = .{ .now = now },
        });
        errdefer l.page.destroy();
        try l.page.layOut(width, height);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
    }

    fn node(l: *const Laid, id: []const u8) *const Node {
        return tree.findId(l.doc.public.node, id).?;
    }

    /// `id`'s border box in pixels: x, y, width, height.
    fn boxOf(l: *const Laid, id: []const u8) ![4]i32 {
        const r = l.page.nodeBox(l.node(id)) orelse return error.NoBox;
        return .{ @divFloor(r.x, unit), @divFloor(r.y, unit), @divFloor(r.width, unit), @divFloor(r.height, unit) };
    }

    /// The element at (`x`, `y`) pixels, frames followed; its id.
    fn idAt(l: *const Laid, x: i32, y: i32) ?[]const u8 {
        const h = l.page.hitDeep(x * unit + unit / 2, y * unit + unit / 2) orelse return null;
        return tree.attributeValue(h.node orelse return null, "id");
    }
};

test {
    _ = @import("../page/imagemap.zig");
    _ = @import("../page/marquee.zig");
    _ = @import("../page/refresh.zig");
}

test "an iframe's srcdoc laid out as its own page, a point on it found there" {
    clock = 0;
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<iframe id=f srcdoc="<style>body{margin:0}</style><div id=inner style='height:40px'>in</div>"></iframe>
    , 800, 600);
    defer l.deinit();
    // 300 by 150 and an inset border of 2, as Chrome's.
    try testing.expectEqual([4]i32{ 0, 0, 304, 154 }, try l.boxOf("f"));
    try testing.expectEqualStrings("inner", l.idAt(10, 10).?);
}

test "framesets nested: their frames' places" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><frameset cols="100,*"><frame id=a srcdoc="a"><frameset id=s rows="*,50" border=2><frame id=b srcdoc="b"><frame id=c srcdoc="c"></frameset></frameset>
    , 800, 600);
    defer l.deinit();
    try testing.expectEqual([4]i32{ 0, 0, 100, 600 }, try l.boxOf("a"));
    try testing.expectEqual([4]i32{ 106, 0, 694, 600 }, try l.boxOf("s"));
    try testing.expectEqual([4]i32{ 106, 0, 694, 548 }, try l.boxOf("b"));
    try testing.expectEqual([4]i32{ 106, 550, 694, 50 }, try l.boxOf("c"));
}

test "details of a name: the parser leaves the first open, a target opens shut ones" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html>
        \\<details id=a name=g open><summary>a</summary>A</details>
        \\<details id=b name=g open><summary>b</summary>B</details>
        \\<details id=c><summary>c</summary><p id=t>T</p></details>
        \\<div hidden=until-found id=u><p id=v>V</p></div>
    , 800, 600);
    defer l.deinit();
    try testing.expect(tree.attribute(l.node("a"), "open") != null);
    try testing.expect(tree.attribute(l.node("b"), "open") == null);
    try testing.expect(tree.attribute(l.node("c"), "open") == null);
    _ = try l.page.setState(l.node("t"), sdk_html.HTMLSTATE_TARGET, sdk_html.HTMLSTATE_TARGET);
    try testing.expect(tree.attribute(l.node("c"), "open") != null);
    _ = try l.page.setState(l.node("v"), sdk_html.HTMLSTATE_TARGET, sdk_html.HTMLSTATE_TARGET);
    try testing.expect(tree.attribute(l.node("u"), "hidden") == null);
}

test "an image map: the area under a point, its link, its box" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<img id=i src="data:,x" width=300 height=150 usemap="#m" style="border:2px solid;padding:5px;display:block">
        \\<map name=m><area id=r shape=rect coords="10,10,90,140" href="#r">
        \\<area id=c shape=circle coords="150,75,50" href="#c"><area id=p shape=poly coords="210,140,250,10,290,140" href="#p"></map>
    , 800, 600);
    defer l.deinit();
    // Chrome 159's elementFromPoint at these points from the content box.
    const at = [_]struct { x: i32, y: i32, id: []const u8 }{
        .{ .x = 20, .y = 70, .id = "r" },   .{ .x = 160, .y = 110, .id = "c" },
        .{ .x = 250, .y = 120, .id = "p" }, .{ .x = 105, .y = 75, .id = "c" },
        .{ .x = 290, .y = 70, .id = "i" },  .{ .x = 215, .y = 60, .id = "i" },
    };
    for (at) |a| try testing.expectEqualStrings(a.id, l.idAt(7 + a.x, 7 + a.y).?);
    const h = l.page.hitDeep(27 * unit, 77 * unit).?;
    try testing.expect(h.link == l.node("r"));
    try testing.expectEqual([4]i32{ 107, 32, 100, 100 }, try l.boxOf("c"));
}

/// The box `node` makes in `box`, or what it holds; null for none.
fn boxIn(box: *box_mod.Box, node: *const Node) ?*box_mod.Box {
    if (box.node == node and !box.flags.anonymous) return box;
    var c = box.first;
    while (c) |b| : (c = b.next) {
        if (boxIn(b, node)) |found| return found;
    }
    return null;
}

test "a marquee's content moved as the page's time goes on" {
    clock = 10;
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<marquee id=m style="width:100px" scrollamount=6 scrolldelay=100 truespeed><span id=s>x</span></marquee>
    , 800, 600);
    defer l.deinit();
    const m = boxIn(l.page.root.?, l.node("m")).?;
    // In from its right edge: what it holds moved 100 pixels right.
    try testing.expectEqual(@as(i32, -100 * unit), m.scroll.?.x);
    clock = 11;
    _ = try l.page.animate();
    // 60 pixels a second.
    try testing.expectEqual(@as(i32, -40 * unit), m.scroll.?.x);
    // And what is at a point found where it moved to.
    try testing.expectEqualStrings("s", l.idAt(42, 5).?);
}
