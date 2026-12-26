// SPDX-License-Identifier: MIT
//! Boxes positioned absolutely in blocks put out of inline boxes, as
//! Chrome 159 places them (html.library 1.78; css-break's
//! out-of-flow-in-multicolumn-086): the inline box that is positioned
//! or filtered their containing block past the block that split it, not
//! the block that holds them both - one held by a filtered inline box
//! even where it is fixed.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const position = @import("../page/position.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Box = box_mod.Box;

const page_source =
    \\<!DOCTYPE html><style>body{margin:0}.a{position:absolute;width:30px;height:30px}</style>
    \\<div id=b1 style="padding:20px">xx <span id=s1 style="position:relative;left:100px;top:5px">aa<div style="height:40px">blk<div id=a1 class=a style="top:0;left:0"></div></div>bb</span></div>
    \\<div id=b2 style="padding:20px">xx <span id=s2 style="filter:blur(0)">aa<div style="height:40px">blk<div id=a2 class=a style="position:fixed;bottom:0;right:0"></div></div>bb</span></div>
    \\<div id=b3 style="padding:20px">xx <span id=s3>aa<div style="height:40px">blk<div id=a3 class=a style="right:0;bottom:0"></div></div>bb</span></div>
;

test "an inline box positioned or filtered the containing block of one in a block that splits it (1.78)" {
    var laid = try Laid.init(page_source);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    const root = laid.page.root orelse return error.NoBox;
    for ([_][2][]const u8{ .{ "a1", "s1" }, .{ "a2", "s2" } }) |c| {
        const box = boxOf(&laid, root, c[0]) orelse return error.NoBox;
        const want = boxOf(&laid, root, c[1]) orelse return error.NoBox;
        const cb = position.containingBlockOf(box) orelse return error.NoBox;
        try testing.expectEqual(want.node, cb.node);
    }
    // An inline box neither: the page's.
    const a3 = boxOf(&laid, root, "a3") orelse return error.NoBox;
    const s3 = boxOf(&laid, root, "s3") orelse return error.NoBox;
    const b3 = boxOf(&laid, root, "b3") orelse return error.NoBox;
    const cb3 = position.containingBlockOf(a3);
    try testing.expect(cb3 == null or (cb3.?.node != s3.node and cb3.?.node != b3.node));
}

test "one positioned in a block that splits a positioned inline box placed from its first part (1.78)" {
    var laid = try Laid.init(page_source);
    defer laid.deinit();
    try laid.page.layOut(800, 600);
    const a1 = laid.page.nodeBox(tree.findId(laid.doc.public.node, "a1") orelse return error.NoSuchElement) orelse return error.NoBox;
    const b1 = laid.page.nodeBox(tree.findId(laid.doc.public.node, "b1") orelse return error.NoSuchElement) orelse return error.NoBox;
    // Chrome 159: 5px down from the first line's top (20px), the
    // span's 100px across after "xx ".
    try testing.expectEqual(@as(i32, 25 * seam.unit), a1.y - b1.y);
    try testing.expect(a1.x - b1.x > 120 * seam.unit);
}

fn boxOf(laid: *Laid, root: *Box, id: []const u8) ?*Box {
    const node = tree.findId(laid.doc.public.node, id) orelse return null;
    var at: ?*Box = root;
    while (at) |b| {
        if (b.node == node and !b.flags.anonymous) return b;
        if (b.first) |f| {
            at = f;
            continue;
        }
        var up: ?*Box = b;
        at = null;
        while (up) |u| : (up = u.parent) {
            if (u == root) break;
            if (u.next) |n| {
                at = n;
                break;
            }
        }
    }
    return null;
}

/// A page and its document, laid out on the host's fonts.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: *page_tests.HostStyler,
    fixed: *seam.Fixed,

    fn init(source: []const u8) !Laid {
        const styler = try testing.allocator.create(page_tests.HostStyler);
        errdefer testing.allocator.destroy(styler);
        styler.* = .{};
        const fixed = try testing.allocator.create(seam.Fixed);
        errdefer testing.allocator.destroy(fixed);
        fixed.* = .{};
        const doc = (try parse.parse(memory_mod.test_memory, source, .{})).doc;
        errdefer doc.destroy();
        const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
            .styler = styler.styler(),
            .fonts = fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        return .{ .doc = doc, .page = page, .styler = styler, .fixed = fixed };
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        testing.allocator.destroy(laid.fixed);
        testing.allocator.destroy(laid.styler);
    }
};
