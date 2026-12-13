// SPDX-License-Identifier: MIT
//! A ruby annotation and emphasis marks set by the em boxes of the text
//! (html.library 1.62), as Blink sets them: an annotation as high as the
//! em boxes of its text whatever its `line-height` (the system's sheet's
//! `rt { line-height: normal }`), set on the em boxes of its base's
//! text; emphasis marks past the em box of their text, the line grown by
//! half an em beside it. And the controls Blink leaves out where spaces
//! are kept: a carriage return and a form feed take no room in `pre`;
//! a form feed is no white space where white space collapses.
//!
//! The test's font (`seam.Fixed`) has a line of four fifths of the size
//! over the baseline and a fifth under it, a character half an em
//! across; its em box here is three quarters of the size over the
//! baseline, a quarter under it (`em_share`), as Liberation's is lower
//! than its line.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Node = tree.Node;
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
};

test "an annotation is as high as the em boxes of its text, whatever its line-height, set on its base's em boxes" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px; line-height: 1 }</style>
        \\<div id=normal><ruby>x<rt id=t_normal>y</rt></ruby></div>
        \\<div id=zero><ruby>x<rt style="line-height: 0">y</rt></ruby></div>
        \\<div id=two><ruby>x<rt style="line-height: 2">y</rt></ruby></div>
        \\<div id=px><ruby>x<rt style="line-height: 40px">y</rt></ruby></div>
    );
    defer laid.deinit();
    // The base's em box 15 over its baseline; the annotation's em box,
    // 7.5 and 2.5 at 10 pixels, out to whole pixels but no further than
    // its line reaches: 8 over, 2 under. Its baseline 15 + 2 over the
    // base's, its top 8 higher: the line grown from 16 over the
    // baseline to 25, 4 under it.
    for ([_][]const u8{ "normal", "zero", "two", "px" }) |id| {
        const r = try laid.box(id);
        try testing.expectEqual(@as(i32, 29 * unit), r.height);
    }
    const div = try laid.box("normal");
    const rt = try laid.box("t_normal");
    try testing.expectEqual(div.y, rt.y);
    try testing.expectEqual(@as(i32, 10 * unit), rt.height);
}

test "emphasis marks grow the line by half an em past the em box of their text" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px; line-height: 1 }</style>
        \\<div id=over style="text-emphasis: filled circle">x</div>
        \\<div id=under style="text-emphasis: filled circle; text-emphasis-position: under right">x</div>
    );
    defer laid.deinit();
    // 15 over the baseline and a band of 10 past it: 25 over, 4 under;
    // under, 5 - out to a whole pixel, no further than the line's 4 -
    // and 10: 16 over, 14 under.
    try testing.expectEqual(@as(i32, 29 * unit), (try laid.box("over")).height);
    try testing.expectEqual(@as(i32, 30 * unit), (try laid.box("under")).height);
}

test "a carriage return and a form feed take no room where spaces are kept; a form feed is no white space where it collapses" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px }</style>
        \\<div style="white-space: pre"><span id=pre>a&#xC;&#xD;b</span></div>
        \\<div style="white-space: pre-wrap"><span id=wrap>a&#xC;b</span></div>
        \\<div style="white-space: break-spaces"><span id=breaks>a&#xD;b</span></div>
        \\<div><span id=normal>a&#xC;&#xC;b</span></div>
        \\<div style="white-space: pre-line"><span id=line>a&#xC;&#xC;b</span></div>
        \\<div><span id=cr>a&#xD;&#xD;b</span></div>
    );
    defer laid.deinit();
    // A character 8 pixels across.
    try testing.expectEqual(@as(i32, 16 * unit), (try laid.box("pre")).width);
    try testing.expectEqual(@as(i32, 16 * unit), (try laid.box("wrap")).width);
    try testing.expectEqual(@as(i32, 16 * unit), (try laid.box("breaks")).width);
    try testing.expectEqual(@as(i32, 32 * unit), (try laid.box("normal")).width);
    try testing.expectEqual(@as(i32, 32 * unit), (try laid.box("line")).width);
    // A carriage return collapses as a space does.
    try testing.expectEqual(@as(i32, 24 * unit), (try laid.box("cr")).width);
}
