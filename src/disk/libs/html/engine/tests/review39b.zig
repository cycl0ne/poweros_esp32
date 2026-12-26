// SPDX-License-Identifier: MIT
//! Round 39's review of the customizable select (html.library 1.77): a
//! list of `appearance: base-select` as high as the system sheet's
//! `block-size: calc(max(24px, 1lh) * attr(size type(<integer>), 4))`
//! makes it - its content box, as Chrome 159's (`multiple` alone 4
//! rows, `size=0` none, so its least height) -, room for its bar kept
//! once.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const dom = @import("../dom.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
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

    fn boxOf(l: *const Laid, id: []const u8) ![4]i32 {
        const node = tree.findId(l.doc.public.node, id) orelse return error.NoNode;
        const r = l.page.nodeBox(node) orelse return error.NoBox;
        return .{ @divFloor(r.x, unit), @divFloor(r.y, unit), @divFloor(r.width, unit), @divFloor(r.height, unit) };
    }
};

const lists =
    \\<!DOCTYPE html><style>body{margin:0;line-height:16px} select{appearance:base-select}</style>
    \\<select id=a multiple><option>1<option>2</select>
    \\<select id=b multiple size=0><option>1<option>2</select>
    \\<select id=d size=3><option>1<option>2<option>3<option>4<option>5</select>
    \\<select id=f multiple size=x><option>1</select>
    \\<select id=e size=2 style="height:100px"><option>1</select>
;

test "review39b: a base-select list as high as its size's rows" {
    var l: Laid = .{};
    try l.init(lists);
    defer l.deinit();
    // Rows of max(24px, 1lh) = 24, and a 1px border each side.
    try testing.expectEqual(@as(i32, 98), (try l.boxOf("a"))[3]);
    // size=0: no rows - its least height, max(24px, 1lh).
    try testing.expectEqual(@as(i32, 26), (try l.boxOf("b"))[3]);
    try testing.expectEqual(@as(i32, 74), (try l.boxOf("d"))[3]);
    // Not an integer: 4 rows.
    try testing.expectEqual(@as(i32, 98), (try l.boxOf("f"))[3]);
    // The page's height, of its content box.
    try testing.expectEqual(@as(i32, 102), (try l.boxOf("e"))[3]);
    // Its bar's room kept once: wider than the one of the same options
    // that holds them all by the bar alone.
    var fits: Laid = .{};
    try fits.init(
        \\<!DOCTYPE html><style>body{margin:0;line-height:16px} select{appearance:base-select}</style>
        \\<select id=d size=5><option>1<option>2<option>3<option>4<option>5</select>
    );
    defer fits.deinit();
    const scrolled = (try l.boxOf("d"))[2];
    const whole = (try fits.boxOf("d"))[2];
    try testing.expect(scrolled > whole);
    try testing.expect(scrolled - whole <= 20);
}

test "review39b: an attribute set, what attr() reads of it laid out again" {
    var l = Laid{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0} div{width:10px}
        \\#a{height:attr(data-h px)} #b{--h:attr(data-h px, 5px);height:var(--h)}</style>
        \\<div id=a data-h=12></div><div id=b data-h=30></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 12), (try l.boxOf("a"))[3]);
    try testing.expectEqual(@as(i32, 30), (try l.boxOf("b"))[3]);
    const a = tree.findId(l.doc.public.node, "a").?;
    const b = tree.findId(l.doc.public.node, "b").?;
    try testing.expect(dom.setAttribute(l.doc, @constCast(a), "data-h", "40"));
    dom.removeAttribute(@constCast(b), "data-h");
    try l.page.layOut(800, 600);
    try testing.expectEqual(@as(i32, 40), (try l.boxOf("a"))[3]);
    try testing.expectEqual(@as(i32, 5), (try l.boxOf("b"))[3]);
}

test "review39b: a stale page whose document a program changed styled again" {
    var l = Laid{};
    try l.init(
        \\<!DOCTYPE html><style>body{margin:0} div{width:10px;height:5px}
        \\[data-big]{height:50px} #c{height:attr(data-h px)}</style>
        \\<div id=a></div><div id=b data-big></div><div id=c data-h=12></div>
    );
    defer l.deinit();
    try testing.expectEqual(@as(i32, 5), (try l.boxOf("a"))[3]);
    const a = tree.findId(l.doc.public.node, "a").?;
    const b = tree.findId(l.doc.public.node, "b").?;
    const c = tree.findId(l.doc.public.node, "c").?;
    // A part skipped came near the view: laid out at the same size,
    // its boxes as they are - unless a program changed the document.
    l.page.stale = true;
    try testing.expect(dom.setAttribute(l.doc, @constCast(a), "data-big", ""));
    dom.removeAttribute(@constCast(b), "data-big");
    try testing.expect(dom.setAttribute(l.doc, @constCast(c), "style", "height: 7px"));
    try l.page.layOutAsked(800, 600);
    try testing.expectEqual(@as(i32, 50), (try l.boxOf("a"))[3]);
    try testing.expectEqual(@as(i32, 5), (try l.boxOf("b"))[3]);
    try testing.expectEqual(@as(i32, 7), (try l.boxOf("c"))[3]);
    // A node taken out, the same.
    l.page.stale = true;
    dom.remove(@constCast(a));
    try l.page.layOutAsked(800, 600);
    try testing.expectEqual(@as(i32, 0), (try l.boxOf("b"))[1]);
}
