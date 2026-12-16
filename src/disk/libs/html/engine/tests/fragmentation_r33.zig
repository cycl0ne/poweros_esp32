// SPDX-License-Identifier: MIT
//! Flex containers broken across columns as Chrome 159 breaks them,
//! html.library 1.71's: a row of flex items an item that cannot break
//! straddles a column's end in pushed alone to the next column, its
//! margin cut off; lines of items broken between them, their margins
//! kept, after a forced break too; a column of flex items broken in an
//! item's margin above it, the item below where it is in the next
//! column - the margin of the one before it cut off -; what overflows a
//! box held in by its height broken - a forced break in it moving what
//! follows -, but not where the box clips it (`overflow: clip`); a
//! float broken in a formatting context of its own growing it; a
//! grid's row broken right below its items' first boxes; and
//! `break-before: always` and the words of CSS Regions not read, as
//! Chrome 159 reads them not. Each element's `getBoundingClientRect` in
//! Chrome 159 - for a box broken across columns, the rectangle that
//! joins its pieces -, in pixels across from the left of the box it is
//! measured from and down from its top. And such columns laid out again
//! - restyled, at another width - as they were laid out first.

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

/// Flex rows, lines and columns, overflow, a float and words not read,
/// each in columns of its own.
const page_source =
    \\<!DOCTYPE html><style>body{margin:0}.mc{columns:4;column-fill:auto;column-gap:0;width:200px;height:100px;margin-bottom:20px}.mc2{columns:2;column-fill:auto;column-gap:0;width:100px;height:100px;margin-bottom:20px}.r{display:flex}.r>div,.c>div{width:20px;flex:none}.c{display:flex;flex-direction:column}.w{display:flex;flex-wrap:wrap;width:50px}.w>div{width:25px;flex:none}.k{contain:size}</style>
    \\<div id=a class=mc><div style="height:60px"></div><div id=af class=r><div id=a1 class=k style="height:30px;margin-top:20px"></div><div id=a2 class=k style="height:20px"></div><div id=a3 style="height:90px"><div style="height:45px"></div><div style="height:45px"></div></div></div></div>
    \\<div id=b class=mc><div id=bf class=w><div id=b1 class=k style="height:60px"></div><div id=b2 class=k style="height:30px"></div><div id=b3 class=k style="height:30px;margin-top:10px"></div><div id=b4 class=k style="height:20px;margin-top:10px"></div><div id=b5 class=k style="height:20px;margin-top:15px;break-before:column"></div><div id=b6 class=k style="height:20px"></div></div></div>
    \\<div id=c class=mc><div id=cf class=c><div id=c1 class=k style="height:80px"></div><div id=c2 class=k style="height:70px;margin-top:50px"></div><div id=c3 style="height:70px;margin-top:10px"></div></div></div>
    \\<div id=d class=mc><div id=df class=c><div id=d1 class=k style="height:80px;margin-bottom:20px"></div><div id=d2 class=k style="height:50px;margin-top:30px"></div><div id=d3 class=k style="height:20px;margin-top:20px;break-before:column"></div></div></div>
    \\<div id=e class=mc><div id=e1 style="height:40px"></div><div id=e2 style="height:40px;break-before:always"></div><div id=e3 style="height:40px;break-after:region"></div><div id=e4 style="height:40px;page-break-before:always"></div></div>
    \\<div id=f class=mc><div id=ff style="height:100px"><div style="height:5px"></div><div id=f1 style="height:10px;break-before:column"></div><div style="height:85px"></div><div id=f2 style="height:15px"></div><div id=f3 style="height:10px;break-before:column"></div></div></div>
    \\<div id=g class=mc2><div id=g1 style="display:flow-root"><div id=gfl style="float:left"><div class=k style="width:50px;height:80px"></div><div id=gf2 class=k style="width:50px;height:30px"></div></div></div><div id=g2 style="height:50px"></div><div id=g3 style="height:20px"></div></div>
    \\<div id=h class=mc><div id=hc style="overflow:clip"><div id=hf class=c style="height:300px"><div id=h1 style="height:300px"></div><div id=h2 style="height:200px"></div><div id=h3 style="height:10px;break-before:column"></div></div></div></div>
    \\<div id=i class=mc2><div id=ig style="display:grid;grid-template-columns:1fr 1fr"><div id=i1 class=k style="height:74px"></div><div class=k style="height:74px"></div><div id=i2 style="min-height:72px"><div style="height:26px"></div></div><div id=i3 style="min-height:72px"><div style="height:26px"></div></div></div></div>
;

test "flex rows, lines and columns, what overflows, a float in a formatting context of its own, words of breaks not read - as Chrome 159 breaks them (1.71)" {
    const cases = [_]Case{
        .{ "af", "a", 0, 0, 100, 100 },
        .{ "a1", "a", 50, 0, 20, 30 },
        .{ "a2", "a", 20, 60, 20, 20 },
        .{ "a3", "a", 40, 0, 70, 100 },
        .{ "bf", "b", 0, 0, 100, 100 },
        .{ "b1", "b", 0, 0, 25, 60 },
        .{ "b2", "b", 25, 0, 25, 30 },
        .{ "b3", "b", 0, 70, 25, 30 },
        .{ "b4", "b", 25, 70, 25, 20 },
        .{ "b5", "b", 50, 15, 25, 20 },
        .{ "b6", "b", 75, 0, 25, 20 },
        .{ "cf", "c", 0, 0, 150, 100 },
        .{ "c1", "c", 0, 0, 20, 80 },
        .{ "c2", "c", 50, 30, 20, 70 },
        .{ "c3", "c", 100, 10, 20, 70 },
        .{ "df", "d", 0, 0, 150, 100 },
        .{ "d1", "d", 0, 0, 20, 80 },
        .{ "d2", "d", 50, 30, 20, 50 },
        .{ "d3", "d", 100, 20, 20, 20 },
        .{ "e1", "e", 0, 0, 50, 40 },
        .{ "e2", "e", 0, 40, 50, 40 },
        .{ "e3", "e", 0, 0, 100, 100 },
        .{ "e4", "e", 50, 20, 50, 40 },
        .{ "ff", "f", 0, 0, 50, 100 },
        .{ "f1", "f", 50, 0, 50, 10 },
        .{ "f2", "f", 50, 0, 100, 100 },
        .{ "f3", "f", 150, 0, 50, 10 },
        .{ "g1", "g", 0, 0, 100, 100 },
        .{ "gfl", "g", 0, 0, 100, 100 },
        .{ "gf2", "g", 50, 0, 50, 30 },
        .{ "g2", "g", 50, 30, 50, 50 },
        .{ "g3", "g", 50, 80, 50, 20 },
        .{ "hc", "h", 0, 0, 150, 100 },
        .{ "hf", "h", 0, 0, 150, 100 },
        .{ "h1", "h", 0, 0, 120, 100 },
        .{ "h2", "h", 100, 100, 20, 200 },
        .{ "h3", "h", 100, 300, 20, 10 },
        .{ "ig", "i", 0, 0, 100, 100 },
        .{ "i1", "i", 0, 0, 25, 74 },
        .{ "i2", "i", 0, 0, 75, 100 },
        .{ "i3", "i", 25, 0, 75, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(page_source, &cases));
}

/// The elements of `page_source` measured.
const ids = [_][]const u8{ "af", "a1", "a2", "a3", "bf", "b1", "b2", "b3", "b4", "b5", "b6", "cf", "c1", "c2", "c3", "df", "d1", "d2", "d3", "e1", "e2", "e3", "e4", "ff", "f1", "f2", "f3", "g1", "gfl", "gf2", "g2", "g3", "hc", "hf", "h1", "h2", "h3", "ig", "i1", "i2", "i3" };

test "flex rows, lines and columns broken across columns laid out again after a restyle and at another width as they were laid out first (1.71)" {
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

/// An item higher, a margin and a forced break changed, a box's height
/// and a float's piece lower.
fn restyle(doc: *tree.Doc) !void {
    const styles = [_][2][]const u8{
        .{ "a1", "height: 45px; margin-top: 5px" },
        .{ "b5", "height: 20px; margin-top: 5px" },
        .{ "c2", "height: 60px; margin-top: 35px" },
        .{ "d3", "height: 20px" },
        .{ "ff", "height: 60px" },
        .{ "gf2", "width: 50px; height: 45px" },
        .{ "h3", "height: 30px; break-before: avoid" },
        .{ "i3", "min-height: 80px" },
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
