// SPDX-License-Identifier: MIT
//! Nested multi-column containers and tables broken across them as
//! Chrome 159 lays them out, html.library 1.74's review: a container
//! three deep, the rows of the innermost each as high as the column of
//! the one around it that shows it - that one's last row balanced lower
//! than its first (`columns.Rows.between`); a table whose header is
//! shown again balanced at once, the header's room in each column after
//! the first counted (`columns.Ahead`), in a container and in one
//! nested in another. Each element's `getBoundingClientRect` in Chrome
//! 159, in pixels across from the left of the outermost container and
//! down from its top.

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
    \\<!DOCTYPE html><style>body{margin:0}.mc{columns:2;column-gap:0}table{border-spacing:0;width:100%}td{padding:0}</style>
    \\<div id=m1 class=mc style="width:400px"><div class=mc><div class=mc><div id=d0 style="height:10px"></div><div id=d1 style="height:10px"></div><div id=d2 style="height:10px"></div><div id=d3 style="height:10px"></div><div id=d4 style="height:10px"></div><div id=d5 style="height:10px"></div><div id=d6 style="height:10px"></div><div id=d7 style="height:10px"></div><div id=d8 style="height:10px"></div><div id=d9 style="height:10px"></div><div id=d10 style="height:10px"></div><div id=d11 style="height:10px"></div><div id=d12 style="height:10px"></div><div id=d13 style="height:10px"></div><div id=d14 style="height:10px"></div><div id=d15 style="height:10px"></div><div id=d16 style="height:10px"></div><div id=d17 style="height:10px"></div><div id=d18 style="height:10px"></div><div id=d19 style="height:10px"></div><div id=d20 style="height:10px"></div><div id=d21 style="height:10px"></div><div id=d22 style="height:10px"></div><div id=d23 style="height:10px"></div><div id=d24 style="height:10px"></div><div id=d25 style="height:10px"></div><div id=d26 style="height:10px"></div><div id=d27 style="height:10px"></div><div id=d28 style="height:10px"></div><div id=d29 style="height:10px"></div><div id=d30 style="height:10px"></div><div id=d31 style="height:10px"></div><div id=d32 style="height:10px"></div><div id=d33 style="height:10px"></div><div id=d34 style="height:10px"></div><div id=d35 style="height:10px"></div><div id=d36 style="height:10px"></div><div id=d37 style="height:10px"></div><div id=d38 style="height:10px"></div><div id=d39 style="height:10px"></div></div></div></div>
    \\<div id=m2 class=mc style="width:200px"><table><thead style="break-inside:avoid"><tr id=rh><td><div style="height:20px"></div></td></tr></thead><tbody><tr id=r0><td><div style="height:30px"></div></td></tr><tr id=r1><td><div style="height:30px"></div></td></tr><tr id=r2><td><div style="height:30px"></div></td></tr><tr id=r3><td><div style="height:30px"></div></td></tr><tr id=r4><td><div style="height:30px"></div></td></tr><tr id=r5><td><div style="height:30px"></div></td></tr><tr id=r6><td><div style="height:30px"></div></td></tr><tr id=r7><td><div style="height:30px"></div></td></tr><tr id=r8><td><div style="height:30px"></div></td></tr><tr id=r9><td><div style="height:30px"></div></td></tr></tbody></table></div>
    \\<div id=m3 class=mc style="width:400px"><div class=mc><table><thead style="break-inside:avoid"><tr><td><div style="height:20px"></div></td></tr></thead><tbody><tr id=s0><td><div style="height:30px"></div></td></tr><tr id=s1><td><div style="height:30px"></div></td></tr><tr id=s2><td><div style="height:30px"></div></td></tr><tr id=s3><td><div style="height:30px"></div></td></tr><tr id=s4><td><div style="height:30px"></div></td></tr><tr id=s5><td><div style="height:30px"></div></td></tr><tr id=s6><td><div style="height:30px"></div></td></tr><tr id=s7><td><div style="height:30px"></div></td></tr><tr id=s8><td><div style="height:30px"></div></td></tr><tr id=s9><td><div style="height:30px"></div></td></tr><tr id=s10><td><div style="height:30px"></div></td></tr><tr id=s11><td><div style="height:30px"></div></td></tr><tr id=s12><td><div style="height:30px"></div></td></tr><tr id=s13><td><div style="height:30px"></div></td></tr><tr id=s14><td><div style="height:30px"></div></td></tr><tr id=s15><td><div style="height:30px"></div></td></tr></tbody></table></div></div>
;

/// Chrome 159's rectangles.
const cases = [_]Case{
    .{ "d0", "m1", 0, 0, 50, 10 },
    .{ "d9", "m1", 50, 40, 50, 10 },
    .{ "d10", "m1", 100, 0, 50, 10 },
    .{ "d19", "m1", 150, 40, 50, 10 },
    .{ "d20", "m1", 200, 0, 50, 10 },
    .{ "d29", "m1", 250, 40, 50, 10 },
    .{ "d30", "m1", 300, 0, 50, 10 },
    .{ "d39", "m1", 350, 40, 50, 10 },
    .{ "rh", "m2", 0, 0, 100, 20 },
    .{ "r0", "m2", 0, 20, 100, 30 },
    .{ "r4", "m2", 0, 140, 100, 30 },
    .{ "r5", "m2", 100, 20, 100, 30 },
    .{ "r9", "m2", 100, 140, 100, 30 },
    .{ "s0", "m3", 0, 20, 100, 30 },
    .{ "s4", "m3", 100, 20, 100, 30 },
    .{ "s5", "m3", 100, 50, 100, 30 },
    .{ "s8", "m3", 200, 20, 100, 30 },
    .{ "s9", "m3", 200, 50, 100, 30 },
    .{ "s12", "m3", 300, 20, 100, 30 },
    .{ "s13", "m3", 300, 50, 100, 30 },
    .{ "s15", "m3", 300, 110, 100, 30 },
};

test "multi-column containers nested three deep, and tables whose headers are shown again balanced in them, as Chrome 159 lays them out (1.74)" {
    var laid = try Laid.init(page_source);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    try testing.expectEqual(@as(usize, 0), try mismatches(&laid));
}

test "nested multi-column containers laid out again at another width as they were laid out first (1.74)" {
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
