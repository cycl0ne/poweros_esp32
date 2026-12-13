// SPDX-License-Identifier: MIT
//! What the pointer finds in an inline `<svg>` (html.library 1.62), as
//! Chrome 159 finds it: the graphic, not the svg - its fill and stroke
//! as `pointer-events` and `visibility` say -, an SVG `<a>` around it
//! the link, XLink's `href` too, with the pointing hand; the file each
//! graphic is drawn in a colour of its own in (`inline_svg.Svg.Hit`),
//! and the colours' numbers. The pictures an svg's restyles write given
//! back once no box has them (`pictures.Pictures.sweep`), and the
//! page's index of ids (`svg_filter.Ids`).

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const sdk = @import("sdk");
const css = sdk.css;
const sdk_html = sdk.html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const data = @import("../data.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const inline_svg = @import("../page/inline_svg.zig");
const svg_filter = @import("../page/svg_filter.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// The pictures of a page: each `data:` address's SVG file decoded and
/// kept. A hit file (it holds `inline_svg.hit_sheet`) is, in its left
/// third, in the colour numbered 1, in its middle third 2, in the rest
/// none; any other is clear. How many are open, to see they are closed.
const Pictures = struct {
    open_count: usize = 0,
    opened: usize = 0,

    const File = struct { bytes: []u8, file: []u8 };

    fn pictures(p: *Pictures) seam.Pictures {
        return .{ .context = p, .vtable = &.{ .open = open, .close = close, .openIn = openIn, .pixelAt = pixelAt } };
    }

    fn open(context: *anyopaque, address: []const u8, _: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
        const p: *Pictures = @ptrCast(@alignCast(context));
        const room = data.room(address) orelse return null;
        const f = testing.allocator.create(File) catch return null;
        f.bytes = testing.allocator.alloc(u8, room) catch {
            testing.allocator.destroy(f);
            return null;
        };
        f.file = data.decode(address, f.bytes) orelse {
            testing.allocator.free(f.bytes);
            testing.allocator.destroy(f);
            return null;
        };
        p.open_count += 1;
        p.opened += 1;
        size.* = .{ .width = 300 * unit, .height = 100 * unit, .drawn = true };
        return f;
    }

    fn openIn(context: *anyopaque, handle: *anyopaque, _: i32, _: i32) ?*anyopaque {
        const p: *Pictures = @ptrCast(@alignCast(context));
        const from: *File = @ptrCast(@alignCast(handle));
        const f = testing.allocator.create(File) catch return null;
        f.bytes = testing.allocator.dupe(u8, from.file) catch {
            testing.allocator.destroy(f);
            return null;
        };
        f.file = f.bytes;
        p.open_count += 1;
        return f;
    }

    fn close(context: *anyopaque, handle: *anyopaque) void {
        const p: *Pictures = @ptrCast(@alignCast(context));
        const f: *File = @ptrCast(@alignCast(handle));
        testing.allocator.free(f.bytes);
        testing.allocator.destroy(f);
        p.open_count -= 1;
    }

    fn pixelAt(_: *anyopaque, handle: *anyopaque, width: i32, _: i32, x: i32, _: i32) u32 {
        const f: *File = @ptrCast(@alignCast(handle));
        if (mem.indexOf(u8, f.file, inline_svg.hit_sheet) == null) return 0;
        const n: u32 = if (x < @divTrunc(width, 3)) 1 else if (x < @divTrunc(width * 2, 3)) 2 else return 0;
        return argbOf(n);
    }
};

/// The colour numbered `n` as a pixel.
fn argbOf(n: u32) u32 {
    var room: [7]u8 = undefined;
    const text = inline_svg.hitColour(n, &room);
    return 0xFF000000 | (std.fmt.parseInt(u32, text[1..], 16) catch unreachable);
}

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    pictures: Pictures = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8) !void {
        l.* = .{};
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = l.pictures.pictures(),
        });
        errdefer l.page.destroy();
        try l.page.layOut(800, 600);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
        // Every picture the page had given back.
        testing.expectEqual(@as(usize, 0), l.pictures.open_count) catch @panic("a picture left open");
    }

    fn node(l: *const Laid, id: []const u8) *const Node {
        return tree.findId(l.doc.public.node, id).?;
    }

    fn box(l: *Laid, id: []const u8) *const box_mod.Box {
        return find(l.page.root.?, l.node(id)).?;
    }

    fn find(b: *const box_mod.Box, n: *const Node) ?*const box_mod.Box {
        if (b.node == n and b.pseudo == .none and !b.flags.anonymous) return b;
        var c = b.first;
        while (c) |x| : (c = x.next) {
            if (find(x, n)) |f| return f;
        }
        return null;
    }

    /// What is at (`x`, `y`) of the page, in pixels.
    fn hit(l: *Laid, x: i32, y: i32) sdk_html.Hit {
        return l.page.hit(x * unit, y * unit) orelse .{};
    }
};

const page_html =
    \\<!DOCTYPE html><style>body { margin: 0 } svg { display: block } #c:hover { fill: blue }</style>
    \\<svg id="s" width="300" height="100" xmlns:xlink="http://www.w3.org/1999/xlink">
    \\<circle id="c" cx="50" cy="50" r="40" fill="red"/>
    \\<a id="a" xlink:href="next.html"><rect id="r" x="110" y="10" width="80" height="80"/></a>
    \\<rect id="h" x="210" y="10" width="80" height="80" visibility="hidden"/>
    \\<rect id="n" x="210" y="10" width="80" height="80" fill="none" stroke="none"/>
    \\<text id="t" x="210" y="50">hi</text>
    \\<use id="u" href="#c"/>
    \\</svg>
;

test "the colours a hit file draws its graphics in, 1 to 32767, each read back from its pixel; a clear or half clear pixel names none, nor black" {
    var n: u32 = 1;
    while (n <= inline_svg.max_targets) : (n += 1) {
        try testing.expectEqual(@as(?u32, n), inline_svg.numberOf(argbOf(n)));
        // Within the colour's eighth either way, as a smoothed or
        // premultiplied pixel may come back.
        try testing.expectEqual(@as(?u32, n), inline_svg.numberOf(argbOf(n) + 0x030303));
        try testing.expectEqual(@as(?u32, n), inline_svg.numberOf(argbOf(n) - 0x040404));
    }
    try testing.expectEqual(@as(?u32, null), inline_svg.numberOf(argbOf(5) & 0x7FFFFFFF));
    try testing.expectEqual(@as(?u32, null), inline_svg.numberOf(0));
    try testing.expectEqual(@as(?u32, null), inline_svg.numberOf(0xFF000000));
    var room: [7]u8 = undefined;
    try testing.expectEqualStrings("#04040c", inline_svg.hitColour(1, &room));
    try testing.expectEqualStrings("#fcfcfc", inline_svg.hitColour(inline_svg.max_targets, &room));
}

test "an inline svg's hit file: each graphic the pointer may find in a colour of its own, in the page's order - the hidden and the unpainted left out, a text and a use flooded -, effects and smoothing off" {
    var laid: Laid = undefined;
    try laid.init(page_html);
    defer laid.deinit();
    const hit = laid.box("s").svg_hit orelse return error.NoHit;
    // The circle, the rect in the link, the text, the use: not the
    // hidden rect, nor the one of no paint.
    try testing.expectEqual(@as(usize, 4), hit.targets.len);
    try testing.expectEqual(laid.node("c"), hit.targets[0].node);
    try testing.expectEqual(laid.node("r"), hit.targets[1].node);
    try testing.expectEqual(laid.node("t"), hit.targets[2].node);
    try testing.expectEqual(laid.node("u"), hit.targets[3].node);
    const file = hit.file;
    try testing.expect(mem.indexOf(u8, file[0..hit.split], inline_svg.hit_sheet) != null);
    try testing.expect(hit.split <= hit.close and hit.close <= file.len);
    try testing.expect(mem.endsWith(u8, file, "</svg>"));
    // The circle's fill in colour 1, its stroke none: it has none.
    try testing.expect(mem.indexOf(u8, file, "fill:#04040c!important;stroke:none!important") != null);
    // The hidden rect and the one of no paint drawn in neither.
    try testing.expect(mem.indexOf(u8, file, ";fill:none!important;stroke:none!important") != null);
    try testing.expect(mem.indexOf(u8, file, "display:none!important") == null);
    // The text flooded by its box, the use where it draws.
    try testing.expect(mem.indexOf(u8, file, "filter:url(#poweros-hit-3)!important") != null);
    try testing.expect(mem.indexOf(u8, file, "filter:url(#poweros-hit-4)!important") != null);
    try testing.expect(mem.indexOf(u8, file, "<feComposite in2=\"SourceAlpha\" operator=\"in\"/>") != null);
}

test "the pointer on an inline svg finds the graphic: the circle with :hover matched on it, the rect in an SVG link of XLink's href with the link and the pointing hand, the svg where none is" {
    var laid: Laid = undefined;
    try laid.init(page_html);
    defer laid.deinit();
    const on_circle = laid.hit(20, 50);
    try testing.expectEqual(laid.node("c"), on_circle.node.?);
    try testing.expectEqual(@as(?*const Node, null), on_circle.link);
    try testing.expectEqual(@as(u32, @intFromEnum(css.Cursor.default)), on_circle.cursor);
    const on_rect = laid.hit(150, 50);
    try testing.expectEqual(laid.node("r"), on_rect.node.?);
    try testing.expectEqual(laid.node("a"), on_rect.link.?);
    try testing.expectEqual(@as(u32, @intFromEnum(css.Cursor.pointer)), on_rect.cursor);
    try testing.expectEqual(laid.node("s"), laid.hit(250, 50).node.?);
    // Off the svg, the body's.
    try testing.expect(laid.hit(400, 50).node.? != laid.node("s"));
    // Hovered: the circle's style as :hover says, the svg written again.
    const before = laid.box("s").picture;
    const file_before = try testing.allocator.dupe(u8, laid.box("s").svg_hit.?.file);
    defer testing.allocator.free(file_before);
    const opened_before = laid.pictures.opened;
    try testing.expect(try laid.page.setState(laid.node("c"), sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER));
    try testing.expect(laid.box("s").picture != before);
    try testing.expectEqual(laid.node("c"), laid.hit(20, 50).node.?);
    // Its colour alone changed: the file the pointer finds the graphics
    // in the same, its pictures found again - one more opened, the
    // svg's.
    try testing.expectEqualStrings(file_before, laid.box("s").svg_hit.?.file);
    try testing.expectEqual(opened_before + 1, laid.pictures.opened);
}

test "an SVG link of XLink's href followed as one of href, and given the focus" {
    var laid: Laid = undefined;
    try laid.init(page_html);
    defer laid.deinit();
    try testing.expectEqualStrings("next.html", @import("../states.zig").svgLinkAddress(laid.node("a")).?);
    try testing.expect(inline_svg.isLink(laid.node("a")));
    try testing.expect(!inline_svg.isLink(laid.node("r")));
}

test "an svg hovered again and again: the pictures each restyle wrote given back once no box has them, none the display lists still hold, every one closed with the page" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } svg { display: block } circle:hover { fill: blue }</style>
        \\<svg id="s" width="300" height="100">
        \\<circle id="c0" cx="10" cy="50" r="8"/><circle id="c1" cx="30" cy="50" r="8"/><circle id="c2" cx="50" cy="50" r="8"/>
        \\<circle id="c3" cx="70" cy="50" r="8"/><circle id="c4" cx="90" cy="50" r="8"/><circle id="c5" cx="110" cy="50" r="8"/>
        \\<circle id="c6" cx="130" cy="50" r="8"/><circle id="c7" cx="150" cy="50" r="8"/><circle id="c8" cx="170" cy="50" r="8"/>
        \\<circle id="c9" cx="190" cy="50" r="8"/><circle id="c10" cx="210" cy="50" r="8"/><circle id="c11" cx="230" cy="50" r="8"/>
        \\</svg>
    );
    defer laid.deinit();
    _ = laid.hit(20, 50);
    const kept_at_first = laid.page.pictures.kept.len;
    const opened_at_first = laid.pictures.opened;
    const ids = [_][]const u8{ "c0", "c1", "c2", "c3", "c4", "c5", "c6", "c7", "c8", "c9", "c10", "c11" };
    for (ids) |id| {
        // Each a file of its own: the one circle blue.
        _ = try laid.page.setState(laid.node(id), sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER);
        // Looked in, which makes its hit pictures.
        _ = laid.hit(20, 50);
        // What the last paint drew still open.
        const s = laid.box("s");
        try testing.expect(s.picture != null);
        var held = false;
        for (laid.page.pictures.kept.items()) |k| {
            if (k.picture) |*p| {
                if (p == s.picture.?) held = true;
            }
        }
        try testing.expect(held);
    }
    // A file written for each; the hit pictures found again, only a
    // colour changed.
    try testing.expectEqual(opened_at_first + ids.len, laid.pictures.opened);
    // Not kept for each restyle: those of the last two, what was there
    // at first.
    try testing.expect(laid.page.pictures.kept.len <= kept_at_first + 6);
    try testing.expect(laid.page.pictures.hits.len <= 2);
}

test "the page's index of ids: the first of an id in the page's order, one changed since not found by its old name, a page laid out again indexed again" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><p id="x">one</p><div><p id="y">two</p><p id="x">three</p></div>
    );
    defer laid.deinit();
    const top = laid.doc.public.node;
    var ids = svg_filter.Ids{};
    defer ids.deinit();
    // Without memory, the tree walked.
    try testing.expectEqual(laid.node("x"), ids.find(top, "x").?);
    ids.forget(memory_mod.test_memory);
    const first_x = ids.find(top, "x").?;
    try testing.expectEqual(svg_filter.byId(top, "x").?, first_x);
    // Not the one in the div.
    try testing.expect(first_x.parent != laid.node("y").parent);
    try testing.expectEqual(svg_filter.byId(top, "y").?, ids.find(top, "y").?);
    try testing.expectEqual(@as(?*const Node, null), ids.find(top, "z"));
    try testing.expect(ids.top == top);
    try testing.expectEqual(@as(usize, 3), ids.entries.len);
}

test "a group of pointer-events: bounding-box found by its box under what it holds; one of another pointer-events not a graphic of its own" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } svg { display: block }</style>
        \\<svg id="s" width="300" height="100">
        \\<g id="g" pointer-events="bounding-box"><rect id="a" width="10" height="10"/><rect id="b" x="50" y="50" width="10" height="10"/></g>
        \\<g id="plain"><rect id="c" x="100" width="10" height="10"/></g>
        \\</svg>
    );
    defer laid.deinit();
    const hit = laid.box("s").svg_hit orelse return error.NoHit;
    try testing.expectEqual(@as(usize, 4), hit.targets.len);
    try testing.expectEqual(laid.node("g"), hit.targets[0].node);
    try testing.expectEqual(laid.node("a"), hit.targets[1].node);
    try testing.expectEqual(laid.node("c"), hit.targets[3].node);
    try testing.expect(mem.indexOf(u8, hit.file, "<feMergeNode/><feMergeNode in=\"SourceGraphic\"/>") != null);
    // In the left third the colour numbered 1: the group.
    try testing.expectEqual(laid.node("g"), laid.hit(20, 50).node.?);
}

/// The page's clock, set by the test.
const Clock = struct {
    t: f64 = 0,
    fn now(context: ?*anyopaque) f64 {
        const c: *Clock = @ptrCast(@alignCast(context.?));
        return c.t;
    }
};

test "an animated inline svg - its colour, which its circle is filled with -: a picture written each frame, those of frames past given back, not one more kept for each" {
    try animated(
        \\@keyframes f { from { color: rgb(255, 0, 0) } to { color: rgb(0, 0, 255) } }
        \\#s { animation: f 1s linear infinite }
    );
}

test "an element of an inline svg animated, as Chrome 159 runs it: its svg's file written again each frame, those of frames past given back" {
    try animated(
        \\@keyframes f { from { fill: rgb(255, 0, 0) } to { fill: rgb(0, 0, 255) } }
        \\circle { animation: f 1s linear infinite }
    );
}

fn animated(comptime sheet: []const u8) !void {
    var laid: Laid = undefined;
    try laid.init("<!DOCTYPE html><style>body { margin: 0 } svg { display: block }\n" ++ sheet ++
        \\</style><svg id="s" width="300" height="100"><circle id="c" cx="50" cy="50" r="40" fill="currentColor"/></svg>
    );
    defer laid.deinit();
    var clock = Clock{};
    laid.page.options.seconds = .{ .context = &clock, .now = Clock.now };
    const kept_at_first = laid.page.pictures.kept.len;
    const opened_at_first = laid.pictures.opened;
    var frame: usize = 1;
    while (frame <= 20) : (frame += 1) {
        clock.t = @as(f64, @floatFromInt(frame)) * 0.03;
        try testing.expect(try laid.page.animate() > 0);
    }
    // A file of its own each frame.
    try testing.expect(laid.pictures.opened >= opened_at_first + 20);
    try testing.expect(laid.page.pictures.kept.len <= kept_at_first + 2);
}
