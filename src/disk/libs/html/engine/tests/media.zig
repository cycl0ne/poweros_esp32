// SPDX-License-Identifier: MIT
//! Films and sounds in a page (html.library 1.58, row 21): a `<video>`'s
//! and an `<audio>`'s boxes as Chrome 158 sizes them - 300 by 150 for a
//! video without a film, the film's own size with one, an audio element
//! without controls not shown, 300 by 54 with them -; `:paused` and
//! `:playing`; Chrome's controls - their grey ground where a video has
//! no picture, its buttons, times and timeline where Chrome places them
//! -; what a press, a key and the page's time do to a film played
//! through a seam of the test's (`FakeMedia`), and a film that plays by
//! itself only where it is muted.

const std = @import("std");
const testing = std.testing;
const mem = std.mem;
const html_api = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const media_mod = @import("../page/media.zig");
const page_mod = @import("../page/page.zig");
const paint = @import("../page/paint.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// A test's clock.
pub const Clock = struct {
    t: f64 = 0,
    pub fn now(context: ?*anyopaque) f64 {
        const clock: *Clock = @ptrCast(@alignCast(context.?));
        return clock.t;
    }
};

/// The media seam as a test plays it: "film.webm" a film 320 by 240, ten
/// seconds long, with sound, at 25 pictures a second; "sound.ogg" a
/// sound of four seconds; anything else none to be had. A film plays at
/// the clock's time from where it was played.
pub const FakeMedia = struct {
    clock: *Clock,
    films: [4]Film = @splat(.{}),
    opened: u32 = 0,
    closed: u32 = 0,
    /// A move's picture put up a tenth of a second after it, as a
    /// player on a process of its own does: the count of the place
    /// before it answered till then.
    late: bool = false,
    /// A film's first picture put up a tenth of a second after it is
    /// opened, as a player on a process of its own does: no picture
    /// till then.
    first_late: bool = false,

    const Film = struct {
        used: bool = false,
        sound_only: bool = false,
        playing: bool = false,
        /// Where it was when it was last played, paused or moved, and the
        /// clock's time then.
        at: f64 = 0,
        since: f64 = 0,
        volume: f32 = 1,
        repeat: bool = false,
        pictures: u32 = 0,
        held: ?u32 = null,
        held_until: f64 = 0,
        /// The clock's time its first picture is up at (`first_late`).
        first_at: f64 = 0,
    };

    pub fn media(f: *FakeMedia) seam.Media {
        return .{ .context = f, .vtable = &vtable };
    }

    const vtable = seam.Media.VTable{ .open = open, .close = close, .state = state, .play = play, .seek = seek, .volume = volume, .repeat = repeat };

    fn of(context: *anyopaque) *FakeMedia {
        return @ptrCast(@alignCast(context));
    }

    fn filmOf(handle: *anyopaque) *Film {
        return @ptrCast(@alignCast(handle));
    }

    fn open(context: *anyopaque, address: []const u8, _: ?[]const u8, info: *seam.Media.Info) ?*anyopaque {
        const f = of(context);
        const sound_only = mem.eql(u8, address, "sound.ogg");
        if (!sound_only and !mem.eql(u8, address, "film.webm")) return null;
        const film = for (&f.films) |*one| {
            if (!one.used) break one;
        } else return null;
        film.* = .{ .used = true, .sound_only = sound_only, .pictures = if (sound_only or f.first_late) 0 else 1, .first_at = f.clock.t + 0.1 };
        info.* = if (sound_only)
            .{ .duration = 4, .sound = true }
        else
            .{ .width = 320 * unit, .height = 240 * unit, .duration = 10, .sound = true, .rate = 25 };
        f.opened += 1;
        return film;
    }

    fn close(context: *anyopaque, handle: *anyopaque) void {
        of(context).closed += 1;
        filmOf(handle).used = false;
    }

    fn timeOf(f: *FakeMedia, film: *const Film) f64 {
        const length: f64 = if (film.sound_only) 4 else 10;
        if (!film.playing) return film.at;
        return @min(length, film.at + (f.clock.t - film.since));
    }

    fn state(context: *anyopaque, handle: *anyopaque, out: *seam.Media.State) void {
        const f = of(context);
        const film = filmOf(handle);
        const length: f64 = if (film.sound_only) 4 else 10;
        const t = f.timeOf(film);
        if (!film.sound_only and film.pictures == 0 and f.clock.t >= film.first_at) film.pictures = 1;
        if (film.playing and t >= length) {
            film.playing = false;
            film.at = length;
        }
        out.* = .{ .time = t, .playing = film.playing, .ended = !film.playing and t >= length, .pictures = if (film.sound_only) 0 else film.pictures + @as(u32, @intFromFloat(t * 25)) };
        if (film.held) |count| {
            if (f.clock.t < film.held_until) out.pictures = count else film.held = null;
        }
    }

    fn play(context: *anyopaque, handle: *anyopaque, on: bool) void {
        const f = of(context);
        const film = filmOf(handle);
        film.at = f.timeOf(film);
        film.since = f.clock.t;
        film.playing = on;
    }

    fn seek(context: *anyopaque, handle: *anyopaque, seconds: f64) void {
        const f = of(context);
        const film = filmOf(handle);
        if (f.late) {
            var was: seam.Media.State = .{};
            state(context, handle, &was);
            film.held = was.pictures;
            film.held_until = f.clock.t + 0.1;
        }
        film.at = seconds;
        film.since = f.clock.t;
    }

    fn volume(_: *anyopaque, handle: *anyopaque, v: f32) void {
        filmOf(handle).volume = v;
    }

    fn repeat(_: *anyopaque, handle: *anyopaque, on: bool) void {
        filmOf(handle).repeat = on;
    }
};

/// A page laid out with the test's media seam and clock (`media_hover.zig`'s
/// too).
pub const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    clock: Clock = .{},
    media: FakeMedia = undefined,

    pub fn init(laid: *Laid, html: []const u8, width: u32, height: u32, with_media: bool) !void {
        return laid.initWith(html, width, height, with_media, false);
    }

    /// As `init`, a film's first picture put up after it is opened where
    /// `first_late` says.
    fn initWith(laid: *Laid, html: []const u8, width: u32, height: u32, with_media: bool, first_late: bool) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.media = .{ .clock = &laid.clock, .first_late = first_late };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .media = if (with_media) laid.media.media() else null,
            .seconds = .{ .context = &laid.clock, .now = Clock.now },
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(width, height);
    }

    pub fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        testing.expectEqual(laid.media.opened, laid.media.closed) catch unreachable;
    }

    pub fn byId(laid: *Laid, id: []const u8) *const Node {
        return tree.findId(laid.doc.public.node, id).?;
    }

    /// The element's border box, in pixels: x, y, width, height; null
    /// where it has none.
    pub fn rectOf(laid: *Laid, id: []const u8) ?[4]i32 {
        const r = laid.page.nodeBox(laid.byId(id)) orelse return null;
        return .{ @divTrunc(r.x, unit), @divTrunc(r.y, unit), @divTrunc(r.width, unit), @divTrunc(r.height, unit) };
    }

    /// A press at (`x`, `y`) pixels in the element `id`'s box.
    pub fn pressAt(laid: *Laid, id: []const u8, x: i32, y: i32) !u32 {
        const node = laid.byId(id);
        const r = laid.page.nodeBox(node).?;
        return laid.page.activate(node, r.x + x * unit, r.y + y * unit);
    }

    /// The first text item of the element `id` that says `text`.
    pub fn textItem(laid: *Laid, id: []const u8, text: []const u8) ?paint.Item {
        const node = laid.byId(id);
        for (laid.page.display.items()) |item| {
            if (item.kind == .text and item.box.node == node and mem.eql(u8, item.text, text)) return item;
        }
        return null;
    }

    pub fn count(laid: *Laid, id: []const u8, kind: paint.Kind) usize {
        const node = laid.byId(id);
        var n: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind == kind and item.box.node == node) n += 1;
        }
        return n;
    }

    pub fn player(laid: *Laid, id: []const u8) *@import("../page/media.zig").Player {
        return laid.page.media.of(laid.byId(id)).?;
    }
};

fn expectRect(laid: *Laid, id: []const u8, expected: ?[4]i32) !void {
    const got = laid.rectOf(id);
    if (expected == null and got == null) return;
    if (expected == null or got == null or !mem.eql(i32, &got.?, &expected.?)) {
        std.debug.print("#{s}: {any}, Chrome {any}\n", .{ id, got, expected });
        return error.TestExpectedEqual;
    }
}

test "media boxes as Chrome 158 sizes them: a video 300 by 150 without a film, the film's size with one, its poster's before it is played; an audio element not shown without controls, 300 by 54 with them" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video, audio { display: block }</style>
        \\<video id=v></video><video id=f src=film.webm></video><video id=n src=none.webm controls></video>
        \\<audio id=a src=sound.ogg></audio><audio id=c src=sound.ogg controls></audio><audio id=e controls></audio>
    , 800, 600, true);
    defer laid.deinit();
    try expectRect(&laid, "v", .{ 0, 0, 300, 150 });
    try expectRect(&laid, "f", .{ 0, 150, 320, 240 });
    try expectRect(&laid, "n", .{ 0, 390, 300, 150 });
    try expectRect(&laid, "a", null);
    try expectRect(&laid, "c", .{ 0, 540, 300, 54 });
    try expectRect(&laid, "e", .{ 0, 594, 300, 54 });
    // Each fetched once, as it is first laid out; the audio element that
    // is not shown too.
    try testing.expectEqual(@as(u32, 3), laid.media.opened);
    try testing.expect(laid.player("f").hasFilm());
    // The film drawn by the program (`.film`), not as a picture.
    try testing.expectEqual(@as(usize, 1), laid.count("f", .film));
    try testing.expectEqual(@as(usize, 0), laid.count("f", .picture));
}

test "media without the seam: nothing played, a video with a source still 300 by 150, its controls standing" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style>
        \\<video id=f src=film.webm controls></video>
    , 800, 600, false);
    defer laid.deinit();
    try expectRect(&laid, "f", .{ 0, 0, 300, 150 });
    try testing.expectEqual(@as(u32, 0), laid.media.opened);
    _ = try laid.pressAt("f", 24, 102);
    try testing.expect(laid.player("f").paused);
}

test "Chrome's controls on a video 300 by 150 with no picture: the grey ground (#333), the current time where Chrome puts it, no duration while there is no film; with a film the duration beside it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style>
        \\<video id=v controls></video><video id=f src=film.webm controls></video><video id=b></video>
    , 800, 600, true);
    defer laid.deinit();
    // The grey of Chrome's default poster, over the whole box.
    var grey: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box.node == laid.byId("v") and item.colour == 0xFF333333) {
            try testing.expectEqual(@as(i32, 0), item.x);
            try testing.expectEqual(@as(i32, 300 * unit), item.width);
            try testing.expectEqual(@as(i32, 150 * unit), item.height);
            grey += 1;
        }
    }
    try testing.expectEqual(@as(usize, 1), grey);
    // A video without controls draws nothing of its own.
    try testing.expectEqual(@as(usize, 0), laid.count("b", .rect));
    // Chrome 158: the current time at 48 across.
    const current = laid.textItem("v", "0:00") orelse return error.TestExpectedEqual;
    try testing.expectEqual(@as(i32, 48 * unit), current.x);
    try testing.expect(laid.textItem("v", "/ 0:00") == null);
    // With a film of ten seconds: its duration too, and no grey.
    try testing.expect(laid.textItem("f", "0:00") != null);
    try testing.expect(laid.textItem("f", "/ 0:10") != null);
    for (laid.page.display.items()) |item| {
        if (item.kind == .rect and item.box.node == laid.byId("f") and item.colour == 0xFF333333) return error.TestUnexpectedResult;
    }
}

test "a film played by a press on its play button and paused by Space: :paused and :playing as it goes, its controls hidden 2.5 seconds after it plays, the page drawn again as its time passes" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 300px; height: 150px } video:playing { width: 250px }</style>
        \\<video id=f src=film.webm controls></video>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("f");
    try testing.expect(p.paused);
    try expectRect(&laid, "f", .{ 0, 0, 300, 150 });
    // The play button: 0 to 48 across, 78 to 126 down.
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.pressAt("f", 24, 102));
    try testing.expect(!p.paused);
    try testing.expect(laid.media.films[0].playing);
    try expectRect(&laid, "f", .{ 0, 0, 250, 150 });
    try testing.expect(p.shown);
    // Its time passes: a new second drawn.
    laid.clock.t = 1.2;
    try testing.expect(try laid.page.animate() > 0);
    try testing.expect(laid.textItem("f", "0:01") != null);
    // 2.5 seconds on, the pointer not over it: its controls hidden,
    // though it has the focus the press gave it.
    laid.clock.t = 2.6;
    _ = try laid.page.animate();
    try testing.expect(!p.shown);
    // Space with the focus on it: paused, its controls shown again.
    try testing.expectEqual(html_api.HTMLACT_CHANGED, try laid.page.key(' '));
    try testing.expect(p.paused);
    try testing.expect(p.shown);
    try testing.expect(!laid.media.films[0].playing);
    try expectRect(&laid, "f", .{ 0, 0, 300, 150 });
    // The right arrow: a hundredth of its length on.
    const before = p.time;
    _ = try laid.page.key(html_api.HTMLKEY_RIGHT);
    try testing.expectApproxEqAbs(before + 0.1, p.time, 1e-6);
}

test "a playing film's pictures and time drawn again where the page has clips and rounded groups, whose ends are of no box" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { overflow: hidden; border-radius: 8px; width: 400px; height: 200px } video { display: block; width: 300px; height: 150px }</style>
        \\<div><video id=f src=film.webm controls></video></div><div style="overflow: auto">text</div>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("f");
    _ = try laid.pressAt("f", 24, 102);
    try testing.expect(!p.paused);
    // A picture on, then a new second.
    laid.clock.t = 0.05;
    try testing.expect(try laid.page.animate() > 0);
    laid.clock.t = 1.2;
    try testing.expect(try laid.page.animate() > 0);
    try testing.expect(laid.textItem("f", "0:01") != null);
}

test "a film moved while it stands: the picture of the new place, which its player puts up after the move, drawn as it comes" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 300px; height: 150px }</style>
        \\<video id=f src=film.webm controls></video>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("f");
    laid.media.late = true;
    try media_mod.seek(laid.page, laid.byId("f"), 5);
    try testing.expect(p.paused);
    // The player has not put it up yet: asked again a picture on.
    laid.clock.t = 0.04;
    try testing.expect(try laid.page.animate() > 0);
    try testing.expectEqual(page_mod.Redrawn.nothing, laid.page.redrawn);
    // Up: the film drawn again, and nothing more asked for.
    laid.clock.t = 0.12;
    try testing.expectEqual(@as(u64, 0), try laid.page.animate());
    try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
}

test "a film's first picture, which its player puts up after the film is opened, drawn as it comes - not at the page's next change" {
    var laid: Laid = undefined;
    try laid.initWith(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 300px; height: 150px }</style>
        \\<video id=f src=film.webm></video>
    , 800, 600, true, true);
    defer laid.deinit();
    try testing.expectEqual(@as(u32, 0), laid.player("f").pictures);
    // Not up yet: asked again a picture on.
    laid.clock.t = 0.04;
    try testing.expect(try laid.page.animate() > 0);
    try testing.expectEqual(page_mod.Redrawn.nothing, laid.page.redrawn);
    // Up: the film drawn, and nothing more asked for.
    laid.clock.t = 0.12;
    try testing.expectEqual(@as(u64, 0), try laid.page.animate());
    try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
}

test "a film at its end paused there, laid out again; played again from its start" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block } video:paused { outline: 1px solid red }</style>
        \\<video id=f src=film.webm controls></video>
    , 800, 600, true);
    defer laid.deinit();
    const p = laid.player("f");
    _ = try laid.pressAt("f", 24, 102);
    laid.clock.t = 11;
    _ = try laid.page.animate();
    try testing.expect(p.paused);
    try testing.expect(p.ended);
    try testing.expectEqual(page_mod.Redrawn.laid_out, laid.page.redrawn);
    _ = try laid.pressAt("f", 24, 102);
    try testing.expect(!p.paused);
    try testing.expectApproxEqAbs(@as(f64, 0), p.time, 1e-6);
}

test "a film plays by itself only where it is muted (Chrome's autoplay policy); one with preload=none is not fetched until it is played" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><video id=m src=film.webm autoplay muted></video><video id=l src=film.webm autoplay></video><video id=n src=film.webm preload=none controls></video>
    , 800, 600, true);
    defer laid.deinit();
    try testing.expect(!laid.player("m").paused);
    try testing.expectEqual(@as(f32, 0), laid.media.films[0].volume);
    try testing.expect(laid.player("l").paused);
    try testing.expect(laid.player("n").handle == null);
    try testing.expectEqual(@as(u32, 2), laid.media.opened);
}

test "a drag on the timeline - the element held (:active) since the press that began it - moves the film to where the pointer is across it, up over the picture too; a press held on the picture plays it once" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 300px; height: 150px }</style>
        \\<video id=f src=film.webm controls></video>
    , 800, 600, true);
    defer laid.deinit();
    const node = laid.byId("f");
    const p = laid.player("f");
    // Chrome 158's timeline at 300 by 150: its track 16 to 284 across,
    // the thumb's half (6) in from each end.
    _ = try laid.page.setState(node, html_api.HTMLSTATE_ACTIVE, html_api.HTMLSTATE_ACTIVE);
    _ = try laid.pressAt("f", 150, 138);
    try testing.expectApproxEqAbs(@as(f64, 5), p.time, 1e-6);
    // Dragged up over the picture: still the timeline's.
    _ = try laid.pressAt("f", 214, 60);
    try testing.expectApproxEqAbs(@as(f64, 7.5), p.time, 1e-6);
    try testing.expect(p.paused);
    _ = try laid.page.setState(node, html_api.HTMLSTATE_ACTIVE, 0);
    // A press on the picture, held and dragged: played once, not paused
    // again by the drag.
    _ = try laid.page.setState(node, html_api.HTMLSTATE_ACTIVE, html_api.HTMLSTATE_ACTIVE);
    _ = try laid.pressAt("f", 150, 60);
    try testing.expect(!p.paused);
    _ = try laid.pressAt("f", 160, 60);
    try testing.expect(!p.paused);
    try testing.expectApproxEqAbs(@as(f64, 7.5), p.time, 1e-6);
}
