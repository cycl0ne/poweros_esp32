// SPDX-License-Identifier: MIT
//! A track's own sheets - its `STYLE` blocks - attached to the video's
//! cues in the page's cascade (html.library 1.62, `page/cues.zig`,
//! css.library 1.33's `AttachCueSheets`), as Chrome 159 cascades them:
//! where a style attribute's declarations stand - over the page's rules
//! of any layer and specificity, under the page's `!important` but for
//! their own -; and each track's to its own cues alone where two are
//! shown.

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

/// A page laid out 800 by 600, its video `v` paused at 1 second.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    files: Files,

    fn init(laid: *Laid, html: []const u8, tracks: []const [2][]const u8) !void {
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
        try media_mod.setPaused(laid.page, laid.video(), true);
        try media_mod.seek(laid.page, laid.video(), 1);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
        testing.expectEqual(laid.files.opened, laid.files.closed) catch unreachable;
    }

    fn video(laid: *Laid) *const Node {
        return tree.findId(laid.doc.public.node, "v").?;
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

const lime: u32 = 0xFF00FF00;
const aqua: u32 = 0xFF00FFFF;
const yellow: u32 = 0xFFFFFF00;
const fuchsia: u32 = 0xFFFF00FF;
const white: u32 = 0xFFFFFFFF;

test "a track's STYLE rules where a style attribute's stand: the page's !important over the track's own, the track's !important over the page's layered one; the page's background where the track sets none" {
    const tracks = &[_][2][]const u8{.{ "a.vtt", "WEBVTT\n\nSTYLE\n::cue { color: lime } ::cue(b) { color: yellow }\n\nSTYLE\n::cue(i) { color: fuchsia !important }\n\n00:00.000 --> 00:05.000\nsaid <b>bold</b> <i>it</i>\n" }};
    var laid: Laid = undefined;
    try laid.init(page_head ++
        \\<style>
        \\video#v::cue { color: red; background: blue }
        \\::cue(b) { color: aqua !important }
        \\@layer l { ::cue(i) { color: red !important } }
        \\</style>
        \\<video id=v src=film.webm><track default src=a.vtt></video>
    , tracks);
    defer laid.deinit();
    try testing.expectEqual(@as(?u32, lime), laid.textColour("said "));
    try testing.expectEqual(@as(?u32, aqua), laid.textColour("bold"));
    try testing.expectEqual(@as(?u32, fuchsia), laid.textColour("it"));
    try testing.expectEqual(@as(usize, 1), laid.rects(0xFF0000FF));
    try testing.expectEqual(@as(usize, 0), laid.rects(0xCC000000));
    // Laid out again at another size: the same.
    try laid.page.layOut(640, 480);
    try testing.expectEqual(@as(?u32, lime), laid.textColour("said "));
    try testing.expectEqual(@as(?u32, aqua), laid.textColour("bold"));
}

test "two tracks shown: each one's STYLE rules style its own cues alone, one without any none" {
    const Case = struct { a: []const u8, b: []const u8, from_a: u32, from_b: u32 };
    const cases = [_]Case{
        .{ .a = "WEBVTT\n\nSTYLE\n::cue { color: lime }\n\n00:00.000 --> 00:05.000\nfrom a\n", .b = "WEBVTT\n\nSTYLE\n::cue { color: yellow }\n\n00:00.000 --> 00:05.000\nfrom b\n", .from_a = lime, .from_b = yellow },
        .{ .a = "WEBVTT\n\nSTYLE\n::cue { color: lime }\n\n00:00.000 --> 00:05.000\nfrom a\n", .b = "WEBVTT\n\n00:00.000 --> 00:05.000\nfrom b\n", .from_a = lime, .from_b = white },
        .{ .a = "WEBVTT\n\n00:00.000 --> 00:05.000\nfrom a\n", .b = "WEBVTT\n\nSTYLE\n::cue { color: yellow }\n\n00:00.000 --> 00:05.000\nfrom b\n", .from_a = white, .from_b = yellow },
    };
    for (cases) |c| {
        const tracks = &[_][2][]const u8{ .{ "a.vtt", c.a }, .{ "b.vtt", c.b } };
        var laid: Laid = undefined;
        try laid.init(page_head ++ "<video id=v src=film.webm><track default src=a.vtt><track id=b src=b.vtt></video>", tracks);
        defer laid.deinit();
        try testing.expect(try cues_mod.show(laid.page, tree.findId(laid.doc.public.node, "b").?));
        try media_mod.seek(laid.page, laid.video(), 1);
        try testing.expectEqual(@as(usize, 2), laid.page.cues.shownOf(laid.video()).len);
        try testing.expectEqual(@as(?u32, c.from_a), laid.textColour("from a"));
        try testing.expectEqual(@as(?u32, c.from_b), laid.textColour("from b"));
    }
}
