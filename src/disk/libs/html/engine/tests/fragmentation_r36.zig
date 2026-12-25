// SPDX-License-Identifier: MIT
//! Tables broken across columns as Chrome 159 breaks them, html.library
//! 1.74's: a header row group that avoids breaks inside it (`break-
//! inside: avoid`) shown again at the top of each column after the
//! first the table is broken into, what follows the break below it and
//! the border spacing; a footer that avoids them at the end of each
//! column before the last, what the break leaves above it; a plain
//! header shown once. Each row's `getBoundingClientRect` in Chrome 159 -
//! for a row broken across columns, the rectangle that joins its
//! pieces -, in pixels across from the left of the multi-column
//! container and down from its top. And the columns laid out again at
//! another width as they were laid out first.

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

/// A table with a repeated header, one with a header and a footer, one
/// with border spacing down it, one with a plain header.
const page_source =
    \\<!DOCTYPE html><style>body{margin:0}.mc{columns:4;column-fill:auto;column-gap:0;width:400px;height:100px;margin-bottom:20px}table{border-spacing:0;width:100%}td{padding:0}td>div{height:30px}thead td>div{height:20px}tfoot td>div{height:15px}</style>
    \\<div id=a class=mc><table><thead style="break-inside:avoid"><tr id=ah><td><div></div></td></tr></thead><tbody><tr id=a1><td><div></div></td></tr><tr id=a2><td><div></div></td></tr><tr id=a3><td><div></div></td></tr><tr id=a4><td><div></div></td></tr><tr id=a5><td><div></div></td></tr></tbody></table></div>
    \\<div id=b class=mc><table><thead style="break-inside:avoid"><tr><td><div></div></td></tr></thead><tfoot style="break-inside:avoid"><tr><td><div></div></td></tr></tfoot><tbody><tr id=b1><td><div></div></td></tr><tr id=b2><td><div></div></td></tr><tr id=b3><td><div></div></td></tr><tr id=b4><td><div></div></td></tr><tr id=b5><td><div></div></td></tr></tbody></table></div>
    \\<div id=c class=mc><table style="border-spacing:0 10px"><thead style="break-inside:avoid"><tr><td><div></div></td></tr></thead><tbody><tr id=c1><td><div></div></td></tr><tr id=c2><td><div></div></td></tr><tr id=c3><td><div></div></td></tr><tr id=c4><td><div></div></td></tr></tbody></table></div>
    \\<div id=d class=mc><table><thead><tr><td><div></div></td></tr></thead><tbody><tr id=d1><td><div></div></td></tr><tr id=d2><td><div></div></td></tr><tr id=d3><td><div></div></td></tr><tr id=d4><td><div></div></td></tr></tbody></table></div>
;

/// Chrome 159's rectangles.
const cases = [_]Case{
    .{ "ah", "a", 0, 0, 100, 20 },
    .{ "a1", "a", 0, 20, 100, 30 },
    .{ "a2", "a", 0, 50, 100, 30 },
    .{ "a3", "a", 0, 20, 200, 80 },
    .{ "a4", "a", 100, 30, 100, 30 },
    .{ "a5", "a", 100, 60, 100, 30 },
    .{ "b1", "b", 0, 20, 100, 30 },
    .{ "b2", "b", 0, 50, 100, 30 },
    .{ "b3", "b", 0, 20, 200, 65 },
    .{ "b4", "b", 100, 45, 100, 30 },
    .{ "b5", "b", 100, 20, 200, 65 },
    .{ "c1", "c", 0, 40, 100, 30 },
    .{ "c2", "c", 0, 30, 200, 70 },
    .{ "c3", "c", 100, 50, 100, 30 },
    .{ "c4", "c", 100, 30, 200, 70 },
    .{ "d1", "d", 0, 20, 100, 30 },
    .{ "d2", "d", 0, 50, 100, 30 },
    .{ "d3", "d", 0, 0, 200, 100 },
    .{ "d4", "d", 100, 10, 100, 30 },
};

test "a table's header and footer that avoid breaks inside them shown again in each column the table is broken into, the border spacing below and above them - as Chrome 159 breaks it (1.74)" {
    var laid = try Laid.init(page_source);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid));
}

test "tables with headers and footers shown again laid out again at another width as they were laid out first (1.74)" {
    var laid = try Laid.init(page_source);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    try laid.page.layOut(300, 600);
    try laid.page.layOut(800, 600);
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
