// SPDX-License-Identifier: MIT
//! Review of round r40's `:visited` (css.library 1.48), each value
//! Chrome 159's: the visited pass given up past a sibling combinator
//! or a link, `:link` then matching; a sibling beside an ancestor kept
//! out of the ancestors' hashes; custom properties a `:visited` rule
//! declares not applied; a transparent visited background the
//! unvisited one; `a:visited::before`; `inherit` below a visited link
//! taking the unvisited colour of a property not inherited; and a
//! gradient's `currentcolor` the visited colour.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const Setup = struct {
    cascade: *Cascade,
    system: *sheet_module.Sheet,
    own: *sheet_module.Sheet,

    fn init(rules: []const u8) !Setup {
        const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
        errdefer cascade.deinit();
        const system = try sheet_module.parse(test_memory, "html, a, p, span, div { display: block }", .{ .origin = .user_agent });
        const own = try sheet_module.parse(test_memory, rules, .{ .origin = .author });
        try cascade.addSheet(system);
        try cascade.addSheet(own);
        return .{ .cascade = cascade, .system = system, .own = own };
    }

    fn deinit(s: *Setup) void {
        s.cascade.deinit();
        sheet_module.dispose(s.own);
        sheet_module.dispose(s.system);
    }
};

const visited_link = css.ElementState{ .link = true, .visited = true };
const root = css.Element{ .name = "html", .flags = .{ .root = true } };

fn classed(name: [*:0]const u8, comptime class: [*:0]const u8, state: css.ElementState) css.Element {
    const classes = struct {
        const list = [_][*:0]const u8{class};
    };
    return .{ .name = name, .classes = &classes.list, .class_count = 1, .state = state };
}

test "the visited pass is given up past a sibling combinator, :link matching there (1.48)" {
    var s = try Setup.init(
        \\.t { color: rgb(0, 0, 0) }
        \\a:visited > .p + .t { color: rgb(255, 0, 0) }
        \\a:link > .p + .t { color: rgb(0, 128, 0) }
        \\a:visited .p ~ .t { background-color: rgb(255, 0, 0) }
        \\a:link .p ~ .t { background-color: rgb(0, 0, 255) }
        \\a:visited > .t { border-top-color: rgb(1, 2, 3) }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = visited_link };
    _ = (try c.enter(&a)).?;
    defer c.leave();
    const p = classed("span", "p", .{});
    _ = (try c.enter(&p)).?;
    c.leave();
    const t = classed("span", "t", .{});
    const st = (try c.enter(&t)).?;
    defer c.leave();
    // Chrome: green and blue (`:link` matches past `+` and `~`), and
    // the child combinator's `:visited` still taken.
    try testing.expectEqual(@as(u32, 0xFF008000), st.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF0000FF), st.background.color.argb);
    try testing.expectEqual(@as(u32, 0xFF010203), st.edges.border_color[0].argb);
}

test "a link to the left ends the visited pass of a visited link inside it (1.48)" {
    var s = try Setup.init(
        \\a:visited a { color: rgb(255, 0, 0) }
        \\a:link a { background-color: rgb(0, 0, 255) }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const outer = css.Element{ .name = "a", .state = visited_link };
    _ = (try c.enter(&outer)).?;
    defer c.leave();
    const inner = css.Element{ .name = "a", .state = visited_link };
    const st = (try c.enter(&inner)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0xFF000000), st.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF0000FF), st.background.color.argb);
}

test "a compound beside an ancestor is not among the ancestors' hashes (1.48)" {
    // `.q` is a sibling of the `div`, no ancestor of `.t`: the filter
    // of ancestors' names did not let the rule be tried.
    var s = try Setup.init(".q + div .t { color: rgb(0, 128, 0) }");
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const q = classed("p", "q", .{});
    _ = (try c.enter(&q)).?;
    c.leave();
    const div = css.Element{ .name = "div" };
    _ = (try c.enter(&div)).?;
    defer c.leave();
    const t = classed("span", "t", .{});
    const st = (try c.enter(&t)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0xFF008000), st.text.color.argb);
}

test "a :visited rule's custom properties are not applied (1.48)" {
    var s = try Setup.init(
        \\a { --c: rgb(0, 0, 255); color: var(--c) }
        \\a:visited { --c: rgb(255, 0, 0) }
        \\a:visited span { color: var(--c) }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = visited_link };
    const st = (try c.enter(&a)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0xFF0000FF), st.text.color.argb);
    const span = css.Element{ .name = "span" };
    const in = (try c.enter(&span)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0xFF0000FF), in.text.color.argb);
}

test "a transparent visited background is the unvisited one (1.48)" {
    var s = try Setup.init(
        \\a { background-color: rgb(0, 0, 255) }
        \\a:visited { background-color: transparent }
        \\a.b:visited { background-color: rgba(255, 0, 0, 0.5) }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = visited_link };
    const st = (try c.enter(&a)).?;
    try testing.expectEqual(@as(u32, 0xFF0000FF), st.background.color.argb);
    c.leave();
    // Not transparent: its red, with the unvisited alpha.
    const b = classed("a", "b", visited_link);
    const st_b = (try c.enter(&b)).?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), st_b.background.color.argb);
    c.leave();
}

test "a:visited::before takes the visited colours, over the visited link's (1.48)" {
    var s = try Setup.init(
        \\a { color: rgb(0, 0, 255) }
        \\a:visited { color: rgb(255, 0, 0) }
        \\a::before, a::after { content: "x" }
        \\a::after { color: rgb(0, 0, 1) }
        \\a:visited::after { color: rgb(0, 128, 0) }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = visited_link };
    _ = (try c.enter(&a)).?;
    defer c.leave();
    // Inherited from the link's visited colour; its own rule's.
    try testing.expectEqual(@as(u32, 0xFFFF0000), (try c.stylePseudo(.before)).?.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF008000), (try c.stylePseudo(.after)).?.text.color.argb);
}

test "inherit below a visited link takes the unvisited colour of a property not inherited (1.48)" {
    var s = try Setup.init(
        \\a { color: rgb(0, 0, 255); background-color: rgb(0, 0, 1) }
        \\a:visited { color: rgb(255, 0, 0); background-color: rgb(0, 128, 0) }
        \\span { background-color: inherit }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = visited_link };
    const st = (try c.enter(&a)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0xFF008000), st.background.color.argb);
    const span = css.Element{ .name = "span" };
    const in = (try c.enter(&span)).?;
    defer c.leave();
    // `color` is inherited visited; `background-color` the unvisited.
    try testing.expectEqual(@as(u32, 0xFFFF0000), in.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF000001), in.background.color.argb);
}

test "a gradient's currentcolor in a visited link is the visited colour (1.48)" {
    var s = try Setup.init(
        \\a { color: rgb(0, 0, 255); background-image: linear-gradient(currentcolor, rgb(1, 1, 1)) }
        \\a:visited { color: rgb(255, 0, 0) }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = visited_link };
    const st = (try c.enter(&a)).?;
    defer c.leave();
    const image = st.effects.background_images.?[0];
    const stops = image.gradient.?.stops.?;
    try testing.expectEqual(@as(u32, 0xFFFF0000), stops[0].colour.argb);
    try testing.expectEqual(@as(u32, 0xFF010101), stops[1].colour.argb);
}

test "a rule of no link's state gives what is in a visited link its colour (1.48)" {
    var s = try Setup.init(
        \\a { color: rgb(0, 0, 255) }
        \\a:visited { color: rgb(128, 0, 128) }
        \\div .t { color: rgb(0, 128, 0) }
        \\.p + .t { background-color: rgb(0, 0, 9) }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const div = css.Element{ .name = "div" };
    _ = (try c.enter(&div)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = visited_link };
    _ = (try c.enter(&a)).?;
    defer c.leave();
    const p = classed("span", "p", .{});
    _ = (try c.enter(&p)).?;
    c.leave();
    const t = classed("span", "t", .{});
    const st = (try c.enter(&t)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0xFF008000), st.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF000009), st.background.color.argb);
}

test "the text inside a visited link is filled in its own colour, not the link's (1.48)" {
    var s = try Setup.init(
        \\a { color: rgb(0, 0, 255) }
        \\a:visited { color: rgb(128, 0, 128) }
        \\.t { color: rgb(0, 128, 0) }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = visited_link };
    const sa = (try c.enter(&a)).?;
    defer c.leave();
    // `-webkit-text-fill-color` is `currentcolor`: the link's visited
    // colour, and still `currentcolor` for what is in it.
    try testing.expectEqual(@as(u32, 0xFF800080), sa.effects.text_fill_color.argb);
    try testing.expect(sa.effects.text_fill_color.current);
    const t = classed("b", "t", .{});
    const st = (try c.enter(&t)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0xFF008000), st.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF008000), st.effects.text_fill_color.argb);
    try testing.expect(st.effects.text_fill_color.current);
}

test "a visited fill colour given in the link's own colour is inherited as that colour (1.48)" {
    var s = try Setup.init(
        \\a { color: rgb(0, 0, 255) }
        \\a:visited { -webkit-text-fill-color: rgb(0, 0, 255) }
        \\.t { color: rgb(0, 128, 0) }
    );
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = visited_link };
    const sa = (try c.enter(&a)).?;
    defer c.leave();
    try testing.expect(!sa.effects.text_fill_color.current);
    const t = classed("b", "t", .{});
    const st = (try c.enter(&t)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0xFF008000), st.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF0000FF), st.effects.text_fill_color.argb);
}
