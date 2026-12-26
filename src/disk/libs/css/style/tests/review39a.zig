// SPDX-License-Identifier: MIT
//! Host tests of REVIEW39A's fix to round r39 (css.library 1.47), as
//! Chrome 159.0.8154.112 lays out the same pages:
//!
//! - `object-view-box`'s insets zoomed by the element's effective zoom,
//!   as the natural size the layout takes is: a 60x60 picture with
//!   `object-view-box: inset(0 0 30px 0)` is 120x60 at `zoom: 2`,
//!   30x15 at `zoom: 0.5` (object-view-box-zoom). Its percentages stay
//!   as they are, of the zoomed natural size.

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
    \\html, div { display: block }
;

fn enter(cascade: *Cascade, class: [*:0]const u8) !*const css.Style {
    const classes = [_][*:0]const u8{class};
    const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1 };
    return (try cascade.enter(&e)).?;
}

fn near(expected: f32, got: f32) !void {
    if (@abs(expected - got) > 0.01) {
        std.debug.print("expected {d}, got {d}\n", .{ expected, got });
        return error.TestExpectedEqual;
    }
}

test "object-view-box insets zoomed as Chrome 159 zooms them (1.47)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { object-view-box: inset(0 0 30px 10%) }
        \\.b { zoom: 2; object-view-box: inset(0 0 30px 10%) }
        \\.c { zoom: 0.5; object-view-box: inset(-4px 0 30px calc(10% + 2px)) }
        \\.d { zoom: 2; object-view-box: inset(1px round 3px 10% / 4px) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();

    const a = try enter(cascade, "a");
    const plain = a.effects.object_view_box;
    cascade.leave();
    try testing.expect(!plain.none);
    try near(30, plain.inset[2].px);

    const b = try enter(cascade, "b");
    const twice = b.effects.object_view_box;
    cascade.leave();
    try near(60, twice.inset[2].px);
    try near(0, twice.inset[3].px);
    try near(plain.inset[3].percent, twice.inset[3].percent);

    const c = try enter(cascade, "c");
    const half = c.effects.object_view_box;
    cascade.leave();
    try near(-2, half.inset[0].px);
    try near(15, half.inset[2].px);
    // A sum's length zoomed, its percentage not.
    try near(1, half.inset[3].px);
    try near(plain.inset[3].percent, half.inset[3].percent);

    // The `round` radii zoomed too, their percentages not.
    const d = try enter(cascade, "d");
    const rounded = d.effects.object_view_box;
    cascade.leave();
    try near(6, rounded.round[0].horizontal.px);
    try near(8, rounded.round[0].vertical.px);
    try near(10, rounded.round[1].horizontal.percent);
    try near(8, rounded.round[1].vertical.px);
}

fn expectSpecified(text: []const u8, want: []const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup("object-view-box").?;
    try testing.expect(try properties.parse(test_memory, &values, &store, property, values.all(), false, &out));
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try serialize.specified(&writer, test_memory, &values, &store, out.items()[0].property, out.items()[0].value);
    try testing.expectEqualStrings(want, writer.buffered());
}

test "object-view-box's round kept as written, as Chrome 159's style.objectViewBox gives it (1.47)" {
    try expectSpecified("inset(1px round 2px)", "inset(1px round 2px)");
    try expectSpecified("inset(1px round 2px 3px)", "inset(1px round 2px 3px)");
    try expectSpecified("inset(1px 2px round 10% 20% / 5px)", "inset(1px 2px round 10% 20% / 5px)");
    try expectSpecified("xywh(10px 20px 30px 40px round 5px)", "xywh(10px 20px 30px 40px round 5px)");
    try expectSpecified("rect(1px 50% 30px 4px round 3px)", "rect(1px 50% 30px 4px round 3px)");
    try expectSpecified("rect(auto auto auto auto round 1px)", "rect(auto auto auto auto round 1px)");
}
