// SPDX-License-Identifier: MIT
//! Review of round 40's painting and hit testing of positioned boxes
//! in blocks split from inline boxes (html.library 1.78), each answer
//! Chrome 159's: such boxes ordered within their stacking context by
//! z-index and then tree order beside the context's other layers - a
//! negative one in an opacity span over a positioned box before the
//! span, a later positioned box over a `z-index: 5` one only where its
//! own is higher -; the boxes seen through one inline box's opacity
//! painted in one group with its parts, so translucent siblings blend
//! within it, not each on its own; the damage of hovering an inline box
//! whose opacity such a box is seen through as large as painting the
//! page again finds; nothing found where a box's `clip-path` cuts it off;
//! a `position-area` whose anchor reaches past the frame's edge (an area
//! turned inside out) putting the box toward the anchor on the frame's
//! side.

const std = @import("std");
const testing = std.testing;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;
const damage_mod = page_mod.damage_mod;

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

    fn node(l: *Laid, id: []const u8) !*const Node {
        return tree.findId(l.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// The `id` of the element found at (`x`, `y`) pixels, "none" for
    /// nothing or an element without one.
    fn hitId(l: *Laid, x: i32, y: i32) []const u8 {
        const h = l.page.hit(x * unit, y * unit) orelse return "none";
        const n = h.node orelse return "none";
        return tree.attributeValue(n, "id") orelse "none";
    }
};

/// The last opaque rectangle painted over a point outside any group with
/// less than full opacity - the colour seen there - with the clips
/// around it.
fn colourAt(page: *page_mod.Page, x: i32, y: i32) u32 {
    const px = x * unit + unit / 2;
    const py = y * unit + unit / 2;
    var shut: [1024]bool = undefined;
    var depth: usize = 0;
    var closed: usize = 0;
    var found: u32 = 0;
    for (page.display.items()) |item| {
        const in = px >= item.x and py >= item.y and px < item.x +| item.width and py < item.y +| item.height;
        switch (item.kind) {
            .clip => {
                shut[depth] = !in;
                if (!in) closed += 1;
                depth += 1;
            },
            .unclip => {
                depth -= 1;
                if (shut[depth]) closed -= 1;
            },
            .rect => if (in and closed == 0 and item.colour >> 24 == 0xFF) {
                found = item.colour;
            },
            else => {},
        }
    }
    return found;
}

/// How many groups of the display list have opacity `opacity`.
fn groupsOf(page: *page_mod.Page, opacity: f32) usize {
    var n: usize = 0;
    for (page.display.items()) |item| {
        if (item.kind != .group) continue;
        switch (page.fx.effects.items()[item.effect]) {
            .group => |g| if (g.opacity == opacity) {
                n += 1;
            },
            else => {},
        }
    }
    return n;
}

const order_html =
    \\<!DOCTYPE html><style>body{margin:10px;font:20px/30px monospace} .o{position:relative;background:rgb(255,165,0)} .p{position:relative;background:rgb(0,0,255)}</style>
    \\<div style="height:30px"><span id=o1 class=o style="top:60px">orange-orange</span></div>
    \\<div><span style="opacity:.99">AA<div id=b1 style="height:30px"><span id=p1 class=p style="z-index:-1">blue-blue-blue</span></div>BB</span></div>
    \\<div style="margin-top:30px"><span style="opacity:.99">AA<div id=b2 style="height:30px"><span id=p2 class=p style="z-index:5">blue-blue-blue</span></div>BB</span></div>
    \\<div style="margin-top:-60px"><span id=o2 class=o style="z-index:6">orange-orange</span></div>
;

test "positioned boxes in blocks split from opacity spans (1.78): ordered by z-index and tree order among their stacking context's layers, as Chrome 159 paints and finds them" {
    var l: Laid = .{};
    try l.init(order_html);
    defer l.deinit();
    // p1 (z-index -1) over o1 (z-index auto, before it): the span, a
    // stacking context of its own in Blink, painted after o1 with p1 in
    // it - found as p1's block, over its negative layer, as Chrome finds
    // it.
    try testing.expectEqual(@as(u32, 0xFF0000FF), colourAt(l.page, 15, 85));
    try testing.expectEqualStrings("b1", l.hitId(15, 85));
    // o2 (z-index 6) over p2 (z-index 5).
    try testing.expectEqual(@as(u32, 0xFFFFA500), colourAt(l.page, 15, 205));
    try testing.expectEqualStrings("o2", l.hitId(15, 205));
}

const shared_html =
    \\<!DOCTYPE html><style>body{margin:10px;font:20px/30px monospace} .p{position:relative;background:rgb(0,0,255);color:white}</style>
    \\<div>xx <span style="opacity:.5;background:rgb(255,0,0)">AAAA<div style="height:30px"><span id=i1 class=p style="top:15px">aaaa</span><span id=i2 class=p style="left:-40px">bbbb</span></div>BBBB</span></div>
;

test "one group for what is seen through an opacity span (1.78): its parts and the positioned boxes in its block painted in one, as Chrome 159 paints them" {
    var l: Laid = .{};
    try l.init(shared_html);
    defer l.deinit();
    // Its two parts and the two positioned boxes, one run: one group, as
    // Blink's one effect node; four before the review.
    try testing.expectEqual(@as(usize, 1), groupsOf(l.page, 0.5));
    try testing.expectEqualStrings("i2", l.hitId(30, 45));
}

const hover_html =
    \\<!DOCTYPE html><style>body{margin:0;font:16px/20px monospace} #s{opacity:.6;background:yellow} #s:hover{opacity:.3}
    \\.p{position:relative;background:blue} .q{position:absolute;background:green;width:30px;height:30px;left:150px}</style>
    \\<div>ab <span id=s>xx<div style="height:20px">blk <span class=p style="z-index:-1;top:5px">neg</span><span class=q></span></div>yy</span> cd</div>
;

test "damage of an opacity span hovered (1.78): the positioned boxes seen through it in the area painted again, as painting the page again whole finds" {
    var l: Laid = .{};
    try l.init(hover_html);
    defer l.deinit();
    const hover = sdk_html.HTMLSTATE_HOVER;
    _ = try l.page.setState(try l.node("s"), hover, hover);
    const whole = damage_mod.between(l.page.spare.items(), &l.page.spare_fx, l.page.display.items(), &l.page.fx, l.page.viewportRect());
    const w = switch (whole) {
        .part => |r| r,
        else => return error.NotAPart,
    };
    switch (l.page.changed) {
        .all => {},
        .nothing => return error.NothingDamaged,
        .part => |g| try testing.expect(g[0] <= w[0] and g[1] <= w[1] and g[2] >= w[2] and g[3] >= w[3]),
    }
}

const clip_path_html =
    \\<!DOCTYPE html><style>body{margin:0}</style>
    \\<div id=a style="clip-path:inset(10px round 20px);margin:20px;height:150px;width:200px;background:red"></div>
    \\<div id=b style="clip-path:inset(10px);margin:20px;height:150px;width:200px;background:red;transform:rotate(10deg)"></div>
;

test "clip-path (1.78): nothing found where it cuts a box off, through the box's transform too, as Chrome 159 finds nothing there" {
    var l: Laid = .{};
    try l.init(clip_path_html);
    defer l.deinit();
    try testing.expectEqualStrings("none", l.hitId(25, 25));
    try testing.expectEqualStrings("a", l.hitId(45, 45));
    try testing.expectEqualStrings("a", l.hitId(120, 95));
    // A corner the rounding cuts off.
    try testing.expectEqualStrings("none", l.hitId(35, 35));
    // Past its inset, turned: above its top edge where the box's own
    // border box still is.
    try testing.expectEqualStrings("b", l.hitId(120, 265));
    try testing.expectEqualStrings("none", l.hitId(205, 210));
}

const inverted_area_html =
    \\<!DOCTYPE html><style>body{margin:0}.r{position:relative;width:50px;height:50px;margin-bottom:30px}.a{position:absolute;left:40px;top:5px;width:30px;height:10px;anchor-name:--a}.p{position:absolute;position-anchor:--a;width:5px;height:5px}</style>
    \\<div class=r id=r1><div class=a></div><div class=p id=p1 style="position-area:bottom right"></div></div>
    \\<div class=r id=r2><div class=a></div><div class=p id=p2 style="position-area:bottom span-right"></div></div>
    \\<div class=r id=r3><div class=a style="left:60px"></div><div class=p id=p3 style="position-area:bottom right"></div></div>
    \\<div class=r id=r4><div class=a style="left:-40px"></div><div class=p id=p4 style="position-area:bottom left"></div></div>
;

test "position-area turned inside out (1.78): an anchor past its frame's edge, the box put on the frame's side of the anchor's edge, as Chrome 159 puts it" {
    var l: Laid = .{};
    try l.init(inverted_area_html);
    defer l.deinit();
    // Chrome's left of each box from its container's.
    const cases = [_]struct { []const u8, []const u8, i32 }{
        .{ "p1", "r1", 65 }, .{ "p2", "r2", 40 }, .{ "p3", "r3", 85 }, .{ "p4", "r4", -40 },
    };
    for (cases) |c| {
        const b = l.page.nodeBox(try l.node(c[0])) orelse return error.NoBox;
        const r = l.page.nodeBox(try l.node(c[1])) orelse return error.NoBox;
        try testing.expectEqual(c[2] * unit, b.x - r.x);
        try testing.expectEqual(15 * unit, b.y - r.y);
    }
}
