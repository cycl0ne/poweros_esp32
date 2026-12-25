// SPDX-License-Identifier: MIT
//! Grid baselines, tables' positioned and vertical parts and inline
//! containing blocks (html.library 1.75): against the boxes Chrome 159
//! gives the same markup, its `getBoundingClientRect`s in pixels from
//! the top left of the nearest `.c` container. Boxes of set sizes stand
//! for text, and the lines that hold inline boxes have no font size, so
//! no font is measured.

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

const page_html =
    \\<!DOCTYPE html><style>body { margin: 0 } .c { width: 400px; margin: 0 0 2px; position: relative }
    \\.g { display: grid; grid-template-columns: 100px 100px 100px; align-items: baseline }
    \\.ib { display: inline-block; width: 40px; height: 20px; vertical-align: top }
    \\td { padding: 0 } table { border-spacing: 0 }</style>
    \\<div class=c><div class=g><div id=g1 style="height: 50px"></div><div id=g2 style="height: 30px; margin-top: 5px"></div><div id=g3 style="height: 10px; align-self: last baseline"></div></div></div>
    \\<div class=c><div class=g style="grid-template-columns: 200px; justify-items: last baseline; align-items: start"><div id=j1 style="width: 50px; height: 10px"></div><div id=j2 style="width: 80px; height: 10px; margin-right: 7px"></div></div></div>
    \\<div class=c><div class=g style="grid-auto-rows: auto"><div id=o1 style="writing-mode: vertical-rl; width: 30px; height: 40px"></div><div id=o2 style="height: 70px"></div></div></div>
    \\<div class=c><div style="display: inline-block; width: 50px; height: 80px"><table><tr><td><div style="width: 20px; height: 20px"></div></td></tr></table></div><span id=after class=ib style="vertical-align: baseline"></span></div>
    \\<div class=c style="height: 120px"><table><tbody id=tb style="position: relative; top: 30px"><tr id=tr1 style="position: relative"><td><div style="width: 30px; height: 20px"></div><div id=abs1 style="position: absolute; top: 5px; left: 7px; width: 10px; height: 10px"></div></td></tr></tbody></table></div>
    \\<div class=c style="height: 80px"><table><caption id=cap style="position: relative; left: 15px; height: 20px">&nbsp;</caption><tr><td><div style="width: 30px; height: 20px"></div></td></tr></table></div>
    \\<div class=c style="height: 60px"><table id=at style="position: absolute; width: 50px; right: 0"><tr><td><div style="width: 150px; height: 20px"></div></td></tr></table></div>
    \\<div class=c><table style="writing-mode: vertical-rl; border-spacing: 10px 3px"><tr><td id=v1><div style="width: 20px; height: 30px"></div></td><td id=v2><div style="width: 20px; height: 30px"></div></td></tr><tr><td id=v3><div style="width: 20px; height: 30px"></div></td><td><div style="width: 20px; height: 30px"></div></td></tr></table></div>
    \\<div class=c style="width: 200px; font-size: 0"><span id=sp style="position: relative"><i class=ib></i><i class=ib></i><div style="height: 10px"></div><i class=ib></i><b id=cb style="position: absolute; inset: 0"></b></span></div>
    \\<div class=c style="width: 70px; font-size: 0"><span style="position: relative"><i class=ib></i> <i class=ib></i> <i class=ib></i><b id=cb2 style="position: absolute; inset: 0"></b></span></div>
;

test "grid items aligned by their baselines as Chrome 159 aligns them: synthesized baselines at the block-end edge shared along a row, a last baseline alone in its group; justify-self last baseline shared down a column; an orthogonal item's synthesized baseline" {
    var laid: Laid = undefined;
    try laid.init(page_html);
    defer laid.deinit();
    try laid.expect("g1", 0, 0, 100, 50);
    try laid.expect("g2", 100, 20, 100, 30);
    try laid.expect("g3", 200, 40, 100, 10);
    try laid.expect("j1", 113, 0, 50, 10);
    try laid.expect("j2", 113, 10, 80, 10);
    try laid.expect("o1", 0, 30, 30, 40);
    try laid.expect("o2", 100, 0, 100, 70);
    try laid.done();
}

test "tables as Chrome 159 lays them out: no baseline for an inline block from a table in it; a row group and a row positioned relatively, a box positioned absolutely in the row; a caption positioned relatively; a table positioned absolutely no narrower than its content, placed so; border-spacing across the columns of a vertical table" {
    var laid: Laid = undefined;
    try laid.init(page_html);
    defer laid.deinit();
    try laid.expect("after", 50, 60, 40, 20);
    try laid.expect("tb", 0, 30, 30, 20);
    try laid.expect("tr1", 0, 30, 30, 20);
    try laid.expect("abs1", 7, 35, 10, 10);
    try laid.expect("cap", 15, 0, 30, 20);
    try laid.expect("at", 250, 0, 150, 20);
    try laid.expect("v1", 26, 10, 20, 30);
    try laid.expect("v2", 26, 50, 20, 30);
    try laid.expect("v3", 3, 10, 20, 30);
    try laid.done();
}

test "the containing block of an inline box as Chrome 159 makes it: from the start of its first part to the end of its last, a block put out of it between them, and over lines alone" {
    var laid: Laid = undefined;
    try laid.init(page_html);
    defer laid.deinit();
    try laid.expect("cb", 0, 0, 40, 30);
    try laid.expect("cb2", 0, 0, 40, 40);
    try laid.done();
}
