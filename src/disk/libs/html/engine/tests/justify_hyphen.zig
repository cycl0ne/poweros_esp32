// SPDX-License-Identifier: MIT
//! A justified line that a hyphen ends (html.library 1.67): the hyphen
//! shown after a soft hyphen is no text of the block's - it is kept
//! after it -, and takes no part in widening the line, which widens at
//! its spaces as Chrome widens it. And the pieces a justified line of
//! CJK text is cut into each shaped with the text beside it, as Blink
//! shapes the line before it justifies it.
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

test "a justified line a soft hyphen's hyphen ends widens at its spaces, the hyphen left as it is" {
    const html =
        \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px; line-height: 20px; width: 200px; text-align: justify; hyphens: manual }</style>
        \\<div>ab <span id=s>cd</span> ef&shy;ghijklmnop</div>
    ;
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{ .share = 64 };
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    // "ab cd ef-" is 9 wide, 180 of 200: the 20 left at its two spaces,
    // 10 each - the hyphen widens nothing.
    const n = tree.findId(doc.public.node, "s") orelse return error.NoSuchElement;
    const b = page.nodeBox(n) orelse return error.NoBox;
    try testing.expectEqual(@as(i32, 70 * unit), b.x);
    try testing.expectEqual(@as(i32, 40 * unit), b.width);
    try testing.expectEqual(@as(i32, 0), b.y);
}

test "a justified line cut at its CJK characters keeps each piece shaped with the text beside it, as the whole was" {
    const html =
        \\<!DOCTYPE html><style>body { margin: 0 } div { font-size: 20px; line-height: 20px; width: 300px; text-align: justify; text-align-last: justify }</style>
        \\<div lang=zh-Hans>你好：世界</div>
    ;
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{ .share = 64 };
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(800, 600);
    const ls = page.root.?.first.?.first.?.lines.?;
    // One piece for each character, each 3 bytes: shaped with the
    // characters before it and after it in the line - the colon as Han,
    // in the language's forms -, none before the first nor after the
    // last.
    try testing.expectEqual(@as(usize, 5), ls.fragments.len);
    for (ls.fragments, 0..) |f, i| {
        try testing.expectEqual(@as(u32, @intCast(3 * i)), f.start);
        try testing.expectEqual(@as(u8, @intCast(3 * i)), f.around_before);
        try testing.expectEqual(@as(u8, @intCast(12 - 3 * i)), f.around_after);
    }
}
