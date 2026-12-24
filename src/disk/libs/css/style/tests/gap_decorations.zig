// SPDX-License-Identifier: MIT
//! Host tests of CSS Gap Decorations 1 (1.42) and `clip` (1.42), as
//! Chrome 159 reads, writes back and computes them: every value of
//! web-platform-tests' css/css-gaps/parsing and css-masking's clip tests
//! held against what Chrome answered for it (`gap_decorations_chrome.zig`),
//! the lists as `css.GapList` keeps them, `css.Columns`' rule from the
//! column lists, and the group shared, inherited not, zoomed.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const syntax = @import("../syntax.zig");
const grammar = @import("../grammar.zig");
const properties = @import("../properties.zig");
const serialize = @import("../serialize.zig");
const computed_text = @import("computed_text.zig");
const chrome = @import("gap_decorations_chrome.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div { display: block }
;

/// `text` read as `name`'s value and written back, its longhands' a
/// ` | ` apart; null where it is not read.
fn specifiedOf(buffer: []u8, name: []const u8, text: []const u8) !?[]const u8 {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup(name) orelse return null;
    if (!try properties.parse(test_memory, &values, &store, property, values.all(), false, &out)) return null;
    var writer = std.Io.Writer.fixed(buffer);
    for (out.items(), 0..) |declaration, i| {
        if (i > 0) try writer.writeAll(" | ");
        try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    }
    return writer.buffered();
}

fn enter(cascade: *Cascade, name: [*:0]const u8, class: ?[*:0]const u8, root: bool) !*const css.Style {
    const classes = [_][*:0]const u8{class orelse ""};
    const e = css.Element{
        .name = name,
        .classes = &classes,
        .class_count = if (class != null) 1 else 0,
        .flags = .{ .root = root },
    };
    return (try cascade.enter(&e)).?;
}

fn expectComputed(style: *const css.Style, name: []const u8, expected: []const u8) !void {
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup(name).?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

test "gap decorations and clip read and written back as Chrome 159 does (1.42)" {
    var buffer: [1024]u8 = undefined;
    var wrong: usize = 0;
    for (chrome.specified) |c| {
        const got = try specifiedOf(&buffer, c[0], c[1]);
        if (got == null or !std.mem.eql(u8, got.?, c[2])) {
            std.debug.print("{s}: {s} -> {?s}, Chrome {s}\n", .{ c[0], c[1], got, c[2] });
            wrong += 1;
        }
    }
    for (chrome.invalid) |c| {
        if (try specifiedOf(&buffer, c[0], c[1])) |got| {
            std.debug.print("{s}: {s} read as {s}, which Chrome does not\n", .{ c[0], c[1], got });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "gap decorations and clip computed as Chrome 159 computes them (1.42)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    // A rule a case, of the computed tests' `#target`.
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(testing.allocator);
    for (chrome.computed, 0..) |c, i| {
        try text.print(testing.allocator, ".c{d} {{ font-size: 40px; color: lime; {s}: {s} }}\n", .{ i, c[0], c[1] });
    }
    const own = try sheet_module.parse(test_memory, text.items, .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    _ = try enter(cascade, "html", null, true);
    defer cascade.leave();
    var wrong: usize = 0;
    var name: [16]u8 = undefined;
    for (chrome.computed, 0..) |c, i| {
        const class = try std.fmt.bufPrintZ(&name, "c{d}", .{i});
        const style = try enter(cascade, "div", class.ptr, false);
        defer cascade.leave();
        var buffer: [512]u8 = undefined;
        var writer = std.Io.Writer.fixed(&buffer);
        _ = try computed_text.write(&writer, style, null, properties.lookup(c[0]).?);
        if (!std.mem.eql(u8, writer.buffered(), c[2])) {
            std.debug.print("{s}: {s} computed {s}, Chrome {s}\n", .{ c[0], c[1], writer.buffered(), c[2] });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "gap rule lists kept as css.GapList, css.Columns' rule their first column values (1.42)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\html { color: blue }
        \\.a { column-rule: 4px solid red, repeat(2, thin dotted), repeat(auto, 2px dashed lime, 3px double), 9px; row-rule: none }
        \\.b { rule: thick; rule-break: intersection; column-rule-visibility-items: between; rule-overlap: column-over-row; rule-inset: 10% / overlap-join -5px; zoom: 2 }
        \\.c { column-rule: 5px none red }
        \\.d { column-rule-width: repeat(3, 1px, 2px) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, "html", null, true);
    defer cascade.leave();
    // Nothing given: the initial lists, empty; no group of its own.
    try testing.expect(root.gaps.column.widths.count == 0 and root.gaps.row.styles.count == 0);
    const a = try enter(cascade, "div", "a", false);
    const w = a.gaps.column.widths;
    try testing.expectEqual(@as(u32, 6), w.count);
    try testing.expectEqualSlices(f32, &.{ 4, 1, 1, 2, 3, 9 }, w.items.?[0..6]);
    try testing.expectEqual(@as(u32, 3), w.auto_at);
    try testing.expectEqual(@as(u32, 2), w.auto_count);
    try testing.expectEqualSlices(css.BorderStyle, &.{ .solid, .dotted, .dotted, .dashed, .double, .none }, a.gaps.column.styles.items.?[0..6]);
    // `currentcolor` the element's colour.
    try testing.expectEqual(@as(u32, 0xFF0000FF), a.gaps.column.colours.items.?[1].argb);
    try testing.expectEqual(@as(u32, 0xFF00FF00), a.gaps.column.colours.items.?[3].argb);
    try testing.expectEqual(@as(f32, 4), a.columns.rule_width);
    try testing.expectEqual(css.BorderStyle.solid, a.columns.rule_style);
    try testing.expectEqual(@as(u32, 0xFFFF0000), a.columns.rule_color.argb);
    try testing.expectEqual(css.BorderStyle.none, a.gaps.row.styles.items.?[0]);
    try expectComputed(a, "column-rule-width", "4px, 1px, 1px, repeat(auto, 2px, 3px), 9px");
    cascade.leave();
    const b = try enter(cascade, "div", "b", false);
    try testing.expectEqual(css.RuleBreak.intersection, b.gaps.column.rule_break);
    try testing.expectEqual(css.RuleBreak.intersection, b.gaps.row.rule_break);
    try testing.expectEqual(css.RuleVisibility.between, b.gaps.column.visibility);
    try testing.expectEqual(css.RuleVisibility.normal, b.gaps.row.visibility);
    try testing.expectEqual(css.RuleOverlap.column_over_row, b.gaps.overlap);
    try testing.expectEqual(@as(f32, 10), b.gaps.row.cap[1].value.percent);
    try testing.expect(b.gaps.row.junction[0].overlap_join);
    // Zoomed: the widths and lengths twice as long (1.33).
    try testing.expectEqual(@as(f32, 10), b.gaps.column.widths.items.?[0]);
    try testing.expectEqual(@as(f32, -10), b.gaps.column.junction[1].value.px);
    cascade.leave();
    // A rule of no style: its width kept in the list, none in css.Columns.
    const c = try enter(cascade, "div", "c", false);
    try testing.expectEqual(@as(f32, 5), c.gaps.column.widths.items.?[0]);
    try testing.expectEqual(@as(f32, 0), c.columns.rule_width);
    try expectComputed(c, "column-rule-width", "5px");
    cascade.leave();
    const d = try enter(cascade, "div", "d", false);
    try testing.expectEqualSlices(f32, &.{ 1, 2, 1, 2, 1, 2 }, d.gaps.column.widths.items.?[0..6]);
    try testing.expectEqual(@as(u32, 0), d.gaps.column.widths.auto_count);
    cascade.leave();
    // Two elements of the same rules share the group, whose lists are
    // kept once.
    const a2 = try enter(cascade, "div", "a", false);
    try testing.expectEqual(a.gaps, a2.gaps);
    cascade.leave();
}

test "clip computed into css.Effects.clip (1.42)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\.a { position: absolute; font-size: 16px; clip: rect(1em auto calc(2px + 1em) -4px) }
        \\.b { clip: rect(1px, 2px, 3px, 4px); zoom: 2 }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const root = try enter(cascade, "html", null, true);
    defer cascade.leave();
    try testing.expect(root.effects.clip.auto);
    const a = try enter(cascade, "div", "a", false);
    try testing.expect(!a.effects.clip.auto);
    try testing.expectEqual([4]bool{ false, true, false, false }, a.effects.clip.edge_auto);
    try testing.expectEqual(@as(f32, 16), a.effects.clip.edges[0]);
    try testing.expectEqual(@as(f32, 18), a.effects.clip.edges[2]);
    try testing.expectEqual(@as(f32, -4), a.effects.clip.edges[3]);
    try expectComputed(a, "clip", "rect(16px, auto, 18px, -4px)");
    cascade.leave();
    const b = try enter(cascade, "div", "b", false);
    try testing.expectEqual([4]f32{ 2, 4, 6, 8 }, b.effects.clip.edges);
    cascade.leave();
}
