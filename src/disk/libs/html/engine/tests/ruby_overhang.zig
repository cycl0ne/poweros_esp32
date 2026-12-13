// SPDX-License-Identifier: MIT
//! Ruby annotations beside what is above and below their line, and in
//! rows, as Blink lays them out (html.library 1.63): a block's first
//! line's annotations reach into its top padding and, on a page that
//! holds an annotation, into the margins collapsed above it and the
//! room the block before it leaves at its end (`ComputeInitialBlockStartAnnotationSpace`);
//! a line's into the room the line before it leaves, the last line's
//! under it into the block's bottom padding (`SetAnnotationOverflow`);
//! an annotation's box as high as its font's content area, as an inline
//! box's is; and the annotations of the rubies on a line on one
//! baseline (`RubyBlockPositionCalculator`).
//!
//! The test's font (`seam.Fixed`) has a line of four fifths of the size
//! over the baseline and a fifth under it; its em box here is three
//! quarters of the size over the baseline, a quarter under it
//! (`em_share`) - each side out to a whole pixel, no further than the
//! line reaches. At 20 pixels a base's em box reaches 15 over its
//! baseline and 4 under it; an annotation, at half the size, is 8 over
//! its baseline and 2 under it: over the base it reaches 25 over the
//! baseline, 9 past a line of `normal` height (16 over, 4 under).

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
        laid.* = .{ .doc = undefined, .page = undefined, .fixed = .{ .em_share = 48 } };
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

    fn height(laid: *Laid, id: []const u8) !i32 {
        return (try laid.box(id)).height;
    }
};

test "a first line's annotations reach into the margins above its block and its top padding, not past a border or out of a flow root" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px }</style>
        \\<div id=margin style="margin-top: 6px"><ruby>x<rt>y</rt></ruby></div>
        \\<div id=border style="margin-top: 6px; border-top: 1px solid"><ruby>x<rt>y</rt></ruby></div>
        \\<div id=padding style="padding-top: 4px"><ruby>x<rt>y</rt></ruby></div>
        \\<div id=root style="margin-top: 6px; display: flow-root"><ruby>x<rt>y</rt></ruby></div>
        \\<div id=plain>x</div>
    );
    defer laid.deinit();
    // 9 past the line: 6 of it in the margin above, the line 3 down.
    try testing.expectEqual(@as(i32, 23 * unit), try laid.height("margin"));
    // Past a border, none: the line 9 down below it.
    try testing.expectEqual(@as(i32, 30 * unit), try laid.height("border"));
    // 4 in the padding, the line 5 down past it.
    try testing.expectEqual(@as(i32, 29 * unit), try laid.height("padding"));
    // A flow root's own padding alone, of none.
    try testing.expectEqual(@as(i32, 29 * unit), try laid.height("root"));
    try testing.expectEqual(@as(i32, 20 * unit), try laid.height("plain"));
}

test "a line's annotations reach into the room the line before leaves, and the block before; under the last, into the bottom padding" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px } .tall { line-height: 30px }</style>
        \\<div id=lines class=tall>x<br><ruby>x<rt>y</rt></ruby></div>
        \\<div id=under style="padding-bottom: 6px"><ruby style="ruby-position: under">x<rt>y</rt></ruby></div>
        \\<div style="border-top: 1px solid"></div>
        \\<div id=before class=tall style="padding-bottom: 3px">x</div>
        \\<div id=after><ruby>x<rt>y</rt></ruby></div>
    );
    defer laid.deinit();
    // Lines 30 high, 21 over the baseline and 9 under: the annotation 4
    // past the second, the first leaving 5 under its text's em box.
    try testing.expectEqual(@as(i32, 60 * unit), try laid.height("lines"));
    // Under the base, the annotation reaches 10 past the line, 6 of it
    // in the padding.
    try testing.expectEqual(@as(i32, 30 * unit), try laid.height("under"));
    // The block before leaves its 5 and its padding's 3: 8 for the 9.
    try testing.expectEqual(@as(i32, 21 * unit), try laid.height("after"));
}

test "an annotation's box is as high as its font's content area, its text where it was" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 40px }</style>
        \\<div id=div><ruby>x<rt id=rt>y</rt></ruby></div>
        \\<div><ruby>x<rt id=boxed style="padding-top: 1px">y</rt></ruby></div>
    );
    defer laid.deinit();
    // At 20 pixels its em box is 15 over the baseline, 4 under it; its
    // font's line 16 and 4: a pixel higher, up.
    const div = try laid.box("div");
    const rt = try laid.box("rt");
    try testing.expectEqual(@as(i32, 20 * unit), rt.height);
    try testing.expectEqual(div.y - unit, rt.y);
    // One with a padding over it is as high as that already.
    try testing.expectEqual(@as(i32, 21 * unit), (try laid.box("boxed")).height);
}

test "the annotations of the rubies on a line stand on one baseline" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px }</style>
        \\<div><ruby>x<rt id=big>y</rt></ruby> <ruby style="font-size: 10px">x<rt id=small>y</rt></ruby></div>
    );
    defer laid.deinit();
    // The big base's em box 15 over the baseline, the larger annotation
    // 2 under its own: their baseline 17 over the block's. The small
    // annotation, 4 over its baseline and 1 under, reaches to 21 - 4
    // below the big one's top at 25, not on its own base 8 over.
    const big = try laid.box("big");
    const small = try laid.box("small");
    try testing.expectEqual(big.y + 4 * unit, small.y);
    try testing.expectEqual(@as(i32, 5 * unit), small.height);
}
