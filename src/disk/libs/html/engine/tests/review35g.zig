// SPDX-License-Identifier: MIT
//! Host tests of round r35's last review of html.library 1.73's flex
//! boxes (`page/flex.zig`) and of quirks mode's lines (`page/line.zig`),
//! as Chrome 159.0.8154.112 lays them out:
//!
//! - a box of `width: max-content` measured within its own height, a
//!   balanced column in it as wide as its lines are there;
//! - a balanced row's orthogonal items laid out in their line's share of
//!   its height (Blink's `BuildSpaceForLayout`);
//! - a wrapping column's content widths of items of a percentage width
//!   and a ratio sized by their content, its lines as wide as their
//!   items lined up by their baselines;
//! - a fixed table of `width: 100%` as wide as all the room there is;
//! - a grid's last baseline from items of its last row aligned by their
//!   first baselines, a multi-column container's first and last the
//!   highest and the lowest of its columns';
//! - `flex-grow: calc(infinity)`, a table item flexed below its width,
//!   an item's content widths measured within its own height;
//! - flex boxes of a height and `width: max-content` nested twelve deep
//!   measured at once, not twice for each one around them;
//! - a form control that is a block of `width: auto` as wide as its
//!   content asks (Blink's `AutoWidthShouldFitContent`); a column's item
//!   held to its content widths by `max-width: min-content`, a picture's
//!   `min-height: min-content` its ratio of its stretched width; a
//!   table's percentages not making its greatest width where it is
//!   measured in a flex container (`AllowColumnPercentages`);
//! - quirks mode's lines of boxes at the top or the bottom holding a
//!   `<br>`, of empty boxes at `text-top` or `text-bottom`, and of boxes
//!   holding pictures beside ones at the top or the bottom.
//!
//! Each element's box measured from its container's in Chrome 159.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const tree = @import("../tree.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

/// An element's border box, measured from its container's: across and
/// down, wide and high; a size of -1 not looked at.
const Rect = struct { []const u8, []const u8, f64, f64, f64, f64 };

const flex_source =
    \\<!DOCTYPE html><style>body { margin: 0; font-size: 0; line-height: 0 } i { display: block; height: 10px } b { display: inline-block; width: 1em; height: 1em } .s { margin-bottom: 10px }</style><div id=top style="width: 400px">
    \\<div id=a1 class=s style="width: max-content; height: 50px"><div id=a2 style="display: flex; flex-direction: column; flex-wrap: balance; gap: 10px; height: 100%"><i style="width: 20px; height: 20px"></i><i style="width: 20px; height: 20px"></i><i style="width: 20px; height: 20px"></i><i style="width: 20px; height: 20px"></i></div></div>
    \\<div id=b1 class=s style="display: flex; flex-wrap: balance; flex-line-count: 2; gap: 20px; height: 120px"><div id=b2 style="writing-mode: vertical-rl"><b style="width: 30px; height: 50px"></b><b style="width: 30px; height: 50px"></b></div><div id=b3 style="writing-mode: vertical-rl"><b style="width: 30px; height: 50px"></b><b style="width: 30px; height: 50px"></b></div></div>
    \\<div id=c1 class=s style="display: flex; flex-flow: column wrap; width: max-content; height: 100px"><div id=c2 style="width: 10%; aspect-ratio: 1/5; min-height: 0; flex: 0 0 auto"><i style="float: left; width: 10px; height: 200px"></i><i style="float: left; width: 10px; height: 200px"></i></div><div id=c3 style="width: 80px; flex: 0 0 1px; min-height: 0"></div></div>
    \\<div id=d1 class=s style="display: flex; flex-flow: column wrap; width: max-content; height: 100px; align-items: baseline"><div style="width: 10px; min-height: 0; flex: 0 0 40px; margin-left: 20px"></div><div style="width: 10px; min-height: 0; flex: 0 0 40px; margin-right: 20px"></div><div id=d2 style="width: 10px; min-height: 0; flex: 0 0 100px"></div></div>
    \\<div class=s style="width: 100px"><div style="display: table"><div style="display: table-cell"><div id=e1 style="display: flex; height: 10px"><table style="width: 100%; table-layout: fixed"></table></div></div></div></div>
    \\<div id=f1 class=s style="display: flex; align-items: last baseline; font-size: 20px"><div id=f2><b></b></div><div style="display: grid; grid-template: 20px 20px / 20px 20px; align-items: first baseline"><div><b></b></div><div style="font-size: 10px"><b></b></div><div><b></b></div><div style="font-size: 10px"><b></b></div></div></div>
    \\<div id=g1 class=s style="display: flex; align-items: last baseline; font-size: 20px"><div id=g2><b></b></div><div style="columns: 3; column-fill: auto; column-gap: 0; width: 90px"><div style="break-after: column; font-size: 10px"><b></b><br><b></b></div><div style="break-after: column; font-size: 30px"><b></b><br><b></b></div><div style="font-size: 20px"><b></b></div></div></div>
    \\<div id=g3 class=s style="display: flex; align-items: first baseline; font-size: 20px"><div id=g4><b></b></div><div style="columns: 3; column-fill: auto; column-gap: 0; width: 90px"><div style="break-after: column; font-size: 30px"><b></b><br><b></b></div><div style="break-after: column; font-size: 10px"><b></b></div><div style="font-size: 20px"><b></b></div></div></div>
    \\<div class=s style="display: flex; width: 100px"><i id=h1 style="flex: calc(infinity) 0 0px"></i><i id=h2 style="flex: 1 0 0px"></i></div>
    \\<div class=s style="display: flex"><div id=h3 style="display: table; width: 500px; height: 10px; flex: 0 0 100px"></div></div>
    \\<div class=s style="display: flex; flex-direction: column"><div id=j1 style="width: max-content; height: 40px"><div></div><canvas width=80 height=80 style="height: 100%"></canvas></div></div>
    \\<div class=s style="display: flex; height: 20px"><div id=j2 style="display: flex; min-width: 0"><div style="height: 100%; aspect-ratio: 2 / 1"></div></div></div>
    \\<div class=s><div id=n1 style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div style="display: flex; height: 50px; width: max-content"><div id=n2 style="display: flex; height: 50px; width: max-content"><i style="width: 10px"></i></div></div></div></div></div></div></div></div></div></div></div></div></div>
    \\</div>
;

const controls_source =
    \\<!DOCTYPE html><style>body { margin: 0; font-size: 0; line-height: 0 } i { display: block; height: 10px } .s { margin-bottom: 10px }</style><div id=top style="width: 400px">
    \\<div class=s><button id=k1 style="display: flex; padding: 0 0 0 50px; border: 0; margin: 0; height: 10px; column-gap: 20px"></button></div>
    \\<div class=s style="display: flex; flex-direction: column; width: 200px; height: 20px"><div id=k2 style="max-width: min-content"><i style="float: left; width: 50px"></i><i style="float: left; width: 50px"></i></div></div>
    \\<div class=s style="display: flex; flex-direction: column; width: 100px; height: 0"><canvas id=k3 width=300 height=150 style="min-height: min-content; height: 100px"></canvas></div>
    \\<div class=s style="display: flex; width: 200px"><table id=k4 style="border-spacing: 0"><tr><td style="width: 100%; padding: 0"><i style="width: 10px"></i></td><td style="width: 100%; padding: 0"><i style="width: 10px"></i></td></tr></table></div>
    \\<div class=s style="width: 200px"><table id=k5 style="border-spacing: 0; float: left"><tr><td style="width: 100%; padding: 0"><i style="width: 10px"></i></td></tr></table></div>
    \\</div>
;

/// A page in quirks mode, no doctype.
const quirks_source =
    \\<style>body { margin: 0; font-size: 0 } b { display: inline-block; width: 10px; height: 10px } div { width: 100px; line-height: 20px; margin-bottom: 10px }</style><div id=top>
    \\<div id=q1><b></b><span style="vertical-align: top; line-height: 60px"><br></span></div>
    \\<div id=q2><span style="vertical-align: top"><b style="height: 30px"></b><br></span><b></b></div>
    \\<div id=q3><b></b><span style="vertical-align: text-bottom; line-height: 80px"></span></div>
    \\<div id=q4><b></b><span style="vertical-align: text-top; line-height: 80px"></span><b style="vertical-align: bottom; height: 30px"></b></div>
    \\<div id=q5><span style="line-height: 50px"><b></b></span><b style="vertical-align: top; height: 30px"></b></div>
    \\<div id=q6><span style="line-height: 50px"><b></b></span><b style="vertical-align: bottom; height: 70px"></b></div>
    \\<div id=q7><span style="vertical-align: top; line-height: 40px"><span style="vertical-align: 20px"><b></b></span></span></div>
    \\<div id=q8><b style="vertical-align: top"></b><br><b></b></div>
    \\<div id=q9><span style="vertical-align: bottom; line-height: 0"><b style="height: 0"></b></span><b></b></div>
    \\</div>
;

/// How many of the numbers of `cases` are not Chrome's, `source` laid
/// out 800 by 1000 pixels.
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
    try page.layOut(800, 1000);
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

test "a balanced column measured within its box's height, a balanced row's orthogonal items in their share of it" {
    const cases = [_]Rect{
        // Two lines of two, 50 wide, not one line 20 wide.
        .{ "a1", "a1", 0, 0, 50, 50 },
        // Laid out 50 high, each in its line's share of 120 less the gap.
        .{ "b2", "b1", 0, 0, 60, 50 },
        .{ "b3", "b1", 0, 70, 60, 50 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(flex_source, &cases));
}

test "a wrapping column's content widths: items of a percentage width sized by their content, lines by their baselines" {
    const cases = [_]Rect{
        .{ "c1", "c1", 0, 0, 100, 100 }, .{ "c2", "c1", 0, 0, 10, 50 },
        .{ "c3", "c1", 0, 50, 80, 1 },   .{ "d1", "d1", 0, 0, 60, 100 },
        .{ "d2", "d1", 50, 0, 10, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(flex_source, &cases));
}

test "a fixed table of width: 100% in a cell, a grid's and a multi-column container's baselines" {
    const cases = [_]Rect{
        .{ "e1", "e1", 0, 0, 100, 10 },
        // The grid's last row's items by their first baselines.
        .{ "f1", "f1", 0, 0, 400, 40 },
        .{ "f2", "f1", 0, 20, 20, 20 },
        // The tallest column's last line, the highest first one.
        .{ "g1", "g1", 0, 0, 400, 60 },
        .{ "g2", "g1", 0, 40, 20, 20 },
        .{ "g3", "g3", 0, 0, 400, 70 },
        .{ "g4", "g3", 0, 0, 20, 20 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(flex_source, &cases));
}

test "flex-grow: calc(infinity), a table flexed below its width, items measured within their own heights" {
    const cases = [_]Rect{
        .{ "h1", "h1", 0, 0, 100, 10 }, .{ "h2", "h1", 100, 0, 0, 10 },
        .{ "h3", "h3", 0, 0, 100, 10 }, .{ "j1", "j1", 0, 0, 40, 40 },
        .{ "j2", "j2", 0, 0, 40, 20 },
        // Twelve deep, each as wide as what is innermost.
         .{ "n1", "n1", 0, 0, 10, 50 },
        .{ "n2", "n1", 0, 0, 10, 50 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(flex_source, &cases));
}

test "quirks mode: boxes at the top or the bottom, empty ones at text-top or text-bottom" {
    const cases = [_]Rect{
        .{ "q1", "q1", 0, 0, 100, 60 }, .{ "q2", "q2", 0, 0, 100, 40 },
        .{ "q3", "q3", 0, 0, 100, 10 }, .{ "q4", "q4", 0, 0, 100, 30 },
        .{ "q5", "q5", 0, 0, 100, 30 }, .{ "q6", "q6", 0, 0, 100, 70 },
        .{ "q7", "q7", 0, 0, 100, 10 }, .{ "q8", "q8", 0, 0, 100, 20 },
        .{ "q9", "q9", 0, 0, 100, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(quirks_source, &cases));
}

test "a button that is a block as wide as its content, column items' content limits, tables' percentages measured" {
    const cases = [_]Rect{
        // Its padding, not the room in its block.
        .{ "k1", "k1", 0, 0, 50, 10 },
        // `max-width: min-content`: its floats one above the other.
        .{ "k2", "k2", 0, 0, 50, 20 },
        // `min-height: min-content`: its ratio of its width stretched.
        .{ "k3", "k3", 0, 0, 100, 50 },
        // Cells of 100 % as wide as their content in a flex row; a
        // float's table as its one cell's content too.
        .{ "k4", "k4", 0, 0, 20, 10 },
        .{ "k5", "k5", 0, 0, 10, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(controls_source, &cases));
}
