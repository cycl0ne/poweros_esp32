// SPDX-License-Identifier: MIT
//! Round 40 (html.library 1.78), each number Chrome 159's with Ahem (the
//! test fonts' heights; their advances are half an em): an inline anchor's content area past its line
//! boxes in columns - not clipped at a column's top or bottom -, its
//! empty fragments left out of the box that bounds it, as Blink's
//! `PhysicalRect::Unite` leaves them out, and its rectangle in a
//! `vertical-lr` block as Chrome measures it, turned back across its
//! line box - not as it paints it, nor as what it holds positioned.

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

    /// `id`'s border box from the top left of `in`'s.
    fn boxIn(l: *const Laid, id: []const u8, in: []const u8) ![4]i32 {
        const b = try l.boxOf(id);
        const o = try l.boxOf(in);
        return .{ b[0] - o[0], b[1] - o[1], b[2], b[3] };
    }
};

const style =
    \\<!DOCTYPE html><style>body{margin:0}
    \\.r{position:relative;width:400px;height:100px;margin-bottom:10px}
    \\.mc{columns:4;column-gap:0;column-fill:auto}
    \\i{display:inline-block;width:90px;height:10px;vertical-align:top}
    \\.v{width:100px;height:400px}.v i{width:10px;height:90px}
    \\.p{position:absolute;left:anchor(left);top:anchor(top);width:anchor-size(width);height:anchor-size(height)}
    \\.s{position:relative}.ab{position:absolute;inset:0}
    \\</style>
;

const twenty = "<i></i>" ** 20;
const six = "<i></i>" ** 6;

test "an inline anchor's content area reaches past the columns' top and bottom" {
    // Chrome 159: 15px text on lines of 10 reaches 3 above each line and
    // 2 below it (Blink's half-leading, floored on the over side); twenty
    // lines over two columns: -3 high, 105 tall - not clipped at 0 and
    // 100. The same across, in both vertical modes, and without columns.
    var l: Laid = .{};
    try l.init(style ++
        \\<div class="r mc" id=r1 style="font-size:15px;line-height:10px"><span id=a1 style="anchor-name:--a1">
    ++ twenty ++
        \\</span><div class=p id=p1 style="position-anchor:--a1"></div></div>
        \\<div class="r mc v" id=r2 style="writing-mode:vertical-lr;font-size:15px;line-height:10px"><span id=a2 style="anchor-name:--a2">
    ++ twenty ++
        \\</span><div class=p id=p2 style="position-anchor:--a2"></div></div>
        \\<div class="r mc v" id=r3 style="writing-mode:vertical-rl;font-size:15px;line-height:10px"><span id=a3 style="anchor-name:--a3">
    ++ twenty ++
        \\</span><div class=p id=p3 style="position-anchor:--a3"></div></div>
        \\<div class="r" id=r10 style="font-size:15px;line-height:10px"><span id=a10 style="anchor-name:--a10">
    ++ six ++
        \\</span><div class=p id=p10 style="position-anchor:--a10"></div></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 0, -3, 190, 105 }, try l.boxIn("p1", "r1"));
    try testing.expectEqual([4]i32{ -3, 0, 105, 190 }, try l.boxIn("p2", "r2"));
    try testing.expectEqual([4]i32{ -2, 0, 105, 190 }, try l.boxIn("p3", "r3"));
    try testing.expectEqual([4]i32{ 0, -3, 360, 25 }, try l.boxIn("p10", "r10"));
}

test "an inline anchor's empty fragments are left out of the box that bounds it" {
    // Chrome 159: with font-size 0 each fragment is 0 high, and what
    // bounds them is the last alone - in columns (100,90 90x0) and
    // without (0,10 180x0); a fragment of no width before a line break
    // gives way to the one after it.
    var l: Laid = .{};
    try l.init(style ++
        \\<div class="r mc" id=r4 style="font-size:0;line-height:0"><span id=a4 style="anchor-name:--a4">
    ++ twenty ++
        \\</span><div class=p id=p4 style="position-anchor:--a4"></div></div>
        \\<div class="r" id=r5 style="font-size:0;line-height:0"><span id=a5 style="anchor-name:--a5">
    ++ six ++
        \\</span><div class=p id=p5 style="position-anchor:--a5"></div></div>
        \\<div class="r" id=r6 style="font-size:10px;line-height:20px">xx <span id=a6 style="anchor-name:--a6"><br>abc</span><div class=p id=p6 style="position-anchor:--a6"></div></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 100, 90, 90, 0 }, try l.boxIn("p4", "r4"));
    try testing.expectEqual([4]i32{ 0, 10, 180, 0 }, try l.boxIn("p5", "r5"));
    try testing.expectEqual([4]i32{ 0, 25, 15, 10 }, try l.boxIn("p6", "r6"));
}

test "an inline anchor in a vertical-lr block is turned back across its line box" {
    // Chrome 159: 10px text on lines of 21 is painted from 6 across -
    // the over side, floored, at the line's right -, but measured as an
    // anchor from 5, as laid out with the over side at the left; what it
    // holds positioned is at 6 still. In vertical-rl both are at 85. A
    // line made 22 across by a larger font: from 22 - 16 = 6.
    var l: Laid = .{};
    try l.init(style ++
        \\<div class="r" id=r7 style="writing-mode:vertical-lr;width:100px;font-size:10px;line-height:21px"><span class=s id=a7 style="anchor-name:--a7">XX<span class=ab id=b7></span></span><div class=p id=p7 style="position-anchor:--a7"></div></div>
        \\<div class="r" id=r8 style="writing-mode:vertical-rl;width:100px;font-size:10px;line-height:21px"><span class=s id=a8 style="anchor-name:--a8">XX<span class=ab id=b8></span></span><div class=p id=p8 style="position-anchor:--a8"></div></div>
        \\<div class="r" id=r9 style="writing-mode:vertical-lr;font-size:10px;line-height:21px;width:auto"><span id=a9 style="anchor-name:--a9">X</span><span style="font-size:37px">X</span><div class=p id=p9 style="position-anchor:--a9"></div></div>
    );
    defer l.deinit();
    try testing.expectEqual([4]i32{ 5, 0, 10, 10 }, try l.boxIn("p7", "r7"));
    try testing.expectEqual([4]i32{ 6, 0, 10, 10 }, try l.boxIn("b7", "r7"));
    try testing.expectEqual([4]i32{ 85, 0, 10, 10 }, try l.boxIn("p8", "r8"));
    try testing.expectEqual([4]i32{ 85, 0, 10, 10 }, try l.boxIn("b8", "r8"));
    try testing.expectEqual([4]i32{ 6, 0, 10, 5 }, try l.boxIn("p9", "r9"));
}
