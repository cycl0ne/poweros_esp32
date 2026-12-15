// SPDX-License-Identifier: MIT
//! Buttons, colour fields, lists and selects under `zoom`, drawn as
//! Chrome 159 draws them (html.library 1.67): their native look kept,
//! scaled - a button's and a colour's frame as Chrome zooms
//! `PaintButton` (its line the zoom wide to a whole pixel down, twice
//! the zoom round), a list's frame its zoomed border twice the zoom
//! round, a colour's swatch and a select's arrow by the zoom, and a
//! select's room about its text zoomed as Blink zooms its padding.
//!
//! The test's font (`seam.Fixed`) sets each character half as wide as
//! its size.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const fields = @import("../page/fields.zig");
const fx = @import("../page/fx.zig");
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
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) *const tree.Node {
        return tree.findId(laid.doc.public.node, id).?;
    }

    fn width(laid: *Laid, id: []const u8) !i32 {
        const r = laid.page.nodeBox(laid.node(id)) orelse return error.NoBox;
        return @divFloor(r.width, unit);
    }

    /// The widget drawn for the element `id`.
    fn widget(laid: *Laid, id: []const u8) ?fx.Widget {
        const n = laid.node(id);
        for (laid.page.display.items()) |item| {
            if (item.kind != .effect or item.box.node != n) continue;
            switch (laid.page.fx.effects.items()[item.effect]) {
                .widget => |w| return w,
                else => {},
            }
        }
        return null;
    }

    /// The ring drawn about the element `id` - its native frame.
    fn frame(laid: *Laid, id: []const u8) ?fx.RoundFill {
        const n = laid.node(id);
        for (laid.page.display.items()) |item| {
            if (item.kind != .effect or item.box.node != n) continue;
            switch (laid.page.fx.effects.items()[item.effect]) {
                .round => |r| if (r.inner != null) return r,
                else => {},
            }
        }
        return null;
    }
};

test "zoomed controls (1.67): a select's room about its text zoomed as Blink's PopupInternalPadding zooms it - its arrow's 15 at least, each side to a whole pixel down" {
    try testing.expectEqual(fields.MenuRoom{ .start = 4 * unit, .end = 16 * unit, .edge = unit }, fields.menuRoom(1));
    try testing.expectEqual(fields.MenuRoom{ .start = fields.menu_start, .end = fields.arrow_room, .edge = unit }, fields.menuRoom(1));
    try testing.expectEqual(fields.MenuRoom{ .start = 2 * unit, .end = 15 * unit, .edge = 0 }, fields.menuRoom(0.5));
    try testing.expectEqual(fields.MenuRoom{ .start = 6 * unit, .end = 24 * unit, .edge = unit }, fields.menuRoom(1.5));
    try testing.expectEqual(fields.MenuRoom{ .start = 8 * unit, .end = 32 * unit, .edge = 2 * unit }, fields.menuRoom(2));
    try testing.expectEqual(fields.MenuRoom{ .start = 12 * unit, .end = 48 * unit, .edge = 3 * unit }, fields.menuRoom(3));
    // Chrome 159's selects of an empty option, without borders: 20, 17,
    // 30, 40 and 60 wide; one of two characters, 20 wide zoomed twice,
    // 40 and its room.
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } select { border: 0; margin: 0; font: 20px/1 monospace; vertical-align: top }</style>
        \\<select id=a><option></select><select id=b style="zoom: 0.5"><option></select><select id=e style="zoom: 1.5"><option></select><select id=c style="zoom: 2"><option></select><select id=d style="zoom: 3"><option></select><select id=f style="zoom: 2"><option>ab</select>
    );
    defer laid.deinit();
    try testing.expectEqual(@as(i32, 20), try laid.width("a"));
    try testing.expectEqual(@as(i32, 17), try laid.width("b"));
    try testing.expectEqual(@as(i32, 30), try laid.width("e"));
    try testing.expectEqual(@as(i32, 40), try laid.width("c"));
    try testing.expectEqual(@as(i32, 60), try laid.width("d"));
    try testing.expectEqual(@as(i32, 40 + 40), try laid.width("f"));
    // The arrow in the room at its end, drawn at its zoom.
    const arrow = laid.widget("f").?;
    try testing.expectEqual(fx.Widget.Kind.arrow, arrow.kind);
    try testing.expectEqual(@as(f32, 2), arrow.zoom);
    try testing.expectEqual(@as(f32, 32), arrow.width);
}

test "zoomed controls (1.67): a button's and a colour's native frame as Chrome 159's PaintButton zooms it, a list's its zoomed border twice the zoom round, a colour's swatch at its zoom" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0; font: 10px monospace }</style>
        \\<div style="zoom: 2"><button id=b>go</button><input id=c type=color><select id=l size=3><option>a<option>b</select></div>
        \\<div style="zoom: 1.5"><button id=h>go</button></div>
        \\<div style="zoom: 3"><button id=t>go</button></div>
    );
    defer laid.deinit();
    // At 2: a line 2 wide, half of it in, 4 round on its middle.
    for ([_][]const u8{ "b", "c" }) |id| {
        const f = laid.frame(id).?;
        const inner = f.inner.?;
        try testing.expectEqual(@as(f32, 2), inner.x - f.outer.x);
        try testing.expectEqual(f.outer.width - 4, inner.width);
        try testing.expectEqual([2]f32{ 5, 5 }, f.outer.radii[0]);
        try testing.expectEqual([2]f32{ 3, 3 }, inner.radii[0]);
        try testing.expect(!f.border);
    }
    // At 1.5 a line a pixel wide, 3 round; at 3 three wide, 6 round.
    const h = laid.frame("h").?;
    try testing.expectEqual(@as(f32, 1), h.inner.?.x - h.outer.x);
    try testing.expectEqual([2]f32{ 3.5, 3.5 }, h.outer.radii[0]);
    const t = laid.frame("t").?;
    try testing.expectEqual(@as(f32, 3), t.inner.?.x - t.outer.x);
    try testing.expectEqual([2]f32{ 7.5, 7.5 }, t.outer.radii[0]);
    // A list's: its border 1 zoomed to 2, 4 round outside.
    const l = laid.frame("l").?;
    try testing.expectEqual(@as(f32, 2), l.inner.?.x - l.outer.x);
    try testing.expectEqual([2]f32{ 4, 4 }, l.outer.radii[0]);
    // The swatch drawn at the colour's zoom.
    const c = laid.widget("c").?;
    try testing.expectEqual(fx.Widget.Kind.colour, c.kind);
    try testing.expectEqual(@as(f32, 2), c.zoom);
}

test "baselines (1.67): a colour field's at the bottom of its swatch and a button's of no line at the bottom of its content box, as Chrome 159 sets them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { font: 10px/1 monospace } i { display: inline-block; width: 1px; height: 0 }</style>
        \\<div><i id=s1></i><input type=color id=a></div>
        \\<div><i id=s2></i><input type=color id=b style="height: 8px"></div>
        \\<div><i id=s3></i><input type=color id=c style="padding: 7px; border-width: 3px"></div>
        \\<div style="zoom: 1.5"><i id=s4></i><input type=color id=d></div>
        \\<div style="zoom: 2"><i id=s5></i><input type=color id=e></div>
        \\<div><i id=s6></i><button id=f style="height: 40px"></button></div>
        \\<div><i id=s7></i><button id=g style="height: 40px"><b style="display: block; height: 10px"></b></button></div>
        \\<div><i id=s8></i><button id=h style="height: 40px; padding: 5px"></button></div>
    );
    defer laid.deinit();
    // Chrome 159's, from the field's top: 27 high, 6 above its bottom -
    // a pixel of border, one of padding, the swatch's 4 -; 8 high, the
    // swatch's wrapper higher than its content box, in the middle; its
    // content box 7 high, 3 + 7 down; at 1.5 (its border 1) and 2.
    const want = [_][2][]const u8{ .{ "s1", "a" }, .{ "s2", "b" }, .{ "s3", "c" }, .{ "s4", "d" }, .{ "s5", "e" }, .{ "s6", "f" }, .{ "s7", "g" }, .{ "s8", "h" } };
    const at = [_]i32{ 21 * unit, 6 * unit, 15 * unit + unit / 2, 32 * unit, 42 * unit, 37 * unit, 37 * unit, 33 * unit };
    for (want, at) |pair, baseline| {
        const mark = laid.page.nodeBox(laid.node(pair[0])).?;
        const field = laid.page.nodeBox(laid.node(pair[1])).?;
        try testing.expectEqual(baseline, mark.y - field.y);
    }
}
