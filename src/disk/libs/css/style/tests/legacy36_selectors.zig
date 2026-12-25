// SPDX-License-Identifier: MIT
//! Round r36's legacy row (css.library 1.44): the `::-webkit-`
//! pseudo-elements and `:-webkit-` pseudo-classes Chrome 159 reads, and
//! a scrollbar's pseudo-classes, read, written back and matched as it
//! does.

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

test "the -webkit- pseudo-elements and pseudo-classes read and written back as Chrome 159 (1.44)" {
    const cases = [_]struct { []const u8, ?[]const u8 }{
        .{ "x::-webkit-foo", "x::-webkit-foo" },
        .{ "x::-WEBKIT-Scrollbar", "x::-webkit-scrollbar" },
        .{ "::-webkit-", "::-webkit-" },
        .{ "::-webkit-input-placeholder", "::-webkit-input-placeholder" },
        .{ "::-webkit-file-upload-button:hover", "::-webkit-file-upload-button:hover" },
        .{ "a, b::-webkit-scrollbar", "a, b::-webkit-scrollbar" },
        .{ "::-webkit-scrollbar:horizontal", "::-webkit-scrollbar:horizontal" },
        .{ "::-webkit-scrollbar:hover:horizontal", "::-webkit-scrollbar:hover:horizontal" },
        .{ "::-webkit-scrollbar-thumb:window-inactive", "::-webkit-scrollbar-thumb:window-inactive" },
        .{ "::-webkit-resizer:vertical:decrement", "::-webkit-resizer:vertical:decrement" },
        .{ "::selection:window-inactive", "::selection:window-inactive" },
        .{ ":horizontal", ":horizontal" },
        .{ "a:window-inactive", "a:window-inactive" },
        .{ "::-webkit-foo:focus", "::-webkit-foo:focus" },
        .{ "::-webkit-foo:not(:hover)", "::-webkit-foo:not(:hover)" },
        .{ "::-webkit-foo:hover:focus-visible", "::-webkit-foo:hover:focus-visible" },
        .{ "::part(a)::-webkit-input-placeholder", "::part(a)::-webkit-input-placeholder" },
        .{ ":host::-webkit-scrollbar", ":host::-webkit-scrollbar" },
        // Kept as written in a forgiving list, as the tests have it
        // (Chrome 159 writes `:is()`).
        .{ ":is(::-webkit-scrollbar)", ":is(::-webkit-scrollbar)" },
        .{ ":-webkit-any(a, b) c", ":-webkit-any(a, b) c" },
        .{ ":-WEBKIT-ANY(a)", ":-webkit-any(a)" },
        .{ ":-webkit-any(:hover)", ":-webkit-any(:hover)" },
        .{ ":-webkit-any(:-webkit-any(a))", ":-webkit-any(:-webkit-any(a))" },
        .{ ":-webkit-any(:is(a b))", ":-webkit-any(:is(a b))" },
        .{ ":not(:-webkit-any(a))", ":not(:-webkit-any(a))" },
        .{ ":has(:-webkit-any(a))", ":has(:-webkit-any(a))" },
        .{ ":-webkit-full-screen", ":-webkit-full-screen" },
        .{ ":-webkit-full-screen-ancestor:hover", ":-webkit-full-screen-ancestor:hover" },
        .{ ":-webkit-full-page-media", ":-webkit-full-page-media" },
        .{ ":-webkit-autofill:hover", ":-webkit-autofill:hover" },
        .{ ":-webkit-any-link", ":-webkit-any-link" },
        .{ ":-webkit-drag", ":-webkit-drag" },
        // Those Chrome 159 drops.
        .{ ":-webkit-foo", null },
        .{ ":-webkit-full-screen-document", null },
        .{ ":-webkit-any(a b)", null },
        .{ ":-webkit-any(a > b)", null },
        .{ ":-webkit-any()", null },
        .{ ":-webkit-any(a,)", null },
        .{ ":-webkit-any(.a::before)", null },
        .{ ":-webkit-any(:has(a))", null },
        .{ "::-webkit-foo:-webkit-any(:hover)", null },
        .{ "::-webkit-foo:first-child", null },
        .{ "::-webkit-foo:enabled", null },
        .{ "::-webkit-foo:horizontal", null },
        .{ "::-webkit-foo:active:decrement", null },
        .{ "::before:horizontal", null },
        .{ "::placeholder:horizontal", null },
        .{ "::-webkit-input-placeholder:first-child", null },
        .{ "::-webkit-scrollbar:hover::before", null },
        .{ "::-webkit-foo::-webkit-bar", null },
        .{ "::-webkit-foo::before", null },
        .{ "::before::-webkit-foo", null },
        .{ "::-webkit-input-placeholder::before", null },
        .{ "::-webkit-file-upload-button::before", null },
        .{ "::slotted(a)::-webkit-scrollbar", null },
        .{ "::-webkit-foo()", null },
        .{ "::-webkit-foo(a)", null },
        .{ "a::-webkit-scrollbar b", null },
        .{ ":-webkit-foo", null },
    };
    for (cases) |case| {
        var buffer: [256]u8 = undefined;
        const got = try writtenBack(case[0], &buffer);
        if (case[1]) |expected| {
            if (got == null or !std.mem.eql(u8, got.?, expected)) {
                std.debug.print("\"{s}\": \"{?s}\", expected \"{s}\"\n", .{ case[0], got, expected });
                return error.TestExpectedEqual;
            }
        } else if (got) |text| {
            std.debug.print("\"{s}\": \"{s}\", expected it invalid\n", .{ case[0], text });
            return error.TestExpectedEqual;
        }
    }
}

test ":-webkit-any() of a class's specificity; the aliases the standard's (1.44)" {
    const cases = [_]struct { []const u8, [3]u32 }{
        .{ "p:-webkit-any(#a)", .{ 0, 1, 1 } },
        .{ "p:-webkit-any(#a, div)", .{ 0, 1, 1 } },
        .{ ":-webkit-any(.a.b)", .{ 0, 1, 0 } },
        .{ "::-webkit-scrollbar", .{ 0, 0, 1 } },
        .{ ":horizontal", .{ 0, 1, 0 } },
    };
    for (cases) |case| {
        var values = try syntax.read(test_memory, case[0], .{});
        defer values.deinit(test_memory);
        var list = (try selectors.parse(test_memory, &values, values.all(), .{})).?;
        defer list.deinit(test_memory);
        try testing.expectEqual(selectors.specificity(case[1][0], case[1][1], case[1][2]), list.items()[0].specificity);
    }
    {
        var values = try syntax.read(test_memory, "::-webkit-input-placeholder, ::-webkit-file-upload-button, ::-webkit-scrollbar", .{});
        defer values.deinit(test_memory);
        var list = (try selectors.parse(test_memory, &values, values.all(), .{})).?;
        defer list.deinit(test_memory);
        const items = list.items();
        try testing.expectEqual(selectors.PseudoElement.placeholder, selectors.subjectOf(&list, &items[0]).pseudo.?);
        try testing.expectEqual(selectors.PseudoElement.file_selector_button, selectors.subjectOf(&list, &items[1]).pseudo.?);
        try testing.expectEqual(selectors.PseudoElement.webkit_scrollbar, selectors.subjectOf(&list, &items[2]).pseudo.?);
    }
}

test "@supports selector() answers for the -webkit- pseudo-elements of Chrome's controls alone (1.44)" {
    const cases = [_]struct { []const u8, bool }{
        .{ "::-webkit-unknown-pseudo", false }, .{ "::-webkit-details-marker", false }, .{ "::-webkit-outer-spin-button", false },
        .{ "::-webkit-scrollbar", true },       .{ "::-webkit-resizer", true },         .{ "::-webkit-input-placeholder", true },
        .{ "::-webkit-slider-thumb", true },    .{ "::-WEBKIT-Progress-Bar", true },    .{ ":-webkit-any(a)", true },
        .{ ":horizontal", true },               .{ ":-webkit-full-screen", true },
    };
    for (cases) |case| {
        var values = try syntax.read(test_memory, case[0], .{});
        defer values.deinit(test_memory);
        const got = try selectors.supported(test_memory, &values, values.all(), .{});
        testing.expectEqual(case[1], got) catch |err| {
            std.debug.print("{s}\n", .{case[0]});
            return err;
        };
    }
}
