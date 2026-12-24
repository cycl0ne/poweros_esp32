// SPDX-License-Identifier: MIT
//! Round r35's fifth review (html.library 1.73), against Chrome 159:
//! what a point finds where a box's border shape or rounded corners cut
//! it or what it holds off (Blink's `NodeAtPoint`); a focus ring along
//! a border shape; rounded borders dashed and dotted along their whole
//! contour as over a closed path; a blurred effect drawn round the
//! piece of it a tile holds. Boxes of set sizes.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const fx = @import("../page/fx.zig");
const sdk_html = @import("sdk").html;
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .border_shape = true,
            .corner_shape = true,
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) !*const tree.Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// What is at (`x`, `y`) of the page, in pixels.
    fn at(laid: *Laid, x: i32, y: i32) ?*const tree.Node {
        const h = laid.page.hit(x * unit, y * unit) orelse return null;
        return h.node;
    }

    /// Whether the element `id` is what is at (`x`, `y`).
    fn found(laid: *Laid, id: []const u8, x: i32, y: i32) !bool {
        return laid.at(x, y) == try laid.node(id);
    }

    /// How many shaped effects the element `id` draws.
    fn shapedCount(laid: *Laid, id: []const u8) !usize {
        const n = try laid.node(id);
        const effects = laid.page.fx.effects.items();
        var count: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .effect or item.box.node != n) continue;
            if (effects[item.effect] == .shaped) count += 1;
        }
        return count;
    }
};

const hit_page =
    \\<!DOCTYPE html><style>body { margin: 0 } div { position: absolute; width: 100px; height: 100px; border: 10px solid blue }</style>
    \\<div id=a style="left: 0; top: 0; border-shape: polygon(50% 0%, 100% 50%, 50% 100%, 0% 50%)"><span id=s style="position: absolute; left: -10px; top: -10px; width: 30px; height: 30px"></span></div>
    \\<div id=b style="left: 200px; top: 0; border-shape: circle(50%); overflow: hidden"><p id=bp style="margin: 0; width: 300px; height: 300px"></p></div>
    \\<div id=c style="left: 0; top: 200px; border-radius: 60px"></div>
    \\<div id=d style="left: 200px; top: 200px; border-radius: 60px; overflow: hidden"><p id=dp style="margin: 0; width: 300px; height: 300px"></p></div>
    \\<div id=e style="left: 400px; top: 0; border-radius: 40px; corner-shape: bevel"></div>
    \\<div id=f style="left: 400px; top: 200px; border-radius: 60px; overflow: hidden"><p id=fp style="position: relative; margin: 0; width: 300px; height: 300px"></p></div>
;

test "a point finds nothing a border shape or rounded corners cut off, as Chrome 159's elementFromPoint (1.73's review)" {
    var laid: Laid = undefined;
    try laid.init(hit_page);
    defer laid.deinit();
    // Chrome 159, elementFromPoint: 5,5 s; 60,60 a; 25,25 s; 205,5
    // HTML; 260,60 bp; 3,203 HTML; 20,220 c; 60,203 c; 205,205 HTML;
    // 215,215 HTML; 218,218 d; 235,235 dp; 405,5 HTML; 412,12 HTML;
    // 425,25 e; 405,205 HTML; 420,220 f; 440,240 fp.
    // A child outside the shape, not cut off, found; the box not.
    try testing.expect(try laid.found("s", 5, 5));
    try testing.expect(try laid.found("a", 60, 60));
    try testing.expect(!try laid.found("a", 90, 10));
    // Cut off at the shape's inner edge.
    try testing.expect(!try laid.found("b", 205, 5));
    try testing.expect(!try laid.found("bp", 205, 5));
    try testing.expect(try laid.found("bp", 260, 60));
    // Rounded corners: the box within its rounded border box, what it
    // cuts off within its rounded padding box.
    try testing.expect(!try laid.found("c", 3, 203));
    try testing.expect(try laid.found("c", 20, 220));
    try testing.expect(try laid.found("c", 60, 203));
    try testing.expect(!try laid.found("d", 205, 205));
    try testing.expect(!try laid.found("d", 215, 215));
    try testing.expect(try laid.found("d", 218, 218));
    try testing.expect(try laid.found("dp", 235, 235));
    // Bevelled corners.
    try testing.expect(!try laid.found("e", 405, 5));
    try testing.expect(!try laid.found("e", 412, 12));
    try testing.expect(try laid.found("e", 425, 25));
    // A layer inside rounded corners that cut it off.
    try testing.expect(!try laid.found("f", 405, 205));
    try testing.expect(!try laid.found("fp", 405, 205));
    try testing.expect(try laid.found("f", 420, 220));
    try testing.expect(try laid.found("fp", 440, 240));
}

test "a focus ring along a border shape: two bands of its outer edge, as Chrome 159 draws it (1.73's review)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 160px; height: 100px; background: #cde }</style>
        \\<div id=r style="border-shape: circle(50%); outline: auto 3px"></div>
        \\<div id=n style="border-shape: circle(50%)"></div>
    );
    defer laid.deinit();
    // The background's shape, then the ring's white and its colour.
    try testing.expectEqual(@as(usize, 1), try laid.shapedCount("n"));
    try testing.expectEqual(@as(usize, 3), try laid.shapedCount("r"));
}

test "rounded borders dashed and dotted as Blink spreads them round a closed path (1.73's review)" {
    // A box 220 by 120, its border 10 pixels, radius 30: its centre line
    // 597.08 long. Chrome 159: 20 dashes 20 long, 9.854 apart; 30 dots,
    // L / 30 apart.
    const length: f32 = 2 * (210 - 50) + 2 * (110 - 50) + 2 * std.math.pi * 25;
    const dashes = fx.closedDashes(.dashed, length, 10);
    try testing.expectEqual(@as(f32, 20), dashes.on);
    try testing.expectApproxEqAbs(@as(f32, 9.854), dashes.off, 1e-3);
    const dots = fx.closedDashes(.dotted, length, 10);
    try testing.expect(dots.round);
    try testing.expectApproxEqAbs(length / 30, dots.off, 1e-3);
    // Two dashes and two gaps made to fit; whole where two dashes do not.
    const short = fx.closedDashes(.dashed, 45, 10);
    try testing.expectApproxEqAbs(@as(f32, 15), short.on, 1e-4);
    try testing.expect(fx.closedDashes(.dashed, 40, 10).whole);
}

test "a blurred effect drawn as far round a tile's piece of it as its blur reaches (1.73's review)" {
    try testing.expectEqual(@as(i32, 0), fx.blurBeyond(.{ .round = .{ .outer = .{ .x = 0, .y = 0, .width = 10, .height = 10 }, .colours = @splat(0xFF000000), .strokes = @splat(.solid) } }));
    const shadow = fx.blurBeyond(.{ .shadow = .{ .box = .{ .x = 0, .y = 0, .width = 10, .height = 10 }, .inset = false, .x = 0, .y = 0, .blur = 20, .spread = 0, .colour = 0xFF000000 } });
    try testing.expect(shadow >= 20);
}

test "ellipse()'s closest-corner and farthest-corner reach the corner on both axes, as Chrome 159 lays them (1.73's review)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 300px; height: 400px; background: green }</style>
        \\<div id=c style="border-shape: ellipse(closest-corner closest-corner at 60px 80px)"></div>
        \\<div id=f style="border-shape: ellipse(farthest-corner farthest-corner at 60px 80px)"></div>
    );
    defer laid.deinit();
    // hypot(60, 80) and hypot(240, 320): wpt's border-shape-ellipse-
    // corner-keywords.
    var closest = false;
    var farthest = false;
    for (laid.page.fx.regions.items()) |r| {
        if (r.shape.kind != .ellipse) continue;
        closest = closest or (r.shape.rx == 100 and r.shape.ry == 100);
        farthest = farthest or (r.shape.rx == 400 and r.shape.ry == 400);
    }
    try testing.expect(closest and farthest);
}
