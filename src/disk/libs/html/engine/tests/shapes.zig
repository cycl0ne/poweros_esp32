// SPDX-License-Identifier: MIT
//! Host tests of html.library 1.73's shapes floats wrap their lines
//! around (`page/shape.zig`'s `Exclusion`), as Chrome 159 wraps them -
//! Blink's `ShapeOutsideInfo` and its line layout opportunities:
//!
//! - a polygon's edge that only touches a line's band at one end takes
//!   no room from it (`ClippedEdgeXRange`);
//! - a line too wide beside a shape tries again a pixel lower at a time
//!   (`block_delta`), and is laid out again at its own height where the
//!   room at that height is otherwise (`use_new_size`);
//! - a box's rounded corners, `inset()`'s radii made to fit, `circle()`,
//!   a vertical writing mode's corners turned into its frame;
//! - `shape-margin`'s percentage of the containing block's width;
//! - a gradient's alpha, `path()` and `shape()` filled into pixels
//!   (`RasterShape`).
//!
//! Each element's box measured from its container's in Chrome 159.0.8154.112.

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

/// An element, the container it is measured from, its place in Chrome
/// from that container's border box - across and down -, and whether
/// the place down is asked (not where it hangs on the font's measures).
const Case = struct { []const u8, []const u8, f64, f64, bool };

const page_source =
    \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .c { display: flow-root; width: 220px; line-height: 0; margin-bottom: 10px } .f { float: left; width: 200px; height: 200px } i { display: inline-block; width: 90px; height: 20px }</style>
    \\<div class=c id=c1><div class=f style="shape-outside: polygon(0 40px, 120px 40px, 120px 80px, 80px 80px, 80px 120px, 0 120px)"></div><i id=a1></i><i id=a2></i><i id=a3></i><i id=a4></i><i id=a5></i><i id=a6></i><i id=a7></i></div>
    \\<div class=c id=c2 style="width: 300px; height: 100px"><div class=f style="width: 100px; height: 100px; shape-outside: circle(70.710678px at 0px 0px)"></div><i id=b1 style="width: 250px"></i></div>
    \\<div class=c id=c3 style="width: 200px"><div style="float: left; shape-outside: border-box; border-radius: 50%; width: 40px; height: 40px; padding: 20px; border: 20px solid"></div><i id=d1 style="width: 60px; height: 24px"></i><i id=d2 style="width: 60px; height: 36px"></i><i id=d3 style="width: 60px; height: 36px"></i><i id=d4 style="width: 60px; height: 24px"></i></div>
    \\<div class=c id=c4 style="width: 200px"><div class=f style="width: 100px; height: 100px; shape-outside: linear-gradient(to bottom, black 50%, transparent 50%)"></div><i id=e1 style="width: 150px; height: 50px"></i><i id=e2 style="width: 150px; height: 50px"></i></div>
    \\<div class=c id=c5 style="width: 200px"><div class=f style="width: 100px; height: 100px; shape-outside: path('M 0 0 L 60 0 L 60 50 L 0 50 Z')"></div><i id=g1 style="width: 120px; height: 50px"></i><i id=g2 style="width: 120px; height: 50px"></i></div>
    \\<div class=c id=c6 style="width: 200px"><div class=f style="width: 100px; height: 100px; shape-outside: shape(from 0px 0px, line to 30px 0px, line to 30px 100px, line to 0px 100px, close)"></div><i id=h1 style="width: 150px; height: 50px"></i></div>
    \\<div class=c id=c7 style="width: 400px"><div class=f style="width: 100px; height: 100px; shape-outside: inset(0 50px 0 0); shape-margin: 10%"></div><i id=j1 style="width: 100px; height: 20px"></i></div>
    \\<div class=c id=c8 style="width: 200px"><div class=f style="width: 100px; height: 100px; shape-outside: inset(0 0 0 0 round 0 80px 80px 0)"></div><i id=k1 style="width: 50px; height: 10px"></i><i id=k2 style="width: 50px; height: 10px"></i></div>
    \\<div class=c id=c9 style="writing-mode: vertical-rl; inline-size: 200px; height: auto"><div style="float: left; shape-outside: border-box; border-bottom-right-radius: 50%; inline-size: 40px; block-size: 40px; padding: 20px; border: 20px solid; margin: 20px"></div><i id=m1 style="inline-size: 200px; block-size: 20px"></i><i id=m2 style="inline-size: 60px; block-size: 24px"></i><i id=m3 style="inline-size: 60px; block-size: 36px"></i></div>
;

/// How many of the places of `cases` are not Chrome's, `page_source`
/// laid out 800 by 600 pixels.
fn mismatches(cases: []const Case) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, page_source, .{})).doc;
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
        const got = [2]i32{ r.x - mb.x, r.y - mb.y };
        const names = [2][]const u8{ "x", "y" };
        for (got, [2]f64{ c[2], c[3] }, names, 0..) |g, want, name, i| {
            if (i == 1 and !c[4]) continue;
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}

test "a polygon's edge that only touches a line's band at an end takes no room from it" {
    const cases = [_]Case{
        .{ "a1", "c1", 0, 0, true },    .{ "a2", "c1", 90, 0, true },
        .{ "a3", "c1", 0, 20, true },   .{ "a4", "c1", 90, 20, true },
        .{ "a5", "c1", 120, 40, true }, .{ "a6", "c1", 120, 60, true },
        // The edge down at 120px ends at 80px, where this line begins.
        .{ "a7", "c1", 80, 80, true },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(&cases));
}

test "a line too wide beside a shape goes a pixel lower at a time, and is laid out again at its height" {
    const cases = [_]Case{
        // Down the circle to where it leaves 250px.
        .{ "b1", "c2", 50, 50, true },
        // The first line tried with two boxes 36px high, then again
        // with one 24px high beside the round corner.
        .{ "d1", "c3", 108, 0, true },
        .{ "d2", "c3", 120, 24, true },
        .{ "d3", "c3", 120, 60, true },
        .{ "d4", "c3", 108, 96, true },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(&cases));
}

test "a gradient, path() and shape() are filled into pixels the lines wrap around" {
    const cases = [_]Case{
        .{ "e1", "c4", 0, 50, true }, .{ "e2", "c4", 0, 100, true },
        .{ "g1", "c5", 60, 0, true }, .{ "g2", "c5", 0, 50, true },
        .{ "h1", "c6", 30, 0, true },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(&cases));
}

test "shape-margin's percentage, inset()'s radii made to fit, corners turned into a vertical frame" {
    const cases = [_]Case{
        // 10% of the container's 400px.
        .{ "j1", "c7", 90, 0, true },
        // The right corners' 80px radii made 50px.
        .{ "k1", "c8", 80, 0, true },
        .{ "k2", "c8", 130, 0, true },
        // `border-bottom-right-radius` is the frame's bottom left.
        .{ "m1", "c9", 192, 0, false },
        .{ "m2", "c9", 190, 0, false },
        .{ "m3", "c9", 184, 0, false },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(&cases));
}
