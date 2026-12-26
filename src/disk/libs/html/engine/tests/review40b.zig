// SPDX-License-Identifier: MIT
//! Round 40's review (html.library 1.78), each number Chrome 159's: a
//! least width's percentages of nothing for replaced boxes and tables
//! too, and an inline anchor whose lines stand in the multicol
//! container itself - in four columns, and in more fragments than
//! `anchor.max_pieces`.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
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

    /// `id`'s border box in pixels: x, y, width, height.
    fn boxOf(l: *const Laid, id: []const u8) ![4]i32 {
        const node = tree.findId(l.doc.public.node, id) orelse return error.NoNode;
        const r = l.page.nodeBox(node) orelse return error.NoBox;
        return .{ @divFloor(r.x, unit), @divFloor(r.y, unit), @divFloor(r.width, unit), @divFloor(r.height, unit) };
    }
};

test "a least width's percentage is of nothing for an image, a canvas and a table too" {
    // Chrome 159: an inline block holding each with min-width
    // calc(100px + 10%) is 100 wide, the box itself 110.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}.w{display:inline-block;vertical-align:top}</style>
        \\<div class=w id=i><img id=ii style="min-width:calc(100px + 10%);width:10px;height:10px;display:block"></div>
        \\<div class=w id=c><canvas id=cc width=10 height=10 style="min-width:calc(100px + 10%);display:block"></canvas></div>
        \\<div class=w id=t><table style="min-width:calc(100px + 10%);border-spacing:0"><tr><td></td></tr></table></div>
        \\<div class=w id=b><table style="min-width:calc(100px + 10%);box-sizing:border-box;padding:0 30px;border-spacing:0"><tr><td></td></tr></table></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 100), (try l.boxOf("i"))[2]);
    try testing.expectEqual(@as(i32, 110), (try l.boxOf("ii"))[2]);
    try testing.expectEqual(@as(i32, 100), (try l.boxOf("c"))[2]);
    try testing.expectEqual(@as(i32, 110), (try l.boxOf("cc"))[2]);
    try testing.expectEqual(@as(i32, 100), (try l.boxOf("t"))[2]);
    try testing.expectEqual(@as(i32, 100), (try l.boxOf("b"))[2]);
}

const columns_style =
    \\<!DOCTYPE html><style>body{margin:0}
    \\.mc{position:relative;columns:4;column-gap:0;column-fill:auto;width:400px;height:100px;font-size:10px;line-height:10px}
    \\i{display:inline-block;width:90px;height:10px;vertical-align:top}
    \\#a{anchor-name:--a}
    \\#p{position:absolute;position-anchor:--a;left:anchor(left);top:anchor(top);width:anchor-size(width);height:anchor-size(height)}
    \\</style>
;

test "an inline anchor in the multicol container's own lines spans the columns it is in" {
    // Chrome 159: twenty lines of 10 in columns 100 wide and 100 high,
    // the span over the first two columns - at 0, 190 wide; as high as
    // the columns with its content area (Chrome's font 104).
    var l: Laid = .{};
    try l.init(columns_style ++
        \\<div class=mc><span id=a><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i></span><div id=p></div></div>
    );
    defer l.deinit();
    const p = try l.boxOf("p");
    try testing.expectEqual([2]i32{ 0, 190 }, [2]i32{ p[0], p[2] });
    try testing.expect(p[3] >= 100);
}

test "an inline anchor in more fragments than anchor.max_pieces still spans them all" {
    // Chrome 159: forty lines over four columns, 390 wide.
    var l: Laid = .{};
    try l.init(columns_style ++
        \\<div class=mc><span id=a><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i></span><div id=p></div></div>
    );
    defer l.deinit();
    const p = try l.boxOf("p");
    try testing.expectEqual([2]i32{ 0, 390 }, [2]i32{ p[0], p[2] });
    try testing.expect(p[3] >= 100);
}
