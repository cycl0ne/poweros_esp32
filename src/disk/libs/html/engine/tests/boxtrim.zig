// SPDX-License-Identifier: MIT
//! `margin-trim` and `corner-shape` (css.library 1.43, html.library
//! 1.73) as Chrome 159 lays them out and draws them: a block
//! container's first and last in-flow children's outer margins trimmed -
//! through a child whose margins collapse through it, not through a
//! border -, a flex or a grid container's not (Chrome 159 ignores the
//! property there); the corners' shapes given to the effects a box is
//! drawn with, its outline worked out as render-corner-shape.js works
//! it out; a rounded box's background shrunk in under an opaque border
//! as Blink shrinks it; `clip-path: path()`; none of it for a css.library
//! before 1.43. Boxes of set sizes, no text.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const fx = @import("../page/fx.zig");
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
            .margin_trim = on,
            .corner_shape = on,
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

    /// The rounded fill drawn for the element `id`: its border's
    /// (`border`), or its background's.
    fn round(laid: *Laid, id: []const u8, border: bool) !fx.RoundFill {
        const n = try laid.node(id);
        const effects = laid.page.fx.effects.items();
        for (laid.page.display.items()) |item| {
            if (item.kind != .effect or item.box.node != n) continue;
            switch (effects[item.effect]) {
                .round => |r| if (r.border == border) return r,
                else => {},
            }
        }
        return error.NoFill;
    }
};

/// Where the children of `#c` are, from its border box's top: `#a`'s
/// top, `#b`'s, and `#c`'s height.
fn offsets(html: []const u8, on: bool) ![3]i32 {
    var laid: Laid = undefined;
    try laid.init(html, on);
    defer laid.deinit();
    const c = try laid.box("c");
    return .{ (try laid.box("a")).y - c.y, (try laid.box("b")).y - c.y, c.height };
}

test "margin-trim (1.73): a block container's first child's block-start margin and its last child's block-end margin trimmed - `block`, one side alone -, inside a border as without one; untrimmed for a css.library before 1.43" {
    const page =
        \\<div id=c style="margin-trim: {s}; border: 1px solid">
        \\<div id=a style="margin: 10px 0; height: 20px"></div>
        \\<div id=b style="margin: 10px 0; height: 20px"></div></div>
    ;
    var buffer: [512]u8 = undefined;
    for ([_]struct { trim: []const u8, want: [3]i32 }{
        .{ .trim = "none", .want = .{ 11, 41, 72 } },
        .{ .trim = "block", .want = .{ 1, 31, 52 } },
        .{ .trim = "block-start", .want = .{ 1, 31, 62 } },
        .{ .trim = "block-end", .want = .{ 11, 41, 62 } },
    }) |case| {
        const html = try std.fmt.bufPrint(&buffer, page, .{case.trim});
        try testing.expectEqual(case.want, try offsets(html, true));
    }
    const html = try std.fmt.bufPrint(&buffer, page, .{"block"});
    try testing.expectEqual([3]i32{ 11, 41, 72 }, try offsets(html, false));
}

test "margin-trim (1.73): through a first child whose margins collapse through it - the next child's block-start margin trimmed too -, and through a self-collapsing last child to the one before it, as Chrome 159 trims them" {
    try testing.expectEqual([3]i32{ 1, 1, 12 }, try offsets(
        \\<div id=c style="margin-trim: block; border: 1px solid">
        \\<div id=a style="margin: 30px 0"></div>
        \\<div id=b style="margin: 15px 0; height: 10px"></div></div>
    , true));
    try testing.expectEqual([3]i32{ 1, 11, 12 }, try offsets(
        \\<div id=c style="margin-trim: block; border: 1px solid">
        \\<div id=a style="margin: 15px 0; height: 10px"></div>
        \\<div id=b style="margin: 30px 0"></div></div>
    , true));
}

test "margin-trim (1.73): a child's margin inside its own border not trimmed; a flex and a grid container's children's margins kept, as Chrome 159 keeps them" {
    try testing.expectEqual([3]i32{ 1, 1 + 1 + 10, 1 + 1 + 10 + 10 + 10 + 1 + 1 }, try offsets(
        \\<div id=c style="margin-trim: block; border: 1px solid">
        \\<div id=a style="border: 1px solid"><div id=b style="margin: 10px 0; height: 10px"></div></div></div>
    , true));
    for ([_][]const u8{ "flex; flex-direction: column", "grid" }) |display| {
        var buffer: [512]u8 = undefined;
        const html = try std.fmt.bufPrint(&buffer,
            \\<div id=c style="display: {s}; margin-trim: block">
            \\<div id=a style="margin: 10px 0; height: 20px"></div>
            \\<div id=b style="margin: 10px 0; height: 20px"></div></div>
        , .{display});
        const got = try offsets(html, true);
        try testing.expectEqual(@as(i32, 10), got[0]);
        try testing.expectEqual(@as(i32, 80), got[2]);
    }
}

test "corner-shape (1.73): each corner's superellipse given to the box's fills - bevel 0, notch -infinity, scoop -1, squircle 2 -, every corner round for a css.library before 1.43" {
    const html =
        \\<div id=d style="width: 100px; height: 100px; border-radius: 25px;
        \\ corner-shape: bevel notch scoop squircle; background: green"></div>
    ;
    var laid: Laid = undefined;
    try laid.init(html, true);
    const shape = (try laid.round("d", false)).outer.shape;
    laid.deinit();
    try testing.expectEqual(@as(f32, 0), shape[0]);
    try testing.expect(std.math.isNegativeInf(shape[1]));
    try testing.expectEqual(@as(f32, -1), shape[2]);
    try testing.expectEqual(@as(f32, 2), shape[3]);
    try laid.init(html, false);
    defer laid.deinit();
    try testing.expectEqual([4]f32{ 1, 1, 1, 1 }, (try laid.round("d", false)).outer.shape);
}

test "corner-shape's outline (1.73): a bevelled box an octagon from the top left corner's end on, clockwise; a notched one inset by its border a cross whose corners move in with the edges; square (+infinity) a square box" {
    const bevel = fx.Round{ .x = 0, .y = 0, .width = 100, .height = 100, .radii = @splat(.{ 25, 25 }), .shape = @splat(0) };
    try testing.expect(bevel.isShaped() and !bevel.isSquare());
    var pts: [256][2]f32 = undefined;
    const n = fx.contourPoints(bevel, &pts);
    try testing.expect(n >= 8);
    try testing.expectApproxEqAbs(@as(f32, 25), pts[0][0], 0.01);
    try testing.expectApproxEqAbs(@as(f32, 0), pts[0][1], 0.01);
    for ([_][2]f32{ .{ 75, 0 }, .{ 100, 25 }, .{ 100, 75 }, .{ 75, 100 }, .{ 25, 100 }, .{ 0, 75 }, .{ 0, 25 } }) |want| {
        const found = for (pts[0..n]) |q| {
            if (@abs(q[0] - want[0]) < 0.01 and @abs(q[1] - want[1]) < 0.01) break true;
        } else false;
        try testing.expect(found);
    }
    // Every point on the octagon's edges.
    for (pts[0..n]) |q| {
        const on_side = q[0] < 0.01 or q[0] > 99.99 or q[1] < 0.01 or q[1] > 99.99;
        const on_cut = @abs(@min(q[0], 100 - q[0]) + @min(q[1], 100 - q[1]) - 25) < 0.01;
        try testing.expect(on_side or on_cut);
    }
    // A notch of 25 inside a border of 5: its corner at (30, 30).
    const notch = (fx.Round{ .x = 0, .y = 0, .width = 100, .height = 100, .radii = @splat(.{ 25, 25 }), .shape = @splat(-std.math.inf(f32)) }).inner(@splat(5));
    const m = fx.contourPoints(notch, &pts);
    const corner = for (pts[0..m]) |q| {
        if (@abs(q[0] - 30) < 0.01 and @abs(q[1] - 30) < 0.01) break true;
    } else false;
    try testing.expect(corner);
    const square = fx.Round{ .x = 0, .y = 0, .width = 100, .height = 100, .radii = @splat(.{ 25, 25 }), .shape = @splat(std.math.inf(f32)) };
    try testing.expect(square.isSquare());
}

test "a rounded box's background (1.73): shrunk by half its borders' widths where they hide its edge all round - opaque, solid -, as Blink's kBackgroundBleedShrinkBackground; not under a dashed border nor a translucent one, nor on a square box" {
    var laid: Laid = undefined;
    try laid.init(
        \\<div id=a style="width: 80px; height: 80px; border: 10px solid black; border-radius: 20px; background: green"></div>
        \\<div id=b style="width: 80px; height: 80px; border: 10px dashed black; border-radius: 20px; background: green"></div>
        \\<div id=c style="width: 80px; height: 80px; border: 10px solid rgb(0 0 0 / 50%); border-radius: 20px; background: green"></div>
    , true);
    defer laid.deinit();
    const a = (try laid.round("a", false)).outer;
    try testing.expectApproxEqAbs(@as(f32, 5), a.x, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 90), a.width, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 15), a.radii[0][0], 0.01);
    for ([_][]const u8{ "b", "c" }) |id| {
        const r = (try laid.round(id, false)).outer;
        try testing.expectApproxEqAbs(@as(f32, 0), r.x, 0.01);
        try testing.expectApproxEqAbs(@as(f32, 100), r.width, 0.01);
    }
}

test "clip-path: path() (1.73): its data clipped to from the border box's corner - the padding box's for padding-box -, as Chrome 159 clips to it; shape() as path data; url() of an SVG clipPath of one path with its clip-rule" {
    var laid: Laid = undefined;
    try laid.init(
        \\<div style="width: 100px; height: 100px; background: blue; clip-path: path('M 0 0 L 100 0 L 0 100 Z')"></div>
        \\<div style="width: 100px; height: 100px; border: 7px solid; background: blue; clip-path: path('M 0 0 L 50 0 L 0 50 Z') padding-box"></div>
        \\<div style="width: 100px; height: 100px; background: blue; clip-path: shape(from 10px 10px, line to 90px 10px, vline by 50%, close)"></div>
        \\<div style="width: 100px; height: 100px; background: blue; clip-path: url(#c)"></div>
        \\<svg width=0 height=0><clipPath id=c><path clip-rule=evenodd d="M10,10h80v80h-80z"/></clipPath></svg>
    , true);
    defer laid.deinit();
    var seen: [4]fx.ClipShape = undefined;
    var n: usize = 0;
    for (laid.page.fx.effects.items()) |e| {
        switch (e) {
            .group => |g| if (g.clip_path) |c| {
                if (c.kind != .path or n == seen.len) continue;
                seen[n] = c;
                n += 1;
            },
            else => {},
        }
    }
    try testing.expectEqual(@as(usize, 4), n);
    const texts = laid.page.fx.texts.items();
    try testing.expectEqualStrings("M 10 10 L 90 10 L 90 60 Z", std.mem.trim(u8, texts[seen[2].text[0]..][0..seen[2].text[1]], " "));
    try testing.expect(!seen[2].evenodd);
    // Its `d` as the style holds it where css.library knows geometry
    // (1.79, a geometry property), as written before.
    const d = texts[seen[3].text[0]..][0..seen[3].text[1]];
    try testing.expect(std.mem.eql(u8, d, "M 10 10 H 90 V 90 H 10 Z") or std.mem.eql(u8, d, "M10,10h80v80h-80z"));
    try testing.expect(seen[3].evenodd);
    try testing.expectEqualStrings("M 0 0 L 100 0 L 0 100 Z", texts[seen[0].text[0]..][0..seen[0].text[1]]);
    try testing.expectApproxEqAbs(@as(f32, 0), seen[0].cx, 0.01);
    try testing.expectEqualStrings("M 0 0 L 50 0 L 0 50 Z", texts[seen[1].text[0]..][0..seen[1].text[1]]);
    try testing.expectApproxEqAbs(@as(f32, 7), seen[1].cx, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 7), seen[1].cy, 0.01);
}

test "margin-trim's end in a multi-column container (1.73): the block-end margin of what the column set before a spanner ends with trimmed too, the columns balanced again, as Chrome 159 lays it out; the start's of what follows a spanner kept" {
    const page =
        \\<style>.c > div {{ height: 40px; margin: 10px 0 }} .s {{ column-span: all; margin: 30px 0 !important }}</style>
        \\<div id=c class=c style="width: 300px; columns: 2; column-gap: 10px; border: 3px solid; margin-trim: {s}">
        \\<div></div><div id=a class=s></div><div id=b></div></div>
    ;
    var buffer: [512]u8 = undefined;
    // Chrome 159's offsets, from the container's border box.
    for ([_]struct { trim: []const u8, want: [3]i32 }{
        .{ .trim = "none", .want = .{ 63, 133, 166 } },
        .{ .trim = "block-end", .want = .{ 58, 128, 156 } },
        .{ .trim = "block-start", .want = .{ 58, 128, 161 } },
    }) |case| {
        const html = try std.fmt.bufPrint(&buffer, page, .{case.trim});
        try testing.expectEqual(case.want, try offsets(html, true));
    }
}
