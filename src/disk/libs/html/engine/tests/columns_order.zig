// SPDX-License-Identifier: MIT
//! Columns as Chrome 159 breaks them, html.library 1.63's: a spanner
//! after what overflows the blocks before it moved below that, what
//! follows a block whose height ends above a spanner in it moved below
//! the spanner (`columns.zig`'s `Order`); a table broken between its
//! captions ending its piece, and those of the boxes it is in, with the
//! caption above the break (`Pusher.tail`); a grid's item in a row below
//! the one broken - an item spanning both - moved down as far as the
//! row above grew, the spanning item stretched again (`Pusher.below`):
//! each element's `getBoundingClientRect` in Chrome - for a box broken
//! across columns, the rectangle that joins its pieces -, in pixels
//! across from the left of the multi-column container it is in and down
//! from its top.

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

test "a spanner below what overflows the blocks before it, what follows a block of no height that holds one below it, a table's piece ending with its caption above the break, a grid's item in the row below the one broken moved down as far as that grew and the item spanning both stretched again, as Chrome 159 lays them out (1.63)" {
    const cases = [_]Case{
        .{ "m1", "m1", 0, 0, 100, 100 },
        .{ "a1", "m1", 0, 0, 100, 30 },
        .{ "s1", "m1", 0, 30, 100, 50 },
        .{ "b1", "m1", 0, 80, 100, 20 },
        .{ "m2", "m2", 0, 0, 100, 100 },
        .{ "h2", "m2", 0, 0, 25, 20 },
        .{ "a2", "m2", 0, 0, 100, 50 },
        .{ "b2", "m2", 0, 20, 25, 20 },
        .{ "s2", "m2", 0, 50, 100, 50 },
        .{ "m3", "m3", 0, 0, 100, 150 },
        .{ "r3", "m3", 0, 0, 100, 100 },
        .{ "t3", "m3", 0, 0, 100, 100 },
        .{ "c3", "m3", 0, 80, 50, 20 },
        .{ "d3", "m3", 50, 0, 50, 100 },
        .{ "m4", "m4", 0, 0, 100, 100 },
        .{ "b4", "m4", 25, 0, 75, 100 },
        .{ "a4", "m4", 0, 0, 75, 100 },
        .{ "c4", "m4", 75, 50, 25, 20 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; width: 100px; margin-bottom: 10px; position: relative } .s { column-span: all; height: 50px } .g { display: grid; grid-template-areas: 'a b' 'a c'; grid-template-columns: 25px 25px }</style>
        \\<div class=mc id=m1><div id=h1 style="height: 0"><div id=a1 style="height: 60px"></div><div id=s1 class=s></div></div><div id=b1 style="height: 40px"></div></div>
        \\<div class=mc id=m2 style="columns: 4"><div id=h2 style="height: 20px"><div style="height: 40px"></div><div id=a2 style="height: 160px"></div></div><div id=b2 style="height: 20px"></div><div id=s2 class=s></div></div>
        \\<div class=mc id=m3 style="column-fill: auto; height: 150px"><div style="height: 80px"></div><div id=r3><div id=t3 style="display: table"><div id=c3 style="display: table-caption; height: 20px"></div><div id=d3 style="display: table-caption; margin-top: 200px; contain: size; width: 50px; height: 100px"></div></div></div></div>
        \\<div class=mc id=m4 style="column-fill: auto; height: 100px"><div class=g><div id=b4 style="grid-area: b"><div style="height: 30px"></div><div style="height: 50px; break-before: column"></div></div><div id=a4 style="grid-area: a"></div><div id=c4 style="grid-area: c; height: 20px"></div></div></div>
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
