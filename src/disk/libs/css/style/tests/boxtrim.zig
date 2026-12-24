// SPDX-License-Identifier: MIT
//! Host tests of CSS Box 4's `margin-trim` and CSS Borders 4's corner
//! shapes (1.43), as Chrome 159 reads, writes back, computes and
//! inherits them: `margin-trim`'s block ends alone, both written
//! `block`; each corner's shape a keyword or `superellipse()`, computed
//! to the latter's parameter - the physical longhands, the logical ones
//! through the writing mode, the shorthands of four, of a side and of a
//! logical side -; neither inherited.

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
const inf = std.math.inf(f32);

const user_agent =
    \\html, div, p { display: block }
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

test "margin-trim and corner-shape at the ends of their groups (1.43)" {
    try testing.expectEqual(@as(usize, 1), @sizeOf(css.MarginTrim));
    try testing.expectEqual(@offsetOf(css.Layout, "initial_letter") + @sizeOf(css.InitialLetter), @offsetOf(css.Layout, "margin_trim"));
    // `flex-wrap: balance` after it since 1.43 (tests/review35d.zig).
    try testing.expectEqual(@offsetOf(css.Layout, "margin_trim") + 1, @offsetOf(css.Layout, "flex_wrap_balance"));
    try testing.expectEqual(@offsetOf(css.Edges, "border_three_d") + 16, @offsetOf(css.Edges, "corner_shape"));
    try testing.expectEqual(@offsetOf(css.Edges, "corner_shape") + 16, @sizeOf(css.Edges));
    try testing.expectEqual([4]f32{ 1, 1, 1, 1 }, (css.Edges{}).corner_shape);
    try testing.expectEqual(@as(u8, 0), @as(u8, @bitCast(css.MarginTrim{})));
    try testing.expectEqual(@as(u8, 3), @as(u8, @bitCast(css.MarginTrim{ .block_start = true, .block_end = true })));
}

test "margin-trim read and written back as Chrome 159 does (1.43)" {
    try expectSpecified("margin-trim", "none", "none");
    try expectSpecified("margin-trim", "block", "block");
    try expectSpecified("margin-trim", "BLOCK", "block");
    try expectSpecified("margin-trim", "block-start", "block-start");
    try expectSpecified("margin-trim", "block-end", "block-end");
    try expectSpecified("margin-trim", "block-start block-end", "block");
    try expectSpecified("margin-trim", "block-end block-start", "block");
    // What Chrome 159 rejects: the inline ends, alone or with others.
    for ([_][]const u8{
        "inline",                  "inline-start",            "inline-end", "block inline",      "block-start inline-end",
        "inline-start block-end",  "block-start block-start", "none block", "block block-start", "1px",
        "inline-start inline-end",
    }) |bad| try expectSpecified("margin-trim", bad, null);
}

test "corner shapes read and written back as Chrome 159 does (1.43)" {
    for ([_][]const u8{ "round", "squircle", "bevel", "scoop", "notch", "square", "superellipse(1)", "superellipse(0.5)", "superellipse(-0.5)", "superellipse(infinity)", "superellipse(-infinity)", "superellipse(1000)" }) |v|
        try expectSpecified("corner-top-left-shape", v, v);
    try expectSpecified("corner-top-left-shape", "superellipse(calc(1 + 1))", "superellipse(calc(2))");
    try expectSpecified("corner-start-end-shape", "bevel", "bevel");
    try expectSpecified("corner-shape", "round bevel", "round; bevel; round; bevel");
    try expectSpecified("corner-shape", "round bevel scoop", "round; bevel; scoop; bevel");
    try expectSpecified("corner-shape", "round bevel scoop notch", "round; bevel; scoop; notch");
    try expectSpecified("corner-top-shape", "bevel scoop", "bevel; scoop");
    try expectSpecified("corner-left-shape", "bevel", "bevel; bevel");
    try expectSpecified("corner-block-start-shape", "bevel scoop", "bevel; scoop");
    for ([_][]const u8{ "rounded", "superellipse()", "superellipse(1px)", "superellipse(1, 2)", "round round round round round", "1", "infinity" }) |bad|
        try expectSpecified("corner-shape", bad, null);
    // Chrome 159 knows no `corner-start-shape`.
    try testing.expect(properties.lookup("corner-start-shape") == null);
}

test "margin-trim and corner shapes computed as Chrome 159 computes them (1.43); not inherited" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { margin-trim: block-end block-start; corner-shape: bevel scoop }
        \\.b { margin-trim: block-start; corner-shape: superellipse(calc(infinity)) notch squircle superellipse(-2.5) }
        \\.c { corner-top-shape: scoop; corner-bottom-shape: bevel squircle }
        \\.v { writing-mode: vertical-rl; corner-start-start-shape: bevel; corner-block-end-shape: notch scoop }
        \\.r { direction: rtl; corner-inline-start-shape: square }
        \\.i { margin-trim: inherit; corner-top-right-shape: inherit }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, "html", null, true);
    try expectComputed(root, "margin-trim", "none");
    try expectComputed(root, "corner-top-left-shape", "superellipse(1)");
    const Want = struct { [*:0]const u8, css.MarginTrim, [4]f32 };
    for ([_]Want{
        .{ "a", .{ .block_start = true, .block_end = true }, .{ 0, -1, 0, -1 } },
        .{ "b", .{ .block_start = true }, .{ inf, -inf, 2, -2.5 } },
        .{ "c", .{}, .{ -1, -1, 2, 0 } },
        // vertical-rl: the block start is the right, the inline start the
        // top - start-start the top right; block-end's two the left ones,
        // its start then its end.
        .{ "v", .{}, .{ -inf, 0, 1, -1 } },
        // rtl: the inline start is the right.
        .{ "r", .{}, .{ 1, inf, inf, 1 } },
    }) |w| {
        const style = try enter(cascade, "div", w[0], false);
        try testing.expectEqual(w[1], style.layout.margin_trim);
        try testing.expectEqual(w[2], style.edges.corner_shape);
        cascade.leave();
    }
    const a = try enter(cascade, "div", "a", false);
    try expectComputed(a, "margin-trim", "block");
    try expectComputed(a, "corner-top-right-shape", "superellipse(-1)");
    {
        // Not inherited, but where asked.
        const plain = try enter(cascade, "div", null, false);
        try testing.expectEqual(css.MarginTrim{}, plain.layout.margin_trim);
        try testing.expectEqual([4]f32{ 1, 1, 1, 1 }, plain.edges.corner_shape);
        cascade.leave();
        const i = try enter(cascade, "div", "i", false);
        try expectComputed(i, "margin-trim", "block");
        try testing.expectEqual([4]f32{ 1, -1, 1, 1 }, i.edges.corner_shape);
        cascade.leave();
    }
    cascade.leave();
    const b = try enter(cascade, "div", "b", false);
    try expectComputed(b, "margin-trim", "block-start");
    try expectComputed(b, "corner-top-left-shape", "superellipse(infinity)");
    try expectComputed(b, "corner-top-right-shape", "superellipse(-infinity)");
    try expectComputed(b, "corner-bottom-left-shape", "superellipse(-2.5)");
    cascade.leave();
    cascade.leave();
}

test "polygon() with as many points as are written (1.43; 128 before), the reference of a corner-shape test 331 of them" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    var text: std.Io.Writer.Allocating = .init(testing.allocator);
    defer text.deinit();
    try text.writer.writeAll(".p { clip-path: polygon(");
    for (0..331) |i| try text.writer.print("{s}{d}px {d}px", .{ if (i == 0) "" else ", ", i, i % 7 });
    try text.writer.writeAll(") }");
    const own = try sheet_module.parse(test_memory, text.written(), .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    _ = try enter(cascade, "html", null, true);
    const p = try enter(cascade, "div", "p", false);
    const shape = p.effects.clip_path.shape;
    try testing.expectEqual(css.ShapeKind.polygon, shape.kind);
    try testing.expectEqual(@as(u32, 331), shape.point_count);
    try testing.expectEqual(@as(f32, 330), shape.points.?[2 * 330].px);
    try testing.expectEqual(@as(f32, 330 % 7), shape.points.?[2 * 330 + 1].px);
    cascade.leave();
    cascade.leave();
}

test "path() mixed number by number where the commands pair up, else flipped half way (1.43); shape()'s start mixed whole; its second control point only after a /" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\@keyframes pair { from { clip-path: path(nonzero, 'M20,20h60 v60 h-60z M30,30 h40 v40 h-40z') } to { clip-path: path(nonzero, 'M50,50h50 v50 h-50z M20,20 h50 v50 h-50z') } }
        \\@keyframes odd { from { clip-path: path('M0 0 L10 10') } to { clip-path: path('M0 0 H10') } }
        \\@keyframes arc { from { clip-path: path('M0 0 A10 10 0 0 1 20 0') } to { clip-path: path('M0 0 A20 20 0 1 0 40 0') } }
        \\@keyframes start { from { clip-path: shape(from 20px 20px, hline by 60px, close) } to { clip-path: shape(from 50px 40px, hline by 50px, close) } }
        \\.start { animation: start 10s linear paused }
        \\.pair { animation: pair 10s linear paused }
        \\.odd { animation: odd 10s linear paused }
        \\.arc { animation: arc 10s linear paused }
        \\.q { clip-path: shape(from 10px 10px, curve to 60px 20px with 40px 0px, smooth to 90px 0px) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const Case = struct { class: [*:0]const u8, time: f64, path: []const u8 };
    const cases = [_]Case{
        .{ .class = "pair", .time = 5, .path = "M 35 35 h 55 v 55 h -55 Z M 25 25 h 45 v 45 h -45 Z" },
        .{ .class = "odd", .time = 4, .path = "M0 0 L10 10" },
        .{ .class = "odd", .time = 6, .path = "M0 0 H10" },
        .{ .class = "arc", .time = 2.5, .path = "M 0 0 A 12.5 12.5 0 0 1 25 0" },
        .{ .class = "arc", .time = 7.5, .path = "M 0 0 A 17.5 17.5 0 1 0 35 0" },
    };
    for (cases) |k| {
        cascade.restart();
        var times = [_]f64{k.time};
        const classes = [_][*:0]const u8{k.class};
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
        const s = (try cascade.enter(&e)).?;
        try testing.expectEqual(css.ShapeKind.path, s.effects.clip_path.shape.kind);
        try testing.expectEqualStrings(k.path, std.mem.span(s.effects.clip_path.shape.path.?));
        cascade.leave();
    }
    // shape()'s start mixed, its x and its y (both before 1.43 mixed
    // its x alone).
    {
        cascade.restart();
        var times = [_]f64{5};
        const classes = [_][*:0]const u8{"start"};
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
        const s = (try cascade.enter(&e)).?;
        const shape = s.effects.clip_path.shape;
        try testing.expectEqual(css.ShapeKind.shape, shape.kind);
        try testing.expectEqual(@as(u32, 1), shape.point_count);
        try testing.expectApproxEqAbs(@as(f32, 35), shape.points.?[0].px, 1e-3);
        try testing.expectApproxEqAbs(@as(f32, 30), shape.points.?[1].px, 1e-3);
        try testing.expectApproxEqAbs(@as(f32, 55), shape.commands.?[0].point[0].px, 1e-3);
        cascade.leave();
    }
    // A comma ends a curve's controls: the quadratic curve and the
    // smooth one after it are two commands.
    cascade.restart();
    _ = try enter(cascade, "html", null, true);
    const q = try enter(cascade, "div", "q", false);
    const shape = q.effects.clip_path.shape;
    try testing.expectEqual(@as(u32, 2), shape.command_count);
    try testing.expectEqual(@as(u8, 1), shape.commands.?[0].control_count);
    try testing.expectEqual(css.ShapeVerb.smooth, shape.commands.?[1].verb);
    cascade.leave();
    cascade.leave();
}
