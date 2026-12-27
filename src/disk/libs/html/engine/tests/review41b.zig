// SPDX-License-Identifier: MIT
//! Round 41's second review (html.library 1.79): what still read an SVG
//! shape's attributes takes the geometry its style computed (css.library
//! 1.49) - a `<clipPath>`'s shapes of an HTML box's `clip-path: url()`
//! and what an `offset-path: url()` moves along (`svg_clip.Shapes`), a
//! `<foreignObject>`'s `x` and `y` (`svg_space.place`) -, an ellipse's
//! radius it has not the other's, as Chrome 159 draws them.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const svg_clip = @import("../page/svg_clip.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Box = box_mod.Box;
const Node = tree.Node;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    pictures: page_tests.HostPictures = .{},

    fn init(laid: *Laid, text: []const u8, geometry: bool) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = laid.pictures.pictures(),
            .svg_geometry = geometry,
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) !*const Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// The outline its kept geometry gives the shape `id`, in a viewport
    /// of 100 by 100.
    fn outline(laid: *Laid, room: []u8, id: []const u8) ![]const u8 {
        const n = try laid.node(id);
        const shapes = &laid.page.svg_ids.shapes;
        const g = shapes.of(n) orelse return error.NotKept;
        return svg_clip.geometryText(room, mem.span(n.name.?), g, shapes, .{ 100, 100 }) orelse error.NoOutline;
    }
};

fn boxOf(b: *Box, node: *const Node) ?*Box {
    if (b.node == node and !b.flags.anonymous and b.pseudo == .none) return b;
    var at = b.first;
    while (at) |k| : (at = k.next) {
        if (boxOf(k, node)) |found| return found;
    }
    return null;
}

test "a clipPath's shapes as the page's sheet styles them (1.79): x and width of a rect, a path's d, a circle's r of the viewport's diagonal, kept for the clip" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>#r { x: 10px; width: 20px } #p { d: path("M 0 0 H 5 V 5 Z") } #c { r: 10% }</style>
        \\<div style="width: 100px; height: 100px; clip-path: url(#k)"></div>
        \\<svg width=0 height=0><clipPath id=k><rect id=r x=50 y=2 width=5 height=6 /><path id=p d="M 9 9 h 1 v 1 z" /><circle id=c cx=50 cy=50 r=3 /></clipPath></svg>
    , true);
    defer laid.deinit();
    var room: [512]u8 = undefined;
    try testing.expectEqualStrings("M 10 2 H 30 V 8 H 10 Z", try laid.outline(&room, "r"));
    try testing.expectEqualStrings("M 0 0 H 5 V 5 Z", try laid.outline(&room, "p"));
    try testing.expectEqualStrings("M 60 50 A 10 10 0 1 1 40 50 A 10 10 0 1 1 60 50 Z", try laid.outline(&room, "c"));
}

test "an ellipse's or a rect's radius it has not is the other's (1.79), both auto none, as Chrome 159 draws them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html>
        \\<svg width=0 height=0><clipPath id=k><ellipse id=e cx=10 cy=10 rx=4 /><rect id=r width=10 height=10 ry=2 /><rect id=s width=10 height=10 /></clipPath></svg>
    , true);
    defer laid.deinit();
    var room: [512]u8 = undefined;
    try testing.expectEqualStrings("M 14 10 A 4 4 0 1 1 6 10 A 4 4 0 1 1 14 10 Z", try laid.outline(&room, "e"));
    try testing.expect(mem.indexOf(u8, try laid.outline(&room, "r"), "A 2 2 ") != null);
    try testing.expectEqualStrings("M 0 0 H 10 V 10 H 0 Z", try laid.outline(&room, "s"));
}

test "a shape neither in a clipPath nor with an id is not kept; none at all without the geometry properties (1.79)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><svg width=10 height=10><rect id=a width=5 height=5 /><rect width=5 height=5 /></svg>
    , false);
    defer laid.deinit();
    try testing.expect(laid.page.svg_ids.shapes.of(try laid.node("a")) == null);
    try testing.expectEqual(@as(usize, 0), laid.page.svg_ids.shapes.map.count);
}

test "a foreignObject's x and y from the page's sheet (1.79), over its attributes, as Chrome 159 places it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #f { x: 30px }</style>
        \\<svg width=200 height=200><foreignObject id=f x=5 y=7 width=50 height=50><div>a</div></foreignObject></svg>
    , true);
    defer laid.deinit();
    const root = laid.page.root orelse return error.NoRoot;
    const fo = boxOf(root, try laid.node("f")) orelse return error.NoBox;
    const m = (fo.foreign orelse return error.NotForeign).matrix;
    try testing.expectApproxEqAbs(@as(f32, 30), m.e, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 7), m.f, 0.01);
}

test "a foreignObject's x and y its attributes' without the geometry properties (an older css.library)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #f { x: 30px }</style>
        \\<svg width=200 height=200><foreignObject id=f x=5 y=7 width=50 height=50><div>a</div></foreignObject></svg>
    , false);
    defer laid.deinit();
    const root = laid.page.root orelse return error.NoRoot;
    const fo = boxOf(root, try laid.node("f")) orelse return error.NoBox;
    const m = (fo.foreign orelse return error.NotForeign).matrix;
    try testing.expectApproxEqAbs(@as(f32, 5), m.e, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 7), m.f, 0.01);
}
