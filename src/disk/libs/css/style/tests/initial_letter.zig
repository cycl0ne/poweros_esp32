// SPDX-License-Identifier: MIT
//! Host tests of CSS Inline 3's `initial-letter` (1.42), as Chrome 159
//! reads, writes back, computes and inherits it: `normal`, or a size of
//! 1 or more with a sink - a whole number of 1 or more, `drop` or
//! `raise`, the keyword before the size too, written back after it -;
//! a calc() integer rounded where it is computed; not inherited; in
//! `style=`, in sheets and on `::first-letter`.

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

/// `text` read as `initial-letter`'s value and written back as a
/// specified value; null where it is not read.
fn expectSpecified(text: []const u8, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup("initial-letter").?;
    const read = try properties.parse(test_memory, &values, &store, property, values.all(), false, &out);
    const want = expected orelse return testing.expect(!read);
    try testing.expect(read);
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    for (out.items()) |declaration| try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    try testing.expectEqualStrings(want, writer.buffered());
}

/// A style's `initial-letter` written as getComputedStyle answers it.
fn expectComputed(style: *const css.Style, expected: []const u8) !void {
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup("initial-letter").?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

test "initial-letter at the end of css.Layout's fields (1.42)" {
    const at = @offsetOf(css.Layout, "initial_letter");
    try testing.expectEqual(std.mem.alignForward(usize, @offsetOf(css.Layout, "baseline_source") + 1, 4), at);
    // `margin-trim` after it since 1.43 (tests/boxtrim.zig).
    try testing.expectEqual(at + @sizeOf(css.InitialLetter), @offsetOf(css.Layout, "margin_trim"));
    try testing.expectEqual(@as(usize, 12), @sizeOf(css.InitialLetter));
    const il = css.InitialLetter{};
    try testing.expectEqual(@as(f32, 0), il.size);
    try testing.expectEqual(@as(u32, 0), il.sink);
    try testing.expectEqual(@as(u8, 0), @intFromEnum(il.sink_keyword));
}

test "initial-letter read and written back as Chrome 159 does (1.42)" {
    try expectSpecified("normal", "normal");
    try expectSpecified("NORMAL", "normal");
    try expectSpecified("1", "1");
    try expectSpecified("3", "3");
    try expectSpecified("2.5", "2.5");
    try expectSpecified("1.23 456", "1.23 456");
    try expectSpecified("3 2", "3 2");
    try expectSpecified("1.0 1", "1 1");
    try expectSpecified("3e0", "3");
    try expectSpecified("  3   2 ", "3 2");
    try expectSpecified("3 drop", "3 drop");
    try expectSpecified("3 Raise", "3 raise");
    try expectSpecified("2.5 drop", "2.5 drop");
    try expectSpecified("drop 3", "3 drop");
    try expectSpecified("DROP 3", "3 drop");
    try expectSpecified("raise 2", "2 raise");
    try expectSpecified("100 100", "100 100");
    try expectSpecified("calc(2 + 1)", "calc(3)");
    try expectSpecified("3 calc(1.5)", "3 calc(1.5)");
    try expectSpecified("calc(2.5) calc(2)", "calc(2.5) calc(2)");
    // What Chrome 159 rejects (CSS.supports false), as
    // initial-letter-invalid.html has it and more.
    for ([_][]const u8{
        "0",        "0.5",      "0.99",     "-1",         "3 0",       "3 -1",  "3 2.5",      "1 1.5",
        "drop",     "raise",    "foobar",   "drop 1 2",   "raise 1 2", "1 2 3", "1 drop 3",   "1 raise 3",
        "3 2 drop", "normal 3", "3 normal", "drop raise", "3px",       "3 1px", "1 foobar 3", "3 drop 2",
    }) |bad| try expectSpecified(bad, null);
}

test "initial-letter computed as Chrome 159 computes it (1.42): the sink kept as given, the whole part for drop, 1 for raise; not inherited" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.n { initial-letter: normal }
        \\.a { initial-letter: 3 }
        \\.b { initial-letter: 2.5 }
        \\.c { initial-letter: 3 2 }
        \\.d { initial-letter: drop 2.5 }
        \\.e { initial-letter: 3 raise }
        \\.f { initial-letter: 1.23 calc(45.6) }
        \\.g { initial-letter: calc(2 + 1) }
        \\.h { initial-letter: calc(0.5) }
        \\.i { initial-letter: 3 calc(1.5) }
        \\.k { initial-letter: 0.5 }
        \\.j { initial-letter: 4 }
        \\.j .m { initial-letter: inherit }
        \\.j div::first-letter { initial-letter: 2 drop }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, "html", null, true);
    try expectComputed(root, "normal");
    try testing.expectEqual(css.InitialLetter{}, root.layout.initial_letter);
    const Keyword = @FieldType(css.InitialLetter, "sink_keyword");
    const Want = struct { [*:0]const u8, []const u8, f32, u32, Keyword };
    for ([_]Want{
        .{ "n", "normal", 0, 0, .none },
        .{ "a", "3", 3, 3, .none },
        .{ "b", "2.5", 2.5, 2, .none },
        .{ "c", "3 2", 3, 2, .given },
        .{ "d", "2.5 drop", 2.5, 2, .drop },
        .{ "e", "3 raise", 3, 1, .raise },
        .{ "f", "1.23 46", 1.23, 46, .given },
        .{ "g", "3", 3, 3, .none },
        .{ "h", "1", 1, 1, .none },
        .{ "i", "3 2", 3, 2, .given },
        .{ "k", "normal", 0, 0, .none },
    }) |w| {
        const style = try enter(cascade, "div", w[0], false);
        try expectComputed(style, w[1]);
        try testing.expectEqual(w[2], style.layout.initial_letter.size);
        try testing.expectEqual(w[3], style.layout.initial_letter.sink);
        try testing.expectEqual(w[4], style.layout.initial_letter.sink_keyword);
        cascade.leave();
    }
    // Not inherited: a child of `initial-letter: 4` is normal, but where
    // it says `inherit`; a `::first-letter` has its own.
    const j = try enter(cascade, "div", "j", false);
    try expectComputed(j, "4");
    {
        const inner = try enter(cascade, "div", null, false);
        try expectComputed(inner, "normal");
        const letter = (try cascade.styleOver(.first_letter, 0, inner)).?;
        try expectComputed(letter, "2 drop");
        try testing.expectEqual(@as(u32, 2), letter.layout.initial_letter.sink);
        cascade.leave();
        const m = try enter(cascade, "span", "m", false);
        try expectComputed(m, "4");
        cascade.leave();
        const plain = try enter(cascade, "span", null, false);
        try expectComputed(plain, "normal");
        cascade.leave();
    }
    cascade.leave();
    cascade.leave();
}

test "initial-letter in a style attribute (1.42)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    try cascade.addSheet(system);
    _ = try enter(cascade, "html", null, true);
    const block = try sheet_module.parseDeclarations(test_memory, "initial-letter: raise 2.5; color: red");
    defer sheet_module.disposeDeclarations(block);
    const classes = [_][*:0]const u8{""};
    var e = css.Element{ .name = "div", .classes = &classes, .class_count = 0 };
    e.style = @ptrCast(block);
    const style = (try cascade.enter(&e)).?;
    try expectComputed(style, "2.5 raise");
    try testing.expectEqual(@as(u32, 1), style.layout.initial_letter.sink);
    cascade.leave();
    cascade.leave();
}
