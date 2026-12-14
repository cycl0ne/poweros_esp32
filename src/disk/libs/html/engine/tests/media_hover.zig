// SPDX-License-Identifier: MIT
//! A film's and a sound's controls under the pointer (html.library 1.62,
//! `PointPage`), as Chrome 159 draws them: the circle behind a button,
//! the timeline's thumb while the pointer is over it, the volume slider
//! opened beside the mute button - where its parts go at Chrome's widths,
//! what a press and a drag on it do, when it closes -, the row of the
//! list of captions marked; the damage each move asks for - the parts
//! that changed alone -, and a press in a box scrolled.

const std = @import("std");
const testing = std.testing;
const html_api = @import("sdk").html;
const seam = @import("../page/seam.zig");
const controls = @import("../page/controls.zig");
const media_mod = @import("../page/media.zig");
const page_mod = @import("../page/page.zig");
const media_tests = @import("media.zig");

const unit = seam.unit;
const Laid = media_tests.Laid;

/// The pointer at (`x`, `y`) pixels on the page, as `PointPage` takes
/// it: the damage, in pixels - left, top, right, bottom -; null for none.
fn pointAt(laid: *Laid, x: i32, y: i32) !?[4]i32 {
    const r = (try laid.page.point(x * unit + unit / 2, y * unit + unit / 2)) orelse return null;
    return .{ @divFloor(r.x, unit), @divFloor(r.y, unit), @divFloor(r.x + r.width + unit - 1, unit), @divFloor(r.y + r.height + unit - 1, unit) };
}

/// The pointer gone from the page.
fn leave(laid: *Laid) !?page_mod.Rect {
    return laid.page.point(-(1 << 20), -(1 << 20));
}

/// A rounded rectangle the element `id`'s controls draw, in pixels on
/// the page.
const Drawn = struct { x: f32, y: f32, w: f32, h: f32, r: f32 };

/// The rounded rectangles of colour `colour` the element `id` draws,
/// into `out`; how many, those past `out`'s room counted too.
fn roundsOf(laid: *Laid, id: []const u8, colour: u32, out: []Drawn) usize {
    const node = laid.byId(id);
    var n: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind != .effect or item.box.node != node) continue;
        switch (laid.page.fx.effects.items()[item.effect]) {
            .round => |f| {
                if (f.colours[0] != colour) continue;
                if (n >= out.len) {
                    n += 1;
                    continue;
                }
                out[n] = .{
                    .x = @as(f32, @floatFromInt(@divFloor(item.x, unit))) + f.outer.x,
                    .y = @as(f32, @floatFromInt(@divFloor(item.y, unit))) + f.outer.y,
                    .w = f.outer.width,
                    .h = f.outer.height,
                    .r = f.outer.radii[0][0],
                };
                n += 1;
            },
            else => {},
        }
    }
    return n;
}

fn theRound(laid: *Laid, id: []const u8, colour: u32) ?Drawn {
    var room: [4]Drawn = undefined;
    if (roundsOf(laid, id, colour, &room) != 1) return null;
    return room[0];
}

/// The one rounded rectangle of colour `colour` and size `w` by `h` the
/// element `id` draws - the timeline's track and the volume slider's
/// share a colour, the time played and the thumb another -; null for
/// none or more.
fn roundSized(laid: *Laid, id: []const u8, colour: u32, w: f32, h: f32) ?Drawn {
    var room: [16]Drawn = undefined;
    const n = @min(room.len, roundsOf(laid, id, colour, &room));
    var found: ?Drawn = null;
    for (room[0..n]) |r| {
        if (@abs(r.w - w) > 0.01 or @abs(r.h - h) > 0.01) continue;
        if (found != null) return null;
        found = r;
    }
    return found;
}

/// How many thumbs - white circles 12 across - the element `id` draws.
fn thumbs(laid: *Laid, id: []const u8, colour: u32) usize {
    var room: [16]Drawn = undefined;
    const n = @min(room.len, roundsOf(laid, id, colour, &room));
    var count: usize = 0;
    for (room[0..n]) |r| count += @intFromBool(r.w == 12 and r.h == 12);
    return count;
}

fn expectDrawn(got: ?Drawn, x: f32, y: f32, w: f32, h: f32, r: f32) !void {
    const d = got orelse return error.TestExpectedEqual;
    if (@abs(d.x - x) > 0.01 or @abs(d.y - y) > 0.01 or @abs(d.w - w) > 0.01 or @abs(d.h - h) > 0.01 or @abs(d.r - r) > 0.01) {
        std.debug.print("drawn {any}, Chrome {d} {d} {d} {d} r {d}\n", .{ d, x, y, w, h, r });
        return error.TestExpectedEqual;
    }
}

fn expectDamage(got: ?[4]i32, expected: [4]i32) !void {
    const d = got orelse return error.TestExpectedEqual;
    if (!std.mem.eql(i32, &d, &expected)) {
        std.debug.print("damage {any}, expected {any}\n", .{ d, expected });
        return error.TestExpectedEqual;
    }
}

/// Chrome 159's circle behind a video's button and its volume pill, and
/// an audio's.
const video_ground: u32 = 0xB5202124;
const audio_ground: u32 = 0x0F202124;

test "where the parts go with the volume slider open, as Chrome 159 puts them: a video 320, 300 and 640 wide, an audio 300" {
    // Chrome's texts: 0:00 27.25 wide, / 0:10 35.03, 0:10 alone 27.25.
    const at320 = controls.layout(.{ .width = 320, .height = 240, .source = .ready, .sound = true, .duration = 10, .open = true, .length_width = 27.25 }, 27.25, 35.03);
    try testing.expectEqual(@as(f32, 108), at320.volume_area.?.x);
    try testing.expectEqual(@as(f32, 116), at320.volume_area.?.width);
    try testing.expectEqual(@as(f32, 124), at320.volume.?.x);
    try testing.expectEqual(@as(f32, 52), at320.volume.?.width);
    try testing.expectEqual(@as(f32, 190), at320.volume_track.?.y);
    try testing.expectEqual(@as(f32, 176), at320.mute.?.x);
    try testing.expectEqual(@as(f32, 224), at320.fullscreen.?.x);
    try testing.expectEqual(@as(f32, 272), at320.overflow.?.x);
    // The pill 112 by 36, 6 down, its right end 4 short of the mute
    // button's.
    try testing.expectEqual(controls.Rect{ .x = 108, .y = 174, .width = 112, .height = 36 }, at320.volume_ground.?);
    // The length squeezed to 28.75 and wrapped: only `0:10` shown.
    try testing.expect(at320.duration_cut);
    try testing.expectApproxEqAbs(@as(f32, 28.75), at320.duration.?.width, 0.01);
    // 300: the length no narrower than its last line; full screen and
    // more pushed 18.5 past where they were, more past the box's edge.
    const at300 = controls.layout(.{ .width = 300, .height = 150, .source = .ready, .sound = true, .duration = 10, .open = true, .length_width = 27.25 }, 27.25, 35.03);
    try testing.expectEqual(@as(f32, 27.25), at300.duration.?.width);
    try testing.expectEqual(@as(f32, 106.5), at300.volume_area.?.x);
    try testing.expectEqual(@as(f32, 222.5), at300.fullscreen.?.x);
    try testing.expectEqual(@as(f32, 270.5), at300.overflow.?.x);
    // 640: the gap takes it all.
    const at640 = controls.layout(.{ .width = 640, .height = 360, .source = .ready, .sound = true, .duration = 10, .open = true, .length_width = 27.25 }, 27.25, 35.03);
    try testing.expectEqual(@as(f32, 428), at640.volume_area.?.x);
    try testing.expect(!at640.duration_cut);
    try testing.expectEqual(@as(f32, 592), at640.overflow.?.x);
    // Closed, as before: the mute button what keeps it open.
    const closed = controls.layout(.{ .width = 320, .height = 240, .source = .ready, .sound = true, .duration = 10 }, 27.25, 35.03);
    try testing.expectEqual(closed.mute.?, closed.volume_area.?);
    try testing.expect(closed.volume == null and closed.volume_ground == null);
    // An audio 300 wide: the timeline 112.72 to 44.72, the slider at
    // 174, the mute button at 226, more at 258; the pill the whole room.
    const audio = controls.layout(.{ .audio = true, .width = 300, .height = 54, .source = .ready, .sound = true, .duration = 10, .open = true }, 27.25, 35.03);
    try testing.expectApproxEqAbs(@as(f32, 44.72), audio.timeline.?.width, 0.01);
    try testing.expectEqual(controls.Rect{ .x = 158, .y = 11, .width = 100, .height = 32 }, audio.volume_ground.?);
    try testing.expectEqual(@as(f32, 174), audio.volume.?.x);
    try testing.expectEqual(@as(f32, 25), audio.volume_track.?.y);
    try testing.expectEqual(@as(f32, 226), audio.mute.?.x);
    try testing.expectEqual(@as(f32, 258), audio.overflow.?.x);
}

test "the volume a press on the slider sets and the thumbs' places, as Chrome 159 has them" {
    const look = controls.Look{ .width = 320, .height = 240, .source = .ready, .sound = true, .duration = 10, .open = true, .length_width = 27.25 };
    const bar = controls.layout(look, 27.25, 35.03);
    try testing.expectEqual(controls.Part.volume, controls.partAt(bar, look, 150, 192));
    try testing.expectEqual(controls.Part.mute, controls.partAt(bar, look, 200, 192));
    // The pad at the slider's left is no button - a press there is one
    // on the picture, as in the panel's gaps -, but keeps it open.
    try testing.expectEqual(controls.Part.picture, controls.partAt(bar, look, 112, 192));
    try testing.expect(bar.volume_area.?.holds(112, 192));
    // Pressed at 140: 0.25; at its ends 0 and 1.
    try testing.expectApproxEqAbs(@as(f32, 0.25), controls.volumeAt(bar, 140), 1e-6);
    try testing.expectEqual(@as(f32, 0), controls.volumeAt(bar, 124));
    try testing.expectEqual(@as(f32, 1), controls.volumeAt(bar, 200));
    // The volume slider's thumb at 0.5: (144, 186); the timeline's at
    // half the film: (154, 212).
    var half = look;
    half.volume = 0.5;
    half.time = 5;
    try testing.expectEqual(controls.Rect{ .x = 144, .y = 186, .width = 12, .height = 12 }, controls.volumeThumb(bar, half).?);
    try testing.expectEqual(controls.Rect{ .x = 154, .y = 212, .width = 12, .height = 12 }, controls.timelineThumb(bar, half).?);
    // Nothing to play: no thumb, no circle.
    const none = controls.Look{ .width = 300, .height = 150 };
    const empty = controls.layout(none, 27.25, 0);
    try testing.expect(controls.hoverArea(empty, none, .timeline) == null);
    try testing.expect(controls.hoverArea(empty, none, .play) == null);
}

test "PointPage over a video's controls: a button's circle as Chrome 159 draws it - 36 across, 6 in, rgba(32, 33, 36, 0.71) -, the damage that button alone; the timeline's thumb only while it is under the pointer" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style>
        \\<video id=v src=film.webm controls></video>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    // 320 by 240: the panel at 168, the timeline at 216.
    try expectDamage(try pointAt(&laid, 24, 192), .{ 0, 168, 48, 216 });
    try testing.expectEqual(controls.Part.play, p.over);
    try expectDrawn(theRound(&laid, "v", video_ground), 6, 174, 36, 36, 18);
    // Within the same part: nothing to draw.
    try testing.expect(try pointAt(&laid, 30, 190) == null);
    // Over the picture: the circle taken away, nothing else drawn.
    try expectDamage(try pointAt(&laid, 160, 80), .{ 0, 168, 48, 216 });
    try testing.expectEqual(controls.Part.picture, p.over);
    try testing.expectEqual(@as(usize, 0), roundsOf(&laid, "v", video_ground, &.{}));
    // The timeline: its thumb, 12 across, white, at the film's start.
    try testing.expectEqual(@as(usize, 0), thumbs(&laid, "v", 0xFFFFFFFF));
    try expectDamage(try pointAt(&laid, 160, 228), .{ 16, 212, 28, 224 });
    try expectDrawn(roundSized(&laid, "v", 0xFFFFFFFF, 12, 12), 16, 212, 12, 12, 6);
    // Half way: the thumb there.
    try media_mod.seek(laid.page, laid.byId("v"), 5);
    try expectDrawn(roundSized(&laid, "v", 0xFFFFFFFF, 12, 12), 154, 212, 12, 12, 6);
    // Gone from the page: nothing under the pointer.
    const gone = (try leave(&laid)).?;
    try testing.expectEqual(@as(i32, 154 * unit), gone.x);
    try testing.expectEqual(controls.Part.none, p.over);
    // The full screen and more buttons have their circles too.
    _ = try pointAt(&laid, 248, 192);
    try expectDrawn(theRound(&laid, "v", video_ground), 230, 174, 36, 36, 18);
    _ = try pointAt(&laid, 296, 192);
    try expectDrawn(theRound(&laid, "v", video_ground), 278, 174, 36, 36, 18);
}

test "the mute button opens the volume slider at its left, as Chrome 159: the pill under both, the track and the volume, the length wrapped to its last line; the thumb on the slider alone; the damage the row it moved" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style>
        \\<video id=v src=film.webm controls></video>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    try testing.expect(laid.textItem("v", "/ 0:10") != null);
    // The test's font: `0:00` 28 wide, `/ 0:10` 42: the length at 80,
    // squeezed to its last line's 28, the slider's room from 108.
    const d = (try pointAt(&laid, 200, 192)).?;
    try testing.expectEqual(controls.Part.mute, p.over);
    try testing.expect(p.over_volume);
    // From the length to the mute button's right: not more, not the
    // picture.
    try testing.expectEqual([4]i32{ 80, 168, 224, 216 }, d);
    try expectDrawn(theRound(&laid, "v", video_ground), 108, 174, 112, 36, 18);
    try expectDrawn(roundSized(&laid, "v", 0x4DFFFFFF, 52, 4), 124, 190, 52, 4, 2);
    // The volume over the track: all of it, at 1.
    var had: [4]Drawn = undefined;
    const n = @min(had.len, roundsOf(&laid, "v", 0x8AFFFFFF, &had));
    try testing.expect(for (had[0..n]) |r| {
        if (r.x == 124 and r.y == 190 and r.w == 52) break true;
    } else false);
    try testing.expect(laid.textItem("v", "/ 0:10") == null);
    const cut = laid.textItem("v", "0:10").?;
    try testing.expectEqual(@as(i32, 80 * unit), cut.x);
    // No thumb till the pointer is on the slider; then the thumb alone
    // drawn again.
    try testing.expectEqual(@as(usize, 0), thumbs(&laid, "v", 0xFFFFFFFF));
    try expectDamage(try pointAt(&laid, 150, 192), .{ 164, 186, 176, 198 });
    try testing.expectEqual(controls.Part.volume, p.over);
    try expectDrawn(roundSized(&laid, "v", 0xFFFFFFFF, 12, 12), 164, 186, 12, 12, 6);
    // Over the full screen button: closed again, the length whole.
    _ = try pointAt(&laid, 248, 192);
    try testing.expect(!p.look(320, 240).open);
    try testing.expect(laid.textItem("v", "/ 0:10") != null);
}

test "a press on the open volume slider sets the volume where the thumb's middle falls and unmutes, a drag goes on setting it; the slider stays open while the focus is in it, closed by a press elsewhere" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style>
        \\<video id=v src=film.webm controls muted></video>
    , 800, 600, true);
    defer laid.deinit();
    const node = laid.byId("v");
    const p = laid.player("v");
    _ = try pointAt(&laid, 200, 192);
    try testing.expect(p.look(320, 240).open);
    // Muted: the slider at 0, the speaker crossed out.
    try testing.expectEqual(@as(f32, 0), p.look(320, 240).volume);
    // Pressed at 140, held: 0.25, unmuted; dragged past its ends.
    _ = try laid.page.setState(node, html_api.HTMLSTATE_ACTIVE, html_api.HTMLSTATE_ACTIVE);
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.pressAt("v", 140, 192));
    try testing.expectApproxEqAbs(@as(f32, 0.25), p.volume, 1e-6);
    try testing.expect(!p.muted);
    try testing.expectApproxEqAbs(@as(f32, 0.25), laid.media.films[0].volume, 1e-6);
    _ = try laid.pressAt("v", 300, 120);
    try testing.expectEqual(@as(f32, 1), p.volume);
    _ = try laid.pressAt("v", 20, 192);
    try testing.expectEqual(@as(f32, 0), p.volume);
    _ = try laid.page.setState(node, html_api.HTMLSTATE_ACTIVE, 0);
    _ = try laid.pressAt("v", 150, 192);
    try testing.expectApproxEqAbs(@as(f32, 0.5), p.volume, 1e-6);
    // The pointer gone: the slider stays open, the focus in it.
    _ = try pointAt(&laid, 700, 500);
    try testing.expect(p.look(320, 240).open);
    // A press beside the film: the focus gone, the slider closed.
    _ = try laid.page.activate(null, 700 * unit, 500 * unit);
    _ = try pointAt(&laid, 700, 501);
    try testing.expect(!p.look(320, 240).open);
    // A press on the mute button holds it open too; one on the picture
    // closes it.
    _ = try pointAt(&laid, 200, 192);
    _ = try laid.pressAt("v", 200, 192);
    try testing.expect(p.muted);
    _ = try pointAt(&laid, 700, 500);
    try testing.expect(p.look(320, 240).open);
    _ = try laid.pressAt("v", 70, 192);
    try testing.expect(!p.look(320, 240).open);
}

test "a film without sound: its mute button does nothing, opens nothing, has no circle" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style>
        \\<video id=v src=none.webm controls></video>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    // 300 by 150, nothing had: the mute button at 156.
    try testing.expect(try pointAt(&laid, 180, 102) == null);
    try testing.expect(!p.look(300, 150).open);
    try testing.expectEqual(@as(usize, 0), roundsOf(&laid, "v", video_ground, &.{}));
    // Nor the play button with nothing to play, nor the timeline.
    try testing.expect(try pointAt(&laid, 24, 102) == null);
    try testing.expect(try pointAt(&laid, 150, 138) == null);
}

test "an audio's controls under the pointer: a circle its whole 32 at rgba(32, 33, 36, 0.06), the slider taking its room from the timeline, its thumb black with a white glow" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } audio { display: block }</style>
        \\<audio id=a src=sound.ogg controls></audio>
    , 800, 600, true);
    defer laid.deinit();
    try expectDamage(try pointAt(&laid, 26, 27), .{ 10, 11, 42, 43 });
    try expectDrawn(theRound(&laid, "a", audio_ground), 10, 11, 32, 32, 16);
    _ = try pointAt(&laid, 242, 27);
    try expectDrawn(theRound(&laid, "a", audio_ground), 158, 11, 100, 32, 16);
    try expectDrawn(roundSized(&laid, "a", 0x33000000, 52, 4), 174, 25, 52, 4, 2);
    // On the slider: its thumb at the volume's 1, and its glow, drawn
    // again with what the glow reaches.
    try expectDamage(try pointAt(&laid, 200, 27), .{ 198, 5, 242, 49 });
    try expectDrawn(roundSized(&laid, "a", 0xDE000000, 12, 12), 214, 21, 12, 12, 6);
}

test "controls hidden as their film plays keep what is under the pointer, drawing nothing till they show" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style>
        \\<video id=v src=film.webm controls></video>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 24, 192);
    try testing.expect(!p.paused);
    laid.clock.t = 2.6;
    _ = try laid.page.animate();
    try testing.expect(!p.shown);
    laid.clock.t = 4;
    _ = try laid.page.animate();
    try testing.expect(try pointAt(&laid, 296, 192) == null);
    try testing.expectEqual(controls.Part.overflow, p.over);
}

test "the list of captions has the row the pointer was last over marked, as Chrome 159 marks it (#E0E0E0), its header as it opens; the menu its first row" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style>
        \\<video id=v src=film.webm controls><track src=a.vtt kind=captions label=English></video>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 296, 192);
    try testing.expectEqual(media_mod.Menu.main, p.menu);
    // The menu 200 wide, 4 in from the right, its bottom 28 up: its
    // Captions row 44 high at 76, Playback speed and Picture in picture
    // 46 under it (since 1.64); the first marked.
    try expectDrawn(theRound(&laid, "v", 0xFFE0E0E0), 116, 76, 200, 44, 0);
    _ = try laid.pressAt("v", 200, 98);
    try testing.expectEqual(media_mod.Menu.captions, p.menu);
    // Its header and Caption settings - 48 and 49 - and two rows of 48
    // from 19: the header marked.
    try expectDrawn(theRound(&laid, "v", 0xFFE0E0E0), 116, 19, 200, 48, 0);
    try expectDamage(try pointAt(&laid, 200, 180), .{ 116, 19, 316, 212 });
    try testing.expectEqual(@as(u32, 3), p.menu_row);
    try expectDrawn(theRound(&laid, "v", 0xFFE0E0E0), 116, 164, 200, 48, 0);
    // Gone from the menu: still marked.
    try testing.expect(try pointAt(&laid, 60, 2) == null);
    try testing.expectEqual(@as(u32, 3), p.menu_row);
}

test "a press and the pointer on a film in a box scrolled: taken where the film is drawn" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block } #s { overflow: hidden; height: 300px; width: 400px }</style>
        \\<div id=s><div style="height: 400px"></div><video id=v src=film.webm controls></video><div style="height: 400px"></div></div>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.page.scrollNode(laid.byId("s"), 0, 400 * unit);
    // Drawn from the top: its play button at (24, 192).
    try expectDamage(try pointAt(&laid, 24, 192), .{ 0, 168, 48, 216 });
    try testing.expectEqual(controls.Part.play, p.over);
    _ = try laid.page.activate(laid.byId("v"), 24 * unit, 192 * unit);
    try testing.expect(!p.paused);
}
