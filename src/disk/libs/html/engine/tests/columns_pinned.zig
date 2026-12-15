// SPDX-License-Identifier: MIT
//! The static positions of boxes positioned absolutely in columns, as
//! Chrome 159 places them (html.library 1.69's review): one met right
//! before a break after a block of no height, shown in the column before
//! it, not the next; one at the end of a set before a spanner, at the end
//! of the set's last column, not at the spanner's top; several, each
//! after a break, each in the column before its break. Each element's
//! `getBoundingClientRect` in Chrome 159, in pixels across from the left
//! of the multi-column container it is in and down from its top. Lines
//! after a float pushed whole to the next column below it there, not as
//! much further down as the break's strut. And columns laid out again -
//! restyled, at another width - as they were laid out first.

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

test "static positions of boxes positioned absolutely at a break after a block of no height, at the end of a set before a spanner, after several breaks - as Chrome 159 places them" {
    const cases = [_]Case{
        .{ "a1", "m1", 0, 50, 10, 10 },
        .{ "n1", "m1", 100, 0, 100, 30 },
        .{ "a2", "m2", 200, 16.65625, 10, 150 },
        .{ "s2", "m2", 0, 16.671875, 300, 10 },
        .{ "a3", "m3", 200, 20, 10, 10 },
        .{ "a4", "m4", 0, 40, 10, 10 },
        .{ "b4", "m4", 100, 40, 10, 10 },
        .{ "c4", "m4", 200, 30, 10, 10 },
        .{ "t5", "m5", 0, 30, 100, 10 },
        .{ "n5", "m5", 100, 0, 100, 30 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 3; column-gap: 0; width: 300px; margin-bottom: 10px } .a { position: absolute; width: 10px; height: 10px }</style>
        \\<div class=mc id=m1 style="position: relative; column-fill: auto; height: 50px"><div style="height: 30px"></div><div style="height: 20px"></div><div id=a1 class=a></div><div></div><div id=n1 style="height: 30px"></div></div>
        \\<div class=mc id=m2><div style="height: 50px"></div><div id=a2 class=a style="height: 150px"></div><div id=s2 style="column-span: all; height: 10px"></div><div style="height: 30px"></div></div>
        \\<div class=mc id=m3 style="position: relative"><div style="height: 60px"></div><div id=a3 class=a></div><div id=s3 style="column-span: all; height: 10px"></div></div>
        \\<div class=mc id=m4 style="height: 40px; column-fill: auto"><div style="height: 40px"></div><div id=a4 class=a></div><div style="height: 40px"></div><div id=b4 class=a></div><div style="height: 30px"></div><div id=c4 class=a></div></div>
        \\<div class=mc id=m5 style="height: 40px; column-fill: auto"><div style="height: 30px"></div><div style="float: left; width: 20px; height: 30px"></div><div id=t5 style="height: 10px"></div><div id=z5></div><div id=n5 style="height: 30px"></div></div>
    , &cases));
}

test "lines after a float pushed whole to the next column - after a forced break, an empty block, or none - below it there as Chrome 159 puts them" {
    const cases = [_]Case{
        .{ "f1", "m1", 308, 0, 70, 100 },
        .{ "p1", "m1", 0, 80, 284, 40 },
        .{ "l1", "m1", 308, 100, 284, 20 },
        .{ "k1", "m1", 616, 0, 284, 20 },
        .{ "f2", "m2", 308, 0, 70, 100 },
        .{ "l2", "m2", 308, 100, 284, 20 },
        .{ "k2", "m2", 616, 0, 284, 20 },
        .{ "f3", "m3", 308, 0, 70, 100 },
        .{ "l3", "m3", 308, 100, 284, 20 },
        .{ "k3", "m3", 616, 0, 284, 20 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 16px/20px serif } .mc { columns: 3; column-gap: 24px; width: 900px; margin-bottom: 20px; column-fill: auto; height: 140px } p { margin: 0 0 10px } .ln { display: inline-block; vertical-align: top; width: 100%; height: 20px } .fl { float: left; width: 70px; margin-right: 6px; height: 100px; contain: size }</style>
        \\<div class=mc id=m1><div style="height: 80px"></div><div class=fl id=f1></div><p id=p1><span class=ln></span><br><span class=ln></span></p><div></div><p style="break-before: column"><span class=ln id=l1></span><br><span class=ln></span><br><span class=ln id=k1></span></p></div>
        \\<div class=mc id=m2><div style="height: 80px"></div><div class=fl id=f2></div><p><span class=ln></span><br><span class=ln></span></p><p style="break-before: column"><span class=ln id=l2></span><br><span class=ln></span><br><span class=ln id=k2></span></p></div>
        \\<div class=mc id=m3><div style="height: 80px"></div><div class=fl id=f3></div><p><span class=ln></span><br><span class=ln></span></p><p><span class=ln id=l3></span><br><span class=ln></span><br><span class=ln id=k3></span></p></div>
    , &cases));
}

/// Columns with what html.library 1.69 breaks anew in them - a float
/// pushed whole, lines `orphans` and `widows` keep, a container in
/// another's broken where it avoids breaks, a box of no height at a
/// column's end, static positions in columns and before a spanner, a
/// float in a flex item -, and a block below them (`x`) to restyle.
const relaid_page =
    \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 3; column-gap: 0; width: 300px; margin-bottom: 10px } .a { position: absolute; width: 10px; height: 10px }</style>
    \\<div class=mc id=r1 style="column-fill: auto; height: 50px"><div id=r1a style="height: 30px"></div><div id=r1f style="float: left; width: 20px; height: 40px"></div><p id=r1p style="margin: 0; orphans: 2; widows: 2">aa bb cc dd ee ff gg hh ii jj kk ll mm nn oo pp</p></div>
    \\<div class=mc id=r2 style="height: 60px; column-fill: auto"><div id=r2n style="columns: 2; column-gap: 0"><div id=r2a style="height: 200px; break-inside: avoid"></div></div></div>
    \\<div class=mc id=r3 style="height: 40px; column-fill: auto"><div style="height: 40px"></div><div id=r3z style="height: 0; contain: size"><div id=r3o style="height: 20px"></div></div><div id=r3a class=a></div><div id=r3b style="height: 40px"></div></div>
    \\<div class=mc id=r4><div style="height: 50px"></div><div id=r4a class=a></div><div id=r4s style="column-span: all; height: 10px"></div><div id=r4b style="height: 30px"></div></div>
    \\<div class=mc id=r5 style="height: 100px; column-fill: auto"><div style="display: flex; flex-direction: column"><div style="height: 60px; flex: none"></div><div id=r5i style="height: 30px; flex: none"><div id=r5f style="float: left; width: 50px; height: 80px"></div>x</div></div><p id=r5p style="margin: 0">after</p></div>
    \\<div id=x style="height: 5px"></div>
;

/// The elements of `relaid_page` measured.
const relaid_ids = [_][]const u8{ "r1", "r1a", "r1f", "r1p", "r2", "r2n", "r2a", "r3", "r3z", "r3o", "r3a", "r3b", "r4", "r4a", "r4s", "r4b", "r5", "r5i", "r5f", "r5p", "x" };

test "columns laid out again after a restyle and at another width as they were laid out first" {
    // Restyled below the columns, then at another width and back.
    var again = try Laid.init(relaid_page);
    defer again.deinit();
    try again.page.layOut(800, 600);
    const x: *tree.Node = @constCast(tree.findId(again.doc.public.node, "x") orelse return error.NoSuchElement);
    try testing.expect(dom.setAttribute(again.doc, x, "style", "height: 7px"));
    try again.page.layOut(800, 600);
    try again.page.layOut(500, 600);
    try again.page.layOut(800, 600);
    // Laid out once with that style from the start.
    var fresh = try Laid.init(relaid_page);
    defer fresh.deinit();
    const y: *tree.Node = @constCast(tree.findId(fresh.doc.public.node, "x") orelse return error.NoSuchElement);
    try testing.expect(dom.setAttribute(fresh.doc, y, "style", "height: 7px"));
    try fresh.page.layOut(800, 600);
    var wrong: usize = 0;
    for (relaid_ids) |id| {
        const a = again.page.nodeBox(tree.findId(again.doc.public.node, id).?) orelse return error.NoBox;
        const b = fresh.page.nodeBox(tree.findId(fresh.doc.public.node, id).?) orelse return error.NoBox;
        if (a.x != b.x or a.y != b.y or a.width != b.width or a.height != b.height) {
            std.debug.print("#{s}: laid out again {d},{d} {d}x{d}, first {d},{d} {d}x{d}\n", .{ id, a.x, a.y, a.width, a.height, b.x, b.y, b.width, b.height });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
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
