// SPDX-License-Identifier: MIT
//! Host tests of round r35's review of html.library 1.73's flex boxes
//! (`page/flex.zig`) and of quirks mode's lines (`page/line.zig`), as
//! Chrome 159.0.8154.112 lays them out:
//!
//! - `flex-wrap: balance` breaks a flex box's items into lines as
//!   evenly filled as they can be, `flex-line-count` of them at least
//!   (Blink's `BalanceBreakFlexItemsIntoLines`), a balanced column's
//!   lines sharing its width out between them;
//! - a row's content widths hold an item of a definite basis that
//!   cannot flex at its hypothetical size, and a balanced row's are its
//!   longest balanced line (Blink's `ComputeMinMaxSizeOfRowContainer`);
//!   a wrapping column's are its lines side by side, its items as wide
//!   as their max-content contributions (`ComputeMinMaxSizeOfMultiline
//!   ColumnContainer`);
//! - `space-around` and `space-evenly` fall back to `safe center`;
//! - items aligned by their last baselines, synthesized at their ends;
//! - in quirks mode a margin makes no inline box take room on a line, a
//!   `<br>` after a picture adds no strut, and one alone on its line
//!   makes it as high as its own line height.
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
    \\<!DOCTYPE html><style>body { margin: 0; font-size: 0 } i { display: block; height: 10px } .s { margin-bottom: 10px }</style><div id=top>
    \\<div id=f1 class=s style="display: flex; flex-wrap: balance; width: 120px; gap: 10px"><i id=f1a style="width: 25px"></i><i id=f1b style="width: 25px"></i><i id=f1c style="width: 25px"></i><i id=f1d style="width: 25px"></i></div>
    \\<div id=f2 class=s style="display: flex; flex-wrap: balance; flex-line-count: 3; width: 200px"><i style="width: 50px"></i><i style="width: 50px"></i><i style="width: 50px"></i><i style="width: 50px"></i><i style="width: 50px"></i><i id=f2f style="width: 50px"></i></div>
    \\<div class=s><div id=f3 style="display: inline-flex; flex-wrap: balance; flex-line-count: 2; gap: 20px; height: 30px"><i style="width: 40px"></i><i style="width: 40px"></i><i id=f3c style="width: 40px"></i></div></div>
    \\<div id=f4 class=s style="display: flex; flex-flow: column wrap; width: max-content; height: 100px"><i style="width: 50px; flex: 0 0 100px"></i><i id=f4b style="width: 50px; flex: 0 0 100px"></i></div>
    \\<div id=f5 class=s style="display: flex; width: max-content"><i style="flex: 1 0 100px"></i></div>
    \\<div id=f6 class=s style="display: flex; width: max-content"><i style="flex: 0 1 100px; min-width: 0"><i style="width: 200px"></i></i></div>
    \\<div id=f7 class=s style="display: flex; width: 30px; justify-content: space-around"><i id=f7a style="flex: 0 0 40px"></i></div>
    \\<div id=f8 class=s style="display: flex; flex-direction: column; flex-wrap: balance; flex-line-count: 2; width: 220px; gap: 20px"><i id=f8a style="height: auto"><i style="display: inline-block; width: 100px"></i><i style="display: inline-block; width: 100px"></i></i><i id=f8b style="width: 30px"></i><i id=f8c style="width: 30px"></i></div>
    \\<div id=f9 class=s style="display: flex; align-items: last baseline; width: 100px"><i id=f9a></i><i id=f9b style="height: 30px"></i></div>
    \\<div id=f10 class=s style="display: flex; flex-wrap: wrap; align-content: space-evenly; width: 50px; height: 10px"><i style="width: 50px"></i><i id=f10b style="width: 50px"></i></div>
    \\</div>
;

/// A page in quirks mode, no doctype.
const quirks_source =
    \\<style>body { margin: 0; font-size: 0 } i { display: inline-block; width: 10px; height: 10px } .l { line-height: 30px; width: 100px }</style><div id=top>
    \\<div id=q1 class=l><i></i><span style="margin-left: 5px"></span></div>
    \\<div id=q2 class=l><i></i><br><i></i></div>
    \\<div id=q3 class=l><br></div>
    \\<div id=q4 style="line-height: 0"><br></div>
    \\<div id=q5 class=l><span style="line-height: 50px"><br></span></div>
    \\</div>
;

/// How many of the numbers of `cases` are not Chrome's, `source` laid
/// out 800 by 600 pixels.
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

test "flex-wrap: balance and flex-line-count" {
    const cases = [_]Rect{
        // Two lines of two, not three and one.
        .{ "f1b", "f1", 35, 0, 25, 10 },   .{ "f1c", "f1", 0, 20, 25, 10 },
        .{ "f1d", "f1", 35, 20, 25, 10 },
        // Three lines at least, of two each.
         .{ "f2", "f2", 0, 0, 200, 30 },
        .{ "f2f", "f2", 50, 20, 50, 10 },
        // Its width that of its longest line of the two.
         .{ "f3", "f3", 0, 0, 100, 30 },
        .{ "f3c", "f3", 0, 30, 40, 10 },
        // A column's lines share its width out: 100 pixels each at
        // first, then stretched.
          .{ "f8", "f8", 0, 0, 220, 40 },
        .{ "f8a", "f8", 0, 0, 135, 20 },   .{ "f8b", "f8", 155, 0, 30, 10 },
        .{ "f8c", "f8", 155, 30, 30, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(flex_source, &cases));
}

test "a flex box's content widths: a wrapping column's lines, a row's items that cannot flex" {
    const cases = [_]Rect{
        .{ "f4", "f4", 0, 0, 100, 100 }, .{ "f4b", "f4", 50, 0, 50, 100 },
        // Its basis, which it cannot shrink below.
        .{ "f5", "f5", 0, 0, 100, 10 },
        // Its basis, which it cannot grow past to its content's 200.
         .{ "f6", "f6", 0, 0, 100, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(flex_source, &cases));
}

test "space-around and space-evenly overflowing at the start, items by their last baselines" {
    const cases = [_]Rect{
        .{ "f7a", "f7", 0, 0, 40, 10 },
        .{ "f10b", "f10", 0, 10, 50, 10 },
        // Their ends lined up.
        .{ "f9a", "f9", 0, 20, 0, 10 },
        .{ "f9b", "f9", 0, 0, 0, 30 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(flex_source, &cases));
}

test "quirks mode: margins take no room on a line, a <br>'s own line height" {
    const cases = [_]Rect{
        .{ "q1", "q1", 0, 0, 100, 10 },
        // No strut after the picture, nor on the line of a picture alone.
        .{ "q2", "q2", 0, 0, 100, 20 },
        // A line of a `<br>` alone as high as its line height.
        .{ "q3", "q3", 0, 0, 100, 30 },
        .{ "q4", "q4", 0, 0, 800, 0 },
        .{ "q5", "q5", 0, 0, 100, 50 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesIn(quirks_source, &cases));
}
