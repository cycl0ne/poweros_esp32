// SPDX-License-Identifier: MIT
//! Host tests of round 34's review (html.library 1.72): `position-
//! visibility: anchor-valid` (css.library 1.42) as Chrome 159 hides a
//! box by it; boxes `fixed` in boxes `fixed` laid out however deep they
//! go; a scroll laying the page out again only where it moves an anchor
//! and not the box placed by it; a group a 2D translate by whole pixels
//! alone moves drawn straight (`fx.drawnStraight`); and the lines a text
//! decoration draws as thick and as far down as Blink draws them, by the
//! decorating box's font. Laid out with the font of fixed advances
//! (`seam.Fixed`): its ascent four fifths of the em.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const fx = @import("../page/fx.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const vector = @import("sdk").vector;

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
        try laid.page.layOut(1000, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) !*const Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// The element `id`'s own box.
    fn box(laid: *Laid, id: []const u8) !*const Box {
        const n = try laid.node(id);
        var at: ?*const Box = laid.page.root;
        while (at) |b| {
            if (b.node == n) return b;
            if (b.first) |f| {
                at = f;
                continue;
            }
            var up: ?*const Box = b;
            at = null;
            while (up) |u| : (up = u.parent) {
                if (u.next) |nx| {
                    at = nx;
                    break;
                }
            }
        }
        return error.NoBox;
    }
};

test "position-visibility: anchor-valid hides a box whose default anchor is missing where its values ask for it, as Chrome 159 does" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .c { position: relative; width: 50px; height: 100px }
        \\.t { position: absolute; position-visibility: anchor-valid; width: 50px; height: 50px }</style>
        \\<div class=c><div style="anchor-name: --a; width: 50px; height: 50px"></div>
        \\<div id=missing class=t style="position-anchor: --missing; top: anchor(bottom, 50px); left: 0"></div>
        \\<div id=named class=t style="position-anchor: --missing; top: anchor(--a bottom); left: 0"></div>
        \\<div id=found class=t style="position-anchor: --a; top: anchor(bottom); left: 0"></div>
        \\<div id=area class=t style="position-anchor: --missing; position-area: bottom; inset: 0"></div>
        \\<div id=centred class=t style="position-anchor: --missing; top: 50px; left: 0; right: 0; justify-self: anchor-center"></div>
        \\<div id=none class=t style="position-anchor: --missing; top: 50px; left: 0"></div>
        \\<div id=sized class=t style="position-anchor: --missing; top: 50px; left: 0; width: anchor-size(width, 50px)"></div></div>
    );
    defer laid.deinit();
    try testing.expect((try laid.box("missing")).anchor_hidden);
    try testing.expect(!(try laid.box("named")).anchor_hidden);
    try testing.expect(!(try laid.box("found")).anchor_hidden);
    try testing.expect((try laid.box("area")).anchor_hidden);
    try testing.expect((try laid.box("centred")).anchor_hidden);
    try testing.expect(!(try laid.box("none")).anchor_hidden);
    try testing.expect((try laid.box("sized")).anchor_hidden);
}

test "boxes fixed in boxes fixed laid out however deep they go, as Chrome 159 lays them out" {
    var room: [4096]u8 = undefined;
    var w = std.Io.Writer.fixed(&room);
    try w.writeAll("<!DOCTYPE html><style>body { margin: 0 } div { position: fixed; left: 0; width: 20px; height: 10px }</style>");
    for (0..40) |i| try w.print("<div id=d{d} style=\"top: {d}px\">", .{ i, i + 1 });
    for (0..40) |_| try w.writeAll("</div>");
    var laid: Laid = undefined;
    try laid.init(w.buffered());
    defer laid.deinit();
    const r = laid.page.nodeBox(try laid.node("d39")) orelse return error.NoBox;
    try testing.expectEqual(@as(i32, 40 * unit), r.y);
    try testing.expectEqual(@as(i32, 20 * unit), r.width);
}

test "a scroll lays the page out again only where it moves an anchor and not the box placed by it" {
    {
        var laid: Laid = undefined;
        try laid.init(
            \\<!DOCTYPE html><style>body { margin: 0; height: 3000px }</style>
            \\<div style="anchor-name: --a; width: 10px; height: 10px"></div>
            \\<div style="position: absolute; position-anchor: --a; top: anchor(bottom); width: 5px; height: 5px"></div>
        );
        defer laid.deinit();
        try testing.expect(laid.page.layout.anchored_any);
        try testing.expect(!laid.page.layout.anchored_view);
        try testing.expect(!laid.page.layout.anchored_scrolls);
    }
    {
        var laid: Laid = undefined;
        try laid.init(
            \\<!DOCTYPE html><style>body { margin: 0; height: 3000px }</style>
            \\<div style="anchor-name: --a; width: 10px; height: 10px"></div>
            \\<div style="position: fixed; position-anchor: --a; top: anchor(bottom); width: 5px; height: 5px"></div>
        );
        defer laid.deinit();
        try testing.expect(laid.page.layout.anchored_view);
    }
    {
        var laid: Laid = undefined;
        try laid.init(
            \\<!DOCTYPE html><style>body { margin: 0 }</style>
            \\<div style="position: relative"><div style="overflow: auto; height: 50px"><div style="height: 200px">
            \\<div style="anchor-name: --a; width: 10px; height: 10px"></div></div></div>
            \\<div style="position: absolute; position-anchor: --a; top: anchor(bottom); width: 5px; height: 5px"></div></div>
        );
        defer laid.deinit();
        try testing.expect(laid.page.layout.anchored_scrolls);
        try testing.expect(!laid.page.layout.anchored_view);
    }
}

test "a group a 2D translate by whole pixels alone moves drawn straight, as Chrome draws it" {
    try testing.expectEqual(@as(?[2]i32, .{ 0, 0 }), fx.drawnStraight(.{}, false));
    try testing.expectEqual(@as(?[2]i32, .{ 80, -3 }), fx.drawnStraight(.{ .matrix = vector.Matrix.translate(80, -3) }, false));
    try testing.expectEqual(@as(?[2]i32, null), fx.drawnStraight(.{ .matrix = vector.Matrix.translate(80.5, 0) }, false));
    try testing.expectEqual(@as(?[2]i32, null), fx.drawnStraight(.{ .matrix = vector.Matrix.translate(80, 0), .opacity = 0.5 }, false));
    try testing.expectEqual(@as(?[2]i32, null), fx.drawnStraight(.{ .matrix = vector.Matrix.scale(2, 2) }, false));
    try testing.expectEqual(@as(?[2]i32, null), fx.drawnStraight(.{ .matrix = vector.Matrix.translate(1, 0), .raster = 2 }, false));
    try testing.expectEqual(@as(?[2]i32, null), fx.drawnStraight(.{ .matrix = vector.Matrix.translate(1, 0), .moving = true }, false));
    try testing.expectEqual(@as(?[2]i32, null), fx.drawnStraight(.{ .matrix = vector.Matrix.translate(1, 0), .isolates = true }, true));
}

/// The rectangles drawn for `box`, top and height, in 64ths from its
/// first line's baseline.
fn decorationRects(laid: *Laid, b: *const Box, into: [][2]i32) ![][2]i32 {
    const r = laid.page.nodeBox(b.node.?) orelse return error.NoBox;
    const ln = b.lines.?.lines[0];
    const baseline = r.y + b.border[box_mod.top] + b.padding[box_mod.top] + ln.top + ln.baseline;
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind != .rect or item.box != b or n == into.len) continue;
        into[n] = .{ item.y - baseline, item.height };
        n += 1;
    }
    return into[0..n];
}

test "text decorations as thick and as far down as Chrome 159 draws them, by the decorating box's font" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } p { margin: 0; font-size: 20px; text-decoration-skip-ink: none }</style>
        \\<p id=auto style="text-decoration: underline">xx</p>
        \\<p id=given style="text-decoration: underline; text-decoration-thickness: 3px; text-underline-offset: 4px">xx</p>
        \\<p id=round style="text-decoration: underline; text-decoration-thickness: 2.5px; font-size: 32px">xx</p>
        \\<p id=floor style="text-decoration: underline; font-size: 29px">xx</p>
        \\<p id=through style="text-decoration: line-through; font-size: 30px">xx</p>
        \\<p id=outer style="text-decoration: underline">x<span style="font-size: 40px">xx</span></p>
    );
    defer laid.deinit();
    var room: [4][2]i32 = undefined;
    // `auto`: a tenth of the font size, 2 pixels, half of that below the
    // baseline, a pixel at least.
    try testing.expectEqualSlices([2]i32, &.{.{ 1 * unit, 2 * unit }}, try decorationRects(&laid, try laid.box("auto"), &room));
    // As given, the offset from the baseline.
    try testing.expectEqualSlices([2]i32, &.{.{ 4 * unit, 3 * unit }}, try decorationRects(&laid, try laid.box("given"), &room));
    // A length rounded: 3 pixels, half of that rounded up below.
    try testing.expectEqualSlices([2]i32, &.{.{ 2 * unit, 3 * unit }}, try decorationRects(&laid, try laid.box("round"), &room));
    // 2.9 pixels drawn as 2, 2 below - half of 2.9 rounded up.
    try testing.expectEqualSlices([2]i32, &.{.{ 2 * unit, 2 * unit }}, try decorationRects(&laid, try laid.box("floor"), &room));
    // Centred a third of the ascent (24) up: 8, its top half of 3 above
    // that, -9.5, the half down to 9 above.
    try testing.expectEqualSlices([2]i32, &.{.{ -9 * unit, 3 * unit }}, try decorationRects(&laid, try laid.box("through"), &room));
    // A block's underline on larger text in it as its own font has it.
    const outer = try decorationRects(&laid, try laid.box("outer"), &room);
    try testing.expect(outer.len >= 2);
    for (outer) |o| try testing.expectEqual(@as(i32, 2 * unit), o[1]);
}

test "background-clip: text keeps its glyphs' group a layer of its own, as Chrome clips the background to them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { background: green; background-clip: text; color: transparent; font-size: 40px }</style>
        \\<div>xx</div>
    );
    defer laid.deinit();
    // The group the glyphs are laid in blends what it holds (`source-in`):
    // the page blends, and the group round it is drawn on a layer, not
    // straight on the page.
    try testing.expect(laid.page.fx.backdrops);
    var groups: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind != .group) continue;
        const g = laid.page.fx.effects.items()[item.effect].group;
        if (groups == 0) try testing.expectEqual(@as(?[2]i32, null), fx.drawnStraight(g, laid.page.fx.backdrops));
        groups += 1;
    }
    try testing.expect(groups >= 2);
}

test "a sideways text's decorations as thick as across, as Chrome 159 draws them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } p { margin: 0; font-size: 30px; writing-mode: sideways-rl; text-decoration: underline; text-decoration-thickness: 4px; text-decoration-skip-ink: none }</style>
        \\<p id=s>xx</p>
    );
    defer laid.deinit();
    const b = try laid.box("s");
    var found = false;
    for (laid.page.display.items()) |item| {
        if (item.kind != .rect or item.box != b) continue;
        try testing.expectEqual(@as(i32, 4 * unit), item.width);
        found = true;
    }
    try testing.expect(found);
}
