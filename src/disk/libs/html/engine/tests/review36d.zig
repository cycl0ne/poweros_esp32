// SPDX-License-Identifier: MIT
//! Host tests of round r36's second review of the effects work
//! (html.library 1.74), as Chrome 159.0.8154.112 draws the same pages:
//!
//! - A stacking context whose group does nothing but cut what it holds
//!   to its `clip-path`: Chrome cuts each drawing to the path (Blink's
//!   path-based clip), so its outlines are cut in a group of their own,
//!   not mixed with the box's content in one mask over both
//!   (wpt css-masking/clip-path/clip-path-inline-007).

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

    /// How many groups the element `id` opens that cut to a clip path,
    /// and how many of all its groups.
    fn groups(laid: *Laid, id: []const u8) ![2]usize {
        const node = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        var out = [2]usize{ 0, 0 };
        for (laid.page.display.items()) |item| {
            if (item.kind != .group or item.box.node != node) continue;
            out[1] += 1;
            if (laid.page.fx.effects.items()[item.effect].group.clip_path != null) out[0] += 1;
        }
        return out;
    }
};

test "clip-path alone with an outline (1.74): the outline cut in a group of its own, as Chrome cuts each drawing to the path; not where the box is faded, or something positioned is painted after it" {
    var laid: Laid = .{};
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 20px/20px sans-serif } span { border-radius: 10px; clip-path: border-box; outline: 4px solid red }</style>
        \\<p><span id=a>X</span> <span id=b style="opacity: 0.5">X</span> <span id=c>X</span>
        \\<p><span id=d style="outline: none">X</span> <span id=e>X <b style="position: relative">Y</b></span>
    );
    defer laid.deinit();
    // Two groups, both cut to the border box.
    try testing.expectEqual([2]usize{ 2, 2 }, try laid.groups("a"));
    try testing.expectEqual([2]usize{ 2, 2 }, try laid.groups("c"));
    // Faded: one group, the outline faded with the rest.
    try testing.expectEqual([2]usize{ 1, 1 }, try laid.groups("b"));
    // No outline: one.
    try testing.expectEqual([2]usize{ 1, 1 }, try laid.groups("d"));
    // Something positioned after the outlines: one, as before.
    try testing.expectEqual([2]usize{ 1, 1 }, try laid.groups("e"));
}
