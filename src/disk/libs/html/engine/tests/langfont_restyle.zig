// SPDX-License-Identifier: MIT
//! A page in Japanese styled again for a state (`restyle.zig`): the
//! boxes given their script's families (`langfont.zig`) keep them - a
//! link's, and a checkbox's the system draws in a style made of its
//! element's -, painted again, not laid out (html.library 1.64); and
//! a page in Japanese by its `<meta http-equiv="content-language">`.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const sdk_html = @import("sdk").html;
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const tree = @import("../tree.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Box = box_mod.Box;
const Node = tree.Node;

/// The element's own box.
fn boxOf(b: *Box, node: *const Node) ?*Box {
    if (b.node == node and !b.flags.anonymous and b.pseudo == .none) return b;
    var at = b.first;
    while (at) |k| : (at = k.next) {
        if (boxOf(k, node)) |found| return found;
    }
    return null;
}

test "a page in Japanese hovered: a link and a checkbox painted again in their new styles, their script's families kept" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><html lang=ja><style>body { margin: 0 } a:hover { color: rgb(255, 0, 0) } .h:hover { outline: 2px solid blue }</style>
        \\<p><a id=a href=#>link</a> <input id=c class=h type=checkbox></p>
    , .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(400, 300);
    const hover = sdk_html.HTMLSTATE_HOVER;
    for ([_][]const u8{ "a", "c" }) |id| {
        const node = tree.findId(doc.public.node, id).?;
        try testing.expect(try page.setState(node, hover, hover));
        testing.expectEqual(page_mod.Redrawn.painted, page.redrawn) catch |e| {
            std.debug.print("#{s}: not painted again alone\n", .{id});
            return e;
        };
        const box = boxOf(page.root.?, node).?;
        try testing.expectEqualStrings("Noto Sans CJK JP", mem.span(box.style.font.families[0].name));
        // The link hovered red; its colour again once the checkbox is.
        if (mem.eql(u8, id, "a")) try testing.expectEqual(@as(u32, 0xFFFF0000), box.style.text.color.argb);
    }
    const a = boxOf(page.root.?, tree.findId(doc.public.node, "a").?).?;
    try testing.expectEqual(@as(u32, 0xFF0000EE), a.style.text.color.argb);
}

/// The first family of `id`'s box on a page of `html`, laid out.
fn firstFamily(html: []const u8, id: []const u8, out: []u8) ![]const u8 {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(400, 300);
    const box = boxOf(page.root.?, tree.findId(doc.public.node, id).?).?;
    const name = mem.span(box.style.font.families[0].name);
    @memcpy(out[0..name.len], name);
    return out[0..name.len];
}

test "a page whose meta says it is in Japanese has its text in Japanese's families where no lang says otherwise, as Chrome 159 has it; one of a list of languages none" {
    var room: [64]u8 = undefined;
    const page =
        \\<!DOCTYPE html><meta http-equiv="Content-Language" content=" ja "><p id=p>a<span id=e lang=en>b</span></p>
    ;
    try testing.expectEqualStrings("Noto Sans CJK JP", try firstFamily(page, "p", &room));
    try testing.expectEqualStrings("-webkit-standard", try firstFamily(page, "e", &room));
    try testing.expectEqualStrings("-webkit-standard", try firstFamily(
        \\<!DOCTYPE html><meta http-equiv="content-language" content="ja, en"><p id=p>a</p>
    , "p", &room));
}

test "a page's own -webkit-standard is a name the disk has not, as Chrome 159 reads it - passed over for the next family -, the standard family only CSS's initial value" {
    var room: [64]u8 = undefined;
    const page =
        \\<!DOCTYPE html><p id=p style="font-family: -webkit-standard, sans-serif">a</p><p id=q>b</p>
    ;
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, page, .{})).doc;
    defer doc.destroy();
    const laid = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer laid.destroy();
    try laid.layOut(400, 300);
    const p = boxOf(laid.root.?, tree.findId(doc.public.node, "p").?).?;
    try testing.expectEqual(css.Generic.none, p.style.font.families[0].generic);
    try testing.expectEqual(css.Generic.sans_serif, p.style.font.families[1].generic);
    const q = boxOf(laid.root.?, tree.findId(doc.public.node, "q").?).?;
    try testing.expectEqual(css.Generic.serif, q.style.font.families[0].generic);
    try testing.expectEqualStrings("Noto Sans CJK JP", try firstFamily(
        \\<!DOCTYPE html><p id=p lang=ja style="font-family: -webkit-standard, sans-serif">a</p>
    , "p", &room));
}
