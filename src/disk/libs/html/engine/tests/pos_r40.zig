// SPDX-License-Identifier: MIT
//! Round 40's sizes and anchors (html.library 1.78), each number Chrome
//! 159's (the wpt tests named): `width: stretch` items in a column of
//! lines that wrap, `height: stretch` of an orthogonal flow, a
//! `stretch` box beside floats lower down, least widths' percentages in
//! contributions, and anchors seen through transforms with depth.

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

test "width stretch items in a column of wrapping lines are as wide as the container, then their line" {
    // css-sizing's stretch/flex-line-003.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}
        \\.c{display:flex;flex-direction:column;flex-wrap:wrap;align-content:start;width:100px;height:100px}
        \\.s{width:stretch;height:75px}</style>
        \\<div class=c><div id=a class=s></div><div id=b class=s></div></div>
        \\<div class=c><div id=d class=s></div><div style="width:150px"></div><div id=e class=s></div></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 100), (try l.boxOf("a"))[2]);
    try testing.expectEqual(@as(i32, 100), (try l.boxOf("b"))[2]);
    try testing.expectEqual(@as(i32, 150), (try l.boxOf("d"))[2]);
    try testing.expectEqual(@as(i32, 100), (try l.boxOf("e"))[2]);
}

test "height stretch of an orthogonal flow drops the margins that adjoin its parent's" {
    // css-sizing's stretch/block-height-007: 50 less the top margin
    // under the border; its width along its parent's lines less both.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}
        \\.c{width:50px;height:50px;border-top:5px solid}
        \\.k{margin:1px 3px 5px 7px;writing-mode:vertical-rl}</style>
        \\<div class=c><div id=h class=k style="width:20px;height:stretch"></div></div>
        \\<div class=c><div id=w class=k style="width:stretch;height:20px"></div></div>
        \\<div class=c style="border-top:0;border-right:5px solid"><div id=n class=k style="width:20px;height:stretch"></div></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 49), (try l.boxOf("h"))[3]);
    try testing.expectEqual(@as(i32, 40), (try l.boxOf("w"))[2]);
    try testing.expectEqual(@as(i32, 50), (try l.boxOf("n"))[3]);
}

test "a width stretch formatting context fills the room floats lower down leave" {
    // css-sizing's stretch/bfc-next-to-float-2: beside all three floats
    // at their top, not below the first.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<div style="width:250px">
        \\<div style="float:left;clear:left;width:100px;height:1px"></div>
        \\<div style="float:left;clear:left;width:150px;height:1px"></div>
        \\<div style="float:left;clear:left;width:125px;height:1px"></div>
        \\<div id=s style="display:flow-root;width:stretch;height:25px"></div></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 150, 0, 100, 25 }, try l.boxOf("s"));
}

test "a least width's percentages are of nothing in its contribution" {
    // css-sizing's intrinsic-percent-non-replaced-001: a float holds
    // `calc(160px + 0%)` as 160, `200%` as nothing.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<div style="width:0"><div id=c style="float:left"><div style="min-width:calc(160px + 0%)"></div></div></div>
        \\<div style="width:0;clear:both"><div id=r style="float:left"><div style="min-width:200%"></div></div></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 160), (try l.boxOf("c"))[2]);
    try testing.expectEqual(@as(i32, 0), (try l.boxOf("r"))[2]);
}

test "an anchor is seen through transforms with depth as it is drawn" {
    // css-anchor-position's transform-004 (perspective halves it) and
    // transform-005 (a rotation undone in a 3D rendering context).
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}
        \\.t{position:absolute;position-area:block-end center;width:anchor-size(width);height:anchor-size(height)}</style>
        \\<div style="width:100px;height:100px">
        \\<div style="width:200px;height:100px;transform-origin:0 0;transform:perspective(10px) translateZ(-10px);anchor-name:--a"></div></div>
        \\<div id=p class=t style="position-anchor:--a"></div>
        \\<div style="width:100px;height:100px"><div style="height:100px;transform-origin:0 0;transform-style:preserve-3d;transform:rotate3d(1,1,1,90deg)">
        \\<div style="anchor-name:--b;height:50px;transform-origin:0 0;transform:rotate3d(1,1,1,-90deg)"></div></div></div>
        \\<div id=q class=t style="position-anchor:--b"></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 0, 50, 100, 50 }, try l.boxOf("p"));
    try testing.expectEqual([4]i32{ 0, 150, 100, 50 }, try l.boxOf("q"));
}
