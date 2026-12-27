// SPDX-License-Identifier: MIT
//! r41's review of the scroll bar parts (css.library 1.49): what may
//! follow a part's pseudo-element, each case as Chrome 159 reads it
//! (`CSSStyleSheet.insertRule` and `selectorText`, measured).

const std = @import("std");
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const syntax = @import("../syntax.zig");
const selectors = @import("../selectors.zig");

const testing = std.testing;

fn writtenBack(text: []const u8, buffer: []u8) !?[]const u8 {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var list = (try selectors.parse(test_memory, &values, values.all(), .{})) orelse return null;
    defer list.deinit(test_memory);
    var writer = std.Io.Writer.fixed(buffer);
    try selectors.serialize(&writer, &list);
    return writer.buffered();
}

test "what may follow a scroll bar's part, read as Chrome 159 reads it" {
    const cases = [_]struct { []const u8, ?[]const u8 }{
        .{ "::-webkit-scrollbar:hover", "::-webkit-scrollbar:hover" },
        .{ "::-webkit-scrollbar:is(:hover)", "::-webkit-scrollbar:is(:hover)" },
        .{ "::-webkit-scrollbar:where(:hover)", "::-webkit-scrollbar:where(:hover)" },
        .{ "::-webkit-scrollbar:window-inactive", "::-webkit-scrollbar:window-inactive" },
        .{ "::-webkit-scrollbar-button:horizontal:decrement", "::-webkit-scrollbar-button:horizontal:decrement" },
        .{ "::-webkit-scrollbar:not(:horizontal, :vertical)", "::-webkit-scrollbar:not(:horizontal, :vertical)" },
        .{ "::-webkit-scrollbar:not(:not(:hover))", "::-webkit-scrollbar:not(:not(:hover))" },
        .{ "::-webkit-scrollbar-thumb:hover:active", "::-webkit-scrollbar-thumb:hover:active" },
        .{ "div:hover::-webkit-scrollbar", "div:hover::-webkit-scrollbar" },
        // The forgiving lists drop what may not follow, the rest kept.
        .{ "::-webkit-scrollbar:is()", "::-webkit-scrollbar:is()" },
        .{ "::-webkit-scrollbar:is(:hover, .a)", "::-webkit-scrollbar:is(:hover)" },
        .{ "::-webkit-scrollbar:where(:hover, :focus)", "::-webkit-scrollbar:where(:hover)" },
        .{ "::-webkit-scrollbar:first-child", null },
        .{ "::-webkit-scrollbar:checked", null },
        .{ "::-webkit-scrollbar:root", null },
        .{ "::-webkit-scrollbar:visited", null },
        .{ "::-webkit-scrollbar:target", null },
        .{ "::-webkit-scrollbar:has(a)", null },
        .{ "::-webkit-scrollbar:-webkit-any(:hover)", null },
        .{ "::-webkit-scrollbar::before", null },
        .{ "::-webkit-scrollbar-thumb:focus", null },
    };
    var failed = false;
    for (cases) |case| {
        var buffer: [128]u8 = undefined;
        const got = try writtenBack(case[0], &buffer);
        if (case[1]) |want| {
            if (got == null) {
                std.debug.print("{s}: dropped\n", .{case[0]});
                failed = true;
            } else if (!std.mem.eql(u8, want, got.?)) {
                std.debug.print("{s}: {s}, not {s}\n", .{ case[0], got.?, want });
                failed = true;
            }
        } else if (got) |kept| {
            std.debug.print("{s}: kept as {s}\n", .{ case[0], kept });
            failed = true;
        }
    }
    try testing.expect(!failed);
}
