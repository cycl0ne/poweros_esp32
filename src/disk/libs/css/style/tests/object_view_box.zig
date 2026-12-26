// SPDX-License-Identifier: MIT
//! Round r39's `object-view-box` (css.library 1.47, approved 2026-12-25):
//! read and written back, and computed to the insets, as Chrome 159
//! does.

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

test "object-view-box read and written back as Chrome 159 (1.47)" {
    try expectSpecified("object-view-box", "none", "none");
    try expectSpecified("object-view-box", "inset(10%)", "inset(10%)");
    try expectSpecified("object-view-box", "inset(10px 20px 30px 40px)", "inset(10px 20px 30px 40px)");
    try expectSpecified("object-view-box", "rect(1px 10% 100px 50%)", "rect(1px 10% 100px 50%)");
    try expectSpecified("object-view-box", "rect(auto auto auto auto)", "rect(auto auto auto auto)");
    try expectSpecified("object-view-box", "rect(auto 5px auto 10%)", "rect(auto 5px auto 10%)");
    try expectSpecified("object-view-box", "xywh(1px 10% 100px 50%)", "xywh(1px 10% 100px 50%)");
    try expectSpecified("object-view-box", "circle(10px)", null);
    try expectSpecified("object-view-box", "ellipse(10px 20px)", null);
    try expectSpecified("object-view-box", "polygon(10px 20px 30px)", null);
    try expectSpecified("object-view-box", "path(\"M20,80 L50,20\")", null);
    try expectSpecified("object-view-box", "blah", null);
    try expectSpecified("object-view-box", "xywh(1px 10%)", null);
    try expectSpecified("object-view-box", "xywh(1px 10% -1px 5px)", null);
}

test "object-view-box computed to the insets as Chrome 159 (1.47)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { object-view-box: xywh(10px 20px 30px 40px) }
        \\.b { object-view-box: xywh(10% 20px 30px 40%) }
        \\.c { object-view-box: rect(1px 50% 30px 4px) }
        \\.d { object-view-box: inset(1px round 2px) }
        \\.e { object-view-box: circle(10px) }
        \\.f { object-view-box: rect(auto auto auto auto) }
        \\.g { object-view-box: xywh(10px 20px 30px 40px round 5px) }
        \\.h { object-view-box: rect(1px 50% 30px 4px round 3px) }
        \\.i { object-view-box: rect(auto auto auto auto round 1px) }
        \\.j { object-view-box: inset(1px round 0px) }
        \\.k { object-view-box: inset(1px 2px round 10% 20% / 5px) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    const top = (try cascade.enter(&root)).?;
    defer cascade.leave();
    try testing.expect(top.effects.object_view_box.none);
    try expectComputed(top, "object-view-box", "none");
    const cases = [_]struct { class: [*:0]const u8, text: []const u8 }{
        .{ .class = "a", .text = "inset(20px calc(100% - 40px) calc(100% - 60px) 10px)" },
        .{ .class = "b", .text = "inset(20px calc(90% - 30px) calc(60% - 20px) 10%)" },
        .{ .class = "c", .text = "inset(1px 50% calc(100% - 30px) 4px)" },
        // Its `round` kept, but where all corners are 0 (Chrome 159).
        .{ .class = "d", .text = "inset(1px round 2px)" },
        .{ .class = "e", .text = "none" },
        .{ .class = "f", .text = "inset(0%)" },
        .{ .class = "g", .text = "inset(20px calc(100% - 40px) calc(100% - 60px) 10px round 5px)" },
        .{ .class = "h", .text = "inset(1px 50% calc(100% - 30px) 4px round 3px)" },
        .{ .class = "i", .text = "inset(0% round 1px)" },
        .{ .class = "j", .text = "inset(1px)" },
        .{ .class = "k", .text = "inset(1px 2px round 10% 20% / 5px)" },
    };
    for (cases) |c| {
        const st = try enter(cascade, c.class);
        defer cascade.leave();
        try expectComputed(st, "object-view-box", c.text);
    }
}
