// SPDX-License-Identifier: MIT
//! The parser of CSS Syntax 3 ("parsing"): a text's tokens made component
//! values once, and rules and declarations read from those, as the
//! editors' draft of 2024 reads them - with nesting: a block holds
//! declarations and rules in any order.
//!
//! **The values are one flat list.** A function or a block is followed
//! by the values inside it, and its `end` is the index past them; a
//! token's `end` is its own index plus one. So the values on one level
//! are walked by jumping from `end` to `end`, a part of a list is two
//! indices, and nothing is allocated per value.
//!
//! **Blocks are read when asked.** A rule's prelude and block are left as
//! values: what a block holds depends on the rule - a style rule's
//! declarations and nested rules, `@font-face`'s descriptors,
//! `@keyframes`' keyframes - and the one who knows the rule reads it
//! with `blockContents`. css-parsing-tests checks rules the same way.
//!
//! Every value keeps where it was written, so a custom property keeps
//! its text as written, and the `unicode-range` descriptor can be read
//! again with unicode-ranges on.

const std = @import("std");
const memory_zig = @import("memory.zig");
const Memory = memory_zig.Memory;
const List = memory_zig.List;
const tokens = @import("tokens.zig");

pub const Kind = tokens.Kind;
pub const Text = tokens.Text;
/// A component value: a token, or - `.function` and the three `.open_`
/// kinds - a function or block, the values inside it after it.
pub const Value = tokens.Token;
pub const Error = tokens.Error;

/// A text read into component values: what rules are read from.
pub const Values = struct {
    /// The text the values were read from: the caller's, kept as long
    /// as the values are.
    text: []const u8,
    /// What escapes were decoded into.
    pool: List(u8) = .{},
    list: List(Value) = .{},

    pub fn deinit(values: *Values, memory: Memory) void {
        values.pool.deinit(memory);
        values.list.deinit(memory);
    }

    pub fn items(values: *const Values) []const Value {
        return values.list.items();
    }

    /// The text of a value's name or value.
    pub fn string(values: *const Values, text: Text) []const u8 {
        return text.slice(values.text, values.pool.items());
    }

    /// All of the values, as a range.
    pub fn all(values: *const Values) Range {
        return .{ .start = 0, .end = @intCast(values.list.len) };
    }
};

pub const Options = struct {
    /// `U+` starts a unicode-range: for the `unicode-range` descriptor.
    unicode_ranges: bool = false,
};

/// The component values of all of `text` ("parse a list of component
/// values"), which must stay as long as they do. A closing
/// bracket that closes nothing is a value of its own; a block the text
/// ends in is closed there.
pub fn read(memory: Memory, text: []const u8, options: Options) Error!Values {
    var values = Values{ .text = text };
    errdefer values.deinit(memory);
    try readSpan(memory, &values, 0, text.len, options);
    return values;
}

/// The component values of `values.text[from..to]` added to `values`,
/// read on their own: a block opened in them is closed at `to`. So the
/// values of several texts - an element's presentational hints - are
/// kept in one list, each read as if it were the whole text.
pub fn readSpan(memory: Memory, values: *Values, from: usize, to: usize, options: Options) Error!void {
    var tokenizer = tokens.Tokenizer{
        .text = values.text[0..to],
        .at = from,
        .memory = memory,
        .pool = &values.pool,
        .unicode_ranges = options.unicode_ranges,
    };
    var open: List(u32) = .{};
    defer open.deinit(memory);
    while (true) {
        var token = try tokenizer.next();
        switch (token.kind) {
            .eof => {
                while (open.pop()) |index| {
                    const block = &values.list.items()[index];
                    block.end = @intCast(values.list.len);
                    block.to = token.from;
                    block.flags.unclosed = true;
                }
                return;
            },
            .function, .open_paren, .open_square, .open_curly => {
                if (!open.append(memory, @intCast(values.list.len))) return error.OutOfMemory;
            },
            .close_paren, .close_square, .close_curly => {
                if (open.len > 0) {
                    const index = open.items()[open.len - 1];
                    const block = &values.list.items()[index];
                    if (closing(block.kind) == token.kind) {
                        _ = open.pop();
                        block.end = @intCast(values.list.len);
                        block.to = token.to;
                        continue;
                    }
                }
            },
            else => {},
        }
        token.end = @intCast(values.list.len + 1);
        if (!values.list.append(memory, token)) return error.OutOfMemory;
    }
}

/// The token that closes a block or function.
pub fn closing(kind: Kind) Kind {
    return switch (kind) {
        .function, .open_paren => .close_paren,
        .open_square => .close_square,
        .open_curly => .close_curly,
        else => .eof,
    };
}

/// Values `start` up to `end`, on one level.
pub const Range = struct {
    start: u32 = 0,
    end: u32 = 0,

    pub fn isEmpty(range: Range) bool {
        return range.start >= range.end;
    }
};

/// A range without the white space at its ends.
pub fn trim(values: *const Values, range: Range) Range {
    var cursor = Cursor.of(values, range);
    cursor.skipWhitespace();
    const start = cursor.at;
    var end = start;
    while (!cursor.done()) : (cursor.skip()) {
        if (cursor.kind() != .whitespace) end = cursor.value().end;
    }
    return .{ .start = start, .end = end };
}

/// The values inside a function or block.
pub fn inside(values: *const Values, index: u32) Range {
    return .{ .start = index + 1, .end = values.items()[index].end };
}

/// The values of a range one after another, on its level; white space
/// passed over when asked.
pub const Cursor = struct {
    values: *const Values,
    at: u32,
    end: u32,

    pub fn of(values: *const Values, range: Range) Cursor {
        return .{ .values = values, .at = range.start, .end = range.end };
    }

    pub fn done(cursor: *const Cursor) bool {
        return cursor.at >= cursor.end;
    }

    /// The kind of the value the cursor is at; `.eof` at the end.
    pub fn kind(cursor: *const Cursor) Kind {
        return if (cursor.at >= cursor.end) .eof else cursor.values.items()[cursor.at].kind;
    }

    pub fn value(cursor: *const Cursor) *const Value {
        return &cursor.values.items()[cursor.at];
    }

    pub fn skip(cursor: *Cursor) void {
        cursor.at = cursor.values.items()[cursor.at].end;
    }

    pub fn skipWhitespace(cursor: *Cursor) void {
        while (cursor.kind() == .whitespace) cursor.skip();
    }

    /// What is left of the range.
    pub fn rest(cursor: *const Cursor) Range {
        return .{ .start = cursor.at, .end = cursor.end };
    }
};

/// A rule or declaration as the syntax reads it.
pub const Item = struct {
    kind: ItemKind,
    /// A declaration with `!important`.
    important: bool = false,
    /// An at-rule's or declaration's name.
    name: Text = .{},
    /// An at-rule's or qualified rule's prelude, as written; a
    /// declaration's value, white space at its ends and `!important`
    /// left off.
    prelude: Range = .{},
    /// A rule's `{}` block, the index of its value; null for an at-rule
    /// ended by `;` or by the end.
    block: ?u32 = null,
};

pub const ItemKind = enum(u8) {
    at_rule,
    qualified_rule,
    declaration,
    /// Where the standard reads nothing and drops what it passed over: a
    /// rule without a block, a declaration that is none.
    invalid,
};

/// What the parsing of one thing comes to when it is not that thing
/// (the standard's "syntax error"): nothing there, something that is not it, or
/// more after it.
pub const Failure = enum { empty, invalid, extra_input };

/// A sheet's rules ("consume a stylesheet's contents"). With
/// `top_level` - a sheet's own - `<!--` and `-->` between rules are
/// passed over; without, they start a rule (the 2021 draft's "consume a
/// list of rules" without its flag, which css-parsing-tests checks).
pub fn rules(memory: Memory, values: *const Values, range: Range, top_level: bool, out: *List(Item)) Error!void {
    var cursor = Cursor.of(values, range);
    while (true) {
        switch (cursor.kind()) {
            .eof => return,
            .whitespace => cursor.skip(),
            .cdo, .cdc => if (top_level) cursor.skip() else try append(memory, out, qualifiedRule(&cursor, false, false)),
            .at_keyword => try append(memory, out, atRule(&cursor)),
            else => try append(memory, out, qualifiedRule(&cursor, false, false)),
        }
    }
}

/// What a block holds ("consume a block's contents"):
/// declarations and rules in the order written. Where the standard tries
/// a declaration and, when it is none, a rule from the same place, and
/// neither is one, an `.invalid` stands for them.
pub fn blockContents(memory: Memory, values: *const Values, range: Range, out: *List(Item)) Error!void {
    var cursor = Cursor.of(values, range);
    while (true) {
        switch (cursor.kind()) {
            .eof => return,
            .whitespace, .semicolon => cursor.skip(),
            .at_keyword => try append(memory, out, atRule(&cursor)),
            else => {
                const mark = cursor.at;
                if (declaration(&cursor, true)) |item| {
                    try append(memory, out, item);
                } else {
                    cursor.at = mark;
                    try append(memory, out, qualifiedRule(&cursor, true, true));
                }
            },
        }
    }
}

/// A style attribute's declarations: `blockContents` where no rule may
/// nest - what is no declaration is passed over up to the next `;` at
/// its level, a `{}` block in it whole, as Chrome 159 reads an
/// element's `style` (Blink's `ConsumeBlockContents` without nesting;
/// CSS Style Attributes 1's 3, `style-attr-braces-003`; css.library
/// 1.42). An at-rule is read as one, and is no declaration.
pub fn declarationList(memory: Memory, values: *const Values, range: Range, out: *List(Item)) Error!void {
    var cursor = Cursor.of(values, range);
    while (true) {
        switch (cursor.kind()) {
            .eof => return,
            .whitespace, .semicolon => cursor.skip(),
            .at_keyword => try append(memory, out, atRule(&cursor)),
            else => {
                const mark = cursor.at;
                if (declaration(&cursor, true)) |item| {
                    try append(memory, out, item);
                } else {
                    cursor.at = mark;
                    while (cursor.kind() != .eof and cursor.kind() != .semicolon) cursor.skip();
                    try append(memory, out, .{ .kind = .invalid });
                }
            },
        }
    }
}

pub const One = union(enum) { item: Item, failure: Failure };

/// One rule and nothing else ("parse a rule").
pub fn oneRule(values: *const Values, range: Range) One {
    var cursor = Cursor.of(values, range);
    cursor.skipWhitespace();
    if (cursor.done()) return .{ .failure = .empty };
    const item = if (cursor.kind() == .at_keyword) atRule(&cursor) else qualifiedRule(&cursor, false, false);
    if (item.kind == .invalid) return .{ .failure = .invalid };
    cursor.skipWhitespace();
    if (!cursor.done()) return .{ .failure = .extra_input };
    return .{ .item = item };
}

/// One declaration and nothing else ("parse a declaration"), as
/// `@supports` reads one: its value is all that follows the colon.
pub fn oneDeclaration(values: *const Values, range: Range) One {
    var cursor = Cursor.of(values, range);
    cursor.skipWhitespace();
    if (cursor.done()) return .{ .failure = .empty };
    if (declaration(&cursor, false)) |item| return .{ .item = item };
    return .{ .failure = .invalid };
}

/// One component value and nothing else around it but white space
/// ("parse a component value"): its index.
pub fn oneValue(values: *const Values, range: Range) union(enum) { index: u32, failure: Failure } {
    var cursor = Cursor.of(values, range);
    cursor.skipWhitespace();
    if (cursor.done()) return .{ .failure = .empty };
    const index = cursor.at;
    cursor.skip();
    cursor.skipWhitespace();
    if (!cursor.done()) return .{ .failure = .extra_input };
    return .{ .index = index };
}

fn append(memory: Memory, out: *List(Item), item: Item) Error!void {
    if (!out.append(memory, item)) return error.OutOfMemory;
}

/// An at-rule ("consume an at-rule"): its prelude up to a `;`, a `{}` block, or the
/// end.
fn atRule(cursor: *Cursor) Item {
    var item = Item{ .kind = .at_rule, .name = cursor.value().value };
    cursor.skip();
    const start = cursor.at;
    while (true) {
        switch (cursor.kind()) {
            .eof => break,
            .semicolon => {
                item.prelude = .{ .start = start, .end = cursor.at };
                cursor.skip();
                return item;
            },
            .open_curly => {
                item.prelude = .{ .start = start, .end = cursor.at };
                item.block = cursor.at;
                cursor.skip();
                return item;
            },
            else => cursor.skip(),
        }
    }
    item.prelude = .{ .start = start, .end = cursor.at };
    return item;
}

/// A qualified rule ("consume a qualified rule"): its prelude up to its `{}` block. The end
/// first, or - in a block - a `;`, is no rule, and the `;` is left for
/// the block. Nor is a prelude that starts as a custom property does:
/// `--x: {...}` is one, and in a block what follows up to the next `;`
/// goes with it.
fn qualifiedRule(cursor: *Cursor, nested: bool, stop_at_semicolon: bool) Item {
    const start = cursor.at;
    while (true) {
        switch (cursor.kind()) {
            .eof => return .{ .kind = .invalid },
            .semicolon => if (stop_at_semicolon) return .{ .kind = .invalid } else cursor.skip(),
            .open_curly => {
                const prelude = Range{ .start = start, .end = cursor.at };
                if (startsAsCustomProperty(cursor.values, prelude)) {
                    if (nested) {
                        while (cursor.kind() != .eof and cursor.kind() != .semicolon) cursor.skip();
                        if (cursor.kind() == .semicolon) cursor.skip();
                    } else cursor.skip();
                    return .{ .kind = .invalid };
                }
                const item = Item{ .kind = .qualified_rule, .prelude = prelude, .block = cursor.at };
                cursor.skip();
                return item;
            },
            else => cursor.skip(),
        }
    }
}

/// Whether a prelude's first two values that are not white space are an
/// ident that starts with `--` and a colon.
fn startsAsCustomProperty(values: *const Values, prelude: Range) bool {
    var cursor = Cursor.of(values, prelude);
    cursor.skipWhitespace();
    if (cursor.kind() != .ident or !isCustomName(values.string(cursor.value().value))) return false;
    cursor.skip();
    cursor.skipWhitespace();
    return cursor.kind() == .colon;
}

/// Whether a name is a custom property's: one that starts with `--`.
pub fn isCustomName(name: []const u8) bool {
    return std.mem.startsWith(u8, name, "--");
}

/// A declaration ("consume a declaration") from where the cursor is: a name, a colon and
/// a value - in a block (`nested`) up to the next `;`, which is left for
/// the block, else to the end. Null where it is none: no name, no colon,
/// or a value with a `{}` block and more beside it, which only a custom
/// property may have.
fn declaration(cursor: *Cursor, nested: bool) ?Item {
    if (cursor.kind() != .ident) return null;
    const values = cursor.values;
    var item = Item{ .kind = .declaration, .name = cursor.value().value };
    cursor.skip();
    cursor.skipWhitespace();
    if (cursor.kind() != .colon) return null;
    cursor.skip();
    cursor.skipWhitespace();
    const start = cursor.at;
    while (cursor.kind() != .eof and !(nested and cursor.kind() == .semicolon)) cursor.skip();
    var end = cursor.at;
    // The last two values that are not white space, for `!important`;
    // and whether a `{}` block stands beside other values.
    var last: ?u32 = null;
    var before_last: ?u32 = null;
    var blocks: u32 = 0;
    var others: u32 = 0;
    var walk = Cursor{ .values = values, .at = start, .end = end };
    while (!walk.done()) : (walk.skip()) {
        const kind = walk.kind();
        if (kind == .whitespace) continue;
        before_last = last;
        last = walk.at;
        if (kind == .open_curly) blocks += 1 else others += 1;
    }
    if (before_last) |bang| {
        const list = values.items();
        if (list[bang].kind == .delim and std.mem.eql(u8, values.string(list[bang].value), "!") and
            list[last.?].kind == .ident and std.ascii.eqlIgnoreCase(values.string(list[last.?].value), "important"))
        {
            item.important = true;
            end = bang;
            others -= 2;
        }
    }
    // White space at the end left off.
    var trimmed = start;
    walk = .{ .values = values, .at = start, .end = end };
    while (!walk.done()) : (walk.skip()) {
        if (walk.kind() != .whitespace) trimmed = walk.value().end;
    }
    item.prelude = .{ .start = start, .end = trimmed };
    if (blocks > 0 and blocks + others > 1 and !isCustomName(values.string(item.name))) return null;
    return item;
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_zig.test_memory;

test "blocks hold their values, and a closing that closes nothing is a value" {
    var values = try read(test_memory, "a(b[c)d]e){f", .{});
    defer values.deinit(test_memory);
    const list = values.items();
    // `a(` holds b, the [ block and e; the [ block holds c, a `)` that
    // closes nothing in it, and d.
    try testing.expectEqual(Kind.function, list[0].kind);
    try testing.expectEqual(@as(u32, 7), list[0].end);
    try testing.expectEqual(Kind.open_square, list[2].kind);
    try testing.expectEqual(@as(u32, 6), list[2].end);
    try testing.expectEqual(Kind.close_paren, list[4].kind);
    // The text ends in the {} block, which is closed there.
    try testing.expectEqual(Kind.open_curly, list[7].kind);
    try testing.expect(list[7].flags.unclosed);
    try testing.expectEqual(@as(u32, 9), list[7].end);
}

test "a block's declarations and rules, nested" {
    var values = try read(test_memory, "color: red !important; a:hover { b: c } d: e", .{});
    defer values.deinit(test_memory);
    var items: List(Item) = .{};
    defer items.deinit(test_memory);
    try blockContents(test_memory, &values, values.all(), &items);
    try testing.expectEqual(@as(usize, 3), items.len);
    const color = items.items()[0];
    try testing.expectEqual(ItemKind.declaration, color.kind);
    try testing.expect(color.important);
    try testing.expectEqualStrings("color", values.string(color.name));
    try testing.expectEqual(@as(u32, 1), color.prelude.end - color.prelude.start);
    try testing.expectEqual(ItemKind.qualified_rule, items.items()[1].kind);
    try testing.expectEqual(ItemKind.declaration, items.items()[2].kind);
}
