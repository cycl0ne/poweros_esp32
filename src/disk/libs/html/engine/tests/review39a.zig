// SPDX-License-Identifier: MIT
//! Host tests of REVIEW39A's fixes to round r39's `object-view-box`
//! (html.library 1.77), each number Chrome 159.0.8154.112's
//! getBoundingClientRect of the same page with a 60x60 picture:
//!
//! - `min()`/`max()`/`clamp()` insets - which stay calculations - give
//!   the natural size as well as the plain ones do: `inset(max(5px, 20%)
//!   0 0 0)` 60x48, `inset(0 0 min(50%, 40px) 0)` 60x30.
//! - The insets zoomed with the element (object-view-box-zoom):
//!   `inset(0 0 30px 0)` 120x60 at `zoom: 2`, 30x15 at `zoom: 0.5`.
//! - Negative insets pad the natural size, a view box of no area is
//!   the whole picture's, and an auto width in a vertical writing mode
//!   is the view box's.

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

    /// `id`'s border box's width and height in pixels.
    fn sizeOf(l: *const Laid, id: []const u8) ![2]i32 {
        const node = tree.findId(l.doc.public.node, id) orelse return error.NoNode;
        const r = l.page.nodeBox(node) orelse return error.NoBox;
        return .{ @divFloor(r.width, unit), @divFloor(r.height, unit) };
    }
};

test "object-view-box: calculations of min() and max() give the natural size" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0} canvas{display:block}</style>
        \\<canvas id=a width=60 height=60 style="object-view-box:inset(max(5px, 20%) 0 0 0)"></canvas>
        \\<canvas id=b width=60 height=60 style="object-view-box:inset(0 0 min(50%, 40px) 0)"></canvas>
        \\<canvas id=c width=60 height=60 style="object-view-box:inset(0 clamp(1px, 50%, 20px) 0 0)"></canvas>
        \\<canvas id=d width=60 height=60 style="object-view-box:inset(calc(10% + 6px) 0 0 0)"></canvas>
    );
    defer l.deinit();
    try testing.expectEqual([2]i32{ 60, 48 }, try l.sizeOf("a"));
    try testing.expectEqual([2]i32{ 60, 30 }, try l.sizeOf("b"));
    try testing.expectEqual([2]i32{ 40, 60 }, try l.sizeOf("c"));
    try testing.expectEqual([2]i32{ 60, 48 }, try l.sizeOf("d"));
}

test "object-view-box: insets zoomed with the element" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0} canvas{display:block}</style>
        \\<canvas id=a width=60 height=60 style="zoom:2;object-view-box:inset(0 0 30px 0)"></canvas>
        \\<canvas id=b width=60 height=60 style="zoom:0.5;object-view-box:inset(0 0 30px 0)"></canvas>
        \\<canvas id=c width=60 height=60 style="zoom:2;object-view-box:inset(0 0 50% 0)"></canvas>
        \\<div style="zoom:1.5"><canvas id=d width=60 height=60 style="object-view-box:inset(0 0 30px 0)"></canvas></div>
    );
    defer l.deinit();
    try testing.expectEqual([2]i32{ 120, 60 }, try l.sizeOf("a"));
    try testing.expectEqual([2]i32{ 30, 15 }, try l.sizeOf("b"));
    try testing.expectEqual([2]i32{ 120, 60 }, try l.sizeOf("c"));
    try testing.expectEqual([2]i32{ 90, 45 }, try l.sizeOf("d"));
}

test "object-view-box: negative insets, no area, a vertical writing mode" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0} canvas{display:block}</style>
        \\<canvas id=a width=60 height=60 style="object-view-box:inset(-10px -10px -10px -10px)"></canvas>
        \\<canvas id=b width=60 height=60 style="object-view-box:inset(30px 0 30px 0)"></canvas>
        \\<canvas id=c width=60 height=60 style="object-view-box:inset(50px 0 50px 0)"></canvas>
        \\<div style="writing-mode:vertical-rl"><canvas id=d width=60 height=60 style="object-view-box:inset(0 30px 0 0)"></canvas></div>
    );
    defer l.deinit();
    try testing.expectEqual([2]i32{ 80, 80 }, try l.sizeOf("a"));
    try testing.expectEqual([2]i32{ 60, 60 }, try l.sizeOf("b"));
    try testing.expectEqual([2]i32{ 60, 60 }, try l.sizeOf("c"));
    try testing.expectEqual([2]i32{ 30, 60 }, try l.sizeOf("d"));
}
