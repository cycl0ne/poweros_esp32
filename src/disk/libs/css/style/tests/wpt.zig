// SPDX-License-Identifier: MIT
//! The `css` module against web-platform-tests (3-clause BSD), which
//! `scripts/fetch-wpt.sh` fetches into toolchain/wpt; skipped where it
//! is not there.
//!
//! WPT's parsing tests are scripts, but most of each is data: a call of
//! one of the helpers of css/support - `test_valid_value("color",
//! "#FFF", "rgb(255, 255, 255)")` - with strings and lists of strings
//! for arguments, or a loop that calls one with the rows of a table
//! written out above it. Those are read here without running anything;
//! a call whose arguments are worked out by the script is counted and
//! passed over.
//!
//! A valid value must be read, and written back as the test expects:
//! a longhand's specified value as `serialize.zig` writes it, compared
//! with the text expected (within the test's margin for the colour
//! helpers); a shorthand's as the longhands it sets, compared with the
//! longhands the expected text sets. An invalid value must not be read.
//!
//! A valid selector must be read, written back as `selectorText` is
//! expected to be, the same again when that is read, and read by
//! `@supports selector()` too - unforgiving - unless the test says it
//! is valid only forgivingly. An invalid selector must not be read.

const std = @import("std");
const test_options = @import("test_options");
const memory_zig = @import("../memory.zig");
const input = @import("../input.zig");
const syntax = @import("../syntax.zig");
const grammar = @import("../grammar.zig");
const properties = @import("../properties.zig");
const serialize = @import("../serialize.zig");
const selectors = @import("../selectors.zig");
const css = @import("sdk").css;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const computed_text = @import("computed_text.zig");

const testing = std.testing;
const gpa = testing.allocator;
const memory = memory_zig.test_memory;
const List = memory_zig.List;

// --- JavaScript read as data ------------------------------------------------------

const Arg = union(enum) {
    string: []const u8,
    list: []const Arg,
    /// A number, as written.
    number: []const u8,
    boolean: bool,
    /// `{ name: literal, ... }`.
    object: []const Field,
    /// `[ ... ].join(separator)`.
    joined: struct { items: []const Arg, separator: []const u8 },
    /// `length_ref(value)` of registered-property-computation.html: the
    /// length as the page's engine computes it (`min-height` on `#ref`).
    length_ref: []const u8,
    absent,

    const Field = struct { name: []const u8, value: Arg };

    fn field(arg: Arg, name: []const u8) ?Arg {
        if (arg != .object) return null;
        for (arg.object) |f| if (std.mem.eql(u8, f.name, name)) return f.value;
        return null;
    }
};

const Helper = enum {
    valid,
    invalid,
    computed,
    fuzzy_valid,
    fuzzy_valid_property,
    fuzzy_computed,
    fuzzy_computed_property,
    valid_selector,
    invalid_selector,
    forgiving_selector,
    math_used,
    math_computed,
    math_specified,
    // The helpers of pages that define their own (`page_helpers`).
    registered_computed,
    initial_value,
    substituted_value,
    frame_computed,
};

const helper_names = std.StaticStringMap(Helper).initComptime(.{
    .{ "test_valid_value", .valid },
    .{ "test_invalid_value", .invalid },
    .{ "test_computed_value", .computed },
    .{ "fuzzy_test_valid_color", .fuzzy_valid },
    .{ "fuzzy_test_valid_color_property", .fuzzy_valid_property },
    .{ "fuzzy_test_computed_color", .fuzzy_computed },
    .{ "fuzzy_test_computed_color_property", .fuzzy_computed_property },
    .{ "test_valid_selector", .valid_selector },
    .{ "test_invalid_selector", .invalid_selector },
    .{ "test_valid_forgiving_selector", .forgiving_selector },
    .{ "test_math_used", .math_used },
    .{ "test_math_computed", .math_computed },
    .{ "test_math_specified", .math_specified },
});

const Call = struct {
    helper: Helper,
    args: []const Arg,
    file: []const u8,
    /// The page of the file the call is in.
    markup: ?*const Markup = null,
    /// The same page with `#ref` its target, for `length_ref()`.
    ref: ?*const Markup = null,
    /// The frame a page's own helper styles its values in.
    frame: ?*const Frame = null,
};

/// The `<iframe>` a page's helper writes its markup into.
const Frame = struct {
    /// Its size, the viewport of the page in it.
    size: [2]f64,
    /// The markup, `${value}` where the value goes.
    template: []const u8,
};

/// The pages whose script defines a helper of its own, under the name
/// of css/support's or another: each call of it read as that page's
/// code does it.
///
/// - `registered_computed`: registered-property-computation.html's
///   `test_computed_value(syntax, value, expected)` registers a property
///   of that syntax (`CSS.registerProperty`, not inherited, utils.js's
///   `any_initial_value` its initial value), sets it on
///   `#divWithFontSizeSet` by a sheet and reads its computed value; an
///   expected `length_ref(v)` is what `min-height: v` computes to on
///   `#ref`.
/// - `initial_value`: registered-property-initial.html's
///   `test_initial_value(registration, expected)`, the registered
///   property's value on `#target` when nothing sets it.
/// - `substituted_value`: its `test_substituted_value(registration,
///   property, expected)`, `property: var(...)` of it on `#target`.
/// - `frame_computed`: the viewport units' pages' `test_computed_value(
///   value, expected)`: the markup the helper writes into an `<iframe>`
///   of the page's size, `${value}` put in, its `div`'s property read.
const page_helpers = [_]PageHelper{
    .{ .file = "css/css-properties-values-api/registered-property-computation.html", .name = "test_computed_value", .helper = .registered_computed },
    .{ .file = "css/css-properties-values-api/registered-property-initial.html", .name = "test_initial_value", .helper = .initial_value },
    .{ .file = "css/css-properties-values-api/registered-property-initial.html", .name = "test_substituted_value", .helper = .substituted_value },
    // `iframe { width: 200px; height: 100px; }` in the page's sheet.
    .{ .file = "css/css-values/viewport-units-compute.html", .name = "test_computed_value", .helper = .frame_computed, .frame = .{ 200, 100 } },
    .{ .file = "css/css-values/viewport-units-scrollbars-compute.html", .name = "test_computed_value", .helper = .frame_computed, .frame = .{ 200, 100 } },
    // `<iframe width=640 height=480>`.
    .{ .file = "css/css-values/viewport-units-extreme-scale.html", .name = "test_computed_value", .helper = .frame_computed, .frame = .{ 640, 480 } },
};

const PageHelper = struct {
    file: []const u8,
    /// The helper's name in the page's script.
    name: []const u8,
    helper: Helper,
    /// For `frame_computed`: the frame's size, as the page gives it.
    frame: [2]f64 = .{ 0, 0 },
};

/// The name a registered property is given: utils.js's first.
const registered_name = "--prop-1";

/// A script's text read as JavaScript literals, as far as it is them.
const Reader = struct {
    text: []const u8,
    at: usize = 0,
    arena: std.mem.Allocator,

    fn space(r: *Reader) void {
        while (r.at < r.text.len) {
            const c = r.text[r.at];
            if (c == ' ' or c == '\n' or c == '\t' or c == '\r') {
                r.at += 1;
            } else if (std.mem.startsWith(u8, r.text[r.at..], "//")) {
                while (r.at < r.text.len and r.text[r.at] != '\n') r.at += 1;
            } else if (std.mem.startsWith(u8, r.text[r.at..], "/*")) {
                const end = std.mem.indexOfPos(u8, r.text, r.at + 2, "*/") orelse r.text.len;
                r.at = @min(end + 2, r.text.len);
            } else break;
        }
    }

    fn peek(r: *Reader) u8 {
        r.space();
        return if (r.at < r.text.len) r.text[r.at] else 0;
    }

    /// A literal: a string, a number, a list of literals; null for
    /// anything else (the cursor then where it stopped).
    fn literal(r: *Reader) error{OutOfMemory}!?Arg {
        const c = r.peek();
        if (c == '"' or c == '\'' or c == '`') {
            const text = try r.string(c) orelse return null;
            // `'a' + 'b'` is worked out by the script.
            if (r.peek() == '+') return null;
            return .{ .string = text };
        }
        if (c == '[') {
            r.at += 1;
            var items: std.ArrayList(Arg) = .empty;
            while (true) {
                if (r.peek() == ']') {
                    r.at += 1;
                    break;
                }
                const item = try r.literal() orelse return null;
                try items.append(r.arena, item);
                const next = r.peek();
                if (next == ',') {
                    r.at += 1;
                } else if (next != ']') return null;
            }
            // `[...].join(separator)`.
            if (std.mem.startsWith(u8, r.text[r.at..], ".join(")) {
                r.at += ".join(".len;
                const q = r.peek();
                if (q != '"' and q != '\'') return null;
                const separator = try r.string(q) orelse return null;
                if (r.peek() != ')') return null;
                r.at += 1;
                return .{ .joined = .{ .items = items.items, .separator = separator } };
            }
            return .{ .list = items.items };
        }
        if (c == '{') {
            r.at += 1;
            var fields: std.ArrayList(Arg.Field) = .empty;
            while (true) {
                if (r.peek() == '}') {
                    r.at += 1;
                    break;
                }
                const start = r.at;
                while (r.at < r.text.len and isNameChar(r.text[r.at])) r.at += 1;
                if (r.at == start or r.peek() != ':') return null;
                const name = r.text[start..r.at];
                r.at += 1;
                const value = try r.literal() orelse return null;
                try fields.append(r.arena, .{ .name = name, .value = value });
                const next = r.peek();
                if (next == ',') {
                    r.at += 1;
                } else if (next != '}') return null;
            }
            return .{ .object = fields.items };
        }
        if (std.mem.startsWith(u8, r.text[r.at..], "length_ref(")) {
            r.at += "length_ref(".len;
            const q = r.peek();
            if (q != '"' and q != '\'') return null;
            const value = try r.string(q) orelse return null;
            if (r.peek() != ')') return null;
            r.at += 1;
            return .{ .length_ref = value };
        }
        for ([_]struct { []const u8, bool }{ .{ "true", true }, .{ "false", false } }) |word| {
            if (std.mem.startsWith(u8, r.text[r.at..], word[0]) and !isNameChar(if (r.at + word[0].len < r.text.len) r.text[r.at + word[0].len] else ' ')) {
                r.at += word[0].len;
                return .{ .boolean = word[1] };
            }
        }
        if (std.ascii.isDigit(c) or c == '-' or c == '.') {
            const start = r.at;
            r.at += 1;
            while (r.at < r.text.len and (std.ascii.isAlphanumeric(r.text[r.at]) or r.text[r.at] == '.')) r.at += 1;
            const next = r.peek();
            if (next != ',' and next != ')' and next != ']' and next != '}') return null;
            return .{ .number = r.text[start..r.at] };
        }
        if (std.mem.startsWith(u8, r.text[r.at..], "undefined") or std.mem.startsWith(u8, r.text[r.at..], "null")) {
            r.at += if (c == 'u') "undefined".len else "null".len;
            return .absent;
        }
        return null;
    }

    /// A string literal's value, its escapes decoded; null for a
    /// template with `${}` in it.
    fn string(r: *Reader, quote: u8) error{OutOfMemory}!?[]const u8 {
        r.at += 1;
        var out: std.ArrayList(u8) = .empty;
        while (r.at < r.text.len) {
            const c = r.text[r.at];
            r.at += 1;
            if (c == quote) return out.items;
            if (quote == '`' and c == '$' and r.at < r.text.len and r.text[r.at] == '{') return null;
            if (c != '\\') {
                try out.append(r.arena, c);
                continue;
            }
            if (r.at >= r.text.len) return null;
            const e = r.text[r.at];
            r.at += 1;
            switch (e) {
                'n' => try out.append(r.arena, '\n'),
                't' => try out.append(r.arena, '\t'),
                'r' => try out.append(r.arena, '\r'),
                'f' => try out.append(r.arena, 0x0C),
                'v' => try out.append(r.arena, 0x0B),
                'b' => try out.append(r.arena, 0x08),
                '0' => try out.append(r.arena, 0),
                '\n' => {},
                'x' => {
                    if (r.at + 2 > r.text.len) return null;
                    const code = std.fmt.parseInt(u21, r.text[r.at..][0..2], 16) catch return null;
                    r.at += 2;
                    try appendCodePoint(r.arena, &out, code);
                },
                'u' => {
                    var code: u21 = 0;
                    if (r.at < r.text.len and r.text[r.at] == '{') {
                        const end = std.mem.indexOfScalarPos(u8, r.text, r.at, '}') orelse return null;
                        code = std.fmt.parseInt(u21, r.text[r.at + 1 .. end], 16) catch return null;
                        r.at = end + 1;
                    } else {
                        if (r.at + 4 > r.text.len) return null;
                        const unit = std.fmt.parseInt(u16, r.text[r.at..][0..4], 16) catch return null;
                        r.at += 4;
                        code = unit;
                        // A surrogate pair.
                        if (unit >= 0xD800 and unit < 0xDC00 and std.mem.startsWith(u8, r.text[r.at..], "\\u")) {
                            const low = std.fmt.parseInt(u16, r.text[r.at + 2 ..][0..4], 16) catch return null;
                            if (low >= 0xDC00 and low < 0xE000) {
                                r.at += 6;
                                code = 0x10000 + ((@as(u21, unit) - 0xD800) << 10) + (low - 0xDC00);
                            }
                        }
                    }
                    try appendCodePoint(r.arena, &out, code);
                },
                else => try out.append(r.arena, e),
            }
        }
        return null;
    }

    /// The arguments of a call, the cursor after its `(`; null when one
    /// is not a literal.
    fn arguments(r: *Reader) error{OutOfMemory}!?[]const Arg {
        var args: std.ArrayList(Arg) = .empty;
        while (true) {
            if (r.peek() == ')') {
                r.at += 1;
                return args.items;
            }
            const arg = try r.literal() orelse return null;
            try args.append(r.arena, arg);
            const next = r.peek();
            if (next == ',') {
                r.at += 1;
            } else if (next != ')') return null;
        }
    }
};

fn appendCodePoint(arena: std.mem.Allocator, out: *std.ArrayList(u8), code: u21) !void {
    var buffer: [4]u8 = undefined;
    const n = std.unicode.utf8Encode(code, &buffer) catch {
        try out.appendSlice(arena, "\u{FFFD}");
        return;
    };
    try out.appendSlice(arena, buffer[0..n]);
}

fn isNameChar(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_' or c == '$';
}

/// Where a name stands in a text as a word of its own.
fn findWord(text: []const u8, from: usize, word: []const u8) ?usize {
    var at = from;
    while (std.mem.indexOfPos(u8, text, at, word)) |found| {
        const before_ok = found == 0 or !(isNameChar(text[found - 1]) or text[found - 1] == '.');
        const end = found + word.len;
        const after_ok = end >= text.len or !isNameChar(text[end]);
        if (before_ok and after_ok) return found;
        at = found + 1;
    }
    return null;
}

const Tally = struct {
    /// Calls of each helper with literals, and without.
    data: [@typeInfo(Helper).@"enum".fields.len]usize = @splat(0),
    worked_out: [@typeInfo(Helper).@"enum".fields.len]usize = @splat(0),
};

/// Every helper call of a script read as data, and the rows of each
/// table a loop calls one with.
/// Whether a place in a script is in a comment: after `//` on its line,
/// or after a `/*` not yet closed.
fn inComment(text: []const u8, at: usize) bool {
    const line_start = if (std.mem.lastIndexOfScalar(u8, text[0..at], '\n')) |nl| nl + 1 else 0;
    if (std.mem.indexOf(u8, text[line_start..at], "//") != null) return true;
    const open = std.mem.lastIndexOf(u8, text[0..at], "/*") orelse return false;
    const close = std.mem.lastIndexOf(u8, text[0..at], "*/") orelse return true;
    return open > close;
}

/// A helper's name in a script, and the helper.
const Named = struct { name: []const u8, helper: Helper };

/// The helpers a file's script calls: css/support's, a page's own
/// (`page_helpers`) in the place of one of the same name.
fn helpersOf(arena: std.mem.Allocator, file: []const u8) ![]const Named {
    var names: std.ArrayList(Named) = .empty;
    for (helper_names.keys(), helper_names.values()) |name, helper| try names.append(arena, .{ .name = name, .helper = helper });
    for (page_helpers) |entry| {
        if (!std.mem.eql(u8, entry.file, file)) continue;
        for (names.items) |*n| {
            if (std.mem.eql(u8, n.name, entry.name)) {
                n.helper = entry.helper;
                break;
            }
        } else try names.append(arena, .{ .name = entry.name, .helper = entry.helper });
    }
    return names.items;
}

fn helperNamed(names: []const Named, name: []const u8) ?Helper {
    for (names) |n| if (std.mem.eql(u8, n.name, name)) return n.helper;
    return null;
}

fn readCalls(arena: std.mem.Allocator, file: []const u8, text: []const u8, calls: *std.ArrayList(Call), tally: *Tally) !void {
    const names = try helpersOf(arena, file);
    // Direct calls.
    var at: usize = 0;
    while (at < text.len) {
        // The next helper's name.
        var best: ?usize = null;
        var best_helper: Helper = .valid;
        var best_len: usize = 0;
        for (names) |named| {
            const name = named.name;
            const helper = named.helper;
            if (findWord(text, at, name)) |found| {
                if (best == null or found < best.?) {
                    best = found;
                    best_helper = helper;
                    best_len = name.len;
                }
            }
        }
        const found = best orelse break;
        at = found + best_len;
        if (inComment(text, found)) continue;
        var r = Reader{ .text = text, .at = at, .arena = arena };
        if (r.peek() != '(') continue;
        // Its definition.
        const before = std.mem.trimEnd(u8, text[0..found], " \t");
        if (std.mem.endsWith(u8, before, "function")) continue;
        r.at += 1;
        const args = try r.arguments() orelse {
            tally.worked_out[@intFromEnum(best_helper)] += 1;
            continue;
        };
        tally.data[@intFromEnum(best_helper)] += 1;
        try calls.append(arena, .{ .helper = best_helper, .args = args, .file = file });
    }
    // Loops over tables: `for (const row of rows) { helper(row[0], row[1]) }`.
    at = 0;
    while (findWord(text, at, "for")) |found| {
        at = found + 3;
        var r = Reader{ .text = text, .at = at, .arena = arena };
        if (r.peek() != '(') continue;
        r.at += 1;
        r.space();
        for ([_][]const u8{ "const ", "let ", "var " }) |keyword| {
            if (std.mem.startsWith(u8, text[r.at..], keyword)) r.at += keyword.len;
        }
        const row_start = r.at;
        while (r.at < text.len and isNameChar(text[r.at])) r.at += 1;
        const row = text[row_start..r.at];
        r.space();
        if (row.len == 0 or !std.mem.startsWith(u8, text[r.at..], "of ")) continue;
        r.at += 3;
        r.space();
        const table_start = r.at;
        while (r.at < text.len and isNameChar(text[r.at])) r.at += 1;
        const table_name = text[table_start..r.at];
        if (table_name.len == 0 or r.peek() != ')') continue;
        r.at += 1;
        if (r.peek() != '{') continue;
        r.at += 1;
        // The one helper call in the body.
        const helper_start = r.at + (std.mem.indexOfNone(u8, text[r.at..], " \t\r\n") orelse 0);
        var name_end = helper_start;
        while (name_end < text.len and isNameChar(text[name_end])) name_end += 1;
        const helper = helperNamed(names, text[helper_start..name_end]) orelse continue;
        r.at = name_end;
        if (r.peek() != '(') continue;
        r.at += 1;
        // Its arguments: `row[i]`, or literals.
        const Template = union(enum) { index: usize, literal: Arg };
        var template: std.ArrayList(Template) = .empty;
        var ok = true;
        while (ok) {
            if (r.peek() == ')') {
                r.at += 1;
                break;
            }
            if (std.mem.startsWith(u8, text[r.at..], row) and r.at + row.len < text.len and text[r.at + row.len] == '[') {
                r.at += row.len + 1;
                const index_start = r.at;
                while (r.at < text.len and std.ascii.isDigit(text[r.at])) r.at += 1;
                const index = std.fmt.parseInt(usize, text[index_start..r.at], 10) catch {
                    ok = false;
                    break;
                };
                if (r.peek() != ']') {
                    ok = false;
                    break;
                }
                r.at += 1;
                try template.append(arena, .{ .index = index });
            } else if (try r.literal()) |arg| {
                try template.append(arena, .{ .literal = arg });
            } else {
                ok = false;
                break;
            }
            const next = r.peek();
            if (next == ',') {
                r.at += 1;
            } else if (next != ')') ok = false;
        }
        if (!ok) continue;
        // The table: `name = [ ... ]` above the loop.
        var search: usize = 0;
        var table: ?[]const Arg = null;
        while (findWord(text[0..found], search, table_name)) |name_at| {
            search = name_at + table_name.len;
            var t = Reader{ .text = text, .at = search, .arena = arena };
            if (t.peek() != '=') continue;
            t.at += 1;
            if (t.peek() != '[') continue;
            const list = try t.literal() orelse continue;
            table = list.list;
        }
        const rows = table orelse continue;
        // The calls the direct reading counted as worked out.
        tally.worked_out[@intFromEnum(helper)] -|= 1;
        for (rows) |one| {
            if (one != .list) continue;
            var args: std.ArrayList(Arg) = .empty;
            for (template.items) |part| switch (part) {
                .index => |i| try args.append(arena, if (i < one.list.len) one.list[i] else .absent),
                .literal => |arg| try args.append(arena, arg),
            };
            tally.data[@intFromEnum(helper)] += 1;
            try calls.append(arena, .{ .helper = helper, .args = args.items, .file = file });
        }
    }
}

// --- checking ---------------------------------------------------------------------

/// A value read as a declaration of a property: its longhands.
const Declared = struct {
    text: []u8,
    values: syntax.Values,
    store: grammar.Store = .{},
    out: List(properties.Declaration) = .{},
    ok: bool = false,

    fn read(property: properties.Id, text: []const u8) !Declared {
        const decoded = try input.fromText(memory, text);
        var declared = Declared{ .text = decoded, .values = try syntax.read(memory, decoded, .{}) };
        declared.ok = try properties.parse(memory, &declared.values, &declared.store, property, declared.values.all(), false, &declared.out);
        return declared;
    }

    fn deinit(declared: *Declared) void {
        declared.out.deinit(memory);
        declared.store.deinit(memory);
        declared.values.deinit(memory);
        memory.free(u8, declared.text);
    }

    /// Longhand `i` written back.
    fn written(declared: *const Declared, i: usize, buffer: []u8) []const u8 {
        var writer = std.Io.Writer.fixed(buffer);
        const declaration = declared.out.items()[i];
        serialize.specified(&writer, memory, &declared.values, &declared.store, declaration.property, declaration.value) catch return "(too long)";
        return writer.buffered();
    }
};

/// Two colours alike as WPT's fuzzy colour helpers compare them: their
/// numbers within `epsilon`, everything else the same.
fn fuzzyEqual(actual: []const u8, expected: []const u8, epsilon: f64) bool {
    var a_numbers: [32]f64 = undefined;
    var e_numbers: [32]f64 = undefined;
    const a_count = numbersOf(actual, &a_numbers);
    const e_count = numbersOf(expected, &e_numbers);
    if (a_count != e_count) return false;
    for (a_numbers[0..a_count], e_numbers[0..e_count]) |a, e| {
        if (std.math.isNan(a) != std.math.isNan(e)) return false;
        if (!std.math.isNan(a) and @abs(a - e) > epsilon) return false;
    }
    // The text without digits and points.
    var i: usize = 0;
    var j: usize = 0;
    while (true) {
        while (i < actual.len and (std.ascii.isDigit(actual[i]) or actual[i] == '.')) i += 1;
        while (j < expected.len and (std.ascii.isDigit(expected[j]) or expected[j] == '.')) j += 1;
        if (i >= actual.len or j >= expected.len) return i >= actual.len and j >= expected.len;
        if (actual[i] != expected[j]) return false;
        i += 1;
        j += 1;
    }
}

/// The numbers of a colour's text, split as WPT splits it: at spaces,
/// parentheses and commas, each part's leading number.
fn numbersOf(text: []const u8, out: *[32]f64) usize {
    var n: usize = 0;
    var parts = std.mem.tokenizeAny(u8, text, " (,");
    while (parts.next()) |part| {
        var end: usize = 0;
        if (end < part.len and (part[end] == '-' or part[end] == '+')) end += 1;
        while (end < part.len and (std.ascii.isDigit(part[end]) or part[end] == '.' or part[end] == 'e')) end += 1;
        const number = std.fmt.parseFloat(f64, part[0..end]) catch continue;
        if (n < out.len) {
            out[n] = number;
            n += 1;
        }
    }
    return n;
}

const Outcome = enum {
    passed,
    invalid,
    wrongly_valid,
    written_differently,
    /// The resolved value is the used one, which the layout works out
    /// (row 4).
    needs_layout,
    unknown_property,
    /// A property read whose value the cascade does not keep yet.
    not_kept,
    not_checked,
};

const Check = struct {
    outcome: Outcome,
    got: []const u8 = "",
};

/// A valid value's test: read, and written back as one of `expected`.
fn checkValid(arena: std.mem.Allocator, property: properties.Id, value: []const u8, expected: []const []const u8, epsilon: ?f64) !Check {
    var declared = try Declared.read(property, value);
    defer declared.deinit();
    if (!declared.ok) return .{ .outcome = .invalid };
    var buffer: [4096]u8 = undefined;
    // An alias of a shorthand (`grid-gap`) as the shorthand it is of.
    const p = properties.get(canonical(property));
    const shorthand = p.isShorthand() and declared.out.len > 1 or (p.isShorthand() and !std.mem.eql(u8, p.name, properties.get(declared.out.items()[0].property).name));
    if (!shorthand) {
        const got = declared.written(0, &buffer);
        for (expected) |one| {
            if (std.mem.eql(u8, got, one)) return .{ .outcome = .passed };
            if (epsilon) |e| if (fuzzyEqual(got, one, e)) return .{ .outcome = .passed };
        }
        return .{ .outcome = .written_differently, .got = try arena.dupe(u8, got) };
    }
    // A shorthand: the longhands of the value and of the expected text.
    var first_difference: []const u8 = "";
    for (expected) |one| {
        var other = try Declared.read(property, one);
        defer other.deinit();
        if (!other.ok or other.out.len != declared.out.len) {
            first_difference = "(the expected text not read alike)";
            continue;
        }
        var same = true;
        for (0..declared.out.len) |i| {
            var other_buffer: [4096]u8 = undefined;
            const a = declared.written(i, &buffer);
            const b = other.written(i, &other_buffer);
            if (!std.mem.eql(u8, a, b)) {
                same = false;
                if (first_difference.len == 0) first_difference = try std.fmt.allocPrint(arena, "{s}: {s} / {s}", .{ properties.get(declared.out.items()[i].property).name, a, b });
                break;
            }
        }
        if (same) return .{ .outcome = .passed };
    }
    return .{ .outcome = .written_differently, .got = first_difference };
}

fn checkInvalid(property: properties.Id, value: []const u8) !Check {
    var declared = try Declared.read(property, value);
    defer declared.deinit();
    return .{ .outcome = if (declared.ok) .wrongly_valid else .passed };
}

/// A selector list read from `text` as `context` says and written back
/// into `buffer`; null when it is none.
fn selectorWritten(text: []const u8, context: selectors.ParseContext, buffer: []u8) !?[]const u8 {
    const decoded = try input.fromText(memory, text);
    defer memory.free(u8, decoded);
    var values = try syntax.read(memory, decoded, .{});
    defer values.deinit(memory);
    var list = (try selectors.parse(memory, &values, values.all(), context)) orelse return null;
    defer list.deinit(memory);
    var writer = std.Io.Writer.fixed(buffer);
    selectors.serialize(&writer, &list) catch return "(too long)";
    return writer.buffered();
}

/// A valid selector's test: read, written back as one of `expected`, the
/// same when that is read again; and read by `@supports selector()`,
/// which reads `:is()` and `:where()` unforgiving, unless
/// `forgiving_only`, when it must not be.
fn checkSelector(arena: std.mem.Allocator, text: []const u8, expected: []const []const u8, forgiving_only: bool) !Check {
    var buffer: [1024]u8 = undefined;
    const got = try arena.dupe(u8, (try selectorWritten(text, .{}, &buffer)) orelse return .{ .outcome = .invalid });
    for (expected) |one| {
        if (std.mem.eql(u8, got, one)) break;
    } else return .{ .outcome = .written_differently, .got = got };
    var again: [1024]u8 = undefined;
    const second = (try selectorWritten(got, .{}, &again)) orelse
        return .{ .outcome = .written_differently, .got = try std.fmt.allocPrint(arena, "{s}, not read again", .{got}) };
    if (!std.mem.eql(u8, second, got))
        return .{ .outcome = .written_differently, .got = try std.fmt.allocPrint(arena, "{s}, read again {s}", .{ got, second }) };
    var strict: [1024]u8 = undefined;
    const unforgiving = try selectorWritten(text, .{ .forgiving = false }, &strict);
    if (forgiving_only and unforgiving != null) return .{ .outcome = .wrongly_valid, .got = "valid in @supports selector()" };
    if (!forgiving_only and unforgiving == null) return .{ .outcome = .invalid, .got = "invalid in @supports selector()" };
    return .{ .outcome = .passed };
}

fn checkInvalidSelector(arena: std.mem.Allocator, text: []const u8) !Check {
    var buffer: [1024]u8 = undefined;
    const got = (try selectorWritten(text, .{}, &buffer)) orelse return .{ .outcome = .passed };
    return .{ .outcome = .wrongly_valid, .got = try arena.dupe(u8, got) };
}

fn strings(arena: std.mem.Allocator, arg: Arg) ![]const []const u8 {
    switch (arg) {
        .string => |s| {
            const one = try arena.alloc([]const u8, 1);
            one[0] = s;
            return one;
        },
        .list => |items| {
            var list: std.ArrayList([]const u8) = .empty;
            for (items) |item| if (item == .string) try list.append(arena, item.string);
            return list.items;
        },
        else => return &.{},
    }
}

fn argString(args: []const Arg, i: usize) ?[]const u8 {
    if (i >= args.len or args[i] != .string) return null;
    return args[i].string;
}

fn argNumber(args: []const Arg, i: usize) ?f64 {
    if (i >= args.len or args[i] != .number) return null;
    return std.fmt.parseFloat(f64, args[i].number) catch null;
}

/// A call checked.
fn check(arena: std.mem.Allocator, call: Call) !Check {
    const args = call.args;
    switch (call.helper) {
        .valid, .fuzzy_valid, .fuzzy_valid_property => {
            const shift: usize = if (call.helper == .fuzzy_valid) 0 else 1;
            const name = if (call.helper == .fuzzy_valid) "color" else argString(args, 0) orelse return .{ .outcome = .not_checked };
            const value = argString(args, shift) orelse return .{ .outcome = .not_checked };
            const property = properties.lookup(name) orelse return .{ .outcome = .unknown_property };
            var expected = if (args.len > shift + 1 and args[shift + 1] != .absent) try strings(arena, args[shift + 1]) else &[_][]const u8{};
            if (expected.len == 0) {
                const one = try arena.alloc([]const u8, 1);
                one[0] = value;
                expected = one;
            }
            const epsilon: ?f64 = if (call.helper == .valid) null else argNumber(args, shift + 2) orelse 0.01;
            return checkValid(arena, property, value, expected, epsilon);
        },
        .invalid => {
            const name = argString(args, 0) orelse return .{ .outcome = .not_checked };
            const value = argString(args, 1) orelse return .{ .outcome = .not_checked };
            const property = properties.lookup(name) orelse return .{ .outcome = .unknown_property };
            return checkInvalid(property, value);
        },
        .valid_selector, .forgiving_selector => {
            const text = argString(args, 0) orelse return .{ .outcome = .not_checked };
            var expected = if (args.len > 1 and args[1] != .absent) try strings(arena, args[1]) else &[_][]const u8{};
            if (expected.len == 0) {
                const one = try arena.alloc([]const u8, 1);
                one[0] = text;
                expected = one;
            }
            return checkSelector(arena, text, expected, call.helper == .forgiving_selector);
        },
        .invalid_selector => {
            const text = argString(args, 0) orelse return .{ .outcome = .not_checked };
            return checkInvalidSelector(arena, text);
        },
        .computed, .fuzzy_computed => {
            const markup = call.markup orelse return .{ .outcome = .not_checked };
            const fuzzy = call.helper == .fuzzy_computed;
            const shift: usize = if (fuzzy) 0 else 1;
            const name = if (fuzzy) "color" else argString(args, 0) orelse return .{ .outcome = .not_checked };
            const value = argString(args, shift) orelse return .{ .outcome = .not_checked };
            var expected = if (args.len > shift + 1 and args[shift + 1] != .absent) try strings(arena, args[shift + 1]) else &[_][]const u8{};
            // No expected value: the value itself, compared exactly.
            const exact = expected.len == 0;
            if (exact) {
                const one = try arena.alloc([]const u8, 1);
                one[0] = value;
                expected = one;
            }
            const epsilon: ?f64 = if (fuzzy and !exact) argNumber(args, shift + 2) orelse 0.01 else null;
            return checkComputed(arena, markup, name, value, expected, epsilon);
        },
        .math_used => {
            const markup = call.markup orelse return .{ .outcome = .not_checked };
            const value = argString(args, 0) orelse return .{ .outcome = .not_checked };
            const expected = argString(args, 1) orelse return .{ .outcome = .not_checked };
            // A type or a property given: `{...}`, which is no data.
            if (args.len > 2 and args[2] != .absent) return .{ .outcome = .not_checked };
            return checkMathUsed(arena, markup, value, expected);
        },
        .registered_computed => return checkRegisteredComputed(arena, call),
        .initial_value => return checkInitialValue(arena, call),
        .substituted_value => return checkSubstitutedValue(arena, call),
        .frame_computed => return checkFrameComputed(arena, call),
        else => return .{ .outcome = .not_checked },
    }
}

// --- computed values ----------------------------------------------------------------

/// An element of a test's page as its markup has it.
const Tag = struct {
    name: []const u8 = "div",
    attributes: []const Attribute = &.{},

    const Attribute = struct { name: []const u8, value: []const u8 };

    fn get(tag: *const Tag, name: []const u8) ?[]const u8 {
        for (tag.attributes) |a| if (std.ascii.eqlIgnoreCase(a.name, name)) return a.value;
        return null;
    }
};

/// An element on the way from the root to `#target`, and its place
/// among its parent's elements, as `css.Element` has it.
const Placed = struct {
    tag: Tag,
    index: u32 = 1,
    count: u32 = 1,
    type_index: u32 = 1,
    type_count: u32 = 1,
};

/// What a test file's page is made of, as far as the computed-value
/// tests look: the text of its `<style>` elements, and the elements from
/// the root down to `#target`, each with its attributes and its place
/// among its siblings. The markup is read as HTML builds its tree, but
/// simply: the head's elements before the body's first, html, head and
/// body as their tags or implied, void elements, and `/>` closing an
/// element inside `<svg>`. Scripts and comments are passed over.
const Markup = struct {
    sheet: []const u8 = "",
    /// html, body, the elements between, and `#target` last; empty when
    /// the page has no `#target`.
    path: []const Placed = &.{},
    /// The viewport: the test's window's, or the frame's a page's
    /// helper writes its markup into.
    viewport: [2]f64 = .{ 800, 600 },

    /// The element a test reads: the one of an id (`#target`), or the
    /// first of a name (`doc.querySelector('div')`).
    const Find = union(enum) { id: []const u8, name: []const u8 };

    /// An element open while the markup is read.
    const Open = struct {
        placed: Placed,
        /// Its child elements' names, in order.
        children: std.ArrayList([]const u8) = .empty,
        /// Where it is in `path`, once `#target` is found inside it.
        level: ?usize = null,
    };

    fn target(markup: *const Markup) ?*const Tag {
        if (markup.path.len == 0) return null;
        return &markup.path[markup.path.len - 1].tag;
    }

    fn read(arena: std.mem.Allocator, text: []const u8, find: Find) !Markup {
        var markup = Markup{};
        var sheet: std.ArrayList(u8) = .empty;
        var path: std.ArrayList(Placed) = .empty;
        var stack: std.ArrayList(Open) = .empty;
        try stack.append(arena, .{ .placed = .{ .tag = .{ .name = "html" } } });
        // The body is the html's second element, after the head.
        try stack.append(arena, .{ .placed = .{ .tag = .{ .name = "body" }, .index = 2, .count = 2 } });
        var in_body = false;
        var at: usize = 0;
        while (std.mem.indexOfScalarPos(u8, text, at, '<')) |open| {
            at = open + 1;
            if (std.mem.startsWith(u8, text[at..], "!--")) {
                at = if (std.mem.indexOfPos(u8, text, at, "-->")) |end| end + 3 else text.len;
                continue;
            }
            const closing = at < text.len and text[at] == '/';
            if (closing) at += 1;
            if (at >= text.len or !std.ascii.isAlphabetic(text[at])) continue;
            var name_end = at;
            while (name_end < text.len and (std.ascii.isAlphanumeric(text[name_end]) or text[name_end] == '-' or text[name_end] == ':')) name_end += 1;
            const name = try std.ascii.allocLowerString(arena, text[at..name_end]);
            var tag = Tag{ .name = name };
            var attributes: std.ArrayList(Tag.Attribute) = .empty;
            var self_closing = false;
            at = name_end;
            // The attributes, to the tag's end.
            while (at < text.len) {
                while (at < text.len and std.ascii.isWhitespace(text[at])) at += 1;
                if (at >= text.len) break;
                if (text[at] == '>') {
                    at += 1;
                    break;
                }
                if (text[at] == '/') {
                    self_closing = true;
                    at += 1;
                    continue;
                }
                self_closing = false;
                const attribute_start = at;
                while (at < text.len and !std.ascii.isWhitespace(text[at]) and text[at] != '=' and text[at] != '>' and text[at] != '/') at += 1;
                const attribute_name = try std.ascii.allocLowerString(arena, text[attribute_start..at]);
                while (at < text.len and std.ascii.isWhitespace(text[at])) at += 1;
                var value: []const u8 = "";
                if (at < text.len and text[at] == '=') {
                    at += 1;
                    while (at < text.len and std.ascii.isWhitespace(text[at])) at += 1;
                    if (at < text.len and (text[at] == '"' or text[at] == '\'')) {
                        const quote = text[at];
                        const end = std.mem.indexOfScalarPos(u8, text, at + 1, quote) orelse text.len;
                        value = text[at + 1 .. end];
                        at = @min(end + 1, text.len);
                    } else {
                        const value_start = at;
                        while (at < text.len and !std.ascii.isWhitespace(text[at]) and text[at] != '>') at += 1;
                        value = text[value_start..at];
                    }
                }
                try attributes.append(arena, .{ .name = attribute_name, .value = try decodeReferences(arena, value) });
            }
            tag.attributes = attributes.items;
            if (closing) {
                if (std.mem.eql(u8, name, "html") or std.mem.eql(u8, name, "head") or std.mem.eql(u8, name, "body")) continue;
                // Closed with whatever is open inside it.
                const depth = for (0..stack.items.len) |i| {
                    const j = stack.items.len - 1 - i;
                    if (j < 2) break null;
                    if (std.mem.eql(u8, stack.items[j].placed.tag.name, name)) break j;
                } else null;
                if (depth) |d| while (stack.items.len > d) close(&stack, path.items);
                continue;
            }
            const raw_text = std.mem.eql(u8, name, "script") or std.mem.eql(u8, name, "style") or std.mem.eql(u8, name, "title");
            if (raw_text) {
                const close_tag = try std.fmt.allocPrint(arena, "</{s}", .{name});
                const end = std.ascii.indexOfIgnoreCasePos(text, at, close_tag) orelse text.len;
                if (std.mem.eql(u8, name, "style")) {
                    try sheet.appendSlice(arena, text[at..end]);
                    try sheet.append(arena, '\n');
                }
                at = end;
            }
            if (std.mem.eql(u8, name, "html")) {
                stack.items[0].placed.tag = tag;
                continue;
            }
            if (std.mem.eql(u8, name, "head")) continue;
            if (std.mem.eql(u8, name, "body")) {
                stack.items[1].placed.tag = tag;
                in_body = true;
                continue;
            }
            if (!in_body and isHeadElement(name)) continue;
            in_body = true;
            const parent = &stack.items[stack.items.len - 1];
            var same: u32 = 1;
            for (parent.children.items) |sibling| {
                if (std.mem.eql(u8, sibling, name)) same += 1;
            }
            try parent.children.append(arena, name);
            const placed = Placed{ .tag = tag, .index = @intCast(parent.children.items.len), .type_index = same };
            const is_target = switch (find) {
                .id => |want| if (tag.get("id")) |id| std.mem.eql(u8, id, want) else false,
                .name => |want| std.mem.eql(u8, name, want),
            };
            if (is_target and path.items.len == 0) {
                for (stack.items, 0..) |*o, level| {
                    try path.append(arena, o.placed);
                    o.level = level;
                }
                try path.append(arena, placed);
            }
            const in_svg = for (stack.items) |o| {
                if (std.mem.eql(u8, o.placed.tag.name, "svg")) break true;
            } else std.mem.eql(u8, name, "svg");
            if (raw_text or isVoid(name) or (self_closing and in_svg)) continue;
            try stack.append(arena, .{ .placed = placed });
        }
        while (stack.items.len > 0) close(&stack, path.items);
        markup.sheet = sheet.items;
        markup.path = path.items;
        return markup;
    }

    /// The element open last closed: if `#target` is inside it, how many
    /// elements the next on the path is among, and of its name.
    fn close(stack: *std.ArrayList(Open), path: []Placed) void {
        const o = stack.pop() orelse return;
        const level = o.level orelse return;
        // The head and the body, the root's two, are not counted.
        if (level == 0 or level + 1 >= path.len) return;
        const next = &path[level + 1];
        next.count = @intCast(o.children.items.len);
        var same: u32 = 0;
        for (o.children.items) |sibling| {
            if (std.mem.eql(u8, sibling, next.tag.name)) same += 1;
        }
        next.type_count = same;
    }

    fn isHeadElement(name: []const u8) bool {
        const names = [_][]const u8{ "title", "meta", "link", "base", "script", "style", "noscript", "template" };
        for (names) |one| if (std.mem.eql(u8, name, one)) return true;
        return false;
    }

    fn isVoid(name: []const u8) bool {
        const names = [_][]const u8{ "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr", "param" };
        for (names) |one| if (std.mem.eql(u8, name, one)) return true;
        return false;
    }
};

/// An attribute's value with HTML's character references the tests use
/// put in.
fn decodeReferences(arena: std.mem.Allocator, value: []const u8) ![]const u8 {
    if (std.mem.indexOfScalar(u8, value, '&') == null) return value;
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < value.len) {
        if (value[i] == '&') {
            const names = [_]struct { []const u8, []const u8 }{ .{ "&amp;", "&" }, .{ "&quot;", "\"" }, .{ "&lt;", "<" }, .{ "&gt;", ">" }, .{ "&apos;", "'" } };
            const known = for (names) |pair| {
                if (std.mem.startsWith(u8, value[i..], pair[0])) break pair;
            } else null;
            if (known) |pair| {
                try out.appendSlice(arena, pair[1]);
                i += pair[0].len;
                continue;
            }
            if (std.mem.startsWith(u8, value[i..], "&#")) if (std.mem.indexOfScalarPos(u8, value, i, ';')) |end| {
                const digits = value[i + 2 .. end];
                const code = (if (digits.len > 0 and (digits[0] == 'x' or digits[0] == 'X'))
                    std.fmt.parseInt(u21, digits[1..], 16)
                else
                    std.fmt.parseInt(u21, digits, 10)) catch 0xFFFD;
                try appendCodePoint(arena, &out, code);
                i = end + 1;
                continue;
            };
        }
        try out.append(arena, value[i]);
        i += 1;
    }
    return out.items;
}

/// The system's sheet the pages are styled with: the boxes HTML's own
/// sheet makes blocks, and `dir`.
const system_sheet =
    \\html, body, div, p, section, article, main, header, footer, ul, ol, dl, dd, dt, figure, blockquote { display: block }
    \\li { display: list-item }
    \\[dir=rtl i] { direction: rtl }
    \\[dir=ltr i] { direction: ltr }
;

/// The test file's page styled with `target_style` as `#target`'s own
/// declarations, cascaded from the root down to `#target`.
const Page = struct {
    cascade: *cascade_module.Cascade,
    sheets: [2]?*sheet_module.Sheet = .{ null, null },
    blocks: [max_depth]?*sheet_module.Declarations = @splat(null),
    target: ?*const css.Style = null,
    /// `#target`'s parent's style.
    parent: ?*const css.Style = null,

    const max_depth = 32;

    fn init(arena: std.mem.Allocator, markup: *const Markup, target_style: []const u8) !Page {
        var page = Page{ .cascade = try cascade_module.Cascade.init(memory, .{ .width = markup.viewport[0], .height = markup.viewport[1] }) };
        errdefer page.deinit();
        page.sheets[0] = try sheet_module.parse(memory, system_sheet, .{ .origin = .user_agent });
        try page.cascade.addSheet(page.sheets[0].?);
        if (markup.sheet.len > 0) {
            page.sheets[1] = try sheet_module.parse(memory, markup.sheet, .{});
            try page.cascade.addSheet(page.sheets[1].?);
        }
        if (markup.path.len > max_depth) return error.OutOfMemory;
        var entered: usize = 0;
        defer for (0..entered) |_| page.cascade.leave();
        const last = markup.path.len - 1;
        for (markup.path, 0..) |*placed, i| {
            var e = try elementOf(arena, placed, i == 0);
            const own = placed.tag.get("style") orelse "";
            const style_text = if (i == last) target_style else own;
            if (style_text.len > 0) {
                page.blocks[i] = try sheet_module.parseDeclarations(memory, style_text);
                e.style = @ptrCast(page.blocks[i].?);
            }
            const got = page.cascade.enter(&e) catch |err| {
                entered += 1;
                return err;
            };
            entered += 1;
            if (i + 1 == last) page.parent = got;
            if (i == last) page.target = got;
        }
        return page;
    }

    fn deinit(page: *Page) void {
        page.cascade.deinit();
        for (page.sheets) |s| if (s) |one| sheet_module.dispose(one);
        for (page.blocks) |b| if (b) |one| sheet_module.disposeDeclarations(one);
    }
};

fn elementOf(arena: std.mem.Allocator, placed: *const Placed, root: bool) !css.Element {
    const tag = &placed.tag;
    var e = css.Element{
        .name = try arena.dupeZ(u8, tag.name),
        .flags = .{ .root = root },
        .index = placed.index,
        .count = placed.count,
        .type_index = placed.type_index,
        .type_count = placed.type_count,
    };
    if (tag.get("id")) |id| e.id = try arena.dupeZ(u8, id);
    if (tag.get("class")) |class| {
        var classes: std.ArrayList([*:0]const u8) = .empty;
        var words = std.mem.tokenizeAny(u8, class, " \t\n\r\x0C");
        while (words.next()) |word| try classes.append(arena, try arena.dupeZ(u8, word));
        e.classes = classes.items.ptr;
        e.class_count = @intCast(classes.items.len);
    }
    var attributes: std.ArrayList(css.Attribute) = .empty;
    for (tag.attributes) |a| try attributes.append(arena, .{ .name = try arena.dupeZ(u8, a.name), .value = try arena.dupeZ(u8, a.value) });
    e.attributes = attributes.items.ptr;
    e.attribute_count = @intCast(attributes.items.len);
    if (tag.get("lang")) |lang| e.lang = try arena.dupeZ(u8, lang);
    if (tag.get("dir")) |dir| e.flags.rtl = std.ascii.eqlIgnoreCase(dir, "rtl");
    // HTML's links: an a or an area with an href (`:link`, never
    // `:visited` to the style).
    if ((std.mem.eql(u8, tag.name, "a") or std.mem.eql(u8, tag.name, "area")) and tag.get("href") != null) e.state.link = true;
    return e;
}

/// The property a value is read and written as: an alias's own.
fn canonical(property: properties.Id) properties.Id {
    const p = properties.get(property);
    if (p.alias_of) |of| return properties.lookup(of) orelse property;
    return property;
}

/// The longhands getComputedStyle answers for a property: itself, or a
/// shorthand's.
fn longhandsOf(arena: std.mem.Allocator, property: properties.Id) ![]const properties.Id {
    const p = properties.get(property);
    if (!p.isShorthand()) {
        const one = try arena.alloc(properties.Id, 1);
        one[0] = property;
        return one;
    }
    var list: std.ArrayList(properties.Id) = .empty;
    for (p.longhands) |name| {
        const longhand = properties.lookup(name) orelse continue;
        try list.appendSlice(arena, try longhandsOf(arena, longhand));
    }
    return list.items;
}

/// What a computed value came to: its text, or why there is none.
const Answer = union(enum) {
    text: []const u8,
    needs_layout,
    not_kept,
};

/// `#target`'s value of each of `longhands` with `declaration` among its
/// own declarations (after its `style` attribute's, unless `alone`),
/// written one after the other.
fn computedOf(arena: std.mem.Allocator, markup: *const Markup, longhands: []const properties.Id, declaration: ?[]const u8, alone: bool) !Answer {
    var style_text: std.ArrayList(u8) = .empty;
    const target = markup.target() orelse return .not_kept;
    if (!alone) if (target.get("style")) |own| {
        try style_text.appendSlice(arena, own);
        try style_text.appendSlice(arena, ";\n");
    };
    if (declaration) |d| try style_text.appendSlice(arena, d);
    var page = try Page.init(arena, markup, style_text.items);
    defer page.deinit();
    const style = page.target orelse return error.OutOfMemory;
    var buffer: [4096]u8 = undefined;
    var out = std.Io.Writer.fixed(&buffer);
    for (longhands, 0..) |longhand, i| {
        if (i > 0) out.writeAll(" | ") catch return .{ .text = "(too long)" };
        const written = computed_text.write(&out, style, page.parent, longhand) catch return .{ .text = "(too long)" };
        switch (written) {
            .written => {},
            .needs_layout => return .needs_layout,
            .not_kept => return .not_kept,
        }
    }
    return .{ .text = try arena.dupe(u8, out.buffered()) };
}

fn declarationText(arena: std.mem.Allocator, property: properties.Id, value: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "{s}: {s}", .{ properties.get(property).name, value });
}

fn isValid(property: properties.Id, value: []const u8) !bool {
    var declared = try Declared.read(property, value);
    defer declared.deinit();
    return declared.ok;
}

/// `test_computed_value` and `fuzzy_test_computed_color`: the value
/// valid, `#target`'s computed value one of `expected` (its numbers
/// within `epsilon` for the fuzzy one), and that value computed the same
/// again. A shorthand's value is held against the expected one's
/// longhand by longhand.
fn checkComputed(arena: std.mem.Allocator, markup: *const Markup, name: []const u8, value: []const u8, expected: []const []const u8, epsilon: ?f64) !Check {
    const given = properties.lookup(name) orelse return .{ .outcome = .unknown_property };
    const property = canonical(given);
    const longhands = try longhandsOf(arena, property);
    for (longhands) |longhand| if (!computed_text.kept(longhand)) return .{ .outcome = .not_kept };
    if (!try isValid(given, value)) return .{ .outcome = .invalid };
    const got = switch (try computedOf(arena, markup, longhands, try declarationText(arena, given, value), false)) {
        .text => |text| text,
        .needs_layout => return .{ .outcome = .needs_layout },
        .not_kept => return .{ .outcome = .not_kept },
    };
    if (properties.get(property).isShorthand()) {
        for (expected) |one| {
            if (!try isValid(given, one)) continue;
            const other = switch (try computedOf(arena, markup, longhands, try declarationText(arena, given, one), false)) {
                .text => |text| text,
                else => continue,
            };
            if (std.mem.eql(u8, got, other)) return .{ .outcome = .passed };
        }
        return .{ .outcome = .written_differently, .got = got };
    }
    const matched = for (expected) |one| {
        if (std.mem.eql(u8, got, one)) break true;
        if (epsilon) |e| if (fuzzyEqual(got, one, e)) break true;
    } else false;
    if (!matched) return .{ .outcome = .written_differently, .got = got };
    if (std.mem.eql(u8, got, value)) return .{ .outcome = .passed };
    // Read again, it comes to itself.
    if (!try isValid(given, got)) return .{ .outcome = .written_differently, .got = try std.fmt.allocPrint(arena, "{s}, not read again", .{got}) };
    const again = switch (try computedOf(arena, markup, longhands, try declarationText(arena, given, got), false)) {
        .text => |text| text,
        else => return .{ .outcome = .written_differently, .got = try std.fmt.allocPrint(arena, "{s}, not computed again", .{got}) },
    };
    if (!std.mem.eql(u8, again, got)) return .{ .outcome = .written_differently, .got = try std.fmt.allocPrint(arena, "{s}, computed again {s}", .{ got, again }) };
    return .{ .outcome = .passed };
}

/// `test_math_used`: the value and the expected one each set alone on
/// `#target` (its own `style` attribute cleared), both other than the
/// property's value without them, and the same as each other.
fn checkMathUsed(arena: std.mem.Allocator, markup: *const Markup, value: []const u8, expected: []const u8) !Check {
    const property = properties.id("margin-left");
    const longhands = [_]properties.Id{property};
    const default = switch (try computedOf(arena, markup, &longhands, null, true)) {
        .text => |text| text,
        .needs_layout => return .{ .outcome = .needs_layout },
        .not_kept => return .{ .outcome = .not_kept },
    };
    if (!try isValid(property, value)) return .{ .outcome = .invalid };
    if (!try isValid(property, expected)) return .{ .outcome = .invalid, .got = "the expected value is not read" };
    const used = switch (try computedOf(arena, markup, &longhands, try declarationText(arena, property, value), true)) {
        .text => |text| text,
        .needs_layout => return .{ .outcome = .needs_layout },
        .not_kept => return .{ .outcome = .not_kept },
    };
    const wanted = switch (try computedOf(arena, markup, &longhands, try declarationText(arena, property, expected), true)) {
        .text => |text| text,
        .needs_layout => return .{ .outcome = .needs_layout },
        .not_kept => return .{ .outcome = .not_kept },
    };
    if (std.mem.eql(u8, used, default)) return .{ .outcome = .written_differently, .got = try std.fmt.allocPrint(arena, "{s}, the value without it", .{used}) };
    if (std.mem.eql(u8, wanted, default)) return .{ .outcome = .written_differently, .got = try std.fmt.allocPrint(arena, "the expected value comes to {s}, the value without it", .{wanted}) };
    if (!std.mem.eql(u8, used, wanted)) return .{ .outcome = .written_differently, .got = try std.fmt.allocPrint(arena, "{s}, the expected value {s}", .{ used, wanted }) };
    return .{ .outcome = .passed };
}

// --- the pages' own helpers ---------------------------------------------------------

fn readMarkup(arena: std.mem.Allocator, text: []const u8, find: Markup.Find) !*Markup {
    const markup = try arena.create(Markup);
    markup.* = try Markup.read(arena, text, find);
    return markup;
}

/// The frame of a page whose helper writes its markup into one: the
/// template literal the helper sets the frame's body's `innerHTML` to.
fn readFrame(arena: std.mem.Allocator, file: []const u8, text: []const u8) !?*const Frame {
    const entry = for (page_helpers) |e| {
        if (e.helper == .frame_computed and std.mem.eql(u8, e.file, file)) break e;
    } else return null;
    const definition = std.mem.indexOf(u8, text, try std.fmt.allocPrint(arena, "function {s}(", .{entry.name})) orelse return null;
    const marker = "innerHTML = `";
    const open = std.mem.indexOfPos(u8, text, definition, marker) orelse return null;
    const start = open + marker.len;
    const end = std.mem.indexOfScalarPos(u8, text, start, '`') orelse return null;
    const frame = try arena.create(Frame);
    frame.* = .{ .size = entry.frame, .template = text[start..end] };
    return frame;
}

/// utils.js's `any_initial_value`: an initial value a syntax takes.
fn anyInitialValue(syntax_text: []const u8) []const u8 {
    var parts = std.mem.splitScalar(u8, syntax_text, '|');
    var first = std.mem.trim(u8, parts.first(), " \t\r\n");
    if (std.mem.endsWith(u8, first, "+") or std.mem.endsWith(u8, first, "#")) first = first[0 .. first.len - 1];
    const table = [_]struct { []const u8, []const u8 }{
        .{ "*", "NULL" },
        .{ "<custom-ident>", "NULL" },
        .{ "<angle>", "0deg" },
        .{ "<color>", "rgb(0, 0, 0)" },
        .{ "<image>", "url(0)" },
        .{ "<url>", "url(0)" },
        .{ "<integer>", "0" },
        .{ "<length-percentage>", "0" },
        .{ "<length>", "0" },
        .{ "<number>", "0" },
        .{ "<percentage>", "0%" },
        .{ "<resolution>", "0dpi" },
        .{ "<time>", "0s" },
        .{ "<transform-function>", "matrix(0, 0, 0, 0, 0, 0)" },
        .{ "<transform-list>", "matrix(0, 0, 0, 0, 0, 0)" },
    };
    for (table) |row| if (std.mem.eql(u8, row[0], first)) return row[1];
    return first;
}

/// The page with utils.js's `generate_property` made an `@property`
/// rule before its sheet - the syntax, the initial value given or
/// `any_initial_value`'s, inherited or not - and `after` after it.
fn registeredPage(arena: std.mem.Allocator, markup: *const Markup, syntax_text: []const u8, initial: ?[]const u8, inherits: bool, after: []const u8) !Markup {
    var buffer: [512]u8 = undefined;
    var w = std.Io.Writer.fixed(&buffer);
    serialize.string(&w, syntax_text) catch return error.OutOfMemory;
    var page = markup.*;
    page.sheet = try std.fmt.allocPrint(arena, "@property {s} {{ syntax: {s}; inherits: {s}; initial-value: {s}; }}\n{s}\n{s}\n", .{
        registered_name,
        w.buffered(),
        if (inherits) "true" else "false",
        initial orelse anyInitialValue(syntax_text),
        markup.sheet,
        after,
    });
    return page;
}

/// The target's custom property `name` as getComputedStyle reads it, ""
/// when it has none; null when the page has no target.
fn customOf(arena: std.mem.Allocator, markup: *const Markup, target_style: []const u8, name: []const u8) !?[]const u8 {
    if (markup.target() == null) return null;
    var page = try Page.init(arena, markup, target_style);
    defer page.deinit();
    const style = page.target orelse return error.OutOfMemory;
    const group = style.custom;
    if (group.properties) |list| for (list[0..group.count]) |p| {
        if (std.mem.eql(u8, std.mem.span(p.name), name)) return try arena.dupe(u8, std.mem.span(p.value));
    };
    return "";
}

/// What registered-property-computation.html expects: a string,
/// `length_ref(v)` - what `min-height: v` computes to on `#ref` - or a
/// list of them joined; null for anything else.
fn expectedText(arena: std.mem.Allocator, call: Call, arg: Arg) anyerror!?[]const u8 {
    switch (arg) {
        .string => |s| return s,
        .length_ref => |value| {
            const ref = call.ref orelse return null;
            const property = properties.id("min-height");
            const longhands = [_]properties.Id{property};
            return switch (try computedOf(arena, ref, &longhands, try declarationText(arena, property, value), true)) {
                .text => |text| text,
                else => null,
            };
        },
        .joined => |j| {
            var out: std.ArrayList(u8) = .empty;
            for (j.items, 0..) |item, i| {
                if (i > 0) try out.appendSlice(arena, j.separator);
                try out.appendSlice(arena, (try expectedText(arena, call, item)) orelse return null);
            }
            return out.items;
        },
        else => return null,
    }
}

fn stringField(arg: Arg, name: []const u8) ?[]const u8 {
    const v = arg.field(name) orelse return null;
    return if (v == .string) v.string else null;
}

fn booleanField(arg: Arg, name: []const u8) bool {
    const v = arg.field(name) orelse return false;
    return v == .boolean and v.boolean;
}

fn sameText(arena: std.mem.Allocator, got: []const u8, expected: []const u8) !Check {
    if (std.mem.eql(u8, got, expected)) return .{ .outcome = .passed };
    return .{ .outcome = .written_differently, .got = if (got.len == 0) "(no value)" else try arena.dupe(u8, got) };
}

/// registered-property-computation.html's `test_computed_value(syntax,
/// value, expected)`: the property registered, not inherited,
/// `#divWithFontSizeSet { --prop-1:value; }` in a sheet after the
/// page's, the property's computed value on that element expected.
fn checkRegisteredComputed(arena: std.mem.Allocator, call: Call) !Check {
    const markup = call.markup orelse return .{ .outcome = .not_checked };
    const syntax_text = argString(call.args, 0) orelse return .{ .outcome = .not_checked };
    const value = argString(call.args, 1) orelse return .{ .outcome = .not_checked };
    if (call.args.len < 3) return .{ .outcome = .not_checked };
    const expected = (try expectedText(arena, call, call.args[2])) orelse return .{ .outcome = .not_checked };
    const rule = try std.fmt.allocPrint(arena, "#divWithFontSizeSet {{ {s}:{s}; }}", .{ registered_name, value });
    const page = try registeredPage(arena, markup, syntax_text, null, false, rule);
    const got = (try customOf(arena, &page, "", registered_name)) orelse return .{ .outcome = .not_checked };
    return sameText(arena, got, expected);
}

/// registered-property-initial.html's `test_initial_value(registration,
/// expected)`: the property registered as the object says and set
/// nowhere, its computed value on `#target`.
fn checkInitialValue(arena: std.mem.Allocator, call: Call) !Check {
    const markup = call.markup orelse return .{ .outcome = .not_checked };
    if (call.args.len < 2) return .{ .outcome = .not_checked };
    const registration = call.args[0];
    const syntax_text = stringField(registration, "syntax") orelse return .{ .outcome = .not_checked };
    const expected = argString(call.args, 1) orelse return .{ .outcome = .not_checked };
    const page = try registeredPage(arena, markup, syntax_text, stringField(registration, "initialValue"), booleanField(registration, "inherits"), "");
    const got = (try customOf(arena, &page, "", registered_name)) orelse return .{ .outcome = .not_checked };
    return sameText(arena, got, expected);
}

/// Its `test_substituted_value(registration, property, expected)`:
/// `property:var(--prop-1)` on `#target`, the property's computed value.
fn checkSubstitutedValue(arena: std.mem.Allocator, call: Call) !Check {
    const markup = call.markup orelse return .{ .outcome = .not_checked };
    if (call.args.len < 3) return .{ .outcome = .not_checked };
    const registration = call.args[0];
    const syntax_text = stringField(registration, "syntax") orelse return .{ .outcome = .not_checked };
    const name = argString(call.args, 1) orelse return .{ .outcome = .not_checked };
    const expected = argString(call.args, 2) orelse return .{ .outcome = .not_checked };
    const page = try registeredPage(arena, markup, syntax_text, stringField(registration, "initialValue"), booleanField(registration, "inherits"), "");
    const declaration = try std.fmt.allocPrint(arena, "{s}:var({s})", .{ name, registered_name });
    if (std.mem.startsWith(u8, name, "--")) {
        const got = (try customOf(arena, &page, declaration, name)) orelse return .{ .outcome = .not_checked };
        return sameText(arena, got, expected);
    }
    const given = properties.lookup(name) orelse return .{ .outcome = .unknown_property };
    const property = canonical(given);
    const longhands = try longhandsOf(arena, property);
    for (longhands) |longhand| if (!computed_text.kept(longhand)) return .{ .outcome = .not_kept };
    const got = switch (try computedOf(arena, &page, longhands, declaration, false)) {
        .text => |text| text,
        .needs_layout => return .{ .outcome = .needs_layout },
        .not_kept => return .{ .outcome = .not_kept },
    };
    return sameText(arena, got, expected);
}

/// The viewport units' pages' `test_computed_value(value, expected)`:
/// the helper's markup, the value put in, in a frame of the page's size,
/// its first `div`'s `height`.
fn checkFrameComputed(arena: std.mem.Allocator, call: Call) !Check {
    const frame = call.frame orelse return .{ .outcome = .not_checked };
    const value = argString(call.args, 0) orelse return .{ .outcome = .not_checked };
    const expected = argString(call.args, 1) orelse return .{ .outcome = .not_checked };
    const property = properties.id("height");
    if (!try isValid(property, value)) return .{ .outcome = .invalid };
    const filled = try std.mem.replaceOwned(u8, arena, frame.template, "${value}", value);
    var markup = try Markup.read(arena, filled, .{ .name = "div" });
    markup.viewport = frame.size;
    const longhands = [_]properties.Id{property};
    const got = switch (try computedOf(arena, &markup, &longhands, null, false)) {
        .text => |text| text,
        .needs_layout => return .{ .outcome = .needs_layout },
        .not_kept => return .{ .outcome = .not_kept },
    };
    return sameText(arena, got, expected);
}

/// An argument as the report writes it.
fn writeArg(arena: std.mem.Allocator, line: *std.ArrayList(u8), arg: Arg) error{OutOfMemory}!void {
    switch (arg) {
        .string => |s| try line.print(arena, "\"{s}\"", .{s}),
        .number => |s| try line.appendSlice(arena, s),
        .boolean => |b| try line.appendSlice(arena, if (b) "true" else "false"),
        .list => |items| {
            try line.appendSlice(arena, "[");
            for (items) |item| if (item == .string) try line.print(arena, "\"{s}\" ", .{item.string});
            try line.appendSlice(arena, "]");
        },
        .object => |fields| {
            try line.appendSlice(arena, "{");
            for (fields, 0..) |f, i| {
                if (i > 0) try line.appendSlice(arena, ", ");
                try line.print(arena, "{s}: ", .{f.name});
                try writeArg(arena, line, f.value);
            }
            try line.appendSlice(arena, "}");
        },
        .joined => |j| {
            try line.appendSlice(arena, "[");
            for (j.items, 0..) |item, i| {
                if (i > 0) try line.appendSlice(arena, ", ");
                try writeArg(arena, line, item);
            }
            try line.print(arena, "].join(\"{s}\")", .{j.separator});
        },
        .length_ref => |v| try line.print(arena, "length_ref(\"{s}\")", .{v}),
        .absent => try line.appendSlice(arena, "undefined"),
    }
}

/// The directories WPT's tests are read from, under its checkout.
const roots = [_][]const u8{ "css", "svg", "scroll-animations", "mathml" };

test "web-platform-tests: values read and written back" {
    if (test_options.wpt_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;

    // The scripts, in a fixed order.
    var files: std.ArrayList([]const u8) = .empty;
    for (roots) |root| {
        const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ test_options.wpt_dir, root });
        var dir = std.Io.Dir.cwd().openDir(io, path, .{ .iterate = true }) catch |err| switch (err) {
            error.FileNotFound => return error.SkipZigTest,
            else => return err,
        };
        defer dir.close(io);
        var walker = try dir.walk(gpa);
        defer walker.deinit();
        while (try walker.next(io)) |entry| {
            if (entry.kind != .file) continue;
            const name = entry.basename;
            if (!(std.mem.endsWith(u8, name, ".html") or std.mem.endsWith(u8, name, ".htm") or
                std.mem.endsWith(u8, name, ".svg") or std.mem.endsWith(u8, name, ".xht"))) continue;
            try files.append(arena, try std.fmt.allocPrint(arena, "{s}/{s}", .{ root, entry.path }));
        }
    }
    std.mem.sort([]const u8, files.items, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.less);

    var calls: std.ArrayList(Call) = .empty;
    var tally = Tally{};
    for (files.items) |file| {
        const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ test_options.wpt_dir, file });
        const text = try std.Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(4 << 20));
        const first = calls.items.len;
        try readCalls(arena, file, text, &calls, &tally);
        // The page the computed values are of, read once a file.
        var markup: ?*Markup = null;
        var ref: ?*Markup = null;
        var frame: ?*const Frame = null;
        for (calls.items[first..]) |*call| switch (call.helper) {
            .computed, .fuzzy_computed, .math_used, .initial_value, .substituted_value => {
                if (markup == null) markup = try readMarkup(arena, text, .{ .id = "target" });
                call.markup = markup;
            },
            // registered-property-computation.html's elements.
            .registered_computed => {
                if (markup == null) markup = try readMarkup(arena, text, .{ .id = "divWithFontSizeSet" });
                if (ref == null) ref = try readMarkup(arena, text, .{ .id = "ref" });
                call.markup = markup;
                call.ref = ref;
            },
            .frame_computed => {
                if (frame == null) frame = try readFrame(arena, file, text);
                call.frame = frame;
            },
            else => {},
        };
    }

    // Each call checked; the outcomes counted by helper.
    const helpers = @typeInfo(Helper).@"enum".fields.len;
    const outcomes = @typeInfo(Outcome).@"enum".fields.len;
    var counts: [helpers][outcomes]usize = @splat(@splat(0));
    var report: std.ArrayList(u8) = .empty;
    var unexpected: std.ArrayList(u8) = .empty;
    const known = try readKnown(arena);
    var known_failures: usize = 0;
    for (calls.items) |call| {
        const result = try check(arena, call);
        counts[@intFromEnum(call.helper)][@intFromEnum(result.outcome)] += 1;
        switch (result.outcome) {
            .passed, .not_checked, .not_kept => {},
            .unknown_property => if (call.args.len > 0 and call.args[0] == .string) {
                try report.print(arena, "unknown_property {s} [{s}]\n", .{ call.args[0].string, call.file });
            },
            else => {
                var line: std.ArrayList(u8) = .empty;
                try line.print(arena, "{s} {s}(", .{ @tagName(result.outcome), @tagName(call.helper) });
                for (call.args, 0..) |arg, i| {
                    if (i > 0) try line.appendSlice(arena, ", ");
                    try writeArg(arena, &line, arg);
                }
                try line.print(arena, ") -> {s}   [{s}]\n", .{ result.got, call.file });
                try report.appendSlice(arena, line.items);
                if (knownFailure(known, call.file, line.items)) {
                    known_failures += 1;
                } else try unexpected.appendSlice(arena, line.items);
            },
        }
    }

    std.debug.print("\nweb-platform-tests ({s}):\n", .{test_options.wpt_dir});
    std.debug.print("  {s:<24} {s:>6} {s:>6} {s:>7} {s:>7} {s:>7} {s:>7} {s:>7} {s:>7} {s:>7} {s:>7}\n", .{ "helper", "data", "script", "passed", "invalid", "valid", "written", "layout", "unknown", "notkept", "later" });
    inline for (@typeInfo(Helper).@"enum".fields, 0..) |field, h| {
        const c = counts[h];
        std.debug.print("  {s:<24} {d:>6} {d:>6} {d:>7} {d:>7} {d:>7} {d:>7} {d:>7} {d:>7} {d:>7} {d:>7}\n", .{
            field.name,
            tally.data[h],
            tally.worked_out[h],
            c[@intFromEnum(Outcome.passed)],
            c[@intFromEnum(Outcome.invalid)],
            c[@intFromEnum(Outcome.wrongly_valid)],
            c[@intFromEnum(Outcome.written_differently)],
            c[@intFromEnum(Outcome.needs_layout)],
            c[@intFromEnum(Outcome.unknown_property)],
            c[@intFromEnum(Outcome.not_kept)],
            c[@intFromEnum(Outcome.not_checked)],
        });
    }
    if (test_options.wpt_report.len > 0) {
        try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = test_options.wpt_report, .data = report.items });
        std.debug.print("  failures written to {s}\n", .{test_options.wpt_report});
    }
    std.debug.print("  {d} failures known (tests/wpt-known-failures.txt)\n", .{known_failures});
    for (known) |entry| if (!entry.used) {
        std.debug.print("  passed now, to be taken off the list: {s} {s}\n", .{ entry.file, entry.pattern });
    };
    if (unexpected.items.len > 0) {
        std.debug.print("  failures not on the list:\n{s}", .{unexpected.items});
        return error.TestUnexpectedResult;
    }
}

/// An entry of `wpt-known-failures.txt`.
const Known = struct {
    file: []const u8,
    pattern: []const u8,
    reason: []const u8,
    used: bool = false,
};

fn readKnown(arena: std.mem.Allocator) ![]Known {
    var list: std.ArrayList(Known) = .empty;
    var lines = std.mem.splitScalar(u8, @embedFile("wpt-known-failures.txt"), '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r ");
        if (line.len == 0 or line[0] == '#') continue;
        var fields = std.mem.splitScalar(u8, line, '\t');
        const file = fields.next() orelse continue;
        const pattern = fields.next() orelse continue;
        const reason = fields.rest();
        try list.append(arena, .{ .file = file, .pattern = pattern, .reason = reason });
    }
    return list.items;
}

/// Whether a failing call is one the list knows; the entry marked used.
fn knownFailure(known: []Known, file: []const u8, line: []const u8) bool {
    for (known) |*entry| {
        if (!std.mem.eql(u8, entry.file, file)) continue;
        if (std.mem.eql(u8, entry.pattern, "*") or std.mem.indexOf(u8, line, entry.pattern) != null) {
            entry.used = true;
            return true;
        }
    }
    return false;
}
