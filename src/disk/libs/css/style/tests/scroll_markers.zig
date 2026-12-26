// SPDX-License-Identifier: MIT
//! Round r39's scroll markers (css.library 1.47, approved 2026-12-25):
//! `::scroll-marker`, `::scroll-marker-group`, the four logical
//! `::scroll-button()`s - their physical names and `*` -, with
//! `:disabled` and `:enabled` after them, `::column::scroll-marker`,
//! `:target-current` (`:target-before` and `:target-after` read, never
//! matched), and `scroll-marker-group` and `scroll-target-group`
//! computed as Chrome 159 writes them.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const properties = @import("../properties.zig");
const computed_text = @import("computed_text.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div { display: block }
    \\::scroll-marker-group { display: block }
;

fn expectComputed(style: *const css.Style, name: []const u8, expected: []const u8) !void {
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup(name).?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

fn rgb(st: ?*const css.Style) u32 {
    return (st orelse return 0xFFFFFFFF).text.color.argb & 0xFFFFFF;
}

fn setUp(author: []const u8) !struct { cascade: *Cascade, system: *sheet_module.Sheet, own: *sheet_module.Sheet } {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    errdefer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    const own = try sheet_module.parse(test_memory, author, .{ .origin = .author });
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    return .{ .cascade = cascade, .system = system, .own = own };
}

test "scroll-marker-group and scroll-target-group computed as Chrome 159 (1.47)" {
    const t = try setUp(
        \\.a { scroll-marker-group: before }
        \\.b { scroll-marker-group: after }
        \\.c { scroll-marker-group: before tabs }
        \\.d { scroll-marker-group: after links }
        \\.e { scroll-marker-group: links after }
        \\.f { scroll-target-group: auto }
    );
    defer {
        t.cascade.deinit();
        sheet_module.dispose(t.system);
        sheet_module.dispose(t.own);
    }
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    const top = (try t.cascade.enter(&root)).?;
    defer t.cascade.leave();
    try expectComputed(top, "scroll-marker-group", "none");
    try expectComputed(top, "scroll-target-group", "none");
    const cases = [_]struct { class: [*:0]const u8, group: []const u8, target: []const u8 }{
        .{ .class = "a", .group = "before links", .target = "none" },
        .{ .class = "b", .group = "after links", .target = "none" },
        .{ .class = "c", .group = "before tabs", .target = "none" },
        .{ .class = "d", .group = "after links", .target = "none" },
        // Out of order: no value.
        .{ .class = "e", .group = "none", .target = "none" },
        .{ .class = "f", .group = "none", .target = "auto" },
    };
    for (cases) |c| {
        const classes = [_][*:0]const u8{c.class};
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1 };
        const st = (try t.cascade.enter(&e)).?;
        defer t.cascade.leave();
        try expectComputed(st, "scroll-marker-group", c.group);
        try expectComputed(st, "scroll-target-group", c.target);
    }
}

test "scroll markers, groups and buttons styled, :disabled and :target-current matched (1.47)" {
    const t = try setUp(
        \\.s { overflow: auto; scroll-marker-group: after }
        \\.s::scroll-marker-group { color: rgb(0, 0, 1) }
        \\.i::scroll-marker { content: ""; color: rgb(0, 0, 2) }
        \\.i::scroll-marker:target-current { color: rgb(0, 0, 3) }
        \\.s::scroll-button(block-start) { content: ""; color: rgb(0, 0, 4) }
        \\.s::scroll-button(*):disabled { color: rgb(0, 0, 5) }
        \\.s::scroll-button(down) { content: ""; color: rgb(0, 0, 6) }
        \\.s::scroll-button(inline-end):enabled { content: ""; color: rgb(0, 0, 7) }
        \\.s::column::scroll-marker { content: ""; color: rgb(0, 0, 8) }
        \\.i:target-current { color: rgb(0, 0, 9) }
        \\.i:target-before, .i:target-after { color: rgb(9, 9, 9) }
        \\.s::scroll-button(sideways) { color: rgb(9, 9, 9) }
    );
    defer {
        t.cascade.deinit();
        sheet_module.dispose(t.system);
        sheet_module.dispose(t.own);
    }
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try t.cascade.enter(&root)).?;
    defer t.cascade.leave();
    const scroller_classes = [_][*:0]const u8{"s"};
    var scroller = css.Element{ .name = "div", .classes = &scroller_classes, .class_count = 1 };
    _ = (try t.cascade.enter(&scroller)).?;
    defer t.cascade.leave();
    try testing.expectEqual(@as(u32, 1), rgb(try t.cascade.stylePseudo(.scroll_marker_group)));
    try testing.expectEqual(@as(u32, 4), rgb(try t.cascade.stylePseudo(.scroll_button_block_start)));
    // `down` is block-end in a horizontal line.
    try testing.expectEqual(@as(u32, 6), rgb(try t.cascade.stylePseudo(.scroll_button_block_end)));
    try testing.expectEqual(@as(u32, 8), rgb(try t.cascade.stylePseudo(.column_scroll_marker)));
    // A button's `:disabled` and `:enabled`: its element's `disabled`
    // state, which the page sets for each button before it asks.
    try testing.expectEqual(@as(u32, 7), rgb(try t.cascade.stylePseudo(.scroll_button_inline_end)));
    scroller.state.disabled = true;
    try testing.expectEqual(@as(u32, 5), rgb(try t.cascade.stylePseudo(.scroll_button_block_start)));
    // Not `:enabled`: no content, so no button.
    if (try t.cascade.stylePseudo(.scroll_button_inline_end)) |st| try testing.expect(st.generated.content != .list);
    scroller.state.disabled = false;
    var item_classes = [_][*:0]const u8{"i"};
    var item = css.Element{ .name = "div", .classes = &item_classes, .class_count = 1 };
    {
        const st = (try t.cascade.enter(&item)).?;
        defer t.cascade.leave();
        // Not current; `:target-before` and `:target-after` never.
        try testing.expectEqual(@as(u32, 0), rgb(st));
        try testing.expectEqual(@as(u32, 2), rgb(try t.cascade.stylePseudo(.scroll_marker)));
    }
    // Current: its marker, and the element itself where it is a link of
    // a `scroll-target-group`.
    item.state.target_current = true;
    {
        const st = (try t.cascade.enter(&item)).?;
        defer t.cascade.leave();
        try testing.expectEqual(@as(u32, 9), rgb(st));
        try testing.expectEqual(@as(u32, 3), rgb(try t.cascade.stylePseudo(.scroll_marker)));
    }
}
