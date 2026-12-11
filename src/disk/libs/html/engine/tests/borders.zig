// SPDX-License-Identifier: MIT
//! Borders, outlines, column rules and collapsed table borders in
//! `double`, `groove`, `ridge`, `inset` and `outset` (html.library
//! 1.55), against what Chrome 158 paints: the shades of a colour, the
//! bands a side is drawn in, the colours and styles the painter is
//! given, and a collapsed table's edges - which style and colour wins,
//! which edge covers a joint, which way its halves go.

const std = @import("std");
const testing = std.testing;
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const fx = @import("../page/fx.zig");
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
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) *const Node {
        return tree.findId(laid.doc.public.node, id).?;
    }

    /// The border painted for the element `id` as Blink's painter draws
    /// one: its colours and strokes.
    fn border(laid: *Laid, id: []const u8) ?fx.RoundFill {
        const n = laid.node(id);
        const effects = laid.page.fx.effects.items();
        for (laid.page.display.items()) |item| {
            if (item.kind != .effect or item.box.node != n) continue;
            switch (effects[item.effect]) {
                .round => |r| if (r.border) return r,
                else => {},
            }
        }
        return null;
    }

    /// The table box of the element `id`.
    fn table(laid: *Laid, id: []const u8) ?*const Box {
        return find(laid.page.root orelse return null, laid.node(id));
    }

    fn find(b: *const Box, n: *const Node) ?*const Box {
        if (b.node == n and b.part == .table) return b;
        var c = b.first;
        while (c) |x| : (c = x.next) {
            if (find(x, n)) |f| return f;
        }
        return null;
    }

    /// The squares of colour `colour` painted, in pixels: x, y, width,
    /// height, as many as `out` holds.
    fn rects(laid: *Laid, colour: u32, out: [][4]i32) [][4]i32 {
        var n: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .rect or item.colour != colour or n == out.len) continue;
            out[n] = .{ @divFloor(item.x, unit), @divFloor(item.y, unit), @divFloor(item.width, unit), @divFloor(item.height, unit) };
            n += 1;
        }
        return out[0..n];
    }
};

test "shades (1.55): a colour darkened and lightened as Blink's Color::Dark and Color::Light, the pair a 3D side is drawn in as Chrome 158 picks it by the colour's luminance" {
    try testing.expectEqual(@as(u32, 0xFF9B9B9B), fx.darkOf(0xFFEFEFEF));
    try testing.expectEqual(@as(u32, 0xFFAB0000), fx.darkOf(0xFFFF0000));
    try testing.expectEqual(@as(u32, 0xFF1E3C78), fx.darkOf(0xFF3366CC));
    try testing.expectEqual(@as(u32, 0xFF2C2C2C), fx.darkOf(0xFF808080));
    try testing.expectEqual(@as(u32, 0xFF545454), fx.darkOf(0xFF000000));
    try testing.expectEqual(@as(u32, 0xFF3F7FFF), fx.lightOf(0xFF3366CC));
    try testing.expectEqual(@as(u32, 0xFFD4D4D4), fx.lightOf(0xFF808080));
    try testing.expectEqual(@as(u32, 0xFF545454), fx.lightOf(0xFF000000));
    // The darker side's and the lighter side's.
    const pairs = [_][3]u32{
        .{ 0xFF000000, 0xFF545454, 0xFFA8A8A8 },
        .{ 0xFF101010, 0xFF646464, 0xFFB8B8B8 },
        .{ 0xFF202020, 0xFF747474, 0xFFC8C8C8 },
        .{ 0xFF222222, 0xFF000000, 0xFF767676 },
        .{ 0xFF545454, 0xFF000000, 0xFFA8A8A8 },
        .{ 0xFFEFEFEF, 0xFF9B9B9B, 0xFFEFEFEF },
        .{ 0xFFF0F0F0, 0xFF9C9C9C, 0xFFF0F0F0 },
        .{ 0xFFFFFFFF, 0xFFABABAB, 0xFFFFFFFF },
        .{ 0xFFFF0000, 0xFFAB0000, 0xFFFF0000 },
        .{ 0xFF3366CC, 0xFF1E3C78, 0xFF3F7FFF },
    };
    for (pairs) |p| try testing.expectEqual([2]u32{ p[1], p[2] }, fx.shades(p[0]));
    // Alpha kept.
    try testing.expectEqual([2]u32{ 0x80545454, 0x80A8A8A8 }, fx.shades(0x80000000));
    // Inset: the darker at the top and the left; outset the other way.
    try testing.expectEqual(@as(u32, 0xFF1E3C78), fx.shadeOf(0xFF3366CC, true, 0));
    try testing.expectEqual(@as(u32, 0xFF3F7FFF), fx.shadeOf(0xFF3366CC, true, 2));
    try testing.expectEqual(@as(u32, 0xFF3F7FFF), fx.shadeOf(0xFF3366CC, false, 3));
    try testing.expectEqual(@as(u32, 0xFF1E3C78), fx.shadeOf(0xFF3366CC, false, 1));
}

test "bands (1.55): double as two lines (w + 1) / 3 wide, solid below 3 pixels; groove and ridge as two halves, the larger outside at the top and the left of a square box, the smaller everywhere on a rounded one, solid below 2" {
    const widths = [_]i32{ 3, 4, 5, 7, 8, 10, 11, 13, 16 };
    const lines = [_]i32{ 1, 1, 2, 2, 3, 3, 4, 4, 5 };
    for (widths, lines) |w, t| {
        const b = fx.bandsOf(.double, 0xFF000000, 0, w, false);
        try testing.expectEqual(@as(usize, 2), b.count);
        try testing.expectEqual(fx.Band{ .from = 0, .to = t, .pen = 0xFF000000 }, b.bands[0]);
        try testing.expectEqual(fx.Band{ .from = w - t, .to = w, .pen = 0xFF000000 }, b.bands[1]);
    }
    try testing.expectEqual(fx.Stroke.solid, fx.effective(.double, 2));
    try testing.expectEqual(fx.Stroke.solid, fx.effective(.groove, 1));
    try testing.expectEqual(fx.Stroke.ridge, fx.effective(.ridge, 2));
    try testing.expectEqual(@as(usize, 1), fx.bandsOf(.double, 0xFF000000, 0, 2, false).count);
    // Groove: the outer half inset's shade, the inner outset's.
    for ([_][3]i32{ .{ 3, 2, 1 }, .{ 5, 3, 2 }, .{ 13, 7, 6 } }) |v| {
        const t = fx.bandsOf(.groove, 0xFF3366CC, 0, v[0], false);
        try testing.expectEqual(v[1], t.bands[0].to);
        try testing.expectEqual(@as(u32, 0xFF1E3C78), t.bands[0].pen);
        try testing.expectEqual(@as(u32, 0xFF3F7FFF), t.bands[1].pen);
        const b = fx.bandsOf(.groove, 0xFF3366CC, 2, v[0], false);
        try testing.expectEqual(v[2], b.bands[0].to);
        try testing.expectEqual(@as(u32, 0xFF3F7FFF), b.bands[0].pen);
        const r = fx.bandsOf(.groove, 0xFF3366CC, 0, v[0], true);
        try testing.expectEqual(v[2], r.bands[0].to);
    }
}

test "the colours a border is drawn in (1.55): its own, but currentcolor in a 3D style #EEEEEE on any box but a table's, a cell's and a caption's; an outline's currentcolor its own; hr's and fieldset's as the system's sheet has them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; color: red } div { height: 20px; margin: 10px }</style>
        \\<div id=a style="border: 12px inset black"></div>
        \\<div id=b style="border: 4px outset"></div>
        \\<div id=c style="display: table; border: 4px outset; width: 20px"></div>
        \\<table id=t style="border: 4px outset"><tr><td id=d style="border: 4px groove">x</td><td id=e style="display: block; border: 4px ridge">y</td></tr></table>
        \\<div id=f style="outline: 4px outset black; color: black"></div>
        \\<hr id=g>
        \\<fieldset id=h></fieldset>
        \\<div id=i style="border: 4px solid; border-top-style: double"></div>
    );
    defer laid.deinit();
    const a = laid.border("a").?;
    try testing.expectEqual(@as([4]u32, @splat(0xFF000000)), a.colours);
    try testing.expectEqual(@as([4]fx.Stroke, @splat(.inset)), a.strokes);
    try testing.expectEqual(@as(u32, 0xFF545454), fx.shadeOf(a.colours[0], true, 0));
    try testing.expectEqual(@as(u32, 0xFFA8A8A8), fx.shadeOf(a.colours[2], true, 2));
    try testing.expectEqual(@as([4]u32, @splat(0xFFEEEEEE)), laid.border("b").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFFFF0000)), laid.border("c").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFFFF0000)), laid.border("t").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFFFF0000)), laid.border("d").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFFEEEEEE)), laid.border("e").?.colours);
    const f = laid.border("f").?;
    try testing.expectEqual(@as([4]u32, @splat(0xFF000000)), f.colours);
    try testing.expectEqual(@as([4]fx.Stroke, @splat(.outset)), f.strokes);
    // `<hr>`: gray inset, so #EEEEEE: 9A9A9A at the top and the left.
    const g = laid.border("g").?;
    try testing.expectEqual(@as([4]u32, @splat(0xFFEEEEEE)), g.colours);
    try testing.expectEqual(@as(u32, 0xFF9A9A9A), fx.shadeOf(g.colours[0], true, 0));
    // `<fieldset>`: groove in ThreeDFace, #EFEFEF.
    const h = laid.border("h").?;
    try testing.expectEqual(@as([4]fx.Stroke, @splat(.groove)), h.strokes);
    try testing.expectEqual(@as(u32, 0xFF9B9B9B), fx.shadeOf(h.colours[0], true, 0));
    // Solid sides in currentcolor keep it beside a double one.
    const i = laid.border("i").?;
    try testing.expectEqual([4]fx.Stroke{ .double, .solid, .solid, .solid }, i.strokes);
    try testing.expectEqual(@as([4]u32, @splat(0xFFFF0000)), i.colours);
}

test "colours made from currentcolor (1.56): a 3D border in the colour worked out with #EEEEEE for currentcolor (border_three_d) where css.library marks its colour via_current - #EEEEEE for color-mix() of currentcolor alone or a relative colour that gives it back, #EEEEEE mixed for a mix -, as where it is currentcolor, light-dark()'s among them; solid and double sides in the colour itself, an inherited one's of the element's colour, a table's, an outline's" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; color: blue } div { height: 20px; margin: 10px }</style>
        \\<div id=a style="border: 4px outset color-mix(in srgb, currentcolor 100%, red 0%)"></div>
        \\<div id=b style="border: 4px inset light-dark(currentcolor, red)"></div>
        \\<div id=c style="border: 4px groove rgb(from currentcolor b g r)"></div>
        \\<div id=d style="border: 4px solid color-mix(in srgb, currentcolor 100%, red 0%); border-top-style: double"></div>
        \\<div id=e style="display: table; border: 4px ridge color-mix(in srgb, currentcolor 100%, red 0%); width: 20px"></div>
        \\<div id=f style="border: 4px outset light-dark(red, currentcolor)"></div>
        \\<div id=g style="outline: 4px outset color-mix(in srgb, currentcolor 100%, red 0%)"></div>
        \\<div id=h style="border: 4px outset color-mix(in srgb, currentcolor 50%, red)"></div>
        \\<div style="border-color: color-mix(in srgb, currentcolor 50%, red)"><p id=i style="color: lime; border: 4px solid; border-color: inherit; border-top-style: double"></p></div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as([4]u32, @splat(0xFFEEEEEE)), laid.border("a").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFFEEEEEE)), laid.border("b").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFFEEEEEE)), laid.border("c").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFF0000FF)), laid.border("d").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFF0000FF)), laid.border("e").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFFFF0000)), laid.border("f").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFF0000FF)), laid.border("g").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFFF77777)), laid.border("h").?.colours);
    try testing.expectEqual(@as([4]u32, @splat(0xFF808000)), laid.border("i").?.colours);
}

test "column rules (1.55): inset drawn as ridge and outset as groove, a rule down the page as the left side of a border: its light half left of its dark one" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { columns: 2; column-gap: 20px; width: 220px; height: 40px; column-fill: auto }</style>
        \\<div style="column-rule: 4px inset #3366cc"><p style="height: 70px; margin: 0"></p></div>
    );
    defer laid.deinit();
    var light: [4][4]i32 = undefined;
    var dark: [4][4]i32 = undefined;
    const l = laid.rects(0xFF3F7FFF, &light);
    const d = laid.rects(0xFF1E3C78, &dark);
    try testing.expectEqual(@as(usize, 1), l.len);
    try testing.expectEqual(@as(usize, 1), d.len);
    try testing.expectEqual(@as(i32, 2), l[0][2]);
    try testing.expectEqual(@as(i32, 2), d[0][2]);
    try testing.expectEqual(l[0][0] + 2, d[0][0]);
    // In the gap's middle.
    try testing.expectEqual(@as(i32, 108), l[0][0]);
}

test "collapsed borders (1.55): inset collapsed as ridge and outset as groove before they are ranked, a table's start and end borders the widest halves of any row, a table read right to left with its cells' start sides at the right" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } table { border-collapse: collapse } td { width: 20px; height: 20px; padding: 0 }</style>
        \\<table id=a><tr><td style="border: 4px inset red"></td><td style="border: 4px groove blue"></td><td style="border: 4px outset green"></td></tr></table>
        \\<table id=b><tr><td style="border: 3px solid red"></td></tr><tr><td style="border: 4px solid red"></td></tr></table>
        \\<table id=c dir=rtl><tr><td style="border: 10px solid red"></td><td style="border: 10px solid blue"></td></tr></table>
    );
    defer laid.deinit();
    const a = laid.table("a").?.grid.?;
    // Between the first two: the inset one as ridge beats groove; between
    // the last two: groove and the outset one as groove alike, the first
    // cell's.
    try testing.expectEqual(box_mod.Border{ .width = 4 * unit, .style = .ridge, .colour = 0xFFFF0000, .order = a.down[1].order }, a.down[1]);
    try testing.expectEqual(@as(u32, 0xFF0000FF), a.down[2].colour);
    try testing.expectEqual(css.BorderStyle.groove, a.down[3].style);
    try testing.expectEqual(@as(u32, 0xFF008000), a.down[3].colour);
    // 1.5 in the first row, 2 in the second.
    try testing.expectEqual(@as(i32, 2 * unit), laid.table("b").?.border[3]);
    // The first cell at the right: its start side the table's right edge,
    // its end side the edge between, which it wins as the first cell.
    const c = laid.table("c").?.grid.?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), c.down[0].colour);
    try testing.expectEqual(@as(u32, 0xFFFF0000), c.down[1].colour);
    try testing.expectEqual(@as(u32, 0xFF0000FF), c.down[2].colour);
}

test "collapsed borders' joints (1.55): the edge that no other there beats - wider, of a style that wins, of a cell that comes first - painted over the joint, the others up to it; edges alike painted in the order Blink paints them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } table { border-collapse: collapse } td { width: 20px; height: 20px; padding: 0 }</style>
        \\<table><tr><td style="border: 10px solid red"></td><td style="border: 10px solid blue"></td></tr></table>
    );
    defer laid.deinit();
    var red: [8][4]i32 = undefined;
    var blue: [8][4]i32 = undefined;
    const r = laid.rects(0xFFFF0000, &red);
    const b = laid.rects(0xFF0000FF, &blue);
    // The red top edge over the joint above the edge between the cells,
    // which is red too; the blue top edge from the joint's right.
    var red_top: ?[4]i32 = null;
    var blue_top: ?[4]i32 = null;
    for (r) |v| {
        if (v[1] == 0 and v[3] == 10) red_top = v;
    }
    for (b) |v| {
        if (v[1] == 0 and v[3] == 10) blue_top = v;
    }
    try testing.expectEqual([4]i32{ 0, 0, 40, 10 }, red_top.?);
    try testing.expectEqual([4]i32{ 40, 0, 30, 10 }, blue_top.?);
}

test "hr's color attribute (1.55): a solid border whatever its value, the border and the background in it where it is a colour, the text's colour left gray, as Chrome 158 maps it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><hr id=a><hr id=b color=""><hr id=c color=transparent><hr id=d color=green>
    );
    defer laid.deinit();
    const styles = [_][]const u8{ "a", "b", "c", "d" };
    const solid = [_]bool{ false, true, true, true };
    for (styles, solid) |id, want| {
        const st = laid.page.records.get(laid.node(id)).?.style;
        try testing.expectEqual(want, st.edges.border_style[0] == .solid);
        try testing.expectEqual(@as(u32, 0xFF808080), st.text.color.argb);
    }
    const d = laid.page.records.get(laid.node("d")).?.style;
    try testing.expectEqual(@as(u32, 0xFF008000), d.edges.border_color[0].argb);
    try testing.expectEqual(@as(u32, 0xFF008000), d.background.color.argb);
}

test "a vertical table positioned absolutely (1.55): as tall as what its containing block's height leaves below its top, as Chrome 158 makes it - no shorter than its content can be, its cells' heights no least -, past the block's end as short as that" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } table { position: absolute; writing-mode: vertical-rl; border-collapse: collapse } td { width: 30px; height: 30px; padding: 0; border: 6px solid }</style>
        \\<table id=a style="left: 0; top: 100px"><tr><td></td><td></td></tr></table>
        \\<table id=b style="left: 100px; top: 550px"><tr><td></td><td></td></tr></table>
        \\<table id=c style="left: 200px; top: 700px"><tr><td></td><td></td></tr></table>
    );
    defer laid.deinit();
    const heights = [_]i32{ 78, 50, 18 };
    for ([_][]const u8{ "a", "b", "c" }, heights) |id, h| {
        const r = laid.page.nodeBox(laid.node(id)).?;
        try testing.expectEqual(@as(i32, 42 * unit), r.width);
        try testing.expectEqual(h * unit, r.height);
    }
}

test "collapsed borders of a table broken across columns between two rows (1.57): the edge between them drawn in both pieces, half of it at the end of the first and half at the start of the next, as Chrome 158 draws them (Blink's TablePainter::PaintCollapsedBorders)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .mc { columns: 2; column-gap: 20px; width: 220px; height: 50px; column-fill: auto } table { border-collapse: collapse; width: 100% } td { padding: 0; border: 4px solid #0000ff; line-height: 0 } i { display: inline-block; width: 10px; height: 17px }</style>
        \\<div class=mc><table><tr><td><i></i></td></tr><tr><td><i></i></td></tr><tr><td><i></i></td></tr></table></div>
    );
    defer laid.deinit();
    // The flow as one strip, the second column's from 50 pixels down
    // it: the edge between the second row and the third, 4 pixels at
    // 44, drawn as its upper half at the end of the first column and its
    // lower half at the start of the second; the edge between the first
    // two rows whole.
    var blue: [64][4]i32 = undefined;
    var halves: u32 = 0;
    for (laid.rects(0xFF0000FF, &blue)) |r| {
        if (r[0] != 0 or r[2] != 100) continue;
        try testing.expect(r[1] < 42 or r[1] >= 50 or (r[1] == 42 and r[3] == 2));
        if (r[1] == 21) try testing.expectEqual(@as(i32, 4), r[3]);
        if ((r[1] == 42 or r[1] == 50) and r[3] == 2) halves += 1;
    }
    try testing.expectEqual(@as(u32, 2), halves);
}
