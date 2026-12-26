// SPDX-License-Identifier: MIT
//! Round 39's review of the scroll markers and buttons (html.library
//! 1.77, `page/scroll_boxes.zig`) against Chrome 159: their states after
//! a user's scroll and a new size, the group a marker of a nested
//! scroller goes into, and the focus - Tab through a scroller's markers
//! then its buttons, Space and Enter pressing them, Tab going on from
//! a button that lost it; `:hover` and `:active` of a marker and a
//! button under the pointer.

const std = @import("std");
const testing = std.testing;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const box_mod = @import("../page/box.zig");
const scrolling = @import("../page/scrolling.zig");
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

    fn node(l: *const Laid, id: []const u8) !*const tree.Node {
        return tree.findId(l.doc.public.node, id) orelse error.NoNode;
    }

    fn scrolled(l: *Laid, id: []const u8) !i32 {
        const sc = scrolling.scrollerOf(l.page, try l.node(id)) orelse return error.NoScroller;
        return @divFloor(sc.at[1], unit);
    }

    fn press(l: *Laid, x: i32, y: i32) !void {
        const hit = l.page.hit(x * unit, y * unit);
        _ = try l.page.activate(if (hit) |h| h.node else null, x * unit, y * unit);
        try l.page.layOut(800, 600);
    }

    fn colourOf(l: *const Laid, id: []const u8, pseudo: box_mod.Pseudo) !u32 {
        const n = try l.node(id);
        const b = find(l.page.root.?, n, pseudo) orelse return error.NoBox;
        return b.style.text.color.argb;
    }

    fn count(l: *const Laid, pseudo: box_mod.Pseudo) usize {
        return countIn(l.page.root.?, pseudo);
    }

    fn countIn(box: *const box_mod.Box, pseudo: box_mod.Pseudo) usize {
        // A marker's own boxes inside it, its text's, not counted.
        if (box.pseudo == pseudo) return 1;
        var n: usize = 0;
        var at = box.first;
        while (at) |c| : (at = c.next) n += countIn(c, pseudo);
        return n;
    }

    fn find(box: *const box_mod.Box, n: *const tree.Node, pseudo: box_mod.Pseudo) ?*const box_mod.Box {
        if (box.node == n and box.pseudo == pseudo) return box;
        var at = box.first;
        while (at) |c| : (at = c.next) {
            if (find(c, n, pseudo)) |f| return f;
        }
        return null;
    }

    /// The element with the focus, by its id; "" for none.
    fn focused(l: *const Laid) []const u8 {
        const f = l.page.user.focus orelse return "";
        return tree.attributeValue(f, "id") orelse "?";
    }
};

const red: u32 = 0xFFFF0000;
const lime: u32 = 0xFF00FF00;
const blue: u32 = 0xFF0000FF;
const gray: u32 = 0xFF808080;
const green: u32 = 0xFF008000;

const page_html =
    \\<!DOCTYPE html><style>
    \\body { margin: 0 }
    \\#s { width: 100px; height: 100px; overflow: auto; scroll-marker-group: before }
    \\#s::scroll-marker-group { display: block; height: 10px }
    \\#s > div { height: 100px }
    \\#s > div::scroll-marker { content: ""; display: inline-block; width: 10px; height: 10px; color: red }
    \\#s > div::scroll-marker:target-current { color: lime }
    \\#s > div::scroll-marker:focus { color: blue }
    \\#s::scroll-button(*) { content: ""; display: block; width: 100px; height: 10px; padding: 0; border: 0; color: green }
    \\#s::scroll-button(*):disabled { color: gray }
    \\#s::scroll-button(*):focus { color: blue }
    \\#s > div::scroll-marker:hover { color: fuchsia }
    \\#s::scroll-button(*):hover { color: aqua }
    \\#s::scroll-button(*):active { color: yellow }
    \\#s:hover::scroll-button(right) { color: black }
    \\</style>
    \\<button id=b0>b</button><div id=s><div id=a><button id=in1>x</button></div><div id=b></div><div id=c></div></div><button id=b9>b</button>
;

test "review39c: a user's scroll makes another marker current and a button enabled" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    try testing.expectEqual(lime, try l.colourOf("a", .scroll_marker));
    try testing.expectEqual(gray, try l.colourOf("s", .scroll_button_block_start));
    // The wheel, keys or a scrollbar drag: `ScrollNode`, then the page
    // laid out as it asks (`PageStale`).
    _ = try l.page.scrollNode(try l.node("s"), 0, 200 * unit);
    try testing.expect(l.page.isStale());
    try l.page.layOutAsked(800, 600);
    try testing.expectEqual(red, try l.colourOf("a", .scroll_marker));
    try testing.expectEqual(lime, try l.colourOf("c", .scroll_marker));
    try testing.expectEqual(green, try l.colourOf("s", .scroll_button_block_start));
    try testing.expectEqual(gray, try l.colourOf("s", .scroll_button_block_end));
}

const sized_html =
    \\<!DOCTYPE html><style>
    \\body { margin: 0 }
    \\#s { height: 50vh; overflow: auto }
    \\#s > div { height: 400px }
    \\#s::scroll-button(down) { content: ""; display: block; height: 10px; color: green }
    \\#s::scroll-button(down):disabled { color: gray }
    \\</style>
    \\<div id=s><div></div></div>
;

test "review39c: a new size disables a button whose scroller no longer scrolls" {
    var l: Laid = .{};
    try l.init(sized_html);
    defer l.deinit();
    try testing.expectEqual(green, try l.colourOf("s", .scroll_button_block_end));
    try l.page.layOut(800, 1000);
    try testing.expectEqual(gray, try l.colourOf("s", .scroll_button_block_end));
    try l.page.layOut(800, 600);
    try testing.expectEqual(green, try l.colourOf("s", .scroll_button_block_end));
}

const nested_html =
    \\<!DOCTYPE html><style>
    \\body { margin: 0 }
    \\.s { overflow: auto; height: 100px }
    \\#o { scroll-marker-group: after }
    \\#i2 { scroll-marker-group: before }
    \\.x { height: 150px }
    \\.x::scroll-marker { content: "M" }
    \\#out::scroll-marker { content: "O" }
    \\</style>
    \\<div id=out></div>
    \\<div id=o class=s><div class=x id=a></div><div class=s><div class=x id=b></div></div><div id=i2 class=s><div class=x id=d></div></div><div style="display: contents"><div class=x id=e></div></div></div>
;

test "review39c: a marker goes into the group of the nearest scroller that has one, none outside a scroller" {
    var l: Laid = .{};
    try l.init(nested_html);
    defer l.deinit();
    const outer = Laid.find(l.page.root.?, try l.node("o"), .scroll_marker_group).?;
    const inner = Laid.find(l.page.root.?, try l.node("i2"), .scroll_marker_group).?;
    // As Chrome 159: a, b (its scroller has no group) and e in the
    // outer group, d in its own scroller's; none of #out.
    try testing.expectEqual(@as(usize, 3), Laid.countIn(outer, .scroll_marker));
    try testing.expectEqual(@as(usize, 1), Laid.countIn(inner, .scroll_marker));
    try testing.expect(Laid.find(l.page.root.?, try l.node("out"), .scroll_marker) == null);
    try testing.expectEqual(@as(usize, 4), l.count(.scroll_marker));
}

test "review39c: Tab goes through a scroller's markers, then its buttons not disabled, then what it holds" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    const tab = sdk_html.HTMLKEY_TAB;
    _ = try l.page.key(tab);
    try testing.expectEqualStrings("b0", l.focused());
    _ = try l.page.key(tab);
    // The first marker: the focus its, none of the elements'.
    try testing.expectEqualStrings("", l.focused());
    try testing.expectEqual(blue, try l.colourOf("a", .scroll_marker));
    _ = try l.page.key(tab);
    try testing.expectEqual(blue, try l.colourOf("b", .scroll_marker));
    try testing.expectEqual(lime, try l.colourOf("a", .scroll_marker));
    _ = try l.page.key(tab);
    try testing.expectEqual(blue, try l.colourOf("c", .scroll_marker));
    // The down button: the up one is disabled.
    _ = try l.page.key(tab);
    try testing.expectEqual(blue, try l.colourOf("s", .scroll_button_block_end));
    try testing.expectEqual(gray, try l.colourOf("s", .scroll_button_block_start));
    _ = try l.page.key(tab);
    try testing.expectEqualStrings("in1", l.focused());
    try testing.expectEqual(green, try l.colourOf("s", .scroll_button_block_end));
    _ = try l.page.key(tab | sdk_html.HTMLKEYF_SHIFT);
    try testing.expectEqual(blue, try l.colourOf("s", .scroll_button_block_end));
}

test "review39c: Space and Enter press a button with the focus, which loses it once disabled" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    for (0..5) |_| _ = try l.page.key(sdk_html.HTMLKEY_TAB);
    try testing.expectEqual(blue, try l.colourOf("s", .scroll_button_block_end));
    _ = try l.page.key(' ');
    try testing.expectEqual(@as(i32, 87), try l.scrolled("s"));
    _ = try l.page.key(sdk_html.HTMLKEY_ENTER);
    try testing.expectEqual(@as(i32, 175), try l.scrolled("s"));
    _ = try l.page.key(sdk_html.HTMLKEY_ENTER);
    try testing.expectEqual(@as(i32, 200), try l.scrolled("s"));
    // At the end: disabled, and with no focus, as Chrome 159 drops it.
    try testing.expectEqual(gray, try l.colourOf("s", .scroll_button_block_end));
    try testing.expect(l.page.scroll_focus == null);
}

test "review39c: Enter on a marker scrolls to its target and leaves the focus nowhere, Tab going on from the target" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    for (0..3) |_| _ = try l.page.key(sdk_html.HTMLKEY_TAB);
    try testing.expectEqual(blue, try l.colourOf("b", .scroll_marker));
    _ = try l.page.key(sdk_html.HTMLKEY_ENTER);
    try testing.expectEqual(@as(i32, 100), try l.scrolled("s"));
    try testing.expect(l.page.scroll_focus == null);
    try testing.expectEqual(lime, try l.colourOf("b", .scroll_marker));
    // On from #b: past #in1, which is before it.
    _ = try l.page.key(sdk_html.HTMLKEY_TAB);
    try testing.expectEqualStrings("b9", l.focused());
}

test "review39c: a press on a button gives it the focus, Enter presses it again" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    const r = l.page.nodeBox(try l.node("s")).?;
    // The buttons after the scroller, 10px each: up, left, right, down.
    const below = @divFloor(r.y + r.height, unit);
    try l.press(50, below + 35);
    try testing.expectEqual(@as(i32, 87), try l.scrolled("s"));
    try testing.expect(l.page.scroll_focus != null);
    _ = try l.page.key(sdk_html.HTMLKEY_ENTER);
    try testing.expectEqual(@as(i32, 175), try l.scrolled("s"));
}

test "review39c: Tab goes on from the place of a button disabled with the focus, as Chrome 159's does" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    for (0..5) |_| _ = try l.page.key(sdk_html.HTMLKEY_TAB);
    for (0..3) |_| _ = try l.page.key(sdk_html.HTMLKEY_ENTER);
    try testing.expect(l.page.scroll_focus == null);
    try testing.expectEqualStrings("", l.focused());
    // The down button's place: after the markers and the up button,
    // before what the scroller holds.
    _ = try l.page.key(sdk_html.HTMLKEY_TAB);
    try testing.expectEqualStrings("in1", l.focused());
    _ = try l.page.key(sdk_html.HTMLKEY_TAB | sdk_html.HTMLKEYF_SHIFT);
    try testing.expectEqual(blue, try l.colourOf("s", .scroll_button_block_start));
}

test "review39c: :hover and :active of the marker and the button under the pointer, the element's own before them" {
    var l: Laid = .{};
    try l.init(page_html);
    defer l.deinit();
    const fuchsia: u32 = 0xFFFF00FF;
    const aqua: u32 = 0xFF00FFFF;
    const yellow: u32 = 0xFFFFFF00;
    const black: u32 = 0xFF000000;
    const hover = sdk_html.HTMLSTATE_HOVER;
    const active = sdk_html.HTMLSTATE_ACTIVE;
    // The second marker, in the group above the scroller: its element
    // hovered, as Chrome 159's `:hover` has it, and the marker.
    const r = l.page.nodeBox(try l.node("s")).?;
    const above = @divFloor(r.y, unit);
    const on_marker = l.page.hitDeep(15 * unit + unit / 2, (above - 5) * unit + unit / 2).?;
    try testing.expect(on_marker.node == try l.node("b"));
    _ = try l.page.setState(on_marker.node.?, hover, hover);
    try testing.expectEqual(fuchsia, try l.colourOf("b", .scroll_marker));
    try testing.expectEqual(lime, try l.colourOf("a", .scroll_marker));
    // The up button, below it: the scroller hovered, and the button.
    const below = @divFloor(r.y + r.height, unit);
    const on_button = l.page.hitDeep(50 * unit + unit / 2, (below + 5) * unit + unit / 2).?;
    try testing.expect(on_button.node == try l.node("s"));
    _ = try l.page.setState(on_button.node.?, hover, hover);
    try testing.expectEqual(red, try l.colourOf("b", .scroll_marker));
    try testing.expectEqual(aqua, try l.colourOf("s", .scroll_button_block_start));
    try testing.expectEqual(green, try l.colourOf("s", .scroll_button_block_end));
    try testing.expectEqual(black, try l.colourOf("s", .scroll_button_inline_end));
    _ = try l.page.setState(on_button.node.?, active, active);
    try testing.expectEqual(yellow, try l.colourOf("s", .scroll_button_block_start));
    _ = try l.page.setState(on_button.node.?, active, 0);
    try testing.expectEqual(aqua, try l.colourOf("s", .scroll_button_block_start));
    // Over what the scroller holds: no button hovered, the scroller is.
    _ = l.page.hitDeep(50 * unit + unit / 2, 50 * unit + unit / 2);
    _ = try l.page.setState(on_button.node.?, hover, hover);
    try testing.expectEqual(gray, try l.colourOf("s", .scroll_button_block_start));
    try testing.expectEqual(black, try l.colourOf("s", .scroll_button_inline_end));
    // Off the scroller: its rules before the button no more - the
    // right button disabled, as it scrolls only down.
    _ = try l.page.setState(on_button.node.?, hover, 0);
    try testing.expectEqual(gray, try l.colourOf("s", .scroll_button_inline_end));
}

const upward_html =
    \\<!DOCTYPE html><style>
    \\body { margin: 0 }
    \\#s { width: 200px; height: 150px; overflow: auto; direction: rtl; writing-mode: vertical-rl }
    \\#s > div { width: 600px; height: 600px }
    \\#s::scroll-button(*) { content: ""; width: 20px; height: 20px; color: green }
    \\#s::scroll-button(*):disabled { color: gray }
    \\</style>
    \\<div id=s><div></div></div>
;

test "review39c: a vertical-rl scroller read right to left starts at its bottom, its up and left buttons enabled" {
    var l: Laid = .{};
    try l.init(upward_html);
    defer l.deinit();
    // As Chrome 159: what it holds reaches up past its top, which
    // scrolling up shows.
    // Right (block start) and down (inline start) at their ends.
    try testing.expectEqual(gray, try l.colourOf("s", .scroll_button_block_start));
    try testing.expectEqual(green, try l.colourOf("s", .scroll_button_block_end));
    try testing.expectEqual(gray, try l.colourOf("s", .scroll_button_inline_start));
    try testing.expectEqual(green, try l.colourOf("s", .scroll_button_inline_end));
    const sc = scrolling.scrollerOf(l.page, try l.node("s")).?;
    try testing.expect(sc.at[1] > 0);
}
