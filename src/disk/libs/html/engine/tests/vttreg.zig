// SPDX-License-Identifier: MIT
//! A video's cues and its media fragment as Chrome 158 has them
//! (html.library 1.61, `page/cues.zig`, `page/media.zig`): none shown
//! before the film is first played or moved; the rules of a track's
//! `STYLE` blocks over the page's whatever their specificity, one box for
//! both, matched against an element of no name outside the tree; a
//! `<lang>` span's
//! language its `lang`; a cue with ruby moved in steps of its first
//! line without the annotations; and an address's `#t=` - its start
//! moved to as the film is had, its end paused at.

const std = @import("std");
const testing = std.testing;
const mem = std.mem;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const media_mod = @import("../page/media.zig");
const cues_mod = @import("../page/cues.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// "film.webm" a film 320 by 180, ten seconds long; the tracks by their
/// names.
const Files = struct {
    tracks: []const [2][]const u8,
    time: f64 = 0,
    playing: bool = false,
    opened: u32 = 0,
    closed: u32 = 0,
    handle: u8 = 0,

    fn fetch(context: *anyopaque, address: []const u8, _: ?[]const u8) ?[]const u8 {
        const f: *Files = @ptrCast(@alignCast(context));
        for (f.tracks) |t| {
            if (mem.eql(u8, t[0], address)) return t[1];
        }
        return null;
    }
    fn release(_: *anyopaque, _: []const u8) void {}
    fn resolve(_: *anyopaque, _: []const u8, _: ?[]const u8, _: []u8) ?[:0]const u8 {
        return null;
    }

    fn media(f: *Files) seam.Media {
        return .{ .context = f, .vtable = &vtable };
    }
    const vtable = seam.Media.VTable{ .open = open, .close = close, .state = state, .play = play, .seek = seek, .volume = volume, .repeat = repeat };
    fn of(context: *anyopaque) *Files {
        return @ptrCast(@alignCast(context));
    }
    fn open(context: *anyopaque, address: []const u8, _: ?[]const u8, info: *seam.Media.Info) ?*anyopaque {
        const f = of(context);
        // Asked for without its fragment.
        if (!mem.eql(u8, address, "film.webm")) return null;
        info.* = .{ .width = 320 * unit, .height = 180 * unit, .duration = 10, .rate = 25 };
        f.opened += 1;
        return &f.handle;
    }
    fn close(context: *anyopaque, _: *anyopaque) void {
        of(context).closed += 1;
    }
    fn state(context: *anyopaque, _: *anyopaque, out: *seam.Media.State) void {
        const f = of(context);
        out.* = .{ .time = f.time, .playing = f.playing, .pictures = 1 };
    }
    fn play(context: *anyopaque, _: *anyopaque, on: bool) void {
        of(context).playing = on;
    }
    fn seek(context: *anyopaque, _: *anyopaque, seconds: f64) void {
        of(context).time = seconds;
    }
    fn volume(_: *anyopaque, _: *anyopaque, _: f32) void {}
    fn repeat(_: *anyopaque, _: *anyopaque, _: bool) void {}
};

/// A page laid out 800 by 600; its video `v` moved to `seek` where that
/// is given, else as the page left it.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    files: Files,

    fn init(laid: *Laid, html: []const u8, tracks: []const [2][]const u8, seek: ?f64) !void {
        laid.* = .{ .doc = undefined, .page = undefined, .files = .{ .tracks = tracks } };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .media = laid.files.media(),
            .fetch = .{ .context = &laid.files, .fetch = Files.fetch, .release = Files.release, .resolve = Files.resolve },
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
        if (seek) |t| {
            try media_mod.setPaused(laid.page, laid.video(), true);
            try media_mod.seek(laid.page, laid.video(), t);
        }
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        testing.expectEqual(laid.files.opened, laid.files.closed) catch unreachable;
    }

    fn video(laid: *Laid) *const Node {
        return tree.findId(laid.doc.public.node, "v").?;
    }

    fn player(laid: *Laid) *media_mod.Player {
        return laid.page.media.of(laid.video()).?;
    }

    fn shown(laid: *Laid) []const cues_mod.Shown {
        return laid.page.cues.shownOf(laid.video());
    }

    /// Cue `i`'s display box from the top left of the content box, in
    /// pixels: x, y, width, height.
    fn rectOf(laid: *Laid, i: usize) [4]i32 {
        const s = laid.shown()[i];
        return .{ @divTrunc(s.x, unit), @divTrunc(s.y, unit), @divTrunc(s.box.width, unit), @divTrunc(s.box.height, unit) };
    }

    fn textColour(laid: *Laid, text: []const u8) ?u32 {
        for (laid.page.display.items()) |item| {
            if (item.kind == .text and mem.eql(u8, item.text, text)) return item.colour;
        }
        return null;
    }

    /// The rectangles of a colour drawn of no element - the cues'.
    fn rects(laid: *Laid, colour: u32) usize {
        var n: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind == .rect and item.colour == colour and item.box.node == null) n += 1;
        }
        return n;
    }
};

const page_head =
    \\<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style>
;

const one_cue = "WEBVTT\n\n00:00.000 --> 00:05.000\nHello\n";

test "no cue shown on a film never played or moved, though one is active at its time; moved, even to 0, or played, its cues shown" {
    const html = page_head ++ "<video id=v src=film.webm><track default src=a.vtt></video>";
    const tracks = &[_][2][]const u8{.{ "a.vtt", one_cue }};
    {
        var laid: Laid = undefined;
        try laid.init(html, tracks, null);
        defer laid.deinit();
        try testing.expect(laid.player().poster);
        try testing.expectEqual(@as(usize, 0), laid.shown().len);
        try testing.expectEqual(@as(?u32, null), laid.textColour("Hello"));
        try media_mod.seek(laid.page, laid.video(), 0);
        try testing.expectEqual(@as(usize, 1), laid.shown().len);
    }
    {
        var laid: Laid = undefined;
        try laid.init(html, tracks, null);
        defer laid.deinit();
        try media_mod.setPaused(laid.page, laid.video(), false);
        try media_mod.setPaused(laid.page, laid.video(), true);
        try testing.expectEqual(@as(usize, 1), laid.shown().len);
    }
}

test "a track's STYLE rules: over the page's whatever their specificity, its !important over the page's; one box, its background the page's where the track sets none" {
    const tracks = &[_][2][]const u8{.{ "a.vtt", "WEBVTT\n\nSTYLE\n::cue { color: lime }\n::cue(b) { color: yellow }\n\n00:00.000 --> 00:05.000\nsaid <b>bold</b>\n" }};
    {
        var laid: Laid = undefined;
        try laid.init(page_head ++
            \\<style>
            \\video::cue { color: red; background: blue }
            \\video::cue(b) { color: red }
            \\</style>
            \\<video id=v src=film.webm><track default src=a.vtt></video>
        , tracks, 1);
        defer laid.deinit();
        try testing.expectEqual(@as(?u32, 0xFF00FF00), laid.textColour("said "));
        try testing.expectEqual(@as(?u32, 0xFFFFFF00), laid.textColour("bold"));
        // The page's background, once: no box of the track's inside.
        try testing.expectEqual(@as(usize, 1), laid.rects(0xFF0000FF));
        try testing.expectEqual(@as(usize, 0), laid.rects(0xCC000000));
    }
    {
        // The track's !important over the page's.
        const important = &[_][2][]const u8{.{ "a.vtt", "WEBVTT\n\nSTYLE\n::cue { color: lime !important }\n\n00:00.000 --> 00:05.000\nsaid <b>bold</b>\n" }};
        var laid: Laid = undefined;
        try laid.init(page_head ++
            \\<style>::cue { color: red !important }</style>
            \\<video id=v src=film.webm><track default src=a.vtt></video>
        , important, 1);
        defer laid.deinit();
        try testing.expectEqual(@as(?u32, 0xFF00FF00), laid.textColour("said "));
        try testing.expectEqual(@as(usize, 1), laid.rects(0xCC000000));
    }
}

test "a track's own rules matched against an element of no name outside the tree: video::cue and :root::cue match nothing, *, :not(video), :empty and :first-child before ::cue match" {
    const Case = struct { before: []const u8, matches: bool };
    const cases = [_]Case{
        .{ .before = ":root", .matches = false },
        .{ .before = "video", .matches = false },
        .{ .before = "*", .matches = true },
        .{ .before = ":not(video)", .matches = true },
        .{ .before = ":empty", .matches = true },
        .{ .before = ":first-child", .matches = true },
    };
    for (cases) |c| {
        var vtt_buf: [256]u8 = undefined;
        const vtt = try std.fmt.bufPrint(&vtt_buf, "WEBVTT\n\nSTYLE\n::cue(b) {{ color: lime }} {s}::cue(b) {{ color: purple }}\n\n00:00.000 --> 00:05.000\nsaid <b>bold</b>\n", .{c.before});
        const tracks = &[_][2][]const u8{.{ "a.vtt", vtt }};
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<video id=v src=film.webm><track default src=a.vtt></video>", tracks, 1);
        defer laid.deinit();
        const want: u32 = if (c.matches) 0xFF800080 else 0xFF00FF00;
        testing.expectEqual(@as(?u32, want), laid.textColour("bold")) catch |err| {
            std.debug.print("{s}::cue(b)\n", .{c.before});
            return err;
        };
    }
}

test "a <lang> span's language is its lang attribute, a voice's name its voice: ::cue([lang]) and ::cue(v[voice]) match them" {
    const tracks = &[_][2][]const u8{.{ "a.vtt", "WEBVTT\n\n00:00.000 --> 00:05.000\n<lang en>Hi</lang> <v Ann>there</v>\n" }};
    var laid: Laid = undefined;
    try laid.init(page_head ++
        \\<style>
        \\::cue([lang="en"]) { color: lime }
        \\::cue([voice="Ann"]) { color: aqua }
        \\</style>
        \\<video id=v src=film.webm><track default src=a.vtt></video>
    , tracks, 1);
    defer laid.deinit();
    try testing.expectEqual(@as(?u32, 0xFF00FF00), laid.textColour("Hi"));
    try testing.expectEqual(@as(?u32, 0xFF00FFFF), laid.textColour("there"));
}

test "a cue with ruby: its annotations as high as their font (5 pixels at 4.5), moved up in steps of its first line without them (9 pixels), as Blink measures a line box" {
    const tracks = &[_][2][]const u8{
        .{ "a.vtt", "WEBVTT\n\n00:00.000 --> 00:05.000\n<ruby>AB<rt>x</rt></ruby>CD\n" },
        .{ "b.vtt", "WEBVTT\n\n00:00.000 --> 00:05.000\n<ruby>AB<rt>x</rt></ruby>CD\nEF<ruby>GH<rt>y</rt></ruby>\n" },
    };
    {
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<video id=v src=film.webm><track default src=a.vtt></video>", tracks, 1);
        defer laid.deinit();
        try testing.expectEqual(@as(usize, 1), laid.shown().len);
        // 7 + 2 for the base, 5 for its annotation: put at 171, out of the
        // box, a step up.
        try testing.expectEqual([4]i32{ 0, 162, 320, 14 }, laid.rectOf(0));
        try testing.expectEqual(@as(i32, 5 * unit), laid.shown()[0].box.lines.?.lines[0].annotation_room);
    }
    {
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<video id=v src=film.webm><track default src=b.vtt></video>", tracks, 1);
        defer laid.deinit();
        // 28 high: three steps up from 171.
        try testing.expectEqual([4]i32{ 0, 144, 320, 28 }, laid.rectOf(0));
    }
}

test "a media fragment's time: the film moved to its start as it is had, its poster then not shown and its cues there; none at 0 or where it does not read; clamped to the film's end" {
    const tracks = &[_][2][]const u8{.{ "a.vtt", "WEBVTT\n\n00:02.000 --> 00:05.000\nlater\n" }};
    const Case = struct { address: []const u8, time: f64 };
    const cases = [_]Case{
        .{ .address = "film.webm#t=3", .time = 3 },
        .{ .address = "film.webm#t=npt:4.5", .time = 4.5 },
        .{ .address = "film.webm#t=00:00:04", .time = 4 },
        .{ .address = "film.webm#t=01:02.5", .time = 62.5 },
        .{ .address = "film.webm#xywh=1,2,3,4&t=6", .time = 6 },
        .{ .address = "film.webm#t=%33", .time = 3 },
        .{ .address = "film.webm#t=2&t=bad", .time = 2 },
        .{ .address = "film.webm#t=30", .time = 10 },
        .{ .address = "film.webm#t=0", .time = 0 },
        .{ .address = "film.webm#t=0:05", .time = 0 },
        .{ .address = "film.webm#t=4,2", .time = 0 },
        .{ .address = "film.webm#t=00:61", .time = 0 },
        .{ .address = "film.webm#t=", .time = 0 },
    };
    for (cases) |c| {
        var room: [200]u8 = undefined;
        const html = try std.fmt.bufPrint(&room, "{s}<video id=v src=\"{s}\"><track default src=a.vtt></video>", .{ page_head, c.address });
        var laid: Laid = undefined;
        try laid.init(html, tracks, null);
        defer laid.deinit();
        // 62.5 is past the film's 10 seconds.
        const want = @min(c.time, 10);
        testing.expectEqual(want, laid.player().time) catch |e| {
            std.debug.print("{s}\n", .{c.address});
            return e;
        };
        try testing.expectEqual(want == 0, laid.player().poster);
        const active = want >= 2 and want < 5;
        try testing.expectEqual(@as(usize, @intFromBool(active)), laid.shown().len);
    }
}

test "a media fragment's end: the film paused there the first time it plays to it, then played on" {
    var laid: Laid = undefined;
    try laid.init(page_head ++ "<video id=v src=\"film.webm#t=2,4\"></video>", &.{}, null);
    defer laid.deinit();
    const p = laid.player();
    try testing.expectEqual(@as(f64, 2), p.time);
    try testing.expectEqual(@as(f64, 4), p.fragment_end);
    try media_mod.setPaused(laid.page, laid.video(), false);
    laid.files.time = 3;
    _ = media_mod.tick(laid.page);
    try testing.expect(!p.paused);
    laid.files.time = 4.01;
    const t = media_mod.tick(laid.page);
    try testing.expect(p.paused);
    try testing.expect(t.relay);
    try testing.expect(!std.math.isFinite(p.fragment_end));
    // Played again, it goes on past the end.
    try media_mod.setPaused(laid.page, laid.video(), false);
    laid.files.time = 4.5;
    _ = media_mod.tick(laid.page);
    try testing.expect(!p.paused);
}

test "a media fragment's end alone (#t=,4): from 0, the poster still shown, paused at 4" {
    var laid: Laid = undefined;
    try laid.init(page_head ++ "<video id=v src=\"film.webm#t=,4\"></video>", &.{}, null);
    defer laid.deinit();
    const p = laid.player();
    try testing.expectEqual(@as(f64, 0), p.time);
    try testing.expect(p.poster);
    try testing.expectEqual(@as(f64, 4), p.fragment_end);
}
