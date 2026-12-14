// SPDX-License-Identifier: MIT
//! A text's spans under the pointer in an inline `<svg>` (html.library
//! 1.65), as Chrome 159 finds them: a `<tspan>`, a `<textPath>` and an
//! `<a>` in a `<text>` each found as itself, by its glyphs' cells, which
//! the file the pointer finds the graphics in has svg.datatype 1.21 draw
//! (`PDTA_HitBoxes`: `seam.Pictures.Size.hit_boxes`) - each span in a
//! colour of its own, the text's own in its; a span not found drawn as
//! nothing in its place, one in it found still.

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
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// The pictures of a page: each `data:` address's SVG file decoded and
/// kept, with whether it was asked for with its texts as their cells. A
/// hit file made so is, in each tenth of its width from the left, the
/// colour numbered by that tenth (1 to 10); any other is clear.
const Pictures = struct {
    open_count: usize = 0,
    /// Hit files opened, and those opened without `hit_boxes`.
    hit_files: usize = 0,
    hit_files_plain: usize = 0,

    const File = struct { bytes: []u8, file: []u8, hit_boxes: bool };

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
        f.hit_boxes = size.hit_boxes;
        if (mem.indexOf(u8, f.file, inline_svg.hit_sheet) != null) {
            p.hit_files += 1;
            if (!size.hit_boxes) p.hit_files_plain += 1;
        }
        p.open_count += 1;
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
        f.hit_boxes = from.hit_boxes;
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
        if (!f.hit_boxes or mem.indexOf(u8, f.file, inline_svg.hit_sheet) == null) return 0;
        const n: u32 = @intCast(@divTrunc(x * 10, width) + 1);
        return argbOf(n);
    }
};

/// The colour numbered `n` as a pixel.
fn argbOf(n: u32) u32 {
    var room: [7]u8 = undefined;
    const text = inline_svg.hitColour(n, &room);
    return 0xFF000000 | (std.fmt.parseInt(u32, text[1..], 16) catch unreachable);
}

/// `colour n` as the hit file writes it on a graphic.
fn filled(n: u32, room: *[64]u8) []const u8 {
    var colour: [7]u8 = undefined;
    return std.fmt.bufPrint(room, "fill:{s}!important;stroke:none!important", .{inline_svg.hitColour(n, &colour)}) catch unreachable;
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

    fn hit(l: *Laid, x: i32, y: i32) sdk_html.Hit {
        return l.page.hit(x * unit, y * unit) orelse .{};
    }
};

const spans_html =
    \\<!DOCTYPE html><style>body { margin: 0 } svg { display: block } #b:hover { fill: blue }</style>
    \\<svg id="s" width="300" height="100">
    \\<path id="p" d="M0 90H300"/>
    \\<text id="t" x="0" y="50">one <tspan id="b">two</tspan> <a id="a" href="next.html">three</a>
    \\<tspan id="n" pointer-events="none">four <tspan id="m" pointer-events="auto">five</tspan></tspan>
    \\<textPath id="tp" href="#p">six</textPath></text>
    \\</svg>
;

test "a text's spans each a graphic of its own in the hit file - the tspan, the a, the textPath, one in a span not found -, each filled in its colour; the file's pictures made with their texts as their cells" {
    var laid: Laid = undefined;
    try laid.init(spans_html);
    defer laid.deinit();
    const hit = laid.box("s").svg_hit orelse return error.NoHit;
    // The path, the text, its tspan, its a, the tspan in the one not
    // found, its textPath: not the span of pointer-events none.
    const ids = [_][]const u8{ "p", "t", "b", "a", "m", "tp" };
    try testing.expectEqual(ids.len, hit.targets.len);
    for (ids, hit.targets) |id, target| try testing.expectEqual(laid.node(id), target.node);
    var room: [64]u8 = undefined;
    // The text flooded as before, for an svg.datatype that draws no
    // cells; its spans in their own colours.
    try testing.expect(mem.indexOf(u8, hit.file, "filter:url(#poweros-hit-2)!important") != null);
    for ([_]u32{ 3, 4, 5, 6 }) |n| try testing.expect(mem.indexOf(u8, hit.file, filled(n, &room)) != null);
    try testing.expect(mem.indexOf(u8, hit.file, "filter:url(#poweros-hit-3)") == null);
    // The span not found drawn as nothing, in its place.
    try testing.expect(mem.indexOf(u8, hit.file, "display:none!important") == null);
    try testing.expect(mem.indexOf(u8, hit.file, "pointer-events=\"none\" style=\"fill:none!important;stroke:none!important\"") != null);
    // A point looked for: the hit file's pictures asked with their texts
    // as their cells, every one.
    _ = laid.hit(5, 50);
    try testing.expect(laid.pictures.hit_files > 0);
    try testing.expectEqual(@as(usize, 0), laid.pictures.hit_files_plain);
}

test "the pointer on a text's spans finds each: the tspan with :hover matched on it, the a in the text with its link and the pointing hand, the textPath, the span in one of pointer-events none" {
    var laid: Laid = undefined;
    try laid.init(spans_html);
    defer laid.deinit();
    // The picture's tenths, 30 pixels each, are the colours 1 to 10.
    try testing.expectEqual(laid.node("t"), laid.hit(45, 50).node.?);
    const on_tspan = laid.hit(75, 50);
    try testing.expectEqual(laid.node("b"), on_tspan.node.?);
    try testing.expectEqual(@as(?*const Node, null), on_tspan.link);
    const on_a = laid.hit(105, 50);
    try testing.expectEqual(laid.node("a"), on_a.node.?);
    try testing.expectEqual(laid.node("a"), on_a.link.?);
    try testing.expectEqual(@as(u32, @intFromEnum(css.Cursor.pointer)), on_a.cursor);
    try testing.expectEqual(laid.node("m"), laid.hit(135, 50).node.?);
    try testing.expectEqual(laid.node("tp"), laid.hit(165, 50).node.?);
    // Past the six: the svg.
    try testing.expectEqual(laid.node("s"), laid.hit(195, 50).node.?);
    // Hovered, the tspan styled as :hover says, found again.
    try testing.expect(try laid.page.setState(laid.node("b"), sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER));
    try testing.expectEqual(laid.node("b"), laid.hit(75, 50).node.?);
}
