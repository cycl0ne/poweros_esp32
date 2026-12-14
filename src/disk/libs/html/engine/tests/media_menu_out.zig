// SPDX-License-Identifier: MIT
//! A sound's menu where it reaches out of the element's box (html.library
//! 1.66): Chrome's menu is its controls' own, drawn over the page, so the
//! rows of a sound's list of speeds above its bar take the pointer and a
//! press as the element's, though the page has the body under them; a
//! press anywhere else closes it.

const std = @import("std");
const testing = std.testing;
const seam = @import("../page/seam.zig");
const media_mod = @import("../page/media.zig");
const media_tests = @import("media.zig");

const unit = seam.unit;
const Laid = media_tests.Laid;

const sound_page =
    \\<!DOCTYPE html><style>body { margin: 0; height: 600px } audio { display: block; width: 300px; margin-top: 400px }</style>
    \\<body id=b><audio id=a src=sound.ogg controls></audio></body>
;

/// Where row `row` of the open list's middle is, in pixels in the
/// element's box.
fn rowPoint(laid: *Laid, row: u32) [2]i32 {
    const r = laid.rectOf("a").?;
    const open = media_mod.openOf(laid.player("a"), @floatFromInt(r[2]), @floatFromInt(r[3])).?;
    const m = open.menu;
    const y = m.y + open.rows.top(row) - m.scroll + open.rows.height(row) / 2;
    return .{ @intFromFloat(m.x + 40), @intFromFloat(@floor(y)) };
}

/// A press at (`x`, `y`) pixels in the element's box, the page's target
/// the body - what is under the point.
fn pressOnBody(laid: *Laid, x: i32, y: i32) !u32 {
    const r = laid.page.nodeBox(laid.byId("a")).?;
    return laid.page.activate(laid.byId("b"), r.x + x * unit + unit / 2, r.y + y * unit + unit / 2);
}

fn openSpeeds(laid: *Laid) !void {
    const p = laid.player("a");
    const r = laid.rectOf("a").?;
    // The more button, then Playback speed - in the box, by its bar.
    _ = try laid.pressAt("a", r[2] - 20, 27);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
    const speed = rowPoint(laid, 0);
    _ = try pressOnBody(laid, speed[0], speed[1]);
    try testing.expectEqual(media_mod.Menu.speed, p.menu);
}

test "a sound's list of speeds above its bar: a press on 0.5, out of the element's box, chooses it" {
    var laid: Laid = undefined;
    try laid.init(sound_page, 800, 600, true);
    defer laid.deinit();
    const p = laid.player("a");
    try openSpeeds(&laid);
    // 0.5 is the list's third row, its header first.
    const half = rowPoint(&laid, 2);
    try testing.expect(half[1] < 0);
    try testing.expect(media_mod.menuAt(laid.page, laid.page.nodeBox(laid.byId("a")).?.x + half[0] * unit, laid.page.nodeBox(laid.byId("a")).?.y + half[1] * unit) != null);
    _ = try pressOnBody(&laid, half[0], half[1]);
    try testing.expectEqual(@as(f64, 0.5), p.rate);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
}

test "the pointer over a row of a sound's list out of its box marks it" {
    var laid: Laid = undefined;
    try laid.init(sound_page, 800, 600, true);
    defer laid.deinit();
    const p = laid.player("a");
    try openSpeeds(&laid);
    const half = rowPoint(&laid, 2);
    const r = laid.page.nodeBox(laid.byId("a")).?;
    _ = try laid.page.point(r.x + half[0] * unit + unit / 2, r.y + half[1] * unit + unit / 2);
    try testing.expectEqual(@as(u32, 2), p.menu_row);
}

test "a press on the page away from a sound's open menu closes it, and does what it does" {
    var laid: Laid = undefined;
    try laid.init(sound_page, 800, 600, true);
    defer laid.deinit();
    const p = laid.player("a");
    try openSpeeds(&laid);
    // Left of the list, above the bar: the body's.
    _ = try pressOnBody(&laid, 5, -100);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
    try testing.expectEqual(@as(f64, 1), p.rate);
}
