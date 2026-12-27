// SPDX-License-Identifier: MIT
//! SVG 2's geometry properties (css.library 1.49): `x`, `y`, `cx`,
//! `cy`, `r`, `rx`, `ry` and `d` read, computed, not inherited and
//! taken from an element's attributes as its presentation hints, as
//! Chrome 159 has them.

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

fn expectComputed(style: *const css.Style, name: []const u8, expected: []const u8) !void {
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup(name).?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

const Attributes = []const [2][*:0]const u8;

fn hintOf(attributes: Attributes, i: usize) sheet_module.Hint {
    return .{ .name = std.mem.span(attributes[i][0]), .value = std.mem.span(attributes[i][1]) };
}

test "geometry properties: their initial values, read from a sheet, not inherited, d's path() as Chrome 159 writes it (1.49)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\html { x: 5px; d: path("M 0 0 L 1 1") }
        \\rect { x: 10px; y: 20%; rx: 2em; font-size: 10px }
        \\circle { cx: calc(10% + 5px); r: -1px; r: 3px }
        \\ellipse { rx: -1px; ry: 50% }
        \\path { d: path("m 1 2 l 3 4 z") }
        \\g { d: path("M 0 0 x") }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    const top = (try cascade.enter(&root)).?;
    defer cascade.leave();
    try expectComputed(top, "x", "5px");
    {
        const e = css.Element{ .name = "g" };
        const st = (try cascade.enter(&e)).?;
        defer cascade.leave();
        // Not inherited; an invalid path() the declaration dropped.
        try expectComputed(st, "x", "0px");
        try expectComputed(st, "y", "0px");
        try expectComputed(st, "r", "0px");
        try expectComputed(st, "rx", "auto");
        try expectComputed(st, "ry", "auto");
        try expectComputed(st, "d", "none");
    }
    {
        const e = css.Element{ .name = "rect" };
        const st = (try cascade.enter(&e)).?;
        defer cascade.leave();
        try expectComputed(st, "x", "10px");
        try expectComputed(st, "y", "20%");
        try expectComputed(st, "rx", "20px");
        try testing.expect(!st.shape.rx_auto);
        try testing.expect(st.shape.ry_auto);
    }
    {
        const e = css.Element{ .name = "circle" };
        const st = (try cascade.enter(&e)).?;
        defer cascade.leave();
        try expectComputed(st, "cx", "calc(10% + 5px)");
        try expectComputed(st, "r", "3px");
    }
    {
        const e = css.Element{ .name = "ellipse" };
        const st = (try cascade.enter(&e)).?;
        defer cascade.leave();
        // A negative radius invalid: auto kept.
        try expectComputed(st, "rx", "auto");
        try expectComputed(st, "ry", "50%");
    }
    {
        const e = css.Element{ .name = "path" };
        const st = (try cascade.enter(&e)).?;
        defer cascade.leave();
        try expectComputed(st, "d", "path(\"M 1 2 L 4 6 Z\")");
    }
}

test "geometry properties as presentation hints: under the sheet, a negative r dropped, d drawn up to its error (1.49)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\.over { cx: 7px }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const attributes: Attributes = &.{
        .{ "cx", "4" },   .{ "cy", "10%" },            .{ "r", "-3" },
        .{ "rx", "1em" }, .{ "d", "M 1 1 L 2 2 x 3" },
    };
    const hints = try sheet_module.parseHints(test_memory, attributes.len, attributes, hintOf);
    defer sheet_module.disposeDeclarations(hints);
    const root = css.Element{ .name = "svg", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    {
        const e = css.Element{ .name = "circle", .hints = @ptrCast(hints) };
        const st = (try cascade.enter(&e)).?;
        defer cascade.leave();
        try expectComputed(st, "cx", "4px");
        try expectComputed(st, "cy", "10%");
        try expectComputed(st, "r", "0px");
        try expectComputed(st, "rx", "16px");
        try expectComputed(st, "d", "path(\"M 1 1 L 2 2\")");
    }
    {
        const classes = [_][*:0]const u8{"over"};
        const e = css.Element{ .name = "circle", .classes = &classes, .class_count = 1, .hints = @ptrCast(hints) };
        const st = (try cascade.enter(&e)).?;
        defer cascade.leave();
        try expectComputed(st, "cx", "7px");
    }
    const empty: Attributes = &.{.{ "d", "x" }};
    const none = try sheet_module.parseHints(test_memory, empty.len, empty, hintOf);
    defer sheet_module.disposeDeclarations(none);
    const e = css.Element{ .name = "path", .hints = @ptrCast(none) };
    const st = (try cascade.enter(&e)).?;
    defer cascade.leave();
    try expectComputed(st, "d", "none");
}

test "geometry properties mixed as Chrome 159 mixes them: lengths, d command by command - relative and absolute alike, an arc's flags -, the rest flipped (1.49)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\@keyframes ka { from { x: 10px; cy: 10% } to { x: 30px; cy: 30% } }
        \\@keyframes kb { from { rx: auto } to { rx: 20px } }
        \\@keyframes kc { from { d: path("m 50 60 h 20") } to { d: path("M 10 140 H 270") } }
        \\@keyframes kd { from { d: path("M 100 400 A 10 20 30 1 0 140 450") } to { d: path("M 300 200 A 50 60 70 0 1 380 290") } }
        \\@keyframes ke { from { d: path("M 0 0 L 10 10") } to { d: path("M 0 0 H 10") } }
        \\@keyframes kf { from { d: none } to { d: path("M 1 2") } }
        \\@keyframes kg { from { d: path("m 10 20 l 40 50 z l 40 60 z") } to { d: path("M 210 220 L 170 190 Z L 90 120 Z") } }
        \\.ka { animation: ka 8s linear paused }
        \\.kb { animation: kb 8s linear paused }
        \\.kc { animation: kc 8s linear paused }
        \\.kd { animation: kd 8s linear paused }
        \\.ke { animation: ke 8s linear paused }
        \\.kf { animation: kf 8s linear paused }
        \\.kg { animation: kg 8s linear paused }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const Case = struct { class: [*:0]const u8, time: f64, property: []const u8, text: []const u8 };
    // Chrome 159's getComputedStyle at an eighth and seven eighths: an
    // arc's flags flipped half way (wpt's d-interpolation-single.svg
    // wants them set where either is).
    const cases = [_]Case{
        .{ .class = "ka", .time = 1, .property = "x", .text = "12.5px" },
        .{ .class = "ka", .time = 1, .property = "cy", .text = "12.5%" },
        .{ .class = "kb", .time = 3, .property = "rx", .text = "auto" },
        .{ .class = "kb", .time = 5, .property = "rx", .text = "20px" },
        .{ .class = "kc", .time = 1, .property = "d", .text = "path(\"M 45 70 H 95\")" },
        .{ .class = "kc", .time = 7, .property = "d", .text = "path(\"M 15 130 H 245\")" },
        .{ .class = "kd", .time = 1, .property = "d", .text = "path(\"M 125 375 A 15 25 35 1 0 170 430\")" },
        .{ .class = "kd", .time = 7, .property = "d", .text = "path(\"M 275 225 A 45 55 65 0 1 350 310\")" },
        .{ .class = "ke", .time = 3, .property = "d", .text = "path(\"M 0 0 L 10 10\")" },
        .{ .class = "ke", .time = 5, .property = "d", .text = "path(\"M 0 0 H 10\")" },
        .{ .class = "kf", .time = 3, .property = "d", .text = "none" },
        .{ .class = "kf", .time = 5, .property = "d", .text = "path(\"M 1 2\")" },
        .{ .class = "kg", .time = 1, .property = "d", .text = "path(\"M 35 45 L 65 85 Z L 55 85 Z\")" },
    };
    for (cases) |k| {
        cascade.restart();
        var times = [_]f64{k.time};
        const classes = [_][*:0]const u8{k.class};
        const e = css.Element{ .name = "path", .classes = &classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
        const s = (try cascade.enter(&e)).?;
        defer cascade.leave();
        expectComputed(s, k.property, k.text) catch |err| {
            std.debug.print("case {s} at {d}\n", .{ k.class, k.time });
            return err;
        };
    }
}
