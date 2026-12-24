// SPDX-License-Identifier: MIT
//! Round r35's third review (css.library 1.43): CSS Borders 4's
//! `border-shape` and CSS Backgrounds 4's `background-clip:
//! border-area`, as Chrome 159 reads, writes back and computes them -
//! one or two basic shapes, each with a box after it; the box Chrome
//! leaves out of both texts where it is the default (`half-border-box`
//! for one shape, `border-box` and `padding-box` for two); `rect()` and
//! `xywh()` computed to `inset()`; `border-area` in a list and through
//! the `background` shorthand, which sets the origin to the border box.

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
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    for (out.items(), 0..) |declaration, i| {
        if (i != 0) try writer.writeAll("; ");
        try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    }
    try testing.expectEqualStrings(want, writer.buffered());
}

test "border-shape read and written back as Chrome 159 does (1.43's review)" {
    try expectSpecified("border-shape", "none", "none");
    try expectSpecified("border-shape", "circle(50%)", "circle(50%)");
    // The default box left out: half-border-box for one shape.
    try expectSpecified("border-shape", "circle(50%) half-border-box", "circle(50%)");
    try expectSpecified("border-shape", "circle(50%) border-box", "circle(50%) border-box");
    try expectSpecified("border-shape", "inset(10px) content-box", "inset(10px) content-box");
    // For two, border-box after the first and padding-box after the
    // second.
    try expectSpecified("border-shape", "circle(50%) border-box circle(40%) padding-box", "circle(50%) circle(40%)");
    try expectSpecified("border-shape", "circle(50%) padding-box circle(40%) border-box", "circle(50%) padding-box circle(40%) border-box");
    try expectSpecified("border-shape", "inset(0) circle(0%)", "inset(0px) circle(0%)");
    try expectSpecified("border-shape", "polygon(50% 0%, 100% 100%, 0% 100%) margin-box", "polygon(50% 0%, 100% 100%, 0% 100%) margin-box");
    try expectSpecified("border-shape", "path(\"M 0 0 L 10 0 L 0 10 Z\")", "path(\"M 0 0 L 10 0 L 0 10 Z\")");
    // Not read: three shapes, a box alone, a url, two boxes after one.
    try expectSpecified("border-shape", "circle() circle() circle()", null);
    try expectSpecified("border-shape", "border-box", null);
    try expectSpecified("border-shape", "url(#a)", null);
    try expectSpecified("border-shape", "circle() border-box padding-box", null);
    try expectSpecified("border-shape", "none circle()", null);
}

test "background-clip: border-area read and written back (1.43's review)" {
    try expectSpecified("background-clip", "border-area", "border-area");
    try expectSpecified("background-clip", "border-area, padding-box, text", "border-area, padding-box, text");
    try expectSpecified("background-clip", "border-area border-box", null);
    try expectSpecified("background-clip", "padding-box text", null);
}

fn enter(cascade: *Cascade, class: [*:0]const u8) !*const css.Style {
    const classes = [_][*:0]const u8{class};
    const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1 };
    return (try cascade.enter(&e)).?;
}

fn expectComputed(style: *const css.Style, name: []const u8, expected: []const u8) !void {
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup(name).?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

test "border-shape and border-area computed as Chrome 159 computes them (1.43's review)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { border-shape: circle(50%) }
        \\.b { border-shape: circle(50%) border-box circle(40%) padding-box }
        \\.c { border-shape: inset(10px) content-box ellipse(closest-side farthest-side) margin-box }
        \\.d { border-shape: rect(10px 20px 30px 40px) }
        \\.e { border-shape: circle(50%) half-border-box }
        \\.f { background-clip: border-area, padding-box }
        \\.g { background: red border-area }
        \\.h { border-shape: circle(50%) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    {
        const st = try enter(cascade, "a");
        defer cascade.leave();
        try testing.expectEqual(@as(u8, 1), st.effects.border_shape.count);
        try testing.expect(st.effects.border_shape.shapes[0].kind == .shape);
        try testing.expect(!st.effects.border_shape.shapes[0].box_given);
        try expectComputed(st, "border-shape", "circle(50%)");
    }
    {
        const st = try enter(cascade, "b");
        defer cascade.leave();
        try testing.expectEqual(@as(u8, 2), st.effects.border_shape.count);
        try expectComputed(st, "border-shape", "circle(50%) circle(40%)");
    }
    {
        const st = try enter(cascade, "c");
        defer cascade.leave();
        try testing.expectEqual(css.GeometryBox.content_box, st.effects.border_shape.shapes[0].box);
        try testing.expectEqual(css.GeometryBox.margin_box, st.effects.border_shape.shapes[1].box);
        try expectComputed(st, "border-shape", "inset(10px) content-box ellipse(closest-side farthest-side) margin-box");
    }
    {
        const st = try enter(cascade, "d");
        defer cascade.leave();
        try expectComputed(st, "border-shape", "inset(10px calc(100% - 20px) calc(100% - 30px) 40px)");
    }
    {
        const st = try enter(cascade, "e");
        defer cascade.leave();
        try expectComputed(st, "border-shape", "circle(50%)");
    }
    {
        const st = try enter(cascade, "f");
        defer cascade.leave();
        try testing.expectEqual(@as(u8, 2), st.effects.background_clip_count);
        try testing.expectEqual(css.BackgroundClip.border_area, st.effects.background_clips.?[0]);
        try expectComputed(st, "background-clip", "border-area, padding-box");
        // Read as the border box where border-area is not known.
        try testing.expectEqual(css.VisualBox.border_box, st.background.clips.?[0]);
    }
    {
        const st = try enter(cascade, "g");
        defer cascade.leave();
        try expectComputed(st, "background-clip", "border-area");
        try expectComputed(st, "background-origin", "border-box");
    }
    {
        // Not inherited.
        const st = try enter(cascade, "h");
        defer cascade.leave();
        const child = css.Element{ .name = "div" };
        const inner = (try cascade.enter(&child)).?;
        defer cascade.leave();
        try testing.expectEqual(@as(u8, 0), inner.effects.border_shape.count);
        try expectComputed(inner, "border-shape", "none");
        _ = st;
    }
}

test "BorderShape at the end of Effects (1.43)" {
    try testing.expectEqual(std.mem.alignForward(usize, @offsetOf(css.Effects, "clip") + @sizeOf(@FieldType(css.Effects, "clip")), @alignOf(css.BorderShape)), @offsetOf(css.Effects, "border_shape"));
    try testing.expectEqual(@as(u8, 0), (css.Effects{}).border_shape.count);
    try testing.expectEqual(@as(u8, 4), @intFromEnum(css.BackgroundClip.border_area));
}
