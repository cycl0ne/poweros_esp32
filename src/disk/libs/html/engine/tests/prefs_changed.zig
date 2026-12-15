// SPDX-License-Identifier: MIT
//! The user's settings of captions read again for a page that plays
//! media (`Page.prefsChanged`, html.library 1.67's `PagePrefsChanged`):
//! the next layout asked styles the page again with them - its cues in
//! their new style, the window behind them in its new colour -, as
//! Chrome 159 restyles the captions it shows at once when its caption
//! settings change; nothing done where they are the same, nor for a
//! page with no media.

const std = @import("std");
const testing = std.testing;
const mem = std.mem;
const caption_prefs = @import("sdk").prefs.captions;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const media_mod = @import("../page/media.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// "film.webm" a film 320 by 180, ten seconds long; "a.vtt" the track.
const Files = struct {
    opened: u32 = 0,
    closed: u32 = 0,
    handle: u8 = 0,

    const track =
        \\WEBVTT
        \\
        \\00:00.000 --> 00:05.000
        \\said it
        \\
    ;

    fn fetch(_: *anyopaque, address: []const u8, _: ?[]const u8) ?[]const u8 {
        return if (mem.eql(u8, address, "a.vtt")) track else null;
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
    fn state(_: *anyopaque, _: *anyopaque, out: *seam.Media.State) void {
        out.* = .{ .time = 1, .playing = true, .pictures = 1 };
    }
    fn play(_: *anyopaque, _: *anyopaque, _: bool) void {}
    fn seek(_: *anyopaque, _: *anyopaque, _: f64) void {}
    fn volume(_: *anyopaque, _: *anyopaque, _: f32) void {}
    fn repeat(_: *anyopaque, _: *anyopaque, _: bool) void {}
};

/// A page with a video showing a cue at 1 second, laid out 800 by 600:
/// with media and the settings `settings`, or without media.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    files: Files = .{},

    fn init(laid: *Laid, settings: ?caption_prefs.Settings, with_media: bool) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        const text = "<!DOCTYPE html><style>body { margin: 0 } video { display: block }</style><video id=v src=film.webm><track default src=a.vtt></video>";
        laid.doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .media = if (with_media) laid.files.media() else null,
            .fetch = .{ .context = &laid.files, .fetch = Files.fetch, .release = Files.release, .resolve = Files.resolve },
            .captions = settings,
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
        if (with_media) {
            try media_mod.setPaused(laid.page, laid.video(), true);
            try media_mod.seek(laid.page, laid.video(), 1);
            try laid.page.layOutAsked(800, 600);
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

    /// The colour the cue's text is drawn in: its last item, after its
    /// shadows; null where none is drawn.
    fn textColour(laid: *Laid) ?u32 {
        var colour: ?u32 = null;
        for (laid.page.display.items()) |item| {
            if (item.kind == .text and mem.eql(u8, item.text, "said it")) colour = item.colour;
        }
        return colour;
    }

    /// The size of the cue's text, in pixels.
    fn textSize(laid: *Laid) ?f32 {
        for (laid.page.display.items()) |item| {
            if (item.kind == .text and mem.eql(u8, item.text, "said it")) return item.box.style.font.size;
        }
        return null;
    }

    /// How many rectangles of a colour of no element - the cues' - are
    /// drawn.
    fn rects(laid: *Laid, colour: u32) usize {
        var n: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind == .rect and item.colour == colour and item.box.node == null) n += 1;
        }
        return n;
    }
};

test "the user's settings of captions read again: the next layout asked styles the cues in them, the window behind them in its colour (1.67)" {
    var laid: Laid = undefined;
    try laid.init(null, true);
    defer laid.deinit();
    // Chrome's own: white on black at 80%, 5% of 180 pixels.
    try testing.expectEqual(@as(?u32, 0xFFFFFFFF), laid.textColour());
    try testing.expectApproxEqAbs(@as(f32, 9), laid.textSize().?, 0.01);
    try testing.expectEqual(@as(usize, 1), laid.rects(0xCC000000));

    // Yellow at twice the size, on red, in a blue window at a quarter.
    const yellow: caption_prefs.Settings = .{ .size = 200, .text = 0xFFFF00, .background = 0xFF0000, .window = 0x0000FF, .window_opacity = 25 };
    try testing.expect(laid.page.prefsChanged(yellow));
    // Asked again before the layout: nothing new.
    try testing.expect(!laid.page.prefsChanged(yellow));
    // As laid out till the next layout asked - the page at the same
    // size, nothing stale -, then in the new settings.
    try testing.expectEqual(@as(?u32, 0xFFFFFFFF), laid.textColour());
    try laid.page.layOutAsked(800, 600);
    try testing.expectEqual(@as(?u32, 0xFFFFFF00), laid.textColour());
    try testing.expectApproxEqAbs(@as(f32, 18), laid.textSize().?, 0.01);
    try testing.expectEqual(@as(usize, 1), laid.rects(0xFFFF0000));
    try testing.expectEqual(@as(usize, 0), laid.rects(0xCC000000));
    try testing.expectEqual(@as(usize, 1), laid.rects(0x400000FF));

    // The same again: nothing changed.
    try testing.expect(!laid.page.prefsChanged(yellow));
    // Gone - the file taken away -: the page's own again.
    try testing.expect(laid.page.prefsChanged(null));
    try laid.page.layOutAsked(800, 600);
    try testing.expectEqual(@as(?u32, 0xFFFFFFFF), laid.textColour());
    try testing.expectEqual(@as(usize, 1), laid.rects(0xCC000000));
    try testing.expectEqual(@as(usize, 0), laid.rects(0x400000FF));

    // Changed twice before a layout: the last taken; back to what the
    // page has, nothing to do.
    try testing.expect(laid.page.prefsChanged(yellow));
    try testing.expect(laid.page.prefsChanged(null));
    try laid.page.layOutAsked(800, 600);
    try testing.expectEqual(@as(?u32, 0xFFFFFFFF), laid.textColour());
}

test "settings read again for a page made with them: the new ones over the old (1.67)" {
    var laid: Laid = undefined;
    try laid.init(.{ .text = 0x00FF00 }, true);
    defer laid.deinit();
    try testing.expectEqual(@as(?u32, 0xFF00FF00), laid.textColour());
    try testing.expect(!laid.page.prefsChanged(.{ .text = 0x00FF00 }));
    var family: caption_prefs.Settings = .{ .text = 0x00FFFF, .text_opacity = 50 };
    @memcpy(family.font[0..9], "monospace");
    try testing.expect(laid.page.prefsChanged(family));
    try laid.page.layOutAsked(800, 600);
    try testing.expectEqual(@as(?u32, 0x8000FFFF), laid.textColour());
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and mem.eql(u8, item.text, "said it")) try testing.expectEqualStrings("monospace", mem.span(item.box.style.font.families[0].name));
    }
}

test "a page with no media has no settings of captions to read again (1.67)" {
    var laid: Laid = undefined;
    try laid.init(null, false);
    defer laid.deinit();
    try testing.expect(!laid.page.prefsChanged(.{ .text = 0xFFFF00 }));
    try testing.expect(!laid.page.captions_changed);
}
