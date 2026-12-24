// SPDX-License-Identifier: MIT
//! Round r34's third review (html.library 1.72): gap decorations of
//! grids, flex containers and multi-column containers broken across the
//! columns of a multi-column container they are in, as Chrome 159
//! draws them - each piece a container of its own, a gap a break is in
//! suppressed but still numbered -, and a column of flex items in more
//! lines than one broken line by line. Boxes of set sizes, no text; the
//! numbers are those of the references of web-platform-tests'
//! css/css-gaps and css/css-break/flexbox tests Chrome 159 matches.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Box = box_mod.Box;
const Node = tree.Node;
const GapRule = box_mod.GapRule;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn box(laid: *Laid, id: []const u8) !*Box {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        return boxOf(laid.page.root.?, n) orelse error.NoBox;
    }
};

fn boxOf(b: *Box, node: *const Node) ?*Box {
    if (b.node == node and !b.flags.anonymous and b.pseudo == .none) return b;
    var at = b.first;
    while (at) |k| : (at = k.next) {
        if (boxOf(k, node)) |found| return found;
    }
    return null;
}

fn px(v: i32) f32 {
    return @as(f32, @floatFromInt(v)) / @as(f32, seam.unit);
}

fn expectRule(r: GapRule, want: [4]f32) !void {
    const got = [4]f32{ px(r.x), px(r.y), px(r.width), px(r.height) };
    for (got, want) |g, w| {
        if (@abs(g - w) > 0.02) {
            std.debug.print("rule {any}, Chrome {any}\n", .{ got, want });
            return error.TestExpectedEqual;
        }
    }
}

test "a grid broken across columns: each piece's column rules from its top to its end, a row gap a break suppresses neither ruled nor a junction (1.72's review)" {
    // css/css-gaps/grid/fragmentation/grid-gap-decorations-fragmentation-008
    // and its reference: down the flow, three columns 100px high.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.m { height: 100px; width: 320px; columns: 3; column-fill: auto; column-gap: 10px }
        \\.g { display: grid; grid-template-columns: repeat(2, 1fr); grid-template-rows: repeat(4, 50px); column-gap: 10px; row-gap: 20px;
        \\  row-rule: solid 10px red; row-rule-break: intersection; row-rule-inset-cap-start: 1px;
        \\  column-rule: solid 6px blue; column-rule-break: intersection; column-rule-inset-cap-start: 1px; column-rule-inset-junction-end: 0px }</style>
        \\<div class=m><div id=g class=g><div></div><div></div><div></div><div></div><div></div><div></div><div></div><div></div></div></div>
    );
    defer laid.deinit();
    const rules = (try laid.box("g")).gap_rules;
    try testing.expectEqual(@as(usize, 9), rules.len);
    // Chrome's blue: 1 to 50 and 70 to 100 in the first column, 1 to 20
    // and 40 to 100 in the second, 1 to 50 in the third.
    const down = [_][2]f32{ .{ 1, 49 }, .{ 70, 30 }, .{ 101, 19 }, .{ 140, 60 }, .{ 201, 49 } };
    for (down, rules[0..5]) |d, r| {
        try expectRule(r, .{ 47, d[0], 6, d[1] });
        try testing.expect(r.down);
    }
    // Its red: the first row gap's in the first column, the second's in
    // the second; none in the third, which a break splits.
    for (rules[5..]) |r| try testing.expect(!r.down);
    try testing.expectEqual(@as(f32, 55), px(rules[5].y));
    try testing.expectEqual(@as(f32, 125), px(rules[7].y));
}

test "a column of flex items in more lines than one broken line by line: an item a break is forced before in the next column, the line beside it broken at the column's end (1.72's review)" {
    // css/css-break/flexbox/multi-line-column-flex-fragmentation-021's
    // and -030's way.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.m { columns: 2; column-fill: auto; column-gap: 0; height: 100px; width: 100px }
        \\.f { display: flex; flex-direction: column; flex-wrap: wrap; height: 200px; width: 50px }
        \\.f > div { width: 25px }</style>
        \\<div class=m><div class=f><div id=a style="height: 60px"></div><div id=b style="height: 60px; break-before: column"></div><div id=c style="height: 150px"></div></div></div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(f32, 0), px((try laid.box("a")).y));
    // The next column's top, 100px down the flow.
    try testing.expectEqual(@as(f32, 100), px((try laid.box("b")).y));
    const c = try laid.box("c");
    try testing.expectEqual(@as(f32, 0), px(c.y));
    try testing.expectEqual(@as(f32, 150), px(c.height));
}

test "a multi-column container broken by another: a row gap at the break suppressed but numbered, a row going on past it no gap (1.72's review)" {
    // css/css-gaps/multicol/fragmentation/multicol-gap-decorations-
    // fragmentation-002 and -004: Chrome's red and green in the first
    // column, green and blue in the second; red first after a row that
    // goes on.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.o { columns: 2; column-fill: auto; column-gap: 40px; width: 240px; height: 160px }
        \\.i { column-count: 1; column-width: 100px; column-height: 40px; column-wrap: wrap; row-gap: 20px;
        \\  row-rule: 10px solid; row-rule-color: red, repeat(auto, green, yellow), blue }
        \\.i > div { height: 40px }
        \\.o4 { height: 110px } .o4 .i { column-height: 80px; row-rule-color: red, green, blue, purple }</style>
        \\<div class=o><div id=i class=i><div></div><div></div><div></div><div></div><div></div><div></div></div></div>
        \\<div class="o o4"><div style="height: 40px"></div><div id=j class=i><div></div><div></div><div></div><div></div></div></div>
    );
    defer laid.deinit();
    const rules = (try laid.box("i")).gap_rules;
    const want = [_]u32{ 0xFFFF0000, 0xFF008000, 0xFF008000, 0xFF0000FF };
    try testing.expectEqual(want.len, rules.len);
    for (want, rules) |w, r| try testing.expectEqual(w, r.colour.argb);
    const four = (try laid.box("j")).gap_rules;
    try testing.expect(four.len > 0);
    try testing.expectEqual(@as(u32, 0xFFFF0000), four[0].colour.argb);
}
