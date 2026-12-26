// SPDX-License-Identifier: MIT
//! Round 39's permission elements (html.library 1.77) as Chrome 159
//! lays them out: an inline-block of padding 8px 16px and a 1px border,
//! its vertical padding none where its height is given, its own
//! children never drawn - only its icon and its label.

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

    fn boxOf(l: *const Laid, id: []const u8) !?[4]i32 {
        const node = tree.findId(l.doc.public.node, id) orelse return error.NoNode;
        const r = l.page.nodeBox(node) orelse return null;
        return .{ @divFloor(r.x, unit), @divFloor(r.y, unit), @divFloor(r.width, unit), @divFloor(r.height, unit) };
    }
};

test "a permission element of a given size keeps no vertical padding and draws no children" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<camera id=c style="width:200px;height:40px"><span id=s>child</span></camera>
        \\<div id=d style="display:block">x</div>
    );
    defer l.deinit();
    const c = (try l.boxOf("c")).?;
    // 200 + 2 * 16 + 2 * 1 across, 40 + 2 * 1 down.
    try testing.expectEqual(@as(i32, 234), c[2]);
    try testing.expectEqual(@as(i32, 42), c[3]);
    try testing.expectEqual(@as(?[4]i32, null), try l.boxOf("s"));
}

test "an unknown permission element is an ordinary inline" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0}</style>
        \\<p><cameras id=c><span id=s>child</span></cameras></p>
    );
    defer l.deinit();
    try testing.expect((try l.boxOf("s")) != null);
}
