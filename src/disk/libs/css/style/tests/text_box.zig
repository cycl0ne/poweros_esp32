// SPDX-License-Identifier: MIT
//! Host tests of CSS Inline 3's `text-box-trim`, `text-box-edge`, their
//! shorthand `text-box`, and `baseline-source` (1.41), as Chrome 159
//! reads, writes back, computes and inherits them: `text-box-edge` only
//! `auto`, `text`, or an over edge (`text`, `cap`, `ex`) with an under
//! one (`text`, `alphabetic`) - `text text` written `text` -; `text-box`
//! with an edge and no trim is `trim-both`; `text-box-edge` inherited,
//! `text-box-trim` and `baseline-source` not.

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
    \\html, div, span { display: block }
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

/// `text` read as `name`'s value and each longhand it sets written back
/// as a specified value, by spaces; null where it is not read.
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
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    for (out.items(), 0..) |declaration, i| {
        if (i > 0) try writer.writeAll(" / ");
        try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    }
    try testing.expectEqualStrings(want, writer.buffered());
}

/// A style's value of `name` written as getComputedStyle answers it.
fn expectComputed(style: *const css.Style, name: []const u8, expected: []const u8) !void {
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup(name).?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

test "text-box-edge at the end of css.Text, text-box-trim and baseline-source at the end of css.Layout's fields (1.41)" {
    try testing.expectEqual(@offsetOf(css.Text, "text_justify") + 1, @offsetOf(css.Text, "text_box_edge"));
    try testing.expectEqual(@as(usize, 3), @sizeOf(css.TextBoxEdge));
    try testing.expectEqual(@offsetOf(css.Layout, "webkit_box_ordinal_group") + 4, @offsetOf(css.Layout, "text_box_trim"));
    try testing.expectEqual(@offsetOf(css.Layout, "text_box_trim") + 1, @offsetOf(css.Layout, "baseline_source"));
    try testing.expectEqual(@as(u8, 0), @intFromEnum(css.TextBoxTrim.none));
    try testing.expectEqual(@as(u8, 0), @intFromEnum(css.BaselineSource.auto));
    const edge = css.TextBoxEdge{};
    try testing.expect(edge.auto);
}

test "text-box-trim and baseline-source read and written back as Chrome 159 does (1.41)" {
    try expectSpecified("text-box-trim", "none", "none");
    try expectSpecified("text-box-trim", "trim-start", "trim-start");
    try expectSpecified("text-box-trim", "trim-end", "trim-end");
    try expectSpecified("text-box-trim", "TRIM-BOTH", "trim-both");
    try expectSpecified("text-box-trim", "auto", null);
    try expectSpecified("text-box-trim", "start", null);
    try expectSpecified("text-box-trim", "trim-start trim-end", null);
    try expectSpecified("baseline-source", "auto", "auto");
    try expectSpecified("baseline-source", "first", "first");
    try expectSpecified("baseline-source", "LAST", "last");
    try expectSpecified("baseline-source", "none", null);
    try expectSpecified("baseline-source", "first last", null);
}

test "text-box-edge read as Chrome 159 reads it (1.41): auto, text, or an over edge with an under edge; text text is text" {
    try expectSpecified("text-box-edge", "auto", "auto");
    try expectSpecified("text-box-edge", "text", "text");
    try expectSpecified("text-box-edge", "text text", "text");
    try expectSpecified("text-box-edge", "TEXT  ALPHABETIC", "text alphabetic");
    try expectSpecified("text-box-edge", "cap text", "cap text");
    try expectSpecified("text-box-edge", "cap alphabetic", "cap alphabetic");
    try expectSpecified("text-box-edge", "ex text", "ex text");
    try expectSpecified("text-box-edge", "ex alphabetic", "ex alphabetic");
    // What Chrome 159 rejects, though CSS Inline 3 has some of it.
    for ([_][]const u8{
        "cap",             "ex",               "alphabetic", "ideographic", "ideographic-ink",
        "alphabetic text", "text cap",         "auto text",  "text auto",   "text ideographic",
        "cap ideographic", "none",             "normal",     "leading",     "text text text",
        "auto auto",       "ideographic text",
    }) |bad| try expectSpecified("text-box-edge", bad, null);
}

test "text-box split into its longhands as Chrome 159 splits it (1.41): an edge without a trim trims both ends" {
    try expectSpecified("text-box", "normal", "none / auto");
    try expectSpecified("text-box", "none", "none / auto");
    try expectSpecified("text-box", "none auto", "none / auto");
    try expectSpecified("text-box", "auto none", "none / auto");
    try expectSpecified("text-box", "trim-start", "trim-start / auto");
    try expectSpecified("text-box", "auto", "trim-both / auto");
    try expectSpecified("text-box", "text", "trim-both / text");
    try expectSpecified("text-box", "ex text", "trim-both / ex text");
    try expectSpecified("text-box", "cap alphabetic", "trim-both / cap alphabetic");
    try expectSpecified("text-box", "text alphabetic trim-start", "trim-start / text alphabetic");
    try expectSpecified("text-box", "none text", "none / text");
    try expectSpecified("text-box", "text text trim-end", "trim-end / text");
    try expectSpecified("text-box", "trim-both auto", "trim-both / auto");
    for ([_][]const u8{
        "cap",       "alphabetic", "trim-end alphabetic", "normal trim-both",    "normal normal",
        "none none", "auto auto",  "text normal",         "cap none alphabetic", "text trim-both text",
        "em",
    }) |bad| try expectSpecified("text-box", bad, null);
}

test "text-box-edge inherited, text-box-trim and baseline-source not, as Chrome 159 computes them (1.41)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { text-box-trim: trim-both; text-box-edge: cap alphabetic; baseline-source: last }
        \\.b { text-box: ex text }
        \\.c { text-box-edge: cap }
        \\.d { text-box: normal }
        \\.e { text-box-trim: inherit; baseline-source: inherit; text-box-edge: initial }
        \\.f { text-box-edge: text text; text-box: trim-start }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, "html", null, true);
    try expectComputed(root, "text-box-trim", "none");
    try expectComputed(root, "text-box-edge", "auto");
    try expectComputed(root, "baseline-source", "auto");
    {
        const a = try enter(cascade, "div", "a", false);
        try testing.expectEqual(css.TextBoxTrim.trim_both, a.layout.text_box_trim);
        try testing.expectEqual(css.BaselineSource.last, a.layout.baseline_source);
        try testing.expectEqual(css.TextBoxEdge{ .auto = false, .over = .cap, .under = .alphabetic }, a.text.text_box_edge);
        try expectComputed(a, "text-box-edge", "cap alphabetic");
        try expectComputed(a, "text-box-trim", "trim-both");
        try expectComputed(a, "baseline-source", "last");
        {
            // Not inherited: the trim and the source; the edge is, and a
            // value not read leaves it so.
            const c = try enter(cascade, "span", "c", false);
            try expectComputed(c, "text-box-trim", "none");
            try expectComputed(c, "baseline-source", "auto");
            try expectComputed(c, "text-box-edge", "cap alphabetic");
            cascade.leave();
            const e = try enter(cascade, "div", "e", false);
            try expectComputed(e, "text-box-trim", "trim-both");
            try expectComputed(e, "baseline-source", "last");
            try expectComputed(e, "text-box-edge", "auto");
            cascade.leave();
            const d = try enter(cascade, "div", "d", false);
            try expectComputed(d, "text-box-trim", "none");
            try expectComputed(d, "text-box-edge", "auto");
            cascade.leave();
        }
        cascade.leave();
    }
    {
        const b = try enter(cascade, "div", "b", false);
        try expectComputed(b, "text-box-trim", "trim-both");
        try expectComputed(b, "text-box-edge", "ex text");
        cascade.leave();
        // The shorthand after the longhand sets its edge back to auto.
        const f = try enter(cascade, "div", "f", false);
        try expectComputed(f, "text-box-trim", "trim-start");
        try expectComputed(f, "text-box-edge", "auto");
        cascade.leave();
    }
    cascade.leave();
}
