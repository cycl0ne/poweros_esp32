// SPDX-License-Identifier: MIT
//! Round r40's review of the fragments of a box transformed in a
//! multi-column container's flow and of an inline box's parts kept
//! together (html.library 1.78), held against what Chrome 159 finds at a
//! point (`elementFromPoint`): each fragment found turned on its own, as
//! it is painted; a block put out of a positioned inline box that is
//! positioned itself over the box's second part, as Chrome paints the
//! inline box whole before it; an inline box transformed the containing
//! block of no box positioned in it.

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

/// Chrome 159's `elementFromPoint` every 20 pixels across (34) and down
/// (14) of the page below: `#` the box turned, `m` the multi-column
/// container, `.` neither.
const chrome_turned =
    \\..........mmm####mmmmmm####mmmm...
    \\..........mm########mm########m...
    \\..###.....mm####################..
    \\m#######mmm#####################..
    \\m#########m#####################..
    \\m##############################...
    \\#####################m#########...
    \\####################mmmmm######...
    \\####################mmmmmmm###m...
    \\mm#######mmm########mmmmmmmmmmm...
    \\.....####......####...............
    \\.......##.........#...............
    \\..................................
    \\..................................
;

test "a box turned in a multi-column container's flow found turned in each column on its own, as it is painted (1.78)" {
    var laid = try Laid.init(
        \\<!DOCTYPE html><style>body{margin:0}
        \\#mc{columns:3;column-gap:20px;width:620px;height:200px;column-fill:auto;position:absolute;left:0;top:0}
        \\#t{height:500px;background:red;transform:rotate(20deg)}</style>
        \\<div id=mc><div style="height:50px"></div><div id=t></div></div>
    );
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    try laid.expectGrid(chrome_turned);
}

/// As `chrome_turned`, of a multi-column container whose flow runs
/// across (`vertical-rl`): 14 across, 30 down - Chrome's view 600
/// pixels high.
const chrome_turned_across =
    \\mm###mmm......
    \\mm######......
    \\m########.....
    \\m########.....
    \\#########.....
    \\########......
    \\########......
    \\#######m......
    \\#######m......
    \\mm#####m......
    \\mm####mmmm....
    \\mm#####mmm....
    \\m#########....
    \\m###########..
    \\m##########...
    \\###########...
    \\###########...
    \\##########....
    \\##########....
    \\m#########....
    \\mmmm#####m....
    \\mmmmm####m....
    \\mmmm######....
    \\mmmm########..
    \\mmm#########..
    \\mmm########...
    \\mmm########...
    \\mm########....
    \\mm########....
    \\mm########....
;

test "a box turned in a multi-column container's flow running across found turned in each column on its own, as Chrome 159 turns it there (1.78)" {
    var laid = try Laid.init(
        \\<!DOCTYPE html><style>body{margin:0}
        \\#mc{columns:3;column-gap:20px;height:620px;width:200px;column-fill:auto;position:absolute;left:0;top:0;writing-mode:vertical-rl}
        \\#t{width:500px;background:red;transform:rotate(20deg)}</style>
        \\<div id=mc><div style="width:50px"></div><div id=t></div></div>
    );
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    try laid.expectGrid(chrome_turned_across);
}

const split_source =
    \\<!DOCTYPE html><style>body{margin:10px;font:20px/30px monospace}.o{position:relative;background:red}.i{position:relative;top:30px;background:blue}</style>
    \\<div>xx <span id=s1 class=o>AAAA<div id=d1 style="height:30px;position:relative;top:15px;background:lime">block</div>BBBBBBBBBBBB</span></div>
    \\<div style="margin-top:40px">xx <span id=s4 class=o style="filter:opacity(.99)">AAAA<div id=d4 style="height:30px;position:relative;top:15px;background:lime">block</div>BBBBBBBBBBBB</span></div>
;

test "a positioned block put out of a positioned or filtered inline box over the box's second part, as Chrome 159 paints the inline box whole first (1.78)" {
    var laid = try Laid.init(split_source);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    // The block moved 15 pixels down, over the second part's line: its
    // last 3 pixels on that line.
    for ([_][2][]const u8{ .{ "d1", "d1" }, .{ "d4", "d4" } }) |c| {
        const r = laid.rectOf(c[0]) orelse return error.NoBox;
        const x = @divTrunc(r.x, unit) + 5;
        const y = @divTrunc(r.y + r.height, unit) - 3;
        try testing.expectEqualStrings(c[1], laid.hitName(x, y));
    }
}

test "an inline box transformed holds no box positioned fixed or absolutely, put out of it or not, a filtered one does, as Chrome 159 has it (1.78)" {
    var laid = try Laid.init(
        \\<!DOCTYPE html><style>body{margin:0}.f{position:fixed;top:0;left:0;width:10px;height:10px}.a{position:absolute;top:0;left:0;width:10px;height:10px}</style>
        \\<div style="padding:100px">xx <span style="transform:rotate(0)">aa<div>blk<div id=f1 class=f></div></div>bb</span></div>
        \\<div style="padding:100px">xx <span style="translate:1px">aa<span id=f2 class=f></span>bb</span></div>
        \\<div style="padding:100px">xx <span style="rotate:5deg">aa<div>blk<div id=a3 class=a></div></div>bb</span></div>
        \\<div style="padding:100px">xx <span style="filter:blur(0)">aa<div>blk<div id=f4 class=f></div></div>bb</span></div>
    );
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    for ([_][]const u8{ "f1", "f2", "a3" }) |id| {
        const r = laid.rectOf(id) orelse return error.NoBox;
        try testing.expectEqual(@as(i32, 0), r.x);
        try testing.expectEqual(@as(i32, 0), r.y);
    }
    const r = laid.rectOf("f4") orelse return error.NoBox;
    try testing.expect(r.x > 0 and r.y > 0);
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

    fn rectOf(laid: *Laid, id: []const u8) ?page_mod.Rect {
        const node = tree.findId(laid.doc.public.node, id) orelse return null;
        return laid.page.nodeBox(node);
    }

    /// The id of what is found at (`x`, `y`) in pixels, its tag where it
    /// has none.
    fn hitName(laid: *Laid, x: i32, y: i32) []const u8 {
        const hit = laid.page.hit(x * unit + unit / 2, y * unit + unit / 2) orelse return "none";
        const n = hit.node orelse return "none";
        if (tree.attributeValue(n, "id")) |id| return id;
        return tree.nameOf(n);
    }

    /// What is found every 20 pixels against `chrome`'s grid (as
    /// `chrome_turned`): the points on an edge may fall either way.
    fn expectGrid(laid: *Laid, chrome: []const u8) !void {
        var ours: [600]u8 = undefined;
        var n: usize = 0;
        var unlike: usize = 0;
        var rows = std.mem.splitScalar(u8, chrome, '\n');
        var y: i32 = 0;
        while (rows.next()) |row| : (y += 20) {
            for (row, 0..) |want, i| {
                const got: u8 = switch (laid.hitId(@as(i32, @intCast(i)) * 20, y)) {
                    't' => '#',
                    'm' => 'm',
                    else => '.',
                };
                ours[n] = got;
                n += 1;
                if (got != want) unlike += 1;
            }
            ours[n] = '\n';
            n += 1;
        }
        if (unlike > 6) {
            std.debug.print("{d} unlike Chrome's:\n{s}\n", .{ unlike, ours[0..n] });
            return error.TestUnexpectedResult;
        }
    }

    /// The first letter of `hitName`'s id.
    fn hitId(laid: *Laid, x: i32, y: i32) u8 {
        const name = laid.hitName(x, y);
        return if (name.len > 0) name[0] else '.';
    }
};
