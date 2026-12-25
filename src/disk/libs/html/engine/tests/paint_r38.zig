// SPDX-License-Identifier: MIT
//! Host tests of round r38's paint work (html.library 1.76), as Chrome
//! 159.0.8154.112 draws the same pages:
//!
//! - `translate` lengths kept unrounded in a box's transform: Blink
//!   rounds no transform's translation to the layout's grid.
//! - `mask-type` of an inline SVG's `<mask>` from the page's style
//!   (`Page.mask_types`): what a `mask: url(#m)` on an HTML box uses.
//!
//! The font is the seam's fixed one, each character an em wide.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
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
};

test "translate lengths (1.76): a transform's translation kept unrounded, as Chrome 159 draws it" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 40px; height: 40px; background: rgb(0, 128, 0) }</style>
        \\<div style="transform: translate(10.25px, 0.5px) scale(2)"></div>
    );
    defer laid.deinit();
    const effects = laid.page.fx.effects.items();
    var found = false;
    for (laid.page.display.items()) |item| {
        if (item.kind != .group) continue;
        switch (effects[item.effect]) {
            .group => |g| if (g.matrix) |m| if (m.a == 2) {
                // The origin's 20px each way, scaled: 20 - 2 * 20 = -20,
                // and the translation's quarter and half pixel kept.
                try testing.expectApproxEqAbs(@as(f32, -20 + 10.25), m.e, 0.01);
                try testing.expectApproxEqAbs(@as(f32, -20 + 0.5), m.f, 0.01);
                found = true;
            },
            else => {},
        }
    }
    try testing.expect(found);
}

test "mask-type (1.76): an inline SVG <mask>'s, from the page's style, kept for the masks of HTML boxes" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>#b { mask-type: alpha }</style>
        \\<div style="width: 10px; height: 10px; mask: url(#a)"></div>
        \\<svg width=0 height=0><mask id=a><rect width=10 height=10 fill=white /></mask><mask id=b><rect width=10 height=10 /></mask></svg>
    );
    defer laid.deinit();
    const a = tree.findId(laid.doc.public.node, "a") orelse return error.NoSuchElement;
    const b = tree.findId(laid.doc.public.node, "b") orelse return error.NoSuchElement;
    try testing.expectEqual(true, (laid.page.mask_types.get(a) orelse return error.NotKept).*);
    try testing.expectEqual(false, (laid.page.mask_types.get(b) orelse return error.NotKept).*);
}
