// SPDX-License-Identifier: MIT
//! Multi-column Layout 2's rows of columns as Chrome 159 lays them out,
//! html.library 1.63's (`columns.zig`'s `Set.layRows`): `column-height`
//! giving the columns their height and making a multi-column container
//! alone, `column-wrap` putting more columns than fit in rows below -
//! `row-gap` apart, `normal` 1em - or beside the last (`nowrap`), the last
//! row balanced, rows ended by forced breaks balanced, a spanner pushed
//! to the next row where it does not fit, the rows of a container broken
//! by one it is in, and a spanner after rows without a height put where
//! Blink's column height of -1 puts it: each element's
//! `getBoundingClientRect` in Chrome - for a box broken across columns,
//! the rectangle that joins its pieces -, in pixels across from the left
//! of the multi-column container it is in and down from its top.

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

test "rows of columns as Chrome 159 lays them out (1.63): column-height in rows a row-gap apart, nowrap's columns beside the last, the last row balanced and the container to its row's end, rows of forced breaks balanced, a spanner in the next row, column-height alone, a spanner after rows of no height, a height less than column-height, rows of the height given, rows broken by an outer container's columns" {
    const cases = [_]Case{
        .{ "m1", "m1", 0, 0, 200, 110 },
        .{ "a1", "m1", 0, 0, 200, 110 },
        .{ "m2", "m2", 0, 0, 200, 50 },
        .{ "a2", "m2", 0, 0, 400, 50 },
        .{ "m3", "m3", 0, 0, 200, 50 },
        .{ "a3", "m3", 0, 0, 200, 30 },
        .{ "m4", "m4", 0, 0, 200, 160 },
        .{ "a4", "m4", 0, 0, 100, 10 },
        .{ "b4", "m4", 100, 0, 100, 20 },
        .{ "c4", "m4", 0, 55, 100, 30 },
        .{ "d4", "m4", 100, 55, 100, 40 },
        .{ "e4", "m4", 0, 110, 200, 5 },
        .{ "m5", "m5", 0, 0, 200, 110 },
        .{ "a5", "m5", 0, 0, 200, 10 },
        .{ "s5", "m5", 0, 30, 200, 25 },
        .{ "b5", "m5", 0, 60, 200, 40 },
        .{ "m6", "m6", 0, 0, 200, 100 },
        .{ "a6", "m6", 0, 0, 200, 100 },
        .{ "m7", "m7", 0, 0, 200, 86 },
        .{ "a7", "m7", 0, 0, 200, 30 },
        .{ "s7", "m7", 0, 36, 200, 20 },
        .{ "b7", "m7", 0, 56, 200, 30 },
        .{ "m8", "m8", 0, 0, 200, 30 },
        .{ "a8", "m8", 0, 0, 200, 190 },
        .{ "m9", "m9", 0, 0, 200, 50 },
        .{ "a9", "m9", 0, 0, 200, 110 },
        .{ "m10", "m10", 0, 0, 200, 100 },
        .{ "n10", "m10", 0, 0, 200, 100 },
        .{ "a10", "m10", 0, 0, 200, 95 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; width: 200px; margin-bottom: 10px; position: relative } .s { column-span: all; height: 20px } .b { break-after: column }</style>
        \\<div class=mc id=m1 style="column-height: 50px"><div id=a1 style="height: 200px"></div></div>
        \\<div class=mc id=m2 style="column-height: 50px; column-wrap: nowrap"><div id=a2 style="height: 200px"></div></div>
        \\<div class=mc id=m3 style="column-height: 50px"><div id=a3 style="height: 60px"></div></div>
        \\<div class=mc id=m4 style="column-height: 50px; row-gap: 5px"><div id=a4 class=b style="height: 10px"></div><div id=b4 class=b style="height: 20px"></div><div id=c4 class=b style="height: 30px"></div><div id=d4 class=b style="height: 40px"></div><div id=e4 style="height: 10px"></div></div>
        \\<div class=mc id=m5 style="column-height: 20px"><div id=a5 style="height: 20px"></div><div id=s5 class=s style="height: 25px"></div><div id=b5 style="height: 60px"></div></div>
        \\<div class=mc id=m6 style="column-height: 40px; columns: auto / 40px; row-gap: 20px"><div id=a6 style="height: 80px"></div></div>
        \\<div class=mc id=m7 style="column-wrap: wrap"><div id=a7 style="height: 60px"></div><div id=s7 class=s></div><div id=b7 style="height: 60px"></div></div>
        \\<div class=mc id=m8 style="column-height: 50px; height: 30px"><div id=a8 style="height: 200px"></div></div>
        \\<div class=mc id=m9 style="column-wrap: wrap; height: 50px; column-fill: auto"><div id=a9 style="height: 170px"></div></div>
        \\<div class=mc id=m10 style="columns: 2; column-fill: auto; height: 100px; width: 200px"><div id=n10 class=mc style="column-height: 25px; column-fill: auto; width: auto; margin: 0"><div id=a10 style="height: 300px"></div></div></div>
    , &cases));
}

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
