// SPDX-License-Identifier: MIT
//! Round 38's review (html.library 1.76), each number Chrome 159's: the
//! least and greatest heights of `stretch` of a box positioned
//! absolutely held in with its length ones, the least winning; flex
//! items measured for one width and another kept apart; orthogonal
//! boxes positioned absolutely stretched between their insets as they
//! are measured, a table among them; `width: stretch` at a static
//! position aligned by `justify-self`.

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

test "an absolutely positioned min-height: stretch beats a max-height length" {
    // Chrome 159: 100 high (the room its insets leave), not the 50 its
    // max-height asks; a min-height length beats max-height: stretch.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<div style="position:relative;width:400px;height:400px">
        \\<div id=a style="position:absolute;top:0;left:0;width:50px;height:100px;max-height:stretch;min-height:300px;bottom:300px"></div>
        \\<div id=b style="position:absolute;top:0;left:60px;width:50px;max-height:stretch;min-height:300px;bottom:300px"></div>
        \\<div id=c style="position:absolute;top:0;left:120px;width:50px;min-height:stretch;max-height:50px;bottom:300px"><div style="height:200px"></div></div>
        \\</div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 0, 0, 50, 300 }, try l.boxOf("a"));
    try testing.expectEqual([4]i32{ 60, 0, 50, 300 }, try l.boxOf("b"));
    try testing.expectEqual([4]i32{ 120, 0, 50, 100 }, try l.boxOf("c"));
}

test "flex items measured at two widths keep their own heights" {
    // The measure cache (`Layout.flex_heights`) keyed by width: the
    // same kind of column item three lines high at 100 wide, one at 200.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}i{float:left;width:60px;height:10px}
        \\.c{display:flex;flex-direction:column}.c>div{display:flow-root}</style>
        \\<div style="display:inline-block;vertical-align:top">
        \\<div class=c style="width:100px"><div id=n><i></i><i></i><i></i></div></div>
        \\<div class=c style="width:200px"><div id=w><i></i><i></i><i></i></div></div>
        \\</div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 0, 0, 100, 30 }, try l.boxOf("n"));
    try testing.expectEqual([4]i32{ 0, 30, 200, 10 }, try l.boxOf("w"));
}

test "an orthogonal absolutely positioned box measured as its insets stretch it" {
    // stretch-intrinsic-size-htb-vrl: a square of `width: 100%` and
    // `height: 100%` 50 wide where `align-self` stretches it 50 high,
    // 40 high where `justify-self` stretches it 40 wide.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}.c{position:relative;width:60px;height:60px}
        \\.i{writing-mode:vertical-rl;position:absolute;inset:5px 10px}
        \\.i>div{aspect-ratio:1/1;min-width:20px;min-height:20px;width:100%;height:100%}</style>
        \\<div class=c><div id=s class=i style="justify-self:start;align-self:stretch"><div></div></div></div>
        \\<div class=c><div id=w class=i style="justify-self:stretch;align-self:start"><div></div></div></div>
        \\<div class=c><div id=n class=i style="justify-self:start;align-self:start"><div></div></div></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 10, 5, 50, 50 }, try l.boxOf("s"));
    try testing.expectEqual([4]i32{ 10, 65, 40, 40 }, try l.boxOf("w"));
    try testing.expectEqual([4]i32{ 10, 125, 20, 20 }, try l.boxOf("n"));
}

test "an orthogonal table positioned absolutely stretched by its justify-self" {
    // table-justify-self-stretch: 30 wide between insets of 5 in 40,
    // as high as its content along its lines.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}.c{position:relative;width:40px;height:40px}
        \\.i{position:absolute;inset:5px;justify-self:stretch;display:table}
        \\.i>div{width:10px;height:20px}</style>
        \\<div class=c><div id=v class=i style="writing-mode:vertical-rl"><div></div></div></div>
        \\<div class=c style="writing-mode:vertical-rl"><div id=h class=i><div></div></div></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 5, 5, 30, 20 }, try l.boxOf("v"));
    const h = try l.boxOf("h");
    try testing.expectEqual([2]i32{ 10, 30 }, [2]i32{ h[2], h[3] });
}

test "width: stretch at a static position takes the room justify-self leaves" {
    // justify-self-static-position-auto-width: centred about a parent
    // 100 wide, 100 from its containing block's start: 300 wide at 0;
    // at its end: 200.
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}.c{position:relative;width:400px;height:20px}
        \\.p{width:100px;margin-left:80px;border:solid transparent;border-width:0 10px;padding:0 10px}
        \\.b{position:absolute;width:stretch;height:10px}</style>
        \\<div class=c><div class=p><div id=m class=b style="justify-self:center"></div></div></div>
        \\<div class=c><div class=p><div id=e class=b style="justify-self:end"></div></div></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 0, 0, 300, 10 }, try l.boxOf("m"));
    try testing.expectEqual([4]i32{ 0, 20, 200, 10 }, try l.boxOf("e"));
}
