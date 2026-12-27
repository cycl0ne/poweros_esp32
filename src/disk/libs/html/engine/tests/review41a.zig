// SPDX-License-Identifier: MIT
//! Bars drawn by their parts' styles (html.library 1.79) as r41's review
//! found them wanting: a scroll container's hover that changes only how
//! a part is painted painted again, not laid out (Chrome 159 paints the
//! part again); one that changes a part's size laid out again.

const std = @import("std");
const testing = std.testing;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const paint = @import("../page/paint.zig");
const custom_bars = @import("../page/custom_bars.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8) !void {
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer l.page.destroy();
        try l.page.layOut(800, 600);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
    }

    fn node(l: *const Laid, id: []const u8) *const tree.Node {
        return tree.findId(l.doc.public.node, id).?;
    }

    fn box(l: *const Laid, id: []const u8) !*box_mod.Box {
        return find(l.page.root.?, l.node(id)) orelse error.NoBox;
    }

    fn find(b: *box_mod.Box, n: *const tree.Node) ?*box_mod.Box {
        if (b.node == n and b.pseudo == .none) return b;
        var at = b.first;
        while (at) |c| : (at = c.next) {
            if (find(c, n)) |f| return f;
        }
        return null;
    }

    /// The colour of the pixel (`x`, `y`) of `id`'s vertical bar as it
    /// is drawn.
    fn barPixel(l: *const Laid, id: []const u8, x: i32, y: i32) !u32 {
        const Seen = struct {
            x: i32,
            y: i32,
            colour: u32 = 0,
            fn fill(seen: *@This(), x0: i32, y0: i32, x1: i32, y1: i32, colour: u32) void {
                if (seen.x >= x0 and seen.x < x1 and seen.y >= y0 and seen.y < y1) seen.colour = colour;
            }
        };
        const n = l.node(id);
        for (l.page.display.items()) |*item| {
            if (item.kind != .thumb or item.box.node != n or !item.vertical) continue;
            var seen = Seen{ .x = x, .y = y };
            paint.drawBar(item, 0, 0, &seen, Seen.fill);
            return seen.colour;
        }
        return error.NoBar;
    }
};

const page_html =
    \\<!DOCTYPE html><style>body { margin: 0 }
    \\.s { width: 150px; height: 150px; overflow: scroll }
    \\.s > div { width: 600px; height: 600px }
    \\.s::-webkit-scrollbar { width: 24px; height: 24px; background: #ddd }
    \\.s::-webkit-scrollbar-thumb { background: #444 }
    \\#a:hover::-webkit-scrollbar-thumb { background: #f80 }
    \\#b:hover { background-color: red }
    \\#d:hover { color: red }
    \\#c:hover::-webkit-scrollbar { width: 40px }
    \\</style><div class=s id=a><div></div></div><div class=s id=b><div></div></div><div class=s id=c><div></div></div><div class=s id=d><div></div></div>
;

fn hover(l: *Laid, id: ?[]const u8) !void {
    if (id) |name| {
        _ = try l.page.setState(l.node(name), sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER);
    } else if (l.page.user.hover) |n| {
        _ = try l.page.setState(n, sdk_html.HTMLSTATE_HOVER, 0);
    }
}

test "a scroll container hovered whose thumb's colour alone changes painted again, not laid out, its thumb drawn in the new colour (Chrome 159 paints the part again)" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    try testing.expectEqual(@as(u32, 0xFF444444), try l.barPixel("a", 12, 10));
    try hover(&l, "a");
    try testing.expectEqual(page_mod.Redrawn.painted, l.page.redrawn);
    try testing.expectEqual(@as(u32, 0xFFFF8800), try l.barPixel("a", 12, 10));
    // The track as it was.
    try testing.expectEqual(@as(u32, 0xFFDDDDDD), try l.barPixel("a", 12, 100));
    try hover(&l, null);
    try testing.expectEqual(page_mod.Redrawn.painted, l.page.redrawn);
    try testing.expectEqual(@as(u32, 0xFF444444), try l.barPixel("a", 12, 10));
}

test "a scroll container hovered whose own style alone changes keeps its bars' styles: painted again" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    const had = (try l.box("b")).custom_bars.?;
    try hover(&l, "b");
    try testing.expectEqual(page_mod.Redrawn.painted, l.page.redrawn);
    try testing.expect((try l.box("b")).custom_bars.? == had);
    try testing.expectEqual(@as(u32, 0xFF444444), try l.barPixel("b", 12, 10));
    // Its colour, which the parts inherit: their styles made again, but
    // placed alike - painted again.
    try hover(&l, "d");
    try testing.expectEqual(page_mod.Redrawn.painted, l.page.redrawn);
    try testing.expectEqual(@as(u32, 0xFF444444), try l.barPixel("d", 12, 10));
}

test "a scroll container hovered whose bar grows thicker laid out again" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    try testing.expectEqual(@as(i32, 24 * unit), (try l.box("c")).scroll.?.bar_v);
    try hover(&l, "c");
    try testing.expectEqual(page_mod.Redrawn.laid_out, l.page.redrawn);
    try testing.expectEqual(@as(i32, 40 * unit), (try l.box("c")).scroll.?.bar_v);
    try hover(&l, null);
    try testing.expectEqual(@as(i32, 24 * unit), (try l.box("c")).scroll.?.bar_v);
}

const piece_html =
    \\<!DOCTYPE html><style>body { margin: 0 }
    \\#p { width: 150px; height: 150px; overflow: scroll }
    \\#p > div { width: 600px; height: 600px }
    \\#p::-webkit-scrollbar { width: 24px; height: 24px; background: #ddd }
    \\#p::-webkit-scrollbar-thumb { background: #444 }
    \\#p::-webkit-scrollbar-track-piece { background: #ccc }
    \\#p::-webkit-scrollbar-track-piece:hover { background: #0a0 }
    \\#p::-webkit-scrollbar-track:hover { background: #f00 }
    \\</style><div id=p><div></div></div>
;

/// The pointer moved to (`x`, `y`) in pixels, the bar's part found
/// there told hovered, the one before not, as the datatype tells them.
fn pointAt(l: *Laid, was: *u32, x: i32, y: i32) !void {
    const hit = l.page.hitDeep(x * unit, y * unit) orelse return error.NoHit;
    const n = l.node("p");
    if (was.* != 0 and was.* != hit.part) _ = l.page.setBarState(n, was.*, sdk_html.HTMLBS_NONE);
    const track = hit.part == sdk_html.HTMLHP_TRACK_V or hit.part == sdk_html.HTMLHP_TRACK_H;
    if (hit.part != sdk_html.HTMLHP_CONTENT and (hit.part != was.* or track)) _ = l.page.setBarState(n, hit.part, sdk_html.HTMLBS_HOVER);
    was.* = if (hit.part == sdk_html.HTMLHP_CONTENT) 0 else hit.part;
}

test "a track piece under the pointer drawn hovered, the other piece not, as Blink hovers kForwardTrackPart" {
    var l: Laid = .{};
    try l.init(piece_html);
    defer l.deinit();
    var was: u32 = 0;
    try testing.expectEqual(@as(u32, 0xFFCCCCCC), try l.barPixel("p", 12, 100));
    // On the track below the thumb: the piece after it hovered, the
    // thumb not.
    try pointAt(&l, &was, 138, 100);
    try testing.expectEqual(sdk_html.HTMLHP_TRACK_V, was);
    try testing.expectEqual(custom_bars.Piece.forward, (try l.box("p")).scroll.?.hovered_piece);
    try testing.expectEqual(@as(u32, 0xFF00AA00), try l.barPixel("p", 12, 100));
    try testing.expectEqual(@as(u32, 0xFF444444), try l.barPixel("p", 12, 10));
    // Onto the thumb: no piece hovered, the track still.
    try pointAt(&l, &was, 138, 10);
    try testing.expectEqual(custom_bars.Piece.none, (try l.box("p")).scroll.?.hovered_piece);
    try testing.expectEqual(@as(u32, 0xFFCCCCCC), try l.barPixel("p", 12, 100));
    // Off the bar: none.
    try pointAt(&l, &was, 50, 50);
    try testing.expectEqual(@as(u32, 0), (try l.box("p")).scroll.?.hovered);
    try testing.expectEqual(@as(u32, 0xFFCCCCCC), try l.barPixel("p", 12, 100));
    // Scrolled halfway, the thumb in the middle: above it the piece
    // before it, then along the same track below it the one after.
    _ = try l.page.scrollNode(l.node("p"), 0, 225 * unit);
    try pointAt(&l, &was, 138, 8);
    try testing.expectEqual(custom_bars.Piece.back, (try l.box("p")).scroll.?.hovered_piece);
    try testing.expectEqual(@as(u32, 0xFF00AA00), try l.barPixel("p", 12, 8));
    try testing.expectEqual(@as(u32, 0xFFCCCCCC), try l.barPixel("p", 12, 118));
    try pointAt(&l, &was, 138, 118);
    try testing.expectEqual(custom_bars.Piece.forward, (try l.box("p")).scroll.?.hovered_piece);
    try testing.expectEqual(@as(u32, 0xFFCCCCCC), try l.barPixel("p", 12, 8));
    try testing.expectEqual(@as(u32, 0xFF00AA00), try l.barPixel("p", 12, 118));
}
