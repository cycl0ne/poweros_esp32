// SPDX-License-Identifier: MIT
//! Round r40's third review, of the text work (html.library 1.78),
//! against Chrome 159.0.8154.112 headless:
//!
//! - an outside marker's tabs go to their stops from its right in rtl,
//!   as Blink lays an rtl marker out (Chrome: `'\9X\9'` puts the X 12
//!   pixels further left than from the left);
//! - down a column its tabs go to their stops too, as across;
//! - `::first-line` goes on past an inline-level flex, grid or table
//!   container, as past an inline block.
//!
//! The font is the seam's fixed one, each character an em wide.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const paint = @import("../page/paint.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{ .share = 64 },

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
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    /// The display item of a text, not a marker's, that reads `text`,
    /// spaces around it aside.
    fn textItem(laid: *Laid, text: []const u8) ?paint.Item {
        for (laid.page.display.items()) |item| {
            if (item.kind != .text or item.box.pseudo == .marker) continue;
            if (std.mem.eql(u8, std.mem.trim(u8, item.text, " "), text)) return item;
        }
        return null;
    }

    /// The display item of a marker's text that reads `text`.
    fn markerItem(laid: *Laid, text: []const u8) ?paint.Item {
        for (laid.page.display.items()) |item| {
            if (item.kind != .text) continue;
            const marker = item.box.pseudo == .marker or (item.box.parent != null and item.box.parent.?.pseudo == .marker);
            if (marker and std.mem.eql(u8, item.text, text)) return item;
        }
        return null;
    }
};

test "an outside marker's tabs in rtl go to their stops from its right, the ltr one's mirrored (1.78)" {
    var ltr: Laid = undefined;
    try ltr.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 x } ol { margin: 0; padding: 0 100px }
        \\li { list-style-type: "\9X\9\9" }</style><ol><li>a</ol>
    );
    defer ltr.deinit();
    var rtl: Laid = undefined;
    try rtl.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 x } ol { margin: 0; padding: 0 100px; direction: rtl }
        \\li { list-style-type: "\9X\9\9" }</style><ol><li>a</ol>
    );
    defer rtl.deinit();
    const a = ltr.markerItem("X") orelse return error.NoMarker;
    const b = rtl.markerItem("X") orelse return error.NoMarker;
    try testing.expectEqual(a.width, b.width);
    // Mirrored about the page's middle, as Chrome lays them.
    try testing.expectEqual(@as(i32, 800 * unit) - a.x - a.width, b.x);
}

test "an outside marker's tabs down a column go to their stops, as across (1.78)" {
    var across: Laid = undefined;
    try across.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 x } ol { margin: 0; padding: 0 0 0 200px }
        \\li { list-style-type: "\9X\9" }</style><ol><li>a</ol>
    );
    defer across.deinit();
    var down: Laid = undefined;
    try down.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 x } html { writing-mode: vertical-lr } ol { margin: 0; padding: 200px 0 0 0 }
        \\li { list-style-type: "\9X\9" }</style><ol><li>a</ol>
    );
    defer down.deinit();
    const a = across.markerItem("X") orelse return error.NoMarker;
    const b = down.markerItem("X") orelse return error.NoMarker;
    // The X as far down the column as it is across the line.
    try testing.expectEqual(a.x, b.y);
}

test "::first-line goes on past an inline-level flex, grid or table container on the line, as past an inline block (1.78)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px/1 x } div::first-line { color: #ff0000 }</style>
        \\<div><span style="display: inline-flex">f</span> aa</div>
        \\<div><span style="display: inline-grid">g</span> bb</div>
        \\<div><span style="display: inline-table">t</span> cc</div>
        \\<div><span style="display: inline-table"><span style="display: table-cell">c</span></span> dd</div>
        \\<div><span style="display: inline-flex"><b>i</b></span> ee</div>
        \\<div><span style="display: flex">x</span> ff</div>
    );
    defer laid.deinit();
    for ([_][]const u8{ "aa", "bb", "cc", "dd", "ee" }) |t| {
        try testing.expectEqual(@as(u32, 0xFFFF0000), (laid.textItem(t) orelse return error.NoText).colour);
    }
    // After a block-level flex container: past the first line.
    try testing.expect((laid.textItem("ff") orelse return error.NoText).colour != 0xFFFF0000);
}
