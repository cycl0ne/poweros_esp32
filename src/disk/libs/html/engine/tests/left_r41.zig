// SPDX-License-Identifier: MPL-2.0
//! html.library 1.79, LEFT41's round: `url()`s of a linked sheet's
//! `filter` and `clip-path` read against the sheet (`css.Filter.base`),
//! an older css.library's lists read as it lays them out; a link
//! visited since the page was styled changing its colours with no
//! transition, as Chrome 159 paints it.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const css_lists = @import("../page/css_lists.zig");

test {
    _ = css_lists;
}

const Clock = struct {
    t: f64 = 0,
    fn now(context: ?*anyopaque) f64 {
        const c: *Clock = @ptrCast(@alignCast(context.?));
        return c.t;
    }
};

const History = struct {
    seen: bool = false,
    fn visited(context: *anyopaque, address: []const u8, base: ?[]const u8) bool {
        _ = address;
        _ = base;
        const h: *History = @ptrCast(@alignCast(context));
        return h.seen;
    }
};

test "a link visited since the page was styled: its colour at once, no transition run (1.79)" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>a { color: rgb(0, 0, 255); transition: color 1s linear }
        \\a:visited { color: rgb(255, 0, 0) } a.on { color: rgb(0, 255, 0) }</style>
        \\<a id=l href="x.html">link</a>
    , .{})).doc;
    defer doc.destroy();
    var clock = Clock{};
    var history = History{};
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
        .seconds = .{ .context = &clock, .now = Clock.now },
        .visited = .{ .context = &history, .visited = History.visited },
    });
    defer page.destroy();
    try page.layOut(800, 600);
    const link = tree.findId(doc.public.node, "l").?;
    try testing.expectEqual(@as(u32, 0xFF0000FF), page.records.get(link).?.style.text.color.argb);
    history.seen = true;
    try testing.expect(page.visitedAgain());
    try page.layOutAsked(800, 600);
    // Red at once, nothing running.
    try testing.expectEqual(@as(u32, 0xFFFF0000), page.records.get(link).?.style.text.color.argb);
    clock.t = 0.5;
    try testing.expectEqual(@as(u64, 0), try page.animate());
    try testing.expectEqual(@as(u32, 0xFFFF0000), page.records.get(link).?.style.text.color.argb);
}
