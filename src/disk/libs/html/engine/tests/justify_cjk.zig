// SPDX-License-Identifier: MIT
//! A justified line widened as Chrome 159 widens it (html.library
//! 1.67): before and after its CJK characters too, not at its spaces
//! only (`page/justify.zig`) - a text cut where it widens, an inline
//! box wider by what widens in it -, and the ideographic spaces at a
//! line's end hanging as Blink hangs them: where white space collapses
//! fully, where it is kept only as far as they overflow the last line,
//! not at all after a space that collapses; with `break-spaces` a line
//! may break after each.
//!
//! The test's font (`seam.Fixed`, every character as wide as its size
//! here) sets each character 20 wide at 20 pixels.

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

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined, .fixed = .{ .share = 64 } };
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

    fn box(laid: *Laid, id: []const u8) !page_mod.Rect {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        return laid.page.nodeBox(n) orelse error.NoBox;
    }
};

const style =
    \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px; line-height: 20px; width: 300px }
    \\.j { text-align: justify; text-align-last: justify }</style>
;

test "a justified line widens after each CJK character, the last what is left" {
    var laid: Laid = undefined;
    // 80 of text in 300: 220 at 3 places - after the first three
    // characters, none after the last -, each a third, the last what is
    // left.
    try laid.init(style ++
        \\<div class=j>漢字<span id=s>漢</span><span id=e>字</span></div>
    );
    defer laid.deinit();
    const each = @divTrunc(220 * unit, 3);
    const last = 220 * unit - 2 * each;
    try testing.expectEqual(40 * unit + 2 * each, (try laid.box("s")).x);
    // The span as wide as its character and what widens after it.
    try testing.expectEqual(20 * unit + last, (try laid.box("s")).width);
    try testing.expectEqual(@as(i32, 280 * unit), (try laid.box("e")).x);
}

test "a CJK character beside letters widens before it too, inside its inline box" {
    var laid: Laid = undefined;
    // ab漢字cd: before and after 漢, after 字 - 180 at 3 places, 60
    // each; the span from 40, 漢 at 100, 字 at 180, cd at 260.
    try laid.init(style ++
        \\<div class=j>ab<span id=s>漢字</span><span id=c>cd</span></div>
    );
    defer laid.deinit();
    const s = try laid.box("s");
    try testing.expectEqual(@as(i32, 40 * unit), s.x);
    try testing.expectEqual(@as(i32, 220 * unit), s.width);
    try testing.expectEqual(@as(i32, 260 * unit), (try laid.box("c")).x);
}

test "a line of letters widens at its spaces only, an inline block nowhere" {
    var laid: Laid = undefined;
    // a b: 240 after the space. 漢 [block] 漢: after the first 漢 and
    // before the second, none beside the block.
    try laid.init(style ++
        \\<div class=j>a <span id=b>b</span></div>
        \\<div class=j>漢<i id=i style="display: inline-block; width: 20px"></i><span id=k>漢</span></div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(i32, 280 * unit), (try laid.box("b")).x);
    // 240 at 2 places: the block at 140; the second 漢 at 280, what
    // widens before it in its span, which begins at 160.
    try testing.expectEqual(@as(i32, 140 * unit), (try laid.box("i")).x);
    try testing.expectEqual(@as(i32, 160 * unit), (try laid.box("k")).x);
    try testing.expectEqual(@as(i32, 140 * unit), (try laid.box("k")).width);
}

test "ideographic spaces at a line's end hang where white space collapses, kept ones only past the line" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div style="text-align: right"><span id=n>漢字</span>　</div>
        \\<div style="text-align: right; white-space: pre-wrap"><span id=p>漢字</span>　</div>
        \\<div style="width: min-content" id=m>漢　　</div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(i32, 260 * unit), (try laid.box("n")).x);
    try testing.expectEqual(@as(i32, 240 * unit), (try laid.box("p")).x);
    // Chrome counts them in the least width.
    try testing.expectEqual(@as(i32, 60 * unit), (try laid.box("m")).width);
}

test "ideographic spaces after a space that collapses begin the next line; with break-spaces one breaks after each" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div style="width: 100px"><span id=w>ab</span> 　　　　　　<span id=x>x</span></div>
        \\<div style="width: 60px; white-space: break-spaces" id=bs><span id=f>ああ</span>　　　　<span id=l>ああ</span></div>
    );
    defer laid.deinit();
    // ab / the six, overflowing / x.
    try testing.expectEqual(@as(i32, 0), (try laid.box("x")).x);
    try testing.expectEqual((try laid.box("w")).y + 40 * unit, (try laid.box("x")).y);
    // ああ　 / 　　　 / ああ.
    try testing.expectEqual(@as(i32, 0), (try laid.box("l")).x);
    try testing.expectEqual((try laid.box("f")).y + 40 * unit, (try laid.box("l")).y);
}

test "a justified line's characters hit and marked with the room after them, as Chrome 159 has them" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class=j id=d>漢字漢字</div>
    );
    defer laid.deinit();
    const each = @divTrunc(220 * unit, 3);
    const text = tree.findId(laid.doc.public.node, "d").?.first.?;
    // Chrome 159's caretPositionFromPoint: a character with the room
    // after it, before it in its first half - to 46.67 for the first,
    // 140 for the second -, after it in its second.
    for ([_][2]i32{ .{ 25, 0 }, .{ 60, 3 }, .{ 139, 3 }, .{ 141, 6 }, .{ 200, 6 }, .{ 290, 12 } }) |c| {
        const h = laid.page.hit(c[0] * unit, 10 * unit) orelse return error.NoHit;
        try testing.expectEqual(@as(u32, @intCast(c[1])), h.place.offset);
    }
    // The first character marked: 93.34 wide from 0, as Chrome's range.
    const r = (try laid.page.markText(.{ .node = text, .offset = 0 }, .{ .node = text, .offset = 3 })) orelse return error.NoMark;
    try testing.expectEqual(@as(i32, 0), r.x);
    try testing.expectEqual(20 * unit + each, r.width);
    // One fragment for each character: none empty after the last.
    const ls = laid.page.root.?.first.?.first.?.lines.?;
    try testing.expectEqual(@as(usize, 4), ls.fragments.len);
}
