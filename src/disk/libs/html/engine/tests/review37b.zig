// SPDX-License-Identifier: MIT
//! Tables' orthogonal and right-to-left cells, their columns and
//! intrinsic sizes, grid items of a ratio, insets leaving negative room
//! and out-of-flow boxes on lines (html.library 1.75, REVIEW37B):
//! against the boxes Chrome 159 gives the same markup, its
//! `getBoundingClientRect`s in pixels from the top left of the nearest
//! `.c` container. Boxes of set sizes stand for text, so no font is
//! measured.

const std = @import("std");
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Node = tree.Node;
const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    /// Whether a box was not where Chrome puts it: each told of, the
    /// test failed at its end (`done`).
    failed: bool = false,

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(1000, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    /// The border box of `id`, in 64ths, from the top left of its nearest
    /// `.c` container - of the page where it is in none.
    fn rect(laid: *Laid, id: []const u8) ![4]i32 {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        var up = n.parent;
        while (up) |p| : (up = p.parent) {
            const v = tree.attributeValue(p, "class") orelse continue;
            if (!std.mem.eql(u8, v, "c")) continue;
            const c = laid.page.nodeBox(p) orelse return error.NoBox;
            return .{ r.x - c.x, r.y - c.y, r.width, r.height };
        }
        return .{ r.x, r.y, r.width, r.height };
    }

    /// `id`'s left, top, width and height as Chrome has them, in pixels.
    fn expect(laid: *Laid, id: []const u8, x: f64, y: f64, w: f64, h: f64) !void {
        const got = try laid.rect(id);
        const want = [4]f64{ x, y, w, h };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, want, names) |g, v, name| {
            const in64: i32 = @intFromFloat(@round(v * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ id, name, @as(f64, @floatFromInt(g)) / unit, v });
                laid.failed = true;
            }
        }
    }

    fn done(laid: *Laid) !void {
        if (laid.failed) return error.TestExpectedEqual;
    }
};

const page =
    \\<!DOCTYPE html><style>body { margin: 0 } .c { width: 400px; margin: 0 0 2px; position: relative }
    \\.ib { display: inline-block; width: 50px; height: 20px; vertical-align: top }
    \\td { padding: 0 } table { border-spacing: 0 }</style>
    \\<div class=c><table style="writing-mode: vertical-rl"><tr><td id=o1 style="writing-mode: horizontal-tb; height: 80px; padding: 4px 10px; border: 1px solid"><div style="width: 20px; height: 20px"></div></td></tr></table></div>
    \\<div class=c><table style="direction: rtl; border-collapse: collapse"><tr><td id=r1 style="border: 2px solid; width: 20px; height: 20px"></td><td id=r2 style="border: 2px solid; border-left-width: 5px; border-right-width: 5px; width: 20px; height: 20px"></td></tr></table></div>
    \\<div class=c><table id=m1 style="border-spacing: 20px"><col span=5 style="width: 10%"><tr><td style="width: 50px; height: 10px"></td><td style="width: 50px"></td></tr></table></div>
    \\<div class=c><table width=400><tr><td id=f1 width="0.5%" style="height: 10px"></td><td><div style="width: 30px; height: 10px"></div></td></tr></table></div>
    \\<div class=c><div id=fl style="float: left"><table style="max-width: 150px"><tr><td><i class=ib></i> <i class=ib></i> <i class=ib></i></td></tr></table></div></div>
    \\<div class=c style="display: grid; width: 75px; height: 75px"><table id=g1 style="box-sizing: content-box; max-height: 50px; padding: 5px"><tr><td></td></tr></table></div>
    \\<div class=c><table style="border-collapse: collapse"><tr><td id=v1 style="writing-mode: vertical-rl; padding: 5px 10px 15px 20px; border-style: solid; border-color: transparent; border-width: 2px 4px 6px 8px"><div style="width: 20px; height: 100px"></div></td></tr></table></div>
    \\<div class=c style="width: 20px; height: 20px; margin: 30px; border: 1px solid"><div id=n1 style="position: absolute; inset: 18px; margin: -10px"></div></div>
    \\<div class=c style="width: 20px; height: 20px; margin: 30px; border: 1px solid; direction: rtl"><div id=n2 style="position: absolute; inset: 18px; margin: auto; border: 6px solid"></div></div>
    \\<div class=c style="display: grid; width: 24px; height: 32px"><div id=a1 style="height: 100%; aspect-ratio: 1/2"></div></div>
    \\<div class=c style="width: 100px; height: 100px; display: flex; flex-direction: column"><div style="margin: 10px; width: 100px; display: flex; align-items: center; flex-grow: 1"><div id=x1 style="position: absolute; left: 0; width: 100px; writing-mode: vertical-rl"><i class=ib style="width: 10px; height: 50px"></i><i class=ib style="width: 10px; height: 50px"></i></div></div><div style="flex-grow: 1"></div></div>
    \\<div class=c style="width: 100px; font-size: 0; height: 60px"><div style="height: 20px"></div><i class=ib></i><i class=ib></i> <span style="position: relative"><b id=s1 style="position: absolute; top: 0; left: 0; width: 10px; height: 10px"></b><i class=ib></i></span></div>
;

test "review37b: tables, ratio grid items, negative insets, out-of-flow boxes as Chrome 159" {
    var laid: Laid = undefined;
    try laid.init(page);
    defer laid.deinit();
    // A horizontal-tb cell of a vertical table: as long as its height
    // and left and right paddings (Blink's own-edge constraint).
    try laid.expect("o1", 0, 0, 42, 102);
    // Collapsed half borders of a right-to-left table, from its right.
    try laid.expect("r1", 27.5, 1, 23.5, 22);
    try laid.expect("r2", 2.5, 1, 25, 22);
    // Columns of a percentage are not merged away.
    try laid.expect("m1", 0, 0, 400, 50);
    // A fractional percentage of a width attribute.
    try laid.expect("f1", 0, 0, 2, 10);
    // A table's max-width in its intrinsic contribution.
    try laid.expect("fl", 0, 0, 150, 40);
    // A table stretched in a grid held by its max-height.
    try laid.expect("g1", 0, 0, 75, 60);
    // A collapsed vertical cell's borders turned into its frame.
    try laid.expect("v1", 4, 1, 56, 124);
    // Insets leaving negative room: the end ones give way.
    try laid.expect("n1", 9, 9, 20, 20);
    try laid.expect("n2", -9, 13, 12, 12);
    // A ratio item of a percentage height, its rows not fixed:
    // stretched across, as high as its ratio makes its width.
    try laid.expect("a1", 0, 0, 24, 48);
    // A centred static area as wide as twice its nearer edge.
    try laid.expect("x1", 0, 0, 100, 60);
    // An out-of-flow box keeps the inline box opened before it.
    try laid.expect("s1", 0, 40, 10, 10);
    try laid.done();
}
