// SPDX-License-Identifier: MIT
//! Round r33's second review of counter styles (css.library 1.41), as
//! Chrome 159.0.8154.58 headless reads and writes them: `counter()` and
//! `counters()` of a counter named `none`, which Chrome reads, and their
//! styles written as Chrome writes them back; a page's rules answered
//! again once a sheet is added, a style answered before not kept;
//! `hebrew` and the Armenian styles by Blink's algorithms, and the
//! styles whose markers Chrome paints as shapes (`symbol_marker`).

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

/// `text` read as `name`'s value and written back as a specified value;
/// null: not read.
fn expectSpecified(name: []const u8, text: []const u8, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup(name).?;
    const read = try properties.parse(test_memory, &values, &store, property, values.all(), false, &out);
    const want = expected orelse {
        if (read) std.debug.print("{s}: {s} read\n", .{ name, text });
        return testing.expect(!read);
    };
    if (!read) std.debug.print("{s}: {s} not read\n", .{ name, text });
    try testing.expect(read);
    try testing.expectEqual(@as(usize, 1), out.len);
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    const declaration = out.items()[0];
    try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    try testing.expectEqualStrings(want, writer.buffered());
}

test "counter() and counters() of a counter named none read, their styles written as Chrome 159 writes them (1.41)" {
    // Chrome 159's `style.content` after each.
    try expectSpecified("content", "counter(none)", "counter(none)");
    try expectSpecified("content", "counters(none, \".\")", "counters(none, \".\")");
    try expectSpecified("content", "counter(none, none)", "counter(none, none)");
    try expectSpecified("content", "counter(auto)", "counter(auto)");
    try expectSpecified("content", "counter(c, NONE)", "counter(c, none)");
    try expectSpecified("content", "counter(c, Disc)", "counter(c, disc)");
    try expectSpecified("content", "counter(default)", null);
    try expectSpecified("content", "counter(initial)", null);
    try expectSpecified("content", "counter(c, default)", null);
    // `counter-reset: none` is still the keyword, a counter named none
    // no counter of its.
    try expectSpecified("counter-reset", "none 2", null);
}

test "a page's counter styles answered again once a sheet is added: the later rule of a name (1.41)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const first = try sheet_module.parse(test_memory, "@counter-style a { system: cyclic; symbols: A; } @counter-style b { system: extends a; }", .{ .origin = .author });
    defer sheet_module.dispose(first);
    try cascade.addSheet(first);
    const a = (try cascade.counterStyle("a")).?;
    try testing.expectEqualStrings("A", std.mem.span(a.symbols.?[0]));
    const b = (try cascade.counterStyle("b")).?;
    try testing.expectEqualStrings("A", std.mem.span(b.symbols.?[0]));
    const second = try sheet_module.parse(test_memory, "@counter-style a { system: cyclic; symbols: Z; }", .{ .origin = .author });
    defer sheet_module.dispose(second);
    try cascade.addSheet(second);
    // The sheets put in order again: the second sheet's rule, and the
    // style that extends it, from it.
    try testing.expectEqualStrings("Z", std.mem.span((try cascade.counterStyle("a")).?.symbols.?[0]));
    try testing.expectEqualStrings("Z", std.mem.span((try cascade.counterStyle("b")).?.symbols.?[0]));
    // A name nothing defines: null, decimal; decimal itself the
    // predefined style, which no page defines again.
    try testing.expect((try cascade.counterStyle("c")) == null);
    const decimal = (try cascade.counterStyle("decimal")).?;
    try testing.expectEqual(css.CounterSystem.numeric, decimal.system);
    try testing.expectEqual(@as(u32, 10), decimal.symbol_count);
}

test "hebrew and the Armenian styles by Blink's systems, symbol markers as Chrome 159 paints them, speak-as as written (1.41)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const sheet = try sheet_module.parse(test_memory,
        \\@counter-style xo { system: extends disclosure-open; prefix: "("; }
        \\@counter-style xo2 { system: extends xo; }
        \\@counter-style xc { system: extends disclosure-closed; speak-as: numbers; }
        \\@counter-style xd { system: extends disc; }
        \\@counter-style xs { system: extends square; }
        \\@counter-style own { system: cyclic; symbols: "\25B8"; }
        \\@counter-style ih { system: -internal-hebrew; symbols: a; }
        \\@counter-style xh { system: extends hebrew; range: auto; }
    , .{ .origin = .author });
    defer sheet_module.dispose(sheet);
    try cascade.addSheet(sheet);
    for ([_]struct { []const u8, css.CounterSystem }{
        .{ "hebrew", .hebrew },
        .{ "armenian", .upper_armenian },
        .{ "upper-armenian", .upper_armenian },
        .{ "lower-armenian", .lower_armenian },
        .{ "xh", .hebrew },
    }) |c| {
        const style = (try cascade.counterStyle(c[0])).?;
        try testing.expectEqual(c[1], style.system);
        try testing.expectEqual(@as(u32, 0), style.range_count);
        try testing.expectEqual(@as(u32, 0), style.additive_count);
    }
    // `-internal-` systems are the library's alone: a page's is `symbolic`.
    try testing.expectEqual(css.CounterSystem.symbolic, (try cascade.counterStyle("ih")).?.system);
    for ([_]struct { []const u8, bool }{
        .{ "disc", true },            .{ "circle", true },            .{ "square", true },
        .{ "disclosure-open", true }, .{ "disclosure-closed", true }, .{ "xo", true },
        .{ "xo2", true },             .{ "xc", true },                .{ "xd", false },
        .{ "xs", false },             .{ "own", false },              .{ "hebrew", false },
    }) |c| {
        const style = (try cascade.counterStyle(c[0])).?;
        if (style.symbol_marker != c[1]) std.debug.print("{s}: symbol_marker {}\n", .{ c[0], style.symbol_marker });
        try testing.expectEqual(c[1], style.symbol_marker);
    }
    try testing.expectEqual(css.SpeakAs.auto, (try cascade.counterStyle("disc")).?.speak_as);
    try testing.expectEqual(css.SpeakAs.auto, (try cascade.counterStyle("xo")).?.speak_as);
    try testing.expectEqual(css.SpeakAs.numbers, (try cascade.counterStyle("xc")).?.speak_as);
    // A symbols() function is never one.
    try testing.expect(!(try cascade.counterStyle("symbols(cyclic \"\\2022\")")).?.symbol_marker);
}
