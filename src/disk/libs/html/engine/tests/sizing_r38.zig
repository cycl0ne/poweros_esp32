// SPDX-License-Identifier: MIT
//! Round 38's layout sizes (html.library 1.76), each number Chrome
//! 159's (the wpt tests named): margins after a cleared block that
//! collapses through, clearance and the margins of first children,
//! percentage widths of absolutely positioned pictures, `stretch` least
//! and greatest heights of flex items in a row of no height known, an
//! `aspect-ratio` of a border-box picture, a `min-content` least height
//! measured with the box's own height for percentages.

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
const Node = tree.Node;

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

test "margins after a cleared block that collapses through stay in its parent" {
    // margin-collapse-clear-012: 100 of the float, and 140 - 40 of the
    // margin after the cleared block.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<div id=p style="border-top:1px solid;width:400px">
        \\<div style="float:left;width:100px;height:100px"></div>
        \\<div style="clear:left;margin-top:40px;margin-bottom:80px"></div>
        \\<div style="margin-bottom:140px"></div></div>
        \\<div id=n style="height:10px"></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 0, 0, 400, 201 }, try l.boxOf("p"));
    try testing.expectEqual(@as(i32, 201), (try l.boxOf("n"))[1]);
}

test "clearance covers the top margin of a cleared block that collapses through" {
    // clearance-covers-the-margin-of-a-collapsed-through-block: what
    // follows right below the float.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<div><div style="float:left;width:20px;height:100px"></div>
        \\<div style="clear:both;margin-top:50px;height:0"></div>
        \\<div id=f style="height:20px"></div></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 100), (try l.boxOf("f"))[1]);
}

test "clearance not given where a first child's top margin clears the float" {
    // clear-on-parent-with-margins-no-clearance: the child's margin of
    // 150, collapsed with its parent's 25, already puts the parent below
    // the float of 50 - at 151 as Chrome 159 has it.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<div style="border-top:1px solid"><div style="float:left;width:50px;height:50px"></div>
        \\<div id=p style="clear:left;margin-top:25px"><div id=c style="margin-top:150px;height:10px"></div></div></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 151), (try l.boxOf("c"))[1]);
}

test "an absolutely positioned picture of a percentage width: of its containing block's" {
    // absolute-replaced-width-*: 50 % of 200.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<div style="position:relative;width:200px;height:100px">
        \\<canvas id=c width=10 height=20 style="position:absolute;width:50%"></canvas></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 0, 0, 100, 200 }, try l.boxOf("c"));
}

test "stretch least and greatest heights of flex items in a row of a greatest height" {
    // keyword-sizes-on-flex-item-001's indefinite stretch: 100 less
    // the margins.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0} i{display:block;flex:none;margin:5px;width:20px}</style>
        \\<div style="display:flex;width:100px;max-height:100px">
        \\<i id=a style="height:0;min-height:stretch"></i><i id=b style="height:500px;max-height:stretch"></i></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 90), (try l.boxOf("a"))[3]);
    try testing.expectEqual(@as(i32, 90), (try l.boxOf("b"))[3]);
}

test "an aspect-ratio of a border-box picture is its border box's" {
    // box-sizing-dimensions: 100 wide of a ratio of 2, padding of 10.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<canvas id=c width=10 height=10 style="display:block;box-sizing:border-box;width:100px;padding:10px;aspect-ratio:2"></canvas>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 0, 0, 100, 50 }, try l.boxOf("c"));
}

test "a min-content least height measured with the box's own height for percentages" {
    // keyword-sizes-on-abspos: a canvas of `height: 100%` in a box of
    // `height: 0` is none high, nor is the box.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<div style="position:relative;width:100px;height:100px">
        \\<div id=t style="position:absolute;inset:0;margin:5px;height:0;min-height:min-content">
        \\<canvas width=10 height=20 style="display:block;height:100%"></canvas></div></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 0), (try l.boxOf("t"))[3]);
}
