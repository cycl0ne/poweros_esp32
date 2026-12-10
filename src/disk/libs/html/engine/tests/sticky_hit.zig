// SPDX-License-Identifier: MIT
//! What is at a point of a page with boxes `sticky` (html.library 1.55),
//! as Chrome 158's `elementFromPoint` finds it at several places the
//! page and a box in it are scrolled to: a sticky box found where it is
//! held, and what is in it with it - in its flow, and in boxes
//! positioned in it, with or without a `z-index` of their own, where it
//! makes a stacking context of its own (`z-index` given) as GitHub's
//! header over a file does, holding its Raw button in a box positioned
//! absolutely. A sticky box pushed back up by the end of what holds it,
//! and one in a box that scrolls, likewise. Each point said as Chrome
//! has it: the `id` of the element it is in, or of the nearest one
//! around that with an `id`, or the tag of one with none around it.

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
const Node = tree.Node;

const page_html =
    \\<!DOCTYPE html><style>body { margin: 0 } a { display: block; height: 20px } div { box-sizing: border-box }</style>
    \\<div style="height: 50px"></div>
    \\<div id=p style="position: sticky; top: 0; height: 30px; background: silver"><a id=pa href=#a style="width: 100px; margin-left: 10px"></a></div>
    \\<div style="height: 100px"></div>
    \\<div id=g style="position: sticky; top: 30px; z-index: 4; height: 40px; background: gray"><div id=gb style="position: absolute; top: 0; right: 0; width: 120px; height: 40px"><a id=ga href=#b style="width: 60px; margin: 10px"></a></div><div id=gr style="position: relative; z-index: 1; width: 80px; height: 40px"><a id=gra href=#c></a></div></div>
    \\<div style="height: 400px"></div>
    \\<div id=c style="height: 300px; background: #eee"><div id=e style="position: sticky; top: 70px; z-index: 1; height: 50px; background: tan"><div id=eb style="position: absolute; left: 150px; top: 5px; width: 100px; height: 40px"><a id=ea href=#d style="width: 50px"></a></div></div></div>
    \\<div id=s style="overflow: auto; height: 100px; width: 200px; scrollbar-width: none"><div style="height: 50px"></div><div id=st style="position: sticky; top: 0; z-index: 2; height: 30px; background: pink"><div id=sb style="position: absolute; left: 20px; top: 0; width: 50px; height: 30px"><a id=sa href=#e></a></div></div><div style="height: 500px"></div></div>
    \\<div style="height: 1000px"></div>
;

/// What Chrome says is at a point: the element's `id`, or the nearest
/// one's around it, or the tag of an element with none around it.
fn named(found: ?*const Node) []const u8 {
    const first = found orelse return "none";
    var at: ?*const Node = first;
    while (at) |n| : (at = n.parent) {
        if (n.kind != tree.ELEMENT) continue;
        if (tree.attributeValue(n, "id")) |id| return id;
    }
    return if (tree.isHtml(first, .div)) "DIV" else if (tree.isHtml(first, .body)) "BODY" else "other";
}

/// Whether an id is a link's, as Chrome's would be followed there.
fn isLink(id: []const u8) bool {
    for ([_][]const u8{ "pa", "ga", "gra", "ea", "sa" }) |link| {
        if (std.mem.eql(u8, id, link)) return true;
    }
    return false;
}

test "what is at a point where boxes are sticky, as Chrome 158 finds it: a sticky box where it is held, and what is in it - in its flow, positioned in it, in the stacking context it makes - with it, at five places the page is scrolled to and in a box that scrolls" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, page_html, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(400, 300);

    // Chrome 158's `elementFromPoint` at these points of the viewport,
    // the page scrolled down so far.
    const points = [_][2]i32{ .{ 20, 10 }, .{ 50, 40 }, .{ 300, 40 }, .{ 300, 50 }, .{ 30, 50 }, .{ 180, 80 }, .{ 220, 90 }, .{ 30, 100 }, .{ 200, 120 }, .{ 160, 120 } };
    const Scrolled = struct { y: i32, found: [points.len][]const u8 };
    const chrome = [_]Scrolled{
        .{ .y = 0, .found = .{ "DIV", "DIV", "DIV", "p", "pa", "DIV", "DIV", "DIV", "DIV", "DIV" } },
        .{ .y = 40, .found = .{ "pa", "DIV", "DIV", "DIV", "DIV", "DIV", "DIV", "DIV", "DIV", "DIV" } },
        .{ .y = 200, .found = .{ "pa", "gra", "ga", "ga", "gr", "DIV", "DIV", "DIV", "DIV", "DIV" } },
        .{ .y = 600, .found = .{ "pa", "gra", "ga", "ga", "gr", "ea", "eb", "e", "c", "c" } },
        .{ .y = 900, .found = .{ "e", "gra", "ga", "ga", "gr", "st", "BODY", "s", "DIV", "DIV" } },
    };
    var wrong: usize = 0;
    for (chrome) |at| {
        _ = try page.scrollNode(null, 0, at.y * unit);
        for (points, at.found) |point, want| {
            const hit = page.hit(point[0] * unit, (at.y + point[1]) * unit);
            const got = named(if (hit) |h| h.node else null);
            const linked = if (hit) |h| h.link != null else false;
            if (!std.mem.eql(u8, got, want) or linked != isLink(want)) {
                std.debug.print("scrolled {d}, at {d},{d}: {s}{s}, Chrome {s}\n", .{ at.y, point[0], point[1], got, if (linked) " (a link)" else "", want });
                wrong += 1;
            }
        }
    }
    // The box that scrolls, 20 down the viewport with the page at 900,
    // scrolled 100 itself: its sticky box held at its top, the link in
    // the box positioned in that.
    _ = try page.scrollNode(null, 0, 900 * unit);
    const s = tree.findId(doc.public.node, "s").?;
    _ = try page.scrollNode(s, 0, 100 * unit);
    const inside = [_]struct { [2]i32, []const u8 }{ .{ .{ 30, 5 }, "sa" }, .{ .{ 30, 25 }, "gra" }, .{ .{ 100, 5 }, "st" }, .{ .{ 30, 50 }, "s" } };
    for (inside) |case| {
        const hit = page.hit(case[0][0] * unit, (900 + 20 + case[0][1]) * unit);
        const got = named(if (hit) |h| h.node else null);
        if (!std.mem.eql(u8, got, case[1])) {
            std.debug.print("in the scroller, at {d},{d}: {s}, Chrome {s}\n", .{ case[0][0], case[0][1], got, case[1] });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}
