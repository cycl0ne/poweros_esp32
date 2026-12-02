// SPDX-License-Identifier: MIT
//! CSS counters as the walk meets them (CSS Lists 3): each element's
//! `counter-reset` makes counters, its `counter-increment` and
//! `counter-set` change them, and a list item steps `list-item` by one
//! where it names no step of its own. A counter an element makes is seen
//! by it, by what it holds and by its siblings after it, so it is kept
//! until the walk leaves the element's parent.
//!
//! And the counter styles a counter is written in: the ones CSS Counter
//! Styles 3 makes ready, as far as this module knows them; a name it
//! does not know is `decimal`, as CSS says.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;

pub const Error = memory_mod.Error;

const Counter = struct {
    name: []const u8,
    value: i32,
    /// The depth of the element that made it: it is given up when the
    /// walk leaves that element's parent.
    depth: u32,
};

pub const Counters = struct {
    memory: Memory,
    list: List(Counter) = .{},

    pub fn deinit(c: *Counters) void {
        c.list.deinit(c.memory);
    }

    /// What `generated` does to the counters, for an element at `depth`
    /// (its parent's depth plus one); `list_item` for a list item.
    pub fn apply(c: *Counters, generated: *const css.Generated, depth: u32, list_item: bool) Error!void {
        if (generated.counter_reset) |resets| {
            for (resets[0..generated.reset_count]) |r| {
                const name = mem.span(r.name);
                // A counter of the name the element's earlier sibling
                // made is replaced, not nested.
                if (c.findAt(name, depth)) |found| {
                    found.value = r.value;
                } else try c.list.append(c.memory, .{ .name = name, .value = r.value, .depth = depth });
            }
        }
        var stepped_list_item = false;
        if (generated.counter_increment) |steps| {
            for (steps[0..generated.increment_count]) |s| {
                const name = mem.span(s.name);
                if (mem.eql(u8, name, "list-item")) stepped_list_item = true;
                const counter = try c.innermostOrNew(name, depth);
                counter.value +%= s.value;
            }
        }
        if (list_item and !stepped_list_item) {
            const counter = try c.innermostOrNew("list-item", depth);
            counter.value +%= 1;
        }
        if (generated.counter_set) |sets| {
            for (sets[0..generated.set_count]) |s| {
                const counter = try c.innermostOrNew(mem.span(s.name), depth);
                counter.value = s.value;
            }
        }
    }

    /// The walk left an element at `depth`: the counters its children
    /// made are given up.
    pub fn leave(c: *Counters, depth: u32) void {
        while (c.list.len > 0 and c.list.items()[c.list.len - 1].depth > depth) c.list.len -= 1;
    }

    /// The innermost counter of `name`'s value; 0 where there is none.
    pub fn value(c: *const Counters, name: []const u8) i32 {
        var i = c.list.len;
        while (i > 0) {
            i -= 1;
            const k = c.list.items()[i];
            if (mem.eql(u8, k.name, name)) return k.value;
        }
        return 0;
    }

    /// Every counter of `name`, outermost first, each written in `style`
    /// and `separator` between them (`counters()`).
    pub fn writeAll(c: *const Counters, name: []const u8, style: []const u8, separator: []const u8, out: *Writer) void {
        var first = true;
        for (c.list.items()) |k| {
            if (!mem.eql(u8, k.name, name)) continue;
            if (!first) out.write(separator);
            first = false;
            format(style, k.value, out);
        }
        if (first) format(style, 0, out);
    }

    fn findAt(c: *Counters, name: []const u8, depth: u32) ?*Counter {
        var i = c.list.len;
        while (i > 0) {
            i -= 1;
            const k = &c.list.items()[i];
            if (k.depth < depth) return null;
            if (k.depth == depth and mem.eql(u8, k.name, name)) return k;
        }
        return null;
    }

    fn innermostOrNew(c: *Counters, name: []const u8, depth: u32) Error!*Counter {
        var i = c.list.len;
        while (i > 0) {
            i -= 1;
            const k = &c.list.items()[i];
            if (mem.eql(u8, k.name, name)) return k;
        }
        try c.list.append(c.memory, .{ .name = name, .value = 0, .depth = depth });
        return &c.list.items()[c.list.len - 1];
    }
};

/// Text written into a buffer of a fixed size; what does not fit is
/// dropped.
pub const Writer = struct {
    buffer: []u8,
    len: usize = 0,

    pub fn write(w: *Writer, text: []const u8) void {
        const n = @min(text.len, w.buffer.len - w.len);
        @memcpy(w.buffer[w.len..][0..n], text[0..n]);
        w.len += n;
    }

    pub fn written(w: *const Writer) []const u8 {
        return w.buffer[0..w.len];
    }

    fn char(w: *Writer, c: u21) void {
        var room: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(c, &room) catch return;
        w.write(room[0..n]);
    }
};

const Kind = enum { numeric, alphabetic, additive, cyclic, fixed_decimal };

/// Whether `style` is a symbol rather than a number: a marker of it is
/// the symbol and a space, not the number and a full stop.
pub fn isSymbolic(style: []const u8) bool {
    for ([_][]const u8{ "disc", "circle", "square", "disclosure-open", "disclosure-closed" }) |s| {
        if (mem.eql(u8, style, s)) return true;
    }
    return false;
}

/// A list item's marker in `style` at `value`: the counter's
/// representation and its suffix.
pub fn marker(style: []const u8, value: i32, out: *Writer) void {
    if (mem.eql(u8, style, "none")) return;
    format(style, value, out);
    out.write(if (isSymbolic(style)) " " else ". ");
}

/// `value` written in the counter style `style`.
pub fn format(style: []const u8, value: i32, out: *Writer) void {
    if (mem.eql(u8, style, "none")) return;
    if (mem.eql(u8, style, "disc")) return out.char(0x2022);
    if (mem.eql(u8, style, "circle")) return out.char(0x25E6);
    if (mem.eql(u8, style, "square")) return out.char(0x25AA);
    if (mem.eql(u8, style, "disclosure-open")) return out.char(0x25BE);
    if (mem.eql(u8, style, "disclosure-closed")) return out.char(0x25B8);
    if (mem.eql(u8, style, "decimal-leading-zero")) {
        if (value >= 0 and value < 10) out.write("0");
        return decimal(value, out);
    }
    if (mem.eql(u8, style, "lower-roman")) return roman(value, false, out);
    if (mem.eql(u8, style, "upper-roman")) return roman(value, true, out);
    if (mem.eql(u8, style, "lower-alpha") or mem.eql(u8, style, "lower-latin")) return alphabetic(value, 'a', 26, out);
    if (mem.eql(u8, style, "upper-alpha") or mem.eql(u8, style, "upper-latin")) return alphabetic(value, 'A', 26, out);
    if (mem.eql(u8, style, "lower-greek")) return greek(value, out);
    decimal(value, out);
}

fn decimal(value: i32, out: *Writer) void {
    var room: [12]u8 = undefined;
    out.write(std.fmt.bufPrint(&room, "{d}", .{value}) catch return);
}

/// An alphabetic style: a, b ... z, aa, ab ...; from 1 only, else
/// decimal.
fn alphabetic(value: i32, first: u8, letters: u32, out: *Writer) void {
    if (value < 1) return decimal(value, out);
    var digits: [8]u8 = undefined;
    var n: usize = 0;
    var v: u32 = @intCast(value);
    while (v > 0 and n < digits.len) {
        v -= 1;
        digits[n] = first + @as(u8, @intCast(v % letters));
        v /= letters;
        n += 1;
    }
    mem.reverse(u8, digits[0..n]);
    out.write(digits[0..n]);
}

fn greek(value: i32, out: *Writer) void {
    if (value < 1) return decimal(value, out);
    // α to ω without the final sigma.
    const letters = [_]u21{ 0x3B1, 0x3B2, 0x3B3, 0x3B4, 0x3B5, 0x3B6, 0x3B7, 0x3B8, 0x3B9, 0x3BA, 0x3BB, 0x3BC, 0x3BD, 0x3BE, 0x3BF, 0x3C0, 0x3C1, 0x3C3, 0x3C4, 0x3C5, 0x3C6, 0x3C7, 0x3C8, 0x3C9 };
    var digits: [8]u21 = undefined;
    var n: usize = 0;
    var v: u32 = @intCast(value);
    while (v > 0 and n < digits.len) {
        v -= 1;
        digits[n] = letters[v % letters.len];
        v /= letters.len;
        n += 1;
    }
    while (n > 0) {
        n -= 1;
        out.char(digits[n]);
    }
}

/// Roman numerals from 1 to 3999, else decimal.
fn roman(value: i32, upper: bool, out: *Writer) void {
    if (value < 1 or value > 3999) return decimal(value, out);
    const table = [_]struct { u32, []const u8 }{
        .{ 1000, "m" }, .{ 900, "cm" }, .{ 500, "d" }, .{ 400, "cd" }, .{ 100, "c" }, .{ 90, "xc" },
        .{ 50, "l" },   .{ 40, "xl" },  .{ 10, "x" },  .{ 9, "ix" },   .{ 5, "v" },   .{ 4, "iv" },
        .{ 1, "i" },
    };
    var v: u32 = @intCast(value);
    for (table) |entry| {
        while (v >= entry[0]) {
            v -= entry[0];
            if (upper) {
                var room: [2]u8 = undefined;
                out.write(std.ascii.upperString(room[0..entry[1].len], entry[1]));
            } else out.write(entry[1]);
        }
    }
}

test "counter styles and markers" {
    const t = std.testing;
    var room: [32]u8 = undefined;
    const cases = [_]struct { []const u8, i32, []const u8 }{
        .{ "decimal", 7, "7. " },          .{ "lower-roman", 14, "xiv. " }, .{ "upper-roman", 1999, "MCMXCIX. " },
        .{ "lower-alpha", 28, "ab. " },    .{ "upper-alpha", 1, "A. " },    .{ "disc", 3, "\u{2022} " },
        .{ "lower-greek", 25, "αα. " },    .{ "unknown", -3, "-3. " },      .{ "decimal-leading-zero", 5, "05. " },
        .{ "none", 1, "" },
    };
    for (cases) |case| {
        var w = Writer{ .buffer = &room };
        marker(case[0], case[1], &w);
        try t.expectEqualStrings(case[2], w.written());
    }
}

test "counters made, stepped and given up as the walk goes" {
    const t = std.testing;
    var c = Counters{ .memory = memory_mod.test_memory };
    defer c.deinit();
    const reset = [_]css.Counter{.{ .name = "list-item", .value = 0 }};
    // <ol> at depth 1 resets list-item; two <li> at depth 2.
    try c.apply(&.{ .reset_count = 1, .counter_reset = &reset }, 1, false);
    try c.apply(&.{}, 2, true);
    try t.expectEqual(@as(i32, 1), c.value("list-item"));
    c.leave(2);
    try c.apply(&.{}, 2, true);
    try t.expectEqual(@as(i32, 2), c.value("list-item"));
    // A nested <ol> in the second item.
    try c.apply(&.{ .reset_count = 1, .counter_reset = &reset }, 3, false);
    try c.apply(&.{}, 4, true);
    var room: [32]u8 = undefined;
    var w = Writer{ .buffer = &room };
    c.writeAll("list-item", "decimal", ".", &w);
    try t.expectEqualStrings("2.1", w.written());
    c.leave(2);
    try t.expectEqual(@as(i32, 2), c.value("list-item"));
    c.leave(0);
    try t.expectEqual(@as(i32, 0), c.value("list-item"));
}
