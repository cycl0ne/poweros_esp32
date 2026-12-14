// SPDX-License-Identifier: MIT
//! `zoom` laid out (html.library 1.62, css.library 1.33), as Chrome 159
//! lays it out: each box's lengths zoomed by its effective zoom - its
//! `zoom` times its parent's -, and what is not of its style zoomed by
//! it too (`Box.zoom`): a picture's natural size, the 300 by 150 of a
//! replaced element without one, a canvas's, an inline svg's natural
//! size and user units, a checkbox's size. An svg's own elements are in
//! its user units, its zoom its whole drawing's. Against Chrome's
//! getBoundingClientRect, in pixels.

const std = @import("std");
const mem = std.mem;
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
const Node = tree.Node;
const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    pictures: page_tests.HostPictures = .{},

    fn init(laid: *Laid, text: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = laid.pictures.pictures(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(1200, 800);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn box(laid: *Laid, id: []const u8) ?*const Box {
        const n = tree.findId(laid.doc.public.node, id) orelse return null;
        return find(laid.page.root orelse return null, n);
    }

    fn find(b: *const Box, n: *const Node) ?*const Box {
        if (b.node == n and b.pseudo == .none and !b.flags.anonymous) return b;
        var c = b.first;
        while (c) |x| : (c = x.next) {
            if (find(x, n)) |f| return f;
        }
        return null;
    }

    /// The size of `id`'s border box as Chrome has it, in pixels, and
    /// its effective zoom.
    fn expectSize(laid: *Laid, id: []const u8, width: i32, height: i32, zoom: f32) !void {
        const b = laid.box(id) orelse return error.NoBox;
        if (b.width != width * unit or b.height != height * unit or b.zoom != zoom) {
            std.debug.print("#{s}: {d}x{d} (64ths) at {d}, Chrome {d}x{d} pixels at {d}\n", .{ id, b.width, b.height, b.zoom, width, height, zoom });
            return error.TestExpectedEqual;
        }
    }
};

test "zoom: boxes, pictures' natural sizes, canvases, inline svgs and checkboxes zoomed, as Chrome 159 lays them out (1.62)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div, img, canvas, svg, input { display: block }</style>
        \\<div id=z style="zoom: 2">
        \\<div id=a style="width: 100px; height: 10px; border: 1px solid; padding: 2px"></div>
        \\<img id=i src="wide.png"><img id=j src="wide.png" width=30>
        \\<canvas id=c></canvas><canvas id=c2 width=50 height=20></canvas>
        \\<svg id=s width=100 height=50></svg><svg id=s2></svg>
        \\<svg id=s3 width=2em height=1em style="font-size: 10px"></svg>
        \\<input id=cb type=checkbox>
        \\<div id=n style="zoom: 0.5; width: 100px; height: 10px"></div>
        \\<div id=m style="zoom: 2"><img id=k src="square.png"></div>
        \\</div>
    );
    defer laid.deinit();
    // Chrome: 212 by 32 - (100 + 4 + 2) by 2 -, the picture of 120 by
    // 80 twice that, one 30 wide 60, the canvases' 300 by 150 and 50 by
    // 20, the svgs' 100 by 50, 300 by 150 and 2em by 1em of 10px, the
    // checkbox's 13 by 13 each twice theirs.
    try laid.expectSize("z", 1200, 1200, 2);
    try laid.expectSize("a", 212, 32, 2);
    try laid.expectSize("i", 240, 160, 2);
    try laid.expectSize("j", 60, 40, 2);
    try laid.expectSize("c", 600, 300, 2);
    try laid.expectSize("c2", 100, 40, 2);
    try laid.expectSize("s", 200, 100, 2);
    try laid.expectSize("s2", 600, 300, 2);
    try laid.expectSize("s3", 40, 20, 2);
    try laid.expectSize("cb", 26, 26, 2);
    // 2 by 0.5: unzoomed.
    try laid.expectSize("n", 100, 10, 1);
    // 2 by 2: a picture of 40 by 40 four times that.
    try laid.expectSize("k", 160, 160, 4);
}

test "zoom: an inline svg drawn zoomed - its user units scaled, its root's lengths in them, a foreignObject placed and laid out in them (Chrome 159; 1.62)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<svg id=s width=100 height=50 style="display: block; zoom: 2; font-size: 10px; stroke-width: 3px"><rect width=10 height=5 />
        \\<g style="zoom: 3"><foreignObject id=fo x=10 y=5 width=50 height=20><div id=fd style="width: 10px; height: 5px"></div></foreignObject></g></svg>
    );
    defer laid.deinit();
    try laid.expectSize("s", 200, 100, 2);
    // Chrome: the foreignObject 100 by 40 at 20, 10, what it holds 20 by
    // 10 - a `<g>`'s zoom scaling nothing: laid out 50 by 20 and 10 by
    // 5, its matrix scaling them by the svg's zoom.
    try laid.expectSize("fo", 50, 20, 1);
    try laid.expectSize("fd", 10, 5, 1);
    const f = laid.box("fo").?.foreign.?;
    const m = f.matrix;
    const got = [6]f32{ m.a, m.b, m.c, m.d, m.e, m.f };
    const want = [6]f32{ 2, 0, 0, 2, 20, 10 };
    for (got, want) |g, e| {
        if (@abs(g - e) > 1e-3) {
            std.debug.print("#fo: matrix {any}, Chrome {any}\n", .{ got, want });
            return error.TestExpectedEqual;
        }
    }
    // Its file: the root of a zoom of 2, which svg.datatype scales its
    // user units by (1.64; a group scaled by 2 before), the root's font
    // and stroke in user units.
    const file = laid.pictures.file[0..laid.pictures.file_len];
    try testing.expect(mem.indexOf(u8, file, ";zoom:2\"") != null or mem.indexOf(u8, file, "\"zoom:2\"") != null);
    try testing.expect(mem.indexOf(u8, file, "<g transform=\"scale(2)\">") == null);
    try testing.expect(mem.indexOf(u8, file, "font-size:10px") != null);
    try testing.expect(mem.indexOf(u8, file, "stroke-width:3px") != null);
    try testing.expect(mem.indexOf(u8, file, "font-size:20px") == null);
}

test "zoom: a list item's picture marker outside it raises its first line - its bottom on the baseline, zoomed with the item (Chrome 159; 1.62)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } ul { margin: 0; padding-left: 100px; font-size: 16px } li { list-style-image: url(square.png) }</style>
        \\<ul><li id=a>item</li></ul><ul style="zoom: 2"><li id=b>item</li></ul>
    );
    defer laid.deinit();
    // Chrome: the picture of 40 by 40 from the line's top to its
    // baseline, the text's baseline with it; zoomed, 80.
    for ([_][]const u8{ "a", "b" }, [_]i32{ 40, 80 }) |id, high| {
        const li = laid.box(id).?;
        const marker = li.marker.?;
        try testing.expectEqual(@as(?i32, high * unit), li.first_baseline);
        try testing.expectEqual(@as(i32, 0), marker.y);
        try testing.expectEqual(high * unit, marker.height);
        try testing.expect(li.height > high * unit);
    }
}
