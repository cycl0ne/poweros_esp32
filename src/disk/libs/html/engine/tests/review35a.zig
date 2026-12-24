// SPDX-License-Identifier: MIT
//! Host tests of round r35's review of html.library 1.73's shapes
//! (`page/shape.zig`) and of `corner-shape`'s corners (`page/fx.zig`),
//! as Chrome 159.0.8154.112 has them:
//!
//! - `path()` in `shape-outside` is in CSS pixels, scaled by the float's
//!   `zoom` (Blink's `Shape::CreateShape` takes the effective zoom);
//! - corners shaped by `corner-shape` that reach into the corner
//!   opposite make all the radii smaller (Blink's
//!   `RadiiConstraintFactorForOppositeCorners`, Chrome 159's: the
//!   tangent square to the way from the box's corner, halved to 0.05),
//!   for a float's shape and a painted box alike.
//!
//! - in quirks mode a block's percentage heights pass through a block
//!   of an `auto` height, the root and the body fill the viewport, and
//!   a line holds the block's strut only where it has text (Blink's
//!   `UseParentPercentageResolutionBlockSizeForChildren`,
//!   `IsQuirkyAndFillsViewport` and `LineHeightMode::kQuirk`);
//! - `stretch` sizes a block's height, least width and ratio, a box
//!   positioned absolutely - its static position for an `auto` inset -,
//!   a flex item across and as its basis, and a picture's least height.
//!
//! Each element's box measured from its container's in Chrome 159.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const fx = @import("../page/fx.zig");
const tree = @import("../tree.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

/// An element, the container it is measured from, and its place in
/// Chrome from that container's border box, across and down.
const Case = struct { []const u8, []const u8, f64, f64 };

const page_source =
    \\<!DOCTYPE html><style>body { margin: 0 } .c { display: flow-root; width: 320px; font-size: 0; line-height: 0; margin-bottom: 10px } i { display: inline-block; width: 120px; height: 10px }</style>
    \\<div class=c id=c1><div style="float: left; zoom: 2; width: 60px; height: 60px; shape-outside: path('M0 0 L50 0 L0 60 Z')"></div><i id=a1></i><i id=a2></i><i id=a3></i></div>
    \\<div class=c id=c2><div style="float: left; width: 200px; height: 200px; border-radius: 80% 20%; corner-shape: scoop; shape-outside: border-box"></div><i id=b1></i><i id=b2></i><i id=b3></i><i id=b4></i><i id=b5></i></div>
    \\<div class=c id=c3><div style="float: right; width: 200px; height: 200px; border-radius: 0 85% 0 60%; corner-shape: bevel scoop; shape-outside: border-box"></div><i id=d1 style="width: 150px"></i><i id=d2 style="width: 150px"></i></div>
;

/// A page in quirks mode, no doctype.
const quirks_source =
    \\<style>body { margin: 8px } i { display: inline-block; width: 10px; height: 10px } .l { line-height: 30px; width: 100px }</style>
    \\<div id=qa style="height: 50%; width: 50px"></div>
    \\<div id=qb class=l><i></i></div>
    \\<div id=qc class=l><i></i><span></span></div>
    \\<div id=qd class=l><i></i><span style="padding-left: 2px"></span></div>
    \\<ul style="margin: 0; padding: 0; list-style: none"><li id=qe class=l><i></i></li></ul>
    \\<div id=qg><div id=qf style="height: 50%; width: 20px"></div></div>
;

const stretch_source =
    \\<!DOCTYPE html><style>body { margin: 0; font-size: 0 } .b { width: 300px }</style><div id=top>
    \\<div class=b style="height: 100px"><div id=s1 style="height: stretch; margin: 10px"></div></div>
    \\<div class=b style="height: 100px; border: 1px solid"><div id=s2 style="height: stretch; margin: 10px"></div></div>
    \\<div style="width: 100px"><div id=s3 style="width: 50px; min-width: stretch; height: 10px"></div></div>
    \\<div style="position: relative; width: 150px; height: 150px"><div style="margin: 50px 0 0 50px"><div id=s4 style="position: absolute; width: stretch; height: stretch"></div></div></div>
    \\<div style="position: relative; width: 100px; height: 200px"><div id=s5 style="position: absolute; width: 100%; height: stretch; bottom: 100px"></div></div>
    \\<div style="display: flex; flex-direction: column; width: 100px; height: 50px"><div id=s6 style="width: stretch; align-self: start; height: 10px"></div></div>
    \\<div style="display: flex; width: 100px"><div id=s7 style="flex: 0 1 stretch; margin-left: 10px; height: 10px"></div></div>
    \\<div style="width: 300px; height: 100px"><canvas id=s8 width=50 height=50 style="min-height: stretch; display: block"></canvas></div>
    \\<div style="height: 100px"><div id=s9 style="aspect-ratio: 2 / 1; height: stretch"></div></div>
    \\<div style="position: relative; height: 100px"><div id=s10 style="position: absolute; top: 0; bottom: 0"><canvas width=10 height=10 style="height: 100%"></canvas></div></div>
    \\<canvas id=s11 width=10 height=10 style="display: block; width: 10px; height: 100px; min-width: min-content"></canvas>
    \\</div>
;

/// An element's border box, measured from its container's: across and
/// down, wide and high.
const Rect = struct { []const u8, []const u8, f64, f64, f64, f64 };

/// How many of the places of `cases` are not Chrome's, `page_source`
/// laid out 800 by 600 pixels.
fn mismatches(cases: []const Case) !usize {
    var rects: [16]Rect = undefined;
    for (cases, 0..) |c, i| rects[i] = .{ c[0], c[1], c[2], c[3], -1, -1 };
    return mismatchesIn(page_source, rects[0..cases.len]);
}

/// How many of the numbers of `cases` - a size of -1 not looked at -
/// are not Chrome's, `source` laid out 800 by 600 pixels.
fn mismatchesIn(source: []const u8, cases: []const Rect) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const m = tree.findId(doc.public.node, c[1]) orelse return error.NoSuchElement;
        const r = page.nodeBox(n) orelse return error.NoBox;
        const mb = page.nodeBox(m) orelse return error.NoBox;
        const got = [4]i32{ r.x - mb.x, r.y - mb.y, r.width, r.height };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, [4]f64{ c[2], c[3], c[4], c[5] }, names) |g, want, name| {
            if (want < 0) continue;
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.4}, Chrome {d:.4}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}

test "path() in shape-outside scaled by the float's zoom" {
    const cases = [_]Case{
        // The path's 50px at the top, by a zoom of 2.
        .{ "a1", "c1", 100, 0 }, .{ "a2", "c1", 92, 10 }, .{ "a3", "c1", 84, 20 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(&cases));
}

test "scooped corners reaching into the corner opposite make a float's shape's radii smaller" {
    const cases = [_]Case{
        // The top right corner's 40px radius made 32.5px (0.8125).
        .{ "b1", "c2", 169.0625, 0 }, .{ "b2", "c2", 174.375, 10 },
        .{ "b3", "c2", 187.5, 20 },   .{ "b4", "c2", 200, 30 },
        .{ "b5", "c2", 200, 40 },
        // Too wide beside the right float until below it.
            .{ "d1", "c3", 0, 96 },
        .{ "d2", "c3", 0, 106 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(&cases));
}

test "the opposite corners' factor as Chrome 159 finds it, and a painted box's radii fitted by it" {
    const radii: fx.Corners = .{ .{ 160, 160 }, .{ 40, 40 }, .{ 160, 160 }, .{ 40, 40 } };
    // Scooped: the hulls meet until 0.8125.
    try testing.expectEqual(@as(f32, 0.8125), fx.oppositeCornersFactor(200, 200, radii, .{ -1, -1, -1, -1 }));
    // Convex corners are never made smaller.
    try testing.expectEqual(@as(f32, 1), fx.oppositeCornersFactor(200, 200, radii, .{ 1, 2, 0, 1 }));
    // Small radii whose hulls stay apart.
    try testing.expectEqual(@as(f32, 1), fx.oppositeCornersFactor(200, 200, .{ .{ 40, 40 }, .{ 40, 40 }, .{ 40, 40 }, .{ 40, 40 } }, .{ -1, -1, -1, -1 }));
    const painted = (fx.Round{ .x = 0, .y = 0, .width = 200, .height = 200, .radii = radii, .shape = .{ -1, -1, -1, -1 } }).fitted();
    try testing.expectEqual(@as(f32, 130), painted.radii[0][0]);
    try testing.expectEqual(@as(f32, 32.5), painted.radii[1][1]);
}

test "quirks mode: percentage heights through blocks, a viewport-filling body, lines of no text" {
    const cases = [_]Rect{
        // Half the body's 584, which fills the viewport less its margins.
        .{ "qa", "qa", 0, 0, 50, 292 },
        // Of the body's height through the block of an `auto` height.
        .{ "qf", "qg", 0, 0, 20, 292 },
        // No strut of 30 pixels: no text, nor an inline box with sides.
        .{ "qb", "qb", 0, 0, 100, 10 },
        .{ "qc", "qc", 0, 0, 100, 10 },
        // An inline box with a padding, and a list item: the strut.
        .{ "qd", "qd", 0, 0, 100, 30 },
        .{ "qe", "qe", 0, 0, 100, 30 },
        .{ "qb", "qa", 0, 292, -1, -1 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(quirks_source, &cases));
}

test "stretch sizes" {
    const cases = [_]Rect{
        // Margins ignored where they adjoin the parent's (its top margin
        // through its parent's and `top`'s: 10 pixels down the page).
        .{ "s1", "top", 10, 0, 280, 100 },
        // Counted inside a border.
        .{ "s2", "top", 11, 111, 280, 80 },
        .{ "s3", "top", 0, 202, 100, 10 },
        // From its static position to its containing block's end.
        .{ "s4", "top", 50, 262, 100, 150 },
        .{ "s5", "top", 0, 412, 100, 100 },
        // A flex item: across whatever its `align-self`, and its basis.
        .{ "s6", "top", 0, 612, 100, 10 },
        .{ "s7", "top", 10, 662, 90, 10 },
        // A picture's least height, its width by its ratio.
        .{ "s8", "top", 0, 672, 100, 100 },
        // A ratio's width of a height stretched.
        .{ "s9", "top", 0, 772, 200, 100 },
        // Shrunk to fit within the height its insets give it.
        .{ "s10", "top", 0, 872, 100, 100 },
        // A picture's `min-content` width by its ratio from its height.
        .{ "s11", "top", 0, 972, 100, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(stretch_source, &cases));
}
