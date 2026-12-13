// SPDX-License-Identifier: MIT
//! SVG's `<foreignObject>` after row 22 (html.library 1.61), as Chrome
//! 158 has it: a state given an element in an `<svg>` that draws one -
//! one of its graphics, the foreignObject, what it holds - painted again
//! where only what is drawn changes, as anywhere else, and drawn as the
//! page laid out whole draws it; an element in a foreignObject - in a
//! box turned or scaled - scrolled to where Chrome's `scrollIntoView`
//! puts it; and a view timeline of a subject in one following it as
//! Chrome's does. Each number Chrome's (FOSCROLL/chrome t1, t2, t3).

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const data = @import("../data.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const scrolling = @import("../page/scrolling.zig");
const timelines = @import("../page/timelines.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const sdk_html = @import("sdk").html;

const unit = seam.unit;
const Node = tree.Node;

/// Pictures made from what their files hold: two of the same file the
/// same, two files apart told apart - an inline `<svg>`'s drawn 40 by
/// 20 -, and what a picture is drawn from is the file's (`hashOf`).
const Files = struct {
    held: [64]Held = undefined,
    count: usize = 0,
    room: [16384]u8 = undefined,

    const Held = struct { hash: u64, width: i32 = 0, height: i32 = 0 };

    fn pictures(f: *Files) seam.Pictures {
        return .{ .context = f, .vtable = &.{ .open = open, .close = close, .openIn = openIn } };
    }

    fn add(f: *Files, h: Held) ?*anyopaque {
        if (f.count == f.held.len) return null;
        f.held[f.count] = h;
        f.count += 1;
        return &f.held[f.count - 1];
    }

    fn open(context: *anyopaque, address: []const u8, _: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
        const f: *Files = @ptrCast(@alignCast(context));
        const room = data.room(address) orelse return null;
        if (room > f.room.len) return null;
        const bytes = data.decode(address, f.room[0..room]) orelse return null;
        size.* = .{ .width = 40 * unit, .height = 20 * unit, .drawn = true };
        return f.add(.{ .hash = std.hash.Wyhash.hash(0, bytes) });
    }

    fn openIn(context: *anyopaque, picture: *anyopaque, width: i32, height: i32) ?*anyopaque {
        const f: *Files = @ptrCast(@alignCast(context));
        const from: *const Held = @ptrCast(@alignCast(picture));
        return f.add(.{ .hash = from.hash, .width = width, .height = height });
    }

    fn close(_: *anyopaque, _: *anyopaque) void {}

    /// What a picture of the display list is drawn from: its file and
    /// the size it is made at.
    fn hashOf(f: *const Files, picture: *anyopaque) u64 {
        for (f.held[0..f.count]) |*h| {
            if (@as(*anyopaque, @ptrCast(@constCast(h))) == picture) return h.hash +% @as(u64, @bitCast(@as(i64, h.width))) *% 31 +% @as(u64, @bitCast(@as(i64, h.height)));
        }
        return 0;
    }
};

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    files: Files = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8, width: u32, height: u32) !void {
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = l.files.pictures(),
        });
        errdefer l.page.destroy();
        try l.page.layOut(width, height);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
    }

    fn node(l: *const Laid, id: []const u8) *const Node {
        return tree.findId(l.doc.public.node, id).?;
    }

    /// What the page draws: its display list, a picture by what it is
    /// drawn from.
    fn drawn(l: *const Laid) u64 {
        var h = std.hash.Wyhash.init(0);
        for (l.page.display.items()) |item| {
            h.update(std.mem.asBytes(&item.kind));
            h.update(std.mem.asBytes(&[_]i32{ item.x, item.y, item.width, item.height, item.baseline, item.stroke }));
            h.update(std.mem.asBytes(&item.colour));
            h.update(std.mem.asBytes(&item.effect));
            h.update(item.text);
            if (item.picture) |p| h.update(std.mem.asBytes(&l.files.hashOf(p)));
        }
        // And the groups' opacities, which a group of an svg's element
        // that holds a foreignObject draws with.
        for (l.page.fx.effects.items()) |e| switch (e) {
            .group => |g| h.update(std.mem.asBytes(&g.opacity)),
            else => {},
        };
        return h.final();
    }
};

const restyle_html =
    \\<!DOCTYPE html><html><head><meta charset="utf-8"><style>body{margin:0;font:16px/normal serif}
    \\#r:hover{fill:rgb(255,0,0)} #d:hover{color:rgb(255,0,0);background:rgb(255,255,0)} #fo:hover{background:rgb(0,255,0)}
    \\#g:hover{opacity:0.5} #g:hover #r2{stroke:blue} #e:hover{outline:2px solid red} #s:hover #d{text-decoration:underline}
    \\#p:hover{padding:10px} #b:hover{transform:rotate(10deg)}
    \\</style></head><body>
    \\<div id=top style="height:20px">top</div>
    \\<svg id=s width=400 height=300 viewBox="0 0 200 150" style="display:block;margin-left:10px">
    \\<rect id=r x=0 y=0 width=50 height=50 fill="rgb(0,0,255)"/>
    \\<g id=g opacity="0.9"><rect id=r2 x=10 y=60 width=50 height=50 fill="rgb(0,128,0)"/>
    \\<foreignObject id=fo x=60 y=20 width=100 height=80><div id=d style="height:20px">fo <span id=e>text</span></div><p id=p style="margin:0">para</p></foreignObject></g>
    \\<g id=b><rect x=150 y=100 width=20 height=20 /><foreignObject x=150 y=120 width=40 height=20><div id=bd>b</div></foreignObject></g>
    \\<rect id=r3 x=170 y=0 width=30 height=30 fill="rgb(0,0,0)"/>
    \\</svg><div id=after style="height:20px">after</div></body></html>
;

/// A state given `id` of `l`: redrawn as said, and drawn as a page laid
/// out whole with the same state draws.
fn expectHovered(l: *Laid, whole: *Laid, id: ?[]const u8, redrawn: page_mod.Redrawn) !void {
    const was = l.page.user.hover;
    if (id) |name| {
        _ = try l.page.setState(l.node(name), sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER);
    } else if (was) |n| {
        _ = try l.page.setState(n, sdk_html.HTMLSTATE_HOVER, 0);
    }
    if (l.page.redrawn != redrawn) {
        std.debug.print("hover {s}: {s}, wanted {s}\n", .{ id orelse "none", @tagName(l.page.redrawn), @tagName(redrawn) });
        return error.TestExpectedEqual;
    }
    whole.page.user.hover = if (id) |name| whole.node(name) else null;
    try whole.page.layOut(500, 400);
    if (l.drawn() != whole.drawn()) {
        std.debug.print("hover {s}: drawn otherwise than laid out whole\n", .{id orelse "none"});
        return error.TestExpectedEqual;
    }
}

test "an element in an svg that draws a foreignObject given :hover - one of its graphics, the foreignObject, what it holds, a group around it - painted again where only what is drawn changes, its graphics' stretches made again, drawn as the page laid out whole draws it; laid out again where its size changes or what places the foreignObject does, as anywhere else (Chrome 158 relays out only the foreignObject's content then, or nothing)" {
    var l: Laid = .{};
    try l.init(restyle_html, 500, 400);
    defer l.deinit();
    var whole: Laid = .{};
    try whole.init(restyle_html, 500, 400);
    defer whole.deinit();
    try testing.expectEqual(l.drawn(), whole.drawn());
    // What the foreignObject holds: a colour, a background.
    try expectHovered(&l, &whole, "d", .painted);
    // A graphic before it: its stretch made again.
    try expectHovered(&l, &whole, "r", .painted);
    // The foreignObject's own background.
    try expectHovered(&l, &whole, "fo", .painted);
    // A group around it less opaque - its group drawn so - and a graphic
    // in it stroked.
    try expectHovered(&l, &whole, "r2", .painted);
    // An outline in a line of what it holds, its block hovered too.
    try expectHovered(&l, &whole, "e", .painted);
    // A graphic after it.
    try expectHovered(&l, &whole, "r3", .painted);
    // Nothing hovered.
    try expectHovered(&l, &whole, null, .painted);
    // What it holds laid out otherwise: laid out again whole.
    try expectHovered(&l, &whole, "p", .laid_out);
    try expectHovered(&l, &whole, "d", .laid_out);
    // A group that places a foreignObject turned: laid out again whole.
    try expectHovered(&l, &whole, "bd", .laid_out);
    try expectHovered(&l, &whole, "d", .laid_out);
    try expectHovered(&l, &whole, "r", .painted);
}

test "a pointer going back and forth over what a foreignObject holds makes its box's style once for each state, not each time" {
    var l: Laid = .{};
    try l.init(restyle_html, 500, 400);
    defer l.deinit();
    var seen: [2]?*const anyopaque = .{ null, null };
    for (0..6) |i| {
        _ = try l.page.setState(l.node("fo"), sdk_html.HTMLSTATE_HOVER, if (i % 2 == 0) sdk_html.HTMLSTATE_HOVER else 0);
        try testing.expectEqual(page_mod.Redrawn.painted, l.page.redrawn);
        const style: *const anyopaque = foBox(l.page.root.?).?.style;
        if (seen[i % 2]) |had| try testing.expect(had == style) else seen[i % 2] = style;
    }
    try testing.expect(seen[0] != seen[1]);
}

fn foBox(box: *const box_mod.Box) ?*const box_mod.Box {
    if (box.foreign != null) if (box.node) |n| if (std.mem.eql(u8, tree.attributeValue(n, "id") orelse "", "fo")) return box;
    var c = box.first;
    while (c) |k| : (c = k.next) {
        if (foBox(k)) |f| return f;
    }
    return null;
}

const T = "<div style=\"height:40px\"></div><div id=t tabindex=0 style=\"height:20px;width:60px;background:red\"></div>";
const head = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><style>body{margin:0;font:16px/normal serif}</style></head><body>";

inline fn svgOf(comptime inner: []const u8) []const u8 {
    return "<svg id=s width=400 height=400 viewBox=\"0 0 200 200\" style=\"display:block;margin-left:100px\">" ++ inner ++ "</svg>";
}

inline fn foOf(comptime inner: []const u8, comptime attributes: []const u8) []const u8 {
    return "<foreignObject id=fo x=50 y=50 width=100 height=100 " ++ attributes ++ ">" ++ inner ++ "</foreignObject>";
}

/// Where `reveal` scrolls to show `#t`: the viewport's place, and the
/// place of the box `scroller` names, in pixels.
fn revealed(l: *Laid, scroller: ?[]const u8) ![3]f32 {
    const t = (try l.page.reveal(l.node("t"))) orelse return error.NoBox;
    var inner: f32 = 0;
    if (scroller) |name| {
        const s = scrolling.scrollerOf(l.page, l.node(name)) orelse return error.NoScroller;
        inner = @as(f32, @floatFromInt(s.at[1])) / unit;
    }
    return .{ @as(f32, @floatFromInt(t.x)) / unit, @as(f32, @floatFromInt(t.y)) / unit, inner };
}

fn expectNear(got: [3]f32, want: [3]f32, name: []const u8) !void {
    for (got, want) |g, w| {
        if (@abs(g - w) > 0.6) {
            std.debug.print("{s}: {d:.2},{d:.2},{d:.2}, Chrome {d:.2},{d:.2},{d:.2}\n", .{ name, got[0], got[1], got[2], want[0], want[1], want[2] });
            return error.TestExpectedApproxEqAbs;
        }
    }
}

test "an element in a foreignObject scrolled into view (RevealNode, the focus) where Chrome 158's scrollIntoView puts it: its box where it is drawn - the svg's viewBox scaling it, a group turning it -, taken into each box that scrolls it and cut to its scrollport - the foreignObject's own, `overflow: hidden` - on the way out; a box that scrolls in a scaled foreignObject scrolled in its own units; a box a CSS transform moves where it is drawn" {
    const cases = [_]struct { name: []const u8, html: []const u8, scroller: ?[]const u8 = null, want: [3]f32 }{
        .{ .name = "scaled", .html = head ++ "<div style=\"height:1000px\"></div>" ++ svgOf(foOf(T, "")) ++ "<div style=\"height:2000px;width:3000px\"></div>", .want = .{ 0, 1180, 0 } },
        .{ .name = "turned", .html = head ++ "<div style=\"height:1000px\"></div>" ++ svgOf("<g transform=\"rotate(30 100 100)\">" ++ foOf(T, "") ++ "</g>") ++ "<div style=\"height:2000px;width:3000px\"></div>", .want = .{ 0, 1087.68, 0 } },
        .{ .name = "in a scroller", .html = head ++ "<div style=\"height:200px\"></div><div id=sc style=\"height:300px;width:600px;overflow:auto\"><div style=\"height:500px\"></div>" ++ svgOf("<g transform=\"rotate(30 100 100)\">" ++ foOf(T, "") ++ "</g>") ++ "<div style=\"height:800px\"></div></div><div style=\"height:2000px\"></div>", .scroller = "sc", .want = .{ 0, 200, 587.68 } },
        .{ .name = "scroller in it", .html = head ++ "<div style=\"height:1000px\"></div>" ++ svgOf(foOf("<div id=sc2 style=\"height:60px;overflow:auto\"><div style=\"height:100px\"></div><div id=t style=\"height:10px;background:red\"></div><div style=\"height:100px\"></div></div>", "")) ++ "<div style=\"height:2000px\"></div>", .scroller = "sc2", .want = .{ 0, 1100, 100 } },
        .{ .name = "CSS transform", .html = head ++ "<div style=\"height:1000px\"></div><div style=\"transform:translateY(300px) scale(2);transform-origin:0 0;margin-left:100px\">" ++ T ++ "</div><div style=\"height:2000px\"></div>", .want = .{ 0, 1380, 0 } },
    };
    for (cases) |c| {
        var l: Laid = .{};
        try l.init(c.html, 800, 600);
        defer l.deinit();
        try expectNear(try revealed(&l, c.scroller), c.want, c.name);
    }
}

/// The progress of `#t`'s first animation with the viewport scrolled to
/// `y` pixels.
fn progressAt(l: *Laid, y: i32) !f64 {
    _ = try l.page.scrollNode(null, 0, y * unit);
    const n = l.node("t");
    const rec = l.page.records.get(n) orelse return error.NoRecord;
    return timelines.progressOf(l.page, n, rec.style.animations, 0);
}

test "a view timeline of a subject in a foreignObject as Chrome 158 follows it: in the foreignObject's own box, `overflow: hidden`, which cannot be scrolled; with `overflow: visible` in the viewport, its corner placed through the svg's viewBox, a group's turn and the foreignObject's own transform, its size as laid out, the svg's CSS transform left out; a CSS transform left out; one of a box that cannot be scrolled active, a scroll timeline of it not" {
    const kf = "<style>@keyframes a{from{opacity:0}to{opacity:1}} #t{view-timeline:--v;animation:a linear both;animation-timeline:--v}</style>";
    const spacer = "<div style=\"height:1000px\"></div>";
    const tail = "<div style=\"height:2000px\"></div>";
    const vis = "style=\"overflow:visible\"";
    const cases = [_]struct { name: []const u8, html: []const u8, at: [3]i32, want: [3]f64 }{
        .{ .name = "hidden", .html = head ++ kf ++ spacer ++ svgOf(foOf(T, "")) ++ tail, .at = .{ 0, 800, 1400 }, .want = .{ 0.5, 0.5, 0.5 } },
        .{ .name = "scaled", .html = head ++ kf ++ spacer ++ svgOf(foOf(T, vis)) ++ tail, .at = .{ 600, 800, 1100 }, .want = .{ 0.03226, 0.35484, 0.83871 } },
        .{ .name = "turned", .html = head ++ kf ++ spacer ++ svgOf("<g transform=\"rotate(30 100 100)\">" ++ foOf(T, vis) ++ "</g>") ++ tail, .at = .{ 600, 800, 1100 }, .want = .{ 0.10857, 0.43115, 0.91502 } },
        .{ .name = "moved", .html = head ++ kf ++ spacer ++ svgOf(foOf(T, vis ++ " transform=\"translate(0 50)\"")) ++ tail, .at = .{ 700, 800, 1200 }, .want = .{ 0.03226, 0.19355, 0.83871 } },
        .{ .name = "svg moved by CSS", .html = head ++ kf ++ spacer ++ "<svg id=s width=400 height=400 viewBox=\"0 0 200 200\" style=\"display:block;margin-left:100px;transform:translateY(100px)\">" ++ foOf(T, vis) ++ "</svg>" ++ tail, .at = .{ 600, 800, 1100 }, .want = .{ 0.03226, 0.35484, 0.83871 } },
        .{ .name = "CSS transform", .html = head ++ kf ++ spacer ++ "<div style=\"transform:translateY(300px) scale(2);transform-origin:0 0;margin-left:100px\"><div style=\"height:40px\"></div><div id=t style=\"height:20px;width:60px\"></div></div>" ++ tail, .at = .{ 600, 800, 1000 }, .want = .{ 0.25806, 0.58065, 0.90323 } },
    };
    for (cases) |c| {
        var l: Laid = .{};
        try l.init(c.html, 800, 600);
        defer l.deinit();
        for (c.at, c.want) |y, want| {
            const got = try progressAt(&l, y);
            if (!(@abs(got - want) < 0.002)) {
                std.debug.print("{s} at {d}: {d:.5}, Chrome {d:.5}\n", .{ c.name, y, got, want });
                return error.TestExpectedApproxEqAbs;
            }
        }
    }
    // A box that cannot be scrolled: its view timeline at the middle, its
    // scroll timeline inactive.
    var l: Laid = .{};
    try l.init(head ++ "<style>@keyframes a{from{opacity:0}to{opacity:1}} #t{view-timeline:--v;animation:a linear both;animation-timeline:--v} #u{animation:a linear both;animation-timeline:scroll(nearest)}</style>" ++
        "<div id=sc style=\"height:100px;width:200px;overflow:hidden\"><div style=\"height:40px\"></div><div id=t style=\"height:20px\"></div><div id=u style=\"height:10px\"></div></div>", 800, 600);
    defer l.deinit();
    try testing.expectApproxEqAbs(@as(f64, 0.5), try progressAt(&l, 0), 0.002);
    const u = l.node("u");
    try testing.expect(std.math.isNan(timelines.progressOf(l.page, u, l.page.records.get(u).?.style.animations, 0)));
    // The viewport that cannot be scrolled likewise (FOSCROLL/chrome t4:
    // 0.64516 in 400 by 300).
    var v: Laid = .{};
    try v.init(head ++ "<style>@keyframes a{from{opacity:0}to{opacity:1}} #t{height:10px;margin-top:100px;animation:a linear both;animation-timeline:view()}</style><div id=t></div>", 400, 300);
    defer v.deinit();
    try testing.expectApproxEqAbs(@as(f64, 0.64516), try progressAt(&v, 0), 0.002);
}

/// A press where `id` of `l` is drawn, at its middle, or at (`x`, `y`)
/// pixels where given.
fn pressDrawn(l: *Laid, id: []const u8, at: ?[2]i32) !u32 {
    const node = l.node(id);
    if (at) |p| return l.page.activate(node, p[0] * unit, p[1] * unit);
    const r = l.page.nodeSeenBox(node).?;
    return l.page.activate(node, r.x + @divTrunc(r.width, 2), r.y + @divTrunc(r.height, 2));
}

fn expectValue(l: *Laid, id: []const u8, want: []const u8) !void {
    var out: memory_mod.List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try testing.expect(try l.page.fieldValue(l.node(id), &out));
    try testing.expectEqualStrings(want, out.items());
}

test "a press taken into a box where it is drawn, as Chrome 158 takes it: a range in a scaled box or a foreignObject moved to the middle where its drawn middle is pressed; a popover centred by a transform not light dismissed by a press on it outside where it is laid out, by one outside it" {
    const range = "<input id=r type=range style=\"width:80px;margin:0;display:block\">";
    for ([_][]const u8{
        head ++ "<div style=\"transform:scale(2);transform-origin:0 0;margin-left:100px\">" ++ range ++ "</div>",
        head ++ svgOf(foOf(range, "")),
        head ++ svgOf("<g transform=\"rotate(30 100 100)\">" ++ foOf(range, "") ++ "</g>"),
    }) |html| {
        var l: Laid = .{};
        try l.init(html, 800, 600);
        defer l.deinit();
        _ = try pressDrawn(&l, "r", null);
        try expectValue(&l, "r", "50");
    }
    var l: Laid = .{};
    try l.init(head ++ "<button id=b popovertarget=p>open</button><div id=p popover style=\"position:fixed;inset:auto;left:50%;top:50%;transform:translate(-50%,-50%);width:200px;height:100px;margin:0;padding:0;border:0\">p</div>", 800, 600);
    defer l.deinit();
    _ = try pressDrawn(&l, "b", null);
    try testing.expect(l.page.top.has(l.node("p")));
    // Drawn at 300,250 to 500,350; laid out at 400,300 to 600,400.
    _ = try pressDrawn(&l, "p", .{ 320, 260 });
    try testing.expect(l.page.top.has(l.node("p")));
    _ = try l.page.activate(null, 700 * unit, 500 * unit);
    try testing.expect(!l.page.top.has(l.node("p")));
}
