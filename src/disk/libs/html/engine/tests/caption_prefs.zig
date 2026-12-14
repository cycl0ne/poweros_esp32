// SPDX-License-Identifier: MIT
//! The user's settings of captions (html.library 1.66, `Options.captions`,
//! `page/cues.zig`'s `captionSheet`) over the page's `::cue` rules, as
//! Chrome 159's caption settings are: its size, family, colours and edge
//! on the cue's root, `!important`, over the page's `::cue` rules - their
//! `!important` too -, under its `::cue()` rules of what is in the cue;
//! what they leave out as the page has it; the window colour behind the
//! whole of a cue.

const std = @import("std");
const testing = std.testing;
const mem = std.mem;
const css = @import("sdk").css;
const caption_prefs = @import("sdk").prefs.captions;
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

/// "film.webm" a film 320 by 180, ten seconds long; "a.vtt" the track.
const Files = struct {
    track: []const u8,
    opened: u32 = 0,
    closed: u32 = 0,
    handle: u8 = 0,

    fn fetch(context: *anyopaque, address: []const u8, _: ?[]const u8) ?[]const u8 {
        const f: *Files = @ptrCast(@alignCast(context));
        return if (mem.eql(u8, address, "a.vtt")) f.track else null;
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
        out.* = .{ .time = 1, .playing = false, .pictures = 1 };
    }
    fn play(_: *anyopaque, _: *anyopaque, _: bool) void {}
    fn seek(_: *anyopaque, _: *anyopaque, _: f64) void {}
    fn volume(_: *anyopaque, _: *anyopaque, _: f32) void {}
    fn repeat(_: *anyopaque, _: *anyopaque, _: bool) void {}
};

const track =
    \\WEBVTT
    \\
    \\00:00.000 --> 00:05.000
    \\said <i>it</i>
    \\
;

/// A page laid out 800 by 600 with the settings, its video `v` 320 by
/// 180 at 1 second: its cues 9 pixels (5% of 180) where nothing changes
/// them.
const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    files: Files,

    fn init(laid: *Laid, sheet: []const u8, settings: ?caption_prefs.Settings) !void {
        laid.* = .{ .doc = undefined, .page = undefined, .files = .{ .track = track } };
        var html: [1024]u8 = undefined;
        const text = try std.fmt.bufPrint(&html, "<!DOCTYPE html><style>body {{ margin: 0 }} video {{ display: block }} {s}</style><video id=v src=film.webm><track default src=a.vtt></video>", .{sheet});
        laid.doc = (try parse.parse(memory_mod.test_memory, text, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .media = laid.files.media(),
            .fetch = .{ .context = &laid.files, .fetch = Files.fetch, .release = Files.release, .resolve = Files.resolve },
            .captions = settings,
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

    /// The style a text of a cue is drawn in.
    fn textStyle(laid: *Laid, text: []const u8) ?*const css.Style {
        for (laid.page.display.items()) |item| {
            if (item.kind == .text and mem.eql(u8, item.text, text)) return item.box.style;
        }
        return null;
    }

    /// The colour a text of a cue is drawn in: its last item, after its
    /// shadows.
    fn textColour(laid: *Laid, text: []const u8) ?u32 {
        var colour: ?u32 = null;
        for (laid.page.display.items()) |item| {
            if (item.kind == .text and mem.eql(u8, item.text, text)) colour = item.colour;
        }
        return colour;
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

const page_sheet = "video::cue { color: lime !important; background: blue !important; font-size: 20px !important; font-family: serif !important; text-shadow: 1px 1px red !important } ::cue(i) { color: aqua }";

test "the user's settings over the page's ::cue rules, their !important too; under its ::cue() rules" {
    var settings: caption_prefs.Settings = .{ .size = 150, .text = 0xFFFF00, .background = 0xFF0000, .background_opacity = 50, .edge = .uniform };
    @memcpy(settings.font[0..15], "Liberation Mono");
    var laid: Laid = undefined;
    try laid.init(page_sheet, settings);
    defer laid.deinit();
    try testing.expectEqual(@as(?u32, 0xFFFFFF00), laid.textColour("said "));
    // `::cue(i)` over the root's colour, which it would inherit.
    try testing.expectEqual(@as(?u32, 0xFF00FFFF), laid.textColour("it"));
    // The background red at half, the page's blue not drawn.
    try testing.expectEqual(@as(usize, 1), laid.rects(0x80FF0000));
    try testing.expectEqual(@as(usize, 0), laid.rects(0xFF0000FF));
    const st = laid.textStyle("said ").?;
    // 150% of the display box's 9 pixels, not of the page's 20.
    try testing.expectApproxEqAbs(@as(f32, 13.5), st.font.size, 0.01);
    try testing.expectEqualStrings("Liberation Mono", mem.span(st.font.families[0].name));
    // Chrome's uniform edge: a pixel of black to each side.
    try testing.expectEqual(@as(u32, 4), st.effects.text_shadow_count);
    const shadows = st.effects.text_shadows.?[0..4];
    try testing.expectEqual(@as(f32, -1), shadows[0].x);
    try testing.expectEqual(@as(f32, 1), shadows[3].y);
    try testing.expectEqual(@as(u32, 0xFF000000), shadows[1].colour.argb);
    // What is in the cue inherits the size and family.
    try testing.expectApproxEqAbs(@as(f32, 13.5), laid.textStyle("it").?.font.size, 0.01);
}

test "settings that leave a value out leave the page's: an opacity alone nothing, SIZE the page's own" {
    var laid: Laid = undefined;
    try laid.init(page_sheet, .{ .text_opacity = 10, .background_opacity = 0 });
    defer laid.deinit();
    try testing.expectEqual(@as(?u32, 0xFF00FF00), laid.textColour("said "));
    try testing.expectEqual(@as(usize, 1), laid.rects(0xFF0000FF));
    const st = laid.textStyle("said ").?;
    try testing.expectApproxEqAbs(@as(f32, 20), st.font.size, 0.01);
    try testing.expectEqual(@as(u32, 1), st.effects.text_shadow_count);
}

test "no settings: the cues as before, Chrome's background; a window colour behind the whole cue" {
    {
        var laid: Laid = undefined;
        try laid.init("", null);
        defer laid.deinit();
        try testing.expectEqual(@as(?u32, 0xFFFFFFFF), laid.textColour("said "));
        try testing.expectEqual(@as(usize, 1), laid.rects(0xCC000000));
        try testing.expectApproxEqAbs(@as(f32, 9), laid.textStyle("said ").?.font.size, 0.01);
    }
    {
        // Opaque text at a tenth, on nothing, in a blue window at 25%.
        var laid: Laid = undefined;
        try laid.init("", .{ .text = 0xFFFFFF, .text_opacity = 10, .background = 0x000000, .background_opacity = 0, .window = 0x0000FF, .window_opacity = 25 });
        defer laid.deinit();
        try testing.expectEqual(@as(?u32, 0x1AFFFFFF), laid.textColour("said "));
        try testing.expectEqual(@as(usize, 0), laid.rects(0xCC000000));
        try testing.expectEqual(@as(usize, 1), laid.rects(0x400000FF));
        // The window is the display box's, as wide as the cue's size.
        for (laid.page.display.items()) |item| {
            if (item.kind == .rect and item.colour == 0x400000FF) {
                try testing.expectEqual(@as(i32, 320 * unit), item.width);
            }
        }
    }
}

test "the sheet the settings make: Chrome's declarations, each !important; nothing set, an empty rule" {
    var text: [cues_mod.caption_sheet_most]u8 = undefined;
    try testing.expectEqualStrings("::cue { }", cues_mod.captionSheet(&.{}, &text));
    // A family's words as written, a generic keyword the generic family.
    var words: caption_prefs.Settings = .{};
    @memcpy(words.font[0..15], "Liberation Mono");
    try testing.expectEqualStrings("::cue { font-family: Liberation Mono !important; }", cues_mod.captionSheet(&words, &text));
    @memcpy(words.font[0..15], "monospace\x00\x00\x00\x00\x00\x00");
    try testing.expectEqualStrings("::cue { font-family: monospace !important; }", cues_mod.captionSheet(&words, &text));
    @memcpy(words.font[0..15], "3D Sans\x00\x00\x00\x00\x00\x00\x00\x00");
    try testing.expectEqualStrings("::cue { font-family: \"3D Sans\" !important; }", cues_mod.captionSheet(&words, &text));
    var settings: caption_prefs.Settings = .{ .size = 50, .text = 0x00FFFF, .text_opacity = 50, .edge = .raised };
    @memcpy(settings.font[0..6], "A \"b\"\\");
    try testing.expectEqualStrings(
        "::cue { font-size: 50% !important; font-family: \"A \\\"b\\\"\\\\\" !important; color: rgba(0, 255, 255, 50%) !important; text-shadow: -2px -2px 4px rgba(0, 0, 0, 0.5) !important; }",
        cues_mod.captionSheet(&settings, &text),
    );
    // The longest settings fit.
    var most: caption_prefs.Settings = .{ .size = 400, .text = 0xFFFFFF, .background = 0xFFFFFF, .window = 0xFFFFFF, .edge = .uniform };
    @memset(most.font[0..caption_prefs.font_len], '"');
    try testing.expect(std.mem.endsWith(u8, cues_mod.captionSheet(&most, &text), "}"));
}
