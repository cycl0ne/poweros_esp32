// SPDX-License-Identifier: MIT
//! Anchor positioning (html.library 1.72, css.library 1.42): boxes
//! positioned absolutely placed by `anchor()`, `anchor-size()`,
//! `position-area`, `anchor-center` and the fallbacks of
//! `position-try-fallbacks`, against the boxes Chrome 159 gives the same
//! markup - its `getBoundingClientRect`s in pixels from the top left of
//! the nearest `.c` container -; which anchor a name finds (later in the
//! tree, `anchor-scope`); and an anchor moved by a state, its boxes laid
//! out again where it went. Boxes of set sizes stand for text, so no
//! font is measured.

const std = @import("std");
const testing = std.testing;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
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
    /// Whether a box was not where Chrome puts it: each told of, the
    /// test failed at its end (`done`).
    failed: bool = false,

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(1000, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) !*const Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    /// The border box of `id`, in 64ths, across from the left of its
    /// nearest `.c` container and down from its top - of the page where
    /// it is in none -, less how far that container is scrolled, as
    /// Chrome's `getBoundingClientRect` has it.
    fn rect(laid: *Laid, id: []const u8) ![4]i32 {
        const n = try laid.node(id);
        const r = laid.page.nodeBox(n) orelse return error.NoBox;
        var up = n.parent;
        while (up) |p| : (up = p.parent) {
            const v = tree.attributeValue(p, "class") orelse continue;
            var words = std.mem.tokenizeScalar(u8, v, ' ');
            while (words.next()) |word| {
                if (!std.mem.eql(u8, word, "c")) continue;
                const c = laid.page.nodeBox(p) orelse return error.NoBox;
                const s = laid.page.nodeScroll(p);
                const sx = if (s) |sc| sc.x else 0;
                const sy = if (s) |sc| sc.y else 0;
                return .{ r.x - c.x - sx, r.y - c.y - sy, r.width, r.height };
            }
        }
        return .{ r.x, r.y, r.width, r.height };
    }

    /// `id`'s left, top, width and height as Chrome has them, in pixels.
    fn expect(laid: *Laid, id: []const u8, x: f64, y: f64, w: f64, h: f64) !void {
        const got = try laid.rect(id);
        const want = [4]f64{ x, y, w, h };
        const names = [4][]const u8{ "x", "y", "width", "height" };
        var bad = false;
        for (got, want, names) |g, v, name| {
            const in64: i32 = @intFromFloat(@round(v * unit));
            if (g != in64) {
                std.debug.print("#{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ id, name, @as(f64, @floatFromInt(g)) / unit, v });
                bad = true;
            }
        }
        if (bad) laid.failed = true;
    }

    fn done(laid: *Laid) !void {
        if (laid.failed) return error.TestExpectedEqual;
    }
};

const doctype = "<!DOCTYPE html>";

const page_html = doctype ++
    \\<style>
    \\body { margin: 0 }
    \\.c { position: relative; width: 400px; height: 300px; margin: 10px }
    \\.a { position: absolute; width: 60px; height: 30px; background: green }
    \\.p { position: absolute; width: 40px; height: 20px; background: blue }
    \\@position-try --up { position-area: top span-right }
    \\</style>
    \\<div class=c id=c1>
    \\ <div class=a id=a1 style="left: 50px; top: 40px; anchor-name: --a1"></div>
    \\ <div class=p id=t1 style="top: anchor(--a1 bottom); left: anchor(--a1 left)"></div>
    \\ <div class=p id=t2 style="position-anchor: --a1; position-area: top center"></div>
    \\ <div class=p id=t3 style="right: anchor(--a1 left, 5px); bottom: calc(anchor(--a1 top) + 4px); width: anchor-size(--a1 width)"></div>
    \\ <div class=p id=t4 style="position-anchor: --a1; top: anchor(bottom); justify-self: anchor-center"></div>
    \\ <div class=p id=t5 style="top: anchor(--missing bottom); left: anchor(--missing left, 7px)"></div>
    \\ <div class=p id=t6 style="position-anchor: --a1; position-area: span-bottom span-x-end; width: auto; height: auto"><div style="width: 10px; height: 10px"></div></div>
    \\</div>
    \\<div class=c id=c2>
    \\ <div class=a id=a2 style="left: 150px; top: 250px; anchor-name: --a2"></div>
    \\ <div class=p id=f1 style="position-anchor: --a2; top: anchor(bottom); left: anchor(left); height: 40px; position-try-fallbacks: flip-block"></div>
    \\ <div class=p id=f2 style="position-anchor: --a2; position-area: bottom; position-try-fallbacks: --up"></div>
    \\ <div class=p id=f3 style="position-anchor: --a2; top: anchor(bottom); height: 40px; position-visibility: no-overflow; left: 0"></div>
    \\ <div class=p id=f4 style="position-anchor: --a2; left: anchor(right); top: anchor(top); width: 250px; position-try-fallbacks: flip-inline, flip-start"></div>
    \\</div>
    \\<div class=c id=c4>
    \\ <div class=p id=s1 style="left: anchor(--late right, 3px); top: 0"></div>
    \\ <div class=a id=a4 style="left: 100px; top: 100px; anchor-name: --late"></div>
    \\ <div style="anchor-scope: --sc"><div class=a style="left: 10px; top: 10px; anchor-name: --sc"></div></div>
    \\ <div class=p id=s2 style="left: anchor(--sc right, 9px); top: 0"></div>
    \\ <div class=p id=s3 style="left: anchor(--late right, 3px); top: 50px"></div>
    \\</div>
;

fn boxOf(b: *Box, node: *const Node) ?*Box {
    if (b.node == node and !b.flags.anonymous and b.pseudo == .none) return b;
    var at = b.first;
    while (at) |k| : (at = k.next) {
        if (boxOf(k, node)) |found| return found;
    }
    return null;
}

test "boxes placed by anchors as Chrome 159 places them: anchor() and anchor-size() from the containing block's edges, a fallback where none finds an anchor, an area and its alignment toward the anchor, anchor-center, fallbacks tried where the box overflows, an anchor later in the tree or out of scope not found" {
    var laid: Laid = undefined;
    try laid.init(page_html);
    defer laid.deinit();
    try laid.expect("t1", 50, 70, 40, 20);
    try laid.expect("t2", 60, 20, 40, 20);
    try laid.expect("t3", -10, 16, 60, 20);
    try laid.expect("t4", 60, 70, 40, 20);
    try laid.expect("t5", 7, 0, 40, 20);
    try laid.expect("t6", 50, 40, 10, 10);
    try laid.expect("f1", 150, 210, 40, 40);
    try laid.expect("f2", 160, 280, 40, 20);
    try laid.expect("f3", 0, 280, 40, 40);
    try laid.expect("f4", 210, 250, 250, 20);
    try laid.expect("s1", 3, 0, 40, 20);
    try laid.expect("s2", 9, 0, 40, 20);
    try laid.expect("s3", 160, 50, 40, 20);
    // Overflowing still: hidden by its position-visibility, drawn not.
    const f3 = boxOf(laid.page.root.?, try laid.node("f3")).?;
    try testing.expect(f3.anchor_hidden);
    try testing.expect(!boxOf(laid.page.root.?, try laid.node("f1")).?.anchor_hidden);
    try laid.done();
}

test "an anchor moved by a state: what it places laid out again where it went, a box with fallbacks styled again with them" {
    var laid: Laid = undefined;
    try laid.init(doctype ++
        \\<style>body { margin: 0 } .c { position: relative; width: 400px; height: 300px }
        \\#a { position: absolute; left: 50px; top: 40px; width: 60px; height: 30px; anchor-name: --a } #a:hover { left: 200px }
        \\#f { position: absolute; width: 40px; height: 40px; left: 0; top: 270px; position-try-fallbacks: --up } #f:hover { top: 150px }</style>
        \\<div class=c><div id=a></div>
        \\<div id=t style="position: absolute; width: 40px; height: 20px; top: anchor(--a bottom); left: anchor(--a left)"></div>
        \\<div id=f></div></div>
        \\<style>@position-try --up { top: 10px }</style>
    );
    defer laid.deinit();
    try laid.expect("t", 50, 70, 40, 20);
    try laid.expect("f", 0, 10, 40, 40);
    const hover = sdk_html.HTMLSTATE_HOVER;
    _ = try laid.page.setState(try laid.node("a"), hover, hover);
    try laid.expect("a", 200, 40, 60, 30);
    try laid.expect("t", 200, 70, 40, 20);
    _ = try laid.page.setState(try laid.node("a"), hover, 0);
    _ = try laid.page.setState(try laid.node("f"), hover, hover);
    try laid.expect("t", 50, 70, 40, 20);
    try laid.expect("f", 0, 150, 40, 40);
    try laid.done();
}
