// SPDX-License-Identifier: MIT
//! Host tests of round r40's text work (html.library 1.78), as Chrome
//! 159.0.8154.112 lays out the same pages:
//!
//! - a floated `::first-letter` is a block out of the flow: its padding
//!   makes it taller, not the line;
//! - a first in-flow block child that makes no line ends the first
//!   formatted line: no `::first-letter` after it.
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

const unit = seam.unit;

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

    /// An element's border box width, in pixels.
    fn width(laid: *Laid, id: []const u8) !f32 {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        return @as(f32, @floatFromInt(r.width)) / unit;
    }

    /// An element's border box height, in pixels.
    fn height(laid: *Laid, id: []const u8) !f32 {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        return @as(f32, @floatFromInt(r.height)) / unit;
    }
};

test "::first-letter (1.78): a floated one is a block out of the flow, its padding its own height" {
    var laid: Laid = .{};
    try laid.init("<!DOCTYPE html><style>body { margin: 0; font: 20px/20px sans-serif } div { float: left; clear: left } " ++
        "#a::first-letter { float: left; padding-top: 40px } #c::first-letter { padding-top: 40px }</style><div id=a>ab</div><div id=c>ab</div>");
    defer laid.deinit();
    // Chrome 159's: 60 for the floated letter's block, the line's 20
    // for the inline one.
    try testing.expectApproxEqAbs(@as(f32, 60), try laid.height("a"), 0.5);
    try testing.expectApproxEqAbs(@as(f32, 20), try laid.height("c"), 0.5);
}

test "::first-letter (1.78): a first block that makes no line ends the first formatted line" {
    var laid: Laid = .{};
    try laid.init("<!DOCTYPE html><style>body { margin: 0; font: 10px/10px sans-serif } " ++
        "#o::first-letter { font-size: 30px } #p::first-letter { font-size: 30px }</style>" ++
        "<div id=o><div style=\"height: 5px\"></div><span id=a>ab</span></div><div id=p><span id=b>ab</span></div>");
    defer laid.deinit();
    // Chrome's: no letter after the empty block, its letter where none
    // is before.
    try testing.expectApproxEqAbs(@as(f32, 20), try laid.width("a"), 0.5);
    try testing.expectApproxEqAbs(@as(f32, 40), try laid.width("b"), 0.5);
}
