// SPDX-License-Identifier: MIT
//! Custom properties (CSS Variables 1) and their registration
//! (`@property`, CSS Properties and Values 1).
//!
//! A custom property's value is text: the tokens as written, which
//! `var()` puts where it stands. So substitution works on text. A
//! declaration's value is copied up to each `var()` and `env()`, the
//! value they name put in its place, and where the last token before
//! and the first one put in would run together (`1` and `px`), `/**/`
//! goes between them, as CSS Syntax 3 serializes tokens: what is read
//! again is the same tokens.
//!
//! A value that names a custom property in a cycle - itself, or one that
//! leads back to it - is invalid at computed-value time, the cycle's
//! properties too. The caller's `Resolver` answers each name, working
//! the property out first when it has not yet, and so finds the cycles.
//!
//! A registered property (`@property`) takes only what its syntax allows
//! (`<length>`, `<color>+`, `auto | <number>` ...), inherits or not as
//! it says, and has its initial value; its value is computed as the
//! syntax's types are (`cascade.zig` does that).

const std = @import("std");
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const tokens = @import("tokens.zig");
const grammar = @import("grammar.zig");
const values_module = @import("values.zig");
const properties = @import("properties.zig");

pub const Error = error{OutOfMemory};

// --- what a value starts and ends with --------------------------------------------

/// A token as it matters to the one beside it: CSS Syntax 3's table of
/// the pairs that need a comment between them.
pub const Edge = enum(u8) {
    none,
    ident,
    function,
    url,
    bad_url,
    at_keyword,
    hash,
    number,
    percentage,
    dimension,
    cdc,
    open_paren,
    minus,
    number_sign,
    at_sign,
    full_stop,
    plus,
    solidus,
    asterisk,
    percent_sign,
    other,

    pub fn of(token: *const syntax.Value, text: []const u8, pool: []const u8) Edge {
        return switch (token.kind) {
            .ident => .ident,
            .function => .function,
            .url => .url,
            .bad_url => .bad_url,
            .at_keyword => .at_keyword,
            .hash => .hash,
            .number => .number,
            .percentage => .percentage,
            .dimension => .dimension,
            .cdc => .cdc,
            .open_paren => .open_paren,
            .whitespace => .none,
            .delim => switch (token.value.slice(text, pool)[0]) {
                '-' => .minus,
                '#' => .number_sign,
                '@' => .at_sign,
                '.' => .full_stop,
                '+' => .plus,
                '/' => .solidus,
                '*' => .asterisk,
                '%' => .percent_sign,
                else => .other,
            },
            else => .other,
        };
    }
};

/// Whether `/**/` must go between two tokens so that they are read as
/// two again.
pub fn needsComment(left: Edge, right: Edge) bool {
    const word = [_]Edge{ .ident, .function, .url, .bad_url, .minus, .number, .percentage, .dimension, .cdc };
    return switch (left) {
        .ident => contains(&word, right) or right == .open_paren,
        .at_keyword, .hash, .dimension => contains(&word, right),
        .number_sign, .minus => contains(word[0..8], right),
        .number => switch (right) {
            .ident, .function, .url, .bad_url, .number, .percentage, .dimension, .percent_sign => true,
            else => false,
        },
        .at_sign => switch (right) {
            .ident, .function, .url, .bad_url, .minus, .cdc => true,
            else => false,
        },
        .full_stop, .plus => right == .number or right == .percentage or right == .dimension,
        .solidus => right == .asterisk,
        else => false,
    };
}

fn contains(list: []const Edge, edge: Edge) bool {
    return std.mem.indexOfScalar(Edge, list, edge) != null;
}

/// A custom property's value: its text, and the kinds of its first and
/// last tokens, for the comments substitution may need.
pub const Value = struct {
    text: []const u8,
    first: Edge = .none,
    last: Edge = .none,
};

/// The value of `text`, its edges found.
pub fn valueOf(memory: Memory, text: []const u8) Error!Value {
    var values = syntax.read(memory, text, .{}) catch return error.OutOfMemory;
    defer values.deinit(memory);
    return .{ .text = text, .first = firstEdge(&values, 0, @intCast(text.len)), .last = lastEdge(&values, 0, @intCast(text.len)) };
}

/// `valueOf`, `text` read into `room`, whose memory is kept from one
/// text to the next (`Room`).
pub fn valueIn(memory: Memory, room: *Room, text: []const u8) Error!Value {
    const values = try room.read(memory, text);
    return .{ .text = text, .first = firstEdge(values, 0, @intCast(text.len)), .last = lastEdge(values, 0, @intCast(text.len)) };
}

/// Memory a text is read into, and what substitution writes, kept from
/// one value to the next: values worked out one after another take
/// none of their own. One for each depth of `substitute`'s callers.
pub const Room = struct {
    values: syntax.Values = .{ .text = "" },
    out: List(u8) = .{},

    pub fn deinit(room: *Room, memory: Memory) void {
        room.values.deinit(memory);
        room.out.deinit(memory);
    }

    /// `text`'s values, read over the ones before.
    fn read(room: *Room, memory: Memory, text: []const u8) Error!*const syntax.Values {
        room.values.text = text;
        room.values.list.clear();
        room.values.pool.clear();
        syntax.readSpan(memory, &room.values, 0, text.len, .{}) catch return error.OutOfMemory;
        return &room.values;
    }

    /// Memory given back where a text made it large: a long value, a
    /// `data:` URL, is not kept for the next.
    pub fn trim(room: *Room, memory: Memory) void {
        if (room.out.room.len > 1 << 12) room.out.deinit(memory);
        if (room.values.list.room.len > 1 << 8 or room.values.pool.room.len > 1 << 12) room.values.deinit(memory);
    }
};

fn isBlock(kind: syntax.Kind) bool {
    return switch (kind) {
        .function, .open_paren, .open_square, .open_curly => true,
        else => false,
    };
}

/// The kind of the first token that starts in the text from `from` to
/// `to`; none when it starts with white space or is empty.
fn firstEdge(values: *const syntax.Values, from: u32, to: u32) Edge {
    for (values.items()) |*v| {
        if (v.from < from) continue;
        if (v.from >= to) break;
        return Edge.of(v, values.text, values.pool.items());
    }
    return .none;
}

/// The kind of the last token of the text from `from` to `to`: a closing
/// bracket (`.other`) when a block or function closes at its end.
fn lastEdge(values: *const syntax.Values, from: u32, to: u32) Edge {
    var last: ?*const syntax.Value = null;
    for (values.items()) |*v| {
        if (v.from < from) continue;
        if (v.from >= to) break;
        if (isBlock(v.kind) and v.to == to and !v.flags.unclosed) return .other;
        last = v;
    }
    const v = last orelse return .none;
    if (isBlock(v.kind) and v.to <= to and !v.flags.unclosed) return .other;
    return Edge.of(v, values.text, values.pool.items());
}

/// White space trimmed from both ends: a custom property's value as
/// CSS Variables 1 keeps it.
pub fn trim(text: []const u8) []const u8 {
    return std.mem.trim(u8, text, " \t\n");
}

// --- substitution -------------------------------------------------------------------

/// The deepest text is substituted at: a declaration's value at 0, the
/// value a `var()` in it names and the fallback of a `var()` or `env()`
/// in it at 1, and so on - references and fallbacks counted together. A
/// `var()` or `env()` whose value or fallback would stand deeper is
/// invalid at computed-value time, and so is the value it is in and
/// what leads to that. Each level takes stack - the cascade's own, for
/// the value a `var()` names - and 32, the bound the library sets on
/// every nesting, keeps it in its bounds.
pub const max_depth = 32;

/// The most text one substitution makes. CSS Variables 1 has a UA set a
/// bound on what a `var()` expands to: values that each name the one
/// before twice double at every step (the "billion laughs"). One that
/// would be longer is invalid at computed-value time. WebKit counts 65536
/// tokens; substitution here works on text, so it is bytes: 1 MiB, which
/// a big `data:` URL in a custom property still fits in.
pub const max_length = 1 << 20;

/// What `var()` and `env()` name.
pub const Resolver = struct {
    context: *anyopaque,
    /// The computed value of a custom property; null when it has none
    /// (the guaranteed-invalid value), as for one in a cycle. `depth` is
    /// how deep the `var()` stands: the value it names is substituted one
    /// deeper.
    variable: *const fn (context: *anyopaque, name: []const u8, depth: u32) Error!?Value,
    /// An environment variable's value; null for one not known.
    environment: *const fn (context: *anyopaque, name: []const u8) ?Value = defaultEnvironment,
    /// The value of the styled element's attribute of no namespace named
    /// `name`, for `attr()` (CSS Values 5's 7.7, 1.47); null for one it
    /// does not have. Null where no element is styled: `attr()` is then
    /// left as it is written.
    attribute: ?*const fn (context: *anyopaque, name: []const u8) ?[]const u8 = null,
};

/// The environment variables of a screen with square corners and no
/// keyboard over it: each inset 0.
pub fn defaultEnvironment(context: *anyopaque, name: []const u8) ?Value {
    _ = context;
    const known = [_][]const u8{
        "safe-area-inset-top",     "safe-area-inset-right",     "safe-area-inset-bottom",     "safe-area-inset-left",
        "safe-area-max-inset-top", "safe-area-max-inset-right", "safe-area-max-inset-bottom", "safe-area-max-inset-left",
    };
    for (known) |k| if (std.mem.eql(u8, k, name)) return .{ .text = "0px", .first = .dimension, .last = .dimension };
    return null;
}

/// Text written out with the comments that keep its tokens apart.
const Writer = struct {
    memory: Memory,
    out: *List(u8),
    last: Edge = .none,
    /// What was written would have gone past `max_length`.
    too_long: bool = false,

    fn raw(w: *Writer, text: []const u8, first: Edge, last: Edge) Error!void {
        if (text.len == 0) return;
        if (needsComment(w.last, first)) try w.bytes("/**/");
        try w.bytes(text);
        w.last = last;
    }

    fn bytes(w: *Writer, text: []const u8) Error!void {
        if (w.out.len + text.len > max_length) {
            w.too_long = true;
            return;
        }
        if (!w.out.appendSlice(w.memory, text)) return error.OutOfMemory;
    }
};

/// `text` with each `var()` and `env()` replaced by what it names, or
/// its fallback, into `out`; false when one names nothing and has no
/// fallback, or the substitution goes deeper than `max_depth` or makes
/// more than `max_length` - the declaration is then invalid at
/// computed-value time. `depth` is how deep `text` itself stands: 0 for
/// a declaration's value.
pub fn substitute(memory: Memory, text: []const u8, resolver: Resolver, out: *List(u8), depth: u32) Error!bool {
    if (!mayName(text)) {
        // Nothing to put in: the text as it is.
        var w = Writer{ .memory = memory, .out = out };
        try w.bytes(text);
        return !w.too_long;
    }
    var values = syntax.read(memory, text, .{}) catch return error.OutOfMemory;
    defer values.deinit(memory);
    var w = Writer{ .memory = memory, .out = out };
    const ok = try substituteRange(&values, values.all(), 0, @intCast(text.len), resolver, &w, depth);
    return ok and !w.too_long;
}

/// `substitute` into `room.out`, emptied first, `text` read into
/// `room`: a resolver that substitutes again inside takes another room.
pub fn substituteIn(memory: Memory, room: *Room, text: []const u8, resolver: Resolver, depth: u32) Error!bool {
    room.out.clear();
    var w = Writer{ .memory = memory, .out = &room.out };
    if (!mayName(text)) {
        // Nothing to put in: the text as it is.
        try w.bytes(text);
        return !w.too_long;
    }
    const values = try room.read(memory, text);
    const ok = try substituteRange(values, values.all(), 0, @intCast(text.len), resolver, &w, depth);
    return ok and !w.too_long;
}

/// The text from `from` to `to`, the values `range` within it, `depth`
/// deep.
fn substituteRange(values: *const syntax.Values, range: syntax.Range, from: u32, to: u32, resolver: Resolver, w: *Writer, depth: u32) Error!bool {
    if (w.too_long) return false;
    const items = values.items();
    var at = from;
    var i = range.start;
    while (i < range.end) {
        const v = &items[i];
        if (v.kind == .function and (isSubstitution(values.string(v.value)) or (resolver.attribute != null and isAttr(values.string(v.value))))) {
            // What it names and its fallback stand one deeper.
            if (depth >= max_depth) return false;
            try copyText(values, at, v.from, w);
            if (!try substituteCall(values, i, resolver, w, depth)) return false;
            at = v.to;
            i = v.end;
            continue;
        }
        i += 1;
    }
    try copyText(values, at, to, w);
    return true;
}

/// Whether `text` may hold a `var()` or `env()`: a function token is its
/// name and a `(` after it, so one of them is `var(` or `env(` written
/// out in any case, or its name has an escape in it.
fn mayName(text: []const u8) bool {
    if (std.mem.indexOfScalar(u8, text, '\\') != null) return true;
    var at: usize = 3;
    while (std.mem.indexOfScalarPos(u8, text, at, '(')) |paren| : (at = paren + 1) {
        const name = text[paren - 3 .. paren];
        if (std.ascii.eqlIgnoreCase(name, "var") or std.ascii.eqlIgnoreCase(name, "env")) return true;
        if (paren >= 4 and isAttr(text[paren - 4 .. paren])) return true;
    }
    return false;
}

fn isSubstitution(name: []const u8) bool {
    return std.ascii.eqlIgnoreCase(name, "var") or std.ascii.eqlIgnoreCase(name, "env");
}

/// `attr()` (1.47).
pub fn isAttr(name: []const u8) bool {
    return std.ascii.eqlIgnoreCase(name, "attr");
}

/// Whether a text may have an `attr()` in it (1.47): `attr(` in any
/// case, or an escape, which may spell one.
pub fn mentionsAttr(text: []const u8) bool {
    if (std.mem.indexOfScalar(u8, text, '\\') != null) return true;
    var at: usize = 4;
    while (std.mem.indexOfScalarPos(u8, text, at, '(')) |paren| : (at = paren + 1) {
        if (isAttr(text[paren - 4 .. paren])) return true;
    }
    return false;
}

/// Whether a range has an `attr()` in it, at any depth (1.47).
pub fn hasAttr(values: *const syntax.Values, range: syntax.Range) bool {
    const items = values.items();
    var i = range.start;
    while (i < range.end) : (i += 1) {
        if (items[i].kind == .function and isAttr(values.string(items[i].value))) return true;
    }
    return false;
}

/// Text written as it is, from `from` to `to`; its edges are those of
/// the tokens there.
fn copyText(values: *const syntax.Values, from: u32, to: u32, w: *Writer) Error!void {
    if (to <= from) return;
    try w.raw(values.text[from..to], firstEdge(values, from, to), lastEdge(values, from, to));
}

/// One `var()` or `env()`, `depth` deep.
fn substituteCall(values: *const syntax.Values, index: u32, resolver: Resolver, w: *Writer, depth: u32) Error!bool {
    const items = values.items();
    const call = &items[index];
    if (isAttr(values.string(call.value))) return substituteAttr(values, index, resolver, w, depth);
    const is_var = std.ascii.eqlIgnoreCase(values.string(call.value), "var");
    const inner = syntax.inside(values, index);
    var cursor = syntax.Cursor.of(values, inner);
    cursor.skipWhitespace();
    if (cursor.kind() != .ident) return false;
    const name = values.string(cursor.value().value);
    if (is_var and !syntax.isCustomName(name)) return false;
    cursor.skip();
    cursor.skipWhitespace();
    // env()'s indices (`env(name 1 2)`) are for two-dimensional
    // variables, of which none is known.
    if (!is_var) while (cursor.kind() == .number) {
        cursor.skip();
        cursor.skipWhitespace();
    };
    const has_fallback = cursor.kind() == .comma;
    if (!has_fallback and !cursor.done()) return false;
    const found: ?Value = if (is_var) try resolver.variable(resolver.context, name, depth) else resolver.environment(resolver.context, name);
    if (found) |value| {
        try w.raw(value.text, value.first, value.last);
        return true;
    }
    if (!has_fallback) return false;
    cursor.skip();
    return substituteFallback(values, inner, cursor.at, resolver, w, depth);
}

/// A `var()`'s, `env()`'s or `attr()`'s fallback, from `after` (past
/// its comma) to the end of `inner`, the call's arguments.
fn substituteFallback(values: *const syntax.Values, inner: syntax.Range, after: u32, resolver: Resolver, w: *Writer, depth: u32) Error!bool {
    const items = values.items();
    // The fallback: everything after the comma, white space at its ends
    // left off.
    var start = after;
    while (start < inner.end and items[start].kind == .whitespace) start += 1;
    var end = inner.end;
    var last_value: ?u32 = null;
    var j = start;
    while (j < inner.end) {
        if (items[j].kind != .whitespace) last_value = j;
        j = items[j].end;
    }
    if (last_value == null) return true; // an empty fallback: nothing
    // A fallback that is a {} block alone is what the block holds (CSS
    // Values 5's commas in function arguments: `var(--a, {1px, 2px})`).
    if (last_value.? == start and items[start].kind == .open_curly) {
        const block = syntax.inside(values, start);
        var first = block.start;
        while (first < block.end and items[first].kind == .whitespace) first += 1;
        var last: ?u32 = null;
        var k = first;
        while (k < block.end) {
            if (items[k].kind != .whitespace) last = k;
            k = items[k].end;
        }
        const final = last orelse return true;
        return substituteRange(values, .{ .start = first, .end = items[final].end }, items[first].from, items[final].to, resolver, w, depth + 1);
    }
    end = items[last_value.?].end;
    const from = items[start].from;
    const to = items[last_value.?].to;
    return substituteRange(values, .{ .start = start, .end = end }, from, to, resolver, w, depth + 1);
}

/// What an `attr()` reads its attribute as (1.47): a `<string>` where
/// it names no type (or `raw-string`), the syntax `type()` names, or a
/// number in the unit it names.
const AttrType = union(enum) { string, typed: []const u8, unit: []const u8 };

/// One `attr()` (CSS Values 5's 7.7, 1.47), `depth` deep: the styled
/// element's attribute's value - a string where it names no type, else
/// read as its type, which it must be -, else its fallback; with none,
/// an empty string where it names no type, else nothing (invalid at
/// computed-value time). What an attribute's value holds is not
/// substituted again.
fn substituteAttr(values: *const syntax.Values, index: u32, resolver: Resolver, w: *Writer, depth: u32) Error!bool {
    const items = values.items();
    const inner = syntax.inside(values, index);
    var cursor = syntax.Cursor.of(values, inner);
    cursor.skipWhitespace();
    if (cursor.kind() != .ident) return false;
    const name = values.string(cursor.value().value);
    cursor.skip();
    cursor.skipWhitespace();
    var kind: AttrType = .string;
    if (!cursor.done() and cursor.kind() != .comma) {
        const v = cursor.value();
        switch (v.kind) {
            .function => {
                if (!std.ascii.eqlIgnoreCase(values.string(v.value), "type")) return false;
                const open = std.mem.indexOfScalarPos(u8, values.text, v.from, '(') orelse return false;
                if (v.to <= open + 1 or v.flags.unclosed) return false;
                kind = .{ .typed = values.text[open + 1 .. v.to - 1] };
            },
            .ident => {
                const word = values.string(v.value);
                if (!std.ascii.eqlIgnoreCase(word, "raw-string")) {
                    const unit = values_module.unitOf(word) orelse return false;
                    _ = unit;
                    kind = .{ .unit = word };
                }
            },
            .delim => {
                if (values.text[v.from] != '%') return false;
                kind = .{ .unit = "%" };
            },
            else => return false,
        }
        cursor.skip();
        cursor.skipWhitespace();
    }
    const has_fallback = cursor.kind() == .comma;
    if (!has_fallback and !cursor.done()) return false;
    const read = resolver.attribute orelse return false;
    if (read(resolver.context, name)) |text| {
        if (try writeAttr(w, kind, text)) return true;
    }
    if (!has_fallback) {
        if (kind != .string) return false;
        try w.raw("\"\"", .other, .other);
        return true;
    }
    cursor.skip();
    _ = items;
    return substituteFallback(values, inner, cursor.at, resolver, w, depth);
}

/// An attribute's value written as an `attr()` reads it (1.47); false
/// where it is not of its type.
fn writeAttr(w: *Writer, kind: AttrType, text: []const u8) Error!bool {
    const m = w.memory;
    switch (kind) {
        .string => {
            var quoted: List(u8) = .{};
            defer quoted.deinit(m);
            if (!quoted.append(m, '"')) return error.OutOfMemory;
            for (text) |c| {
                const ok = switch (c) {
                    '"', '\\' => quoted.append(m, '\\') and quoted.append(m, c),
                    '\n' => quoted.appendSlice(m, "\\a "),
                    0 => quoted.appendSlice(m, "\u{FFFD}"),
                    else => quoted.append(m, c),
                };
                if (!ok) return error.OutOfMemory;
            }
            if (!quoted.append(m, '"')) return error.OutOfMemory;
            try w.raw(quoted.items(), .other, .other);
            return true;
        },
        .unit => |unit| {
            var values = syntax.read(m, text, .{}) catch return error.OutOfMemory;
            defer values.deinit(m);
            var cursor = syntax.Cursor.of(&values, values.all());
            cursor.skipWhitespace();
            if (cursor.done() or cursor.kind() != .number) return false;
            const number = cursor.value();
            const written = values.text[number.from..number.to];
            cursor.skip();
            cursor.skipWhitespace();
            if (!cursor.done()) return false;
            // A number then its unit: one dimension (or percentage), as
            // `1e3` and `px` make `1e3px`.
            try w.raw(written, .number, .number);
            w.last = .none;
            try w.bytes(unit);
            w.last = if (unit[0] == '%') .percentage else .dimension;
            return true;
        },
        .typed => |written| {
            var syntax_of = (try parseSyntax(m, written)) orelse return false;
            defer syntax_of.deinit(m);
            var values = syntax.read(m, text, .{}) catch return error.OutOfMemory;
            defer values.deinit(m);
            const trimmed = trim(text);
            if (trimmed.len == 0 and !syntax_of.universal) return false;
            // No `var()`, `env()` nor `attr()` in it: what it holds is
            // taken as it is, not substituted (CSS Values 5's
            // attr-tainting, kept simple).
            for (values.items()) |*v| if (v.kind == .function and (isSubstitution(values.string(v.value)) or isAttr(values.string(v.value)))) return false;
            var store: grammar.Store = .{};
            defer store.deinit(m);
            if (!try matchesSyntax(m, &syntax_of, &values, values.all(), &store, properties.grammars)) return false;
            const from: u32 = @intCast(std.mem.indexOf(u8, text, trimmed) orelse 0);
            const to: u32 = from + @as(u32, @intCast(trimmed.len));
            try w.raw(trimmed, firstEdge(&values, from, to), lastEdge(&values, from, to));
            return true;
        },
    }
}

// --- names --------------------------------------------------------------------------

/// Custom property names, each given a number of its own: the cascade's
/// table, so that a property is an index wherever it is declared.
pub const Names = struct {
    memory: Memory,
    /// The names by number, each copied.
    list: List([]const u8) = .{},
    /// Open addressing: a number plus one, 0 for an empty slot.
    slots: []u32 = &.{},

    pub fn deinit(names: *Names) void {
        for (names.list.items()) |name| names.memory.free(u8, @constCast(name));
        names.list.deinit(names.memory);
        names.memory.free(u32, names.slots);
        names.* = .{ .memory = names.memory };
    }

    pub fn find(names: *const Names, name: []const u8) ?u32 {
        if (names.slots.len == 0) return null;
        const mask = names.slots.len - 1;
        var at = hash(name) & mask;
        while (true) : (at = (at + 1) & mask) {
            const slot = names.slots[at];
            if (slot == 0) return null;
            if (std.mem.eql(u8, names.list.items()[slot - 1], name)) return slot - 1;
        }
    }

    pub fn intern(names: *Names, name: []const u8) Error!u32 {
        if (names.find(name)) |n| return n;
        if ((names.list.len + 1) * 2 > names.slots.len) try names.grow();
        const copy = names.memory.alloc(u8, name.len) orelse return error.OutOfMemory;
        @memcpy(copy, name);
        if (!names.list.append(names.memory, copy)) {
            names.memory.free(u8, copy);
            return error.OutOfMemory;
        }
        const number: u32 = @intCast(names.list.len - 1);
        names.place(number);
        return number;
    }

    pub fn nameOf(names: *const Names, number: u32) []const u8 {
        return names.list.items()[number];
    }

    fn place(names: *Names, number: u32) void {
        const mask = names.slots.len - 1;
        var at = hash(names.list.items()[number]) & mask;
        while (names.slots[at] != 0) at = (at + 1) & mask;
        names.slots[at] = number + 1;
    }

    fn grow(names: *Names) Error!void {
        const size = @max(names.slots.len * 2, 32);
        const slots = names.memory.alloc(u32, size) orelse return error.OutOfMemory;
        @memset(slots, 0);
        names.memory.free(u32, names.slots);
        names.slots = slots;
        for (0..names.list.len) |i| names.place(@intCast(i));
    }

    fn hash(name: []const u8) usize {
        return @truncate(std.hash.Wyhash.hash(0, name));
    }
};

// --- registration -------------------------------------------------------------------

/// What a registered property's syntax is made of.
pub const Syntax = struct {
    /// `*`: any value, as an unregistered property takes.
    universal: bool = true,
    /// The grammar of the others, its nodes the registration's.
    node: grammar.Node = .{ .kind = .sequence },
    /// The parts' nodes, kept to be given back.
    parts: []grammar.Node = &.{},

    pub fn deinit(s: *Syntax, memory: Memory) void {
        for (s.parts) |part| {
            if (part.kind == .repeat) memory.free(grammar.Node, @constCast(part.kids));
        }
        memory.free(grammar.Node, s.parts);
        s.* = .{};
    }
};

/// The type names a syntax may name, and what each is in the grammar;
/// `<image>`, `<transform-function>` and `<transform-list>` are named
/// grammars of properties.zig.
const syntax_types = [_]struct { []const u8, grammar.Basic }{
    .{ "angle", .angle },     .{ "color", .colour },          .{ "custom-ident", .custom_ident },
    .{ "integer", .integer }, .{ "length", .length },         .{ "length-percentage", .length_percentage },
    .{ "number", .number },   .{ "percentage", .percentage }, .{ "resolution", .resolution },
    .{ "string", .string },   .{ "time", .time },             .{ "url", .url },
};

/// A `syntax` descriptor's string read; null when it is none.
pub fn parseSyntax(memory: Memory, text: []const u8) Error!?Syntax {
    const s = std.mem.trim(u8, text, " \t\n");
    if (s.len == 0) return null;
    if (std.mem.eql(u8, s, "*")) return .{};
    var parts: List(grammar.Node) = .{};
    defer parts.deinit(memory);
    const ok = readComponents(memory, s, &parts) catch |err| {
        freeParts(memory, parts.items());
        return err;
    };
    if (!ok) {
        freeParts(memory, parts.items());
        return null;
    }
    const owned = parts.items();
    const kept = memory.alloc(grammar.Node, owned.len) orelse {
        freeParts(memory, owned);
        return error.OutOfMemory;
    };
    @memcpy(kept, owned);
    var result = Syntax{ .universal = false, .parts = kept };
    result.node = if (kept.len == 1) kept[0] else .{ .kind = .one_of, .kids = kept };
    return result;
}

fn freeParts(memory: Memory, parts: []const grammar.Node) void {
    for (parts) |part| if (part.kind == .repeat) memory.free(grammar.Node, @constCast(part.kids));
}

/// A syntax's components, `|` between them, into `parts`; false when
/// the text is no syntax.
fn readComponents(memory: Memory, text: []const u8, parts: *List(grammar.Node)) Error!bool {
    var rest = text;
    while (true) {
        rest = std.mem.trimStart(u8, rest, " \t\n");
        if (rest.len == 0) return false;
        var single: grammar.Node = undefined;
        if (rest[0] == '<') {
            const close = std.mem.indexOfScalar(u8, rest, '>') orelse return false;
            const type_name = rest[1..close];
            rest = rest[close + 1 ..];
            if (std.mem.eql(u8, type_name, "transform-function")) {
                single = .{ .kind = .named, .text = "transform-function" };
            } else if (std.mem.eql(u8, type_name, "image")) {
                single = .{ .kind = .named, .text = "image" };
            } else if (std.mem.eql(u8, type_name, "transform-list")) {
                // A list already: no multiplier may follow it.
                if (rest.len > 0 and (rest[0] == '+' or rest[0] == '#')) return false;
                single = .{ .kind = .named, .text = "transform-list" };
            } else {
                const basic = for (syntax_types) |entry| {
                    if (std.mem.eql(u8, entry[0], type_name)) break entry[1];
                } else return false;
                single = .{ .kind = .basic, .basic = basic };
            }
        } else {
            var n: usize = 0;
            while (n < rest.len and isNameChar(rest[n])) n += 1;
            if (n == 0) return false;
            const word = rest[0..n];
            if (!grammar.isCustomIdent(word, &.{"default"})) return false;
            // A word the syntax names is kept as written: it is the
            // registration's text, which lives as long as the sheet.
            single = .{ .kind = .keyword, .text = word };
            rest = rest[n..];
        }
        // A multiplier, right after the component.
        if (rest.len > 0 and (rest[0] == '+' or rest[0] == '#')) {
            const kid = memory.alloc(grammar.Node, 1) orelse return error.OutOfMemory;
            kid[0] = single;
            single = .{ .kind = .repeat, .kids = kid, .min = 1, .max = std.math.maxInt(u32), .comma = rest[0] == '#' };
            rest = rest[1..];
        }
        if (!parts.append(memory, single)) {
            if (single.kind == .repeat) memory.free(grammar.Node, @constCast(single.kids));
            return error.OutOfMemory;
        }
        rest = std.mem.trimStart(u8, rest, " \t\n");
        if (rest.len == 0) return true;
        if (rest[0] != '|') return false;
        rest = rest[1..];
    }
}

fn isNameChar(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '-' or c == '_' or c >= 0x80;
}

/// An `@property` rule read.
pub const Registration = struct {
    /// The property's name, `--` and all.
    name: []const u8,
    syntax: Syntax,
    inherits: bool,
    /// The initial value's text; null for none (only with `*`).
    initial: ?[]const u8,
};

/// Whether a value is one a registered syntax takes, its matches added
/// to the store when it is.
pub fn matchesSyntax(memory: Memory, s: *const Syntax, values: *const syntax.Values, range: syntax.Range, store: *grammar.Store, lookup: grammar.Lookup) Error!bool {
    if (s.universal) return true;
    var matcher = grammar.Matcher{ .values = values, .store = store, .memory = memory, .lookup = lookup };
    return matcher.matchAll(&s.node, range);
}

/// Whether a value needs nothing of an element to be computed: no
/// unit of the font or the viewport, no var(), no `currentcolor`
/// otherwise than as itself - what an initial value must be.
pub fn computationallyIndependent(values: *const syntax.Values, range: syntax.Range) bool {
    const items = values.items();
    var i = range.start;
    while (i < range.end) : (i += 1) {
        const v = &items[i];
        switch (v.kind) {
            .dimension => {
                const unit = values_module.unitOf(values.string(v.value)) orelse continue;
                if (values_module.Unit.canonicalFactor(unit) == null) {
                    // A unit of the font, the viewport or a container;
                    // angles, times and the rest have a factor.
                    if (values_module.Unit.base(unit)) |b| if (b == .length) return false;
                }
            },
            .function => if (isSubstitution(values.string(v.value))) return false,
            else => {},
        }
    }
    return true;
}

// --- tests --------------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_module.test_memory;

const TestVariables = struct {
    names: []const []const u8,
    texts: []const ?[]const u8,

    fn variable(context: *anyopaque, name: []const u8, depth: u32) Error!?Value {
        _ = depth;
        const t: *const TestVariables = @ptrCast(@alignCast(context));
        for (t.names, t.texts) |n, text| {
            if (std.mem.eql(u8, n, name)) return if (text) |s| try valueOf(test_memory, s) else null;
        }
        return null;
    }
};

fn expectSubstituted(text: []const u8, expected: ?[]const u8) !void {
    var vars = TestVariables{
        .names = &.{ "--a", "--b", "--empty", "--bad", "--fn" },
        .texts = &.{ "1", "red blue", "", null, "calc(1px + 2px)" },
    };
    var out: List(u8) = .{};
    defer out.deinit(test_memory);
    const ok = try substitute(test_memory, text, .{ .context = &vars, .variable = TestVariables.variable }, &out, 0);
    if (expected) |e| {
        try testing.expect(ok);
        try testing.expectEqualStrings(e, out.items());
    } else try testing.expect(!ok);
}

test "var() substituted" {
    try expectSubstituted("var(--a)", "1");
    try expectSubstituted("calc(var(--a) * 2)", "calc(1 * 2)");
    // A number before an ident would be a dimension: a comment between.
    try expectSubstituted("var(--a)px", "1/**/px");
    try expectSubstituted("var(--b) var(--a)", "red blue 1");
    try expectSubstituted("var(--missing, 3px)", "3px");
    try expectSubstituted("var(--missing, var(--a))", "1");
    try expectSubstituted("var(--missing)", null);
    try expectSubstituted("var(--bad)", null);
    try expectSubstituted("var(--bad, 4)", "4");
    try expectSubstituted("var(--missing,)", "");
    try expectSubstituted("a var(--empty) b", "a  b");
    try expectSubstituted("env(safe-area-inset-top)", "0px");
    try expectSubstituted("env(nothing, 7px)", "7px");
    try expectSubstituted("max(var(--fn), 0px)", "max(calc(1px + 2px), 0px)");
    // `-var(` is a function of its own name, not var().
    try expectSubstituted("-var(--a)", "-var(--a)");
    try expectSubstituted("+var(--a)", "+/**/1");
    try expectSubstituted("var(a)", null);
}

test "fallbacks no deeper than max_depth, one deeper invalid" {
    var buffer: [16 * (max_depth + 2) + 16]u8 = undefined;
    for ([_]struct { u32, bool }{ .{ max_depth, true }, .{ max_depth + 1, false } }) |case| {
        // `var(--missing, ` as often as `depth`, `1`, and their `)`s.
        var at: usize = 0;
        for (0..case[0]) |_| {
            @memcpy(buffer[at..][0..15], "var(--missing, ");
            at += 15;
        }
        buffer[at] = '1';
        at += 1;
        @memset(buffer[at..][0..case[0]], ')');
        at += case[0];
        try expectSubstituted(buffer[0..at], if (case[1]) "1" else null);
    }
}

test "a substitution no longer than max_length" {
    // What values that each name the one before twice come to: here one
    // of 600 KiB, named once - under the bound - and twice - over it.
    const big = try testing.allocator.alloc(u8, 600 * 1024);
    defer testing.allocator.free(big);
    @memset(big, 'x');
    const Big = struct {
        fn variable(context: *anyopaque, name: []const u8, depth: u32) Error!?Value {
            _ = depth;
            if (!std.mem.eql(u8, name, "--big")) return null;
            const text: *const []const u8 = @ptrCast(@alignCast(context));
            return .{ .text = text.*, .first = .ident, .last = .ident };
        }
    };
    var text: []const u8 = big;
    var out: List(u8) = .{};
    defer out.deinit(test_memory);
    try testing.expect(try substitute(test_memory, "var(--big)", .{ .context = @ptrCast(&text), .variable = Big.variable }, &out, 0));
    try testing.expectEqual(big.len, out.len);
    out.clear();
    try testing.expect(!try substitute(test_memory, "var(--big) var(--big)", .{ .context = @ptrCast(&text), .variable = Big.variable }, &out, 0));
}

test "edges and comments" {
    try testing.expect(needsComment(.ident, .ident));
    try testing.expect(needsComment(.number, .ident));
    try testing.expect(!needsComment(.number, .none));
    try testing.expect(needsComment(.solidus, .asterisk));
    try testing.expect(!needsComment(.other, .ident));
    const v = try valueOf(test_memory, trim(" 12px  foo "));
    try testing.expectEqual(Edge.dimension, v.first);
    try testing.expectEqual(Edge.ident, v.last);
    const f = try valueOf(test_memory, "calc(1px)");
    try testing.expectEqual(Edge.function, f.first);
    try testing.expectEqual(Edge.other, f.last);
}

test "names numbered" {
    var names = Names{ .memory = test_memory };
    defer names.deinit();
    const a = try names.intern("--a");
    const b = try names.intern("--b");
    try testing.expectEqual(a, try names.intern("--a"));
    try testing.expect(a != b);
    for (0..100) |i| {
        var buffer: [16]u8 = undefined;
        _ = try names.intern(std.fmt.bufPrint(&buffer, "--n{d}", .{i}) catch unreachable);
    }
    try testing.expectEqual(b, names.find("--b").?);
    try testing.expectEqualStrings("--n42", names.nameOf(names.find("--n42").?));
    try testing.expectEqual(null, names.find("--c"));
}

test "a registered syntax" {
    var s = (try parseSyntax(test_memory, "<length> | auto")).?;
    defer s.deinit(test_memory);
    try testing.expect(!s.universal);
    try testing.expectEqual(grammar.Kind.one_of, s.node.kind);
    var list = (try parseSyntax(test_memory, "<color>#")).?;
    defer list.deinit(test_memory);
    try testing.expectEqual(grammar.Kind.repeat, list.node.kind);
    try testing.expect(list.node.comma);
    try testing.expect((try parseSyntax(test_memory, "*")).?.universal);
    var transforms = (try parseSyntax(test_memory, "<transform-list>")).?;
    defer transforms.deinit(test_memory);
    try testing.expectEqual(grammar.Kind.named, transforms.node.kind);
    try testing.expectEqual(null, try parseSyntax(test_memory, "<transform-list>+"));
    try testing.expectEqual(null, try parseSyntax(test_memory, "<length> |"));
    try testing.expectEqual(null, try parseSyntax(test_memory, "inherit"));
    try testing.expectEqual(null, try parseSyntax(test_memory, "<lenght>"));

    // Values checked against it.
    const lookup = grammar.Lookup{ .property = struct {
        fn f(_: []const u8) ?*const grammar.Node {
            return null;
        }
    }.f, .named = struct {
        fn f(_: []const u8) ?*const grammar.Node {
            return null;
        }
    }.f };
    for ([_]struct { []const u8, bool }{ .{ "10px", true }, .{ "auto", true }, .{ "red", false }, .{ "1em", true }, .{ "10px 2px", false } }) |case| {
        var values = try syntax.read(test_memory, case[0], .{});
        defer values.deinit(test_memory);
        var store: grammar.Store = .{};
        defer store.deinit(test_memory);
        try testing.expectEqual(case[1], try matchesSyntax(test_memory, &s, &values, values.all(), &store, lookup));
    }
    var values = try syntax.read(test_memory, "1em", .{});
    defer values.deinit(test_memory);
    try testing.expect(!computationallyIndependent(&values, values.all()));
    var absolute = try syntax.read(test_memory, "1in 3deg", .{});
    defer absolute.deinit(test_memory);
    try testing.expect(computationallyIndependent(&absolute, absolute.all()));
}
