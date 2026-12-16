// SPDX-License-Identifier: MIT
//! Host tests of html.library 1.71's list items whose marker outside
//! them reaches further above the baseline than their first line
//! (`line.markerAbove`), as Chrome 159 lays them out: a marker drawn in
//! a fallback whose line is taller - an Armenian one in Noto Sans
//! Armenian, 26 pixels to Liberation Serif's 23 at 20 pixels; a CJK one
//! in Noto Sans CJK, 28 - or in a larger font pushes the item's first
//! line down (`UnpositionedListMarker::AddToBox`), or the block child it
//! is in; an item of no line is as high as a line with the marker on it
//! (`line.emptyMarkerLine`). Laid out with the font of fixed advances
//! (`seam.Fixed`, 16 pixels above the baseline and 4 below at 20), its
//! text beyond ASCII drawn in a fallback whose line reaches 21 above and
//! 6 below, as Noto Sans Armenian's does at 20 pixels.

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

/// `seam.Fixed`, whose text beyond ASCII is drawn in a fallback whose
/// line reaches 21 pixels above the baseline and 6 below it.
const Fallen = struct {
    fixed: seam.Fixed = .{},
    vtable: seam.Fonts.VTable = undefined,

    fn fonts(f: *Fallen) seam.Fonts {
        const own = f.fixed.fonts();
        f.vtable = own.vtable.*;
        f.vtable.fallbacks = fallbacks;
        return .{ .context = own.context, .vtable = &f.vtable };
    }

    fn fallbacks(_: *anyopaque, _: *anyopaque, text: []const u8, lines: []seam.Fonts.Line) usize {
        for (text) |byte| {
            if (byte >= 0x80) break;
        } else return 0;
        lines[0] = .{ .ascent = 21 * unit, .descent = 6 * unit };
        return 1;
    }
};

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fallen: Fallen = .{},

    fn init(laid: *Laid, body: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        var room: [2048]u8 = undefined;
        const html = try std.fmt.bufPrint(&room, "<!DOCTYPE html><style>body {{ margin: 0; font-size: 20px }} ol, ul {{ margin: 0; padding: 0 0 0 100px }}</style>{s}", .{body});
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fallen.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn box(laid: *Laid, id: []const u8) !page_mod.Rect {
        const n = tree.findId(laid.doc.public.node, id) orelse return error.NoSuchElement;
        return laid.page.nodeBox(n) orelse error.NoBox;
    }

    /// The height of the element `id`, in whole pixels.
    fn height(laid: *Laid, id: []const u8) !i32 {
        return @divTrunc((try laid.box(id)).height, unit);
    }
};

test "an outside marker in a fallback whose line reaches higher pushes the item's first line down; one of its own font does not" {
    var laid: Laid = undefined;
    try laid.init(
        \\<ol style="list-style-type: lower-armenian"><li id=arm>x</li><li id=arm2 value=1234>x</li></ol>
        \\<ol style="list-style-type: decimal"><li id=dec>x</li></ol>
        \\<ol style="list-style-type: lower-armenian; list-style-position: inside"><li id=inside>x</li></ol>
        \\<ol style="list-style-type: lower-armenian"><li id=tall><span style="font-size: 40px">x</span></li></ol>
        \\<ol style="list-style-type: lower-armenian"><li id=fixed style="line-height: 30px">x</li></ol>
        \\<ol style="list-style-type: '\0561  '"><li id=string>x</li></ol>
    );
    defer laid.deinit();
    // The fallback's 21 above the baseline, the item's own 4 below: 25,
    // as Chrome makes an Armenian item 26 high, 3 more than its 23.
    try testing.expectEqual(@as(i32, 25), try laid.height("arm"));
    try testing.expectEqual(@as(i32, 25), try laid.height("arm2"));
    try testing.expectEqual(@as(i32, 25), try laid.height("string"));
    // A marker of the item's own font: its line.
    try testing.expectEqual(@as(i32, 20), try laid.height("dec"));
    // Inside, the marker is on the line, the fallback's descent too.
    try testing.expectEqual(@as(i32, 27), try laid.height("inside"));
    // A line higher than the marker reaches already: as it is - 32 over,
    // 8 under at 40 pixels.
    try testing.expectEqual(@as(i32, 40), try laid.height("tall"));
    // A line height that is not `normal`: no fallback counted, the
    // marker's line as high as the item's.
    try testing.expectEqual(@as(i32, 30), try laid.height("fixed"));
}

test "a marker in a larger font pushes the first line down by its larger ascent; a smaller one leaves it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<style>#big li::marker { font-size: 40px } #small li::marker { font-size: 10px } #disc li::marker { font-size: 40px }</style>
        \\<ol id=big><li id=b>x</li></ol>
        \\<ol id=small><li id=s>x</li></ol>
        \\<ul id=disc><li id=d>x</li></ul>
    );
    defer laid.deinit();
    // 32 over the baseline at 40 pixels, the item's 4 under it, as
    // Chrome makes an item of a 40 pixel marker 42 high, 19 more.
    try testing.expectEqual(@as(i32, 36), try laid.height("b"));
    try testing.expectEqual(@as(i32, 36), try laid.height("d"));
    // 8 over at 10 pixels, short of 16.
    try testing.expectEqual(@as(i32, 20), try laid.height("s"));
}

test "a block child whose first line is lower than the marker reaches is pushed down by the difference, the item with it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<ol style="list-style-type: lower-armenian"><li id=item><div id=child>x</div></li></ol>
        \\<ol style="list-style-type: lower-armenian"><li id=item2><div id=nothing></div><div id=child2>x</div></li></ol>
        \\<ol style="list-style-type: lower-armenian"><li id=item3><div id=bordered style="border-top: 6px solid">x</div></li></ol>
    );
    defer laid.deinit();
    const item = try laid.box("item");
    const child = try laid.box("child");
    // Moved 5 down, as Chrome moves it 3 (Noto Sans Armenian's 21 over
    // Liberation Serif's 18); its own line as it was.
    try testing.expectEqual(item.y + 5 * unit, child.y);
    try testing.expectEqual(@as(i32, 20 * unit), child.height);
    try testing.expectEqual(@as(i32, 25 * unit), item.height);
    // Past a block with no line, the next one.
    try testing.expectEqual((try laid.box("item2")).y + 5 * unit, (try laid.box("child2")).y);
    // A baseline 22 down already: not moved.
    try testing.expectEqual((try laid.box("item3")).y, (try laid.box("bordered")).y);
    try testing.expectEqual(@as(i32, 26), try laid.height("item3"));
}

test "an item of no line is as high as a line with its marker on it; one without a marker takes no room" {
    var laid: Laid = undefined;
    try laid.init(
        \\<ol style="list-style-type: lower-armenian"><li id=arm></li></ol>
        \\<ol style="list-style-type: decimal"><li id=dec></li><li id=padded style="padding: 3px 0"></li></ol>
        \\<ol style="list-style-type: decimal"><li id=block><div></div></li></ol>
        \\<ol style="list-style-type: none"><li id=none></li></ol>
        \\<ol style="list-style-type: lower-armenian; list-style-position: inside"><li id=inside></li></ol>
    );
    defer laid.deinit();
    // Chrome: 26 for an Armenian marker, 23 for a decimal one, 0 for
    // none.
    try testing.expectEqual(@as(i32, 25), try laid.height("arm"));
    try testing.expectEqual(@as(i32, 20), try laid.height("dec"));
    try testing.expectEqual(@as(i32, 26), try laid.height("padded"));
    try testing.expectEqual(@as(i32, 20), try laid.height("block"));
    try testing.expectEqual(@as(i32, 0), try laid.height("none"));
    // Inside, the marker is a line's.
    try testing.expectEqual(@as(i32, 27), try laid.height("inside"));
}
