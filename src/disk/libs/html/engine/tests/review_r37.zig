// SPDX-License-Identifier: MIT
//! Round 37's review of frames and `-webkit-cross-fade()` (html.library
//! 1.75), each number Chrome 159's (REVIEW37A probes): a frame's
//! `<meta http-equiv=refresh>` showing it anew as the page's time comes
//! to it - not in a sandbox without scripts -; the frames a page holds
//! counted down as a frame goes elsewhere; a frame's document an element
//! of which the program gave `:hover` kept when it goes; the colour
//! scheme a frame's page prefers and the ground it is drawn on; the
//! root's `color-scheme` from `<meta name=color-scheme>`; a cross-fade's
//! two pictures blended in a background; Tab down into a frame's page
//! and out of it; the block hit below an inline box's line.

const std = @import("std");
const testing = std.testing;
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const sources = @import("../page/sources.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const sdk_html = @import("sdk").html;

const unit = seam.unit;
const Node = tree.Node;
const nested = page_mod.nested;

/// The page's time, as a test sets it.
var clock: f64 = 0;

fn now(_: ?*anyopaque) f64 {
    return clock;
}

/// Documents by their addresses, read against nothing: the address as
/// it is.
const Web = struct {
    fetched: u32 = 0,

    fn fetch(context: *anyopaque, address: []const u8, _: ?[]const u8) ?[]const u8 {
        const w: *Web = @ptrCast(@alignCast(context));
        w.fetched += 1;
        if (std.mem.eql(u8, address, "a.html")) return "<!DOCTYPE html><p id=pa>A";
        if (std.mem.eql(u8, address, "b.html")) return "<!DOCTYPE html><meta http-equiv=refresh content='2; url=a.html'><p id=pb>B";
        return null;
    }

    fn release(_: *anyopaque, _: []const u8) void {}

    fn resolve(_: *anyopaque, address: []const u8, _: ?[]const u8, into: []u8) ?[:0]const u8 {
        if (address.len + 1 > into.len) return null;
        @memcpy(into[0..address.len], address);
        into[address.len] = 0;
        return into[0..address.len :0];
    }

    fn hook(w: *Web) page_mod.Fetch {
        return .{ .context = w, .fetch = fetch, .release = release, .resolve = resolve };
    }
};

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    web: Web = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8, dark: bool) !void {
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .seconds = .{ .now = now },
            .fetch = l.web.hook(),
            .settings = .{ .dark = dark },
        });
        errdefer l.page.destroy();
        try l.page.layOut(800, 600);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
    }

    fn frame(l: *const Laid, id: []const u8) *nested.Frame {
        return l.page.nested.of(tree.findId(l.doc.public.node, id).?).?;
    }
};

test "a frame's refresh shows its document again, or where it names, as the time comes" {
    clock = 0;
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><iframe id=f srcdoc="<meta http-equiv=refresh content='1'>x"></iframe>
        \\<iframe id=g src="b.html"></iframe>
        \\<iframe id=s sandbox="allow-same-origin" srcdoc="<meta http-equiv=refresh content='1'>s"></iframe>
    , false);
    defer l.deinit();
    const f = l.frame("f");
    const first = f.page.?;
    try testing.expectEqual(@as(?f64, 1), f.refresh_at);
    // No refresh in a sandbox that does not allow scripts.
    try testing.expectEqual(@as(?f64, null), l.frame("s").refresh_at);
    // Due in a second: asked for again then.
    try testing.expectEqual(@as(u64, 1_000_000), try l.page.animate());
    clock = 1.25;
    _ = try l.page.animate();
    try testing.expect(f.page != null and f.page.? != first);
    try testing.expectEqual(@as(?f64, 2.25), f.refresh_at);
    // b.html goes to a.html two seconds after it is loaded.
    const g = l.frame("g");
    try testing.expect(tree.findId(g.page.?.document.node, "pb") != null);
    clock = 2.0;
    _ = try l.page.animate();
    try testing.expect(tree.findId(g.page.?.document.node, "pa") != null);
    try testing.expectEqual(@as(?f64, null), g.refresh_at);
    try testing.expect(g.page.?.laid);
    // As many frames held as there are, however often they went.
    try testing.expectEqual(@as(u32, 3), l.page.nested.total);
}

test "a frame's document an element of which has :hover kept as it goes, not its page" {
    clock = 0;
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><iframe id=f src="a.html"></iframe><iframe id=g src="a.html"></iframe>
    , false);
    defer l.deinit();
    const f = l.frame("f");
    const inner = tree.findId(f.page.?.document.node, "pa").?;
    _ = try l.page.setState(inner, sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER);
    try nested.navigate(l.page, f, "b.html");
    try testing.expectEqual(@as(usize, 1), l.page.nested.retired.len);
    // The element is still there, of no page's: asked of, nothing.
    try testing.expect(nested.pageOf(l.page, inner) == null);
    // One no element of which the program holds: given back at once.
    try nested.navigate(l.page, l.frame("g"), "b.html");
    try testing.expectEqual(@as(usize, 1), l.page.nested.retired.len);
    try testing.expectEqual(@as(u32, 2), l.page.nested.total);
}

test "a frame's page prefers its element's scheme; the ground where the two schemes differ" {
    clock = 0;
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html>
        \\<iframe id=b style="color-scheme:dark" srcdoc="<html style='color-scheme:light dark'>B"></iframe>
        \\<iframe id=c style="color-scheme:dark" srcdoc="C"></iframe>
        \\<iframe id=l style="color-scheme:light dark" srcdoc="<html style='color-scheme:light'>L"></iframe>
    , false);
    defer l.deinit();
    try testing.expect(l.frame("b").page.?.options.settings.dark);
    try testing.expect(l.frame("c").page.?.options.settings.dark);
    try testing.expect(!l.frame("l").page.?.options.settings.dark);
}

test "the root's color-scheme from the first meta whose content is one" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><meta name=color-scheme content="light,dark"><meta name=color-scheme content="">
        \\<meta name=color-scheme content="only dark"><meta name=color-scheme content="light">
    , false);
    defer l.deinit();
    const scheme = l.page.root.?.style.text.color_scheme;
    try testing.expect(scheme.dark and !scheme.light and scheme.only);
}

test "a cross-fade: the picture it shows more of where it is not blended" {
    const two = [2]css.ImageOption{ .{ .image = .{ .kind = .url, .url = "a.png" } }, .{ .image = .{ .kind = .url, .url = "b.png" } } };
    var x = css.Image{ .kind = .cross_fade, .option_count = 2, .options = &two, .colour = .{ .alpha = 0.7 } };
    try testing.expectEqualStrings("b.png", std.mem.span(sources.ofImageSet(x).?.image.url.?));
    x.colour.alpha = 0.5;
    try testing.expectEqualStrings("a.png", std.mem.span(sources.ofImageSet(x).?.image.url.?));
    const none = [2]css.ImageOption{ .{ .image = .{} }, .{ .image = .{ .kind = .url, .url = "b.png" } } };
    try testing.expect(sources.ofImageSet(.{ .kind = .cross_fade, .option_count = 2, .options = &none, .colour = .{ .alpha = 1 } }) == null);
}

test "a cross-fade of two gradients blended in a background: faded and added" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><div style="width:100px;height:100px;background-image:-webkit-cross-fade(linear-gradient(red,red),linear-gradient(blue,blue),30%)"></div>
    , false);
    defer l.deinit();
    var faded: [2]bool = .{ false, false };
    for (l.page.display.items()) |item| {
        if (item.kind != .group) continue;
        switch (l.page.fx.effects.items()[item.effect]) {
            .group => |g| {
                if (@abs(g.opacity - 0.7) < 1e-4 and g.blend == vector.BLEND_NORMAL) faded[0] = true;
                if (@abs(g.opacity - 0.3) < 1e-4 and g.blend == vector.BLEND_PLUS_LIGHTER) faded[1] = true;
            },
            else => {},
        }
    }
    try testing.expect(faded[0] and faded[1]);
}

fn focusId(p: *page_mod.Page) []const u8 {
    const f = p.user.focus orelse return "none";
    return tree.attributeValue(f, "id") orelse "?";
}

test "Tab goes down into a frame's page and out past its end, as Blink's FocusController" {
    clock = 0;
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><a id=a href=x>a</a><iframe id=f srcdoc="<a id=i1 href=y>1</a><a id=i2 href=z>2</a>"></iframe>
        \\<iframe id=e srcdoc="none"></iframe><a id=b href=w>b</a>
    , false);
    defer l.deinit();
    const tab = sdk_html.HTMLKEY_TAB;
    const back = tab | sdk_html.HTMLKEYF_SHIFT;
    const inner = l.frame("f").page.?;
    const want = [_]struct { k: u32, outer: []const u8, inner: []const u8 }{
        .{ .k = tab, .outer = "a", .inner = "none" },
        .{ .k = tab, .outer = "f", .inner = "i1" },
        .{ .k = tab, .outer = "f", .inner = "i2" },
        // A frame with nothing to focus: the frame itself, with no ring.
        .{ .k = tab, .outer = "e", .inner = "none" },
        .{ .k = tab, .outer = "b", .inner = "none" },
        .{ .k = back, .outer = "e", .inner = "none" },
        .{ .k = back, .outer = "f", .inner = "i2" },
        .{ .k = back, .outer = "f", .inner = "i1" },
        .{ .k = back, .outer = "a", .inner = "none" },
    };
    for (want) |w| {
        _ = try l.page.key(w.k);
        try testing.expectEqualStrings(w.outer, focusId(l.page));
        try testing.expectEqualStrings(w.inner, focusId(inner));
        // The ring the inner element's, never the frame's element's.
        if (std.mem.eql(u8, w.outer, "f") or std.mem.eql(u8, w.outer, "e")) try testing.expect(!l.page.user.focus_visible);
        if (std.mem.eql(u8, w.outer, "f")) try testing.expect(inner.user.focus_visible);
    }
}

test "below an inline box's line its block is hit, not the inline box" {
    var l: Laid = .{};
    try l.init(
        \\<!DOCTYPE html><body style="margin:0"><div id=d style="height:100px"><span id=s>text</span></div>
    , false);
    defer l.deinit();
    const on = l.page.hit(4 * unit, 5 * unit).?;
    try testing.expectEqualStrings("s", tree.attributeValue(on.node.?, "id").?);
    const below = l.page.hit(4 * unit, 60 * unit).?;
    try testing.expectEqualStrings("d", tree.attributeValue(below.node.?, "id").?);
}
