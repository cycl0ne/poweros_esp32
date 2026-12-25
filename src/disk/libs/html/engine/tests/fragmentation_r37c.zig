// SPDX-License-Identifier: MIT
//! Boxes broken across columns as Chrome 159 breaks them, html.library
//! 1.75's (the review of its flex fragmentation): a multi-column
//! container in a column that holds nothing broken as an empty block,
//! not monolithic (a); a first child below its container's block-start
//! padding pushed whole to the next column, a break before it taken as
//! a last resort - in a block (b), a row of flex items (c) and a column
//! of them (e) -, not where balanced columns would be shortened by it
//! (f); and a last child that ends right at the column's end in a block
//! of a height given that goes on, kept in that column (d). Each
//! element's `getBoundingClientRect` in Chrome 159 - for one broken
//! across columns, the rectangle that joins its pieces -, in pixels
//! across from the left of the multi-column container and down from its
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

const page_source =
    \\<!DOCTYPE html><style>body{margin:0}.mc{columns:4;column-fill:auto;column-gap:0;width:400px;height:100px;margin-bottom:20px}.mc div{width:20px}</style>
    \\<div id=a class=mc style="columns:2;width:200px"><div id=a1 style="height:60px"></div><div id=a2 style="height:150px;columns:2;column-fill:auto"></div></div>
    \\<div id=b class=mc><div id=b0 style="padding-top:85px"><div id=b1 style="contain:size;height:50px"></div></div></div>
    \\<div id=c class=mc><div id=c0 style="padding-top:85px;height:200px;display:flex"><div id=c1 style="contain:size;height:50px"></div><div id=c2 style="contain:size;height:50px"></div></div></div>
    \\<div id=d class=mc style="columns:3;width:300px"><div id=d0 style="height:270px"><div id=d1 style="height:90px"></div><div id=d2 style="contain:size;height:50px"></div><div id=d3 style="contain:size;height:50px"></div></div></div>
    \\<div id=e class=mc><div id=e0 style="padding-top:85px;display:flex;flex-direction:column"><div id=e1 style="contain:size;height:50px"></div><div id=e2 style="contain:size;height:50px"></div></div></div>
    \\<div id=f class=mc style="columns:2;width:200px;column-fill:balance;height:auto"><div id=f0 style="padding:25px 0"><div id=f1 style="contain:size;height:50px"></div></div></div>
;

/// Chrome 159's rectangles.
const cases = [_]Case{
    .{ "a1", "a", 0, 0, 20, 60 },
    .{ "a2", "a", 0, 0, 220, 100 },
    .{ "b0", "b", 0, 0, 120, 100 },
    .{ "b1", "b", 100, 0, 20, 50 },
    .{ "c0", "c", 0, 0, 220, 100 },
    .{ "c1", "c", 100, 0, 10, 50 },
    .{ "c2", "c", 110, 0, 10, 50 },
    .{ "d0", "d", 0, 0, 220, 100 },
    .{ "d1", "d", 0, 0, 20, 90 },
    .{ "d2", "d", 100, 0, 20, 50 },
    .{ "d3", "d", 100, 50, 20, 50 },
    .{ "e0", "e", 0, 0, 120, 100 },
    .{ "e1", "e", 100, 0, 20, 50 },
    .{ "e2", "e", 100, 50, 20, 50 },
    .{ "f0", "f", 0, 0, 20, 100 },
    .{ "f1", "f", 0, 25, 20, 50 },
};

test "boxes broken across columns as Chrome 159 breaks them (1.75 review)" {
    var laid = try Laid.init(page_source);
    defer laid.deinit();
    try laid.page.layOut(800, 1200);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid));
}

test "boxes broken across columns laid out again at another width as they were laid out first (1.75 review)" {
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
