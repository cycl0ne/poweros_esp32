// SPDX-License-Identifier: MIT
//! Gap decorations (html.library 1.72, css.library 1.42): the rules a
//! grid, a flex container and a multi-column container draw in their
//! gaps (`page/gaps.zig`), held against where Chrome 159 draws them - the
//! rectangles of the references of web-platform-tests' css/css-gaps
//! tests it matches, in pixels from the container's border box -; their
//! colours by the lists in placement order; a vertical writing mode's
//! turned; a state that recolours them, the container laid out again;
//! none for a css.library before 1.42. Boxes of set sizes, no text.

const std = @import("std");
const testing = std.testing;
const sdk_html = @import("sdk").html;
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

    fn init(laid: *Laid, html: []const u8, gaps: bool) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .gaps = gaps,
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

/// A rule's rectangle in pixels: x, y, width, height.
fn px(r: GapRule) [4]f32 {
    const u: f32 = seam.unit;
    return .{ @as(f32, @floatFromInt(r.x)) / u, @as(f32, @floatFromInt(r.y)) / u, @as(f32, @floatFromInt(r.width)) / u, @as(f32, @floatFromInt(r.height)) / u };
}

fn expectRule(r: GapRule, want: [4]f32, down: bool) !void {
    const got = px(r);
    for (got, want) |g, w| {
        if (@abs(g - w) > 0.02) {
            std.debug.print("rule {any}, Chrome {any}\n", .{ got, want });
            return error.TestExpectedEqual;
        }
    }
    try testing.expectEqual(down, r.down);
}

test "a grid's rules where Chrome 159 draws them: the columns' broken at each row gap by intersection, the rows' across the tracks, the rows' over the columns (1.72)" {
    // css/css-gaps/grid/grid-gap-decorations-011.html and its reference.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.g { display: grid; grid-gap: 10px; grid-template-columns: 100px 100px 100px; height: 320px;
        \\  column-rule: 5px solid blue; row-rule: 5px solid red; column-rule-break: intersection }</style>
        \\<div id=g class=g><div></div><div></div><div></div><div></div><div></div><div></div><div></div><div></div><div></div></div>
    , true);
    defer laid.deinit();
    const rules = (try laid.box("g")).gap_rules;
    try testing.expectEqual(@as(usize, 8), rules.len);
    var i: usize = 0;
    for ([_]f32{ 102.5, 212.5 }) |x| {
        for ([_]f32{ 0, 110, 220 }) |y| {
            try expectRule(rules[i], .{ x, y, 5, 100 }, true);
            try testing.expectEqual(@as(u32, 0xFF0000FF), rules[i].colour.argb);
            i += 1;
        }
    }
    try expectRule(rules[6], .{ 0, 102.5, 320, 5 }, false);
    try expectRule(rules[7], .{ 0, 212.5, 320, 5 }, false);
    try testing.expectEqual(@as(u32, 0xFFFF0000), rules[7].colour.argb);
}

test "a grid's rules stop at an item spanning their gap, go through an empty cell with all, and none for a css.library before 1.42 (1.72)" {
    const html =
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.g { display: grid; gap: 20px; grid-template: repeat(2, 100px) / repeat(3, 100px); column-rule: 6px solid blue }
        \\.s { grid-column: span 2 }</style>
        \\<div id=g class=g><div class=s></div><div></div><div></div></div>
    ;
    var laid: Laid = undefined;
    try laid.init(html, true);
    defer laid.deinit();
    const rules = (try laid.box("g")).gap_rules;
    // The first column gap below the spanner alone, through the row gap
    // and the empty cell after; the second the whole height.
    try testing.expectEqual(@as(usize, 2), rules.len);
    try expectRule(rules[0], .{ 107, 120, 6, 100 }, true);
    try expectRule(rules[1], .{ 227, 0, 6, 220 }, true);
    var old: Laid = undefined;
    try old.init(html, false);
    defer old.deinit();
    try testing.expectEqual(@as(usize, 0), (try old.box("g")).gap_rules.len);
}

test "a flex container's rules: between the items of each line, between the lines joined where overlap-join meets, colours in placement order reversed (1.72)" {
    // css/css-gaps/flex/flex-gap-decorations-063.html and its reference.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.f { height: 110px; width: 340px; border: solid 2px; display: flex; gap: 10px; flex-wrap: wrap;
        \\  rule: 5px solid; row-rule-color: red; column-rule-color: blue; rule-break: intersection; rule-inset: overlap-join }
        \\.f > div { height: 50px } .r { display: flex; flex-direction: row-reverse; width: 200px; gap: 10px; column-rule: 2px solid; column-rule-color: red, lime, blue }
        \\.r > div { width: 40px; height: 10px }</style>
        \\<div id=f class=f><div style="width: 50px"></div><div style="width: 90px"></div><div style="width: 120px"></div><div style="width: 50px"></div>
        \\<div style="width: 80px"></div><div style="width: 30px"></div><div style="width: 70px"></div><div style="width: 130px"></div></div>
        \\<div id=r class=r><div></div><div></div><div></div><div></div></div>
    , true);
    defer laid.deinit();
    const rules = (try laid.box("f")).gap_rules;
    try testing.expectEqual(@as(usize, 7), rules.len);
    const columns = [_][2]f32{ .{ 54.5, 2 }, .{ 154.5, 2 }, .{ 284.5, 2 }, .{ 84.5, 54.5 }, .{ 124.5, 54.5 }, .{ 204.5, 54.5 } };
    for (columns, 0..) |c, i| try expectRule(rules[i], .{ c[0], c[1], 5, 57.5 }, true);
    // One rule between the lines, not one a junction apart.
    try expectRule(rules[6], .{ 2, 54.5, 340, 5 }, false);
    // Placed from the right: red, lime, blue from right to left.
    const reversed = (try laid.box("r")).gap_rules;
    try testing.expectEqual(@as(usize, 3), reversed.len);
    try testing.expect(reversed[0].x > reversed[1].x and reversed[1].x > reversed[2].x);
    try testing.expectEqual(@as(u32, 0xFFFF0000), reversed[0].colour.argb);
    try testing.expectEqual(@as(u32, 0xFF00FF00), reversed[1].colour.argb);
    try testing.expectEqual(@as(u32, 0xFF0000FF), reversed[2].colour.argb);
}

test "a multi-column container's rules: between its columns broken at its rows' gap, between its rows across it; right to left the first column gap at the right (1.72)" {
    // css/css-gaps/multicol/multicol-gap-decorations-001.html and
    // -multi-value-direction.html, and their references.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.m { border: 2px solid gray; width: 200px; height: 130px; column-count: 3; column-width: 60px; column-height: 60px;
        \\  gap: 10px; column-rule: 10px solid blue; row-rule: 10px solid gold; column-wrap: wrap }
        \\.m > p { height: 60px; margin: 0 }
        \\.d { column-count: 4; column-width: 50px; column-height: 50px; gap: 10px; column-wrap: wrap; width: 230px; height: 170px; direction: rtl;
        \\  column-rule: 10px solid; column-rule-color: red, green, blue; row-rule: 10px solid; row-rule-color: orange, purple }
        \\.d > div { width: 50px; height: 50px }</style>
        \\<div id=m class=m><p></p><p></p><p></p><p></p><p></p><p></p></div>
        \\<div id=d class=d><div></div><div></div><div></div><div></div><div></div><div></div><div></div><div></div><div></div><div></div><div></div><div></div></div>
    , true);
    defer laid.deinit();
    const rules = (try laid.box("m")).gap_rules;
    try testing.expectEqual(@as(usize, 5), rules.len);
    try expectRule(rules[0], .{ 62, 2, 10, 60 }, true);
    try expectRule(rules[1], .{ 62, 72, 10, 60 }, true);
    try expectRule(rules[2], .{ 132, 2, 10, 60 }, true);
    try expectRule(rules[3], .{ 132, 72, 10, 60 }, true);
    try expectRule(rules[4], .{ 2, 62, 200, 10 }, false);
    const d = (try laid.box("d")).gap_rules;
    // Three column gaps in each of three rows, then two row gaps.
    try testing.expectEqual(@as(usize, 11), d.len);
    try expectRule(d[0], .{ 170, 0, 10, 50 }, true);
    try testing.expectEqual(@as(u32, 0xFFFF0000), d[0].colour.argb);
    try expectRule(d[6], .{ 50, 0, 10, 50 }, true);
    try testing.expectEqual(@as(u32, 0xFF0000FF), d[6].colour.argb);
    try expectRule(d[9], .{ 0, 50, 230, 10 }, false);
    try testing.expectEqual(@as(u32, 0xFFFFA500), d[9].colour.argb);
    try testing.expectEqual(@as(u32, 0xFF800080), d[10].colour.argb);
}

test "a vertical grid's rules turned onto the page: its columns' across it, its rows' down it (1.72)" {
    // css/css-gaps/grid/grid-gap-decorations-writing-mode.html's first.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.g { writing-mode: vertical-lr; display: grid; grid-template: 50px 50px / 50px 50px; gap: 10px; column-rule: 4px solid blue; row-rule: 4px solid red; height: 110px }</style>
        \\<div id=g class=g><div></div><div></div><div></div><div></div></div>
    , true);
    defer laid.deinit();
    const rules = (try laid.box("g")).gap_rules;
    try testing.expectEqual(@as(usize, 2), rules.len);
    // The column gap - between the columns, down the lines - across the
    // page; the row gap down it.
    try expectRule(rules[0], .{ 0, 53, 110, 4 }, false);
    try expectRule(rules[1], .{ 53, 0, 4, 110 }, true);
}

test "a grid hovered into other rule colours and gaps: laid out again, its rules where and as they are now (1.72)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.g { display: grid; grid-template-columns: 100px 100px; gap: 10px; column-rule: 4px solid blue }
        \\.g:hover { column-rule-color: lime; column-gap: 30px }
        \\.g > div { height: 50px }</style>
        \\<div id=g class=g><div></div><div></div></div>
    , true);
    defer laid.deinit();
    const before = (try laid.box("g")).gap_rules;
    try testing.expectEqual(@as(usize, 1), before.len);
    try expectRule(before[0], .{ 103, 0, 4, 50 }, true);
    const node = tree.findId(laid.doc.public.node, "g").?;
    const hover = sdk_html.HTMLSTATE_HOVER;
    try testing.expect(try laid.page.setState(node, hover, hover));
    try testing.expectEqual(page_mod.Redrawn.laid_out, laid.page.redrawn);
    const after = (try laid.box("g")).gap_rules;
    try testing.expectEqual(@as(usize, 1), after.len);
    try expectRule(after[0], .{ 113, 0, 4, 50 }, true);
    try testing.expectEqual(@as(u32, 0xFF00FF00), after[0].colour.argb);
    // The colour alone: laid out again too, as the rules are made so.
    try testing.expect(try laid.page.setState(node, hover, 0));
    try expectRule((try laid.box("g")).gap_rules[0], .{ 103, 0, 4, 50 }, true);
}

test "clip on a box positioned absolutely: a point within its border box but outside the rectangle misses it, as in Chrome 159; a box not positioned so keeps none (1.72)" {
    // Chrome 159's elementFromPoint on this markup: #a at (15, 15) and
    // (40, 30); the body at (5, 5) and (55, 45) - outside rect(10px, 50px,
    // 40px, 10px) -; #b, static, at (5, 75) whatever its clip.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #a { position: absolute; left: 0; top: 0; width: 60px; height: 50px; background: green; clip: rect(10px, 50px, 40px, 10px) }
        \\#b { margin-top: 70px; width: 60px; height: 20px; clip: rect(10px, 50px, 15px, 10px) }</style>
        \\<div id=a></div><div id=b></div>
    , true);
    defer laid.deinit();
    const unit = seam.unit;
    const a = tree.findId(laid.doc.public.node, "a").?;
    const b = tree.findId(laid.doc.public.node, "b").?;
    const at = struct {
        fn node(page: *page_mod.Page, x: i32, y: i32) ?*const Node {
            const h = page.hit(x * unit, y * unit) orelse return null;
            return h.node;
        }
    };
    try testing.expectEqual(@as(?*const Node, a), at.node(laid.page, 15, 15));
    try testing.expectEqual(@as(?*const Node, a), at.node(laid.page, 40, 30));
    try testing.expect(at.node(laid.page, 5, 5) != a);
    try testing.expect(at.node(laid.page, 55, 45) != a);
    try testing.expectEqual(@as(?*const Node, b), at.node(laid.page, 5, 75));
    // It makes no stacking context (css/css-masking/clip/
    // clip-no-stacking-context.html): what it holds positioned with a
    // `z-index` stacks with the page's own.
    try testing.expect(!(try laid.box("a")).flags.stacking);
}

test "a flex container broken across columns: no rule in a row gap a break splits, a column rule ended before the break and begun again after it, set in by its caps (1.72)" {
    // css/css-break/flexbox/multi-line-row-flex-fragmentation-094.html
    // and css/css-gaps/flex/fragmentation/-004.html's way: Chrome 159
    // draws no row rule where the gap is split, and breaks a column
    // rule at the columns' edge.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }
        \\.m { columns: 2; height: 60px; column-width: 140px; width: 290px; gap: 10px }
        \\.f { border: 2px solid; width: 140px; display: flex; flex-wrap: wrap; row-rule: 5px solid gold; height: 180px; align-content: space-between }
        \\.f > div { width: 70px; height: 50px }
        \\.c { display: flex; column-gap: 10px; column-rule: 4px solid red; column-rule-inset-cap: 3px; width: 140px }
        \\.c > div { width: 40px; height: 100px }</style>
        \\<div class=m><div id=f class=f><div></div><div></div><div></div><div></div><div></div><div></div></div></div>
        \\<div class=m><div id=c class=c><div></div><div></div><div></div></div></div>
    , true);
    defer laid.deinit();
    try testing.expectEqual(@as(usize, 0), (try laid.box("f")).gap_rules.len);
    const rules = (try laid.box("c")).gap_rules;
    // Two column gaps, each in two pieces - the columns balanced, the
    // break 50px down the flow -: 3px in from the first column's top to
    // 3px above the break, then from 3px below it to 3px above the end:
    // Chrome's red from 3px to 46px down each column.
    try testing.expectEqual(@as(usize, 4), rules.len);
    // Each piece's rules together (`gaps.ofFlexBroken`, 1.72's review).
    try expectRule(rules[0], .{ 43, 3, 4, 44 }, true);
    try expectRule(rules[2], .{ 43, 53, 4, 44 }, true);
}
