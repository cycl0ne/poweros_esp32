// SPDX-License-Identifier: MIT
//! A video's text track shown over it (html.library 1.58, row 21,
//! `page/cues.zig`): the cues active at its time laid out as Chrome 158
//! lays them out - at the bottom of its content box, the second above
//! the first, lifted over its controls where they show, at a line or a
//! percentage they name -, styled by the page's `::cue` and `::cue()`
//! rules and by the track's own `STYLE` blocks, `:future` grey; its
//! `<track default>` shown, an `<audio>`'s none.

const std = @import("std");
const testing = std.testing;
const mem = std.mem;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const paint = @import("../page/paint.zig");
const media_mod = @import("../page/media.zig");
const cues_mod = @import("../page/cues.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// The files a test's page names: "film.webm" a film 320 by 180, ten
/// seconds long; the tracks by their names.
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

/// A page laid out 800 by 600, its first video paused at `time`.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    files: Files,

    fn init(laid: *Laid, html: []const u8, tracks: []const [2][]const u8, time: f64) !void {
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
        if (laid.video()) |v| {
            try media_mod.setPaused(laid.page, v, true);
            try media_mod.seek(laid.page, v, time);
        }
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        testing.expectEqual(laid.files.opened, laid.files.closed) catch unreachable;
    }

    fn video(laid: *Laid) ?*const Node {
        return tree.findId(laid.doc.public.node, "v");
    }

    fn shown(laid: *Laid) []const cues_mod.Shown {
        return laid.page.cues.shownOf(laid.video().?);
    }

    /// Cue `i`'s display box from the top left of the content box, in
    /// pixels: x, y, width, height.
    fn rectOf(laid: *Laid, i: usize) [4]i32 {
        const s = laid.shown()[i];
        return .{ @divTrunc(s.x, unit), @divTrunc(s.y, unit), @divTrunc(s.box.width, unit), @divTrunc(s.box.height, unit) };
    }

    /// The colour of the text item that says `text`.
    fn textColour(laid: *Laid, text: []const u8) ?u32 {
        for (laid.page.display.items()) |item| {
            if (item.kind == .text and mem.eql(u8, item.text, text)) return item.colour;
        }
        return null;
    }

    /// The rectangles of a colour drawn in the video's content box.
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

test "a video's default track: its cue active at the bottom of the content box, as wide as it, its text centred on rgba(0,0,0,0.8); the next change of what is shown its end" {
    var laid: Laid = undefined;
    try laid.init(page_head ++ "<video id=v src=film.webm><track default src=a.vtt></video>", &.{.{ "a.vtt", one_cue }}, 1);
    defer laid.deinit();
    try testing.expectEqual(@as(usize, 1), laid.shown().len);
    // 9 pixels: 5% of 180.
    try testing.expectEqual([4]i32{ 0, 171, 320, 9 }, laid.rectOf(0));
    try testing.expectEqual(@as(?u32, 0xFFFFFFFF), laid.textColour("Hello"));
    try testing.expectEqual(@as(usize, 1), laid.rects(0xCC000000));
    try testing.expectEqual(@as(f64, 5), laid.page.media.of(laid.video().?).?.cue_due);
}

test "cues: none before a cue's start or from its end; none without a track marked default; none for an audio element" {
    const html = page_head ++ "<video id=v src=film.webm><track default src=a.vtt></video>";
    const tracks = &[_][2][]const u8{.{ "a.vtt", "WEBVTT\n\n00:01.000 --> 00:02.000\nHello\n" }};
    for ([_]f64{ 0.5, 2 }) |t| {
        var laid: Laid = undefined;
        try laid.init(html, tracks, t);
        defer laid.deinit();
        try testing.expectEqual(@as(usize, 0), laid.shown().len);
        try testing.expectEqual(@as(?u32, null), laid.textColour("Hello"));
    }
    {
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<video id=v src=film.webm><track src=a.vtt></video>", tracks, 1.5);
        defer laid.deinit();
        try testing.expectEqual(@as(usize, 0), laid.shown().len);
    }
    {
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<audio id=v src=film.webm controls><track default src=a.vtt></audio>", tracks, 1.5);
        defer laid.deinit();
        try testing.expectEqual(@as(?u32, null), laid.textColour("Hello"));
    }
}

test "two cues active: the one that started first, or ends last, at the bottom, the other a line above it; lifted above the controls (72 pixels) where they show" {
    const tracks = &[_][2][]const u8{.{ "a.vtt", "WEBVTT\n\n00:00.000 --> 00:03.000\nsecond\n\n00:00.000 --> 00:05.000\nfirst\n" }};
    {
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<video id=v src=film.webm><track default src=a.vtt></video>", tracks, 1);
        defer laid.deinit();
        try testing.expectEqual(@as(usize, 2), laid.shown().len);
        try testing.expectEqual([4]i32{ 0, 171, 320, 9 }, laid.rectOf(0));
        try testing.expectEqual([4]i32{ 0, 162, 320, 9 }, laid.rectOf(1));
    }
    {
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<video id=v src=film.webm controls><track default src=a.vtt></video>", tracks, 1);
        defer laid.deinit();
        try testing.expect(laid.page.media.of(laid.video().?).?.controlsShown());
        try testing.expectEqual([4]i32{ 0, 180 - 72 - 9, 320, 9 }, laid.rectOf(0));
        try testing.expectEqual([4]i32{ 0, 180 - 72 - 18, 320, 9 }, laid.rectOf(1));
    }
}

test "cue settings: line:0 at the top, line:1 a line below it, line:50% (not snapped) from the middle; position and size" {
    const tracks = &[_][2][]const u8{.{ "a.vtt", "WEBVTT\n\n00:00.000 --> 00:05.000 line:0\ntop\n\n00:00.000 --> 00:05.000 line:1\nnext\n\n00:00.000 --> 00:05.000 line:50% position:25% size:30% align:start\nmid\n" }};
    var laid: Laid = undefined;
    try laid.init(page_head ++ "<video id=v src=film.webm><track default src=a.vtt></video>", tracks, 1);
    defer laid.deinit();
    try testing.expectEqual(@as(usize, 3), laid.shown().len);
    try testing.expectEqual([4]i32{ 0, 0, 320, 9 }, laid.rectOf(0));
    try testing.expectEqual([4]i32{ 0, 9, 320, 9 }, laid.rectOf(1));
    // 25% of 320 from the left, 30% of it wide; its top at 50% of 180.
    try testing.expectEqual([4]i32{ 80, 90, 96, 9 }, laid.rectOf(2));
}

test "cue styles: the page's ::cue and ::cue() rules - by tag, class, voice and id -, the track's STYLE blocks over them, an element after a timestamp still to come grey (::cue(:future))" {
    const tracks = &[_][2][]const u8{
        .{ "a.vtt", "WEBVTT\n\nSTYLE\n::cue(.own) { color: yellow }\n\nc1\n00:00.000 --> 00:05.000\nplain <b>bold</b> <c.x>classed</c> <c.own>own</c> <v Ann>said</v> <00:02.000><c>later</c>\n" },
    };
    var laid: Laid = undefined;
    try laid.init(page_head ++
        \\<style>
        \\::cue { color: lime }
        \\::cue(b) { color: red }
        \\::cue(.x) { color: blue }
        \\::cue(.own) { color: green }
        \\::cue(v[voice="Ann"]) { color: aqua }
        \\</style>
        \\<video id=v src=film.webm><track default src=a.vtt></video>
    , tracks, 1);
    defer laid.deinit();
    try testing.expectEqual(@as(?u32, 0xFF00FF00), laid.textColour("plain "));
    try testing.expectEqual(@as(?u32, 0xFFFF0000), laid.textColour("bold"));
    try testing.expectEqual(@as(?u32, 0xFF0000FF), laid.textColour("classed"));
    try testing.expectEqual(@as(?u32, 0xFFFFFF00), laid.textColour("own"));
    try testing.expectEqual(@as(?u32, 0xFF00FFFF), laid.textColour("said"));
    try testing.expectEqual(@as(?u32, 0xFF808080), laid.textColour("later"));
    // At 2 seconds the timestamp is passed: no longer grey. The next
    // change at 1 second was the timestamp's.
    try media_mod.seek(laid.page, laid.video().?, 2.5);
    try testing.expectEqual(@as(?u32, 0xFF00FF00), laid.textColour("later"));
}

test "cues: a track shown by a program beside the default one, its cues a line above; its default line counted from the tracks shown before it" {
    const tracks = &[_][2][]const u8{
        .{ "a.vtt", "WEBVTT\n\n00:00.000 --> 00:05.000\nfrom a\n" },
        .{ "b.vtt", "WEBVTT\n\n00:00.000 --> 00:05.000\nfrom b\n" },
    };
    var laid: Laid = undefined;
    try laid.init(page_head ++ "<video id=v src=film.webm><track default src=a.vtt><track id=b src=b.vtt></video>", tracks, 1);
    defer laid.deinit();
    try testing.expectEqual(@as(usize, 1), laid.shown().len);
    try testing.expect(try cues_mod.show(laid.page, tree.findId(laid.doc.public.node, "b").?));
    try media_mod.seek(laid.page, laid.video().?, 1);
    try testing.expectEqual(@as(usize, 2), laid.shown().len);
    try testing.expectEqual([4]i32{ 0, 171, 320, 9 }, laid.rectOf(0));
    try testing.expectEqual([4]i32{ 0, 162, 320, 9 }, laid.rectOf(1));
    try testing.expectEqual(@as(?f64, 0), try cues_mod.firstActive(laid.page, laid.video().?));
}

test "vertical cues: laid out down their lines, as high as the content box; vertical:lr at its right, vertical:rl at its left, a second one beside the first" {
    const tracks = &[_][2][]const u8{
        .{ "lr.vtt", "WEBVTT\n\n00:00.000 --> 00:05.000 vertical:lr\none\n\n00:00.000 --> 00:04.000 vertical:lr\ntwo\n" },
        .{ "rl.vtt", "WEBVTT\n\n00:00.000 --> 00:05.000 vertical:rl\none\n\n00:00.000 --> 00:04.000 vertical:rl size:50% position:25%\ntwo\n" },
    };
    {
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<video id=v src=film.webm><track default src=lr.vtt></video>", tracks, 1);
        defer laid.deinit();
        try testing.expectEqual(@as(usize, 2), laid.shown().len);
        try testing.expectEqual([4]i32{ 311, 0, 9, 180 }, laid.rectOf(0));
        try testing.expectEqual([4]i32{ 302, 0, 9, 180 }, laid.rectOf(1));
        try testing.expectEqual(@as(?u32, 0xFFFFFFFF), laid.textColour("one"));
    }
    {
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<video id=v src=film.webm><track default src=rl.vtt></video>", tracks, 1);
        defer laid.deinit();
        try testing.expectEqual(@as(usize, 2), laid.shown().len);
        try testing.expectEqual([4]i32{ 0, 0, 9, 180 }, laid.rectOf(0));
        // Half as high, from a quarter down; beside the first.
        try testing.expectEqual([4]i32{ 9, 0, 9, 90 }, laid.rectOf(1));
    }
}
