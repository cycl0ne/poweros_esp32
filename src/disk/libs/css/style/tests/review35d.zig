// SPDX-License-Identifier: MIT
//! Host tests of CSS Flexbox 2's `flex-wrap: balance` and
//! `flex-line-count` (1.43), as Chrome 159 reads, writes back, computes
//! and inherits them: `balance` wraps - `wrap` with it says nothing
//! more, `wrap-reverse` is written first -; `flex-line-count` an integer
//! of 1 or more; neither inherited.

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

const user_agent =
    \\html, div { display: block }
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

/// `text` read as `name`'s value and written back as a specified value
/// - each longhand's for a shorthand, by `; ` -; null where it is not
/// read.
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
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    for (out.items(), 0..) |declaration, i| {
        if (i != 0) try writer.writeAll("; ");
        try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    }
    try testing.expectEqualStrings(want, writer.buffered());
}

/// A style's `name` written as getComputedStyle answers it.
fn expectComputed(style: *const css.Style, name: []const u8, expected: []const u8) !void {
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup(name).?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

test "flex-wrap: balance and flex-line-count at the end of css.Layout's fields (1.43)" {
    try testing.expectEqual(@offsetOf(css.Layout, "margin_trim") + 1, @offsetOf(css.Layout, "flex_wrap_balance"));
    try testing.expectEqual(std.mem.alignForward(usize, @offsetOf(css.Layout, "flex_wrap_balance") + 1, 4), @offsetOf(css.Layout, "flex_line_count"));
    // `margin_quirk` after it since 1.44.
    try testing.expectEqual(@offsetOf(css.Layout, "flex_line_count") + 4, @offsetOf(css.Layout, "margin_quirk"));
    const l = css.Layout{};
    try testing.expect(!l.flex_wrap_balance);
    try testing.expectEqual(@as(u32, 1), l.flex_line_count);
}

test "flex-wrap: balance and flex-line-count read and written back as Chrome 159 does (1.43)" {
    try expectSpecified("flex-wrap", "balance", "balance");
    try expectSpecified("flex-wrap", "wrap balance", "balance");
    try expectSpecified("flex-wrap", "balance wrap", "balance");
    try expectSpecified("flex-wrap", "balance wrap-reverse", "wrap-reverse balance");
    try expectSpecified("flex-wrap", "wrap-reverse", "wrap-reverse");
    for ([_][]const u8{ "balance balance", "nowrap balance", "balance nowrap", "wrap balance wrap", "balance 2" }) |bad|
        try expectSpecified("flex-wrap", bad, null);
    try expectSpecified("flex-flow", "column balance", "column; balance");
    try expectSpecified("flex-flow", "balance wrap-reverse row-reverse", "row-reverse; wrap-reverse balance");
    try expectSpecified("flex-flow", "wrap row balance", null);
    try expectSpecified("flex-line-count", "2", "2");
    for ([_][]const u8{ "0", "-1", "1.5", "auto", "none" }) |bad| try expectSpecified("flex-line-count", bad, null);
}

test "flex-wrap: balance and flex-line-count computed as Chrome 159 computes them (1.43); not inherited" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { flex-wrap: balance; flex-line-count: round(up, calc(7 / 2)) }
        \\.b { flex-flow: column balance wrap-reverse; flex-line-count: calc(NaN) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, "html", null, true);
    try expectComputed(root, "flex-wrap", "nowrap");
    try expectComputed(root, "flex-line-count", "1");
    const a = try enter(cascade, "div", "a", false);
    try expectComputed(a, "flex-wrap", "balance");
    try expectComputed(a, "flex-line-count", "4");
    try testing.expectEqual(css.FlexWrap.wrap, a.layout.flex_wrap);
    try testing.expect(a.layout.flex_wrap_balance);
    const inside = try enter(cascade, "div", null, false);
    try expectComputed(inside, "flex-wrap", "nowrap");
    try expectComputed(inside, "flex-line-count", "1");
    cascade.leave();
    cascade.leave();
    const b = try enter(cascade, "div", "b", false);
    try expectComputed(b, "flex-wrap", "wrap-reverse balance");
    try expectComputed(b, "flex-line-count", "1");
    try testing.expectEqual(css.FlexWrap.wrap_reverse, b.layout.flex_wrap);
}
