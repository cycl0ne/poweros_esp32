// SPDX-License-Identifier: MIT
//! The `css` module against css-parsing-tests (CC0), which
//! `scripts/fetch-css-tests.sh` fetches into toolchain/css-parsing-tests;
//! the tests are skipped where it is not there.
//!
//! Each file of the suite pairs inputs with what a parser makes of them,
//! written as JSON (its README says how). What the module makes is
//! written the same way, and the two are compared as text, both written
//! by the same hand: numbers alike, strings escaped alike.
//!
//! The suite was written to the 2021 draft of CSS Syntax 3. Where the
//! standard has changed since, its answer is read as the standard has
//! it now:
//!
//! - The match tokens of the first drafts (`~=`, `|=`, `^=`, `$=`, `*=`,
//!   `||`) are no tokens any more. Two delims written right one after
//!   the other are written as the one token the suite expects, which is
//!   how a selector reads them.
//! - A declaration's value keeps the white space at its ends in the
//!   suite; the standard leaves it off. It is left off the suite's
//!   answer before comparing.
//! - After an error, the 2021 draft's list of declarations dropped all
//!   up to the next `;`; a block's contents now read a rule there, and
//!   what follows it. The one case of declaration_list.json that shows
//!   it is left out (`declaration_list_skips`); blocks_contents.json has
//!   the same input with today's answer.
//! - stylesheet_bytes.json's cases in ISO-8859-2 and ISO-8859-5 wait for
//!   the Encoding Standard's single-byte encodings, which come with the
//!   html module (the plan's row 3): 11 cases.
//!
//! - The colour files keep lab()'s and lch()'s lightness outside 0 to
//!   100 (oklab()'s and oklch()'s outside 0 to 1) and lch()'s chroma
//!   below 0; CSS Color 4 clamps both when it reads a colour, and WPT's
//!   parsing tests expect that. The suite's answer is clamped likewise
//!   before comparing.
//! - `hsl()` and `hwb()` with a `none` in them are sRGB in the suite;
//!   CSS Color 4 keeps them as they are now, and WPT expects that. The
//!   module's colour is made sRGB before it is written.
//! - In `light-dark(white, black)` the suite writes the two keywords as
//!   `color(srgb ...)`, where CSS writes them `rgb()` as it does
//!   everywhere else: that case is left out (`colour_skips`).
//!
//! The suite marks a string or URL the text ended in with an error after
//! it (`eof-in-string`, `eof-in-url`): the token's `unclosed` flag is
//! written so. A colour is written as the suite's generator writes one:
//! a legacy colour as `rgb()` or `rgba()` from 0 to 255, the others as
//! their function or `color()`, each number rounded to six places; and
//! `light-dark()` as its two colours, light and dark.

const std = @import("std");
const test_options = @import("test_options");
const memory_zig = @import("../memory.zig");
const input = @import("../input.zig");
const syntax = @import("../syntax.zig");
const anb = @import("../anb.zig");
const colour_module = @import("../colour.zig");

const testing = std.testing;
const gpa = testing.allocator;
const memory = memory_zig.test_memory;
const List = memory_zig.List;
const Json = std.json.Value;

test "component_value_list.json" {
    try runFile("component_value_list.json", componentValueList, &.{}, 0);
}

test "one_component_value.json" {
    try runFile("one_component_value.json", oneComponentValue, &.{}, 0);
}

test "one_declaration.json" {
    try runFile("one_declaration.json", oneDeclaration, &.{}, 0);
}

test "one_rule.json" {
    try runFile("one_rule.json", oneRule, &.{}, 0);
}

test "rule_list.json" {
    try runFile("rule_list.json", ruleList, &.{}, 0);
}

test "stylesheet.json" {
    try runFile("stylesheet.json", stylesheet, &.{}, 0);
}

test "blocks_contents.json" {
    try runFile("blocks_contents.json", blockContents, &.{}, 0);
}

/// The input whose answer is the 2021 draft's list of declarations.
const declaration_list_skips = [_][]const u8{"@ media screen { div{;}} a:b;; @media print{div{"};

test "declaration_list.json" {
    try runFile("declaration_list.json", blockContents, &declaration_list_skips, declaration_list_skips.len);
}

test "stylesheet_bytes.json" {
    try runFile("stylesheet_bytes.json", stylesheetBytes, &.{}, 11);
}

test "An+B.json" {
    try runFile("An+B.json", anPlusB, &.{}, 0);
}

/// The case whose answer writes keywords as `color(srgb ...)`.
const colour_skips = [_][]const u8{"light-dark(white, black)"};

test "color_keywords_3.json" {
    try runFile("color_keywords_3.json", colourCase, &.{}, 0);
}

test "color_keywords_4.json" {
    try runFile("color_keywords_4.json", colourCase, &.{}, 0);
}

test "color_hexadecimal_3.json" {
    try runFile("color_hexadecimal_3.json", colourCase, &.{}, 0);
}

test "color_hexadecimal_4.json" {
    try runFile("color_hexadecimal_4.json", colourCase, &.{}, 0);
}

test "color_hsl_3.json" {
    try runFile("color_hsl_3.json", colourCase, &.{}, 0);
}

test "color_hsl_4.json" {
    try runFile("color_hsl_4.json", colourCase, &.{}, 0);
}

test "color_hwb_4.json" {
    try runFile("color_hwb_4.json", colourCase, &.{}, 0);
}

test "color_lab_4.json" {
    try runFile("color_lab_4.json", colourCase, &.{}, 0);
}

test "color_lch_4.json" {
    try runFile("color_lch_4.json", colourCase, &.{}, 0);
}

test "color_oklab_4.json" {
    try runFile("color_oklab_4.json", colourCase, &.{}, 0);
}

test "color_oklch_4.json" {
    try runFile("color_oklch_4.json", colourCase, &.{}, 0);
}

test "color_function_4.json" {
    try runFile("color_function_4.json", colourCase, &.{}, 0);
}

test "color_functions_5.json" {
    try runFile("color_functions_5.json", colourCase, &colour_5_skips, colour_5_skips.len);
}

/// CSS Color 5's `device-cmyk()` and `color()` of an `@color-profile`'s
/// space, which Chrome 159 reads not (1.44).
const colour_5_skips = colour_skips ++ [_][]const u8{
    "device-cmyk(0 81% 81% 30%)",        "device-cmyk(0, 0.81, 0.81, 0.3)",                                "device-cmyk(0 81% 81% 30% / 50%)",
    "device-cmyk(0 81% 81% 30% / 200%)", "device-cmyk(0 81% 81% 30% / -200%)",                             "device-cmyk(0 81% 81% 130%)",
    "device-cmyk(0 81% 81% -30%)",       "color(--valid 0 0 0 0)",                                         "color(--valid 10% 10% 10% 0)",
    "color(--valid 0 0 0 0 / 50%)",      "color(--valid 0 0 0 0 / 0.5)",                                   "color(--valid 0 0 0 0 / 150%)",
    "color(--valid 0 0 0 0 / -150%)",    "light-dark(device-cmyk(0 81% 81% 30%), color(--valid 0 0 0 0))",
};

/// Reads one case's input and writes what the module makes of it; false
/// for a case it leaves out.
const Case = fn (out: *Writer, case: Json, expected: Json) anyerror!bool;

/// Every case of a file of the suite: each answer the expected one,
/// except those left out - by their input, or by the case - and as many
/// of them as `skips` says.
fn runFile(name: []const u8, comptime case: Case, skip_inputs: []const []const u8, skips: usize) !void {
    if (test_options.css_tests_dir.len == 0) return error.SkipZigTest;
    var path_buffer: [1024]u8 = undefined;
    const path = try std.fmt.bufPrint(&path_buffer, "{s}/{s}", .{ test_options.css_tests_dir, name });
    const bytes = std.Io.Dir.cwd().readFileAlloc(testing.io, path, gpa, .limited(16 << 20)) catch |err| switch (err) {
        error.FileNotFound => return error.SkipZigTest,
        else => return err,
    };
    defer gpa.free(bytes);
    const parsed = try std.json.parseFromSlice(Json, gpa, bytes, .{ .allocate = .alloc_always });
    defer parsed.deinit();
    const cases = parsed.value.array.items;
    var failed: usize = 0;
    var skipped: usize = 0;
    var index: usize = 0;
    while (index + 1 < cases.len) : (index += 2) {
        if (cases[index] == .string and isOneOf(cases[index].string, skip_inputs)) {
            skipped += 1;
            continue;
        }
        var got = Writer{};
        defer got.deinit();
        if (!try case(&got, cases[index], cases[index + 1])) {
            skipped += 1;
            continue;
        }
        var expected = Writer{};
        defer expected.deinit();
        try expected.json(cases[index + 1]);
        if (std.mem.eql(u8, expected.out.items, got.out.items)) continue;
        failed += 1;
        var shown = Writer{};
        defer shown.deinit();
        try shown.json(cases[index]);
        std.debug.print("{s}: {s}\n  expected {s}\n  got      {s}\n", .{ name, shown.out.items, expected.out.items, got.out.items });
    }
    try testing.expectEqual(@as(usize, 0), failed);
    try testing.expectEqual(skips, skipped);
}

fn isOneOf(text: []const u8, list: []const []const u8) bool {
    for (list) |one| {
        if (std.mem.eql(u8, text, one)) return true;
    }
    return false;
}

/// A case's input read: preprocessed as a text, and its component values.
const Read = struct {
    text: []u8,
    values: syntax.Values,

    fn of(case: Json, options: syntax.Options) !Read {
        const text = try input.fromText(memory, case.string);
        errdefer memory.free(u8, text);
        return .{ .text = text, .values = try syntax.read(memory, text, options) };
    }

    fn deinit(read: *Read) void {
        read.values.deinit(memory);
        memory.free(u8, read.text);
    }
};

fn componentValueList(out: *Writer, case: Json, expected: Json) !bool {
    _ = expected;
    var read = try Read.of(case, .{ .unicode_ranges = true });
    defer read.deinit();
    try out.valueList(&read.values, read.values.all());
    return true;
}

fn oneComponentValue(out: *Writer, case: Json, expected: Json) !bool {
    _ = expected;
    var read = try Read.of(case, .{});
    defer read.deinit();
    switch (syntax.oneValue(&read.values, read.values.all())) {
        .index => |index| try out.oneValue(&read.values, index),
        .failure => |failure| try out.failure(failure),
    }
    return true;
}

fn oneDeclaration(out: *Writer, case: Json, expected: Json) !bool {
    _ = expected;
    var read = try Read.of(case, .{});
    defer read.deinit();
    switch (syntax.oneDeclaration(&read.values, read.values.all())) {
        .item => |item| try out.oneItem(&read.values, item),
        .failure => |failure| try out.failure(failure),
    }
    return true;
}

fn oneRule(out: *Writer, case: Json, expected: Json) !bool {
    _ = expected;
    var read = try Read.of(case, .{});
    defer read.deinit();
    switch (syntax.oneRule(&read.values, read.values.all())) {
        .item => |item| try out.oneItem(&read.values, item),
        .failure => |failure| try out.failure(failure),
    }
    return true;
}

fn writeRules(out: *Writer, values: *const syntax.Values, top_level: bool) !void {
    var items: List(syntax.Item) = .{};
    defer items.deinit(memory);
    try syntax.rules(memory, values, values.all(), top_level, &items);
    try out.itemList(values, items.items());
}

fn ruleList(out: *Writer, case: Json, expected: Json) !bool {
    _ = expected;
    var read = try Read.of(case, .{});
    defer read.deinit();
    try writeRules(out, &read.values, false);
    return true;
}

fn stylesheet(out: *Writer, case: Json, expected: Json) !bool {
    _ = expected;
    var read = try Read.of(case, .{});
    defer read.deinit();
    try writeRules(out, &read.values, true);
    return true;
}

fn blockContents(out: *Writer, case: Json, expected: Json) !bool {
    _ = expected;
    var read = try Read.of(case, .{});
    defer read.deinit();
    var items: List(syntax.Item) = .{};
    defer items.deinit(memory);
    try syntax.blockContents(memory, &read.values, read.values.all(), &items);
    try out.itemList(&read.values, items.items());
    return true;
}

/// The input is the sheet's bytes - characters U+0000 to U+00FF for
/// them - and the labels the protocol and the document gave; the answer
/// the rules and the encoding's name.
fn stylesheetBytes(out: *Writer, case: Json, expected: Json) !bool {
    const encoding = expected.array.items[1].string;
    if (input.encodingOf(encoding) == null) return false;
    const fields = case.object;
    const characters = fields.get("css_bytes").?.string;
    const bytes = try gpa.alloc(u8, characters.len);
    defer gpa.free(bytes);
    var length: usize = 0;
    var at: usize = 0;
    while (at < characters.len) : (length += 1) {
        const c = characters[at];
        if (c < 0x80) {
            bytes[length] = c;
            at += 1;
        } else {
            bytes[length] = (c & 0x1F) << 6 | (characters[at + 1] & 0x3F);
            at += 2;
        }
    }
    const decoded = try input.decode(memory, bytes[0..length], .{
        .protocol = label(fields.get("protocol_encoding")),
        .environment = label(fields.get("environment_encoding")),
    });
    defer memory.free(u8, decoded.text);
    var values = try syntax.read(memory, decoded.text, .{});
    defer values.deinit(memory);
    try out.raw("[");
    try writeRules(out, &values, true);
    try out.raw(",");
    try out.string(decoded.encoding.name());
    try out.raw("]");
    return true;
}

fn label(field: ?Json) ?[]const u8 {
    const value = field orelse return null;
    return if (value == .string) value.string else null;
}

fn anPlusB(out: *Writer, case: Json, expected: Json) !bool {
    _ = expected;
    var read = try Read.of(case, .{});
    defer read.deinit();
    if (anb.parse(&read.values, read.values.all())) |result| {
        try out.out.print(gpa, "[{d},{d}]", .{ result.a, result.b });
    } else try out.raw("null");
    return true;
}

/// A colour, alone in its text; `light-dark()` as its two colours.
fn colourCase(out: *Writer, case: Json, expected: Json) !bool {
    _ = expected;
    var read = try Read.of(case, .{});
    defer read.deinit();
    const index = switch (syntax.oneValue(&read.values, read.values.all())) {
        .index => |index| index,
        .failure => {
            try out.raw("null");
            return true;
        },
    };
    const parsed = try colour_module.parse(memory, &read.values, index, null) orelse {
        const first = read.values.items()[index];
        const pair = first.kind == .function and std.ascii.eqlIgnoreCase(read.values.string(first.value), "light-dark");
        try out.raw(if (pair) "[null,null]" else "null");
        return true;
    };
    switch (parsed) {
        .colour => |one| try out.colour(&read.values, one),
        .later => {
            const light = (try colour_module.parse(memory, &read.values, index, &.{})).?.colour;
            const dark = (try colour_module.parse(memory, &read.values, index, &.{ .dark = true })).?.colour;
            try out.raw("[");
            try out.colour(&read.values, light);
            try out.raw(",");
            try out.colour(&read.values, dark);
            try out.raw("]");
        },
    }
    return true;
}

/// A number as the suite's generator writes one: rounded to six places,
/// a whole number without a point.
fn writeRounded(text: *std.ArrayList(u8), value: f64) !void {
    const rounded = @round((value + 0.0000001) * 1e6) / 1e6;
    if (rounded == @trunc(rounded)) {
        try text.print(gpa, "{d}", .{@as(i64, @intFromFloat(rounded))});
    } else try text.print(gpa, "{d}", .{rounded});
}

/// JSON as the suite writes it, the same for both sides of a compare.
const Writer = struct {
    out: std.ArrayList(u8) = .empty,

    fn deinit(writer: *Writer) void {
        writer.out.deinit(gpa);
    }

    fn raw(writer: *Writer, text: []const u8) !void {
        try writer.out.appendSlice(gpa, text);
    }

    fn string(writer: *Writer, text: []const u8) !void {
        try writer.raw("\"");
        for (text) |c| switch (c) {
            '"' => try writer.raw("\\\""),
            '\\' => try writer.raw("\\\\"),
            0...0x1F, 0x7F => try writer.out.print(gpa, "\\u{x:0>4}", .{c}),
            else => try writer.out.append(gpa, c),
        };
        try writer.raw("\"");
    }

    fn number(writer: *Writer, n: f64) !void {
        if (n == @trunc(n) and @abs(n) < 1e15) {
            try writer.out.print(gpa, "{d}", .{@as(i64, @intFromFloat(n))});
        } else try writer.out.print(gpa, "{e}", .{n});
    }

    /// The suite's own JSON, a declaration's value without white space
    /// at its ends.
    fn json(writer: *Writer, node: Json) !void {
        switch (node) {
            .null => try writer.raw("null"),
            .bool => |b| try writer.raw(if (b) "true" else "false"),
            .integer => |i| try writer.number(@floatFromInt(i)),
            .float => |f| try writer.number(f),
            .number_string => |s| try writer.number(try std.fmt.parseFloat(f64, s)),
            .string => |s| try writer.clampedColour(s),
            .array => |array| {
                const list = array.items;
                const declaration = list.len == 4 and list[0] == .string and
                    std.mem.eql(u8, list[0].string, "declaration") and list[2] == .array;
                try writer.raw("[");
                for (list, 0..) |item_value, index| {
                    if (index > 0) try writer.raw(",");
                    if (declaration and index == 2) {
                        var trimmed = item_value.array.items;
                        while (trimmed.len > 0 and isSpace(trimmed[0])) trimmed = trimmed[1..];
                        while (trimmed.len > 0 and isSpace(trimmed[trimmed.len - 1])) trimmed = trimmed[0 .. trimmed.len - 1];
                        try writer.raw("[");
                        for (trimmed, 0..) |one, at| {
                            if (at > 0) try writer.raw(",");
                            try writer.json(one);
                        }
                        try writer.raw("]");
                    } else try writer.json(item_value);
                }
                try writer.raw("]");
            },
            .object => |object| {
                try writer.raw("{");
                var first = true;
                var entries = object.iterator();
                while (entries.next()) |entry| {
                    if (!first) try writer.raw(",");
                    first = false;
                    try writer.string(entry.key_ptr.*);
                    try writer.raw(":");
                    try writer.json(entry.value_ptr.*);
                }
                try writer.raw("}");
            },
        }
    }

    /// A colour as the suite writes it.
    fn colour(writer: *Writer, values: *const syntax.Values, given: colour_module.Colour) !void {
        var text: std.ArrayList(u8) = .empty;
        defer text.deinit(gpa);
        // `hsl()` and `hwb()` with a `none`, which CSS Color 4 now keeps
        // as they are, the suite makes sRGB, the `none`s 0.
        var one = given;
        if (one.space == .hsl or one.space == .hwb) {
            for (0..3) |i| if (one.none & (@as(u8, 1) << @intCast(i)) != 0) {
                one.c[i] = 0;
            };
            const rgb = if (one.space == .hsl) colour_module.hslToRgb(one.c[0], one.c[1], one.c[2]) else colour_module.hwbToRgb(one.c[0], one.c[1], one.c[2]);
            one.c = .{ rgb[0], rgb[1], rgb[2], 0 };
            one.space = .srgb;
            one.none &= colour_module.Colour.alpha_none;
            one.legacy = true;
        }
        const has_alpha = one.alpha != 1 or one.none & colour_module.Colour.alpha_none != 0;
        if (one.legacy) {
            try text.appendSlice(gpa, if (has_alpha) "rgba(" else "rgb(");
            for (0..3) |i| {
                try writeRounded(&text, one.c[i] * 255);
                try text.appendSlice(gpa, ", ");
            }
            if (has_alpha) try writeRounded(&text, one.alpha);
            text.items.len -= if (has_alpha) 0 else 2;
            try text.appendSlice(gpa, ")");
            return writer.string(text.items);
        }
        switch (one.space) {
            .lab, .lch, .oklab, .oklch => {
                try text.appendSlice(gpa, one.space.name());
                try text.appendSlice(gpa, "(");
            },
            .custom => {
                try text.appendSlice(gpa, "color(");
                try text.appendSlice(gpa, values.string(one.profile));
                try text.appendSlice(gpa, " ");
            },
            else => {
                try text.appendSlice(gpa, "color(");
                try text.appendSlice(gpa, one.space.name());
                try text.appendSlice(gpa, " ");
            },
        }
        for (0..one.components()) |i| {
            if (i > 0) try text.appendSlice(gpa, " ");
            if (one.none & (@as(u8, 1) << @intCast(i)) != 0) try text.appendSlice(gpa, "none") else try writeRounded(&text, one.c[i]);
        }
        if (has_alpha) {
            try text.appendSlice(gpa, " / ");
            if (one.none & colour_module.Colour.alpha_none != 0) try text.appendSlice(gpa, "none") else try writeRounded(&text, one.alpha);
        }
        try text.appendSlice(gpa, ")");
        try writer.string(text.items);
    }

    /// The suite's `lab()`, `lch()`, `oklab()` or `oklch()` with its
    /// lightness and chroma clamped as CSS Color 4 clamps them; anything
    /// else as it is.
    fn clampedColour(writer: *Writer, text: []const u8) !void {
        const open = std.mem.indexOfScalar(u8, text, '(') orelse return writer.string(text);
        const name = text[0..open];
        const ok = std.mem.eql(u8, name, "oklab") or std.mem.eql(u8, name, "oklch");
        const polar = std.mem.eql(u8, name, "lch") or std.mem.eql(u8, name, "oklch");
        if (!ok and !polar and !std.mem.eql(u8, name, "lab")) return writer.string(text);
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(gpa);
        try out.appendSlice(gpa, text[0 .. open + 1]);
        var parts = std.mem.tokenizeScalar(u8, text[open + 1 .. text.len - 1], ' ');
        var index: usize = 0;
        while (parts.next()) |part| : (index += 1) {
            if (index > 0) try out.appendSlice(gpa, " ");
            const given = std.fmt.parseFloat(f64, part) catch {
                try out.appendSlice(gpa, part);
                continue;
            };
            const clamped = switch (index) {
                0 => std.math.clamp(given, 0, @as(f64, if (ok) 1 else 100)),
                1 => if (polar) @max(given, 0) else given,
                else => given,
            };
            try writeRounded(&out, clamped);
        }
        try out.appendSlice(gpa, ")");
        try writer.string(out.items);
    }

    fn isSpace(node: Json) bool {
        return node == .string and std.mem.eql(u8, node.string, " ");
    }

    fn failure(writer: *Writer, why: syntax.Failure) !void {
        try writer.raw(switch (why) {
            .empty => "[\"error\",\"empty\"]",
            .invalid => "[\"error\",\"invalid\"]",
            .extra_input => "[\"error\",\"extra-input\"]",
        });
    }

    fn itemList(writer: *Writer, source: *const syntax.Values, list: []const syntax.Item) !void {
        try writer.raw("[");
        for (list, 0..) |one, index| {
            if (index > 0) try writer.raw(",");
            try writer.oneItem(source, one);
        }
        try writer.raw("]");
    }

    fn oneItem(writer: *Writer, source: *const syntax.Values, one: syntax.Item) !void {
        switch (one.kind) {
            .at_rule => {
                try writer.raw("[\"at-rule\",");
                try writer.string(source.string(one.name));
                try writer.raw(",");
                try writer.valueList(source, one.prelude);
                try writer.raw(",");
                if (one.block) |block| try writer.valueList(source, syntax.inside(source, block)) else try writer.raw("null");
                try writer.raw("]");
            },
            .qualified_rule => {
                try writer.raw("[\"qualified rule\",");
                try writer.valueList(source, one.prelude);
                try writer.raw(",");
                try writer.valueList(source, syntax.inside(source, one.block.?));
                try writer.raw("]");
            },
            .declaration => {
                try writer.raw("[\"declaration\",");
                try writer.string(source.string(one.name));
                try writer.raw(",");
                try writer.valueList(source, one.prelude);
                try writer.raw(if (one.important) ",true]" else ",false]");
            },
            .invalid => try writer.raw("[\"error\",\"invalid\"]"),
        }
    }

    fn valueList(writer: *Writer, list: *const syntax.Values, range: syntax.Range) anyerror!void {
        try writer.raw("[");
        var first = true;
        try writer.inner(list, range, &first);
        try writer.raw("]");
    }

    /// The values of a range as items of a list, a comma before each
    /// but the first.
    fn inner(writer: *Writer, list: *const syntax.Values, range: syntax.Range, first: *bool) anyerror!void {
        var cursor = syntax.Cursor.of(list, range);
        while (!cursor.done()) {
            const index = cursor.at;
            const one = cursor.value();
            cursor.skip();
            if (!first.*) try writer.raw(",");
            first.* = false;
            if (one.kind == .delim and !cursor.done()) {
                const next = cursor.value();
                const c = list.text[one.from];
                if (next.kind == .delim and next.from == one.to) {
                    const n = list.text[next.from];
                    if ((n == '=' and std.mem.indexOfScalar(u8, "~|^$*", c) != null) or (c == '|' and n == '|')) {
                        try writer.string(&.{ c, n });
                        cursor.skip();
                        continue;
                    }
                }
            }
            try writer.oneValue(list, index);
            if (one.flags.unclosed and (one.kind == .string or one.kind == .url)) {
                try writer.raw(if (one.kind == .string) ",[\"error\",\"eof-in-string\"]" else ",[\"error\",\"eof-in-url\"]");
            }
        }
    }

    fn oneValue(writer: *Writer, list: *const syntax.Values, index: u32) anyerror!void {
        const one = list.items()[index];
        switch (one.kind) {
            .ident => try writer.pair("ident", list.string(one.value)),
            .at_keyword => try writer.pair("at-keyword", list.string(one.value)),
            .string => try writer.pair("string", list.string(one.value)),
            .url => try writer.pair("url", list.string(one.value)),
            .hash => {
                try writer.raw("[\"hash\",");
                try writer.string(list.string(one.value));
                try writer.raw(if (one.flags.id) ",\"id\"]" else ",\"unrestricted\"]");
            },
            .bad_string => try writer.raw("[\"error\",\"bad-string\"]"),
            .bad_url => try writer.raw("[\"error\",\"bad-url\"]"),
            .delim => try writer.string(list.string(one.value)),
            .number, .percentage, .dimension => {
                try writer.raw(switch (one.kind) {
                    .number => "[\"number\",",
                    .percentage => "[\"percentage\",",
                    else => "[\"dimension\",",
                });
                try writer.string(list.text[one.from..][0..one.repr]);
                try writer.raw(",");
                try writer.number(one.number);
                try writer.raw(if (one.flags.integer) ",\"integer\"" else ",\"number\"");
                if (one.kind == .dimension) {
                    try writer.raw(",");
                    try writer.string(list.string(one.value));
                }
                try writer.raw("]");
            },
            .unicode_range => try writer.out.print(gpa, "[\"unicode-range\",{d},{d}]", .{ @as(u32, @intFromFloat(one.number)), one.repr }),
            .whitespace => try writer.raw("\" \""),
            .cdo => try writer.raw("\"<!--\""),
            .cdc => try writer.raw("\"-->\""),
            .colon => try writer.raw("\":\""),
            .semicolon => try writer.raw("\";\""),
            .comma => try writer.raw("\",\""),
            .close_square => try writer.raw("[\"error\",\"]\"]"),
            .close_paren => try writer.raw("[\"error\",\")\"]"),
            .close_curly => try writer.raw("[\"error\",\"}\"]"),
            .function, .open_square, .open_paren, .open_curly => {
                var first = false;
                switch (one.kind) {
                    .function => {
                        try writer.raw("[\"function\",");
                        try writer.string(list.string(one.value));
                    },
                    .open_square => try writer.raw("[\"[]\""),
                    .open_paren => try writer.raw("[\"()\""),
                    else => try writer.raw("[\"{}\""),
                }
                try writer.inner(list, syntax.inside(list, index), &first);
                try writer.raw("]");
            },
            .eof => unreachable,
        }
    }

    fn pair(writer: *Writer, kind: []const u8, text: []const u8) !void {
        try writer.raw("[\"");
        try writer.raw(kind);
        try writer.raw("\",");
        try writer.string(text);
        try writer.raw("]");
    }
};
