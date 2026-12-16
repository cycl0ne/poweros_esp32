// SPDX-License-Identifier: MIT
//! Host tests of CSS Text 3's `text-justify` (1.39) as Chrome 159 reads
//! it: `auto | none | inter-word | inter-character`, and `distribute`
//! read, written back and computed as `inter-character` (a legacy alias
//! at parse time); inherited, `auto` at first; kept in what was
//! `css.Text`'s last byte of padding, so a style of an older library
//! holds 0 - `auto` - there.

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
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div, span { display: block }
    \\span { display: inline }
;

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

/// `text` read as `name`'s value and written back as a specified value.
fn expectSpecified(name: []const u8, text: []const u8, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup(name).?;
    const read = try properties.parse(test_memory, &values, &store, property, values.all(), false, &out);
    const want = expected orelse return testing.expect(!read);
    try testing.expect(read);
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    const declaration = out.items()[0];
    try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    try testing.expectEqualStrings(want, writer.buffered());
}

test "text-justify kept in css.Text's last byte, which was padding (1.39)" {
    try testing.expectEqual(@offsetOf(css.Text, "text_spacing_trim") + 1, @offsetOf(css.Text, "text_justify"));
    // What was the struct's end; `text_box_edge` after it since 1.41.
    try testing.expectEqual(@offsetOf(css.Text, "text_box_edge"), @offsetOf(css.Text, "text_justify") + 1);
    try testing.expectEqual(@as(u8, 0), @intFromEnum(css.TextJustify.auto));
}

test "text-justify read and written back as Chrome 159 does (1.39): its four keywords, distribute as inter-character; nothing else" {
    try expectSpecified("text-justify", "auto", "auto");
    try expectSpecified("text-justify", "none", "none");
    try expectSpecified("text-justify", "inter-word", "inter-word");
    try expectSpecified("text-justify", "inter-character", "inter-character");
    try expectSpecified("text-justify", "INTER-Character", "inter-character");
    try expectSpecified("text-justify", "distribute", "inter-character");
    try expectSpecified("text-justify", "Distribute", "inter-character");
    try expectSpecified("text-justify", "normal", null);
    try expectSpecified("text-justify", "auto none", null);
    try expectSpecified("text-justify", "inter-character inter-word", null);
    try expectSpecified("text-justify", "inter-ideograph", null);
    try expectSpecified("text-justify", "kashida", null);
    try testing.expect(properties.lookup("-webkit-text-justify") == null);
}

test "text-justify computed as Chrome 159 computes it (1.39): auto at first, inherited by inline boxes too, distribute as inter-character" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { text-justify: none }
        \\.b { text-justify: distribute }
        \\.c { text-justify: kashida }
        \\.d { text-justify: inter-word }
        \\.e { text-justify: initial }
        \\.f { text-justify: inherit }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, "html", null, true);
    try testing.expectEqual(css.TextJustify.auto, root.text.text_justify);
    {
        const a = try enter(cascade, "div", "a", false);
        try testing.expectEqual(css.TextJustify.none, a.text.text_justify);
        // Inherited, and not set again by a value not read.
        const c = try enter(cascade, "span", "c", false);
        try testing.expectEqual(css.TextJustify.none, c.text.text_justify);
        const d = try enter(cascade, "span", "d", false);
        try testing.expectEqual(css.TextJustify.inter_word, d.text.text_justify);
        const f = try enter(cascade, "span", "f", false);
        try testing.expectEqual(css.TextJustify.inter_word, f.text.text_justify);
        cascade.leave();
        cascade.leave();
        const e = try enter(cascade, "span", "e", false);
        try testing.expectEqual(css.TextJustify.auto, e.text.text_justify);
        cascade.leave();
        cascade.leave();
        cascade.leave();
    }
    {
        const b = try enter(cascade, "div", "b", false);
        try testing.expectEqual(css.TextJustify.inter_character, b.text.text_justify);
        cascade.leave();
    }
    cascade.leave();
}
