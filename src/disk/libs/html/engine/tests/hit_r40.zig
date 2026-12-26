// SPDX-License-Identifier: MIT
//! Round 40's hit testing and painting of positioned inline boxes
//! (html.library 1.78), each point Chrome 159's `elementFromPoint` and
//! each colour its screenshot's: a positioned or stacking inline box
//! found in paint order as a unit of its own, not in its line's flow
//! order - a shifted one over the next block, one with negative
//! `z-index` under its line and, in a stacking block, under the block's
//! text but over its background and over a negative layer's -, the
//! parts of a split one found first to last with the block between
//! them first and the gap after the block the inline box's, a block
//! painted between the parts (opacity) found as itself; a positioned box
//! in a block split from an opacity span painted over the span's second
//! part, and one in a block split from a `z-index: 1` span in the span's
//! stacking context.
//!
//! The pages are Chrome's with the test font (`seam.Fixed`, half an em
//! across where Chrome's monospace is three fifths): each point one
//! that is the same element with either font.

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

const Point = struct { i32, i32, []const u8 };

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8) !void {
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer l.page.destroy();
        try l.page.layOut(800, 600);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
    }
};

/// The element's `id`, or its tag; "none" for nothing.
fn named(found: ?*const Node, buffer: []u8) []const u8 {
    const n = found orelse return "none";
    if (tree.attributeValue(n, "id")) |id| return id;
    const name = tree.nameOf(n);
    return std.ascii.lowerString(buffer[0..@min(buffer.len, name.len)], name[0..@min(buffer.len, name.len)]);
}

/// How many of Chrome's `points` of `html` are found as other elements:
/// each printed.
fn wrongIn(html: []const u8, points: []const Point) !usize {
    var l: Laid = .{};
    try l.init(html);
    defer l.deinit();
    var wrong: usize = 0;
    for (points) |at| {
        var buffer: [16]u8 = undefined;
        const hit = l.page.hit(at[0] * unit, at[1] * unit);
        const got = named(if (hit) |h| h.node else null, &buffer);
        if (!std.mem.eql(u8, got, at[2])) {
            std.debug.print("at {d},{d}: {s}, Chrome {s}\n", .{ at[0], at[1], got, at[2] });
            wrong += 1;
        }
    }
    return wrong;
}

/// The last opaque rectangle painted over a point - the colour seen
/// there - with the clips around it.
fn colourAt(page: *page_mod.Page, x: i32, y: i32) u32 {
    const px = x * unit + unit / 2;
    const py = y * unit + unit / 2;
    var shut: [1024]bool = undefined;
    var depth: usize = 0;
    var closed: usize = 0;
    var found: u32 = 0;
    for (page.display.items()) |item| {
        const in = px >= item.x and py >= item.y and px < item.x +| item.width and py < item.y +| item.height;
        switch (item.kind) {
            .clip => {
                shut[depth] = !in;
                if (!in) closed += 1;
                depth += 1;
            },
            .unclip => {
                depth -= 1;
                if (shut[depth]) closed -= 1;
            },
            .rect => if (in and closed == 0 and item.colour >> 24 == 0xFF) {
                found = item.colour;
            },
            else => {},
        }
    }
    return found;
}

const shifted_html =
    \\<!DOCTYPE html><style>body{margin:10px;font:20px/30px monospace}</style>
    \\<div id=a1><span id=s1 style="position:relative;top:30px;background:blue;color:white">inner</span></div><div id=b1>BBBBBBBB</div>
    \\<div id=a2 style="margin-top:30px">xx <span id=s2 style="position:relative;background:red">AAAA<div id=d2 style="height:30px"><span id=i2 style="position:relative;top:30px;background:blue;color:white">inner</span></div>BBBBBBBBBBBB</span></div>
    \\<div id=a3 style="margin-top:30px"><span id=s3 style="opacity:.5;background:red">inner</span></div><div id=b3 style="margin-top:-15px">BBBBBBBB</div>
    \\<div id=a4 style="margin-top:30px"><span id=s4 style="position:relative;z-index:-1;background:red">inner</span> tail</div>
;

const shifted_chrome = [_]Point{
    .{ 15, 25, "a1" },   .{ 15, 55, "s1" },   .{ 45, 55, "s1" },   .{ 100, 55, "b1" },
    .{ 15, 115, "a2" },  .{ 55, 115, "s2" },  .{ 150, 115, "a2" }, .{ 15, 145, "d2" },
    .{ 15, 175, "i2" },  .{ 45, 175, "i2" },  .{ 85, 175, "s2" },  .{ 250, 175, "a2" },
    .{ 100, 225, "a3" }, .{ 15, 235, "s3" },  .{ 45, 235, "s3" },  .{ 100, 235, "b3" },
    .{ 15, 305, "a4" },  .{ 100, 305, "a4" },
};

const negative_html =
    \\<!DOCTYPE html><style>body{margin:10px;font:20px/30px monospace}</style>
    \\<div id=a1>xxxxxxxxxx<div id=n1 style="position:relative;z-index:-1;background:red;height:20px;width:100px;margin-top:-20px">neg</div></div>
    \\<div id=a2 style="margin-top:30px">yy <span id=n2 style="position:relative;z-index:-1;background:red">neg</span> tail</div>
    \\<div id=a3 style="margin-top:30px;position:relative;z-index:0">yy <span id=n3 style="position:relative;z-index:-1;background:red">neg</span> tail</div>
    \\<div id=a4 style="margin-top:30px;position:relative;z-index:0;height:60px"><div id=n4 style="position:relative;z-index:-1;background:red;height:20px;width:100px;">neg</div></div>
;

const negative_chrome = [_]Point{
    .{ 15, 25, "a1" },  .{ 55, 25, "a1" },   .{ 55, 85, "a2" },   .{ 15, 85, "a2" },
    .{ 15, 145, "a3" }, .{ 55, 145, "n3" },  .{ 250, 145, "a3" }, .{ 15, 205, "n4" },
    .{ 95, 215, "a4" }, .{ 150, 205, "a4" }, .{ 15, 235, "a4" },
};

const under_text_html =
    \\<!DOCTYPE html><style>body{margin:10px;font:20px/30px monospace}</style>
    \\<div id=a5 style="position:relative;z-index:0;height:60px">yy<span id=m5 style="margin-left:100px">tail</span><div id=n5 style="position:absolute;z-index:-1;background:red;top:0;left:0;height:60px;width:300px;"></div></div>
    \\<div id=a6 style="position:relative;z-index:0;height:60px">yy <span id=s6 style="position:relative;z-index:-1;background:red">neg</span> <span id=t6 style="position:relative;background:lime">pos</span> tail</div>
;

const under_text_chrome = [_]Point{
    .{ 15, 25, "a5" }, .{ 75, 25, "n5" }, .{ 145, 25, "m5" }, .{ 250, 25, "n5" }, .{ 15, 55, "n5" },
    .{ 15, 85, "a6" }, .{ 55, 85, "s6" }, .{ 105, 85, "t6" }, .{ 250, 85, "a6" }, .{ 15, 115, "a6" },
};

const split_html =
    \\<!DOCTYPE html><style>body{margin:10px;font:20px/30px monospace} .o{position:relative;background:red} .i{position:relative;top:30px;background:blue;color:white}</style>
    \\<div>xx <span id=s1 class=o>AAAA<div id=d1 style="height:30px;position:relative;top:15px;background:lime">lime-positioned-block</div>BBBBBBBBBBBB</span></div>
    \\<div style="margin-top:40px">xx <span id=s2 class=o style="opacity:.99">AAAA<div id=d2 style="height:30px;margin-bottom:-15px;background:lime">lime-block-neg-margin</div>BBBBBBBBBBBB</span></div>
    \\<div style="margin-top:40px">xx <span id=s3 style="opacity:.99;background:red">AAAA<div id=d3 style="height:30px;margin-bottom:-15px;background:lime">lime<span id=i3 class=i>inner-positioned</span></div>BBBBBBBBBBBB</span></div>
;

const split_chrome = [_]Point{
    .{ 15, 25, "div" },  .{ 55, 25, "s1" },    .{ 150, 25, "div" },
    .{ 15, 45, "s1" },   .{ 250, 45, "s1" },   .{ 150, 65, "d1" },
    .{ 55, 85, "s1" },   .{ 250, 95, "div" },  .{ 55, 155, "s2" },
    .{ 15, 175, "d2" },  .{ 150, 185, "d2" },  .{ 150, 195, "d2" },
    .{ 55, 205, "s2" },  .{ 250, 205, "div" }, .{ 55, 265, "s3" },
    .{ 150, 285, "d3" }, .{ 150, 305, "d3" },  .{ 100, 315, "s3" },
    .{ 100, 325, "i3" },
};

const groups_html =
    \\<!DOCTYPE html><style>body{margin:10px;font:20px/30px monospace} .o{position:relative;background:rgb(255,0,0)} .i{position:relative;top:30px;background:rgb(0,0,255);color:white}</style>
    \\<div>xx <span class=o>AAAA<div style="height:30px"><span id=i1 class=i>inner-positioned</span></div>BBBBBBBBBBBB</span></div>
    \\<div style="margin-top:40px">xx <span class=o style="opacity:.99">AAAA<div style="height:30px"><span id=i2 class=i>inner-positioned</span></div>BBBBBBBBBBBB</span></div>
    \\<div style="margin-top:40px">xx <span class=o style="z-index:1">AAAA<div style="height:30px"><span id=i3 class=i style="z-index:0">inner-positioned</span></div>BBBBBBBBBBBB</span></div>
;

test "positioned inline boxes (1.78): found in paint order as units of their own, a shifted one over the next block, one with negative z-index under its line, as Chrome 159 finds them" {
    try testing.expectEqual(@as(usize, 0), try wrongIn(shifted_html, &shifted_chrome));
    try testing.expectEqual(@as(usize, 0), try wrongIn(negative_html, &negative_chrome));
}

test "negative layers (1.78): a stacking block's text found over a negative layer and its background under it, a negative inline box over the background and under the text" {
    try testing.expectEqual(@as(usize, 0), try wrongIn(under_text_html, &under_text_chrome));
}

test "split inline boxes (1.78): the parts found first to last, the block between them first, the gap after the block the inline box's, a block painted between the parts found as itself" {
    try testing.expectEqual(@as(usize, 0), try wrongIn(split_html, &split_chrome));
}

test "split inline boxes (1.78): a positioned box in a block split from an opacity span painted over the span's second part, one in a block split from a z-index: 1 span in the span's stacking context, as Chrome 159 paints them" {
    var l: Laid = .{};
    try l.init(groups_html);
    defer l.deinit();
    // The second part's line (BBBB) where the positioned box, shifted a
    // line down, lies over it: blue in each, as in Chrome.
    for ([_]i32{ 85, 215, 345 }) |y| {
        try testing.expectEqual(@as(u32, 0xFF0000FF), colourAt(l.page, 15, y));
    }
    const ids = [_][]const u8{ "i1", "i2", "i3" };
    for ([_]i32{ 85, 215, 345 }, ids) |y, id| {
        var buffer: [16]u8 = undefined;
        const hit = l.page.hit(15 * unit, y * unit);
        try testing.expectEqualStrings(id, named(if (hit) |h| h.node else null, &buffer));
    }
}
