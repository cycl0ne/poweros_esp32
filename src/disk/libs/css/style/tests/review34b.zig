// SPDX-License-Identifier: MIT
//! Host tests of round 34's review (1.42): `position-visibility:
//! anchor-valid` (`css.PositionVisibility.anchor_valid`) and an
//! `initial-letter` sink given as a number written back (`.given`), as
//! Chrome 159 reads, computes and writes them.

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
const Cascade = cascade_module.Cascade;

const testing = std.testing;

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
    for (out.items()) |declaration| try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    try testing.expectEqualStrings(want, writer.buffered());
}

fn expectComputed(style: *const css.Style, name: []const u8, expected: []const u8) !void {
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup(name).?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

test "anchor_valid at the end of css.PositionVisibility (1.42)" {
    try testing.expectEqual(@as(usize, 2), @offsetOf(css.PositionVisibility, "anchor_valid"));
    try testing.expectEqual(@as(usize, 3), @sizeOf(css.PositionVisibility));
    try testing.expect(!(css.PositionVisibility{}).anchor_valid);
    try testing.expectEqual(@as(u8, 3), @intFromEnum(@FieldType(css.InitialLetter, "sink_keyword").given));
}

test "position-visibility: anchor-valid read and written back as Chrome 159 does (1.42)" {
    try expectSpecified("position-visibility", "anchor-valid", "anchor-valid");
    try expectSpecified("position-visibility", "anchor-visible anchor-valid", "anchor-valid anchor-visible");
    try expectSpecified("position-visibility", "no-overflow anchor-valid", "anchor-valid no-overflow");
    try expectSpecified("position-visibility", "anchor-valid anchors-visible", "anchor-valid anchor-visible");
    try expectSpecified("position-visibility", "no-overflow anchors-visible anchor-valid", "anchor-valid anchor-visible no-overflow");
    try expectSpecified("position-visibility", "anchors-valid", null);
    try expectSpecified("position-visibility", "always anchor-valid", null);
    try expectSpecified("position-visibility", "anchor-valid anchor-valid", null);
}

test "position-visibility: anchor-valid and initial-letter's given sink computed as Chrome 159 does (1.42)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, "html, div { display: block }", .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { position-visibility: anchor-valid }
        \\.b { position-visibility: no-overflow anchor-valid anchor-visible }
        \\.c { position-visibility: no-overflow anchor-valid }
        \\.d { initial-letter: 3 3 }
        \\.e { initial-letter: 3 calc(1 + 2) }
        \\.f { initial-letter: drop 3 }
        \\.g { initial-letter: 2.5 }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, "html", null, true);
    try expectComputed(root, "position-visibility", "anchor-visible");
    const Want = struct { [*:0]const u8, []const u8, []const u8 };
    for ([_]Want{
        .{ "a", "position-visibility", "anchor-valid" },
        .{ "b", "position-visibility", "anchor-valid anchor-visible no-overflow" },
        .{ "c", "position-visibility", "anchor-valid no-overflow" },
        .{ "d", "initial-letter", "3 3" },
        .{ "e", "initial-letter", "3 3" },
        .{ "f", "initial-letter", "3 drop" },
        .{ "g", "initial-letter", "2.5" },
    }) |w| {
        const style = try enter(cascade, "div", w[0], false);
        try expectComputed(style, w[1], w[2]);
        cascade.leave();
    }
    const d = try enter(cascade, "div", "d", false);
    try testing.expect(d.layout.initial_letter.sink_keyword == .given);
    try testing.expectEqual(@as(u32, 3), d.layout.initial_letter.sink);
    cascade.leave();
    const a = try enter(cascade, "div", "a", false);
    try testing.expect(a.position.position_visibility.anchor_valid and !a.position.position_visibility.anchors_visible);
    cascade.leave();
    cascade.leave();
}
