// SPDX-License-Identifier: MIT
//! Columns as Chrome 158 breaks them, html.library 1.61's: a margin below
//! zero at a break between blocks, breaks a box's children ask for or
//! avoid at its edges, breaks `orphans` and `widows` avoid inside a
//! grid's item or a cell taken where no other is, a table's row group
//! broken between its rows, the heights a block that holds a spanner is
//! given, a multi-column container's height within its least and
//! greatest, breaks forced inside a cell and a flex item, a float pushed
//! whole by its block-end margin, and rows of flex items, grid items and
//! table rows broken across many columns with their breaks gathered once
//! (`Set.mend`): each element's `getBoundingClientRect` in Chrome - for
//! a box broken across columns, the rectangle that joins its pieces -,
//! in pixels across from the left of the multi-column container it is in
//! and down from its top.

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

test "a break between blocks where the one after begins above where the one before ends - a margin below zero, through the one before's last child too -: the one after and what follows it in the flow moved to the next column's top, the one before left whole in its column, as Chrome 158 breaks them; a box positioned relatively above that no such margin" {
    const cases = [_]Case{
        .{ "n1a", "m1", 0, 20, 100, 70 },
        .{ "k1", "m1", 0, 80, 100, 10 },
        .{ "n1b", "m1", 100, 0, 100, 50 },
        .{ "n1c", "m1", 100, 50, 100, 10 },
        .{ "n2a", "m2", 0, 20, 100, 70 },
        .{ "k2", "m2", 0, 70, 100, 10 },
        .{ "n2d", "m2", 0, 80, 100, 10 },
        .{ "n2b", "m2", 100, 0, 100, 50 },
        .{ "n2c", "m2", 100, 50, 100, 10 },
        .{ "n3a", "m3", 0, 70, 100, 20 },
        .{ "k3", "m3", 0, 80, 100, 10 },
        .{ "n3b", "m3", 0, 0, 200, 100 },
        .{ "k3b", "m3", 0, 85, 100, 10 },
        .{ "n3c", "m3", 100, 10, 100, 10 },
        .{ "r4", "m4", 0, 55, 100, 20 },
        .{ "a4", "m4", 100, 0, 100, 20 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } .k { contain: size; height: 10px }</style>
        \\<div class=mc id=m1><div id=n1a style="margin-top: 20px; margin-bottom: -18px"><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div id=k1 class=k></div></div><div id=n1b style="margin-top: -26px; contain: size; height: 50px"></div><div id=n1c style="height: 10px"></div></div>
        \\<div class=mc id=m2><div id=n2a style="margin-top: 20px"><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div class=k></div><div id=k2 class=k></div><div id=n2d style="height: 10px; margin-bottom: -20px"></div></div><div id=n2b style="contain: size; height: 50px"></div><div id=n2c style="height: 10px"></div></div>
        \\<div class=mc id=m3><div style="height: 70px"></div><div id=n3a><div class=k></div><div id=k3 class=k></div></div><div id=n3b style="margin-top: -5px"><div id=k3b class=k></div><div class=k></div></div><div id=n3c style="height: 10px"></div></div>
        \\<div class=mc id=m4><div style="height: 70px"></div><div id=r4 style="position: relative; top: -15px; contain: size; height: 20px"></div><div id=a4 style="contain: size; height: 20px"></div></div>
    , &cases));
}

test "breaks in a grid's item that orphans and widows avoid taken where no other is; a cell's break-before: avoid keeping its row with the one above; a break forced by a flex item's first child; a table's row group broken between its rows ending with its last row there" {
    const cases = [_]Case{
        .{ "g1", "m1", 0, 0, 150, 100 },
        .{ "g1a", "m1", 0, 0, 40, 60 },
        .{ "g1b", "m1", 100, 0, 40, 70 },
        .{ "g2", "m1", 50, 0, 50, 20 },
        .{ "t2", "m2", 0, 0, 150, 100 },
        .{ "b2", "m2", 0, 0, 150, 70 },
        .{ "c1", "m2", 0, 0, 50, 50 },
        .{ "c2", "m2", 100, 0, 50, 40 },
        .{ "c3", "m2", 100, 40, 50, 30 },
        .{ "f1", "m3", 0, 0, 100, 60 },
        .{ "f2", "m3", 0, 60, 100, 30 },
        .{ "f3", "m3", 100, 0, 100, 20 },
        .{ "f3a", "m3", 100, 0, 100, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } .k { contain: size; height: 10px } table { border-spacing: 0 } td { padding: 0 }</style>
        \\<div class=mc id=m1><div style="display: grid; grid-template-columns: 1fr 1fr"><div id=g1 style="line-height: 0"><div id=g1a style="display: inline-block; width: 40px; height: 60px"></div><div id=g1b style="display: inline-block; width: 40px; height: 70px"></div></div><div id=g2 style="contain: size; height: 20px"></div></div></div>
        \\<div class=mc id=m2><table id=t2><tbody id=b2><tr><td id=c1 style="height: 50px; width: 50px; break-inside: avoid"></td></tr><tr><td id=c2 style="height: 40px; width: 50px; break-inside: avoid"></td></tr><tr><td id=c3 style="height: 30px; width: 50px; break-inside: avoid; break-before: avoid"></td></tr></tbody></table></div>
        \\<div class=mc id=m3><div style="display: flex; flex-wrap: wrap"><div id=f1 style="width: 100px; contain: size; height: 60px"></div><div id=f2 style="width: 100px; contain: size; height: 30px"><div></div></div><div id=f3 style="width: 100px"><div id=f3a style="break-before: column" class=k></div><div class=k></div></div></div></div>
    , &cases));
}

test "rows of flex items, grid items and table rows broken across many columns, their breaks gathered once and those of the row broken gathered again alone, as Chrome 158 places them" {
    const cases = [_]Case{
        .{ "i0", "m1", 0, 0, 60, 20 },
        .{ "i3", "m1", 63, 30, 60, 41 },
        .{ "i6", "m1", 136.671875, 0, 60, 37 },
        .{ "i9", "m1", 199.671875, 47, 60, 33 },
        .{ "i12", "m1", 273.328125, 43, 60, 29 },
        .{ "i15", "m1", 473, 0, 60, 25 },
        .{ "i18", "m1", 410, 88, 60, 21 },
        .{ "i21", "m1", 609.671875, 0, 60, 42 },
        .{ "i24", "m1", 546.671875, 79, 60, 38 },
        .{ "i27", "m1", 746.328125, 0, 60, 34 },
        .{ "i30", "m1", 683.328125, 81, 60, 30 },
        .{ "i33", "m1", 883, 0, 60, 26 },
        .{ "i36", "m1", 820, 90, 60, 22 },
        .{ "i39", "m1", 1019.671875, 0, 60, 43 },
        .{ "g2", "m2", 85.765625, 0, 40.890625, 37 },
        .{ "g5", "m2", 85.765625, 39, 40.890625, 40 },
        .{ "g8", "m2", 222.4375, 0, 40.890625, 43 },
        .{ "g11", "m2", 222.4375, 45, 40.890625, 16 },
        .{ "g14", "m2", 222.4375, 82, 40.890625, 19 },
        .{ "g17", "m2", 359.09375, 0, 40.890625, 22 },
        .{ "g20", "m2", 359.09375, 43, 40.890625, 25 },
        .{ "g23", "m2", 495.765625, 0, 40.890625, 28 },
        .{ "g26", "m2", 495.765625, 38, 40.890625, 31 },
        .{ "g29", "m2", 632.4375, 0, 40.890625, 34 },
        .{ "r2", "m3", 0, 40, 100, 22 },
        .{ "r5", "m3", 0, 0, 236.671875, 120 },
        .{ "r8", "m3", 136.671875, 59, 100, 20 },
        .{ "r11", "m3", 273.328125, 1, 100, 27 },
        .{ "r14", "m3", 273.328125, 68, 100, 22 },
        .{ "r17", "m3", 410, 20, 100, 20 },
        .{ "r20", "m3", 410, 89, 100, 20 },
        .{ "r23", "m3", 546.671875, 32, 100, 27 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 3; column-gap: 10px; column-fill: auto; height: 120px; width: 400px; margin-bottom: 10px; position: relative } .k { contain: size; height: 10px } table { border-spacing: 0 } td { padding: 0; width: 50px }</style>
        \\<div class=mc id=m1><div style="display: flex; flex-wrap: wrap; gap: 3px"><div id=i0 style='width:60px;contain:size;height:20px'></div><div id=i1 style='width:60px;contain:size;height:27px'></div><div id=i2 style='width:60px;contain:size;height:34px'></div><div id=i3 style='width:60px;contain:size;height:41px'></div><div id=i4 style='width:60px;contain:size;height:23px'></div><div id=i5 style='width:60px;contain:size;height:30px'></div><div id=i6 style='width:60px;contain:size;height:37px'></div><div id=i7 style='width:60px;contain:size;height:44px'></div><div id=i8 style='width:60px;contain:size;height:26px'></div><div id=i9 style='width:60px;contain:size;height:33px'></div><div id=i10 style='width:60px;contain:size;height:40px'></div><div id=i11 style='width:60px;contain:size;height:22px'></div><div id=i12 style='width:60px;contain:size;height:29px'></div><div id=i13 style='width:60px;contain:size;height:36px'></div><div id=i14 style='width:60px;contain:size;height:43px'></div><div id=i15 style='width:60px;contain:size;height:25px'></div><div id=i16 style='width:60px;contain:size;height:32px'></div><div id=i17 style='width:60px;contain:size;height:39px'></div><div id=i18 style='width:60px;contain:size;height:21px'></div><div id=i19 style='width:60px;contain:size;height:28px'></div><div id=i20 style='width:60px;contain:size;height:35px'></div><div id=i21 style='width:60px;contain:size;height:42px'></div><div id=i22 style='width:60px;contain:size;height:24px'></div><div id=i23 style='width:60px;contain:size;height:31px'></div><div id=i24 style='width:60px;contain:size;height:38px'></div><div id=i25 style='width:60px;contain:size;height:20px'></div><div id=i26 style='width:60px;contain:size;height:27px'></div><div id=i27 style='width:60px;contain:size;height:34px'></div><div id=i28 style='width:60px;contain:size;height:41px'></div><div id=i29 style='width:60px;contain:size;height:23px'></div><div id=i30 style='width:60px;contain:size;height:30px'></div><div id=i31 style='width:60px;contain:size;height:37px'></div><div id=i32 style='width:60px;contain:size;height:44px'></div><div id=i33 style='width:60px;contain:size;height:26px'></div><div id=i34 style='width:60px;contain:size;height:33px'></div><div id=i35 style='width:60px;contain:size;height:40px'></div><div id=i36 style='width:60px;contain:size;height:22px'></div><div id=i37 style='width:60px;contain:size;height:29px'></div><div id=i38 style='width:60px;contain:size;height:36px'></div><div id=i39 style='width:60px;contain:size;height:43px'></div></div></div>
        \\<div class=mc id=m2><div style="display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 2px"><div id=g0 style='contain:size;height:15px'></div><div id=g1 style='contain:size;height:26px'></div><div id=g2 style='contain:size;height:37px'></div><div id=g3 style='contain:size;height:18px'></div><div id=g4 style='contain:size;height:29px'></div><div id=g5 style='contain:size;height:40px'></div><div id=g6 style='contain:size;height:21px'></div><div id=g7 style='contain:size;height:32px'></div><div id=g8 style='contain:size;height:43px'></div><div id=g9 style='contain:size;height:24px'></div><div id=g10 style='contain:size;height:35px'></div><div id=g11 style='contain:size;height:16px'></div><div id=g12 style='contain:size;height:27px'></div><div id=g13 style='contain:size;height:38px'></div><div id=g14 style='contain:size;height:19px'></div><div id=g15 style='contain:size;height:30px'></div><div id=g16 style='contain:size;height:41px'></div><div id=g17 style='contain:size;height:22px'></div><div id=g18 style='contain:size;height:33px'></div><div id=g19 style='contain:size;height:44px'></div><div id=g20 style='contain:size;height:25px'></div><div id=g21 style='contain:size;height:36px'></div><div id=g22 style='contain:size;height:17px'></div><div id=g23 style='contain:size;height:28px'></div><div id=g24 style='contain:size;height:39px'></div><div id=g25 style='contain:size;height:20px'></div><div id=g26 style='contain:size;height:31px'></div><div id=g27 style='contain:size;height:42px'></div><div id=g28 style='contain:size;height:23px'></div><div id=g29 style='contain:size;height:34px'></div></div></div>
        \\<div class=mc id=m3><table><tbody><tr id=r0><td style='height:12px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r1><td style='height:17px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r2><td style='height:22px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r3><td style='height:27px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r4><td style='height:12px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r5><td style='height:17px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r6><td style='height:22px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r7><td style='height:27px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r8><td style='height:12px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r9><td style='height:17px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r10><td style='height:22px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r11><td style='height:27px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r12><td style='height:12px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r13><td style='height:17px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r14><td style='height:22px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r15><td style='height:27px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r16><td style='height:12px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r17><td style='height:17px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r18><td style='height:22px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r19><td style='height:27px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r20><td style='height:12px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r21><td style='height:17px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r22><td style='height:22px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r23><td style='height:27px'></td><td><div class=k></div><div class=k></div></td></tr><tr id=r24><td style='height:12px'></td><td><div class=k></div><div class=k></div></td></tr></tbody></table></div>
    , &cases));
}

test "a block that holds a spanner given a height for its pieces in the columns alone; a multi-column container filled to its height within its min-height and max-height; a table row's overflow none of it" {
    const cases = [_]Case{
        .{ "w1", "m1", 0, 0, 100, 180 },
        .{ "b1", "m1", 0, 0, 100, 100 },
        .{ "s1", "m1", 0, 105, 200, 20 },
        .{ "b2", "m1", 0, 130, 100, 100 },
        .{ "t2", "m2", 0, 0, 100, 150 },
        .{ "x3", "m3", 0, 0, 200, 100 },
        .{ "r3", "m3", 0, 0, 200, 100 },
        .{ "c3", "m3", 0, 0, 200, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } .k { contain: size; height: 10px }</style>
        \\<div class=mc id=m1 style="height: auto; column-fill: balance"><div id=w1 style="height: 150px"><div id=b1 style="contain: size; height: 100px"></div><div id=s1 style="column-span: all; height: 20px; margin: 5px 0"></div><div id=b2 style="contain: size; height: 100px"></div></div></div>
        \\<div class=mc id=m2 style="height: 20px; min-height: 100px; max-height: 40px"><div id=t2 style="contain: size; height: 150px"></div></div>
        \\<div class=mc id=m3><div style="height: 30px"></div><div id=x3 style="display: table; width: 100%"><div id=r3 style="display: table-row; overflow: scroll; height: 170px"><div id=c3 style="display: table-cell"><br></div></div></div></div>
    , &cases));
}

test "a break forced in a table's cell and in a flex item: the row broken there though it fits the column, the cell as high as the column above it, the item beside it broken at the column's end; a float that may not break whose block-end margin is past the column's end pushed whole to the next column, as Chrome 158 breaks them" {
    const cases = [_]Case{
        .{ "t1", "m1", 0, 0, 200, 100 },
        .{ "r1", "m1", 0, 0, 200, 100 },
        .{ "c1", "m1", 0, 0, 200, 100 },
        .{ "c1a", "m1", 0, 0, 100, 10 },
        .{ "c1b", "m1", 100, 0, 100, 10 },
        .{ "r2", "m1", 100, 10, 100, 90 },
        .{ "c2", "m1", 100, 10, 100, 90 },
        .{ "f2", "m2", 0, 0, 200, 100 },
        .{ "i2a", "m2", 0, 0, 150, 100 },
        .{ "i2a1", "m2", 0, 0, 50, 30 },
        .{ "i2a2", "m2", 100, 0, 50, 40 },
        .{ "i2b", "m2", 50, 0, 150, 100 },
        .{ "i2b1", "m2", 50, 0, 50, 60 },
        .{ "i2b2", "m2", 150, 0, 50, 60 },
        .{ "a2", "m2", 100, 60, 100, 10 },
        .{ "d3", "m3", 0, 0, 100, 100 },
        .{ "fl3", "m3", 100, 0, 100, 100 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 serif } .mc { columns: 2; column-gap: 0; column-fill: auto; height: 100px; width: 200px; margin-bottom: 10px; position: relative } table { border-spacing: 0 } td { padding: 0 }</style>
        \\<div class=mc id=m1><table id=t1><tbody><tr id=r1><td id=c1><div id=c1a style="height: 10px; width: 100px"></div><div id=c1b style="height: 10px; break-before: column"></div></td></tr><tr id=r2><td id=c2><div style="height: 90px"></div></td></tr></tbody></table></div>
        \\<div class=mc id=m2><div id=f2 style="display: flex"><div id=i2a style="width: 50px"><div id=i2a1 style="height: 30px"></div><div id=i2a2 style="height: 40px; break-before: column"></div></div><div id=i2b style="width: 50px"><div id=i2b1 style="contain: size; height: 60px"></div><div id=i2b2 style="contain: size; height: 60px"></div></div></div><div id=a2 style="height: 10px"></div></div>
        \\<div class=mc id=m3><div id=d3 style="height: 100px"></div><div id=fl3 style="float: left; break-inside: avoid; margin-bottom: 1px; width: 100%; height: 100px"></div></div>
    , &cases));
}

/// An element, the multi-column container it is in, and its rectangle in
/// Chrome from that container's border box: across, down, wide, high.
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
