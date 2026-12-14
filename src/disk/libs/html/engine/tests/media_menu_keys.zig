// SPDX-License-Identifier: MIT
//! The keys of a film's open menu (html.library 1.66), as Chrome's popup
//! menu takes them (`MediaControlPopupMenuElement`): up and down - tab
//! and shift-tab - mark the row before or after, none past the ends, the
//! list scrolled to show it; Enter and space choose the row marked;
//! Escape closes the menu. They are not the controls' keys while it is
//! open: the arrows no longer change the volume. The row a key gave the
//! focus to is Chrome's `:focus-visible` one - `border: 1px solid
//! currentColor` -, 2 taller: measured in Chrome 159 on a sound's menu,
//! [86, 147, 200, 92] with its rows 46 high became [86, 145, 200, 94],
//! its second row 48; in the list of speeds the 2 row 50 high, the list
//! scrolled 184.

const std = @import("std");
const testing = std.testing;
const sdk_html = @import("sdk").html;
const media_mod = @import("../page/media.zig");
const media_tests = @import("media.zig");

const Laid = media_tests.Laid;

const film_page =
    \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 640px; height: 360px }</style>
    \\<video id=v src=film.webm controls><track src=a.vtt kind=captions label=English></video>
;

fn openSpeeds(laid: *Laid) !*media_mod.Player {
    const p = laid.player("v");
    _ = try laid.pressAt("v", 616, 312);
    _ = try laid.pressAt("v", 500, 262);
    try testing.expectEqual(media_mod.Menu.speed, p.menu);
    try testing.expectEqual(@as(u32, 4), p.menu_row);
    try testing.expectEqual(@as(f32, 91), p.menu_scroll);
    return p;
}

test "the arrows in the list of speeds mark the rows, scrolled into sight, none past its end; the volume kept" {
    var laid: Laid = undefined;
    try laid.init(film_page, 800, 600, true);
    defer laid.deinit();
    const p = try openSpeeds(&laid);
    for (0..4) |_| _ = try laid.page.key(sdk_html.HTMLKEY_DOWN);
    // 2, the last row, from 384 to 434 with its border: the list of 250
    // scrolled to 184, as Chrome's.
    try testing.expectEqual(@as(u32, 8), p.menu_row);
    try testing.expect(p.menu_keyed);
    try testing.expectEqual(@as(f32, 184), p.menu_scroll);
    _ = try laid.page.key(sdk_html.HTMLKEY_DOWN);
    try testing.expectEqual(@as(u32, 8), p.menu_row);
    try testing.expectEqual(@as(f32, 1), p.volume);
    // Up to 1.75: 50 high at 152 in sight, the list left where it is.
    _ = try laid.page.key(sdk_html.HTMLKEY_UP);
    const open = openOf(&laid);
    try testing.expectEqual(@as(f32, 184), p.menu_scroll);
    try testing.expectEqual(@as(f32, 50), open.rows.height(7));
    try testing.expectEqual(@as(f32, 152), open.rows.top(7) - p.menu_scroll);
    try testing.expectEqual(@as(f32, 48), open.rows.height(8));
    _ = try laid.page.key(sdk_html.HTMLKEY_DOWN);
    // Shift-tab back to 1.75, tab on to 2 again.
    _ = try laid.page.key(sdk_html.HTMLKEY_TAB | sdk_html.HTMLKEYF_SHIFT);
    try testing.expectEqual(@as(u32, 7), p.menu_row);
    _ = try laid.page.key(sdk_html.HTMLKEY_TAB);
    try testing.expectEqual(@as(u32, 8), p.menu_row);
    try testing.expectEqual(media_mod.Menu.speed, p.menu);
    // Up to the header: scrolled to the top.
    for (0..10) |_| _ = try laid.page.key(sdk_html.HTMLKEY_UP);
    try testing.expectEqual(@as(u32, 0), p.menu_row);
    try testing.expectEqual(@as(f32, 0), p.menu_scroll);
    try testing.expectEqual(@as(f32, 1), p.volume);
}

fn openOf(laid: *Laid) media_mod.Open {
    const r = laid.rectOf("v").?;
    return media_mod.openOf(laid.player("v"), @floatFromInt(r[2]), @floatFromInt(r[3])).?;
}

test "the menu's row a key marks: 2 taller in its border, the menu 2 taller up from the same bottom; the element no ring while it is open" {
    var laid: Laid = undefined;
    try laid.init(film_page, 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 616, 312);
    const before = openOf(&laid);
    try testing.expectEqual(@as(f32, 136), before.menu.height);
    try testing.expect(!p.menu_keyed);
    _ = try laid.page.key(sdk_html.HTMLKEY_DOWN);
    const after = openOf(&laid);
    try testing.expect(p.menu_keyed);
    try testing.expectEqual(@as(f32, 138), after.menu.height);
    try testing.expectEqual(before.menu.y - 2, after.menu.y);
    try testing.expectEqual(@as(f32, 44), after.rows.top(1));
    try testing.expectEqual(@as(f32, 48), after.rows.height(1));
    try testing.expectEqual(@as(f32, 92), after.rows.top(2));
    try testing.expect(!laid.page.user.focus_visible);
    // Escape closes it: the element's ring is back.
    _ = try laid.page.key(sdk_html.HTMLKEY_ESCAPE);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
    try testing.expect(laid.page.user.focus_visible);
}

test "Enter chooses the speed marked and closes the list; space the menu's row" {
    var laid: Laid = undefined;
    try laid.init(film_page, 800, 600, true);
    defer laid.deinit();
    const p = try openSpeeds(&laid);
    _ = try laid.page.key(sdk_html.HTMLKEY_DOWN);
    _ = try laid.page.key(sdk_html.HTMLKEY_DOWN);
    _ = try laid.page.key(sdk_html.HTMLKEY_ENTER);
    try testing.expectEqual(@as(f64, 1.5), p.rate);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
    // The menu again: its first row, Captions, marked; down to Playback
    // speed and space opens its list, 1.5 marked.
    _ = try laid.pressAt("v", 616, 312);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
    _ = try laid.page.key(sdk_html.HTMLKEY_DOWN);
    _ = try laid.page.key(' ');
    try testing.expectEqual(media_mod.Menu.speed, p.menu);
    try testing.expectEqual(@as(u32, 6), p.menu_row);
    // The list opened: its row chosen marked, no border yet - Chrome's
    // 48 high after Enter.
    try testing.expect(!p.menu_keyed);
    // Enter on its header goes back to the menu.
    for (0..8) |_| _ = try laid.page.key(sdk_html.HTMLKEY_UP);
    _ = try laid.page.key(sdk_html.HTMLKEY_ENTER);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
}

test "Escape closes the menu; with it closed the arrows are the volume's again" {
    var laid: Laid = undefined;
    try laid.init(film_page, 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 616, 312);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
    _ = try laid.page.key(sdk_html.HTMLKEY_ESCAPE);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
    _ = try laid.page.key(sdk_html.HTMLKEY_DOWN);
    try testing.expectApproxEqAbs(@as(f32, 0.95), p.volume, 1e-6);
}
