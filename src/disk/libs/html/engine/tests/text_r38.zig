// SPDX-License-Identifier: MIT
//! Host tests of round r38's text work (html.library 1.76), as Chrome
//! 159.0.8154.112 lays out the same pages:
//!
//! - a collapsible space before a forced break doesn't widen a box's
//!   max-content size;
//! - a segment break beside a zero width space is removed;
//! - `capitalize` puts `ǆ` and `Ǆ` in title case (`ǅ`), and leaves a
//!   word that begins in title case already;
//! - `overflow-wrap: anywhere` breaks between boxes that don't wrap,
//!   for min-content too;
//! - a text area's `wrap` hinted as Blink hints it;
//! - a `text-overflow` string shows each run of line breaks as one
//!   space;
//! - font sizes under `font-size-adjust` on 1/64 px, as Blink snaps
//!   them.
//!
//! The font is the seam's fixed one, each character an em wide.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const hints = @import("../page/hints.zig");
const line = @import("../page/line.zig");
const transform = @import("../page/transform.zig");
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
};

test "intrinsic sizes (1.76): a collapsible space before a forced break hangs, as Chrome 159 sizes the float; preserved ones count" {
    var laid: Laid = .{};
    try laid.init("<!DOCTYPE html><style>body { margin: 0; font: 10px/10px sans-serif } div { float: left; clear: left }</style>" ++
        "<div id=a>aaa <span style=\"white-space: pre-line\">\n</span>b</div><div id=b>aaa<br>b</div><div id=c style=\"white-space: pre-wrap\">aaa   <br>b</div>");
    defer laid.deinit();
    // Chrome's, in characters: 3, 3, 6.
    try testing.expectApproxEqAbs(@as(f32, 30), try laid.width("b"), 0.5);
    try testing.expectApproxEqAbs(@as(f32, 30), try laid.width("a"), 0.5);
    try testing.expectApproxEqAbs(@as(f32, 60), try laid.width("c"), 0.5);
}

test "overflow-wrap: anywhere (1.76): the boundaries of boxes that don't wrap are soft wraps for min-content, not inside one that doesn't" {
    var laid: Laid = .{};
    try laid.init("<!DOCTYPE html><style>body { margin: 0; font: 10px/10px sans-serif } div { width: min-content; overflow-wrap: anywhere } span { white-space: nowrap }</style>" ++
        "<div id=a><span>X XX</span><span>XX XX</span><span>X XXX</span></div>" ++
        "<div id=b><span><span>X XX</span><span>XXX XXX</span></span><span>XXX</span></div>");
    defer laid.deinit();
    // Chrome's: the widest box, 5 characters; the outer box whole, 11.
    try testing.expectApproxEqAbs(@as(f32, 50), try laid.width("a"), 0.5);
    try testing.expectApproxEqAbs(@as(f32, 110), try laid.width("b"), 0.5);
}

test "segment breaks (1.76): one beside a zero width space is removed, not made a space" {
    var laid: Laid = .{};
    try laid.init("<!DOCTYPE html><style>body { margin: 0; font: 10px/10px sans-serif } div { float: left; clear: left }</style>" ++
        "<div id=a>a&#x200B;\n b</div><div id=b>a\n&#x200B;b</div><div id=c>a&#x200B;b</div>");
    defer laid.deinit();
    const joined = try laid.width("c");
    try testing.expectApproxEqAbs(joined, try laid.width("a"), 0.5);
    try testing.expectApproxEqAbs(joined, try laid.width("b"), 0.5);
    // The fixed font's zero width space is an em wide too: a, b, c each
    // three characters - no space for the break.
    try testing.expectApproxEqAbs(@as(f32, 30), joined, 0.5);
}

test "capitalize (1.76): a word's first letter put in title case where it is not in it already - Ǆ and ǆ too, not ǅ" {
    var marks: memory_mod.List(u32) = .{};
    defer marks.deinit(memory_mod.test_memory);
    // ǆa Ǆb ǅc Ad
    try transform.capitals(memory_mod.test_memory, unicode_tests.base(), "", "\u{1C6}a \u{1C4}b \u{1C5}c Ad", &marks);
    try testing.expectEqualSlices(u32, &.{ 0, 4 }, marks.items());
}

fn hinted(text: []const u8, name: []const u8) !?[]const u8 {
    const doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
    defer doc.destroy();
    const n = tree.findId(doc.public.node, "t") orelse return error.NoSuchElement;
    var h: hints.Hints = .{};
    hints.of(n, &h);
    for (h.items()) |hint| if (std.mem.eql(u8, std.mem.span(hint.name), name)) {
        const value = hint.value[0..hint.length];
        if (std.mem.eql(u8, value, "nowrap")) return "nowrap";
        if (std.mem.eql(u8, value, "wrap")) return "wrap";
        return "other";
    };
    return null;
}

test "textarea wrap (1.76): off keeps its lines whole, any other value wraps them, as Blink hints it" {
    try testing.expectEqualStrings("nowrap", (try hinted("<textarea id=t wrap=off></textarea>", "text-wrap-mode")).?);
    try testing.expectEqualStrings("nowrap", (try hinted("<textarea id=t wrap=OFF></textarea>", "text-wrap-mode")).?);
    try testing.expectEqualStrings("wrap", (try hinted("<textarea id=t wrap=hard></textarea>", "text-wrap-mode")).?);
    try testing.expect((try hinted("<textarea id=t></textarea>", "text-wrap-mode")) == null);
}

test "text-overflow strings (1.76): the line breaks they hold, as Chrome shows them" {
    try testing.expectEqual(@as(usize, 1), line.lineBreakAt("a\nb", 1));
    try testing.expectEqual(@as(usize, 1), line.lineBreakAt("a\rb", 1));
    try testing.expectEqual(@as(usize, 2), line.lineBreakAt("a\u{85}b", 1));
    try testing.expectEqual(@as(usize, 3), line.lineBreakAt("a\u{2028}b", 1));
    try testing.expectEqual(@as(usize, 3), line.lineBreakAt("\u{2029}", 0));
    try testing.expectEqual(@as(usize, 0), line.lineBreakAt("a b", 1));
    try testing.expectEqual(@as(usize, 0), line.lineBreakAt("\u{2027}", 0));
    try testing.expectEqual(@as(usize, 0), line.lineBreakAt("a", 1));
}

test "font-size-adjust (1.76): sizes on 1/64 px, as Blink snaps them" {
    try testing.expectEqual(@as(f32, 10), seam.snapped(10.004));
    try testing.expectEqual(@as(f32, 10.015625), seam.snapped(10.01));
    try testing.expectEqual(@as(f32, 0), seam.snapped(0.001));
}
