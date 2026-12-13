// SPDX-License-Identifier: MIT
//! Columns as Chrome 159 breaks them, html.library 1.62's: a margin at
//! the end of a block broken where a column ends truncated, the flow
//! after it in the column the block's content ended in; a box positioned
//! absolutely in a box in the columns broken across them, one whose
//! containing block is the multi-column container left whole; a
//! multi-column container in another's flow broken across its columns,
//! its own laid out in rows there; a grid item stretched down its row
//! stretched again to the row grown by what is pushed in it; and a
//! table's row groups as high as their `height` makes them. Each
//! element's `getBoundingClientRect` in Chrome 159 - for a box broken
//! across columns, the rectangle that joins its pieces -, in pixels
//! across from the left of the box it is measured from and down from its
//! top.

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

test "a margin truncated at a break, a box positioned absolutely broken across the columns, a multi-column container broken across another's in rows, a grid item stretched again to its grown row, row groups of a set height - as Chrome 159 lays them out" {
    const cases = [_]Case{
        .{ "a1", "m1", 0, 0, 100, 60 },
        .{ "b1", "m1", 0, 0, 200, 100 },
        .{ "b1a", "m1", 100, 0, 100, 30 },
        .{ "c1", "m1", 100, 60, 100, 20 },
        .{ "a2", "m2", 0, 0, 200, 10 },
        .{ "p2", "m2", 0, 0, 50, 160 },
        .{ "n3", "m3", 0, 0, 200, 100 },
        .{ "n3a", "m3", 0, 40, 50, 20 },
        .{ "n3z", "m3", 100, 60, 50, 20 },
        .{ "g4a", "m4", 0, 0, 125, 100 },
        .{ "g4b", "m4", 25, 0, 125, 100 },
        .{ "g4c", "m4", 100, 0, 150, 100 },
        .{ "r6", "m6", 0, 0, 100, 20 },
        .{ "p6", "m6", 0, 0, 150, 100 },
        .{ "t5", "m5", 0, 0, 0, 300 },
        .{ "b5a", "m5", 0, 0, 0, 200 },
        .{ "b5b", "m5", 0, 200, 0, 100 },
        .{ "t6", "m5", 0, 300, 0, 100 },
        .{ "b6", "m5", 0, 300, 0, 100 },
        .{ "r6a", "m5", 0, 300, 0, 25 },
        .{ "r6b", "m5", 0, 325, 0, 75 },
        .{ "t7", "m5", 0, 400, 0, 100 },
        .{ "b7", "m5", 0, 400, 0, 100 },
        .{ "r7a", "m5", 0, 400, 0, 75 },
        .{ "r7b", "m5", 0, 475, 0, 25 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } table { border-spacing: 0 } td { padding: 0 }</style>
        \\<div class=mc id=m1><div id=a1 style="height: 60px"></div><div id=b1 style="margin-bottom: 30px"><div style="contain: size; height: 30px"></div><div id=b1a style="contain: size; height: 30px"></div></div><div id=c1 style="height: 20px"></div></div>
        \\<div class=mc id=m2 style="columns: 2; column-fill: balance; height: auto"><div id=a2 style="height: 20px"></div><div id=p2 style="position: absolute; top: 0; left: 0; width: 50px; height: 160px"></div></div>
        \\<div class=mc id=m3><div style="height: 40px"></div><div id=n3 style="columns: 2; column-gap: 0; column-fill: auto"><div id=n3a style="contain: size; height: 20px"></div><div style="contain: size; height: 20px"></div><div style="contain: size; height: 20px"></div><div style="contain: size; height: 20px"></div><div style="contain: size; height: 20px"></div><div style="contain: size; height: 20px"></div><div style="contain: size; height: 20px"></div><div style="contain: size; height: 20px"></div><div style="contain: size; height: 20px"></div><div id=n3z style="contain: size; height: 20px"></div></div></div>
        \\<div class=mc id=m4><div style="display: grid; grid-template-areas: 'a b' 'c c'; grid-template-columns: 25px 25px"><div id=g4b style="grid-area: b; line-height: 0"><div style="height: 30px"></div><div style="contain: size; height: 90px"></div></div><div id=g4a style="grid-area: a"></div><div id=g4c style="grid-area: c; height: 20px"></div></div></div>
        \\<div class=mc id=m6><div id=r6 style="position: relative; height: 20px"><div id=p6 style="position: absolute; top: 10px; left: 0; width: 50px; height: 150px"></div></div></div>
        \\<div id=m5><table id=t5 style="height: 300px"><tbody id=b5a style="height: 100px"><tr><td></td></tr></tbody><tbody id=b5b style="height: 50px"><tr><td></td></tr></tbody></table><table id=t6><tbody id=b6 style="height: 100px"><tr id=r6a><td style="height: 10px"></td></tr><tr id=r6b><td style="height: 30px"></td></tr></tbody></table><table id=t7><tbody id=b7 style="height: 100px"><tr id=r7a><td><div style="height: 30px"></div></td></tr><tr id=r7b><td><div style="height: 10px"></div></td></tr></tbody></table></div>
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
