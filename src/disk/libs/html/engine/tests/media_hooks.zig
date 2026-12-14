// SPDX-License-Identifier: MIT
//! What a film's controls ask of the program (html.library 1.65), as
//! Chrome 159 has it in English, measured headless on a 640 by 360 film
//! fetched over HTTP: the menu's Download row - between Fullscreen and
//! Mute, 46 high, offered for a film not had from a file where the
//! program saves films - and the name Chrome suggests; Picture in
//! picture handed to the program, the element then Chrome's
//! interstitial - "Playing in picture-in-picture" 16 in and 8 down at
//! 14px, 24px from 741 wide, 40px from 1441 -, the row "Exit
//! picture-in-picture"; left by that row, by the program - the film
//! paused -, and as the page goes; the list of captions' Caption
//! settings handed to the program.

const std = @import("std");
const testing = std.testing;
const mem = std.mem;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const controls = @import("../page/controls.zig");
const media_mod = @import("../page/media.zig");
const page_mod = @import("../page/page.zig");
const paint = @import("../page/paint.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const media_tests = @import("media.zig");

const unit = seam.unit;
const Node = tree.Node;
const Laid = media_tests.Laid;

/// What the program's hooks were told.
const Program = struct {
    /// Answered to picture in picture's opening.
    opens: bool = true,
    pip_calls: u32 = 0,
    pip_node: ?*const Node = null,
    pip_open: bool = false,
    downloads: u32 = 0,
    address: [256]u8 = undefined,
    address_len: usize = 0,
    name: [256]u8 = undefined,
    name_len: usize = 0,
    settings: u32 = 0,
    /// Where the page is, for its addresses: a file on the disk where
    /// it is empty.
    at: []const u8 = "http://example.com/pages/",

    fn hooks(p: *Program, pip: bool, download: bool, captions: bool) seam.MediaHooks {
        return .{
            .context = p,
            .picture = if (pip) picture else null,
            .download = if (download) save else null,
            .captions = if (captions) settingsOpened else null,
        };
    }

    fn of(context: *anyopaque) *Program {
        return @ptrCast(@alignCast(context));
    }

    fn picture(context: *anyopaque, node: *const Node, open: bool) bool {
        const p = of(context);
        p.pip_calls += 1;
        p.pip_node = node;
        p.pip_open = open;
        return if (open) p.opens else true;
    }

    fn save(context: *anyopaque, address: [:0]const u8, name: [:0]const u8) void {
        const p = of(context);
        p.downloads += 1;
        p.address_len = @min(address.len, p.address.len);
        @memcpy(p.address[0..p.address_len], address[0..p.address_len]);
        p.name_len = @min(name.len, p.name.len);
        @memcpy(p.name[0..p.name_len], name[0..p.name_len]);
    }

    fn settingsOpened(context: *anyopaque) void {
        of(context).settings += 1;
    }

    fn fetch(_: *anyopaque, _: []const u8, _: ?[]const u8) ?[]const u8 {
        return null;
    }

    fn release(_: *anyopaque, _: []const u8) void {}

    /// An address read against the page's: as it is where it names its
    /// scheme, else after the page's drawer - on the web, or on the
    /// disk (`Work:pages/`).
    fn resolve(context: *anyopaque, address: []const u8, _: ?[]const u8, into: []u8) ?[:0]const u8 {
        const p = of(context);
        const head = if (mem.indexOf(u8, address, "://") != null or mem.startsWith(u8, address, "data:")) "" else if (p.at.len > 0) p.at else "Work:pages/";
        if (head.len + address.len + 1 > into.len) return null;
        @memcpy(into[0..head.len], head);
        @memcpy(into[head.len..][0..address.len], address);
        into[head.len + address.len] = 0;
        return into[0 .. head.len + address.len :0];
    }
};

/// A page laid out as `Laid` lays one out, with the program's hooks and
/// a fetcher that reads its addresses against `program.at`.
fn layOut(laid: *Laid, program: *Program, html: []const u8, width: u32, hooks: seam.MediaHooks) !void {
    laid.* = .{ .doc = undefined, .page = undefined };
    laid.media = .{ .clock = &laid.clock };
    laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    errdefer laid.doc.destroy();
    laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
        .styler = laid.styler.styler(),
        .fonts = laid.fixed.fonts(),
        .unicode_base = unicode_tests.base(),
        .media = laid.media.media(),
        .media_hooks = hooks,
        .fetch = .{ .context = program, .fetch = Program.fetch, .release = Program.release, .resolve = Program.resolve },
        .seconds = .{ .context = &laid.clock, .now = media_tests.Clock.now },
    });
    errdefer laid.page.destroy();
    try laid.page.layOut(width, 600);
}

fn openOf(laid: *Laid, id: []const u8) ?media_mod.Open {
    const r = laid.rectOf(id).?;
    return media_mod.openOf(laid.player(id), @floatFromInt(r[2]), @floatFromInt(r[3]));
}

const film_page =
    \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 640px; height: 360px }</style>
    \\<video id=v src=film.webm controls><track src=a.vtt kind=captions label=English></video>
;

test "Download: between Fullscreen and Mute, 46 high, the menu's first row marked, for a film fetched over HTTP where the program saves films" {
    var program: Program = .{};
    var laid: Laid = undefined;
    try layOut(&laid, &program, film_page, 800, program.hooks(true, true, true));
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 616, 312);
    // Chrome: [436, 150, 200, 182], Download at 150 marked, Captions at
    // 196, Playback speed at 240, Picture in picture at 286.
    const open = openOf(&laid, "v").?;
    try testing.expectEqual(@as(f32, 150), open.menu.y);
    try testing.expectEqual(@as(f32, 182), open.menu.height);
    try testing.expectEqualSlices(controls.MenuRow, &.{ .download, .captions, .speed, .picture }, open.rows.main[0..open.rows.count]);
    try testing.expectEqual(@as(f32, 46), open.rows.height(0));
    try testing.expectEqual(@as(u32, 0), p.menu_row);
    try testing.expect(laid.textItem("v", "Download") != null);
    // Pressed: the program given its address and Chrome's name, the menu
    // closed.
    _ = try laid.pressAt("v", 500, 173);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
    try testing.expectEqual(@as(u32, 1), program.downloads);
    try testing.expectEqualStrings("http://example.com/pages/film.webm", program.address[0..program.address_len]);
    try testing.expectEqualStrings("film.webm", program.name[0..program.name_len]);
}

test "Download not offered: without the program's hook, for a film from a file, nor where controlslist says nodownload" {
    const cases = [_]struct { html: []const u8, at: []const u8, hooked: bool }{
        .{ .html = film_page, .at = "http://example.com/pages/", .hooked = false },
        .{ .html = film_page, .at = "", .hooked = true },
        .{ .html =
        \\<!DOCTYPE html><style>body { margin: 0 } video { display: block; width: 640px; height: 360px }</style>
        \\<video id=v src=film.webm controls controlslist=nodownload></video>
        , .at = "http://example.com/pages/", .hooked = true },
    };
    for (cases) |c| {
        var program: Program = .{ .at = c.at };
        var laid: Laid = undefined;
        try layOut(&laid, &program, c.html, 800, program.hooks(true, c.hooked, true));
        defer laid.deinit();
        _ = try laid.pressAt("v", 616, 312);
        const open = openOf(&laid, "v").?;
        for (open.rows.main[0..open.rows.count]) |row| try testing.expect(row != .download);
    }
}

test "the name Chrome 159 suggests for a download" {
    var room: [256]u8 = undefined;
    try testing.expectEqualStrings("film.webm", media_mod.suggestedName("http://127.0.0.1:8124/MEDIAHOOKS/film.webm", &room));
    try testing.expectEqualStrings("my film.webm", media_mod.suggestedName("http://h/a/my%20film.webm", &room));
    try testing.expectEqualStrings("film.webm", media_mod.suggestedName("https://h/a/film.webm?x=1#t=2", &room));
    try testing.expectEqualStrings("noext", media_mod.suggestedName("http://h/noext", &room));
    try testing.expectEqualStrings("download.webm", media_mod.suggestedName("data:video/webm;base64,GkXf", &room));
    try testing.expectEqualStrings("download", media_mod.suggestedName("data:,x", &room));
    try testing.expectEqualStrings("example.com", media_mod.suggestedName("http://user@example.com:8080/", &room));
    try testing.expectEqualStrings("a_b.webm", media_mod.suggestedName("http://h/a%3Ab.webm", &room));
    try testing.expect(media_mod.saveableAddress("HTTPS://h/f.webm"));
    try testing.expect(media_mod.saveableAddress("data:video/webm,x"));
    try testing.expect(!media_mod.saveableAddress("Work:pages/film.webm"));
    try testing.expect(!media_mod.saveableAddress("file:///film.webm"));
}

test "Picture in picture: handed to the program, the element Chrome's interstitial, the row Exit picture-in-picture; left by it, the program told" {
    var program: Program = .{};
    var laid: Laid = undefined;
    try layOut(&laid, &program, film_page, 800, program.hooks(true, false, false));
    defer laid.deinit();
    const p = laid.player("v");
    try testing.expectEqual(@as(usize, 1), laid.count("v", .film));
    _ = try laid.pressAt("v", 616, 312);
    // Captions at 196, Playback speed at 240, Picture in picture at 286.
    _ = try laid.pressAt("v", 500, 309);
    try testing.expectEqual(@as(u32, 1), program.pip_calls);
    try testing.expect(program.pip_open);
    try testing.expectEqual(laid.byId("v"), program.pip_node.?);
    try testing.expect(p.pip);
    // The interstitial: black, the message 16 in and its line 8 down, no
    // film drawn on the page.
    try testing.expectEqual(@as(usize, 0), laid.count("v", .film));
    const message = laid.textItem("v", controls.pip_message).?;
    try testing.expectEqual(@as(i32, 16 * unit), message.x);
    try testing.expect(message.y >= 8 * unit and message.y + message.height <= 28 * unit);
    // What the program draws: its film, at 25 pictures a second once it
    // plays; a quarter of a second standing.
    const frame = media_mod.frameOf(laid.page, laid.byId("v")).?;
    try testing.expectEqual(@as(i32, 320 * unit), frame.width);
    try testing.expectEqual(media_mod.pip_still, frame.step);
    _ = try laid.pressAt("v", 24, 312);
    try testing.expect(!p.paused);
    try testing.expectEqual(@as(f64, 0.04), media_mod.frameOf(laid.page, laid.byId("v")).?.step);
    // The row says how to leave it, and leaves it: the program told, the
    // film playing on as Chrome's does.
    _ = try laid.pressAt("v", 616, 312);
    try testing.expect(laid.textItem("v", "Exit picture-in-picture") != null);
    try testing.expect(laid.textItem("v", "Picture in picture") == null);
    _ = try laid.pressAt("v", 500, 309);
    try testing.expect(!p.pip);
    try testing.expectEqual(@as(u32, 2), program.pip_calls);
    try testing.expect(!program.pip_open);
    try testing.expect(!p.paused);
    try testing.expect(media_mod.frameOf(laid.page, laid.byId("v")) == null);
    try testing.expectEqual(@as(usize, 1), laid.count("v", .film));
}

test "Picture in picture refused by the program: the element as it was; without the hook, the row closes the menu" {
    var program: Program = .{ .opens = false };
    var laid: Laid = undefined;
    try layOut(&laid, &program, film_page, 800, program.hooks(true, false, false));
    defer laid.deinit();
    _ = try laid.pressAt("v", 616, 312);
    _ = try laid.pressAt("v", 500, 309);
    try testing.expectEqual(@as(u32, 1), program.pip_calls);
    try testing.expect(!laid.player("v").pip);
    try testing.expectEqual(media_mod.Menu.closed, laid.player("v").menu);
    try testing.expectEqual(@as(usize, 1), laid.count("v", .film));
}

test "Picture in picture left by the program - its window closed -: at the page's next frame, the film paused, the program not called back" {
    var program: Program = .{};
    var laid: Laid = undefined;
    try layOut(&laid, &program, film_page, 800, program.hooks(true, false, false));
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 616, 312);
    _ = try laid.pressAt("v", 500, 309);
    _ = try laid.pressAt("v", 24, 312);
    try testing.expect(p.pip and !p.paused);
    // While in it, the page's frames come a quarter of a second apart at
    // most, for the program's window to be closed meanwhile.
    try testing.expect(media_mod.askLeave(laid.page, laid.byId("v")));
    try testing.expect(media_mod.frameOf(laid.page, laid.byId("v")) == null);
    laid.clock.t += 0.1;
    _ = try laid.page.animate();
    try testing.expect(!p.pip);
    try testing.expect(p.paused);
    try testing.expectEqual(@as(u32, 1), program.pip_calls);
    try testing.expectEqual(@as(usize, 1), laid.count("v", .film));
}

test "Picture in picture left as the page goes: the program told to close its window" {
    var program: Program = .{};
    var laid: Laid = undefined;
    try layOut(&laid, &program, film_page, 800, program.hooks(true, false, false));
    _ = try laid.pressAt("v", 616, 312);
    _ = try laid.pressAt("v", 500, 309);
    try testing.expect(program.pip_open);
    laid.deinit();
    try testing.expectEqual(@as(u32, 2), program.pip_calls);
    try testing.expect(!program.pip_open);
}

test "Caption settings handed to the program, the list closed" {
    var program: Program = .{};
    var laid: Laid = undefined;
    try layOut(&laid, &program, film_page, 800, program.hooks(false, false, true));
    defer laid.deinit();
    const p = laid.player("v");
    _ = try laid.pressAt("v", 616, 312);
    // Captions at 196 (no Download row without its hook).
    _ = try laid.pressAt("v", 500, 218);
    try testing.expectEqual(media_mod.Menu.captions, p.menu);
    // Chrome: the list [436, 139, 200, 193]; Caption settings at 187.
    _ = try laid.pressAt("v", 500, 200);
    try testing.expectEqual(@as(u32, 1), program.settings);
    try testing.expectEqual(media_mod.Menu.closed, p.menu);
    try testing.expect(p.captions == null);
}

test "the interstitial's message by the box's width: 14px from 16 in and 8 down, 24px from 64 and 32 at 741, 40px from 96 and 64 at 1441" {
    try testing.expectEqual(@as(f32, 14), controls.pipMessage(740).font.size);
    try testing.expectEqual([2]f32{ 16, 8 }, controls.pipMessage(740).margin);
    try testing.expectEqual(@as(f32, 24), controls.pipMessage(741).font.size);
    try testing.expectEqual([2]f32{ 64, 32 }, controls.pipMessage(1440).margin);
    try testing.expectEqual(@as(f32, 28), controls.pipMessage(1440).line);
    try testing.expectEqual(@as(f32, 40), controls.pipMessage(1441).font.size);
    try testing.expectEqual(@as(f32, 47), controls.pipMessage(2000).line);
}
