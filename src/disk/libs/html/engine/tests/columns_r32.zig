// SPDX-License-Identifier: MIT
//! Columns as Chrome 159 breaks them, html.library 1.70's: the margins
//! at the end of a column set before a spanner truncated, the spanner's
//! own not collapsing with them; a float at a break between paragraphs
//! as the columns are balanced, `orphans` and `widows` that cannot both
//! be had - lines pushed on for `widows` no further than `orphans` lets,
//! balanced columns made higher where a block's first line begins a
//! column after a break; containers in containers balanced by what their
//! last column leaves to the next row, one broken above its first break
//! not avoided; a box of no height at a column's end left in that column
//! - in the next after a forced break -; a float that overflows a flex
//! item broken across the columns; a row broken between an item's
//! lines rather than where a break is avoided. Each element's
//! `getBoundingClientRect` in Chrome 159 - for a box broken across
//! columns, the rectangle that joins its pieces -, in pixels across from
//! the left of the box it is measured from and down from its top.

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

test "spanners after margins, floats among orphans and widows, containers in containers, boxes of no height at a column's end, floats in flex items - as Chrome 159 breaks them (1.70)" {
    const cases = [_]Case{
        .{ "a1", "a", 0, 0, 284, 100 },
        .{ "af", "a", 0, 110, 70, 90 },
        .{ "a2", "a", 0, 0, 592, 210 },
        .{ "a3", "a", 308, 0, 592, 210 },
        .{ "a4", "a", 616, 30, 284, 120 },
        .{ "b1", "b", 0, 0, 900, 40 },
        .{ "bs", "b", 0, 40, 900, 16 },
        .{ "b2", "b", 0, 56, 900, 43.34375 },
        .{ "k1", "k", 0, 0, 200, 40 },
        .{ "ke", "k", 100, 30, 100, 0 },
        .{ "ks", "k", 0, 40, 200, 10 },
        .{ "nin1", "nm1", 0, 0, 592, 180 },
        .{ "np1", "nm1", 0, 100, 284, 80 },
        .{ "np2", "nm1", 308, 0, 138, 100 },
        .{ "np3", "nm1", 454, 0, 138, 140 },
        .{ "np4", "nm1", 308, 0, 592, 180 },
        .{ "nin2", "nm2", 308, 0, 592, 120 },
        .{ "np5", "nm3", 0, 0, 284, 60 },
        .{ "nin3", "nm3", 0, 0, 900, 90 },
        .{ "nf1", "nm3", 0, 0, 378, 90 },
        .{ "np6", "nm3", 0, 0, 592, 90 },
        .{ "nin4", "nm3", 454, 0, 300, 90 },
        .{ "np7", "nm3", 454, 0, 227, 90 },
        .{ "np8", "nm3", 616, 0, 138, 70 },
        .{ "np9", "nm3", 762, 0, 138, 60 },
        .{ "z1", "z", 0, 0, 100, 100 },
        .{ "ze", "z", 0, 100, 100, 0 },
        .{ "z2", "z", 100, 0, 100, 50 },
        .{ "y1", "y", 0, 0, 100, 100 },
        .{ "ye", "y", 100, 0, 100, 0 },
        .{ "y2", "y", 100, 0, 100, 50 },
        .{ "x1", "x", 0, 0, 100, 100 },
        .{ "xe", "x", 0, 100, 100, 0 },
        .{ "x2", "x", 100, 0, 100, 100 },
        .{ "oa", "o", 0, 0, 100, 40 },
        .{ "ob", "o", 100, 0, 100, 40 },
        .{ "oc", "o", 200, 0, 100, 60 },
        .{ "qa", "q", 0, 0, 100, 40 },
        .{ "qb", "q", 0, 0, 200, 100 },
        .{ "qc", "q", 100, 0, 200, 100 },
        .{ "ra", "r", 0, 0, 100, 20 },
        .{ "rb", "r", 0, 0, 200, 50 },
        .{ "sa", "s", 0, 0, 50, 40 },
        .{ "sb", "s", 50, 0, 50, 40 },
        .{ "ta", "t", 0, 0, 66.65625, 20 },
        .{ "tb", "t", 66.671875, 0, 66.65625, 40 },
        .{ "wa", "w", 0, 0, 100, 100 },
        .{ "wb", "w", 0, 0, 50, 25 },
        .{ "wf", "w", 50, 25, 50, 25 },
        .{ "ef", "e", 0, 0, 284, 90 },
        .{ "ei1", "e", 0, 0, 284, 60 },
        .{ "ei2", "e", 0, 60, 284, 30 },
        .{ "efl", "e", 0, 0, 358, 100 },
        .{ "gf", "g", 0, 0, 592, 46.671875 },
        .{ "gi1", "g", 0, 0, 592, 46.671875 },
        .{ "gi2", "g", 308, 13.328125, 284, 30 },
        .{ "gfl", "g", 308, 0, 358, 46.671875 },
        .{ "va", "v", 0, 0, 50, 70 },
        .{ "vi", "v", 0, 70, 50, 30 },
        .{ "vb", "v", 0, 70, 20, 30 },
        .{ "v1", "v", 20, 70, 10, 30 },
        .{ "v2", "v", 30, 70, 10, 30 },
        .{ "v3", "v", 40, 70, 10, 30 },
        .{ "vz", "v", 50, 0, 50, 100 },
        .{ "hg", "h", 0, 0, 100, 100 },
        .{ "ha", "h", 0, 0, 50, 70 },
        .{ "hb", "h", 0, 0, 100, 100 },
        .{ "h1", "h", 0, 70, 50, 30 },
        .{ "h2", "h", 50, 0, 50, 70 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><style>body{margin:0;font:16px/20px sans-serif}.mc{columns:3;column-gap:24px;width:900px;margin-bottom:20px}.in{columns:2;column-gap:8px}p{margin:0 0 10px}.ln{display:inline-block;vertical-align:top;width:100%;height:20px}.fl{float:left;width:70px;margin-right:6px}.c2{columns:2;column-gap:0;width:200px;margin-bottom:20px}.ib{display:inline-block;width:100%;height:30px;vertical-align:top}</style>
        \\<div id=a class=mc style="orphans:3;widows:3"><p id=a1><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=af class=fl style="height:90px"></div><p id=a2><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><p id=a3><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><p id=a4><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div>
        \\<div id=b class=mc style="orphans:2;widows:2"><p id=b1><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=bs style="column-span:all;height:16px"></div><p id=b2><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div>
        \\<div id=k class=c2><p id=k1><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=ke style="margin:10px 0"></div><div id=ks style="column-span:all;height:10px"></div></div>
        \\<div id=nm1 class=mc style="column-fill:auto;height:180px"><div style="height:100px;background:#9c6"></div><div id=nin1 class=in><p id=np1 class=l><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><p id=np2 class=l><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><p id=np3 class=l><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div><p id=np4 class=l><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div>
        \\<div id=nm2 class=mc style="column-fill:auto;height:120px"><div style="height:60px;background:#9c6"></div><div id=nin2 class=in><div style="height:400px;break-inside:avoid;background:linear-gradient(#36c,#c63)"></div></div></div>
        \\<div id=nm3 class=mc style="orphans:2;widows:2"><p id=np5 class=l><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=nin3 class=in><div id=nf1 class=fl style="height:70px"></div><p id=np6 class=l><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=nin4 class=in style="background:#fde"><p id=np7 class=l><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><p id=np8 class=l><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div><p id=np9 class=l><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div></div>
        \\<div id=z class=c2 style="column-fill:auto;height:100px"><div id=z1 style="height:100px"></div><div id=ze></div><div id=z2 style="height:50px"></div></div>
        \\<div id=y class=c2 style="column-fill:auto;height:100px"><div id=y1 style="height:100px"></div><div id=ye style="break-before:column"></div><div id=y2 style="height:50px"></div></div>
        \\<div id=x class=c2><div id=x1 style="height:100px"></div><div id=xe></div><div id=x2 style="height:100px"></div></div>
        \\<div id=o class=c2 style="column-fill:auto;height:60px;orphans:1;widows:2"><p id=oa><span class=ln></span><br><span class=ln></span></p><p id=ob><span class=ln></span><br><span class=ln></span></p><p id=oc><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div>
        \\<div id=q class=c2 style="column-fill:auto;height:100px;orphans:2;widows:3"><p id=qa><span class=ln></span><br><span class=ln></span></p><p id=qb><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><p id=qc><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div>
        \\<div id=r class=c2 style="orphans:1;widows:3"><p id=ra><span class=ln></span></p><p id=rb><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div>
        \\<div id=s class=c2 style="columns:4;orphans:1;widows:2"><p id=sa><span class=ln></span><br><span class=ln></span></p><p id=sb><span class=ln></span><br><span class=ln></span></p></div>
        \\<div id=t class=c2 style="columns:3;orphans:1;widows:2"><p id=ta><span class=ln></span></p><p id=tb><span class=ln></span><br><span class=ln></span></p></div>
        \\<div id=w style="columns:2;column-fill:auto;line-height:25px;width:100px;height:100px;gap:0;orphans:3;widows:1"><div id=wa><div id=wb style="height:25px"></div><br><div id=wf style="float:left;width:100%;height:25px"></div>&nbsp;<br><br></div></div>
        \\<div id=e class=mc style="column-fill:auto;height:100px"><div id=ef style="display:flex;flex-direction:column"><div id=ei1 style="height:60px;flex:none"></div><div id=ei2 style="height:30px;flex:none"><div id=efl style="float:left;width:50px;height:80px"></div></div></div></div>
        \\<div id=g class=mc><div id=gf style="display:flex;flex-direction:column"><div id=gi1 style="height:60px;flex:none"></div><div id=gi2 style="height:30px;flex:none"><div id=gfl style="float:left;width:50px;height:80px"></div></div></div></div>
        \\<div id=v style="columns:2;column-fill:auto;column-gap:0;width:100px;height:100px;orphans:2;widows:2"><div id=va style="contain:size;height:70px"></div><div id=vi style="break-before:avoid;columns:5;column-fill:auto;column-gap:0"><div id=vb style="break-inside:avoid;height:60px"></div><div id=v1 class=ib></div><br><div id=v2 class=ib></div><br><div id=v3 class=ib></div><br></div><div id=vz style="height:100px"></div></div>
        \\<div id=h style="columns:2;column-fill:auto;gap:0;width:100px;height:100px;margin-bottom:20px"><div id=hg style="display:grid;orphans:2;widows:2;line-height:0"><div id=ha style="height:70px"></div><div id=hb style="break-before:avoid"><span id=h1 style="display:inline-block;height:30px;width:50px"></span><span id=h2 style="display:inline-block;height:70px;width:50px"></span></div></div></div>
    , &cases));
}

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
