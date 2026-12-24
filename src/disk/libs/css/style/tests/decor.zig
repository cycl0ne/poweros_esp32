// SPDX-License-Identifier: MIT
//! Text decorations in css.library 1.43: `text-decoration-inset` as
//! Chrome 159 takes and answers it - `auto`, one length or percentage
//! for both ends, two for the start and the end, nothing else (Chrome
//! 159's CSS.supports: `5px auto` and a third value are not) -, not
//! inherited, scaled by `zoom`; and a colour mixed in sRGB by a
//! transition or an animation written back as Chrome 159 writes it,
//! `rgb()`, not `color(srgb ...)` (round r34's review).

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

const user_agent =
    \\html, div, p { display: block }
;

/// The class's declarations, the property asked, Chrome 159's answer.
const cases = [_][3][]const u8{
    .{ "text-decoration-inset: auto", "text-decoration-inset", "auto" },
    .{ "text-decoration-inset: 5px", "text-decoration-inset", "5px" },
    .{ "text-decoration-inset: -0.5em", "text-decoration-inset", "-8px" },
    .{ "text-decoration-inset: 5px 10%", "text-decoration-inset", "5px 10%" },
    .{ "text-decoration-inset: 3px 3px", "text-decoration-inset", "3px" },
    .{ "text-decoration-inset: calc(1em + 2px) 0", "text-decoration-inset", "18px 0px" },
    .{ "text-decoration-inset: 5px auto", "text-decoration-inset", "0px" },
    .{ "text-decoration-inset: 1px 2px 3px", "text-decoration-inset", "0px" },
    .{ "text-decoration-inset: 4px; zoom: 2", "text-decoration-inset", "8px" },
    .{ "animation: mix 1s linear both", "color", "rgb(128, 0, 128)" },
};

test "text-decoration-inset taken and answered as Chrome 159 does, sRGB mixes as rgb() (1.43)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(testing.allocator);
    try text.appendSlice(testing.allocator, "@keyframes mix { from { color: red } to { color: blue } }\n");
    for (cases, 0..) |c, i| try text.print(testing.allocator, ".c{d} {{ {s} }}\n", .{ i, c[0] });
    try text.appendSlice(testing.allocator, ".parent { text-decoration-inset: 7px }\n");
    const own = try sheet_module.parse(test_memory, text.items, .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    var wrong: usize = 0;
    var name: [16]u8 = undefined;
    var times = [_]f64{0.5};
    for (cases, 0..) |c, i| {
        const class = try std.fmt.bufPrintZ(&name, "c{d}", .{i});
        const classes = [_][*:0]const u8{class.ptr};
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .animation_time_count = times.len, .animation_times = &times };
        const style = (try cascade.enter(&e)).?;
        defer cascade.leave();
        var buffer: [256]u8 = undefined;
        var writer = std.Io.Writer.fixed(&buffer);
        _ = try computed_text.write(&writer, style, null, properties.lookup(c[1]).?);
        if (!std.mem.eql(u8, writer.buffered(), c[2])) {
            std.debug.print("{s}: {s} {s}, Chrome {s}\n", .{ c[0], c[1], writer.buffered(), c[2] });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);

    // Not inherited: a child of a box with an inset has none.
    const parent_classes = [_][*:0]const u8{"parent"};
    const parent = css.Element{ .name = "div", .classes = &parent_classes, .class_count = 1 };
    const outer = (try cascade.enter(&parent)).?;
    defer cascade.leave();
    try testing.expect(!outer.box.text_decoration_inset.auto);
    try testing.expectEqual(@as(f32, 7), outer.box.text_decoration_inset.start.px);
    const child = css.Element{ .name = "p" };
    const inner = (try cascade.enter(&child)).?;
    defer cascade.leave();
    try testing.expectEqual(@as(f32, 0), inner.box.text_decoration_inset.start.px);
    try testing.expectEqual(@as(f32, 0), inner.box.text_decoration_inset.end.px);
}
