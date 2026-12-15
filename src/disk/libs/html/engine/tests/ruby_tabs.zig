// SPDX-License-Identifier: MIT
//! An annotation of `ruby-overhang: spaces` hanging over kept tabs, as
//! Chrome 159 hangs it (html.library 1.67): a tab's width is where it
//! stands, so the line's walk sets the column's edges as it comes to
//! them (`line.zig`'s `Pen`) - its start over the tabs just walked, its
//! end over the tabs after it, which Blink measures from where the
//! column would end were the annotation not to hang over them, and
//! pulls back then. And a tab's stop skipped where it would come nearer
//! than half a `0` of the block's font, as Blink skips it since its
//! `TabStopThresholdCh` (half a space in Chrome 159).
//!
//! The test's font (`seam.Fixed`, every character as wide as its size
//! here) sets a base `あ` 20 wide at 20 pixels and each character of an
//! annotation 10 wide.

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

    fn x(laid: *Laid, id: []const u8) !i32 {
        return (try laid.box(id)).x;
    }
};

const style =
    \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px; white-space: pre; tab-size: 20px; width: max-content }
    \\ruby { ruby-overhang: spaces; ruby-align: center }</style>
;

test "an annotation hangs over the tabs beside its column as far as its inset, the line no wider for them" {
    var laid: Laid = undefined;
    // The annotation 100 wide over a base 20 wide: 40 to hang at each
    // end, over the tab before - 20 - and the tab after, pulled back over
    // it: its base from 60, the last あ at 120.
    try laid.init(style ++
        \\<div id=line>あ&#9;<ruby><span id=base>あ</span><rt>ああああああああああ</rt></ruby>&#9;<span id=after>あ</span></div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(i32, 120 * unit), try laid.x("after"));
    try testing.expectEqual(@as(i32, 60 * unit), try laid.x("base"));
    try testing.expectEqual(@as(i32, 140 * unit), (try laid.box("line")).width);
}

test "the tabs after a column are measured where it would end unhung, as Blink measures them" {
    var laid: Laid = undefined;
    // The column from 20 to 70 hangs 15 past its end: the two tabs are
    // measured from 70 - 10 and 20 wide -, then pulled back by 15, so the
    // last あ is at 85, not at a stop.
    try laid.init(style ++
        \\<div>あ<ruby>あ<rt>あああああ</rt></ruby>&#9;&#9;<span id=after>あ</span></div>
        \\<div>あ<ruby>あ<rt>あああああ</rt></ruby>&#9;　&#9;<span id=spaced>あ</span></div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(i32, 85 * unit), try laid.x("after"));
    // The first tab hangs 10, the ideographic space 5 more; the second
    // tab measured where it stands then, at 85, to 100.
    try testing.expectEqual(@as(i32, 100 * unit), try laid.x("spaced"));
}

test "the start hangs over tabs and white space together, as far as the inset" {
    var laid: Laid = undefined;
    // a, two ideographic spaces, a tab to 80 and a space to 100: the
    // column hangs 40 back over them, from 60: its base from 100.
    try laid.init(style ++
        \\<div><span id=a>a</span>　　&#9;　<ruby><span id=base>あ</span><rt>ああああああああああ</rt></ruby>　&#9;<span id=after>a</span></div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(i32, 100 * unit), try laid.x("base"));
    // After it, the space and the tab - measured from 180, to 200 -
    // pulled back by 40: the a at 160.
    try testing.expectEqual(@as(i32, 160 * unit), try laid.x("after"));
}

test "a tab nearer its stop than half a `0` of the block's font goes on to the next" {
    var laid: Laid = undefined;
    // The block's `0` is 20 wide: a tab 9 from its stop goes to the
    // one after, one 10 from it stops there - and one of text twice the
    // size 15 from it too, by the block's `0`, not its own.
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px; white-space: pre; tab-size: 40px }
        \\i { display: inline-block; height: 1px }</style>
        \\<div><i style="width: 31px"></i>&#9;<span id=far>x</span></div>
        \\<div><i style="width: 30px"></i>&#9;<span id=near>x</span></div>
        \\<div><i style="width: 25px"></i><span style="font-size: 40px">&#9;</span><span id=big>x</span></div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(i32, 80 * unit), try laid.x("far"));
    try testing.expectEqual(@as(i32, 40 * unit), try laid.x("near"));
    try testing.expectEqual(@as(i32, 40 * unit), try laid.x("big"));
}
