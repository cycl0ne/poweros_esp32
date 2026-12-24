// SPDX-License-Identifier: MIT
//! Round r35's third review (html.library 1.73): `margin-trim` as
//! Chrome 159 lays it out past what BOXTRIM had - a float after the last
//! in-flow child put at that child's border edge, its trimmed margin
//! not under it; a fieldset's content, in an anonymous box of its own,
//! not trimmed, a button's trimmed -; CSS Borders 4's `border-shape`
//! drawn as one effect along its shape (`fx.Shaped`), its regions grown
//! out by half its border's width for one shape, a box broken into none
//! of it, a box's content cut off at its inner edge; `background-clip:
//! border-area` as a group whose mask is the border drawn opaque; none
//! of either for a css.library before 1.43. Boxes of set sizes.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const fx = @import("../page/fx.zig");
const vector = @import("sdk").vector;
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Rect = page_mod.Rect;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},

    fn init(laid: *Laid, html: []const u8, on: bool) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .border_shape = on,
            .border_area = on,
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

    /// The border box of the element `id`, in pixels.
    fn box(laid: *Laid, id: []const u8) !Rect {
        const r = laid.page.nodeBox(try laid.node(id)) orelse return error.NoBox;
        return .{ .x = @divFloor(r.x, unit), .y = @divFloor(r.y, unit), .width = @divFloor(r.width, unit), .height = @divFloor(r.height, unit) };
    }

    /// The shaped effects drawn for the element `id`, in order.
    fn shaped(laid: *Laid, id: []const u8, out: []fx.Shaped) !usize {
        const n = try laid.node(id);
        const effects = laid.page.fx.effects.items();
        var count: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .effect or item.box.node != n) continue;
            switch (effects[item.effect]) {
                .shaped => |s| {
                    if (count < out.len) out[count] = s;
                    count += 1;
                },
                else => {},
            }
        }
        return count;
    }

    /// How many groups the element `id` opens that lay down what they
    /// hold only where what is below them is (a mask's second half).
    fn sourceIn(laid: *Laid, id: []const u8) !usize {
        const n = try laid.node(id);
        const effects = laid.page.fx.effects.items();
        var count: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .group or item.box.node != n) continue;
            switch (effects[item.effect]) {
                .group => |g| if (g.blend == vector.BLEND_SOURCE_IN) {
                    count += 1;
                },
                else => {},
            }
        }
        return count;
    }
};

test "margin-trim: a float after the last child at its border edge; a fieldset's content not trimmed, a button's trimmed (1.73's review)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<div id=c style="display: flow-root; margin-trim: block; border: 3px solid"><div id=a style="height: 10px; margin-bottom: 20px"></div><div id=f style="float: left; width: 10px; height: 10px; margin-top: 10px"></div></div>
        \\<fieldset id=fs style="margin-trim: block; margin: 0; padding: 0; border: 0"><div id=g style="margin-top: 20px; height: 10px"></div></fieldset>
        \\<button id=bt style="display: block; margin-trim: block; margin: 0; padding: 0; border: 0"><div id=h style="margin-top: 20px; height: 10px"></div></button>
    , true);
    defer laid.deinit();
    // Chrome 159: c 0/36, a 3/10, f 23/10, fs 36/30, g 56/10, bt 66/10,
    // h 66/10.
    try testing.expectEqual(@as(i32, 3), (try laid.box("a")).y);
    try testing.expectEqual(@as(i32, 23), (try laid.box("f")).y);
    try testing.expectEqual(@as(i32, 36), (try laid.box("c")).height);
    try testing.expectEqual(@as(i32, 36), (try laid.box("fs")).y);
    try testing.expectEqual(@as(i32, 30), (try laid.box("fs")).height);
    try testing.expectEqual(@as(i32, 56), (try laid.box("g")).y);
    try testing.expectEqual(@as(i32, 66), (try laid.box("bt")).y);
    try testing.expectEqual(@as(i32, 66), (try laid.box("h")).y);
    try testing.expectEqual(@as(i32, 10), (try laid.box("bt")).height);
}

const shapes_page =
    \\<!DOCTYPE html><style>body { margin: 0 } div { width: 60px; height: 60px; border: 6px solid blue; background: lightblue }</style>
    \\<div id=one style="border-shape: circle(50%); box-shadow: 4px 4px 0 2px red; outline: 3px solid green"></div>
    \\<div id=two style="border-shape: circle(50%) border-box circle(40%) padding-box"></div>
    \\<div id=clip style="border-shape: polygon(50% 0%, 100% 100%, 0% 100%); overflow: hidden"><p style="margin: 0; height: 100px; background: red"></p></div>
    \\<div id=area style="border-color: transparent; background: linear-gradient(red, blue); background-clip: border-area"></div>
;

test "border-shape drawn along its shape, background-clip: border-area as a mask of the border (1.73's review)" {
    var laid: Laid = undefined;
    try laid.init(shapes_page, true);
    defer laid.deinit();
    const regions = laid.page.fx.regions.items();
    var got: [8]fx.Shaped = undefined;
    // One shape: its shadow (outside the outer edge), the background's
    // mask, its border stroked 6 px wide, its outline's band.
    const n = try laid.shaped("one", &got);
    try testing.expectEqual(@as(usize, 4), n);
    try testing.expectEqual(@as(f32, 2 + 3), regions[got[0].plus].extent);
    try testing.expect(got[0].outside < regions.len);
    try testing.expectEqual(@as(f32, 3), regions[got[0].outside].extent);
    try testing.expectEqual(@as(f32, 6), got[2].stroke);
    try testing.expectEqual(@as(u32, 0xFF0000FF), got[2].pen);
    try testing.expectEqual(@as(f32, 3 + 3), regions[got[3].plus].extent);
    try testing.expectEqual(@as(f32, 3), regions[got[3].minus].extent);
    // The circle laid on the box halfway into the border: 33 px round.
    const circle = regions[got[2].plus].shape;
    try testing.expect(circle.kind == .ellipse);
    try testing.expectApproxEqAbs(@as(f32, 33), circle.rx, 0.01);
    // Two shapes: the room between them filled in the border's colour.
    const m = try laid.shaped("two", &got);
    try testing.expectEqual(@as(usize, 2), m);
    try testing.expectEqual(@as(f32, 0), got[1].stroke);
    try testing.expect(got[1].minus < regions.len);
    try testing.expectApproxEqAbs(@as(f32, 36), regions[got[1].plus].shape.rx, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 30 * 0.8), regions[got[1].minus].shape.rx, 0.01);
    // border-area: a mask made of the border, transparent as it is.
    try testing.expect(try laid.sourceIn("area") >= 1);
}

test "border-shape and border-area: none before css.library 1.43 (1.73's review)" {
    var laid: Laid = undefined;
    try laid.init(shapes_page, false);
    defer laid.deinit();
    var got: [8]fx.Shaped = undefined;
    for ([_][]const u8{ "one", "two", "clip", "area" }) |id| {
        try testing.expectEqual(@as(usize, 0), try laid.shaped(id, &got));
    }
    try testing.expectEqual(@as(usize, 0), try laid.sourceIn("area"));
}

test "a convex polygon's inner edge: its sides moved in and met again (1.73's review)" {
    var store: fx.Store = .{};
    defer store.deinit(memory_mod.test_memory);
    const square = [_][2]f32{ .{ 0, 0 }, .{ 10, 0 }, .{ 10, 10 }, .{ 0, 10 } };
    for (square) |q| try store.points.append(memory_mod.test_memory, q);
    const r = fx.Region{ .shape = .{ .kind = .polygon, .points = .{ 0, 4 }, .bounds = .{ 0, 0, 10, 10 } }, .extent = -2 };
    const c = try fx.regionClip(memory_mod.test_memory, &store, r);
    const points = store.points.items()[c.points[0]..][0..c.points[1]];
    try testing.expectEqual(@as(usize, 4), points.len);
    try testing.expectApproxEqAbs(@as(f32, 2), points[0][0], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 2), points[0][1], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 8), points[2][0], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 8), points[2][1], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 6), c.bounds[2], 1e-4);
}
