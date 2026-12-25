// SPDX-License-Identifier: MIT
//! Host tests of REVIEW38A's fixes to round r38 (html.library 1.76), as
//! Chrome 159.0.8154.112 draws the same pages:
//!
//! - A gradient's copies under a pixel one way, none apart, of a
//!   gradient the same along that way, drawn as one copy stretched over
//!   each row or column (`fx.mergedAxis`): Chrome shows the gradient
//!   running on down a box of copies 0.1px wide - (248,0,6) at its top,
//!   (8,0,246) at its foot for `linear-gradient(red, blue)` -, not its
//!   mean colour all over, which is only for copies under a pixel both
//!   ways.
//!
//! The font is the seam's fixed one, each character an em wide.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const fx = @import("../page/fx.zig");
const tree = @import("../tree.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{ .share = 64 },
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(laid: *Laid, text: []const u8) !void {
        laid.doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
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

    /// The `mergedAxis` of the page's one background of tiles.
    fn axis(laid: *Laid) !?u1 {
        var found: ?fx.Tiles = null;
        for (laid.page.fx.effects.items()) |e| switch (e) {
            .tiles => |t| found = t,
            else => {},
        };
        return fx.mergedAxis(found orelse return error.TestUnexpectedResult);
    }
};

fn linear(width: f32, height: f32, x2: f32, y2: f32) fx.Gradient {
    return .{ .kind = .linear, .repeating = false, .width = width, .height = height, .x2 = x2, .y2 = y2 };
}

test "gradient copies under a pixel across, of a gradient running down, drawn as one along each row" {
    // `to bottom` in copies 0.1px wide: its line's x a float's error off.
    try testing.expectEqual(@as(?u1, 0), fx.mergedAxis(.{ .gradient = linear(0.1, 100, 6e-7, 100), .x = 0, .y = 0, .step_x = 0.1, .step_y = 100 }));
    // `to right` in copies 0.1px high: one along each column.
    try testing.expectEqual(@as(?u1, 1), fx.mergedAxis(.{ .gradient = linear(100, 0.1, 100, 0), .x = 0, .y = 0, .step_x = 100, .step_y = 0.1 }));
    // Running across copies under a pixel across: each drawn.
    try testing.expectEqual(@as(?u1, null), fx.mergedAxis(.{ .gradient = linear(0.1, 100, 0.1, 0), .x = 0, .y = 0, .step_x = 0.1, .step_y = 100 }));
    // Copies apart (`background-repeat: space`), or a pixel wide or more.
    try testing.expectEqual(@as(?u1, null), fx.mergedAxis(.{ .gradient = linear(0.1, 100, 0, 100), .x = 0, .y = 0, .step_x = 0.3, .step_y = 100 }));
    try testing.expectEqual(@as(?u1, null), fx.mergedAxis(.{ .gradient = linear(2, 100, 0, 100), .x = 0, .y = 0, .step_x = 2, .step_y = 100 }));
    // A radial gradient changes every way.
    var radial = linear(0.1, 100, 0, 0);
    radial.kind = .radial;
    try testing.expectEqual(@as(?u1, null), fx.mergedAxis(.{ .gradient = radial, .x = 0, .y = 0, .step_x = 0.1, .step_y = 100 }));
    // A slice of it is drawn each.
    try testing.expectEqual(@as(?u1, null), fx.mergedAxis(.{ .gradient = linear(0.1, 100, 0, 100), .x = 0, .y = 0, .step_x = 0.1, .step_y = 100, .source = .{ 0, 0, 0.1, 100 }, .width = 0.1, .height = 100 }));
}

test "a page's background of copies 0.1px wide of linear-gradient(red, blue) runs down, as Chrome 159 draws it" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 780px; height: 200px }</style>
        \\<div style="background: linear-gradient(red, blue) 0 0 / 0.1px 100px"></div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(?u1, 0), try laid.axis());
}

test "a page's background of copies 0.1px high of linear-gradient(to right, red, blue) runs across" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 780px; height: 200px }</style>
        \\<div style="background: linear-gradient(to right, red, blue) 0 0 / 100px 0.1px"></div>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(?u1, 1), try laid.axis());
}
