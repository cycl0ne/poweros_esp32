// SPDX-License-Identifier: MIT
//! Host tests of `zoom` (1.33, `zoom.zig`): each element's lengths
//! multiplied by its effective zoom - its `zoom` times its parent's -
//! once worked out unzoomed, as Chrome 159 lays them out; what an
//! element inherits, and `inherit`, the parent's value unzoomed and
//! zoomed again by the element's own; widths snapped once zoomed. The
//! numbers in the comments are Chrome 159's getComputedStyle and
//! getBoundingClientRect of the same.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const computed = @import("../computed.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div, p { display: block }
;

const Page = struct {
    cascade: *Cascade,
    sheets: [2]*sheet_module.Sheet,

    fn init(author: []const u8) !Page {
        const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
        errdefer cascade.deinit();
        const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
        errdefer sheet_module.dispose(system);
        const own = try sheet_module.parse(test_memory, author, .{ .origin = .author });
        errdefer sheet_module.dispose(own);
        try cascade.addSheet(system);
        try cascade.addSheet(own);
        return .{ .cascade = cascade, .sheets = .{ system, own } };
    }

    fn deinit(page: *Page) void {
        page.cascade.deinit();
        for (page.sheets) |s| sheet_module.dispose(s);
    }

    /// A `<div>` of class `class` entered (the root an `<html>`).
    fn enter(page: *Page, class: ?[*:0]const u8, root: bool) !*const css.Style {
        const classes = [_][*:0]const u8{class orelse ""};
        const e = css.Element{
            .name = if (root) "html" else "div",
            .classes = &classes,
            .class_count = if (class != null) 1 else 0,
            .flags = .{ .root = root },
        };
        return (try page.cascade.enter(&e)).?;
    }

    /// A size container of class `class` laid out `width` across.
    fn enterLaid(page: *Page, class: [*:0]const u8, width: f32) !*const css.Style {
        const classes = [_][*:0]const u8{class};
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .container_width = width, .container_height = 100, .flags = .{ .container_laid = true } };
        return (try page.cascade.enter(&e)).?;
    }
};

fn near(expected: f32, got: f32) !void {
    if (@abs(expected - got) > 0.01) {
        std.debug.print("expected {d}, got {d}\n", .{ expected, got });
        return error.TestExpectedEqual;
    }
}

test "zoom: the lengths of an element multiplied by its effective zoom, as Chrome 159 lays them out (1.33)" {
    var page = try Page.init(
        \\.a { zoom: 2; width: 100px; height: 50px; padding: 5px; border: 3px solid; margin: 7px; font-size: 10px; line-height: 15px; letter-spacing: 1px; word-spacing: 2px; text-indent: 4px }
        \\.b { width: inherit; line-height: inherit; border: medium solid }
        \\.c { zoom: 2; width: 10em; height: 1rem; font-size: 2em }
        \\.d { zoom: 0.5; width: 50vw; border: 1px solid; outline: 1px solid }
        \\.e { width: calc(10px + 10%); height: calc(1em + 2px); min-width: min(10px, 5%) }
        \\.k { zoom: 2; transform: translate(10px, 5px) matrix(1, 0, 0, 1, 3, 4); box-shadow: 2px 3px 4px 5px red; border-radius: 7px; background-size: 10px 20px; background-position: 5px 6px; filter: blur(2px) drop-shadow(1px 2px 3px red) }
    );
    defer page.deinit();
    _ = try page.enter(null, true);
    // Chrome: getComputedStyle 100px, 5px, 3px, 7px, 10px, 15px; the box
    // 232 across - (100 + 10 + 6) by 2.
    const a = try page.enter("a", false);
    try near(2, a.box.zoom);
    try near(200, a.box.width.value.px);
    try near(10, a.edges.padding[0].px);
    try near(6, a.edges.border_width[0]);
    try near(14, a.edges.margin[0].value.px);
    try near(20, a.font.size);
    try near(30, a.font.line_height.value);
    try near(2, a.text.letter_spacing.value.px);
    try near(4, a.text.word_spacing.px);
    try near(8, a.text.text_indent.value.px);
    {
        // `inherit` the parent's 100 pixels, zoomed again: 200; its
        // `medium` 3 pixels at a zoom of 2.
        const b = try page.enter("b", false);
        try near(1, b.box.zoom);
        try near(200, b.box.width.value.px);
        try near(30, b.font.line_height.value);
        try near(6, b.edges.border_width[0]);
        try near(20, b.font.size);
        page.cascade.leave();
    }
    {
        // A zoom of 4: 10em of a font of 20 (2em of 10) unzoomed, 200,
        // is 800; 1rem 16, 64. The line height inherited, 15 unzoomed,
        // is 60.
        const c = try page.enter("c", false);
        try near(800, c.box.width.value.px);
        try near(64, c.box.height.value.px);
        try near(80, c.font.size);
        try near(60, c.font.line_height.value);
        try near(8, c.text.word_spacing.px);
        page.cascade.leave();
    }
    {
        // A zoom of 2 by 0.5: 50vw is 600, a border 1 pixel.
        const d = try page.enter("d", false);
        try near(600, d.box.width.value.px);
        try near(1, d.edges.border_width[0]);
        try near(1, d.effects.outline_width);
        page.cascade.leave();
    }
    {
        // A sum's length zoomed, its percentage not; a calculation's
        // length inside it.
        const e = try page.enter("e", false);
        try near(20, e.box.width.value.px);
        try near(10, e.box.width.value.percent);
        try near(24, e.box.height.value.px);
        try testing.expectEqual(css.LengthKind.expression, e.box.min_width.value.kind);
        try near(5, @floatCast(computed.calcValue(e.box.min_width.value.expression.?, 100, test_memory)));
        try near(20, @floatCast(computed.calcValue(e.box.min_width.value.expression.?, 1000, test_memory)));
        page.cascade.leave();
    }
    page.cascade.leave();
    {
        const k = try page.enter("k", false);
        const t = k.box.transforms.?;
        try near(20, t[0].x.px);
        try near(10, t[0].y.px);
        try near(6, t[1].values[4]);
        try near(8, t[1].values[5]);
        const s = k.effects.box_shadows.?[0];
        try near(4, s.x);
        try near(6, s.y);
        try near(8, s.blur);
        try near(10, s.spread);
        try near(14, k.edges.radius[0].horizontal.px);
        try near(20, k.background.sizes.?[0].width.value.px);
        try near(12, k.background.positions_y.?[0].px);
        const f = k.box.filters.?;
        try near(4, f[0].amount);
        try near(2, f[1].x);
        try near(6, f[1].blur);
        page.cascade.leave();
    }
}

test "zoom: 0 and normal are 1, a percentage a fraction; widths snapped zoomed, as Chrome 159 does (1.33)" {
    var page = try Page.init(
        \\.f { zoom: 0; width: 100px }
        \\.g { zoom: normal; width: 100px }
        \\.h { zoom: 50%; width: 100px; outline: medium solid; column-rule: medium solid; border: 1.5px solid }
        \\.j { zoom: 3; border: thin solid; outline: thick solid }
    );
    defer page.deinit();
    _ = try page.enter(null, true);
    const f = try page.enter("f", false);
    try near(1, f.box.zoom);
    try near(100, f.box.width.value.px);
    page.cascade.leave();
    const g = try page.enter("g", false);
    try near(100, g.box.width.value.px);
    page.cascade.leave();
    // Chrome: 50 pixels across; `medium`, 1.5 pixels zoomed, drawn 1
    // (getComputedStyle 2px), and so 1.5px.
    const h = try page.enter("h", false);
    try near(0.5, h.box.zoom);
    try near(50, h.box.width.value.px);
    try near(1, h.effects.outline_width);
    try near(1, h.columns.rule_width);
    try near(1, h.edges.border_width[0]);
    page.cascade.leave();
    // Chrome: thin 3, thick 15 (getComputedStyle 1px and 5px).
    const j = try page.enter("j", false);
    try near(3, j.edges.border_width[0]);
    try near(15, j.effects.outline_width);
    page.cascade.leave();
}

test "zoom on the root, and inherited lengths zoomed by the element's own zoom, as Chrome 159 has them (1.33)" {
    var page = try Page.init(
        \\html { zoom: 2; font-size: 10px }
        \\.p { word-spacing: 100px; zoom: 2 }
        \\.qq { zoom: 2 }
        \\.r { width: 1rem; height: 10vw }
    );
    defer page.deinit();
    const root = try page.enter(null, true);
    try near(20, root.font.size);
    // 1rem the root's 10 pixels unzoomed, at a zoom of 2 (Chrome: 16px
    // and 32 across for 16 pixels); 10vw 120, 240.
    const r = try page.enter("r", false);
    try near(20, r.box.width.value.px);
    try near(240, r.box.height.value.px);
    page.cascade.leave();
    // A zoom of 4, then 8: each its word spacing 100 pixels unzoomed
    // (wpt's length-implicit-and-explicit-inheritance.html).
    const p = try page.enter("p", false);
    try near(400, p.text.word_spacing.px);
    const q = try page.enter("qq", false);
    try near(800, q.text.word_spacing.px);
    page.cascade.leave();
    page.cascade.leave();
}

test "zoom: a size container's size asked in CSS pixels, its zoom taken off, as Chrome 159 asks it (1.33)" {
    var page = try Page.init(
        \\.box { container-type: inline-size; width: 100px }
        \\.z { zoom: 2 }
        \\.child { width: 50px }
        \\@container (width > 120px) { .child { width: 10px } }
        \\.q { width: 50cqw }
    );
    defer page.deinit();
    _ = try page.enter(null, true);
    _ = try page.enter("z", false);
    // Laid out 200 across at a zoom of 2: 100 CSS pixels.
    _ = try page.enterLaid("box", 200);
    const child = try page.enter("child", false);
    try near(100, child.box.width.value.px);
    page.cascade.leave();
    const q = try page.enter("q", false);
    try near(100, q.box.width.value.px);
    page.cascade.leave();
    page.cascade.leave();
    page.cascade.leave();
}
