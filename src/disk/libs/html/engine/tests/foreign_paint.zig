// SPDX-License-Identifier: MIT
//! Where what a transform moves is found and drawn (html.library 1.59),
//! as Chrome 158 has it: a box turned, scaled, moved, seen through a
//! perspective - and what is in it, positioned or turned again - found
//! at a point where it is drawn, not where it is laid out, a point
//! inside the box round it but outside its turned corners on what is
//! under it; its place (`getBoundingClientRect`, `NodeBox`) the box
//! round its turned corners. Then SVG's `<foreignObject>` (row 22):
//! hit, placed and painted through its `<svg>` - its matrix, its
//! clips, its place in SVG's order - and a page whose root is an
//! `<svg>` laid on no ground. Each number Chrome's (row22/chrome and
//! row22/C/chrome, `c1.mjs`).

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const paint = @import("../page/paint.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// A page of `html` laid out in a viewport `width` by `height`, with
/// what makes its pictures - an inline `<svg>`'s drawn 40 by 20.
const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    pictures: page_tests.HostPictures = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8, width: u32, height: u32) !void {
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = l.pictures.pictures(),
        });
        errdefer l.page.destroy();
        try l.page.layOut(width, height);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
    }

    fn node(l: *const Laid, id: []const u8) *const Node {
        return tree.findId(l.doc.public.node, id).?;
    }

    /// What Chrome's `elementFromPoint` names at (`x`, `y`): the
    /// element's `id`, or its tag where it has none.
    fn hitName(l: *Laid, x: f32, y: f32) []const u8 {
        const hit = l.page.hit(@intFromFloat(@round(x * unit)), @intFromFloat(@round(y * unit))) orelse return "none";
        return named(hit.node);
    }
};

fn named(found: ?*const Node) []const u8 {
    const n = found orelse return "none";
    if (tree.attributeValue(n, "id")) |id| return id;
    return tree.nameOf(n);
}

/// Whether a rectangle in 64ths is Chrome's `x,y,w,h` in pixels, to a
/// 50th of a pixel - Chrome's numbers given to a hundredth.
fn near(r: ?page_mod.Rect, want: [4]f32) bool {
    const got = r orelse return false;
    const have = [4]i32{ got.x, got.y, got.width, got.height };
    for (have, want) |h, w| {
        if (@abs(@as(f32, @floatFromInt(h)) / unit - w) > 0.03) return false;
    }
    return true;
}

fn printRect(name: []const u8, r: ?page_mod.Rect, want: [4]f32) void {
    if (r) |g| {
        std.debug.print("{s}: {d:.2},{d:.2},{d:.2},{d:.2}, Chrome {d:.2},{d:.2},{d:.2},{d:.2}\n", .{
            name,    @as(f32, @floatFromInt(g.x)) / unit, @as(f32, @floatFromInt(g.y)) / unit, @as(f32, @floatFromInt(g.width)) / unit, @as(f32, @floatFromInt(g.height)) / unit,
            want[0], want[1],                             want[2],                             want[3],
        });
    } else std.debug.print("{s}: no box, Chrome {d:.2},{d:.2},{d:.2},{d:.2}\n", .{ name, want[0], want[1], want[2], want[3] });
}

const Place = struct { id: []const u8, rect: [4]f32 };
const Point = struct { x: f32, y: f32, found: []const u8 };

const transforms_html =
    \\<!DOCTYPE html><html><head><meta charset="utf-8"><style>body{margin:0;font:16px/normal serif} div{box-sizing:border-box} .a{position:absolute}</style></head><body>
    \\<div id=r class=a style="left:50px;top:50px;width:100px;height:50px;background:rgb(0,0,255);transform:rotate(30deg)"><span id=rs>Txt</span></div>
    \\<div id=s class=a style="left:300px;top:50px;width:100px;height:50px;background:rgb(0,128,0);transform:scale(2)"><div id=sc style="width:20px;height:10px;background:red"></div></div>
    \\<div id=t class=a style="left:50px;top:200px;width:100px;height:50px;background:rgb(255,0,0);translate:100px 20px;rotate:90deg"></div>
    \\<div id=p class=a style="left:400px;top:250px;width:200px;height:100px;background:rgb(200,200,200);transform:rotate(45deg)"><div id=pc style="margin:20px;width:60px;height:30px;background:rgb(0,0,0);transform:scale(0.5)"></div><div id=pa class=a style="left:150px;top:10px;width:40px;height:40px;background:rgb(255,255,0)"></div></div>
    \\<div id=f class=a style="left:10.5px;top:400.25px;width:100px;height:50px;background:rgb(0,255,255);transform:rotate(30deg)"></div>
    \\<div id=y class=a style="left:250px;top:420px;width:100px;height:100px;background:rgb(255,0,255);transform:perspective(400px) rotateY(45deg)"></div>
    \\<div id=o class=a style="left:600px;top:450px;width:100px;height:60px;background:rgb(128,0,0);transform:rotate(-20deg);transform-origin:0 0"></div>
;

test "a box a CSS transform moves found where it is drawn, as Chrome 158 finds it: turned, scaled, moved and turned by `translate` and `rotate`, turned about its corner, seen through a perspective; what is in it - a block scaled again, a box positioned - with it; a point inside the box round it but outside its turned corners, or where it was laid out, on what is under it; and its place the box round its turned corners (getBoundingClientRect)" {
    var l: Laid = .{};
    try l.init(transforms_html, 800, 600);
    defer l.deinit();

    const places = [_]Place{
        .{ .id = "r", .rect = .{ 44.2, 28.35, 111.6, 93.3 } },
        .{ .id = "s", .rect = .{ 250, 25, 200, 100 } },
        .{ .id = "sc", .rect = .{ 250, 25, 40, 20 } },
        .{ .id = "t", .rect = .{ 175, 195, 50, 100 } },
        .{ .id = "p", .rect = .{ 393.93, 193.93, 212.13, 212.13 } },
        .{ .id = "pc", .rect = .{ 459.34, 238.13, 31.82, 31.82 } },
        .{ .id = "pa", .rect = .{ 535.36, 307.07, 56.57, 56.57 } },
        .{ .id = "f", .rect = .{ 4.7, 378.6, 111.6, 93.3 } },
        .{ .id = "y", .rect = .{ 261.22, 415.15, 71.27, 109.7 } },
        .{ .id = "o", .rect = .{ 600, 415.8, 114.49, 90.58 } },
    };
    var wrong: usize = 0;
    for (places) |want| {
        const r = l.page.nodeSeenBox(l.node(want.id));
        if (!near(r, want.rect)) {
            printRect(want.id, r, want.rect);
            wrong += 1;
        }
    }
    // Laid out, no transform moves it: where `r` stands.
    const laid = l.page.nodeBox(l.node("r")).?;
    try testing.expectEqual(page_mod.Rect{ .x = 50 * unit, .y = 50 * unit, .width = 100 * unit, .height = 50 * unit }, laid);

    const points = [_]Point{
        .{ .x = 100, .y = 75, .found = "r" },
        .{ .x = 52, .y = 52, .found = "html" },
        .{ .x = 57, .y = 40, .found = "html" },
        .{ .x = 140, .y = 112, .found = "html" },
        .{ .x = 260, .y = 35, .found = "sc" },
        .{ .x = 305, .y = 55, .found = "s" },
        .{ .x = 255, .y = 30, .found = "sc" },
        .{ .x = 200, .y = 245, .found = "t" },
        .{ .x = 60, .y = 210, .found = "html" },
        .{ .x = 500, .y = 300, .found = "p" },
        .{ .x = 475, .y = 254, .found = "pc" },
        .{ .x = 425, .y = 300, .found = "html" },
        .{ .x = 563, .y = 335, .found = "pa" },
        .{ .x = 570, .y = 280, .found = "html" },
        .{ .x = 405, .y = 255, .found = "p" },
        .{ .x = 60, .y = 425, .found = "f" },
        .{ .x = 262, .y = 470, .found = "y" },
        .{ .x = 335, .y = 470, .found = "html" },
        .{ .x = 300, .y = 470, .found = "y" },
        .{ .x = 603, .y = 452, .found = "o" },
        .{ .x = 690, .y = 420, .found = "o" },
        .{ .x = 690, .y = 500, .found = "html" },
    };
    for (points) |pt| {
        const got = l.hitName(pt.x, pt.y);
        if (!std.mem.eql(u8, got, pt.found)) {
            std.debug.print("at {d},{d}: {s}, Chrome {s}\n", .{ pt.x, pt.y, got, pt.found });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

/// Whether a page's display list fills a rectangle of its root box:
/// the ground the page is laid on.
fn laysGround(page: *page_mod.Page) bool {
    for (page.display.items()) |item| {
        if (item.kind == .rect and item.box.parent == null and item.width > 0 and item.height > 0) return true;
    }
    return false;
}

test "a page whose root element is SVG's <svg> - a file svg.datatype hands over (since 1.59) - laid on no ground, what is behind it showing through; an HTML page, an XHTML one, on the system's" {
    const pages = [_]struct { []const u8, bool, bool }{
        .{ "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"50\"><rect width=\"40\" height=\"20\" fill=\"blue\"/></svg>", true, false },
        .{ "<!DOCTYPE html><html><body><p>Text</p></body></html>", false, true },
        .{ "<html xmlns=\"http://www.w3.org/1999/xhtml\"><body><p>Text</p></body></html>", true, true },
    };
    for (pages) |pg| {
        var styler: page_tests.HostStyler = .{};
        var fixed: seam.Fixed = .{};
        var pictures: page_tests.HostPictures = .{};
        const doc = (try parse.parse(memory_mod.test_memory, pg[0], .{ .xml = pg[1] })).doc;
        defer doc.destroy();
        const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
            .styler = styler.styler(),
            .fonts = fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = pictures.pictures(),
        });
        defer page.destroy();
        try page.layOut(200, 100);
        try testing.expectEqual(pg[2], laysGround(page));
    }
}

const head = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><style>body{margin:0;font:16px/normal serif}</style></head><body>";

/// How many of `points` of `html`, laid out 800 by 600, are not
/// Chrome's: each printed. An SVG graphic Chrome finds is its `<svg>`
/// here - what a picture draws is not found apart.
fn wrongHits(html: []const u8, points: []const Point) !usize {
    var l: Laid = .{};
    try l.init(html, 800, 600);
    defer l.deinit();
    var wrong: usize = 0;
    for (points) |pt| {
        const got = l.hitName(pt.x, pt.y);
        if (!std.mem.eql(u8, got, pt.found)) {
            std.debug.print("at {d},{d}: {s}, Chrome {s}\n", .{ pt.x, pt.y, got, pt.found });
            wrong += 1;
        }
    }
    return wrong;
}

test "a <foreignObject>'s content found where it is drawn, as Chrome 158 finds it (row22 rule 25): a box in it; the foreignObject's empty area the foreignObject; below it what is under it; a box spilled out of one whose overflow is visible; not what one whose overflow is hidden cuts off; through a turning group, a point inside the box round its turned corners but outside them on the svg; through a viewBox's scale" {
    var wrong: usize = 0;
    // 13a-hit: rect#bgr is found as the svg.
    wrong += try wrongHits(head ++
        \\<svg id=s width=300 height=200 style="display:block"><rect id=bgr x=0 y=0 width=300 height=200 fill="rgb(240,240,240)"/><foreignObject id=fo x=20 y=30 width=100 height=50 style="overflow:visible"><div id=d style="height:20px;background:rgb(0,0,255)">Text</div><div id=out style="position:relative;left:120px;width:30px;height:20px;background:rgb(0,128,0)"></div></foreignObject><foreignObject id=fo2 x=20 y=120 width=100 height=50><div id=d2 style="width:200px;height:20px;background:rgb(0,0,255)"></div></foreignObject></svg>
    , &.{
        .{ .x = 30, .y = 35, .found = "d" },
        .{ .x = 60, .y = 70, .found = "fo" },
        .{ .x = 60, .y = 79, .found = "fo" },
        .{ .x = 60, .y = 81, .found = "s" },
        .{ .x = 150, .y = 60, .found = "out" },
        .{ .x = 150, .y = 125, .found = "s" },
        .{ .x = 50, .y = 125, .found = "d2" },
        .{ .x = 200, .y = 150, .found = "s" },
    });
    // 13c-rot.
    wrong += try wrongHits(head ++
        \\<svg id=s width=400 height=300 style="display:block"><g transform="translate(100,20) rotate(30)"><foreignObject id=fo x=0 y=0 width=100 height=50><div id=d style="height:50px;background:rgb(0,0,255)"></div></foreignObject></g></svg>
    , &.{
        .{ .x = 130.8, .y = 66.65, .found = "d" },
        .{ .x = 195, .y = 25, .found = "s" },
        .{ .x = 101, .y = 23, .found = "d" },
    });
    // 13d-vb.
    wrong += try wrongHits(head ++
        \\<svg id=s width=400 height=200 viewBox="0 0 200 100" style="display:block"><foreignObject id=fo x=10 y=10 width=100 height=50><div id=d style="height:10px;width:50px;background:rgb(0,0,255)"></div></foreignObject></svg>
    , &.{
        .{ .x = 110, .y = 30, .found = "d" },
        .{ .x = 150, .y = 30, .found = "fo" },
        .{ .x = 30, .y = 50, .found = "fo" },
        .{ .x = 230, .y = 30, .found = "s" },
    });
    try testing.expectEqual(@as(usize, 0), wrong);
}

/// The place in a page's display list of the first rectangle of
/// `colour` filled (0xAARRGGBB); null for none.
fn rectAt(page: *page_mod.Page, colour: u32) ?usize {
    for (page.display.items(), 0..) |item, i| {
        if (item.kind == .rect and item.colour == colour) return i;
    }
    return null;
}

/// The places in a page's display list of the pictures its `<svg>`
/// draws - the stretches of its graphics -, in order.
fn slicesOf(page: *page_mod.Page, at: *[4]usize) []usize {
    var n: usize = 0;
    for (page.display.items(), 0..) |item, i| {
        if (item.kind != .picture or n == at.len) continue;
        const node = item.box.node orelse continue;
        if (!tree.isNamed(node, tree.NS_SVG, "svg")) continue;
        at[n] = i;
        n += 1;
    }
    return at[0..n];
}

test "a <foreignObject> painted where SVG's order has it, as one, as Chrome 158 paints it (row22 rule 20): between the graphics before it and those after it - a red rect under it, a green one over it -; what is in it with it whatever its z-index, a z-index: -1 box over the graphics before it, a z-index: 10 one under those after it; where it holds nothing, the svg's found" {
    var l: Laid = .{};
    // 09b-z.
    try l.init(head ++
        \\<svg id=s width=300 height=200 style="display:block"><rect x=0 y=0 width=100 height=100 fill="rgb(255,0,0)"/><foreignObject id=fo x=50 y=0 width=100 height=100 ><div id=lo style="position:relative;z-index:-1;width:100px;height:40px;background:rgb(255,255,0)"></div><div id=hi style="position:relative;z-index:10;width:100px;height:40px;background:rgb(0,0,255)"></div></foreignObject><rect x=100 y=0 width=100 height=100 fill="rgb(0,128,0)"/></svg>
    , 800, 600);
    defer l.deinit();
    var at: [4]usize = undefined;
    const slices = slicesOf(l.page, &at);
    try testing.expectEqual(@as(usize, 2), slices.len);
    const lo = rectAt(l.page, 0xFFFFFF00).?;
    const hi = rectAt(l.page, 0xFF0000FF).?;
    try testing.expect(slices[0] < lo and lo < hi and hi < slices[1]);
    // Where they are: the foreignObject at 50, 0 of the svg.
    const items = l.page.display.items();
    try testing.expectEqual(@as(i32, 50 * unit), items[lo].x);
    try testing.expectEqual(@as(i32, 0), items[lo].y);
    try testing.expectEqual(@as(i32, 40 * unit), items[hi].y);
    var wrong: usize = 0;
    for ([_]Point{
        .{ .x = 75, .y = 20, .found = "lo" },
        .{ .x = 75, .y = 60, .found = "hi" },
        .{ .x = 75, .y = 90, .found = "fo" },
        .{ .x = 25, .y = 50, .found = "s" },
    }) |pt| {
        const got = l.hitName(pt.x, pt.y);
        if (!std.mem.eql(u8, got, pt.found)) {
            std.debug.print("at {d},{d}: {s}, Chrome {s}\n", .{ pt.x, pt.y, got, pt.found });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "an SVG group that is less opaque around a <foreignObject> - <g opacity=.5> - a group of what the foreignObject draws, as Chrome 158 paints it (row22 rule 21: 126,126,255 over white); the foreignObject's own opacity its own group" {
    var l: Laid = .{};
    try l.init(head ++
        \\<svg id=s width=300 height=200 style="display:block"><g opacity="0.5"><foreignObject x=0 y=0 width=100 height=100><div style="width:100px;height:100px;background:rgb(0,0,255)"></div></foreignObject></g><foreignObject x=150 y=0 width=100 height=100 opacity="0.5"><div style="width:100px;height:100px;background:rgb(0,0,255)"></div></foreignObject></svg>
    , 800, 600);
    defer l.deinit();
    const items = l.page.display.items();
    // The blue rects, each in a group half opaque.
    var found: usize = 0;
    var depth: usize = 0;
    var opacity: [8]f32 = undefined;
    for (items) |item| switch (item.kind) {
        .group => {
            opacity[depth] = switch (l.page.fx.effects.items()[item.effect]) {
                .group => |g| g.opacity,
                else => 1,
            };
            depth += 1;
        },
        .ungroup => depth -= 1,
        .rect => if (item.colour == 0xFF0000FF) {
            var o: f32 = 1;
            for (opacity[0..depth]) |each| o *= each;
            try testing.expectApproxEqAbs(@as(f32, 0.5), o, 0.001);
            found += 1;
        },
        else => {},
    };
    try testing.expectEqual(@as(usize, 2), found);
    try testing.expectEqual(@as(usize, 0), depth);
}

const div_txt = "<div id=d style=\"width:100px;height:50px;background:rgb(0,0,255)\"><span id=t style=\"color:#fff\">Txt</span></div>";

/// A page of row22/chrome's `04-*` and where Chrome 158 has its
/// foreignObject `fo` and its div `d` (getBoundingClientRect).
const Turned = struct { html: []const u8, fo: [4]f32, d: [4]f32 };

const turned_pages = [_]Turned{
    // 04-a_gRotate.
    .{ .html = "<svg id=s width=400 height=300 style=\"display:block\"><g transform=\"translate(50,20) rotate(30)\"><foreignObject id=fo x=0 y=0 width=100 height=50>" ++ div_txt ++ "</foreignObject></g></svg>", .fo = .{ 25, 20, 111.6, 93.3 }, .d = .{ 25, 20, 111.6, 93.3 } },
    // 04-a_gRotateXY.
    .{ .html = "<svg id=s width=400 height=300 style=\"display:block\"><g transform=\"translate(50,20) rotate(30)\"><foreignObject id=fo x=20 y=10 width=100 height=50>" ++ div_txt ++ "</foreignObject></g></svg>", .fo = .{ 37.32, 38.66, 111.6, 93.3 }, .d = .{ 37.32, 38.66, 111.6, 93.3 } },
    // 04-b_attrOnFo.
    .{ .html = "<svg id=s width=400 height=300 style=\"display:block\"><foreignObject id=fo x=10 y=10 width=100 height=50 transform=\"translate(30,10) scale(1.5)\">" ++ div_txt ++ "</foreignObject></svg>", .fo = .{ 45, 25, 150, 75 }, .d = .{ 45, 25, 150, 75 } },
    // 04-c_cssOnFo.
    .{ .html = "<svg id=s width=400 height=300 style=\"display:block\"><foreignObject id=fo x=50 y=50 width=100 height=50 style=\"transform:rotate(30deg)\">" ++ div_txt ++ "</foreignObject></svg>", .fo = .{ -6.7, 68.3, 111.6, 93.3 }, .d = .{ -6.7, 68.3, 111.6, 93.3 } },
    // 04-c_cssOnFoFill.
    .{ .html = "<svg id=s width=400 height=300 style=\"display:block\"><foreignObject id=fo x=50 y=50 width=100 height=50 style=\"transform:rotate(30deg);transform-box:fill-box;transform-origin:center\">" ++ div_txt ++ "</foreignObject></svg>", .fo = .{ 44.2, 28.35, 111.6, 93.3 }, .d = .{ 44.2, 28.35, 111.6, 93.3 } },
    // 04-d_cssInside: a box in it turned by CSS, about its own middle.
    .{ .html = "<svg id=s width=400 height=300 style=\"display:block\"><foreignObject id=fo x=50 y=50 width=200 height=150><div id=d style=\"margin:20px;width:100px;height:50px;background:rgb(0,0,255);transform:rotate(45deg)\"><span id=t>Txt</span></div></foreignObject></svg>", .fo = .{ 50, 50, 200, 150 }, .d = .{ 66.97, 41.97, 106.07, 106.07 } },
    // 04-e_nestedSvgVB.
    .{ .html = "<svg id=s width=400 height=300 style=\"display:block\"><svg id=n x=40 y=50 width=200 height=100 viewBox=\"0 0 100 50\"><foreignObject id=fo x=10 y=10 width=100 height=50>" ++ div_txt ++ "</foreignObject></svg></svg>", .fo = .{ 60, 70, 200, 100 }, .d = .{ 60, 70, 200, 100 } },
    // 04-g_skew.
    .{ .html = "<svg id=s width=400 height=300 style=\"display:block\"><g transform=\"skewX(30)\"><foreignObject id=fo x=0 y=0 width=100 height=50>" ++ div_txt ++ "</foreignObject></g></svg>", .fo = .{ 0, 0, 128.87, 50 }, .d = .{ 0, 0, 128.87, 50 } },
    // 04-f_svgCssTransform: the svg's own CSS transform.
    .{ .html = "<svg id=s width=400 height=300 style=\"display:block;transform:translate(20px,10px)\"><foreignObject id=fo x=10 y=10 width=100 height=50>" ++ div_txt ++ "</foreignObject></svg>", .fo = .{ 30, 20, 100, 50 }, .d = .{ 30, 20, 100, 50 } },
};

test "a <foreignObject> and what it holds placed where they are drawn (NodeBox), as Chrome 158 has them (getBoundingClientRect, row22 rule 14, table 4): the box round their corners turned by a group's transform, the foreignObject's own - an attribute, CSS about the svg's corner or its own middle -, a nested svg's viewBox, a skew, the outer svg's CSS transform; a box in it turned by CSS about its own middle" {
    var wrong: usize = 0;
    inline for (turned_pages) |pg| {
        var l: Laid = .{};
        try l.init(head ++ pg.html, 800, 600);
        defer l.deinit();
        const fo = l.page.nodeSeenBox(l.node("fo"));
        const d = l.page.nodeSeenBox(l.node("d"));
        if (!near(fo, pg.fo)) {
            printRect("fo", fo, pg.fo);
            wrong += 1;
        }
        if (!near(d, pg.d)) {
            printRect("d", d, pg.d);
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "a <foreignObject> cut off where its <svg> cuts it off, as Chrome 158 cuts it (row22 rule 17, row22/C/chrome c2): what spills out of it past the svg's content box not found unless the svg's overflow is visible; a nested svg's viewport, square or turned by a group - a point inside the box round its turned corners but outside them on the svg -; and the foreignObject and what it holds placed where they would be drawn uncut" {
    var wrong: usize = 0;
    wrong += try wrongHits(head ++
        \\<svg id=s width=300 height=200 style="display:block" ><foreignObject id=fo x=250 y=150 width=100 height=100 style="overflow:visible"><div id=d style="width:200px;height:100px;background:rgb(0,128,0)">Big</div></foreignObject></svg>
    , &.{
        .{ .x = 280, .y = 180, .found = "d" },
        .{ .x = 320, .y = 180, .found = "body" },
        .{ .x = 280, .y = 220, .found = "html" },
    });
    wrong += try wrongHits(head ++
        \\<svg id=s width=300 height=200 style="display:block" overflow="visible"><foreignObject id=fo x=250 y=150 width=100 height=100 style="overflow:visible"><div id=d style="width:200px;height:100px;background:rgb(0,128,0)">Big</div></foreignObject></svg>
    , &.{
        .{ .x = 280, .y = 180, .found = "d" },
        .{ .x = 320, .y = 180, .found = "d" },
        .{ .x = 280, .y = 220, .found = "d" },
    });
    const nested = head ++
        \\<svg id=s width=400 height=300 style="display:block"><svg id=n x=40 y=50 width=60 height=30><foreignObject id=fo x=10 y=10 width=100 height=50><div id=d style="width:100px;height:50px;background:rgb(0,0,255)"></div></foreignObject></svg></svg>
    ;
    wrong += try wrongHits(nested, &.{
        .{ .x = 90, .y = 70, .found = "d" },
        .{ .x = 120, .y = 70, .found = "s" },
        .{ .x = 70, .y = 90, .found = "s" },
    });
    const turned = head ++
        \\<svg id=s width=400 height=300 style="display:block"><g transform="translate(100,50) rotate(30)"><svg id=n x=0 y=0 width=100 height=60><foreignObject id=fo x=-20 y=-20 width=200 height=200><div id=d style="width:200px;height:200px;background:rgb(0,0,255)"></div></foreignObject></svg></g></svg>
    ;
    wrong += try wrongHits(turned, &.{
        .{ .x = 128, .y = 100, .found = "d" },
        .{ .x = 180, .y = 60, .found = "s" },
        .{ .x = 75, .y = 55, .found = "s" },
        .{ .x = 80, .y = 95, .found = "d" },
        .{ .x = 100, .y = 140, .found = "s" },
    });
    inline for (.{ .{ nested, [4]f32{ 50, 60, 100, 50 } }, .{ turned, [4]f32{ -7.32, 22.68, 273.21, 273.21 } } }) |pg| {
        var l: Laid = .{};
        try l.init(pg[0], 800, 600);
        defer l.deinit();
        for ([_][]const u8{ "fo", "d" }) |id| {
            const r = l.page.nodeSeenBox(l.node(id));
            if (!near(r, pg[1])) {
                printRect(id, r, pg[1]);
                wrong += 1;
            }
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "a <foreignObject>'s pointer-events, as Chrome 158 has them (row22 rule 25, 13a3-pe): `none` passed on to what it holds - neither it nor its boxes found, what is under them is -, a box of `pointer-events: auto` in it found; SVG's visiblePainted and bounding-box find its empty area" {
    try testing.expectEqual(@as(usize, 0), try wrongHits(head ++
        \\<svg id=s width=300 height=200 style="display:block"><rect id=under x=0 y=0 width=300 height=200 fill="rgb(240,240,240)"/><foreignObject id=fo x=20 y=30 width=100 height=50 pointer-events="none"><div id=d style="height:20px;background:rgb(0,0,255)">Text</div><div id=d3 style="height:20px;background:rgb(0,128,0);pointer-events:auto">pe auto</div></foreignObject><foreignObject id=fo4 x=150 y=30 width=100 height=50 pointer-events="visiblePainted"><div id=d4 style="height:20px">x</div></foreignObject><foreignObject id=fo5 x=150 y=100 width=100 height=50 pointer-events="bounding-box"><div id=d5 style="height:20px">x</div></foreignObject></svg>
    , &.{
        .{ .x = 30, .y = 35, .found = "s" },
        .{ .x = 30, .y = 55, .found = "d3" },
        .{ .x = 60, .y = 75, .found = "s" },
        .{ .x = 200, .y = 70, .found = "fo4" },
        .{ .x = 200, .y = 140, .found = "fo5" },
    }));
}

test "the text of a page (PageText) through what a <foreignObject> holds, in the document's order, and a box in it found at a point with the place in its text (HitPage)" {
    var l: Laid = .{};
    try l.init(head ++
        \\<p id=a>Alpha</p><svg id=s width=300 height=100 style="display:block"><g transform="translate(10,10) rotate(10)"><foreignObject x=0 y=0 width=200 height=50><div id=b>Beta</div></foreignObject></g></svg><p id=c>Gamma</p>
    , 800, 600);
    defer l.deinit();
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try l.page.text(.{}, .{}, &out);
    const all = out.items();
    const a = std.mem.indexOf(u8, all, "Alpha").?;
    const b = std.mem.indexOf(u8, all, "Beta").?;
    const c = std.mem.indexOf(u8, all, "Gamma").?;
    try testing.expect(a < b and b < c);
    // In the turned foreignObject - at 10, 60 on the page, turned 10
    // degrees about there -: "Beta" at 5, 8 of it.
    const at = l.page.hit(14 * unit, 69 * unit).?;
    try testing.expectEqualStrings("b", named(at.node));
    try testing.expect(at.place.node != null);
}

test "a <foreignObject> its svg only moves painted as an HTML box at its place, its edges on whole pixels as an HTML box's when drawn (row22 rule 12, 15-half: rects 10.5,20.25,40,10); one the svg's viewBox scales on a layer through the scale, not snapped (03e-scale15: 15,15,49.5,10.5)" {
    {
        var l: Laid = .{};
        try l.init(head ++
            \\<svg id=s width=300 height=200 style="display:block"><foreignObject id=fo x=10.5 y=20.25 width=100 height=50><div id=d style="width:40px;height:10px;background:rgb(0,0,0)"></div><div id=t>Text</div><div id=d3 style="margin-left:0.5px;width:20.5px;height:5.25px;background:rgb(0,0,0)"></div></foreignObject></svg>
        , 800, 600);
        defer l.deinit();
        const items = l.page.display.items();
        const d = rectAt(l.page, 0xFF000000).?;
        try testing.expectEqual(@as(i32, 672), items[d].x);
        try testing.expectEqual(@as(i32, 1296), items[d].y);
        for (items) |item| try testing.expect(item.kind != .group);
        try testing.expect(near(l.page.nodeSeenBox(l.node("d")), .{ 10.5, 20.25, 40, 10 }));
    }
    {
        var l: Laid = .{};
        try l.init(head ++
            \\<svg id=s width=300 height=150 viewBox="0 0 200 100" style="display:block"><foreignObject id=fo x=10 y=10 width=100 height=50><div id=d style="width:33px;height:7px;background:rgb(0,0,255)"></div><div id=d2>Text</div></foreignObject></svg>
        , 800, 600);
        defer l.deinit();
        var scaled = false;
        for (l.page.display.items()) |item| {
            if (item.kind != .group) continue;
            const g = l.page.fx.effects.items()[item.effect].group;
            const m = g.matrix orelse continue;
            try testing.expectApproxEqAbs(@as(f32, 1.5), m.a, 0.0001);
            try testing.expectApproxEqAbs(@as(f32, 1.5), m.d, 0.0001);
            scaled = true;
        }
        try testing.expect(scaled);
        try testing.expect(near(l.page.nodeSeenBox(l.node("d")), .{ 15, 15, 49.5, 10.5 }));
    }
}
