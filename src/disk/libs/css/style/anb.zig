// SPDX-License-Identifier: MIT
//! The An+B microsyntax (CSS Syntax 3, "the An+B microsyntax"): what
//! `:nth-child()` and its kin take - `odd`, `even`, `3`, `2n+1`,
//! `-n + 3` - read from component values.
//!
//! The tokenizer has made `2n-1` a dimension whose unit is `n-1`, `-n-1`
//! an ident, and `+n` a delim and an ident; the grammar takes them apart
//! again. Names are read decoded, so `\6E` is an `n` too and a digit can
//! be escaped; a `+` must stand right before the `n` it signs.

const std = @import("std");
const syntax = @import("syntax.zig");

/// An element matches when it is the (A×n + B)th for some n ≥ 0.
pub const AnB = struct { a: i32, b: i32 };

/// The An+B a range of values is, white space around it passed over;
/// null when it is none.
pub fn parse(values: *const syntax.Values, range: syntax.Range) ?AnB {
    var cursor = syntax.Cursor.of(values, range);
    cursor.skipWhitespace();
    if (cursor.done()) return null;
    const first = cursor.value();
    cursor.skip();
    const result: AnB = switch (first.kind) {
        .number => if (first.flags.integer) .{ .a = 0, .b = toInt(first.number) } else return null,
        .dimension => dimension: {
            if (!first.flags.integer) return null;
            break :dimension afterN(&cursor, toInt(first.number), values.string(first.value)) orelse return null;
        },
        .ident => ident: {
            const name = values.string(first.value);
            if (std.ascii.eqlIgnoreCase(name, "odd")) break :ident .{ .a = 2, .b = 1 };
            if (std.ascii.eqlIgnoreCase(name, "even")) break :ident .{ .a = 2, .b = 0 };
            if (name.len > 0 and name[0] == '-') break :ident afterN(&cursor, -1, name[1..]) orelse return null;
            break :ident afterN(&cursor, 1, name) orelse return null;
        },
        .delim => plus: {
            if (!isDelim(values, first, '+') or cursor.kind() != .ident) return null;
            const name = values.string(cursor.value().value);
            cursor.skip();
            break :plus afterN(&cursor, 1, name) orelse return null;
        },
        else => return null,
    };
    cursor.skipWhitespace();
    if (!cursor.done()) return null;
    return result;
}

/// The rest of an An+B whose A is read, from the unit or name that holds
/// its `n`: `n` and a B or none; `n-` and a B without a sign, which is
/// taken away; `n-` and digits, which are B taken away.
fn afterN(cursor: *syntax.Cursor, a: i32, unit: []const u8) ?AnB {
    if (unit.len == 0 or (unit[0] != 'n' and unit[0] != 'N')) return null;
    const rest = unit[1..];
    if (rest.len == 0) {
        cursor.skipWhitespace();
        switch (cursor.kind()) {
            .eof => return .{ .a = a, .b = 0 },
            .number => {
                const number = cursor.value();
                if (!number.flags.integer or !signed(cursor.values, number)) return null;
                cursor.skip();
                return .{ .a = a, .b = toInt(number.number) };
            },
            .delim => {
                const sign = cursor.value();
                const minus = isDelim(cursor.values, sign, '-');
                if (!minus and !isDelim(cursor.values, sign, '+')) return null;
                cursor.skip();
                const b = signless(cursor) orelse return null;
                return .{ .a = a, .b = if (minus) -b else b };
            },
            else => return null,
        }
    }
    if (rest[0] != '-') return null;
    if (rest.len == 1) return .{ .a = a, .b = -(signless(cursor) orelse return null) };
    var b: i64 = 0;
    for (rest[1..]) |c| {
        if (c < '0' or c > '9') return null;
        b = @min(b * 10 + (c - '0'), std.math.maxInt(i32));
    }
    return .{ .a = a, .b = @intCast(-b) };
}

/// An integer written without a sign, after white space.
fn signless(cursor: *syntax.Cursor) ?i32 {
    cursor.skipWhitespace();
    if (cursor.kind() != .number) return null;
    const number = cursor.value();
    if (!number.flags.integer or signed(cursor.values, number)) return null;
    cursor.skip();
    return toInt(number.number);
}

/// Whether a number is written with a sign.
fn signed(values: *const syntax.Values, number: *const syntax.Value) bool {
    const c = values.text[number.from];
    return c == '+' or c == '-';
}

fn isDelim(values: *const syntax.Values, value: *const syntax.Value, char: u8) bool {
    return value.kind == .delim and values.text[value.from] == char;
}

fn toInt(number: f64) i32 {
    return @intFromFloat(std.math.clamp(number, std.math.minInt(i32), std.math.maxInt(i32)));
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = @import("memory.zig").test_memory;

fn expectAnB(text: []const u8, expected: ?AnB) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    try testing.expectEqual(expected, parse(&values, values.all()));
}

test "the forms of An+B" {
    try expectAnB("odd", .{ .a = 2, .b = 1 });
    try expectAnB(" EVEN ", .{ .a = 2, .b = 0 });
    try expectAnB("-n+3", .{ .a = -1, .b = 3 });
    try expectAnB("2n- 1", .{ .a = 2, .b = -1 });
    try expectAnB("+n - 2", .{ .a = 1, .b = -2 });
    try expectAnB("\\6E-1", .{ .a = 1, .b = -1 });
    try expectAnB("+ n", null);
    try expectAnB("2n + -1", null);
    try expectAnB("99999999999n", .{ .a = std.math.maxInt(i32), .b = 0 });
}
