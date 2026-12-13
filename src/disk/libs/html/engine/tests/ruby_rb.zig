// SPDX-License-Identifier: MIT
//! The system's `rb` (html.library 1.63): inline, as Chrome 159 has it -
//! Blink's sheet gives it no rule -, so a run of them is one base, which
//! an `rt` after it spans whole; an `rt` after another pairs with an
//! empty base. Chrome 159, in Liberation Serif at 40px, puts the `rt`
//! of `<rb>AA</rb><rb>BBBB</rb><rt>xx</rt>` over both, 164.5 wide, and
//! the second `rt` of `a<rb>b</rb><rt>x</rt><rt>y</rt>` at 16px right of
//! the first, 4 wide.

const std = @import("std");
const testing = std.testing;
const mem = std.mem;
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
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(400, 300);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    /// The border box of the element `id`, in whole pixels.
    fn rectOf(laid: *Laid, id: []const u8) ![4]i32 {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        return .{ @divTrunc(r.x, unit), @divTrunc(r.y, unit), @divTrunc(r.width, unit), @divTrunc(r.height, unit) };
    }

    fn expectRect(laid: *Laid, id: []const u8, expected: [4]i32) !void {
        const got = try laid.rectOf(id);
        if (!mem.eql(i32, &got, &expected)) {
            std.debug.print("#{s}: {any}, expected {any}\n", .{ id, got, expected });
            return error.TestExpectedEqual;
        }
    }
};

test "rb is inline (1.63): its run one base that an rt spans whole; an rt after a base and its rt over an empty base" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font-size: 16px; line-height: 16px }</style>
        \\<div><ruby><rb id=a1>ab</rb><rb id=a2>cd</rb><rt id=t1>x</rt></ruby></div>
        \\<div><ruby><rb>a</rb><rt id=w1>x</rt><rb>b</rb><rt id=w2>y</rt></ruby></div>
        \\<div><ruby>a<rb>b</rb><rt id=t2>x</rt><rt id=t3>y</rt></ruby></div>
    );
    defer laid.deinit();
    // Both rbs one base, 32 wide: the rt over it all.
    try laid.expectRect("t1", .{ 0, 0, 32, 8 });
    const a1 = try laid.rectOf("a1");
    const a2 = try laid.rectOf("a2");
    try testing.expectEqual(@as(i32, 0), a1[0]);
    try testing.expectEqual(@as(i32, 16), a1[2]);
    try testing.expectEqual(@as(i32, 16), a2[0]);
    try testing.expectEqual(@as(i32, 16), a2[2]);
    // An rt ends a base: each rb with its own.
    try laid.expectRect("w1", .{ 0, 24, 8, 8 });
    try laid.expectRect("w2", .{ 8, 24, 8, 8 });
    // "a" and the rb one base under the first rt; the second over none.
    try laid.expectRect("t2", .{ 0, 48, 16, 8 });
    try laid.expectRect("t3", .{ 16, 48, 4, 8 });
}
