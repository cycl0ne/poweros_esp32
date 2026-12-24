// SPDX-License-Identifier: MIT
//! Host tests of css.library 1.43's `text-autospace` (CSS Text 4 §6.4)
//! and `text-fit` (CSS Text 5) as Chrome 159 reads, writes back and
//! computes them: `text-autospace` `normal | no-autospace` alone,
//! `no-autospace` at first; `text-fit` `none`, or `grow` or `shrink`
//! with a method and a percentage, not a method alone; both inherited.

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

test "text-autospace and text-fit at css.Text's end (1.43)" {
    try testing.expect(@offsetOf(css.Text, "text_autospace") > @offsetOf(css.Text, "text_box_edge"));
    try testing.expect(@offsetOf(css.Text, "text_fit") > @offsetOf(css.Text, "text_autospace"));
    try testing.expectEqual(@as(u8, 0), @intFromEnum(css.TextAutospace.no_autospace));
    const fit = css.TextFit{};
    try testing.expectEqual(@as(u8, 0), @intFromEnum(fit.kind));
}

test "text-autospace read and written back as Chrome 159 does (1.43): normal and no-autospace alone" {
    try expectSpecified("text-autospace", "normal", "normal");
    try expectSpecified("text-autospace", "NORMAL", "normal");
    try expectSpecified("text-autospace", "no-autospace", "no-autospace");
    try expectSpecified("text-autospace", "auto", null);
    try expectSpecified("text-autospace", "ideograph-alpha", null);
    try expectSpecified("text-autospace", "ideograph-numeric", null);
    try expectSpecified("text-autospace", "punctuation", null);
    try expectSpecified("text-autospace", "insert", null);
    try expectSpecified("text-autospace", "replace", null);
    try expectSpecified("text-autospace", "normal no-autospace", null);
}

test "text-fit read and written back as Chrome 159 does (1.43): consistent kept where written, a method alone not read" {
    try expectSpecified("text-fit", "none", "none");
    try expectSpecified("text-fit", "grow", "grow");
    try expectSpecified("text-fit", "shrink", "shrink");
    try expectSpecified("text-fit", "grow consistent", "grow consistent");
    try expectSpecified("text-fit", "GROW Per-Line", "grow per-line");
    try expectSpecified("text-fit", "grow per-line-all", "grow per-line-all");
    try expectSpecified("text-fit", "grow per-line 200%", "grow per-line 200%");
    try expectSpecified("text-fit", "shrink consistent 20%", "shrink consistent 20%");
    try expectSpecified("text-fit", "grow 0%", "grow 0%");
    try expectSpecified("text-fit", "shrink 100.5%", "shrink 100.5%");
    try expectSpecified("text-fit", "per-line", null);
    try expectSpecified("text-fit", "consistent 100%", null);
    try expectSpecified("text-fit", "grow 150% consistent", null);
    try expectSpecified("text-fit", "grow -5%", null);
    try expectSpecified("text-fit", "grow consistent 1.0", null);
    try expectSpecified("text-fit", "larger", null);
    try expectSpecified("text-fit", "none grow", null);
}

test "text-autospace and text-fit computed as Chrome 159 computes them (1.43): no-autospace and none at first, inherited" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { text-autospace: normal; text-fit: grow per-line 50% }
        \\.b { text-autospace: auto; text-fit: per-line }
        \\.c { text-autospace: initial; text-fit: shrink }
        \\.d { text-fit: grow calc(10% + 5%) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, "html", null, true);
    try testing.expectEqual(css.TextAutospace.no_autospace, root.text.text_autospace);
    try testing.expectEqual(css.TextFit{}, root.text.text_fit);
    {
        const a = try enter(cascade, "div", "a", false);
        try testing.expectEqual(css.TextAutospace.normal, a.text.text_autospace);
        try testing.expectEqual(css.TextFit{ .kind = .grow, .method = .per_line, .limit = 50 }, a.text.text_fit);
        // Inherited, and not set again by values not read.
        const b = try enter(cascade, "span", "b", false);
        try testing.expectEqual(css.TextAutospace.normal, b.text.text_autospace);
        try testing.expectEqual(css.TextFit{ .kind = .grow, .method = .per_line, .limit = 50 }, b.text.text_fit);
        const c = try enter(cascade, "span", "c", false);
        try testing.expectEqual(css.TextAutospace.no_autospace, c.text.text_autospace);
        try testing.expectEqual(css.TextFit{ .kind = .shrink }, c.text.text_fit);
        cascade.leave();
        cascade.leave();
        cascade.leave();
    }
    {
        const d = try enter(cascade, "div", "d", false);
        try testing.expectEqual(css.TextFit{ .kind = .grow, .limit = 15 }, d.text.text_fit);
        cascade.leave();
    }
    cascade.leave();
}
