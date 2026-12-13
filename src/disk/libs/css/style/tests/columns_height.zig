// SPDX-License-Identifier: MIT
//! Host tests of Multi-column Layout 2's `column-height` and
//! `column-wrap` (1.34): as they compute, as `columns` sets them - its
//! `/ <'column-height'>`, `column-wrap` reset -, inherited only by
//! `inherit`, and `column-height` zoomed. The numbers in the comments are
//! Chrome 159's getComputedStyle of the same.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div { display: block }
;

fn enter(cascade: *Cascade, class: ?[*:0]const u8, root: bool) !*const css.Style {
    const classes = [_][*:0]const u8{class orelse ""};
    const e = css.Element{
        .name = if (root) "html" else "div",
        .classes = &classes,
        .class_count = if (class != null) 1 else 0,
        .flags = .{ .root = root },
    };
    return (try cascade.enter(&e)).?;
}

test "column-height and column-wrap as Chrome 159 computes them (1.34): a length made absolute, auto; columns' / <'column-height'> with column-wrap reset to auto; not inherited but by inherit; column-height zoomed" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\html { font-size: 40px }
        \\.a { column-height: 2.5em; column-wrap: nowrap }
        \\.b { columns: 0.25em 2 / 2.5em }
        \\.c { column-wrap: nowrap; columns: 100px / 100px }
        \\.d { columns: 100px / 100px; column-wrap: wrap }
        \\.e { columns: 3 / auto }
        \\.f { column-height: inherit; column-wrap: inherit }
        \\.g { zoom: 2; column-height: 30px }
        \\.h { columns: 100px / 50px wrap; column-height: -1px; column-wrap: none }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, null, true);
    try testing.expect(root.columns.height_auto);
    try testing.expectEqual(css.ColumnWrap.auto, root.columns.wrap);
    {
        // 100px nowrap; a child: auto auto.
        const a = try enter(cascade, "a", false);
        try testing.expect(!a.columns.height_auto);
        try testing.expectEqual(@as(f32, 100), a.columns.height);
        try testing.expectEqual(css.ColumnWrap.nowrap, a.columns.wrap);
        {
            const child = try enter(cascade, null, false);
            try testing.expect(child.columns.height_auto);
            try testing.expectEqual(css.ColumnWrap.auto, child.columns.wrap);
            cascade.leave();
        }
        {
            // `inherit`: 100px nowrap.
            const f = try enter(cascade, "f", false);
            try testing.expect(!f.columns.height_auto);
            try testing.expectEqual(@as(f32, 100), f.columns.height);
            try testing.expectEqual(css.ColumnWrap.nowrap, f.columns.wrap);
            cascade.leave();
        }
        cascade.leave();
    }
    {
        // columns "10px 2 / 100px".
        const b = try enter(cascade, "b", false);
        try testing.expectEqual(@as(u32, 2), b.columns.count);
        try testing.expectEqual(@as(f32, 10), b.columns.width);
        try testing.expect(!b.columns.height_auto);
        try testing.expectEqual(@as(f32, 100), b.columns.height);
        cascade.leave();
    }
    {
        // column-wrap auto: the shorthand after it resets it.
        const c = try enter(cascade, "c", false);
        try testing.expectEqual(css.ColumnWrap.auto, c.columns.wrap);
        try testing.expectEqual(@as(f32, 100), c.columns.height);
        cascade.leave();
    }
    {
        const d = try enter(cascade, "d", false);
        try testing.expectEqual(css.ColumnWrap.wrap, d.columns.wrap);
        cascade.leave();
    }
    {
        // columns "3": column-height auto.
        const e = try enter(cascade, "e", false);
        try testing.expectEqual(@as(u32, 3), e.columns.count);
        try testing.expect(e.columns.height_auto);
        cascade.leave();
    }
    {
        // 30px at a zoom of 2 is laid out 60 high.
        const g = try enter(cascade, "g", false);
        try testing.expectEqual(@as(f32, 60), g.columns.height);
        cascade.leave();
    }
    {
        // `/ 50px wrap`, a length below 0 and `none` are not read.
        const h = try enter(cascade, "h", false);
        try testing.expect(h.columns.height_auto);
        try testing.expect(h.columns.width_auto);
        try testing.expectEqual(css.ColumnWrap.auto, h.columns.wrap);
        cascade.leave();
    }
    cascade.leave();
}
