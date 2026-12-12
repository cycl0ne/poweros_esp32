// SPDX-License-Identifier: MIT
//! The clips, masks and filters of SVG's elements around a drawn
//! `<foreignObject>` - and its own - drawn by the page on all they hold
//! (html.library 1.61), and what the svg's graphics after one hide of
//! it from the pointer, as Chrome 158 has them (row22 rules 21 and 25):
//! the groups the svg draws (`Box.svg_items`), their coverage files -
//! the svg's file, the element flooded white, the rest not drawn -,
//! the effects undone in the slices, an SVG filter made into
//! primitives in the element's user space, and the point a graphic over
//! a foreignObject's link finds.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const sdk = @import("sdk");
const vector = sdk.vector;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const data = @import("../data.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const fx_mod = @import("../page/fx.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// The pictures of a page: each `data:` address's SVG file decoded and
/// kept by its handle; its alpha at a point as this test's files say
/// (`alphaAt`): a coverage file's - it holds the flood's filter -
/// opaque in its left half; a slice that draws `<circle id=over>` - not
/// wrapped in a group not displayed - opaque everywhere; any other
/// clear.
const Pictures = struct {
    /// What was allocated for each file, and the file in it.
    rooms: [32][]u8 = undefined,
    files: [32][]u8 = undefined,
    count: usize = 0,

    fn deinit(p: *Pictures) void {
        for (p.rooms[0..p.count]) |f| testing.allocator.free(f);
    }

    fn pictures(p: *Pictures) seam.Pictures {
        return .{ .context = p, .vtable = &.{ .open = open, .close = close, .alphaAt = alphaAt } };
    }

    fn open(context: *anyopaque, address: []const u8, _: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
        const p: *Pictures = @ptrCast(@alignCast(context));
        const room = data.room(address) orelse return null;
        if (p.count == p.files.len) return null;
        const bytes = testing.allocator.alloc(u8, room) catch return null;
        const file = data.decode(address, bytes) orelse {
            testing.allocator.free(bytes);
            return null;
        };
        p.rooms[p.count] = bytes;
        p.files[p.count] = file;
        p.count += 1;
        size.* = .{ .width = 200 * unit, .height = 100 * unit, .drawn = true };
        return @ptrCast(&p.files[p.count - 1]);
    }

    fn close(_: *anyopaque, _: *anyopaque) void {}

    fn fileOf(handle: *anyopaque) []const u8 {
        const kept: *[]u8 = @ptrCast(@alignCast(handle));
        return kept.*;
    }

    fn alphaAt(_: *anyopaque, handle: *anyopaque, width: i32, _: i32, x: i32, _: i32) u8 {
        const file = fileOf(handle);
        if (mem.indexOf(u8, file, "poweros-cover") != null) return if (x < @divTrunc(width, 2)) 255 else 0;
        if (mem.indexOf(u8, file, "<circle id=\"over\"") != null and mem.indexOf(u8, file, "display:none\"><circle id=\"over\"") == null) return 255;
        return 0;
    }
};

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    pictures: Pictures = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8) !void {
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
        l.pictures.deinit();
    }

    fn node(l: *const Laid, id: []const u8) *const Node {
        return tree.findId(l.doc.public.node, id).?;
    }

    /// The svg's box: the one its node made.
    fn svgBox(l: *Laid) *const box_mod.Box {
        return find(l.page.root.?, l.node("s")).?;
    }

    fn find(b: *const box_mod.Box, n: *const Node) ?*const box_mod.Box {
        if (b.node == n and b.pseudo == .none and !b.flags.anonymous) return b;
        var c = b.first;
        while (c) |x| : (c = x.next) {
            if (find(x, n)) |f| return f;
        }
        return null;
    }

    /// Its items as a line: `S` a slice, `F` a foreignObject, `(` and `)`
    /// a group.
    fn shape(l: *Laid, into: []u8) []const u8 {
        var n: usize = 0;
        for (l.svgBox().svg_items) |item| {
            into[n] = switch (item) {
                .slice => 'S',
                .foreign => 'F',
                .open => '(',
                .close => ')',
            };
            n += 1;
        }
        return into[0..n];
    }

    fn group(l: *Laid, k: usize) box_mod.SvgGroup {
        var seen: usize = 0;
        for (l.svgBox().svg_items) |item| switch (item) {
            .open => |g| {
                if (seen == k) return g;
                seen += 1;
            },
            else => {},
        };
        unreachable;
    }

    fn slice(l: *Laid, k: usize) []const u8 {
        var seen: usize = 0;
        for (l.svgBox().svg_items) |item| switch (item) {
            .slice => |p| {
                if (seen == k) return Pictures.fileOf(p.handle);
                seen += 1;
            },
            else => {},
        };
        unreachable;
    }

    fn hitName(l: *Laid, x: f32, y: f32) []const u8 {
        const hit = l.page.hit(@intFromFloat(@round(x * unit)), @intFromFloat(@round(y * unit))) orelse return "none";
        const n = hit.node orelse return "none";
        if (tree.attributeValue(n, "id")) |id| return id;
        return tree.nameOf(n);
    }
};

fn expectHas(text: []const u8, part: []const u8) !void {
    if (mem.indexOf(u8, text, part) == null) {
        std.debug.print("not in the file: {s}\n{s}\n", .{ part, text });
        return error.TestUnexpectedResult;
    }
}

fn expectHasNot(text: []const u8, part: []const u8) !void {
    if (mem.indexOf(u8, text, part) != null) {
        std.debug.print("in the file: {s}\n{s}\n", .{ part, text });
        return error.TestUnexpectedResult;
    }
}

const head = "<!DOCTYPE html><html><head><style>body{margin:0}</style></head><body><svg id=s width=200 height=100 style=\"display:block\">" ++
    "<defs><clipPath id=c><circle cx=50 cy=50 r=30 /></clipPath><mask id=m><rect width=50 height=100 fill=white /></mask>" ++
    "<filter id=blur x=-0.5 y=-0.5 width=2 height=2><feGaussianBlur stdDeviation=5 /></filter>" ++
    "<filter id=pict><feImage href=\"#r\" /></filter></defs>";
const tail = "</svg></body></html>";

test "a <foreignObject>'s own clip-path by its address a group of the page around it, as Chrome 158 clips what it holds (row22 rule 21): its coverage file the svg's with the foreignObject as a group of a rectangle of its box, clipped as it is and flooded white, the other graphics not drawn" {
    var l: Laid = .{};
    try l.init(head ++ "<rect id=r width=10 height=10 fill=red /><foreignObject id=fo x=0 y=0 width=100 height=100 clip-path=\"url(#c)\"><div>a</div></foreignObject>" ++ tail);
    defer l.deinit();
    var room: [32]u8 = undefined;
    try testing.expectEqualStrings("S(F)", l.shape(&room));
    const g = l.group(0);
    try testing.expect(g.foreign_object);
    try testing.expect(g.clips);
    try testing.expect(!g.filter);
    const cover = Pictures.fileOf(g.coverage.?.handle);
    try expectHas(cover, "<g id=\"fo\" x=\"0\" y=\"0\" width=\"100\" height=\"100\" clip-path=\"url(#c)\" style=\"");
    try expectHas(cover, "filter:url(#poweros-cover)!important");
    try expectHas(cover, "clip-path:url(#c)!important");
    try expectHas(cover, "><rect x=\"0\" y=\"0\" width=\"100\" height=\"100\" style=\"fill:#fff;");
    try expectHas(cover, "<g style=\"display:none\"><rect id=\"r\"");
    try expectHas(cover, "<filter id=\"poweros-cover\" filterUnits=\"userSpaceOnUse\"");
    try expectHasNot(cover, "<foreignObject");
    // Its group masks the page's group by the coverage.
    var masked = false;
    for (l.page.display.items()) |item| {
        if (item.kind != .group) continue;
        const fx = l.page.fx.effects.items()[item.effect].group;
        if (fx.masks[1] == 1) masked = true;
    }
    try testing.expect(masked);
}

test "a group's mask and filter around a <foreignObject> drawn by the page on all the group holds (row22 rule 21), undone in its slices: its coverage file its graphics flooded, the filter's region that of its <filter>; the filter made into primitives - a blur of 5 user units through the svg's scale of 2 a deviation of 10 -; a filter holding feImage left to the slices" {
    var l: Laid = .{};
    try l.init("<!DOCTYPE html><html><head><style>body{margin:0}</style></head><body><svg id=s width=400 height=200 viewBox=\"0 0 200 100\" style=\"display:block\">" ++
        "<defs><mask id=m><rect width=50 height=100 fill=white /></mask><filter id=blur x=-0.5 y=-0.5 width=2 height=2><feGaussianBlur stdDeviation=5 /></filter></defs>" ++
        "<g id=gm mask=\"url(#m)\" filter=\"url(#blur)\"><rect id=in width=10 height=10 /><foreignObject id=fo width=100 height=100><div>a</div></foreignObject></g><rect id=after width=5 height=5 />" ++ tail);
    defer l.deinit();
    var room: [32]u8 = undefined;
    try testing.expectEqualStrings("(SF)S", l.shape(&room));
    const g = l.group(0);
    try testing.expect(!g.foreign_object);
    try testing.expect(g.filter);
    try testing.expect(!g.clips);
    const cover = Pictures.fileOf(g.coverage.?.handle);
    try expectHas(cover, "<g id=\"gm\" mask=\"url(#m)\" filter=\"url(#blur)\" style=\"opacity:1!important");
    try expectHas(cover, "mask:url(#m)!important");
    try expectHas(cover, "<g style=\"display:none\"><rect id=\"after\"");
    try expectHasNot(cover, "<g style=\"display:none\"><rect id=\"in\"");
    try expectHas(cover, "<filter id=\"poweros-cover\" x=\"-0.5\" y=\"-0.5\" width=\"2\" height=\"2\"><feFlood");
    for ([_]usize{ 0, 1 }) |k| {
        const one = l.slice(k);
        try expectHas(one, "style=\"mask:none!important;filter:none!important\"");
    }
    // The blur, 5 user units at a scale of 2.
    var found = false;
    for (l.page.display.items()) |item| {
        if (item.kind != .group) continue;
        const fx = l.page.fx.effects.items()[item.effect].group;
        if (fx.filters[1] == 0) continue;
        const f = l.page.fx.filters.items()[fx.filters[0]];
        try testing.expectEqual(@as(u32, 1), f.graph[1]);
        const p = l.page.fx.primitives.items()[f.graph[0]].p;
        try testing.expectEqual(vector.FILTER_GAUSSIAN_BLUR, p.kind);
        try testing.expectApproxEqAbs(@as(f32, 10), p.as.blur.deviation_x, 0.001);
        found = true;
    }
    try testing.expect(found);

    var other: Laid = .{};
    try other.init(head ++ "<g id=gp filter=\"url(#pict)\"><foreignObject id=fo width=100 height=100><div>a</div></foreignObject></g>" ++ tail);
    defer other.deinit();
    try testing.expectEqualStrings("F", other.shape(&room));
}

test "what an svg's graphics after a <foreignObject> hide of it from the pointer, as Chrome 158 finds it (row22 rule 25): a circle over its link the svg's; a clip by an address around it cutting off what it holds; the link found where nothing covers it" {
    var l: Laid = .{};
    try l.init(head ++ "<foreignObject id=fo width=200 height=100><a id=link href=\"#x\" style=\"display:block;height:100px\">link</a></foreignObject><circle id=over cx=150 cy=50 r=20 fill=red />" ++ tail);
    defer l.deinit();
    var room: [32]u8 = undefined;
    try testing.expectEqualStrings("FS", l.shape(&room));
    // The test's slice is opaque everywhere it draws the circle.
    try testing.expectEqualStrings("s", l.hitName(150, 50));
    try testing.expectEqualStrings("s", l.hitName(20, 50));

    var bare: Laid = .{};
    try bare.init(head ++ "<circle id=under cx=150 cy=50 r=20 fill=red /><foreignObject id=fo width=200 height=100><a id=link href=\"#x\" style=\"display:block;height:100px\">link</a></foreignObject>" ++ tail);
    defer bare.deinit();
    try testing.expectEqualStrings("SF", bare.shape(&room));
    try testing.expectEqualStrings("link", bare.hitName(150, 50));

    // The test's coverage is opaque in its left half.
    var clipped: Laid = .{};
    try clipped.init(head ++ "<g clip-path=\"url(#c)\"><foreignObject id=fo width=200 height=100><a id=link href=\"#x\" style=\"display:block;height:100px\">link</a></foreignObject></g>" ++ tail);
    defer clipped.deinit();
    try testing.expectEqualStrings("(F)", clipped.shape(&room));
    try testing.expectEqualStrings("link", clipped.hitName(50, 50));
    try testing.expectEqualStrings("s", clipped.hitName(150, 50));
}

test "an SVG filter's region through the svg's matrix on whole pixels where floats leave it a hair off them, as Chrome 158 takes it (row22 rule 21): 120% of 100 pixels from -10% is 120 pixels, the layer taking as many as it is wide; a region between pixels kept between them" {
    const svg_filter = @import("../page/svg_filter.zig");
    var tenth: f32 = -0.1;
    var whole: f32 = 1.2;
    _ = .{ &tenth, &whole };
    try testing.expect(whole * 100 != 120);
    const near = svg_filter.through(.{ .e = 10 }, .{ 10 + tenth * 100, 20, whole * 100, 30.5 });
    try testing.expectEqual([4]f32{ 10, 20, 120, 30.5 }, near);
    const between = svg_filter.through(.{ .a = 2, .d = 2 }, .{ 0.3, 0, 10, 10 });
    try testing.expectEqual([4]f32{ 0.6, 0, 20, 20 }, between);
}
