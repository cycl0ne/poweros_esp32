// SPDX-License-Identifier: MIT
//! Round r40's APIs (css.library 1.48), each value Chrome 159's:
//! `:visited` for a link the program says was visited
//! (`ElementState.visited`) - its `:visited` rules' colours with the
//! unvisited alpha, nothing else of theirs, `:link` no longer
//! matching, `:any-link` still; what is in it inheriting them and
//! matching `:visited` ancestors, but no sibling of it, nor `:has()`
//! seeing it; a column rule's colour list taken as `currentcolor` -;
//! and `::before::marker` and `::after::marker` through `StylePseudo`,
//! over the `::before`'s or `::after`'s style.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

fn argb(st: ?*const css.Style) u32 {
    return (st orelse return 0x12345678).text.color.argb;
}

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

const link_rules =
    \\a { color: rgba(255, 0, 0, 0.5); width: 10px; column-rule-color: rgb(1, 2, 3) }
    \\a:link { background-color: rgb(0, 0, 255) }
    \\a:any-link { border-top-color: rgb(9, 9, 9) }
    \\a:visited { color: rgb(0, 128, 0); background-color: rgb(255, 255, 0); width: 300px; column-rule-color: rgb(4, 5, 6) }
    \\a:visited span { color: rgb(0, 0, 255) }
    \\a:visited + p { color: rgb(255, 0, 255) }
    \\div:has(a:visited) { color: rgb(255, 0, 255) }
    \\div:not(:has(a:visited)) { background-color: rgb(1, 1, 1) }
;

test "a visited link takes its :visited colours with the unvisited alpha, and nothing else (1.48)" {
    var s = try Setup.init(link_rules);
    defer s.deinit();
    const c = s.cascade;
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const div = css.Element{ .name = "div" };
    const d = (try c.enter(&div)).?;
    // `:has()` does not see the visited link.
    try testing.expectEqual(@as(u32, 0xFF000000), d.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF010101), d.background.color.argb);
    {
        const a = css.Element{ .name = "a", .state = .{ .link = true, .visited = true } };
        const st = (try c.enter(&a)).?;
        defer c.leave();
        try testing.expectEqual(@as(u32, 0x80008000), st.text.color.argb);
        // Styled as unvisited, `:link` matches: blue; as visited,
        // yellow, which it takes with blue's alpha.
        try testing.expectEqual(@as(u32, 0xFFFFFF00), st.background.color.argb);
        // `:any-link` still does.
        try testing.expectEqual(@as(u32, 0xFF090909), st.edges.border_color[0].argb);
        try testing.expectEqual(@as(f32, 10), st.box.width.value.px);
        {
            const span = css.Element{ .name = "span" };
            const in = (try c.enter(&span)).?;
            defer c.leave();
            // `a:visited span`'s blue, with the alpha its unvisited
            // colour inherits, half.
            try testing.expectEqual(@as(u32, 0x800000FF), in.text.color.argb);
        }
    }
    {
        // The next sibling: no visited style through `+`.
        const p = css.Element{ .name = "p" };
        const st = (try c.enter(&p)).?;
        defer c.leave();
        try testing.expectEqual(@as(u32, 0xFF000000), st.text.color.argb);
    }
    c.leave();
}

test "an unvisited link matches :link, not :visited (1.48)" {
    var s = try Setup.init(link_rules);
    defer s.deinit();
    const c = s.cascade;
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = .{ .link = true } };
    const st = (try c.enter(&a)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0x80FF0000), st.text.color.argb);
    try testing.expectEqual(@as(u32, 0xFF0000FF), st.background.color.argb);
}

test "a visited gap rule list is taken as the visited colour (1.48)" {
    var s = try Setup.init(
        \\a { color: rgb(0, 0, 0); column-rule-color: rgb(255, 0, 0) }
        \\a:visited { color: rgb(1, 2, 3); column-rule-color: rgb(255, 0, 0), rgb(0, 255, 0), rgb(0, 0, 255) }
        \\a:visited.one { column-rule-color: rgb(255, 255, 0) }
    );
    defer s.deinit();
    const c = s.cascade;
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const a = css.Element{ .name = "a", .state = .{ .link = true, .visited = true } };
    const st = (try c.enter(&a)).?;
    try testing.expectEqual(@as(u32, 0xFF010203), st.text.color.argb);
    // A list of three: the visited `color`, as Blink takes it.
    try testing.expectEqual(@as(u32, 0xFF010203), st.columns.rule_color.argb);
    c.leave();
    const classes = [_][*:0]const u8{"one"};
    const one = css.Element{ .name = "a", .classes = &classes, .class_count = 1, .state = .{ .link = true, .visited = true } };
    const st1 = (try c.enter(&one)).?;
    try testing.expectEqual(@as(u32, 0xFFFFFF00), st1.columns.rule_color.argb);
    c.leave();
}

test "::before::marker and ::after::marker through StylePseudo, over their pseudo-element (1.48)" {
    var s = try Setup.init(
        \\div::before, div::after { content: "x"; display: list-item; color: rgb(0, 0, 1); letter-spacing: 3px }
        \\div::marker { color: rgb(0, 0, 2) }
        \\div::before::marker { color: rgb(0, 0, 255) }
        \\div::after::marker { font-size: 30px }
    );
    defer s.deinit();
    const c = s.cascade;
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const div = css.Element{ .name = "div" };
    _ = (try c.enter(&div)).?;
    defer c.leave();
    try testing.expectEqual(@as(u32, 0xFF0000FF), argb(try c.stylePseudo(.before_marker)));
    const after = (try c.stylePseudo(.after_marker)).?;
    // The `::after`'s colour inherited, not `::marker`'s.
    try testing.expectEqual(@as(u32, 0xFF000001), after.text.color.argb);
    try testing.expectEqual(@as(f32, 30), after.font.size);
    try testing.expectEqual(@as(u32, 0xFF000002), argb(try c.stylePseudo(.marker)));
    try testing.expectEqual(@as(u32, 0xFF000001), argb(try c.stylePseudo(.before)));
}

test "no ::before::marker where there is no ::before (1.48)" {
    var s = try Setup.init("div::before::marker { color: blue }");
    defer s.deinit();
    const c = s.cascade;
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try c.enter(&root)).?;
    defer c.leave();
    const div = css.Element{ .name = "div" };
    _ = (try c.enter(&div)).?;
    defer c.leave();
    try testing.expect((try c.stylePseudo(.before_marker)) == null);
}
