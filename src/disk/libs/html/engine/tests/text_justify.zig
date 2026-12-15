// SPDX-License-Identifier: MIT
//! A justified line widened by its texts' `text-justify` (css.library
//! 1.39, html.library 1.68), as Chrome 159 widens it: each text by its
//! own value, not the block's - `inter-word` after spaces alone,
//! `inter-character` about each typographic character unit but a
//! cursive letter's, `none` nowhere, a line with none set at its start.
//! (A text read from right to left - widened in the order it is drawn,
//! from its end - needs the levels the test's font has not: htmlcompare
//! holds it against Chrome.) The numbers are Chrome's, measured in Ahem,
//! whose characters are as wide as their size, as the test's font
//! (`seam.Fixed`) sets each 20 wide at 20 pixels.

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

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},

    fn init(laid: *Laid, html: []const u8, text_justify: bool) !void {
        laid.* = .{ .doc = undefined, .page = undefined, .fixed = .{ .share = 64 } };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .text_justify = text_justify,
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn box(laid: *Laid, id: []const u8) !page_mod.Rect {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        return laid.page.nodeBox(n) orelse error.NoBox;
    }
};

const style =
    \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px; line-height: 20px; width: 300px }
    \\.j { text-align: justify; text-align-last: justify } .n { text-justify: none } .a { text-justify: auto }
    \\.w { text-justify: inter-word } .c { text-justify: inter-character } .d { text-justify: distribute }
    \\i { display: inline-block; width: 20px; height: 20px }</style>
;

test "text-justify: inter-word widens after spaces alone, not about CJK characters; none nowhere, the line at its start" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class="j w">漢字 <span id=s>漢</span>字</div>
        \\<div class="j n">ab <span id=n>cd</span></div>
    , true);
    defer laid.deinit();
    // 100 of text: 200 after the space.
    try testing.expectEqual(@as(i32, 260 * unit), (try laid.box("s")).x);
    try testing.expectEqual(@as(i32, 60 * unit), (try laid.box("n")).x);
}

test "text-justify: inter-character widens after each character, a space too; distribute is the same" {
    inline for (.{ "c", "d" }) |class| {
        var laid: Laid = undefined;
        try laid.init(style ++ "<div class=\"j " ++ class ++ "\">a<span id=b>b</span> <span id=c>c</span>d</div>", true);
        defer laid.deinit();
        // 100 of text, 200 at 4 places: after a, b, the space and c.
        try testing.expectEqual(@as(i32, 70 * unit), (try laid.box("b")).x);
        try testing.expectEqual(@as(i32, 70 * unit), (try laid.box("b")).width);
        try testing.expectEqual(@as(i32, 210 * unit), (try laid.box("c")).x);
    }
}

test "each text widened by its own text-justify: none in a line of auto, auto in a line of none (Chrome 159's text-justify-006)" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class=j>a <span class=n>b c</span> <span id=d>d</span></div>
        \\<div class="j n">a <span class=a>b <span id=e>c</span></span></div>
        \\<div class="j c">ab<span class=n>cd</span><span id=f>e</span>f</div>
    , true);
    defer laid.deinit();
    // 140 of text: 160 after the first space and the last; the one in
    // `none` none.
    try testing.expectEqual(@as(i32, 280 * unit), (try laid.box("d")).x);
    // The line of none widened after the space of auto in it.
    try testing.expectEqual(@as(i32, 280 * unit), (try laid.box("e")).x);
    // After a and b; cd none; before and after e: 180 at 4 places, 45
    // each - e's box from 170, what widens before it in it.
    try testing.expectEqual(@as(i32, 170 * unit), (try laid.box("f")).x);
    try testing.expectEqual(@as(i32, 110 * unit), (try laid.box("f")).width);
}

test "inter-character: a run of inline blocks one unit, a cursive script's letters kept together (wpt's atomic-inline and cursive)" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class="j c">X<i id=i></i><i></i><span id=x>X</span></div>
        \\<div class="j c">x<span id=a>مرح</span><span id=y>y</span></div>
    , true);
    defer laid.deinit();
    // 80 of text, 220 at 2 places: after the first X, before the last.
    try testing.expectEqual(@as(i32, 130 * unit), (try laid.box("i")).x);
    try testing.expectEqual(@as(i32, 170 * unit), (try laid.box("x")).x);
    try testing.expectEqual(@as(i32, 130 * unit), (try laid.box("x")).width);
    // 100 of text, 200 at 2 places: after x and before y, none in the
    // Arabic.
    try testing.expectEqual(@as(i32, 120 * unit), (try laid.box("a")).x);
    try testing.expectEqual(@as(i32, 60 * unit), (try laid.box("a")).width);
    try testing.expectEqual(@as(i32, 180 * unit), (try laid.box("y")).x);
}

test "a css.library before 1.39: every line widened as auto has it, whatever its text-justify" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class="j n">ab <span id=n>cd</span></div>
    , false);
    defer laid.deinit();
    try testing.expectEqual(@as(i32, 260 * unit), (try laid.box("n")).x);
}
