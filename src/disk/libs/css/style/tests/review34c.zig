// SPDX-License-Identifier: MIT
//! Round r34's third review (css.library 1.42): gap rules' lists mixed
//! by an animation as Chrome 159 mixes them - each longhand of an
//! axis's rules on its own, lists of other lengths repeated to as many
//! items as both counts divide, `repeat(auto, ...)`s so where the
//! values beside them are as many -, and widths of borders, outlines and
//! rules mixed down to whole pixels. Each case held against what Chrome
//! 159's getComputedStyle answered half way through it.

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
    \\html, div { display: block }
;

/// The property, its value from, to, and Chrome 159's half way.
const mixed = [_][4][]const u8{
    // Colours: their mix's text aside - Chrome's rgb(), ours a
    // color(srgb) -, Chrome's rgb(128, 0, 128), rgb(128, 64, 0) and
    // rgb(128, 0, 128), repeat(auto, rgb(128, 0, 128), rgb(0, 64, 128))
    // held below by value.
    .{ "column-rule-color", "red", "blue, green", "" },
    .{ "column-rule-color", "red, repeat(auto, blue)", "blue, repeat(auto, red, green)", "" },
    .{ "column-rule-width", "2px", "10px, 4px, 8px", "6px, 3px, 5px" },
    .{ "column-rule-width", "2px, 4px", "10px, 20px, 30px", "6px, 12px, 16px, 7px, 11px, 17px" },
    .{ "column-rule-width", "repeat(auto, 2px)", "10px", "10px" },
    .{ "column-rule-width", "repeat(auto, 2px)", "repeat(auto, 10px)", "repeat(auto, 6px)" },
    .{ "column-rule-width", "1px, repeat(auto, 2px)", "3px, repeat(auto, 10px)", "2px, repeat(auto, 6px)" },
    .{ "column-rule-width", "repeat(auto, 2px, 4px)", "repeat(auto, 10px)", "repeat(auto, 6px, 7px)" },
    .{ "column-rule-width", "1px, repeat(auto, 2px)", "repeat(auto, 10px), 3px", "repeat(auto, 10px), 3px" },
    .{ "column-rule-width", "repeat(2, 2px)", "10px, 20px, 30px", "6px, 11px, 16px, 6px, 11px, 16px" },
    .{ "column-rule-width", "1px, repeat(auto, 2px), 5px", "3px, repeat(auto, 10px, 20px), 7px", "2px, repeat(auto, 6px, 11px), 6px" },
    .{ "column-rule-width", "thin, repeat(auto, thick)", "medium, repeat(auto, 1px, 2px, 3px)", "2px, repeat(auto, 3px, 3px, 4px)" },
    .{ "column-rule-width", "1px", "4px", "2px" },
    .{ "column-rule-width", "0px", "1px", "0px" },
    .{ "row-rule-width", "medium, 2px", "4px", "3px, 3px" },
    .{ "column-rule-style", "solid, dotted", "dotted", "dotted" },
    .{ "column-rule-inset-cap-start", "0px", "10px", "5px" },
    .{ "border-top-width", "1px", "4px", "2px" },
    .{ "outline-width", "1px", "4px", "2px" },
};

test "gap rules' lists and widths mixed half way as Chrome 159 mixes them (1.42's review)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(testing.allocator);
    for (mixed, 0..) |c, i| {
        try text.print(testing.allocator, "@keyframes k{d} {{ from {{ {s}: {s} }} to {{ {s}: {s} }} }}\n", .{ i, c[0], c[1], c[0], c[2] });
        try text.print(testing.allocator, ".c{d} {{ animation: k{d} 1s linear both; column-rule-style: solid; row-rule-style: solid; border-style: solid; outline-style: solid }}\n", .{ i, i });
    }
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
    for (mixed, 0..) |c, i| {
        const class = try std.fmt.bufPrintZ(&name, "c{d}", .{i});
        const classes = [_][*:0]const u8{class.ptr};
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .animation_time_count = times.len, .animation_times = &times };
        const style = (try cascade.enter(&e)).?;
        defer cascade.leave();
        if (c[3].len == 0) {
            const list = style.gaps.column.colours;
            const want: []const u32 = if (i == 0) &.{ 0xFF800080, 0xFF804000 } else &.{ 0xFF800080, 0xFF800080, 0xFF004080 };
            try testing.expectEqual(want.len, list.count);
            for (want, list.items.?[0..list.count]) |w, got| try testing.expectEqual(w, got.argb);
            try testing.expectEqual(@as(u32, if (i == 0) 0 else 1), list.auto_at);
            try testing.expectEqual(@as(u32, if (i == 0) 0 else 2), list.auto_count);
            continue;
        }
        var buffer: [512]u8 = undefined;
        var writer = std.Io.Writer.fixed(&buffer);
        _ = try computed_text.write(&writer, style, null, properties.lookup(c[0]).?);
        if (!std.mem.eql(u8, writer.buffered(), c[3])) {
            std.debug.print("{s}: {s} -> {s} half way {s}, Chrome {s}\n", .{ c[0], c[1], c[2], writer.buffered(), c[3] });
            wrong += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}
