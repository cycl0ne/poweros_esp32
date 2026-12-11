// SPDX-License-Identifier: MIT
//! `-webkit-line-clamp` as Chrome 158 clamps (html.library 1.56, Blink's
//! legacy line clamp): the block holding the line it clamps at, and each
//! block it is in, ends there, an ellipsis ending that line; what comes
//! after is laid out where it follows and drawn, found and scrolled to,
//! overflowing the clamping block where nothing cuts it off. The
//! numbers are Chrome's `getBoundingClientRect`s, `scrollHeight`s and
//! hits for the same markup, in pixels from the top left of the nearest
//! `.c` container. Lines are 20 pixels high (`font: 16px/20px`), so no
//! font is measured but where text is drawn; the scroll bars are
//! Chrome's classic ones, 15 pixels thick. Where text is measured, its
//! characters are those half an em wide in Liberation Serif, as every
//! one is in the test's font, and the ellipsis an em wide in both.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const dom = @import("../dom.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Node = tree.Node;
const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    /// Whether something was not as Chrome has it: each told of, the
    /// test failed at its end (`done`).
    failed: bool = false,

    fn init(laid: *Laid, html: []const u8) !void {
        // The ellipsis an em wide, as Liberation Serif's is - its `b`,
        // `d` and `x` half of one, as the test's font has each.
        laid.* = .{ .doc = undefined, .page = undefined, .fixed = .{ .wide_ellipsis = true } };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(1000, 800);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) !*const Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// The `.c` container `n` is in, as a box on the page.
    fn container(laid: *Laid, n: *const Node) !page_mod.Rect {
        var up = n.parent;
        while (up) |p| : (up = p.parent) {
            const v = tree.attributeValue(p, "class") orelse continue;
            if (std.mem.eql(u8, v, "c")) return laid.page.nodeBox(p) orelse error.NoBox;
        }
        return error.NoContainer;
    }

    /// `id`'s left, top, width and height as Chrome has them, in pixels.
    fn expect(laid: *Laid, id: []const u8, x: f64, y: f64, w: f64, h: f64) !void {
        const n = try laid.node(id);
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        const c = try laid.container(n);
        const got = [4]i32{ r.x - c.x, r.y - c.y, r.width, r.height };
        const want = [4]f64{ x, y, w, h };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        for (got, want, names) |g, v, name| {
            const in64: i32 = @intFromFloat(@round(v * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ id, name, @as(f64, @floatFromInt(g)) / unit, v });
                laid.failed = true;
            }
        }
    }

    /// The scrolling of `id`'s box as Chrome has it, in pixels: its
    /// `scrollHeight`, and how far down it may be scrolled.
    fn expectScroll(laid: *Laid, id: []const u8, height: f64, most_y: f64) !void {
        const s = laid.page.nodeScroll(try laid.node(id)) orelse return error.NoScroller;
        const got = [2]i32{ s.height, s.most_y };
        const want = [2]f64{ height, most_y };
        const names = [2][]const u8{ "scroll height", "most y" };
        for (got, want, names) |g, v, name| {
            const in64: i32 = @intFromFloat(@round(v * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ id, name, @as(f64, @floatFromInt(g)) / unit, v });
                laid.failed = true;
            }
        }
    }

    /// The text drawn in the `.c` container `cid`, line by line as Chrome
    /// draws it: each line's texts in the order drawn, a space between,
    /// the lines joined by " / " - an empty line among them empty.
    fn expectDrawn(laid: *Laid, cid: []const u8, want: []const u8) !void {
        const c = laid.page.nodeBox(try laid.node(cid)) orelse return error.NoBox;
        const Drawn = struct { line: i32, text: []const u8 };
        var all: [32]Drawn = undefined;
        var n: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .text or n == all.len) continue;
            if (item.x < c.x or item.x >= c.x + c.width or item.baseline < c.y or item.baseline >= c.y + c.height) continue;
            all[n] = .{ .line = @divFloor(item.baseline - c.y, 20 * unit), .text = item.text };
            n += 1;
        }
        // In the order drawn within a line.
        std.sort.insertion(Drawn, all[0..n], {}, struct {
            fn less(_: void, a: Drawn, b: Drawn) bool {
                return a.line < b.line;
            }
        }.less);
        var buf: [256]u8 = undefined;
        var len: usize = 0;
        var line: i32 = 0;
        for (all[0..n], 0..) |d, i| {
            if (i > 0 and d.line == line) {
                buf[len] = ' ';
                len += 1;
            }
            while (line < d.line) : (line += 1) {
                @memcpy(buf[len..][0..3], " / ");
                len += 3;
            }
            @memcpy(buf[len..][0..d.text.len], d.text);
            len += d.text.len;
        }
        const got = std.mem.trimStart(u8, buf[0..len], " / ");
        if (!std.mem.eql(u8, got, want)) {
            std.debug.print("#{s}: drawn \"{s}\", Chrome \"{s}\"\n", .{ cid, got, want });
            laid.failed = true;
        }
    }

    /// What is at (`x`, `y`) pixels from the top left of the `.c`
    /// container `cid`: the element Chrome's `elementFromPoint` gives
    /// (`element`), and the text its `caretRangeFromPoint` is in, the
    /// text of `text`'s element.
    fn expectHit(laid: *Laid, cid: []const u8, x: i32, y: i32, element: []const u8, text: []const u8) !void {
        const c = laid.page.nodeBox(try laid.node(cid)) orelse return error.NoBox;
        const hit = laid.page.hit(c.x + x * unit, c.y + y * unit) orelse return error.NoHit;
        const e = try laid.node(element);
        const t = (try laid.node(text)).first;
        if (hit.node != e or hit.place.node != t) {
            std.debug.print("hit at {d},{d} in #{s}: not #{s}, its text\n", .{ x, y, cid, element });
            laid.failed = true;
        }
    }

    fn done(laid: *Laid) !void {
        if (laid.failed) return error.TestExpectedEqual;
    }
};

const style = "<!DOCTYPE html><style>body { margin: 0; font: 16px/20px serif } .w { width: 80px; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2 } .c { float: left; width: 120px; height: 160px; position: relative } .f { float: left; width: 20px }</style>";

test "-webkit-line-clamp as Chrome 158 clamps: the block holding the line it clamps at ends there, an ellipsis ending that line, and so does each block it is in - with its end padding and border, not its margin -, the clamping one as high as that; the lines after it laid out where they would be and drawn, overflowing; a block after them where it follows, ending after its first line or block" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class=c id=cA><div class=w id=A>a<br>b<br><span id=A3>c</span><br><span id=A4>d</span></div><div id=Aafter>after</div></div>
        \\<div class=c id=cB><div class=w id=B><div id=B1>a<br>b<br>c</div><div id=B2 style="height: 30px">d</div><div id=B3>e<br>f</div></div><div id=Bafter>after</div></div>
        \\<div class=c id=cE><div class=w id=E><div id=X><div id=Y>a<br>b<br>c</div><div id=Z>d</div></div><div id=X2>e</div></div><div id=Eafter>after</div></div>
        \\<div class=c id=cF><div class=w id=F><div id=F1 style="padding-bottom: 10px; border-bottom: 3px solid blue; margin-bottom: 7px">a<br>b<br>c</div><div id=F2>d</div></div><div id=Fafter>after</div></div>
        \\<div class=c id=cG><div class=w id=G style="padding: 5px; border: 2px solid green">a<br>b<br>c</div><div id=Gafter>after</div></div>
        \\<div class=c id=cH><div class=w id=H><div id=H1 style="height: 100px">a<br>b<br>c</div><div id=H2>d</div></div><div id=Hafter>after</div></div>
        \\<div class=c id=cJ><div class=w id=J style="-webkit-line-clamp: 3"><div id=J1 style="margin-bottom: 10px">a<br>b</div><div id=J2 style="margin-top: 15px">c<br>d</div><div id=J3>e</div></div><div id=Jafter>after</div></div>
        \\<div class=c id=cN><div class=w id=N><div id=N1 style="display: flow-root">a<br>b<br>c</div><div id=N2>d<br>e<br>f</div><div id=N3>g</div></div></div>
        \\<div class=c id=cU><div class=w id=U style="width: 40px">aaa bbb ccc ddd</div></div>
        \\<div class=c id=cZ><div class=w id=Z1><div id=Z1a>a<br>b<br>c</div><div id=Z1b>d<br>e<br>f</div><div id=Z1c><div id=Z1c1>g<br>h</div><div id=Z1c2>i<br>j</div></div></div></div>
        \\<div class=c id=cY><div class=w id=Y1><div>a<br>b</div><div id=Y1s><div id=Y1s1 style="height: 30px"></div><div id=Y1s2>x<br>y</div></div><div id=Y1t>t</div></div></div>
        \\<div class=c id=cY2><div class=w id=Y2><div>a<br>b</div><div id=Y2s><div id=Y2s1></div><div id=Y2s2>x<br>y</div></div><div id=Y2t>t</div></div></div>
        \\<div class=c id=cY3><div class=w id=Y3><div>a<br>b</div><div id=Y3s style="padding-bottom: 5px; border-bottom: 2px solid">x<br>y</div><div id=Y3t>t</div></div></div>
        \\<div class=c id=cY4><div class=w id=Y4><div>a<br>b</div><div id=Y4s style="min-height: 50px">x<br>y<br>z</div><div id=Y4t>t</div></div></div>
        \\<div class=c id=cQ><div class=w id=Q style="line-clamp: 3; -webkit-line-clamp: 2">a<br>b<br>c<br>d<br>e</div><div id=Qafter>after</div></div>
    );
    defer laid.deinit();
    // The lines after it where they would be: below the block, under
    // what follows it.
    try laid.expect("A", 0, 0, 80, 40);
    try laid.expect("Aafter", 0, 40, 120, 20);
    // (Its spans 16 pixels high in the test's font, 17 in Chrome's.)
    try laid.expect("A3", 0, 42, 8, 16);
    try laid.expect("A4", 0, 62, 8, 16);
    try laid.expectDrawn("cA", "a / b \u{2026} / c after / d");
    // In a block of its flow: that one ends with it, what follows it
    // below that, each block of it after its first line.
    try laid.expect("B", 0, 0, 80, 40);
    try laid.expect("B1", 0, 0, 80, 40);
    try laid.expect("B2", 0, 40, 80, 30);
    try laid.expect("B3", 0, 70, 80, 20);
    try laid.expect("Bafter", 0, 40, 120, 20);
    try laid.expectDrawn("cB", "a / b \u{2026} / c d after /  / e / f");
    try laid.expect("E", 0, 0, 80, 40);
    try laid.expect("X", 0, 0, 80, 40);
    try laid.expect("Y", 0, 0, 80, 40);
    try laid.expect("Z", 0, 40, 80, 20);
    try laid.expect("X2", 0, 40, 80, 20);
    try laid.expect("Eafter", 0, 40, 120, 20);
    // Its end padding and border with it, its margin not.
    try laid.expect("F", 0, 0, 80, 53);
    try laid.expect("F1", 0, 0, 80, 53);
    try laid.expect("F2", 0, 60, 80, 20);
    try laid.expect("Fafter", 0, 53, 120, 20);
    try laid.expect("G", 0, 0, 94, 54);
    try laid.expect("Gafter", 0, 54, 120, 20);
    // A height given kept.
    try laid.expect("H", 0, 0, 80, 100);
    try laid.expect("H1", 0, 0, 80, 100);
    try laid.expect("H2", 0, 100, 80, 20);
    try laid.expect("Hafter", 0, 100, 120, 20);
    // Margins between the blocks before it as they are.
    try laid.expect("J", 0, 0, 80, 75);
    try laid.expect("J1", 0, 0, 80, 40);
    try laid.expect("J2", 0, 55, 80, 20);
    try laid.expect("J3", 0, 75, 80, 20);
    try laid.expect("Jafter", 0, 75, 120, 20);
    // A formatting context of its own: its lines none of those counted.
    try laid.expect("N", 0, 0, 80, 100);
    try laid.expect("N1", 0, 0, 80, 60);
    try laid.expect("N2", 0, 60, 80, 40);
    try laid.expect("N3", 0, 100, 80, 20);
    try laid.expect("U", 0, 0, 40, 40);
    try laid.expectDrawn("cU", "aaa / bbb \u{2026} / ccc / ddd");
    // Past the clamp, a block ends after the first line or block in its
    // flow - an empty one too -, with its end padding and border, within
    // its least height.
    try laid.expect("Z1", 0, 0, 80, 40);
    try laid.expect("Z1a", 0, 0, 80, 40);
    try laid.expect("Z1b", 0, 40, 80, 20);
    try laid.expect("Z1c", 0, 60, 80, 20);
    try laid.expect("Z1c1", 0, 60, 80, 20);
    try laid.expect("Z1c2", 0, 80, 80, 20);
    try laid.expect("Y1s", 0, 40, 80, 30);
    try laid.expect("Y1s2", 0, 70, 80, 20);
    try laid.expect("Y1t", 0, 70, 80, 20);
    try laid.expect("Y2s", 0, 40, 80, 0);
    try laid.expect("Y2s2", 0, 40, 80, 20);
    try laid.expect("Y2t", 0, 40, 80, 20);
    try laid.expect("Y3s", 0, 40, 80, 27);
    try laid.expect("Y3t", 0, 67, 80, 20);
    try laid.expect("Y4s", 0, 40, 80, 50);
    try laid.expect("Y4t", 0, 90, 80, 20);
    // `-webkit-line-clamp` with `line-clamp`: Chrome 158 has only the
    // first, and so it clamps.
    try laid.expect("Q", 0, 0, 80, 40);
    try laid.expect("Qafter", 0, 40, 120, 20);
    try laid.expectDrawn("cQ", "a / b \u{2026} / c after / d / e");
    try laid.done();
}

test "-webkit-line-clamp as Chrome 158 clamps: its floats drawn whole, what follows laid out beside them where it follows; the ellipsis only where a line or a box in the flow - an empty one too - comes after the line it clamps at, else nothing clamped" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class=c id=cR><div class=w id=R><div class=f id=RF style="height: 70px"></div>a<br>b<br>c<br>d</div><div id=Rafter>after</div></div>
        \\<div class=c id=cT><div class=w id=T><div id=T1>a<br>b<br>c</div><div class=f id=TF style="height: 30px"></div><div id=T2><span id=T2s>d</span></div></div><div id=Tafter>after</div></div>
        \\<div class=c id=cL1><div class=w id=L1><div>a<br>b</div><div id=L1x style="height: 20px"></div></div><div id=L1after>after</div></div>
        \\<div class=c id=cL2><div class=w id=L2><div>a<br>b</div><div></div></div></div>
        \\<div class=c id=cL3><div class=w id=L3>a<br>b<div class=f style="height: 50px"></div></div></div>
        \\<div class=c id=cL4><div class=w id=L4>a<br>b<br><span></span></div></div>
        \\<div class=c id=cL5><div class=w id=L5 style="-webkit-line-clamp: 3">a<br>b</div></div>
    );
    defer laid.deinit();
    try laid.expect("R", 0, 0, 80, 40);
    try laid.expect("RF", 0, 0, 20, 70);
    try laid.expect("Rafter", 0, 40, 120, 20);
    try laid.expect("T", 0, 0, 80, 40);
    try laid.expect("T1", 0, 0, 80, 40);
    try laid.expect("TF", 0, 40, 20, 30);
    try laid.expect("T2", 0, 40, 80, 20);
    try laid.expect("T2s", 20, 42, 8, 16);
    try laid.expect("L1", 0, 0, 80, 40);
    try laid.expect("L1x", 0, 40, 80, 20);
    try laid.expect("L1after", 0, 40, 120, 20);
    try laid.expectDrawn("cL1", "a / b \u{2026} / after");
    try laid.expect("L2", 0, 0, 80, 40);
    try laid.expectDrawn("cL2", "a / b \u{2026}");
    // A float after it, an empty line: not clamped, the float held in.
    try laid.expect("L3", 0, 0, 80, 70);
    try laid.expectDrawn("cL3", "a / b");
    try laid.expect("L4", 0, 0, 80, 40);
    try laid.expectDrawn("cL4", "a / b");
    try laid.expect("L5", 0, 0, 80, 40);
    try laid.expectDrawn("cL5", "a / b");
    try laid.done();
}

test "-webkit-line-clamp as Chrome 158 clamps: the lines after the one it clamps at found where they are drawn, under what is drawn over them; scrolled to by a box that scrolls them or holds them; its baseline that line's" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class=c id=cA><div class=w id=A>a<br>b<br><span id=A3>c</span><br><span id=A4>d</span></div><div id=Aafter>after</div></div>
        \\<div class=c id=cK><div class=w id=K style="overflow: hidden">a<br>b<br>c<br>d</div></div>
        \\<div class=c id=cM><div class=w id=M style="overflow: auto">a<br>b<br>c<br>d</div></div>
        \\<div class=c id=cP><div id=P style="overflow: auto; height: 50px; width: 100px"><div class=w id=O>a<br>b<br>c<br>d</div></div></div>
        \\<div class=c id=Ic>x<span class=w id=I style="display: -webkit-inline-box"><div>a<br>b<br>c</div><div>d</div></span>x</div>
    );
    defer laid.deinit();
    try laid.expectHit("cA", 3, 70, "A4", "A4");
    try laid.expectHit("cA", 3, 50, "Aafter", "Aafter");
    try laid.expect("K", 0, 0, 80, 40);
    try laid.expectScroll("K", 80, 40);
    try laid.expect("M", 0, 0, 80, 40);
    try laid.expectScroll("M", 80, 40);
    try laid.expect("O", 0, 0, 80, 40);
    try laid.expectScroll("P", 80, 30);
    // An inline one on the line it is in by the line it clamps at.
    try laid.expect("I", 8, 0, 80, 40);
    try laid.expectDrawn("Ic", "a / x b \u{2026} x / c d");
    try laid.done();
}

test "-webkit-line-clamp as Chrome 158 clamps, its element restyled: clamped again at another line, unclamped, and clamped by line-clamp, which hides what is after" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<div class=c id=cA><div class=w id=A>a<br>b<br>c<br>d</div><div id=Aafter>after</div></div>
    );
    defer laid.deinit();
    const a: *Node = @constCast(try laid.node("A"));
    try laid.expect("A", 0, 0, 80, 40);
    try laid.expectDrawn("cA", "a / b \u{2026} / c after / d");
    if (!dom.setAttribute(laid.doc, a, "style", "-webkit-line-clamp: 3")) return error.OutOfMemory;
    try laid.page.layOut(1000, 800);
    try laid.expect("A", 0, 0, 80, 60);
    try laid.expectDrawn("cA", "a / b / c \u{2026} / d after");
    if (!dom.setAttribute(laid.doc, a, "style", "-webkit-line-clamp: none")) return error.OutOfMemory;
    try laid.page.layOut(1000, 800);
    try laid.expect("A", 0, 0, 80, 80);
    try laid.expectDrawn("cA", "a / b / c / d / after");
    if (!dom.setAttribute(laid.doc, a, "style", "-webkit-line-clamp: none; line-clamp: 2")) return error.OutOfMemory;
    try laid.page.layOut(1000, 800);
    try laid.expect("A", 0, 0, 80, 40);
    try laid.expectDrawn("cA", "a / b \u{2026} / after");
    try laid.done();
}

test "the ellipsis a line ends with one of the rectangles of what it is put after as Chrome 158 measures it - a clamp's and text-overflow's: a <br>'s, and an inline element's it is in with no background, border, padding, margin, outline or position of its own, nor one of those between" {
    var laid: Laid = undefined;
    try laid.init(style ++
        \\<style>.t { width: 50px; overflow: hidden; white-space: nowrap; text-overflow: ellipsis }</style>
        \\<div class=c id=cK1><div class=w><span id=k1>x<br>b<br>d</span></div></div>
        \\<div class=c id=cK2><div class=w>x<br>b<br id=k2>d</div></div>
        \\<div class=c id=cK3><div class=w>x<br><span id=k3>b</span><br>d</div></div>
        \\<div class=c id=cK4><div class=w>x<br><span id=k4o>b<span id=k4></span></span><div>d</div></div></div>
        \\<div class=c id=cK5><div class=w>x<br><span id=k5 style="background: yellow">b<br></span>d</div></div>
        \\<div class=c id=cK6><div class=w>x<br><span id=k6 style="padding-right: 2px">b<br></span>d</div></div>
        \\<div class=c id=cK7><div class=w>x<br><span id=k7o><em id=k7>b<br></em></span>d</div></div>
        \\<div class=c id=cK8><div class=w>x<br><span id=k8o><span id=k8 style="position: relative">b<br></span></span>d</div></div>
        \\<div class=c id=cK9><div class=w style="width: 40px">xx<br><span id=k9>bbbbbb</span><span id=k9b><br></span>dd</div></div>
        \\<div class=c id=cK10><div class=w style="direction: rtl"><span id=k10>x<br>b<br>d</span></div></div>
        \\<div class=c id=cK11><div class=w style="overflow: hidden"><span id=k11>x<br>b<br>d</span></div></div>
        \\<div class=c id=cK12><div class=w>x<br><span id=k12>b</span><br id=k12br>d</div><div id=k12after>after</div></div>
        \\<div class=c id=cT1><div class=t><span id=t1>bbbbbbbbbb</span></div></div>
        \\<div class=c id=cT2><div class=t><span id=t2>bbbb</span>dddd</div></div>
        \\<div class=c id=cT3><div class=t><span id=t3 style="background: yellow">bbbb</span>dddd</div></div>
        \\<div class=c id=cT4><div class=t><span id=t4o>bb<span id=t4>bb</span></span>dddd</div></div>
        \\<div class=c id=cT5><div class=t style="direction: rtl"><span id=t5>bbbb</span>dddd</div></div>
        \\<div class=c id=cT6><div class=t style="white-space: normal">bb<br><span id=t6>bbbb</span>dddd</div></div>
        \\<div class=c id=cL1><div style="line-clamp: 2; width: 80px"><span id=l1>x<br>b<br>d</span></div></div>
        \\<style>.p { padding-right: 6px; border-right: 4px solid transparent }</style>
        \\<div class=c id=cM1><div class=w>x<br><span class=p>b<br id=m1></span>d</div></div>
        \\<div class=c id=cM2><div class=w>x<br><span class=p>b</span><br id=m2>d</div></div>
        \\<div class=c id=cM3><div class=w>x<br><span style="margin-right: 10px">b</span><br id=m3>d</div></div>
        \\<div class=c id=cM4><div class=w>x<br><span id=m4>b</span><span class=p></span><div>d</div></div></div>
        \\<div class=c id=cM5><div class=w style="direction: rtl">x<br><span class=p>b</span><br id=m5>d</div></div>
    );
    defer laid.deinit();
    // (Text 16 pixels high in the test's font, 2 below its line's top;
    // 17 in Chrome's, 1 below.) The ellipsis after the `<br>` that ends
    // the line it clamps at: that `<br>`'s box, and with the box of the
    // inline element it is in.
    try laid.expect("k1", 0, 2, 24, 56);
    try laid.expect("k2", 8, 22, 16, 16);
    try laid.expect("k3", 0, 22, 8, 16);
    try laid.expect("k12", 0, 22, 8, 16);
    try laid.expect("k12br", 8, 22, 16, 16);
    try laid.expect("k12after", 0, 40, 120, 20);
    // After a text where no `<br>` follows it; not an empty element's
    // after it.
    try laid.expect("k4o", 0, 22, 24, 16);
    try laid.expect("k4", 8, 22, 0, 16);
    // An element with a box fragment of its own measured by that: not
    // with it, nor one it is in.
    try laid.expect("k5", 0, 22, 8, 16);
    try laid.expect("k6", 0, 22, 10, 16);
    try laid.expect("k7o", 0, 22, 24, 16);
    try laid.expect("k7", 0, 22, 24, 16);
    try laid.expect("k8o", 0, 22, 8, 16);
    try laid.expect("k8", 0, 22, 8, 16);
    // A text cut for it, the `<br>` after it not shown: the text's.
    try laid.expect("k9", 0, 22, 48, 16);
    try laid.expect("k9b", 48, 22, 0, 16);
    // Right to left, at its left; cut off by its block.
    try laid.expect("k10", 56, 2, 24, 56);
    try laid.expect("k11", 0, 2, 24, 56);
    // `text-overflow`'s: the text's it cuts, or the one it follows.
    try laid.expect("t1", 0, 2, 80, 16);
    try laid.expect("t2", 0, 2, 48, 16);
    try laid.expect("t3", 0, 2, 32, 16);
    try laid.expect("t4o", 0, 2, 48, 16);
    try laid.expect("t4", 16, 2, 32, 16);
    // (Right to left, at its left as laid out, as its block scrolled
    // to show its start - Chrome's at -14 -: what it holds reaching left
    // past it moved right as far, `Scroll.lead`.)
    try laid.expect("t5", 0, 2, 32, 16);
    try laid.expect("t6", 0, 22, 48, 16);
    // `line-clamp`'s, which Chrome 158 has not: as its
    // `-webkit-line-clamp`'s, the lines after it hidden, none of its
    // rectangles.
    try laid.expect("l1", 0, 2, 24, 36);
    // A clamp's put where what it follows ends: the `<br>` past the
    // inline boxes ended before it, with their end margins, not one it
    // is in; a text before the end padding and border of the box it is
    // in, and of one after it, which it is drawn over.
    try laid.expect("m1", 8, 22, 16, 16);
    try laid.expect("m2", 18, 22, 16, 16);
    try laid.expect("m3", 18, 22, 16, 16);
    try laid.expect("m4", 0, 22, 24, 16);
    try laid.expect("m5", 46, 22, 16, 16);
    try laid.done();
}
