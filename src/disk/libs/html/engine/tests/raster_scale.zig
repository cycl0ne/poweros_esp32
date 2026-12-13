// SPDX-License-Identifier: MIT
//! The scale a transformed box is drawn at (html.library 1.62): its
//! layer drawn as large as its transform makes it on the page, not at
//! the page's pixel and scaled up as it is laid down (`fx.rasterOf`,
//! `paint.rasterScales`) - Chrome 159 draws a box that is not composited
//! through its transform, a scaled text as sharp as one of that size.
//! A transform that scales alike both ways is drawn as large as it
//! makes the box, larger or smaller; one that scales more one way than
//! the other at the smaller, at least the page's pixel; nested ones
//! multiply. A plane seen with depth as large everywhere is drawn as
//! the 2D transform it is seen through, one seen larger nearer the eye
//! at the page's; what reads what is under it, or is a box of a 3D
//! rendering context, at the page's too, and so is all it is in. Where a layer drawn at a scale lands (`fx.planOf`), and the
//! parts of pixels an edge between them covers (`fx.strips`).

const std = @import("std");
const testing = std.testing;
const vector = @import("sdk").vector;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const paint = @import("../page/paint.zig");
const fx = @import("../page/fx.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

fn group(m: ?vector.Matrix) fx.Group {
    return .{ .matrix = m };
}

test "a transform's raster scale: what it scales by alike both ways, else the smaller of its columns but at least the page's pixel; at most 16; a turn scales by none; nested ones multiply" {
    const near = 1e-4;
    try testing.expectApproxEqAbs(@as(f32, 1.6), fx.rasterOf(1, group(vector.Matrix.scale(1.6, 1.6))), near);
    try testing.expectApproxEqAbs(@as(f32, 3), fx.rasterOf(1, group(vector.Matrix.scale(3, 3))), near);
    // rotate(20deg) scale(2): as large as scale(2).
    try testing.expectApproxEqAbs(@as(f32, 2), fx.rasterOf(1, group(vector.Matrix.rotate(20).then(vector.Matrix.scale(2, 2)))), near);
    // A turn alone, a move alone: the page's.
    try testing.expectEqual(@as(f32, 1), fx.rasterOf(1, group(vector.Matrix.rotate(33))));
    try testing.expectEqual(@as(f32, 1), fx.rasterOf(1, group(vector.Matrix.translate(10.5, 3))));
    // scale(2, 1), a skew, rotateX(45deg) flattened: no larger.
    try testing.expectEqual(@as(f32, 1), fx.rasterOf(1, group(vector.Matrix.scale(2, 1))));
    try testing.expectEqual(@as(f32, 1), fx.rasterOf(1, group(.{ .c = 1 })));
    try testing.expectEqual(@as(f32, 1), fx.rasterOf(1, group(vector.Matrix.scale(1, 0.7071))));
    // scale(3, 2): at 2.
    try testing.expectApproxEqAbs(@as(f32, 2), fx.rasterOf(1, group(vector.Matrix.scale(3, 2))), near);
    // Smaller alike both ways: as small; else at the page's pixel, made
    // smaller as it is laid.
    try testing.expectApproxEqAbs(@as(f32, 0.3), fx.rasterOf(1, group(vector.Matrix.scale(0.3, 0.3))), near);
    try testing.expectEqual(@as(f32, 1), fx.rasterOf(1, group(vector.Matrix.scale(0.3, 0.5))));
    try testing.expectEqual(fx.least_raster, fx.rasterOf(1, group(vector.Matrix.scale(0.001, 0.001))));
    // In one drawn at 2: scale(1.5) is 3, scale(0.25) a half; in one
    // drawn at a half, scale(4) is 2.
    try testing.expectApproxEqAbs(@as(f32, 3), fx.rasterOf(2, group(vector.Matrix.scale(1.5, 1.5))), near);
    try testing.expectApproxEqAbs(@as(f32, 0.5), fx.rasterOf(2, group(vector.Matrix.scale(0.25, 0.25))), near);
    try testing.expectApproxEqAbs(@as(f32, 2), fx.rasterOf(0.5, group(vector.Matrix.scale(4, 4))), near);
    // No transform: what it is in is drawn at.
    try testing.expectEqual(@as(f32, 2), fx.rasterOf(2, group(null)));
    try testing.expectEqual(fx.most_raster, fx.rasterOf(1, group(vector.Matrix.scale(40, 40))));
    // One that flattens the plane: the page's.
    try testing.expectEqual(@as(f32, 1), fx.rasterOf(1, group(vector.Matrix.scale(0, 3))));
}

test "a plane seen with depth as large everywhere is drawn as the 2D transform it is seen through; one seen larger nearer the eye at the page's" {
    // perspective(1000px) translateZ(500px): W a half everywhere, twice
    // as large.
    var g = fx.Group{ .seen = .{ .m = .{ 1, 0, 0, 0, 1, 0, 0, 0, 0.5 } } };
    try testing.expectEqual(@as(f32, 2), fx.rasterOf(1, g));
    // Turned towards the eye: W changes across it.
    g.seen = .{ .m = .{ 0.64, 0, 0, 0, 1, 0, -0.0026, 0, 1 } };
    try testing.expectEqual(@as(f32, 1), fx.rasterOf(1, g));
    var store: fx.Store = .{};
    try testing.expect(!fx.scalesWithin(&store, g));
    g.seen = .{ .m = .{ 1, 0, 0, 0, 1, 0, 0, 0, 0.5 } };
    try testing.expect(fx.scalesWithin(&store, g));
}

test "a layer drawn at a scale: as many pixels as its transform makes of the group's, what lands a fraction along drawn there" {
    // scale(1.6) moved 10.25 pixels across, 7 down: its pixels 0..100
    // by 0..50 at 1.6, a quarter along across, none down.
    var g = group(vector.Matrix.translate(10.25, 7).then(vector.Matrix.scale(1.6, 1.6)));
    var plan = fx.planOf(g, 1.6, .{ 0, 0, 100, 50 }, false);
    try testing.expectApproxEqAbs(@as(f32, 0.25), plan.phase[0], 1e-6);
    try testing.expectEqual(@as(f32, 0), plan.phase[1]);
    try testing.expectEqual(fx.Span{ 0, 0, 161, 80 }, plan.span);
    try testing.expect(plan.zoomed());
    try testing.expectEqual(@as(u64, 161 * 80), plan.pixels());
    // Its pen (0, 0) a quarter pixel of the layer before the group's
    // corner.
    try testing.expectApproxEqAbs(@as(f32, -0.25 / 1.6), plan.at()[0], 1e-6);
    // Turned: on whole pixels, as before.
    g = group(vector.Matrix.translate(10.25, 7).then(vector.Matrix.rotate(20)).then(vector.Matrix.scale(2, 2)));
    plan = fx.planOf(g, 2, .{ 0, 0, 100, 50 }, false);
    try testing.expectEqual([2]f32{ 0, 0 }, plan.phase);
    try testing.expectEqual(fx.Span{ 0, 0, 200, 100 }, plan.span);
    // At the page's scale and on whole pixels: as before 1.62.
    plan = fx.planOf(group(vector.Matrix.translate(4, 5)), 1, .{ 0, 0, 100, 50 }, false);
    try testing.expect(!plan.zoomed());
    try testing.expectEqual(fx.Span{ 0, 0, 100, 50 }, plan.span);
}

test "an edge between pixels covers the parts of them it holds" {
    var out: [3]fx.Strip = undefined;
    // 1.6 to 4.8: six tenths of pixel 1... four tenths of it, 2 and 3
    // whole, eight tenths of 4.
    var n = fx.strips(1.6, 4.8, &out);
    try testing.expectEqual(@as(usize, 3), n);
    try testing.expectEqual(@as(i32, 1), out[0].from);
    try testing.expectApproxEqAbs(@as(f32, 0.4), out[0].cover, 1e-5);
    try testing.expectEqual(@as(i32, 2), out[1].from);
    try testing.expectEqual(@as(i32, 4), out[1].to);
    try testing.expectEqual(@as(f32, 1), out[1].cover);
    try testing.expectEqual(@as(i32, 4), out[2].from);
    try testing.expectApproxEqAbs(@as(f32, 0.8), out[2].cover, 1e-5);
    // Whole pixels: one strip, all of them.
    n = fx.strips(2, 5, &out);
    try testing.expectEqual(@as(usize, 1), n);
    try testing.expectEqual(fx.Strip{ .from = 2, .to = 5, .cover = 1 }, out[0]);
    // Within one pixel: as much of it as it holds.
    n = fx.strips(3.25, 3.75, &out);
    try testing.expectEqual(@as(usize, 1), n);
    try testing.expectEqual(@as(i32, 3), out[0].from);
    try testing.expectApproxEqAbs(@as(f32, 0.5), out[0].cover, 1e-5);
}

/// Every font scales; told of none.
const AllScale = struct {
    pub fn scalable(_: AllScale, _: *const paint.Item) bool {
        return true;
    }
    pub fn need(_: AllScale, _: *const paint.Item, _: f32) bool {
        return true;
    }
};

/// Every font scales, but none can be made 3 times as large.
const NoneAt3 = struct {
    pub fn scalable(_: NoneAt3, _: *const paint.Item) bool {
        return true;
    }
    pub fn need(_: NoneAt3, _: *const paint.Item, zoom: f32) bool {
        return @abs(zoom - 3) > 1e-3;
    }
};

/// The raster scale of each group a page paints, in the list's order; 0
/// for one drawn at no scale of its own.
fn rastersOf(html: []const u8, out: []f32) !usize {
    return rastersWith(html, out, AllScale{});
}

fn rastersWith(html: []const u8, out: []f32, faces: anytype) !usize {
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    const items = page.display.items();
    paint.rasterScales(items, &page.fx, faces);
    var n: usize = 0;
    for (items) |item| if (item.kind == .group) {
        const g = page.fx.effects.items()[item.effect].group;
        if (g.matrix == null and g.seen == null) continue;
        if (n == out.len) break;
        out[n] = if (g.fixed) 0 else g.raster;
        n += 1;
    };
    return n;
}

test "a page's transformed boxes: each at its scale, nested ones multiplied; one that reads what is under it at the page's, and all it is in" {
    var r: [8]f32 = undefined;
    var n = try rastersOf(
        \\<!DOCTYPE html><body style="margin:0">
        \\<div style="transform:scale(1.6);width:50px;height:20px">a</div>
        \\<div style="transform:rotate(20deg) scale(2);width:50px;height:20px">b</div>
        \\<div style="transform:scale(2,1);width:50px;height:20px">c</div>
        \\<div style="transform:scale(2);width:80px;height:40px"><div style="transform:scale(1.5);width:20px;height:10px">d</div></div>
    , &r);
    try testing.expectEqual(@as(usize, 5), n);
    try testing.expectApproxEqAbs(@as(f32, 1.6), r[0], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 2), r[1], 1e-4);
    try testing.expectEqual(@as(f32, 1), r[2]);
    try testing.expectApproxEqAbs(@as(f32, 2), r[3], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 3), r[4], 1e-4);
    // backdrop-filter in a scaled box: both at the page's, kept there.
    n = try rastersOf(
        \\<!DOCTYPE html><body style="margin:0">
        \\<div style="transform:scale(2);width:80px;height:40px"><div style="transform:scale(1.5);backdrop-filter:blur(2px);width:20px;height:10px">d</div></div>
    , &r);
    try testing.expectEqual(@as(usize, 2), n);
    try testing.expectEqual(@as(f32, 0), r[0]);
    try testing.expectEqual(@as(f32, 0), r[1]);
}

test "a text whose font cannot be made at its scale: the groups it is in drawn at the page's, the others at theirs" {
    var r: [8]f32 = undefined;
    const n = try rastersWith(
        \\<!DOCTYPE html><body style="margin:0">
        \\<div style="transform:scale(1.6);width:50px;height:20px">a</div>
        \\<div style="transform:scale(2);width:80px;height:40px"><div style="transform:scale(1.5);width:20px;height:10px">d</div></div>
        \\<div style="transform:scale(3);width:50px;height:20px">e</div>
    , &r, NoneAt3{});
    try testing.expectEqual(@as(usize, 4), n);
    try testing.expectApproxEqAbs(@as(f32, 1.6), r[0], 1e-4);
    try testing.expectEqual(@as(f32, 0), r[1]);
    try testing.expectEqual(@as(f32, 0), r[2]);
    try testing.expectEqual(@as(f32, 0), r[3]);
}
