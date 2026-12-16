// SPDX-License-Identifier: MIT
//! Grids and columns of flex items broken across columns as Chrome 159
//! breaks them, html.library 1.71's review: a grid's item that begins
//! below the top of the row it is in by an item spanning rows beside
//! it - an area further down - in a later column as it is where the
//! column ends above it, the rows above it broken there, not the grid
//! pushed whole; a column of flex items broken in all the room above
//! the first of them - where `justify-content` puts them down the
//! container, `column-reverse` too -, the first below where it is in the
//! next column. Each element's `getBoundingClientRect` in Chrome 159 -
//! for a box broken across columns, the rectangle that joins its pieces
//! -, in pixels across from the left of the box it is measured from and
//! down from its top. And those columns laid out again - restyled, at
//! another width - as they were laid out first.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const dom = @import("../dom.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

/// Grids with an item spanning rows, columns of flex items aligned down
/// their container, each in columns of its own; the last balanced.
const page_source =
    \\<!DOCTYPE html><style>body{margin:0}.mc{columns:4;column-fill:auto;column-gap:0;width:400px;height:100px;margin-bottom:20px}.g{display:grid;grid-template-columns:20px 20px}.c{display:flex;flex-direction:column}.c>div{height:30px;flex:none}.r{display:flex}.k{contain:size}</style>
    \\<div id=a class=mc><div style="height:60px"></div><div id=ag class=g><div id=a1 style="grid-row:span 2;height:90px"></div><div id=a2 style="height:30px"></div><div id=a3 style="height:30px"></div><div id=a4 style="height:30px"></div><div id=a5 style="height:30px"></div></div></div>
    \\<div id=b class=mc><div style="height:60px"></div><div id=bg class=g style="grid-auto-rows:30px"><div id=b1 style="grid-row:span 3"><div style="height:30px"></div><div style="height:30px"></div><div style="height:30px"></div></div><div id=b2></div><div id=b3></div><div id=b4></div></div></div>
    \\<div id=c class=mc><div style="height:60px"></div><div id=cf class=c style="justify-content:center;height:180px"><div id=c1></div><div id=c2></div></div></div>
    \\<div id=d class=mc><div style="height:60px"></div><div id=df class=c style="justify-content:flex-end;height:180px"><div id=d1></div><div id=d2></div></div></div>
    \\<div id=e class=mc><div style="height:60px"></div><div id=ef class=c style="justify-content:center;height:180px;padding-top:10px"><div id=e1></div><div id=e2 style="margin-top:10px"></div></div></div>
    \\<div id=f class=mc><div style="height:40px"></div><div id=ff class=c style="flex-direction:column-reverse;height:150px"><div id=f1 style="height:20px"></div><div id=f2></div></div></div>
    \\<div id=g class=mc style="column-fill:balance;height:auto"><div id=gg style="display:grid;grid-template-columns:50px 50px"><div id=g1 class=c style="grid-row:span 2"><div style="height:50px"></div><div style="height:50px"></div></div><div id=g2 style="height:30px"></div><div id=g3 class=r><div style="width:20px;height:40px"></div></div></div></div>
;

test "a grid's items below an item spanning rows and the room above a column of flex items broken as Chrome 159 breaks them (1.71's review)" {
    const cases = [_]Case{
        .{ "ag", "a", 0, 0, 200, 100 },
        .{ "a1", "a", 0, 0, 120, 100 },
        .{ "a2", "a", 20, 60, 20, 30 },
        .{ "a3", "a", 120, 5, 20, 30 },
        .{ "a4", "a", 100, 50, 20, 30 },
        .{ "a5", "a", 120, 50, 20, 30 },
        .{ "bg", "b", 0, 0, 200, 100 },
        .{ "b1", "b", 0, 0, 120, 100 },
        .{ "b2", "b", 20, 60, 20, 30 },
        .{ "b3", "b", 20, 0, 120, 100 },
        .{ "b4", "b", 120, 20, 20, 30 },
        .{ "cf", "c", 0, 0, 300, 100 },
        .{ "c1", "c", 100, 20, 100, 30 },
        .{ "c2", "c", 100, 50, 100, 30 },
        .{ "df", "d", 0, 0, 300, 100 },
        .{ "d1", "d", 100, 0, 200, 100 },
        .{ "d2", "d", 200, 10, 100, 30 },
        .{ "ef", "e", 0, 0, 300, 100 },
        .{ "e1", "e", 100, 25, 100, 30 },
        .{ "e2", "e", 100, 65, 100, 30 },
        .{ "ff", "f", 0, 0, 200, 100 },
        .{ "f1", "f", 100, 70, 100, 20 },
        .{ "f2", "f", 100, 40, 100, 30 },
        .{ "gg", "g", 0, 0, 400, 25 },
        .{ "g1", "g", 0, 0, 350, 25 },
        .{ "g2", "g", 50, 0, 150, 25 },
        .{ "g3", "g", 150, 0, 250, 25 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(page_source, &cases));
}

/// The elements of `page_source` measured.
const ids = [_][]const u8{ "ag", "a1", "a2", "a3", "a4", "a5", "bg", "b1", "b2", "b3", "b4", "cf", "c1", "c2", "df", "d1", "d2", "ef", "e1", "e2", "ff", "f1", "f2", "gg", "g1", "g2", "g3" };

test "grids and columns of flex items broken across columns laid out again after a restyle and at another width as they were laid out first (1.71's review)" {
    var again = try Laid.init(page_source);
    defer again.deinit();
    try again.page.layOut(800, 600);
    try restyle(again.doc);
    try again.page.layOut(800, 600);
    try again.page.layOut(500, 600);
    try again.page.layOut(800, 600);
    // Laid out once with those styles from the start.
    var fresh = try Laid.init(page_source);
    defer fresh.deinit();
    try restyle(fresh.doc);
    try fresh.page.layOut(800, 600);
    var wrong: usize = 0;
    for (ids) |id| {
        const a = again.page.nodeBox(tree.findId(again.doc.public.node, id).?) orelse return error.NoBox;
        const b = fresh.page.nodeBox(tree.findId(fresh.doc.public.node, id).?) orelse return error.NoBox;
        if (a.x != b.x or a.y != b.y or a.width != b.width or a.height != b.height) {
            std.debug.print("#{s}: laid out again {d},{d} {d}x{d}, first {d},{d} {d}x{d}\n", .{ id, a.x, a.y, a.width, a.height, b.x, b.y, b.width, b.height });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

/// An item spanning rows higher, an item lower, the room above a column
/// of flex items and its alignment changed.
fn restyle(doc: *tree.Doc) !void {
    const styles = [_][2][]const u8{
        .{ "a1", "grid-row: span 2; height: 120px" },
        .{ "b3", "height: 20px" },
        .{ "cf", "justify-content: flex-end; height: 160px" },
        .{ "e2", "margin-top: 30px" },
        .{ "ff", "flex-direction: column-reverse; height: 120px" },
        .{ "g2", "height: 60px" },
    };
    for (styles) |s| {
        const n: *tree.Node = @constCast(tree.findId(doc.public.node, s[0]) orelse return error.NoSuchElement);
        try testing.expect(dom.setAttribute(doc, n, "style", s[1]));
    }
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

/// An element, the box it is measured from, and its rectangle in Chrome
/// from that box's border box: across, down, wide, high.
const Case = struct { []const u8, []const u8, f64, f64, f64, f64 };

/// How many of the rectangles of `cases` are not Chrome's, the page
/// `source` laid out 800 by 600 pixels.
fn mismatches(source: []const u8, cases: []const Case) !usize {
    var laid = try Laid.init(source);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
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
