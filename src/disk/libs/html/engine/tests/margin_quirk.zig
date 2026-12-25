// SPDX-License-Identifier: MIT
//! Host tests of round r36's quirky margins (html.library 1.74,
//! css.library 1.44's `css.Layout.margin_quirk`; the Quirks standard's
//! 3.2), as Chrome 159.0.8154.112 lays them out (Blink's
//! `HasMarginBlockStartQuirk`, `HasMarginBlockEndQuirk` and
//! `MarginStrut`): in quirks mode a body or a table cell passes over the
//! user agent's margins in `__qem` that meet its start - those of a
//! first child and of a first child's first child - and its end; an
//! author's margins, and those of a page in standards mode, kept.
//!
//! The font is the seam's fixed one set to Ahem's measures, each
//! character an em wide. The numbers are Chrome's, of the same page in
//! Ahem (the page at scratchpad pages/LEGACY/mq.html).

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const tree = @import("../tree.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

/// An element's border box from the root's: across and down, wide and
/// high; a size of -1 not looked at.
const Rect = struct { []const u8, f64, f64, f64, f64 };

const body =
    \\<head><style>body { margin: 0; font: 10px/10px Ahem } table { border-spacing: 0; font: 10px/10px Ahem } td { padding: 0; vertical-align: top } .a { margin-top: 10px; margin-bottom: 10px }</style></head>
    \\<body><div id=top><p id=p1>A</p><p id=p2>B</p></div><table id=t><tr><td id=td><p id=p3>C</p></td><td id=td2><div><p id=p5>E</p></div><h1 id=h1>H</h1></td><td id=td3><p id=p6 class=a>F</p></td><td id=td4><p id=p7 style="margin-bottom: 4px">G</p></td></tr></table><table id=t2><tr><td id=td5><p id=p8>C</p><p id=p9>D</p></td></tr></table><div id=d style="border-top: 1px solid"><p id=p4>D</p></div><ul id=u><li>x</li></ul><blockquote id=bq>q</blockquote><h2 id=h2>i</h2><p id=last>L</p></body></html>
;

fn mismatchesOf(text: []const u8, cases: []const Rect) !usize {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{ .share = 64 };
    const plain = fixed.fonts();
    const doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = plain,
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    const root = tree.findId(doc.public.node, "root") orelse return error.NoSuchElement;
    const rb = page.nodeBox(root) orelse return error.NoBox;
    var wrong: usize = 0;
    for (cases) |c| {
        const n = tree.findId(doc.public.node, c[0]) orelse return error.NoSuchElement;
        const r = page.nodeBox(n) orelse return error.NoBox;
        const got = [4]i32{ r.x - rb.x, r.y - rb.y, r.width, r.height };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, [4]f64{ c[1], c[2], c[3], c[4] }, names) |g, want, name| {
            if (want < 0) continue;
            const in64: i32 = @intFromFloat(@round(want * unit));
            if (@abs(g - in64) > 1) {
                std.debug.print("#{s}: {s} {d:.4}, Chrome {d:.4}\n", .{ c[0], name, @as(f64, @floatFromInt(g)) / unit, want });
                wrong += 1;
            }
        }
    }
    return wrong;
}

test "quirks mode: a body's and a table cell's first and last child pass over the user agent's quirky margins" {
    const cases = [_]Rect{
        // The body's first child's first child at the top; the next
        // paragraph's margins its own.
        .{ "top", 0, 0, -1, 30 },         .{ "p1", 0, 0, -1, 10 },         .{ "p2", 0, 20, -1, 10 },
        // A cell's first child and its first child's at its top, its
        // last child's quirky bottom margin passed over.
        .{ "t", 0, 40, 50, 46.78125 },    .{ "p3", 0, 40, 10, 10 },        .{ "p5", 10, 40, 20, 10 },
        .{ "h1", 10, 63.390625, 20, 10 }, .{ "t2", 0, 86.78125, 10, 30 },  .{ "p8", 0, 86.78125, 10, 10 },
        .{ "p9", 0, 106.78125, 10, 10 },
        // An author's margins kept; a bottom margin of the author's with
        // a quirky top.
         .{ "p6", 30, 50, 10, 10 },       .{ "p7", 40, 40, 10, 10 },
        // Past the start: the margins kept.
        .{ "d", 0, 116.78125, -1, 21 },   .{ "p4", 0, 127.78125, -1, 10 }, .{ "u", 0, 147.78125, -1, 10 },
        .{ "bq", 40, 167.78125, -1, 10 }, .{ "h2", 0, 190.21875, -1, 10 }, .{ "last", 0, 212.65625, -1, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesOf("<html id=root>" ++ body, &cases));
}

test "standards mode: the same margins kept" {
    const cases = [_]Rect{
        .{ "p1", 0, 10, -1, 10 }, .{ "p2", 0, 30, -1, 10 },
    };
    try testing.expectEqual(@as(usize, 0), try mismatchesOf("<!DOCTYPE html><html id=root>" ++ body, &cases));
}
