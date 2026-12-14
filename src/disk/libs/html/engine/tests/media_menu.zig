// SPDX-License-Identifier: MIT
//! The overflow menu of a film's and a sound's controls and the lists
//! it opens (html.library 1.64), as Chrome 159 has them in English,
//! measured headless on a 640 by 360 film (`file:` pages: no Download
//! row): the menu placed by the more button, its rows - the buttons the
//! row across had no room for, Captions, Playback speed, Picture in
//! picture - and their heights; the list of speeds 250 high, scrolled
//! to have the speed chosen in its middle, its scroll bar; the list of
//! captions' Caption settings row; what a press on each does, and what
//! the pointer marks.

const std = @import("std");
const testing = std.testing;
const seam = @import("../page/seam.zig");
const controls = @import("../page/controls.zig");
const media_mod = @import("../page/media.zig");
const media_tests = @import("media.zig");

const unit = seam.unit;
const Laid = media_tests.Laid;

fn openOf(laid: *Laid, id: []const u8) ?media_mod.Open {
    const r = laid.rectOf(id).?;
    return media_mod.openOf(laid.player(id), @floatFromInt(r[2]), @floatFromInt(r[3]));
}

fn expectMenu(got: ?media_mod.Open, x: f32, y: f32, height: f32, whole: f32, scroll: f32) !void {
    const o = got orelse return error.TestExpectedEqual;
    const m = o.menu;
    if (m.x != x or m.y != y or m.height != height or m.whole != whole or m.scroll != scroll or m.width != 200) {
        std.debug.print("menu {any}, Chrome {d} {d} h {d} of {d} at {d}\n", .{ m, x, y, height, whole, scroll });
        return error.TestExpectedEqual;
    }
}

/// The pointer at (`x`, `y`) pixels on the page: the damage, in pixels.
fn pointAt(laid: *Laid, x: i32, y: i32) !?[4]i32 {
    const r = (try laid.page.point(x * unit + unit / 2, y * unit + unit / 2)) orelse return null;
    return .{ @divFloor(r.x, unit), @divFloor(r.y, unit), @divFloor(r.x + r.width + unit - 1, unit), @divFloor(r.y + r.height + unit - 1, unit) };
}

const film_page =
    \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 640px; height: 360px }</style>
    \\<video id=v src=film.webm controls><track src=a.vtt kind=captions label=English></video>
;

test "the overflow menu: Captions 44 high, Playback speed and Picture in picture 46, its right and bottom 4 in from the more button's, its first row marked" {
    var laid: Laid = undefined;
    try laid.init(film_page, 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 616, 312);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
    // Chrome: [436, 196, 200, 136], its rows at 196, 240 and 286.
    const open = openOf(&laid, "v");
    try expectMenu(open, 436, 196, 136, 136, 0);
    const rows = open.?.rows;
    try testing.expectEqual(@as(u32, 3), rows.count);
    try testing.expectEqualSlices(controls.MenuRow, &.{ .captions, .speed, .picture }, rows.main[0..3]);
    try testing.expectEqual(@as(f32, 44), rows.top(1));
    try testing.expectEqual(@as(f32, 90), rows.top(2));
    try testing.expectEqual(@as(u32, 0), p.menu_row);
    // The pointer over its rows marks none other.
    _ = try pointAt(&laid, 500, 309);
    try testing.expectEqual(@as(u32, 0), p.menu_row);
    try testing.expect(laid.textItem("v", "Playback speed") != null);
    try testing.expect(laid.textItem("v", "Picture in picture") != null);
    // Picture in picture is not had: the menu closed, as by any row.
    _ = try laid.pressAt("v", 500, 309);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
}

test "the list of speeds: 250 high, scrolled 91 to have Normal in its middle, a scroll bar at its right; the speed pressed chosen, the list closed" {
    var laid: Laid = undefined;
    try laid.init(film_page, 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 616, 312);
    _ = try laid.pressAt("v", 500, 262);
    try testing.expectEqual(media_mod.Menu.speed, p.menu);
    // Chrome: the list at [436, 82, 200, 250], its header at -9, Normal
    // at 183 marked; its rows 185 wide past its bar.
    const open = openOf(&laid, "v");
    try expectMenu(open, 436, 82, 250, 432, 91);
    try testing.expectEqual(@as(u32, 4), p.menu_row);
    try testing.expectEqual(@as(f32, 185), open.?.menu.rowsWidth());
    try testing.expectEqual(controls.Rect{ .x = 436, .y = 183, .width = 185, .height = 48 }, media_mod.rowRect(open.?, 4));
    // The bar's thumb as Chrome's: 124 long from 63 down.
    const thumb = controls.menuThumb(open.?.menu);
    try testing.expectEqual(@as(f32, 63), thumb[0]);
    try testing.expectEqual(@as(f32, 124), thumb[1]);
    try testing.expect(laid.textItem("v", "Normal") != null);
    // The pointer still where it pressed - told at the pixel's middle,
    // the press at its corner - over 0.75's row: Normal kept marked, as
    // Chrome keeps it until the pointer moves.
    _ = try pointAt(&laid, 500, 262);
    try testing.expectEqual(@as(u32, 4), p.menu_row);
    // The pointer over 1.5 marks it: its row and Normal's drawn again.
    const damage = (try pointAt(&laid, 500, 302)).?;
    try testing.expectEqual([4]i32{ 436, 183, 621, 327 }, damage);
    try testing.expectEqual(@as(u32, 6), p.menu_row);
    _ = try laid.pressAt("v", 500, 302);
    try testing.expectEqual(@as(f64, 1.5), p.rate);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
    // Opened again: scrolled as far as it goes, 1.5 at the middle's
    // nearest.
    _ = try laid.pressAt("v", 616, 312);
    _ = try laid.pressAt("v", 500, 262);
    try expectMenu(openOf(&laid, "v"), 436, 82, 250, 432, 182);
    try testing.expectEqual(@as(u32, 6), p.menu_row);
    // Its arrows scroll it by 40: up, then down past its end.
    _ = try laid.pressAt("v", 628, 90);
    try testing.expectEqual(@as(f32, 142), p.menu_scroll);
    _ = try laid.pressAt("v", 628, 325);
    try testing.expectEqual(@as(f32, 182), p.menu_scroll);
    try testing.expectEqual(media_mod.Menu.speed, p.menu);
    // Its header, scrolled into sight, back to the menu.
    p.menu_scroll = 0;
    _ = try laid.pressAt("v", 500, 100);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
    try testing.expectEqual(@as(u32, 0), p.menu_row);
}

test "the list of captions: its header, Caption settings 49 high with its line, Off and the tracks; Caption settings closes it" {
    var laid: Laid = undefined;
    try laid.init(film_page, 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 616, 312);
    _ = try laid.pressAt("v", 500, 218);
    try testing.expectEqual(media_mod.Menu.captions, p.menu);
    // Chrome: [436, 139, 200, 193]; Caption settings at 187, Off at 236,
    // English at 284.
    const open = openOf(&laid, "v");
    try expectMenu(open, 436, 139, 193, 193, 0);
    try testing.expectEqual(controls.Rect{ .x = 436, .y = 187, .width = 200, .height = 49 }, media_mod.rowRect(open.?, 1));
    try testing.expectEqual(controls.Rect{ .x = 436, .y = 236, .width = 200, .height = 48 }, media_mod.rowRect(open.?, 2));
    try testing.expect(laid.textItem("v", "Caption settings") != null);
    try testing.expect(laid.textItem("v", "Options") != null);
    // The pointer marks it, as Chrome's.
    _ = try pointAt(&laid, 520, 211);
    try testing.expectEqual(@as(u32, 1), p.menu_row);
    _ = try laid.pressAt("v", 520, 211);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
    try testing.expect(p.captions == null);
    // English chosen.
    _ = try laid.pressAt("v", 616, 312);
    _ = try laid.pressAt("v", 500, 218);
    _ = try laid.pressAt("v", 500, 300);
    try testing.expectEqual(@as(?u32, 0), p.captions);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
}

test "a film 150 wide: its menu holds full screen and mute, which its row has no room for, as Chrome's" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 150px; height: 150px; margin: 300px 0 0 300px }</style>
        \\<video id=v src=film.webm controls><track src=a.vtt kind=captions label=English></video>
    , 800, 800, true);
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 126, 102);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
    // Chrome: [246, 194, 200, 228] on the page: the box's -54, -106.
    const open = openOf(&laid, "v");
    try expectMenu(open, -54, -106, 228, 228, 0);
    try testing.expectEqualSlices(controls.MenuRow, &.{ .fullscreen, .mute, .captions, .speed, .picture }, open.?.rows.main[0..5]);
    try testing.expect(laid.textItem("v", "Mute") != null);
    // Its Mute row mutes it, and closes the menu.
    _ = try laid.pressAt("v", 50, -60 + 23);
    try testing.expect(p.muted);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
}

test "a sound's menu: its Playback speed row alone, its right 14 in and its bottom 15 up" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } audio { display: block; width: 640px; margin-top: 100px }</style>
        \\<audio id=a src=sound.ogg controls></audio>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("a");
    _ = try laid.pressAt("a", 614, 27);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
    // Chrome (with Download above it): its bottom at 39, right at 626.
    const open = openOf(&laid, "a");
    try expectMenu(open, 426, -7, 46, 46, 0);
    try testing.expectEqualSlices(controls.MenuRow, &.{.speed}, open.?.rows.main[0..open.?.rows.count]);
}

test "controlslist's noplaybackrate and nofullscreen, and disablepictureinpicture, take their rows away" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 640px; height: 360px }</style>
        \\<video id=v src=film.webm controls controlslist="NoPlaybackRate nofullscreen" disablepictureinpicture><track src=a.vtt kind=captions label=English></video>
        \\<video id=w src=film.webm controls controlslist=noplaybackrate disablepictureinpicture></video>
    , 800, 800, true);
    defer laid.deinit();
    const p = laid.player("v");
    try testing.expect(laid.player("v").bar(640, 360).fullscreen == null);
    _ = try laid.pressAt("v", 616, 312);
    const open = openOf(&laid, "v");
    try testing.expectEqualSlices(controls.MenuRow, &.{.captions}, open.?.rows.main[0..open.?.rows.count]);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
    // Nothing for its menu: it does not open.
    _ = try laid.pressAt("w", 616, 312);
    try testing.expectEqual(media_mod.Menu.closed, laid.player("w").menu);
}
