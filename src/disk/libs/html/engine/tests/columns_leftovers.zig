// SPDX-License-Identifier: MIT
//! Columns as Chrome 159 breaks them, html.library 1.69's: `column-fill:
//! auto` where nothing holds the columns in, its first column holding
//! all but what a forced break moves on; the static position of a box
//! positioned absolutely, its containing block outside the container, in
//! the column that shows it; a monolithic box of no height at a column's
//! end left in that column, what it holds overflowing it there; a
//! multi-column container in another's flow broken where all it may
//! break at is avoided; a float pushed whole to the next column, the
//! flow beside it in the column before not shunning it; and columns a
//! pixel high at the least. Each element's `getBoundingClientRect` in
//! Chrome 159 - for a box broken across columns, the rectangle that joins
//! its pieces -, in pixels across from the left of the multi-column
//! container it is in and down from its top.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

test "columns filled where nothing holds them in, a static position in its column, a box of no height at a column's end, a container in another's broken where breaks are avoided, a float pushed whole, columns a pixel high - as Chrome 159 lays them out" {
    const cases = [_]Case{
        .{ "a1", "m1", 0, 0, 100, 30 },
        .{ "b1", "m1", 0, 30, 100, 30 },
        .{ "c1", "m1", 100, 0, 100, 30 },
        .{ "p2", "m2", 100, 50, 20, 20 },
        .{ "q2", "m2", 100, 50, 100, 10 },
        .{ "z3", "m3", 0, 50, 100, 0 },
        .{ "z3a", "m3", 0, 50, 100, 25 },
        .{ "t3", "m3", 100, 0, 100, 100 },
        .{ "n4", "m4", 0, 0, 200, 100 },
        .{ "n4a", "m4", 0, 0, 200, 100 },
        .{ "f5", "m5", 50, 0, 50, 70 },
        .{ "r5", "m5", 0, 50, 50, 50 },
        .{ "f6", "m6", 0, 0, 200, 1 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; width: 200px; margin-bottom: 10px }</style>
        \\<div class=mc id=m1><div id=a1 style="height: 30px"></div><div id=b1 style="height: 30px"></div><div id=c1 style="height: 30px; break-before: column"></div></div>
        \\<div id=w2 style="position: relative"><div class=mc id=m2 style="height: 100px"><div style="height: 150px"></div><div id=p2 style="position: absolute; width: 20px; height: 20px"></div><div id=q2 style="height: 10px"></div></div></div>
        \\<div class=mc id=m3 style="height: 50px"><div style="height: 50px"></div><div id=z3 style="contain: size; height: 0"><div id=z3a style="height: 25px"></div></div><div id=t3 style="contain: size; height: 100px"></div></div>
        \\<div class=mc id=m4 style="column-fill: balance; height: 100px"><div id=n4 style="columns: 2; column-gap: 0"><div id=n4a style="height: 400px; break-inside: avoid"></div></div></div>
        \\<div class=mc id=m5 style="columns: 3; width: 150px; height: 100px"><div style="height: 50px"></div><div id=f5 style="float: left; width: 50px; height: 70px; contain: size"></div><div id=r5 style="display: flow-root; width: 50px; height: 50px"></div></div>
        \\<div class=mc id=m6 style="columns: 10; height: 0"><div id=f6 style="float: left; width: 100%; height: 10px"></div></div>
    , &cases));
}

/// An element, the box it is measured from, and its rectangle in Chrome
/// from that box's border box: across, down, wide, high.
const Case = struct { []const u8, []const u8, f64, f64, f64, f64 };

/// How many of the rectangles of `cases` are not Chrome's, the page
/// `source` laid out 800 by 600 pixels.
fn mismatches(source: []const u8, cases: []const Case) !usize {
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
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}
