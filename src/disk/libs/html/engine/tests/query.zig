// SPDX-License-Identifier: MIT
//! QueryHTML's walk (`query.zig`) on the `css` module itself, as
//! html.library makes it through css.library: pages read, and the
//! elements a selector names found at or under a node as
//! `querySelectorAll()` finds them - names, classes and attributes in
//! HTML's case and XML's, places among siblings, states, languages and
//! directions, `:scope`, and `:has()` and `:nth-last-child(... of S)`
//! over the two walks. The short second walk is checked against the
//! whole one: what a node finds is what the document finds at or under
//! it, for every element of a page and a row of selectors.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const css_module = @import("css");
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const query_mod = @import("../query.zig");

const Node = tree.Node;

/// css.library's calls, made to the module.
const TestCascade = struct {
    c: *css_module.cascade.Cascade,
    selector: *css_module.cascade.Standalone,

    pub fn usesLookAhead(t: TestCascade) bool {
        return t.c.usesLookAhead() catch false;
    }
    pub fn markWords(t: TestCascade) u32 {
        return t.c.markWords() catch 0;
    }
    pub fn mark(t: TestCascade, e: *const css.Element) bool {
        t.c.settings.mark_walk = true;
        _ = t.c.enter(e) catch return false;
        return true;
    }
    pub fn style(t: TestCascade, e: *const css.Element) bool {
        return (t.c.enter(e) catch null) != null;
    }
    pub fn scope(t: TestCascade) void {
        t.c.scopeElement();
    }
    pub fn matches(t: TestCascade) bool {
        return t.c.matchStandalone(t.selector) catch false;
    }
    pub fn leave(t: TestCascade) void {
        t.c.leave();
    }
    pub fn reset(t: TestCascade) void {
        var settings = t.c.settings;
        settings.mark_walk = false;
        t.c.reset(settings);
    }
};

/// The elements `selector` names at or under `from`, at most `room`;
/// how many there are. Null for a selector that is none.
fn run(from: *const Node, selector: []const u8, into: []*Node, first_only: bool) !?u32 {
    const list = (try css_module.cascade.parseSelector(css_module.memory.test_memory, selector)) orelse return null;
    defer css_module.cascade.disposeSelector(list);
    const quirks = if (from.document) |d| d.quirks == sdk_html.HTMLQ_QUIRKS else false;
    const c = try css_module.cascade.Cascade.init(css_module.memory.test_memory, .{ .quirks = quirks });
    defer c.deinit();
    try c.addSelector(list);
    var found = query_mod.Found{ .into = into, .first_only = first_only };
    try query_mod.query(memory_mod.test_memory, TestCascade{ .c = c, .selector = list }, from, &found);
    return found.count;
}

/// What a node is called in an answer: its id, else its name.
fn label(node: *const Node) []const u8 {
    return tree.attributeValue(node, "id") orelse tree.nameOf(node);
}

/// The labels of what `selector` finds at or under the element of id
/// `from_id`, or the document, a space between each.
fn expectFound(doc: *const sdk_html.Document, from_id: ?[]const u8, selector: []const u8, expected: []const u8) !void {
    const from: *const Node = if (from_id) |id| tree.findId(doc.node, id) orelse return error.NoSuchElement else doc.node;
    var room: [64]*Node = undefined;
    const count = (try run(from, selector, &room, false)) orelse {
        if (mem.eql(u8, expected, null_marker)) return;
        return error.NoSelector;
    };
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    for (room[0..@min(count, room.len)], 0..) |n, i| {
        if (i > 0) try out.append(testing.allocator, ' ');
        try out.appendSlice(testing.allocator, label(n));
    }
    if (!mem.eql(u8, expected, out.items)) {
        std.debug.print("{s} under {s}: found \"{s}\", not \"{s}\"\n", .{ selector, from_id orelse "the document", out.items, expected });
        return error.TestExpectedEqual;
    }
    // The first alone, as QueryHTML finds it.
    var first: [1]*Node = undefined;
    const one = (try run(from, selector, &first, true)).?;
    try testing.expectEqual(@as(u32, @intFromBool(count > 0)), one);
    if (count > 0) try testing.expect(first[0] == room[0]);
}

const page =
    \\<!DOCTYPE html><html lang=en><body>
    \\<h1 id=h>Title</h1>
    \\<div id=a class="One two">
    \\  <p id=p1 title=t>a</p><p id=p2 class=x LANG=de-AT>b</p>
    \\  <section id=s><p id=p3 class=x></p><aside id=as></aside><p id=p4></p></section>
    \\  <div id=b dir=rtl><span id=sp1></span><p id=p5 class=x></p></div>
    \\</div>
    \\<form><input id=c1 type=checkbox checked><input id=c2 type=checkbox disabled><select id=sel><option id=o1>1<option id=o2 selected>2</select></form>
    \\<svg id=g><rect id=r1 /><circle id=c /><rect id=r2 /></svg>
    \\<template id=t><p id=tp></p></template>
    \\<div id=z><!-- only a comment --></div>
;

test "QueryHTML's walk: what a selector names, in the order of the page" {
    const parsed = try parse.parse(memory_mod.test_memory, page, .{});
    defer parsed.doc.destroy();
    const doc = &parsed.doc.public;
    try expectFound(doc, null, "p", "p1 p2 p3 p4 p5");
    try expectFound(doc, null, "div > p", "p1 p2 p5");
    try expectFound(doc, null, "#s p, h1", "h p3 p4");
    try expectFound(doc, null, ".ONE.two, P.X", "");
    try expectFound(doc, null, ".One.two", "a");
    try expectFound(doc, null, "[title=t], [lang|=de]", "p1 p2");
    try expectFound(doc, null, "p:nth-child(2), p:nth-last-of-type(1)", "p2 p4 p5");
    try expectFound(doc, null, ":root", "html");
    try expectFound(doc, null, "div:empty, aside:empty", "as z");
    try expectFound(doc, null, "h1 ~ div p.x", "p2 p3 p5");
    try expectFound(doc, null, "p + aside + p", "p4");
    try expectFound(doc, null, ":lang(de), section:lang(en)", "p2 s");
    try expectFound(doc, null, ":dir(rtl)", "b sp1 p5");
    try expectFound(doc, null, ":checked, :disabled", "c1 c2 o2");
    try expectFound(doc, null, "rect, svg > :nth-of-type(2)", "r1 r2");
    try expectFound(doc, null, "template p, #tp", "");
    try expectFound(doc, null, "p >", null_marker);
}

/// A selector that is none.
const null_marker = "\x00";

test "QueryHTML's walk from an element: its ancestors and their siblings seen, :scope the element" {
    const parsed = try parse.parse(memory_mod.test_memory, page, .{});
    defer parsed.doc.destroy();
    const doc = &parsed.doc.public;
    // The element itself among what it finds.
    try expectFound(doc, "s", "section, p", "s p3 p4");
    // Above it: its ancestors, and the siblings before them.
    try expectFound(doc, "s", "div p", "p3 p4");
    try expectFound(doc, "s", "h1 ~ div section > p:first-child", "p3");
    try expectFound(doc, "s", "p ~ section p", "p3 p4");
    try expectFound(doc, "s", "body > div > section", "s");
    try expectFound(doc, "b", ":dir(rtl)", "b sp1 p5");
    // :scope the element, while it is open.
    try expectFound(doc, "a", ":scope > p", "p1 p2");
    try expectFound(doc, "a", ":scope", "a");
    try expectFound(doc, "s", ":scope > :nth-child(2)", "as");
    try expectFound(doc, null, ":scope", "html");
    // A template's content is a tree of its own.
    const content = tree.findId(doc.node, "t").?.content.?;
    var room: [4]*Node = undefined;
    try testing.expectEqual(@as(?u32, 1), try run(content, "p", &room, false));
    try testing.expectEqualStrings("tp", label(room[0]));
    try testing.expectEqual(@as(?u32, 0), try run(content, ":root", &room, false));
    try testing.expectEqual(@as(?u32, 0), try run(tree.findId(doc.node, "h").?.first.?, "*", &room, false));
}

test "QueryHTML's walk with :has(): the walk that looks ahead, and its marks in the short walk" {
    const parsed = try parse.parse(memory_mod.test_memory, page, .{});
    defer parsed.doc.destroy();
    const doc = &parsed.doc.public;
    try expectFound(doc, null, "div:has(> p.x)", "a b");
    try expectFound(doc, null, "div:has(.x) > p", "p1 p2 p5");
    try expectFound(doc, null, "p:has(+ aside), :has(> circle)", "p3 g");
    try expectFound(doc, null, "p:nth-last-child(1 of .x)", "p2 p3 p5");
    try expectFound(doc, null, "body:has(svg) div:has(aside) p", "p1 p2 p3 p4 p5");
    // Marks of elements passed over before the element, and of those
    // after it, read right.
    try expectFound(doc, "b", "div:has(aside) :has(+ p.x)", "sp1");
    try expectFound(doc, "s", "div:has(span) p:not(:has(~ aside))", "p4");
    try expectFound(doc, "p5", "body:has(select) p.x:nth-last-child(1 of .x)", "p5");
}

test "QueryHTML's walk in XML: names as written" {
    const parsed = try parse.parse(memory_mod.test_memory,
        \\<html xmlns="http://www.w3.org/1999/xhtml"><body><P id="a" class="X"/><p id="b"/>
        \\<svg xmlns="http://www.w3.org/2000/svg"><rect id="r"/></svg><plain xmlns=""><q id="q"/></plain></body></html>
    , .{ .xml = true });
    defer parsed.doc.destroy();
    const doc = &parsed.doc.public;
    try testing.expectEqual(sdk_html.HTMLXE_OK, doc.xml_error);
    try expectFound(doc, null, "p", "b");
    try expectFound(doc, null, "P.X, .x", "a");
    try expectFound(doc, null, "svg rect, plain > q", "r q");
}

test "QueryHTML's short walk finds what the whole one finds under each element" {
    const parsed = try parse.parse(memory_mod.test_memory, page, .{});
    defer parsed.doc.destroy();
    const doc = &parsed.doc.public;
    const selectors = [_][]const u8{
        "p",                 "div p",              "* + *",                                  "h1 ~ * *",
        ":nth-child(odd)",   ":nth-last-child(2)", ":first-of-type",                         "div:has(p) *",
        ":has(+ *) ~ *",     ":not(:has(*))",      "p:nth-last-child(1 of .x), :has(~ p.x)", "section:has(aside) > :is(p, aside)",
        "body :has(> rect)", "[id] [id] [id]",
    };
    var all: [64]*Node = undefined;
    var under: [64]*Node = undefined;
    for (selectors) |selector| {
        const total = (try run(doc.node, selector, &all, false)).?;
        var at: ?*Node = doc.node.first;
        while (at) |n| : (at = tree.nextInTree(n, doc.node)) {
            if (n.kind != tree.ELEMENT) continue;
            const count = (try run(n, selector, &under, false)).?;
            var expected: u32 = 0;
            for (all[0..total]) |m| {
                if (!tree.isInclusiveAncestor(n, m)) continue;
                if (expected >= count or under[expected] != m) {
                    std.debug.print("{s} under {s}: {s} missing\n", .{ selector, label(n), label(m) });
                    return error.TestExpectedEqual;
                }
                expected += 1;
            }
            try testing.expectEqual(expected, count);
        }
    }
}
