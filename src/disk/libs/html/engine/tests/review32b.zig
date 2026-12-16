// SPDX-License-Identifier: MIT
//! Columns as Chrome 159 breaks them, html.library 1.70's review: a
//! spanner in a block of the flow - the margins at the end of the set
//! before it in no guess of the set's height, the margins collapsed
//! above the block's top ending that set where the spanner is first in
//! it - kept where the set holds nothing above them -, its bottom margin
//! collapsing with none past the block's end -; a
//! spanner whose top margin is below zero shown over the end of the set
//! before it; boxes of no height where a column ends found in the column
//! Chrome 159 shows them in - at the end of that one, at the top of the
//! next where the break cut off a margin above them, where the break
//! after them is avoided, where blocks they hold go on below them, in a
//! spanner -; containers in containers, each short of room, laid out
//! again no more than once for the innermost. Each element's
//! `getBoundingClientRect` in Chrome 159 - for a box broken across
//! columns, the rectangle that joins its pieces -, in pixels across from
//! the left of the box it is measured from and down from its top. And
//! such columns laid out again - restyled, at another width - as they
//! were laid out first.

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

/// Spanners in blocks of the flow, a spanner with a top margin below
/// zero, boxes of no height where a column ends.
const review_page =
    \\<!DOCTYPE html><style>body{margin:0;font:16px/20px sans-serif}.mc{columns:3;column-gap:24px;width:900px;margin-bottom:20px}p{margin:0 0 10px}.ln{display:inline-block;vertical-align:top;width:100%;height:20px}.sp{column-span:all;height:16px}.c2{columns:2;column-gap:0;width:200px;margin-bottom:20px;column-fill:auto;height:100px}.g{height:100px}.h{height:50px}</style>
    \\<div id=e class=mc><div><p id=ep><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=es class=sp></div></div></div>
    \\<div id=d class=mc><p id=dp><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div><div id=ds class=sp style="margin-top:5px"></div><p id=dq><span class=ln></span><br><span class=ln></span></p></div></div>
    \\<div id=f class=mc><div style="padding-top:4px"><p id=fp><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=fs class=sp style="margin-top:3px"></div><p id=fq><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div></div>
    \\<div id=g class=mc><div><p style="margin:0"><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=gs class=sp style="margin-bottom:7px"></div></div><p id=gq style="margin:9px 0 0"><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div>
    \\<div id=h class=mc><div style="margin-bottom:12px"><p style="margin:0"><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=hs class=sp style="margin-bottom:7px"></div></div><p id=hq style="margin:0"><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p></div>
    \\<div id=n class=mc><p id=np><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span></p><div id=ns class=sp style="margin-top:-8px"></div><p id=nq><span class=ln></span></p></div>
    \\<div id=i class=mc><div style="margin-top:20px"><div id=is class=sp></div><p id=iq><span class=ln></span></p></div></div>
    \\<div id=j class=mc><div><div style="height:0;margin-bottom:20px"></div><div id=js class=sp style="margin-top:6px"></div></div><p id=jq><span class=ln></span></p></div>
    \\<div id=v1 class=c2><div class=g></div><div id=v1e style="margin-top:10px"></div><div class=h></div></div>
    \\<div id=v2 class=c2><div class=g style="margin-bottom:10px"></div><div id=v2e></div><div class=h></div></div>
    \\<div id=v3 class=c2><div style="height:90px"></div><div id=v3e style="margin-top:10px"></div><div class=h></div></div>
    \\<div id=v4 class=c2><div class=g></div><div id=v4e></div><div class=h style="margin-top:10px"></div></div>
    \\<div id=v8 class=c2><div class=g></div><div id=v8a></div><div id=v8b style="margin-top:6px"></div><div class=h></div></div>
    \\<div id=w2 class=c2><div class=g></div><div id=w2e style="break-after:avoid"></div><div class=h></div></div>
    \\<div id=b class=c2><div class=g></div><div id=be style="break-after:column"></div><div class=h></div></div>
    \\<div id=z class=c2><div class=g></div><div id=ze style="height:0"><div style="height:30px"></div></div><div style="height:20px"></div></div>
    \\<div id=c class=c2 style="column-fill:balance;height:auto"><div style="height:60px"></div><div id=ce></div><div class=sp style="height:auto"><div id=ca></div><span class=ln></span><div id=cb></div></div><div style="height:40px"></div></div>
    \\<div id=u class=c2><div style="height:80px"></div><div id=ue></div><div style="height:30px"></div></div>
;

test "spanners in blocks of the flow, a top margin below zero, boxes of no height where a column ends - as Chrome 159 breaks them (1.70's review)" {
    const cases = [_]Case{
        .{ "ep", "e", 0, 0, 900, 40 },
        .{ "es", "e", 0, 40, 900, 16 },
        .{ "dp", "d", 0, 0, 900, 40 },
        .{ "ds", "d", 0, 45, 900, 16 },
        .{ "dq", "d", 0, 61, 284, 40 },
        .{ "fp", "f", 0, 0, 900, 44 },
        .{ "fs", "f", 0, 47, 900, 16 },
        .{ "fq", "f", 0, 63, 592, 40 },
        .{ "gs", "g", 0, 40, 900, 16 },
        .{ "gq", "g", 0, 63, 900, 89 },
        .{ "hs", "h", 0, 40, 900, 16 },
        .{ "hq", "h", 0, 63, 900, 92 },
        .{ "np", "n", 0, 0, 592, 40 },
        .{ "ns", "n", 0, 32, 900, 16 },
        .{ "nq", "n", 0, 48, 284, 20 },
        .{ "is", "i", 0, 20, 900, 16 },
        .{ "iq", "i", 0, 36, 284, 20 },
        .{ "js", "j", 0, 26, 900, 16 },
        .{ "jq", "j", 0, 42, 284, 20 },
        .{ "v1e", "v1", 100, 0, 100, 0 },
        .{ "v2e", "v2", 100, 0, 100, 0 },
        .{ "v3e", "v3", 0, 100, 100, 0 },
        .{ "v4e", "v4", 0, 100, 100, 0 },
        .{ "v8a", "v8", 0, 100, 100, 0 },
        .{ "v8b", "v8", 100, 0, 100, 0 },
        .{ "w2e", "w2", 100, 0, 100, 0 },
        .{ "be", "b", 0, 100, 100, 0 },
        .{ "ze", "z", 100, 0, 100, 0 },
        .{ "ce", "c", 100, 30, 100, 0 },
        .{ "ca", "c", 0, 30, 200, 0 },
        .{ "cb", "c", 0, 50, 200, 0 },
        .{ "ue", "u", 0, 80, 100, 0 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(review_page, &cases));
}

test "containers in containers four deep, each short of room, the innermost laid out again once - as Chrome 159 balances them (1.70's review)" {
    const cases = [_]Case{
        .{ "m1", "m1", 0, 0, 800, 180 },
        .{ "m2", "m1", 0, 0, 800, 180 },
        .{ "m3", "m1", 201.5, 0, 598.5, 180 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatches(
        \\<!DOCTYPE html><html><head><meta charset="utf-8"><style>body{margin:0;font:12px/14px sans-serif}.mc{columns:2;column-gap:6px;background:rgba(0,0,80,.05)}p{margin:0 0 4px}.ln{display:inline-block;vertical-align:top;width:100%;height:14px;background:#8ac}.fl{float:left;width:30%;background:#36c}</style></head><body><div id=m1 class=mc><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p><div id=m2 class=mc><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p><div id=m3 class=mc><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p><div id=m4 class=mc><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p><p><span class=ln></span><br><span class=ln></span><br></p><div style="height:120px;contain:size;background:#9c9"></div><p><span class=ln></span><br><span class=ln></span><br></p><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p></div><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p></div><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p></div><p><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br><span class=ln></span><br></p></div></body></html>
    , &cases));
}

/// The elements of `review_page` measured.
const review_ids = [_][]const u8{ "ep", "es", "dp", "ds", "dq", "fp", "fs", "fq", "gs", "gq", "hs", "hq", "np", "ns", "nq", "is", "iq", "js", "jq", "v1e", "v2e", "v3e", "v4e", "v8a", "v8b", "w2e", "be", "ze", "ce", "ca", "cb", "ue", "e", "d", "f", "g", "h", "n", "i", "j", "v1", "v2", "v3", "v4", "v8", "w2", "b", "z", "c", "u" };

test "spanners in blocks of the flow and boxes of no height where a column ends laid out again after a restyle and at another width as they were laid out first (1.70's review)" {
    var again = try Laid.init(review_page);
    defer again.deinit();
    try again.page.layOut(800, 600);
    try restyle(again.doc);
    try again.page.layOut(800, 600);
    try again.page.layOut(500, 600);
    try again.page.layOut(800, 600);
    // Laid out once with those styles from the start.
    var fresh = try Laid.init(review_page);
    defer fresh.deinit();
    try restyle(fresh.doc);
    try fresh.page.layOut(800, 600);
    var wrong: usize = 0;
    for (review_ids) |id| {
        const a = again.page.nodeBox(tree.findId(again.doc.public.node, id).?) orelse return error.NoBox;
        const b = fresh.page.nodeBox(tree.findId(fresh.doc.public.node, id).?) orelse return error.NoBox;
        if (a.x != b.x or a.y != b.y or a.width != b.width or a.height != b.height) {
            std.debug.print("#{s}: laid out again {d},{d} {d}x{d}, first {d},{d} {d}x{d}\n", .{ id, a.x, a.y, a.width, a.height, b.x, b.y, b.width, b.height });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

/// The spanners' margins changed, a box of no height's break after it
/// avoided, a paragraph after a spanner without its margin.
fn restyle(doc: *tree.Doc) !void {
    const styles = [_][2][]const u8{
        .{ "es", "margin-top: 12px" },
        .{ "ds", "margin-top: 9px; margin-bottom: 4px" },
        .{ "gq", "margin: 0" },
        .{ "v2e", "break-after: avoid" },
        .{ "ns", "margin-top: -14px" },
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
