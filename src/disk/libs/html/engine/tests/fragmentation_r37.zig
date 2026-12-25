// SPDX-License-Identifier: MIT
//! Flex containers broken across columns as Chrome 159 breaks them,
//! html.library 1.75's: in a column of flex items in more lines than
//! one, the gap and the room `justify-content` spreads above the first
//! item after a break dropped (a, b); a break `break-before` and
//! `break-after` avoid at the column's end taken before the item above
//! (c); a margin kept after a forced break (d); an item
//! pushed whole to the next column its margin cut off (e); a line but
//! the first whose first item a break is forced before, below its
//! margin, begun in the next column (g) - not one with no margin (k). A column's item whose `flex-basis` is its content's grown
//! as what it holds is broken (h); its first item pushed whole where the
//! room above it begins in a column before (i). And a block of a height
//! given that fits a column, a monolithic box first in it overflowing
//! the column, not pushed (j). Each element's `getBoundingClientRect`
//! in Chrome 159 - for one broken across columns, the rectangle that
//! joins its pieces -, in pixels across from the left of the multi-
//! column container and down from its top.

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

const page_source =
    \\<!DOCTYPE html><style>body{margin:0}.mc{columns:2;column-fill:auto;column-gap:0;width:200px;height:100px;margin-bottom:20px}.f{display:flex;flex-direction:column;flex-wrap:wrap}.f>div{width:20px}</style>
    \\<div id=a class=mc><div class=f style="row-gap:10px"><div id=a1 style="height:95px"></div><div id=a2 style="height:50px"></div></div></div>
    \\<div id=b class=mc><div class=f style="height:150px;justify-content:space-between"><div id=b1 style="height:50px"></div><div id=b2 style="height:42px"></div></div></div>
    \\<div id=c class=mc style="height:150px"><div class=f style="height:250px"><div id=c1 style="height:100px"></div><div id=c2 style="height:25px"></div><div id=c3 style="break-before:avoid;break-inside:avoid;height:75px"></div><div style="height:200px"></div></div></div>
    \\<div id=d class=mc style="columns:4"><div class=f style="height:300px"><div id=d1 style="height:150px"></div><div id=d2 style="height:100px;break-before:column;margin-top:20px"></div></div></div>
    \\<div id=e class=mc style="columns:4"><div class=f style="height:300px"><div id=e1 style="height:40px"></div><div id=e2 style="margin-top:10px"><div style="contain:size;height:80px"></div><div style="contain:size;height:30px"></div></div></div></div>
    \\<div id=g class=mc style="columns:4"><div class=f style="height:200px"><div id=g1 style="height:50px"></div><div id=g2 style="height:150px"></div><div id=g3 style="height:50px;margin-top:100px;break-before:column"></div></div></div>
    \\<div id=h class=mc style="column-fill:balance"><div style="display:flex;flex-direction:column"><div id=h1 style="flex-basis:content;height:10px"><div style="contain:size;height:50px"></div><div style="contain:size;height:100px"></div></div></div></div>
    \\<div id=i class=mc style="columns:4"><div style="height:50px"></div><div style="display:flex;flex-direction:column;height:240px;justify-content:end"><div id=i1 style="contain:size;height:50px"></div><div id=i2 style="contain:size;height:50px"></div></div></div>
    \\<div id=j class=mc style="height:75px"><div style="height:50px"></div><div id=j0 style="height:25px"><div id=j1 style="contain:size;height:50px"></div><div id=j2 style="contain:size;height:100px"></div></div></div>
    \\<div id=k class=mc><div class=f style="height:200px;width:50px"><div id=k1 style="height:100px;width:25px;break-before:column"></div><div id=k2 style="height:100px;width:25px;break-before:column"></div><div id=k3 style="height:50px;width:25px;break-before:column"></div><div id=k4 style="height:150px;width:25px"></div></div></div>
;

/// Chrome 159's rectangles.
const cases = [_]Case{
    .{ "a1", "a", 0, 0, 20, 95 },
    .{ "a2", "a", 100, 0, 20, 50 },
    .{ "b1", "b", 0, 0, 20, 50 },
    .{ "b2", "b", 100, 0, 20, 42 },
    .{ "c1", "c", 0, 0, 20, 100 },
    .{ "c2", "c", 100, 0, 20, 25 },
    .{ "c3", "c", 100, 25, 20, 75 },
    .{ "d1", "d", 0, 0, 70, 100 },
    .{ "d2", "d", 100, 0, 70, 100 },
    .{ "e1", "e", 0, 0, 20, 40 },
    .{ "e2", "e", 50, 0, 70, 100 },
    .{ "g1", "g", 0, 0, 20, 50 },
    .{ "g2", "g", 0, 0, 70, 100 },
    .{ "g3", "g", 125, 0, 20, 50 },
    .{ "h1", "h", 0, 0, 200, 100 },
    .{ "i1", "i", 100, 0, 50, 50 },
    .{ "i2", "i", 100, 50, 50, 50 },
    .{ "j0", "j", 0, 50, 100, 25 },
    .{ "j1", "j", 0, 50, 100, 50 },
    .{ "j2", "j", 100, 0, 100, 100 },
    .{ "k1", "k", 0, 0, 25, 100 },
    .{ "k2", "k", 100, 0, 25, 100 },
    .{ "k3", "k", 25, 0, 25, 50 },
    .{ "k4", "k", 25, 0, 125, 100 },
};

test "flex containers broken across columns as Chrome 159 breaks them (1.75)" {
    var laid = try Laid.init(page_source);
    defer laid.deinit();
    try laid.page.layOut(800, 1200);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid));
}

test "flex containers broken across columns laid out again at another width as they were laid out first (1.75)" {
    var laid = try Laid.init(page_source);
    defer laid.deinit();
    try laid.page.layOut(800, 1200);
    try laid.page.layOut(300, 1200);
    try laid.page.layOut(800, 1200);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid));
}

/// An element, the multi-column container it is measured from, and its
/// rectangle in Chrome from that one's border box: across, down, wide,
/// high.
const Case = struct { []const u8, []const u8, f64, f64, f64, f64 };

/// How many of the rectangles of `cases` are not Chrome's.
fn mismatches(laid: *Laid) !usize {
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(laid.doc.public.node, c[0]) orelse return error.NoSuchElement;
        const m = tree.findId(laid.doc.public.node, c[1]) orelse return error.NoSuchElement;
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        const mb = laid.page.nodeBox(m) orelse return error.NoBox;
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

/// A page and its document, laid out on the host's fonts.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: *page_tests.HostStyler,
    fixed: *seam.Fixed,

    fn init(source: []const u8) !Laid {
        const styler = try testing.allocator.create(page_tests.HostStyler);
        errdefer testing.allocator.destroy(styler);
        styler.* = .{};
        const fixed = try testing.allocator.create(seam.Fixed);
        errdefer testing.allocator.destroy(fixed);
        fixed.* = .{};
        const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
        errdefer doc.destroy();
        const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
            .styler = styler.styler(),
            .fonts = fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        return .{ .doc = doc, .page = page, .styler = styler, .fixed = fixed };
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        testing.allocator.destroy(laid.fixed);
        testing.allocator.destroy(laid.styler);
    }
};
