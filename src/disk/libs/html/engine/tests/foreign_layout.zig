// SPDX-License-Identifier: MIT
//! SVG's `<foreignObject>` laid out (html.library 1.59), against what
//! Chrome 158 lays out: the box a drawn foreignObject makes - a block
//! that is a flow root and a stacking context, its svg's child, at its
//! svg's content box's corner, its `width` and `height` its border
//! box's whatever its style says, drawn where its matrix puts it - and
//! what it holds laid out in it as in any block: percentages of it,
//! the boxes positioned absolutely and `fixed` in it, a vertical
//! writing mode its own. Which elements in it make boxes, what `:has()`
//! sees through it, and a state in it styling the page again whole.
//! The test font sets a line 16 pixels high; Chrome's 18 where it
//! differs.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const position = @import("../page/position.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Box = box_mod.Box;
const Node = tree.Node;
const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    pictures: page_tests.HostPictures = .{},

    fn init(laid: *Laid, text: []const u8) !void {
        try laid.initAs(text, false);
    }

    /// An XML document's (`xml`) or an HTML one's, laid out 800 by 600
    /// as Chrome's were measured.
    fn initAs(laid: *Laid, text: []const u8, xml: bool) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, text, .{ .xml = xml })).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = laid.pictures.pictures(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) *const Node {
        return tree.findId(laid.doc.public.node, id).?;
    }

    /// The box the element `id` makes: its own, not a pseudo-element's.
    fn box(laid: *Laid, id: []const u8) ?*const Box {
        return find(laid.page.root orelse return null, laid.node(id));
    }

    fn find(b: *const Box, n: *const Node) ?*const Box {
        if (b.node == n and b.pseudo == .none and !b.flags.anonymous) return b;
        var c = b.first;
        while (c) |x| : (c = x.next) {
            if (find(x, n)) |f| return f;
        }
        return null;
    }
};

/// The place and size of the box of `id` as layout left it - x and y in
/// its parent's border box -, in pixels.
fn expectBox(laid: *Laid, id: []const u8, expected: [4]i32) !void {
    const b = laid.box(id) orelse {
        std.debug.print("#{s}: no box\n", .{id});
        return error.TestUnexpectedResult;
    };
    const got = [4]i32{ b.x, b.y, b.width, b.height };
    const want = [4]i32{ expected[0] * unit, expected[1] * unit, expected[2] * unit, expected[3] * unit };
    if (!mem.eql(i32, &got, &want)) {
        std.debug.print("#{s}: {any}, expected {any} (64ths)\n", .{ id, got, want });
        return error.TestExpectedEqual;
    }
}

/// The matrix of the drawn foreignObject `id`: from its own space into
/// its svg's content box.
fn expectMatrix(laid: *Laid, id: []const u8, expected: [6]f32) !void {
    const f = laid.box(id).?.foreign.?;
    const m = f.matrix;
    const got = [6]f32{ m.a, m.b, m.c, m.d, m.e, m.f };
    for (got, expected) |g, e| {
        if (@abs(g - e) > 1e-3) {
            std.debug.print("#{s}: matrix {any}, expected {any}\n", .{ id, got, expected });
            return error.TestExpectedEqual;
        }
    }
}

test "a foreignObject's box: a block flow root and stacking context, its svg's child at its content box's corner, its width and height its border box's, its x and y in its matrix" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<svg id=s width=300 height=200 style="display: block"><rect width=10 height=10 /><foreignObject id=fo x=20 y=30 width=100 height=50><div id=d>Hello</div></foreignObject><circle r=5 /></svg>
    );
    defer laid.deinit();
    const svg = laid.box("s").?;
    const fo = laid.box("fo").?;
    try testing.expect(svg.flags.replaced);
    try testing.expectEqual(svg, fo.parent.?);
    try testing.expectEqual(fo, svg.first.?);
    try testing.expectEqual(fo, svg.last.?);
    try testing.expectEqual(box_mod.Kind.block, fo.kind);
    try testing.expect(fo.flags.flow_root and fo.flags.stacking);
    try testing.expect(!fo.flags.positioned);
    try testing.expectEqual(svg, fo.foreign.?.svg);
    // Chrome: svg `0,0,300,200`, fo `20,30,100,50`, div `20,30,100,18`.
    try expectBox(&laid, "s", .{ 0, 0, 300, 200 });
    try expectBox(&laid, "fo", .{ 0, 0, 100, 50 });
    try expectMatrix(&laid, "fo", .{ 1, 0, 0, 1, 20, 30 });
    try expectBox(&laid, "d", .{ 0, 0, 100, 16 });
    // Drawn between the graphics before and after it.
    var foreigns: usize = 0;
    for (svg.svg_items) |item| switch (item) {
        .foreign => |b| {
            try testing.expectEqual(fo, b);
            foreigns += 1;
        },
        else => {},
    };
    try testing.expectEqual(@as(usize, 1), foreigns);
    // Cut off at its border box, and its svg at its own (Blink's
    // `svg.css`).
    try testing.expect(fo.flags.clips);
    try testing.expectEqual(@import("sdk").css.Overflow.hidden, svg.style.box.overflow_x);
}

test "a foreignObject is its own block formatting context: a paragraph's margin stays in it, inline content makes its lines" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<svg width=300 height=200 style="display: block"><foreignObject id=a x=20 y=30 width=100 height=50><p id=p>Hello</p></foreignObject>
        \\<foreignObject id=b x=20 y=30 width=100 height=50><div id=d><p id=q>Hello</p></div></foreignObject>
        \\<foreignObject id=c x=20 y=30 width=100 height=50>Bare text</foreignObject></svg>
    );
    defer laid.deinit();
    // Chrome: p `20,46,100,18` (offsetTop 16); `div > p` collapses into
    // the div, at 46 both, but not out of the foreignObject.
    try expectBox(&laid, "p", .{ 0, 16, 100, 16 });
    try expectBox(&laid, "d", .{ 0, 16, 100, 16 });
    try expectBox(&laid, "q", .{ 0, 0, 100, 16 });
    try testing.expect(laid.box("c").?.flags.lines);
}

test "a foreignObject's width and height are its border box's whatever its box-sizing, its paddings and borders inside" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .p { padding: 5px 7px; border: 3px solid red } .q { box-sizing: border-box; padding: 10px }</style>
        \\<svg width=300 height=200 style="display: block"><foreignObject id=a class=p x=20 y=30 width=100 height=50><div id=d>x</div></foreignObject>
        \\<foreignObject id=b class=q x=20 y=30 width=100 height=50><div id=e style="height: 20px"></div></foreignObject></svg>
    );
    defer laid.deinit();
    // Chrome: fo `20,30,100,50`, div `30,38,80,18`; border-box, padding
    // 10: div `30,40,80,20`.
    try expectBox(&laid, "a", .{ 0, 0, 100, 50 });
    try expectBox(&laid, "d", .{ 10, 8, 80, 16 });
    try expectBox(&laid, "b", .{ 0, 0, 100, 50 });
    try expectBox(&laid, "e", .{ 10, 10, 80, 20 });
}

test "a foreignObject is a block whatever its display, position, float, margins, least and greatest sizes say" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .s { height: 18px }</style>
        \\<svg width=300 height=200 style="display: block">
        \\<foreignObject id=f style="display: flex" x=20 y=30 width=100 height=50><div id=f1 class=s></div><div id=f2 class=s></div></foreignObject>
        \\<foreignObject id=g style="display: grid; grid-template-columns: 1fr 1fr" x=20 y=30 width=100 height=50><div id=g1 class=s></div><div id=g2 class=s></div></foreignObject>
        \\<foreignObject id=i style="display: inline" x=20 y=30 width=100 height=50></foreignObject>
        \\<foreignObject id=ab style="position: absolute; left: 100px; top: 100px" x=20 y=30 width=100 height=50></foreignObject>
        \\<foreignObject id=r style="position: relative; left: 100px; top: 100px" x=20 y=30 width=100 height=50></foreignObject>
        \\<foreignObject id=fl style="float: right" x=20 y=30 width=100 height=50></foreignObject>
        \\<foreignObject id=m style="margin: 10px" x=20 y=30 width=100 height=50><div id=m1 class=s></div></foreignObject>
        \\<foreignObject id=mm style="min-width: 150px; max-height: 20px" x=20 y=30 width=100 height=50></foreignObject>
        \\</svg>
    );
    defer laid.deinit();
    // Chrome: the children of a flex or grid one stacked as blocks,
    // `20,30,100,18` then `20,48,100,18`.
    try expectBox(&laid, "f1", .{ 0, 0, 100, 18 });
    try expectBox(&laid, "f2", .{ 0, 18, 100, 18 });
    try expectBox(&laid, "g1", .{ 0, 0, 100, 18 });
    try expectBox(&laid, "g2", .{ 0, 18, 100, 18 });
    try testing.expectEqual(box_mod.Kind.block, laid.box("i").?.kind);
    // `20,30,100,50` each, its margin none, not positioned nor floated.
    for ([_][]const u8{ "f", "g", "i", "ab", "r", "fl", "m", "mm" }) |id| {
        try expectBox(&laid, id, .{ 0, 0, 100, 50 });
        try expectMatrix(&laid, id, .{ 1, 0, 0, 1, 20, 30 });
        const b = laid.box(id).?;
        try testing.expectEqual(box_mod.Out.none, b.out);
        try testing.expect(!b.flags.positioned);
        try testing.expectEqual([4]i32{ 0, 0, 0, 0 }, b.margin);
    }
    try expectBox(&laid, "m1", .{ 0, 0, 100, 18 });
}

test "percentages in a foreignObject are of its content box, viewport units of the page" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<svg width=300 height=200 style="display: block"><foreignObject x=20 y=30 width=100 height=50><div id=p style="height: 100%; width: 50%"></div></foreignObject>
        \\<foreignObject x=20 y=30 width=100 height=50><div id=v style="height: 10vh; width: 10vw"></div></foreignObject>
        \\<foreignObject x=20 y=30 width=100 height=50 style="padding: 5px"><div id=q style="height: 100%"></div></foreignObject></svg>
    );
    defer laid.deinit();
    // Chrome: `20,30,50,50`; `20,30,80,60` in an 800 by 600 page.
    try expectBox(&laid, "p", .{ 0, 0, 50, 50 });
    try expectBox(&laid, "v", .{ 0, 0, 80, 60 });
    try expectBox(&laid, "q", .{ 5, 5, 90, 40 });
}

test "a foreignObject holds the boxes positioned absolutely and fixed in it, though it is not positioned" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .t { width: 10px; height: 10px }</style>
        \\<svg width=300 height=200 style="display: block; margin: 40px 0 0 60px"><foreignObject id=fo x=20 y=30 width=100 height=50>
        \\<div style="height: 18px"></div><div id=st class=t style="position: absolute"></div>
        \\<div id=a class=t style="position: absolute; top: 5px; left: 5px"></div><div id=f class=t style="position: fixed; top: 7px; left: 9px"></div>
        \\<div id=a2 class=t style="position: absolute; bottom: 0; right: 0"></div><div id=f2 class=t style="position: fixed; bottom: 0; right: 0"></div>
        \\</foreignObject></svg>
    );
    defer laid.deinit();
    const fo = laid.box("fo").?;
    try testing.expect(position.holdsFixed(fo));
    try testing.expectEqual(fo, position.containingBlockOf(laid.box("a").?).?);
    try testing.expectEqual(fo, position.containingBlockOf(laid.box("f").?).?);
    // Chrome, the foreignObject at `80,70`: abs `85,75`, fixed `89,77`,
    // both at the bottom right `170,110`, the static place below the
    // 18 pixels `80,88`.
    try expectBox(&laid, "a", .{ 5, 5, 10, 10 });
    try expectBox(&laid, "f", .{ 9, 7, 10, 10 });
    try expectBox(&laid, "a2", .{ 90, 40, 10, 10 });
    try expectBox(&laid, "f2", .{ 90, 40, 10, 10 });
    try expectBox(&laid, "st", .{ 0, 18, 10, 10 });
}

test "a foreignObject of no width or height, or of one in error, is 0 so; what it holds is laid out at 0 too" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { height: 20px }</style>
        \\<svg width=300 height=200 style="display: block">
        \\<foreignObject id=n x=20 y=30><div id=nd></div></foreignObject>
        \\<foreignObject id=w x=20 y=30 height=50><div id=wd></div></foreignObject>
        \\<foreignObject id=h x=20 y=30 width=100><div id=hd></div></foreignObject>
        \\<foreignObject id=neg x=20 y=30 width=-10 height=50></foreignObject>
        \\<foreignObject id=bad x=20 y=30 width=abc height=50></foreignObject>
        \\<foreignObject id=auto x=20 y=30 width=100 height=50 style="width: auto; height: auto"></foreignObject>
        \\</svg>
    );
    defer laid.deinit();
    // Chrome: `20,30,0,0` with its div `20,30,0,20`; `20,30,0,50`;
    // `20,30,100,0` with its div `20,30,100,20`.
    try expectBox(&laid, "n", .{ 0, 0, 0, 0 });
    try expectBox(&laid, "nd", .{ 0, 0, 0, 20 });
    try expectBox(&laid, "w", .{ 0, 0, 0, 50 });
    try expectBox(&laid, "wd", .{ 0, 0, 0, 20 });
    try expectBox(&laid, "h", .{ 0, 0, 100, 0 });
    try expectBox(&laid, "hd", .{ 0, 0, 100, 20 });
    try expectBox(&laid, "neg", .{ 0, 0, 0, 50 });
    try expectBox(&laid, "bad", .{ 0, 0, 0, 50 });
    try expectBox(&laid, "auto", .{ 0, 0, 0, 0 });
}

test "a foreignObject's size and place in user units: percentages of the viewport, a viewBox, an svg padded" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<svg width=300 height=200 style="display: block"><foreignObject id=p x=10% y=10% width=50% height=50%></foreignObject></svg>
        \\<svg width=300 height=200 viewBox="0 0 600 400" style="display: block"><foreignObject id=v x=10% y=10% width=50% height=50%><div id=vd style="height: 20px"></div></foreignObject></svg>
        \\<svg id=s width=300 height=200 style="display: block; padding: 4px 6px; border: 2px solid"><foreignObject id=b x=20 y=30 width=100 height=50></foreignObject></svg>
    );
    defer laid.deinit();
    // Chrome: `30,20,150,100`; with the viewBox the box `30,20,150,100`
    // on the screen, 300 by 200 in user units - the div 20 high in
    // them, 10 on the screen.
    try expectBox(&laid, "p", .{ 0, 0, 150, 100 });
    try expectMatrix(&laid, "p", .{ 1, 0, 0, 1, 30, 20 });
    try expectBox(&laid, "v", .{ 0, 0, 300, 200 });
    try expectMatrix(&laid, "v", .{ 0.5, 0, 0, 0.5, 30, 20 });
    try expectBox(&laid, "vd", .{ 0, 0, 300, 20 });
    // At the content box's corner, its border's and padding's in.
    try expectBox(&laid, "b", .{ 8, 6, 100, 50 });
    try expectMatrix(&laid, "b", .{ 1, 0, 0, 1, 20, 30 });
}

test "a foreignObject's writing mode, from its svg or its own: vertical, what it holds in its own frame; a vertical page's horizontal one in its own" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<svg width=200 height=100 style="display: block; writing-mode: vertical-rl"><foreignObject id=fo x=0 y=0 width=200 height=100><div id=d>Text</div></foreignObject></svg>
        \\<svg width=200 height=100 style="display: block"><foreignObject id=fo2 x=0 y=0 width=200 height=100 style="writing-mode: vertical-rl"><div id=d2>Text</div></foreignObject></svg>
    );
    defer laid.deinit();
    // Chrome: div `182,0,18,100` in the 200 by 100 foreignObject - its
    // line 18 wide there, 16 here. A vertical page's foreignObject
    // vertical too, as it inherits; one made horizontal its own.
    try expectBox(&laid, "fo", .{ 0, 0, 200, 100 });
    try expectBox(&laid, "d", .{ 184, 0, 16, 100 });
    try expectBox(&laid, "fo2", .{ 0, 0, 200, 100 });
    try expectBox(&laid, "d2", .{ 184, 0, 16, 100 });

    var page: Laid = undefined;
    try page.init(
        \\<!DOCTYPE html><html style="writing-mode: vertical-rl"><style>body { margin: 0 }</style>
        \\<svg width=200 height=100 style="display: block"><foreignObject id=v x=0 y=0 width=200 height=100><div id=vd>Text</div></foreignObject><foreignObject id=fo x=10 y=20 width=120 height=60 style="writing-mode: horizontal-tb"><div id=d style="height: 16px"></div><div id=e style="writing-mode: horizontal-tb; height: 10px"></div></foreignObject></svg>
    );
    defer page.deinit();
    try expectBox(&page, "vd", .{ 184, 0, 16, 100 });
    try expectBox(&page, "fo", .{ 0, 0, 120, 60 });
    try expectMatrix(&page, "fo", .{ 1, 0, 0, 1, 10, 20 });
    try expectBox(&page, "d", .{ 0, 0, 120, 16 });
    try expectBox(&page, "e", .{ 0, 16, 120, 10 });
}

test "what a foreignObject holds makes boxes as HTML does, but an SVG element other than an <svg>; in an XML file its children without XHTML's namespace none, its bare text and a body its own" {
    var laid: Laid = undefined;
    try laid.initAs(
        \\<svg xmlns="http://www.w3.org/2000/svg" xmlns:h="http://www.w3.org/1999/xhtml" width="400" height="200">
        \\<foreignObject id="a" x="0" y="0" width="200" height="100"><div id="s">no</div><rect id="r" width="5" height="5"/><h:div id="h">yes</h:div>bare</foreignObject>
        \\<foreignObject id="b" x="220" y="0" width="100" height="50"><body xmlns="http://www.w3.org/1999/xhtml" id="body"><p id="p">x</p></body></foreignObject>
        \\</svg>
    , true);
    defer laid.deinit();
    const a = laid.box("a").?;
    try testing.expect(laid.box("s") == null);
    try testing.expect(laid.box("r") == null);
    try expectBox(&laid, "h", .{ 0, 0, 200, 16 });
    // The bare text on a line of its own below.
    var texts: usize = 0;
    var c = a.first;
    while (c) |x| : (c = x.next) {
        if (x.flags.anonymous and x.kind == .block) texts += 1;
    }
    try testing.expect(texts >= 1);
    // Chrome: body `228,16,84,18` in the foreignObject at 220, 0 - its
    // margin 8, its paragraph's 16 collapsed through its top.
    try expectBox(&laid, "body", .{ 8, 16, 84, 16 });
    try expectBox(&laid, "p", .{ 0, 0, 84, 16 });
}

test "a foreignObject's content in the walk's places: :has() marks of elements in it and after it" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div:has(> b) { height: 9px } div:has(> i) { height: 7px } div:has(> u) { height: 5px }</style>
        \\<div id=x><u></u></div><svg width=300 height=200 style="display: block"><g><foreignObject x=0 y=0 width=100 height=50><div id=y><b></b></div><span><svg width=10 height=10><foreignObject width=5 height=5><div id=w><u></u></div></foreignObject></svg></span></foreignObject></g></svg>
        \\<div id=z><i></i></div>
    );
    defer laid.deinit();
    try expectBox(&laid, "x", .{ 0, 0, 800, 5 });
    try expectBox(&laid, "y", .{ 0, 0, 100, 9 });
    try expectBox(&laid, "w", .{ 0, 0, 5, 5 });
    try testing.expectEqual(@as(i32, 7 * unit), laid.box("z").?.height);
}

test "an element in a foreignObject styled again: the page laid out again whole, as one laid out so" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } #d:hover { color: red } #o:hover { color: red } #d:hover + #e { height: 30px } .e { height: 10px }</style>
        \\<svg id=s width=300 height=200 style="display: block"><foreignObject x=0 y=0 width=100 height=50><div id=d>x</div><div id=e class=e></div></foreignObject></svg><div id=o>o</div>
    );
    defer laid.deinit();
    try testing.expect(laid.page.records.get(laid.node("s")).?.foreign);
    // One outside it painted again alone, as before.
    try testing.expect(try laid.page.setState(laid.node("o"), sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER));
    try testing.expectEqual(page_mod.Redrawn.painted, laid.page.redrawn);
    try expectBox(&laid, "e", .{ 0, 16, 100, 10 });
    try testing.expect(try laid.page.setState(laid.node("d"), sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER));
    try testing.expectEqual(page_mod.Redrawn.laid_out, laid.page.redrawn);
    try expectBox(&laid, "e", .{ 0, 16, 100, 30 });
}

test "a foreignObject's overflow: hidden as SVG's sheet has it, visible where it says so, auto a scroll container of its own" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .big { width: 200px; height: 100px }</style>
        \\<svg width=300 height=200 style="display: block"><foreignObject id=h x=20 y=30 width=100 height=50><div class=big></div></foreignObject>
        \\<foreignObject id=v x=20 y=30 width=100 height=50 overflow=visible><div class=big></div></foreignObject>
        \\<foreignObject id=a x=20 y=30 width=100 height=50 style="overflow: auto"><div id=ad class=big></div></foreignObject>
        \\<foreignObject id=n x=20 y=30 width=100 height=50 style="overflow: auto"><div id=nd style="height: 10px"></div></foreignObject></svg>
    );
    defer laid.deinit();
    try testing.expect(laid.box("h").?.flags.clips);
    try testing.expect(!laid.box("v").?.flags.clips);
    // Chrome: `overflow: auto` over content 200 by 100 has both bars
    // inside its 100 by 50 border box; none where nothing overflows.
    const a = laid.box("a").?;
    try testing.expect(a.flags.scrolls);
    try expectBox(&laid, "a", .{ 0, 0, 100, 50 });
    const s = a.scroll orelse return error.TestUnexpectedResult;
    try testing.expect(s.bar_v > 0 and s.bar_h > 0);
    try expectBox(&laid, "nd", .{ 0, 0, 100, 10 });
    if (laid.box("n").?.scroll) |ns| try testing.expect(ns.bar_v == 0 and ns.bar_h == 0);
}

test "a foreignObject's content inherits from the SVG elements it is in; their text-decoration drawn on its text, their visibility its own" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<svg width=300 height=200 style="display: block; color: red; font-size: 20px; text-decoration: underline; direction: rtl"><g style="text-decoration: overline">
        \\<foreignObject id=fo x=0 y=0 width=200 height=100><div id=d>Text</div></foreignObject></g>
        \\<foreignObject id=hid x=0 y=0 width=200 height=100 style="visibility: hidden"><div id=h1>a</div><div id=h2 style="visibility: visible">b</div></foreignObject></svg>
    );
    defer laid.deinit();
    const fo = laid.box("fo").?;
    const d = laid.box("d").?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), d.style.text.color.argb);
    try testing.expectEqual(@as(f32, 20), d.style.font.size);
    try testing.expectEqual(@import("sdk").css.Direction.rtl, d.style.text.direction);
    // Chrome: the svg's underline drawn under the div's text, though the
    // div's own `text-decoration-line` is `none`: the foreignObject's box
    // draws its svg's and its group's lines.
    try testing.expect(!d.style.box.text_decoration_line.underline);
    try testing.expect(fo.style.box.text_decoration_line.underline and fo.style.box.text_decoration_line.overline);
    try testing.expect(laid.box("hid").?.flags.hidden);
    try testing.expect(laid.box("h1").?.flags.hidden);
    try testing.expect(!laid.box("h2").?.flags.hidden);
}

test "a foreignObject's columns: what it holds in columns as high as it is, past its width where it overflows" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 }</style>
        \\<svg width=300 height=200 style="display: block"><foreignObject id=fo x=10 y=10 width=100 height=50 style="columns: 2; column-gap: 0"><div style="height: 136px"></div></foreignObject></svg>
    );
    defer laid.deinit();
    // Chrome: three pieces, `10,10,50,50`, `60,10,50,50`, `110,10,50,36`.
    const fo = laid.box("fo").?;
    try expectBox(&laid, "fo", .{ 0, 0, 100, 50 });
    try testing.expect(fo.flags.multicol);
    try testing.expectEqual(@as(usize, 3), fo.multicol.?.pieces.len);
}

test "an svg in a foreignObject, a foreignObject in that: each laid out in its own; one in two others holds nothing" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { height: 18px }</style>
        \\<svg width=250 height=150 style="display: block"><foreignObject id=fo x=10 y=20 width=200 height=100><svg id=s2 width=150 height=80 style="display: block">
        \\<foreignObject id=fo2 x=5 y=6 width=50 height=30><div id=d2></div><svg id=s3 width=40 height=20 style="display: block"><foreignObject id=fo3 width=10 height=10><div id=d3></div></foreignObject></svg></foreignObject>
        \\</svg></foreignObject></svg>
    );
    defer laid.deinit();
    // Chrome, three levels: s2 `20,30,250,150` - here 150 by 80, its
    // own -, fo2 `35,56,50,30`, its div `35,56,50,18`.
    try expectBox(&laid, "s2", .{ 0, 0, 150, 80 });
    try expectBox(&laid, "fo2", .{ 0, 0, 50, 30 });
    try expectMatrix(&laid, "fo2", .{ 1, 0, 0, 1, 5, 6 });
    try expectBox(&laid, "d2", .{ 0, 0, 50, 18 });
    try expectBox(&laid, "s3", .{ 0, 18, 40, 20 });
    try expectBox(&laid, "fo3", .{ 0, 0, 10, 10 });
    try testing.expect(laid.box("d3") == null);
    try testing.expect(laid.box("fo3").?.first == null);
}

test "an svg whose foreignObject holds elements deep in each other: the boxes after it hung where they belong, the list of open elements grown under it" {
    var laid: Laid = undefined;
    try laid.init("<!DOCTYPE html><style>body { margin: 0 } p { margin: 0; height: 10px }</style><body><p id=before></p><svg id=s width=300 height=200 style=\"display: block\"><foreignObject width=100 height=100>" ++
        "<div>" ** 40 ++ "<span id=deep>x</span>" ++ "</div>" ** 40 ++ "</foreignObject></svg><p id=after></p>");
    defer laid.deinit();
    try expectBox(&laid, "before", .{ 0, 0, 800, 10 });
    try expectBox(&laid, "s", .{ 0, 10, 300, 200 });
    try expectBox(&laid, "after", .{ 0, 210, 800, 10 });
    try testing.expect(laid.box("deep") != null);
    try testing.expect(laid.box("after").?.parent == laid.box("s").?.parent);
}
