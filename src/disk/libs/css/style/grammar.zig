// SPDX-License-Identifier: MIT
//! Grammars as CSS writes them (CSS Values 4, "Value Definition Syntax"),
//! and values matched against them.
//!
//! A property's grammar is written as its specification writes it -
//! `<length-percentage [0,∞]> | auto`, `<line-width> || <line-style> ||
//! <color>`, `[ <string> <string> ]+`, `<length>{1,4}`, `fit-content(
//! <length-percentage> )` - and read into a tree of nodes at compile time
//! (`compile`). A value is matched against the tree as a regular
//! expression is (`Matcher`): each alternative in its order, every
//! order of `||` and `&&`, as many repetitions as it takes, falling
//! back to fewer when what follows does not match. A repetition is
//! matched greedily, one repetition after another rather than one
//! inside the other, so a list of a thousand names needs no more stack
//! than a list of one.
//!
//! What a match finds is a list (`Match`): each keyword, number,
//! dimension, colour, string or name with the component values it was
//! read from, and around them where a function, a property of a
//! shorthand (`<'margin-top'>`) or a part of a `||` group began and how
//! much of the list it holds. That list is the specified value: the
//! cascade computes from it and CSSOM's serialization writes it back.
//!
//! Two additions to CSS's notation: `<custom-ident !none !auto>` names
//! the words a name may not be, and a basic type `<family-name>` reads
//! a font family's name, quoted or as words. A block in square brackets
//! is written as CSS Grid writes its line names, `'[' <custom-ident>*
//! ']'`, and matched as a function named `[` is (1.10).

const std = @import("std");
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const tokens = @import("tokens.zig");
const values_module = @import("values.zig");
const calc = @import("calc.zig");
const colour = @import("colour.zig");
const Unit = values_module.Unit;
const Want = values_module.Want;

pub const Error = error{OutOfMemory};

pub const Kind = enum(u8) {
    /// A word, matched in any case and written back as the grammar
    /// writes it.
    keyword,
    /// A comma or a slash.
    literal,
    /// A basic type: `<length>`, `<color>` ...
    basic,
    /// `<'name'>`: another property's grammar.
    property,
    /// `<name>`: a grammar given a name of its own.
    named,
    /// `name( ... )`.
    function,
    sequence,
    /// `|`: one of them, the first that leads to a match.
    one_of,
    /// `||`: one or more of them, in any order.
    any_order,
    /// `&&`: all of them, in any order.
    all_order,
    /// `?`, `*`, `+`, `#`, `{A,B}`.
    repeat,
    /// `[ ... ]!`: a group that must match something.
    nonempty,
};

pub const Basic = enum(u8) {
    length,
    percentage,
    length_percentage,
    number,
    integer,
    angle,
    time,
    frequency,
    resolution,
    flex,
    colour,
    string,
    url,
    /// An angle or a percentage (of a turn): a conic gradient's stops.
    angle_percentage,
    custom_ident,
    dashed_ident,
    ident,
    family_name,
    /// A string of four characters from U+20 to U+7E: an OpenType
    /// feature's or axis's tag.
    opentype_tag,
};

const basic_names = std.StaticStringMap(Basic).initComptime(.{
    .{ "length", .length },             .{ "percentage", .percentage },             .{ "length-percentage", .length_percentage },
    .{ "number", .number },             .{ "integer", .integer },                   .{ "angle", .angle },
    .{ "time", .time },                 .{ "frequency", .frequency },               .{ "resolution", .resolution },
    .{ "flex", .flex },                 .{ "color", .colour },                      .{ "string", .string },
    .{ "url", .url },                   .{ "angle-percentage", .angle_percentage }, .{ "custom-ident", .custom_ident },
    .{ "dashed-ident", .dashed_ident }, .{ "ident", .ident },                       .{ "family-name", .family_name },
    .{ "opentype-tag", .opentype_tag },
});

pub const Node = struct {
    kind: Kind,
    /// A keyword's or function's name; a literal's character; a
    /// property's or named grammar's name.
    text: []const u8 = "",
    kids: []const Node = &.{},
    basic: Basic = .ident,
    /// A repetition's least and most; `max` maxInt for no limit.
    min: u32 = 1,
    max: u32 = 1,
    /// `#`: the repetitions separated by commas.
    comma: bool = false,
    /// A numeric type's range, in its canonical unit.
    low: f64 = -std.math.inf(f64),
    high: f64 = std.math.inf(f64),
    /// The words a `<custom-ident>` may not be.
    excluded: []const []const u8 = &.{},
};

// --- the notation read at compile time ------------------------------------------

/// The tree of a grammar written in CSS's notation.
pub fn compile(comptime text: []const u8) Node {
    comptime {
        @setEvalBranchQuota(200_000);
        var reader = Reader{ .text = text };
        const node = reader.alternatives();
        reader.space();
        if (reader.at != text.len) @compileError("grammar: unexpected '" ++ text[reader.at..] ++ "' in '" ++ text ++ "'");
        return node;
    }
}

const Reader = struct {
    text: []const u8,
    at: usize = 0,

    fn space(r: *Reader) void {
        while (r.at < r.text.len and r.text[r.at] == ' ') r.at += 1;
    }

    fn peek(r: *Reader, s: []const u8) bool {
        r.space();
        return std.mem.startsWith(u8, r.text[r.at..], s);
    }

    fn expect(r: *Reader, s: []const u8) void {
        if (!r.peek(s)) @compileError("grammar: expected '" ++ s ++ "' at '" ++ r.text[r.at..] ++ "' in '" ++ r.text ++ "'");
        r.at += s.len;
    }

    fn group(kind: Kind, kids: []const Node) Node {
        if (kids.len == 1) return kids[0];
        return .{ .kind = kind, .kids = kids };
    }

    fn alternatives(r: *Reader) Node {
        var kids: []const Node = &[_]Node{r.anyOrder()};
        while (r.peek("|") and !r.peek("||")) {
            r.at += 1;
            kids = kids ++ &[_]Node{r.anyOrder()};
        }
        return group(.one_of, kids);
    }

    fn anyOrder(r: *Reader) Node {
        var kids: []const Node = &[_]Node{r.allOrder()};
        while (r.peek("||")) {
            r.at += 2;
            kids = kids ++ &[_]Node{r.allOrder()};
        }
        return group(.any_order, kids);
    }

    fn allOrder(r: *Reader) Node {
        var kids: []const Node = &[_]Node{r.sequence()};
        while (r.peek("&&")) {
            r.at += 2;
            kids = kids ++ &[_]Node{r.sequence()};
        }
        return group(.all_order, kids);
    }

    fn sequence(r: *Reader) Node {
        var kids: []const Node = &.{};
        while (true) {
            r.space();
            if (r.at == r.text.len) break;
            const c = r.text[r.at];
            if (c == ']' or c == ')' or c == '|' or (c == '&' and r.peek("&&")) or r.peek("']'")) break;
            kids = kids ++ &[_]Node{r.component()};
        }
        if (kids.len == 0) @compileError("grammar: empty sequence in '" ++ r.text ++ "'");
        return group(.sequence, kids);
    }

    fn component(r: *Reader) Node {
        var node = r.term();
        while (r.at < r.text.len) {
            // A copy: `node` is written while the new node is made.
            const inner = node;
            const c = r.text[r.at];
            if (c == '?') {
                node = .{ .kind = .repeat, .kids = &[_]Node{inner}, .min = 0, .max = 1 };
            } else if (c == '*') {
                node = .{ .kind = .repeat, .kids = &[_]Node{inner}, .min = 0, .max = std.math.maxInt(u32) };
            } else if (c == '+') {
                node = .{ .kind = .repeat, .kids = &[_]Node{inner}, .min = 1, .max = std.math.maxInt(u32) };
            } else if (c == '#') {
                node = .{ .kind = .repeat, .kids = &[_]Node{inner}, .min = 1, .max = std.math.maxInt(u32), .comma = true };
                if (r.at + 1 < r.text.len and r.text[r.at + 1] == '{') {
                    r.at += 1;
                    const range = r.counts();
                    node.min = range[0];
                    node.max = range[1];
                    continue;
                }
            } else if (c == '{') {
                const range = r.counts();
                node = .{ .kind = .repeat, .kids = &[_]Node{inner}, .min = range[0], .max = range[1] };
                continue;
            } else break;
            r.at += 1;
        }
        return node;
    }

    /// `{A}`, `{A,}` or `{A,B}`, the cursor at the `{`; past the `}`.
    fn counts(r: *Reader) [2]u32 {
        r.at += 1;
        const low = r.integer();
        var high = low;
        if (r.text[r.at] == ',') {
            r.at += 1;
            high = if (r.text[r.at] == '}') std.math.maxInt(u32) else r.integer();
        }
        if (r.text[r.at] != '}') @compileError("grammar: bad multiplier in '" ++ r.text ++ "'");
        r.at += 1;
        return .{ low, high };
    }

    fn integer(r: *Reader) u32 {
        var n: u32 = 0;
        while (r.at < r.text.len and std.ascii.isDigit(r.text[r.at])) : (r.at += 1) n = n * 10 + (r.text[r.at] - '0');
        return n;
    }

    fn name(r: *Reader) []const u8 {
        const start = r.at;
        while (r.at < r.text.len) : (r.at += 1) {
            const c = r.text[r.at];
            if (!(std.ascii.isAlphanumeric(c) or c == '-' or c == '_')) break;
        }
        if (r.at == start) @compileError("grammar: expected a name at '" ++ r.text[start..] ++ "' in '" ++ r.text ++ "'");
        return r.text[start..r.at];
    }

    fn term(r: *Reader) Node {
        r.space();
        const c = r.text[r.at];
        if (r.peek("'['")) {
            // A block in square brackets: a function named `[`.
            r.at += 3;
            r.space();
            if (r.peek("']'")) {
                r.at += 3;
                return .{ .kind = .function, .text = "[" };
            }
            const inner = r.alternatives();
            r.space();
            r.expect("']'");
            return .{ .kind = .function, .text = "[", .kids = &[_]Node{inner} };
        }
        if (c == '[') {
            r.at += 1;
            const inner = r.alternatives();
            r.expect("]");
            if (r.at < r.text.len and r.text[r.at] == '!') {
                r.at += 1;
                return .{ .kind = .nonempty, .kids = &[_]Node{inner} };
            }
            return inner;
        }
        if (c == ',' or c == '/') {
            r.at += 1;
            return .{ .kind = .literal, .text = r.text[r.at - 1 .. r.at] };
        }
        if (c == '<') {
            if (r.text[r.at + 1] == '\'') {
                r.at += 2;
                const property = r.name();
                r.expect("'>");
                return .{ .kind = .property, .text = property };
            }
            r.at += 1;
            const type_name = r.name();
            // A function's own grammar: `<attr()>`.
            if (r.peek("()")) {
                r.at += 2;
                r.expect(">");
                return .{ .kind = .named, .text = type_name ++ "()" };
            }
            var node: Node = if (basic_names.get(type_name)) |b| .{ .kind = .basic, .basic = b } else .{ .kind = .named, .text = type_name };
            while (true) {
                r.space();
                if (r.text[r.at] == '[') {
                    r.at += 1;
                    node.low = r.bound();
                    r.expect(",");
                    node.high = r.bound();
                    r.expect("]");
                } else if (r.text[r.at] == '!') {
                    r.at += 1;
                    node.excluded = node.excluded ++ &[_][]const u8{r.name()};
                } else break;
            }
            r.expect(">");
            return node;
        }
        const word = r.name();
        if (r.at < r.text.len and r.text[r.at] == '(') {
            r.at += 1;
            if (r.peek(")")) {
                r.at += 1;
                return .{ .kind = .function, .text = word };
            }
            const inner = r.alternatives();
            r.expect(")");
            return .{ .kind = .function, .text = word, .kids = &[_]Node{inner} };
        }
        return .{ .kind = .keyword, .text = word };
    }

    /// A range's bound: a number, `∞` or `-∞`, a unit after it.
    fn bound(r: *Reader) f64 {
        r.space();
        var negative = false;
        if (r.text[r.at] == '-') {
            negative = true;
            r.at += 1;
        }
        if (std.mem.startsWith(u8, r.text[r.at..], "∞")) {
            r.at += "∞".len;
            return if (negative) -std.math.inf(f64) else std.math.inf(f64);
        }
        const start = r.at;
        while (r.at < r.text.len and (std.ascii.isDigit(r.text[r.at]) or r.text[r.at] == '.')) r.at += 1;
        var number = std.fmt.parseFloat(f64, r.text[start..r.at]) catch @compileError("grammar: bad bound in '" ++ r.text ++ "'");
        const unit_start = r.at;
        while (r.at < r.text.len and std.ascii.isAlphabetic(r.text[r.at])) r.at += 1;
        if (r.at > unit_start) {
            const unit = values_module.unitOf(r.text[unit_start..r.at]) orelse @compileError("grammar: bad unit in '" ++ r.text ++ "'");
            number *= unit.canonicalFactor() orelse 1;
        }
        return if (negative) -number else number;
    }
};

// --- matching -------------------------------------------------------------------

pub const Role = enum(u8) {
    /// A keyword, number, dimension, colour, string, name ...
    leaf,
    /// A comma or a slash.
    separator,
    /// A function; its arguments follow.
    function,
    /// A property of a shorthand; its value follows.
    property,
    /// A `||` or `&&` group; its parts follow.
    group,
    /// One part of a group; its matches follow.
    part,
};

pub const Match = struct {
    node: *const Node,
    role: Role,
    /// The component values it was read from.
    start: u32,
    end: u32,
    /// For a function, property, group or part: how many matches after it
    /// are inside it.
    inner: u32 = 0,
    /// A math function's root in the store's tree, a colour's index in
    /// the store's colours.
    payload: u32 = 0,
    /// The leaf is a math function (`payload` is its root).
    is_calc: bool = false,
};

/// An item a shorthand gave a list longhand no value for: `background:
/// url(a), red` gives its first layer no position. Its leaf is of this
/// node, written back as the longhand's initial value and computed as
/// that (E29).
pub const initial_item = Node{ .kind = .keyword };

/// Values a shorthand gives a longhand it names none for that are not
/// the longhand's initial value (`flex: 1` is `1 1 0%`, `flex: none` is
/// `0 0 auto`): leaves of these nodes, written back as their text and
/// computed as what it says.
pub const implied = struct {
    pub const zero = Node{ .kind = .keyword, .text = "0" };
    pub const one = Node{ .kind = .keyword, .text = "1" };
    pub const zero_percent = Node{ .kind = .keyword, .text = "0%" };
    pub const auto = Node{ .kind = .keyword, .text = "auto" };
    /// `place-content: baseline`'s `justify-content` (since 1.27).
    pub const start = Node{ .kind = .keyword, .text = "start" };
};

/// Everything a sheet's specified values hold beyond its component
/// values.
pub const Store = struct {
    matches: List(Match) = .{},
    tree: calc.Tree = .{},
    colours: List(colour.Parsed) = .{},

    pub fn deinit(store: *Store, memory: Memory) void {
        store.matches.deinit(memory);
        store.tree.deinit(memory);
        store.colours.deinit(memory);
    }
};

/// The grammars a grammar names: a property's and a named one's.
pub const Lookup = struct {
    property: *const fn (name: []const u8) ?*const Node,
    named: *const fn (name: []const u8) ?*const Node,
};

/// The CSS-wide keywords, which no property's grammar takes: each is a
/// value every property takes alone.
pub const wide_keywords = [_][]const u8{ "initial", "inherit", "unset", "revert", "revert-layer", "revert-rule" };

pub const Matcher = struct {
    values: *const syntax.Values,
    store: *Store,
    memory: Memory,
    lookup: Lookup,
    /// A number without a unit is a `<length>` too, in pixels: a
    /// presentational hint's (`properties.Options`).
    unitless: bool = false,
    /// The anchor functions the property takes in its lengths (1.42).
    anchors: calc.Anchors = .{},
    steps: u32 = 0,
    /// Where the last stand-alone match of a repetition ended.
    stopped_at: u32 = 0,

    const max_steps = 200_000;

    /// Whether `node` matches the whole of `range`; its matches are added
    /// to the store's list if it does, nothing if it does not.
    pub fn matchAll(m: *Matcher, node: *const Node, range: syntax.Range) Error!bool {
        const mark = m.store.matches.len;
        m.steps = 0;
        if (try m.run(node, range.start, range.end, null)) return true;
        m.store.matches.len = mark;
        return false;
    }

    const FrameKind = enum { sequence, any_order, all_order, close, nonempty, stop };

    /// What is left to match after a node: the rest of a sequence, the
    /// rest of a group, the end of a function or of a marked part.
    const Frame = struct {
        kind: FrameKind,
        node: *const Node,
        next: ?*const Frame,
        /// A sequence's next child; a group's children used, a bit each.
        index: u32 = 0,
        /// A group's marker match, a part's, a function's or a property's.
        mark: u32 = 0,
        /// A function's end and the range end outside it; for a
        /// nonempty group, where it started.
        inner_end: u32 = 0,
        after: u32 = 0,
        outer_end: u32 = 0,
        /// A close frame that also checks that the function's arguments
        /// were all read.
        function: bool = false,
        /// For a group, where the part just matched began: a part that
        /// read nothing is no part (a `?` one is left out instead).
        part_from: ?u32 = null,
    };

    fn skipSpace(m: *const Matcher, at: u32, end: u32) u32 {
        var i = at;
        const items = m.values.items();
        while (i < end and items[i].kind == .whitespace) i = items[i].end;
        return i;
    }

    fn record(m: *Matcher, match: Match) Error!u32 {
        if (!m.store.matches.append(m.memory, match)) return error.OutOfMemory;
        return @intCast(m.store.matches.len - 1);
    }

    fn proceed(m: *Matcher, k: ?*const Frame, at: u32, end: u32) Error!bool {
        const frame = k orelse return m.skipSpace(at, end) == end;
        switch (frame.kind) {
            .stop => {
                m.stopped_at = at;
                return true;
            },
            .sequence => {
                const kids = frame.node.kids;
                if (frame.index == kids.len) return m.proceed(frame.next, at, end);
                const next = Frame{ .kind = .sequence, .node = frame.node, .next = frame.next, .index = frame.index + 1 };
                return m.run(&kids[frame.index], at, end, &next);
            },
            .any_order, .all_order => {
                if (frame.part_from) |from| {
                    if (m.skipSpace(at, end) == from) return false;
                }
                return m.group(frame.node, frame.kind, frame.index, frame.mark, at, end, frame.next);
            },
            .close => {
                const items = m.store.matches.items();
                items[frame.mark].inner = @intCast(m.store.matches.len - frame.mark - 1);
                if (frame.function) {
                    if (m.skipSpace(at, end) != end) return false;
                    items[frame.mark].end = frame.after;
                    return m.proceed(frame.next, frame.after, frame.outer_end);
                }
                items[frame.mark].end = at;
                return m.proceed(frame.next, at, end);
            },
            .nonempty => {
                if (m.skipSpace(frame.inner_end, end) == m.skipSpace(at, end)) return false;
                return m.proceed(frame.next, at, end);
            },
        }
    }

    fn run(m: *Matcher, node: *const Node, at: u32, end: u32, k: ?*const Frame) Error!bool {
        m.steps += 1;
        if (m.steps > max_steps) return false;
        const mark = m.store.matches.len;
        switch (node.kind) {
            .keyword, .literal, .basic => {
                const start = m.skipSpace(at, end);
                if (start >= end) return false;
                const leaf_end = try m.leaf(node, start, end) orelse return false;
                if (try m.proceed(k, leaf_end, end)) return true;
            },
            .sequence => {
                const next = Frame{ .kind = .sequence, .node = node, .next = k, .index = 1 };
                if (try m.run(&node.kids[0], at, end, &next)) return true;
            },
            .one_of => {
                for (node.kids) |*kid| {
                    if (try m.run(kid, at, end, k)) return true;
                    m.store.matches.len = mark;
                }
            },
            .any_order, .all_order => {
                const start = m.skipSpace(at, end);
                const group_mark = try m.record(.{ .node = node, .role = .group, .start = start, .end = start });
                const kind: FrameKind = if (node.kind == .any_order) .any_order else .all_order;
                if (try m.group(node, kind, 0, group_mark, at, end, k)) return true;
            },
            .repeat => if (try m.repeat(node, at, end, k)) return true,
            .nonempty => {
                const next = Frame{ .kind = .nonempty, .node = node, .next = k, .inner_end = at };
                if (try m.run(&node.kids[0], at, end, &next)) return true;
            },
            .property, .named => {
                const target = (if (node.kind == .property) m.lookup.property(node.text) else m.lookup.named(node.text)) orelse return false;
                if (node.kind == .named) return m.run(target, at, end, k);
                const start = m.skipSpace(at, end);
                const property_mark = try m.record(.{ .node = node, .role = .property, .start = start, .end = start });
                const next = Frame{ .kind = .close, .node = node, .next = k, .mark = property_mark };
                if (try m.run(target, at, end, &next)) return true;
            },
            .function => {
                const start = m.skipSpace(at, end);
                if (start >= end) return false;
                const token = m.values.items()[start];
                const square = node.text[0] == '[';
                if (square and token.kind != .open_square) return false;
                if (!square and (token.kind != .function or !std.ascii.eqlIgnoreCase(m.values.string(token.value), node.text))) return false;
                const function_mark = try m.record(.{ .node = node, .role = .function, .start = start, .end = token.end });
                const inside = syntax.inside(m.values, start);
                const next = Frame{
                    .kind = .close,
                    .node = node,
                    .next = k,
                    .mark = function_mark,
                    .function = true,
                    .after = token.end,
                    .outer_end = end,
                };
                if (node.kids.len == 0) {
                    if (try m.proceed(&next, inside.start, inside.end)) return true;
                } else if (try m.run(&node.kids[0], inside.start, inside.end, &next)) return true;
            },
        }
        m.store.matches.len = mark;
        return false;
    }

    /// A `||` or `&&` group with the children in `used` matched: one
    /// more, each that is left in turn, or - when enough are - what
    /// follows the group.
    fn group(m: *Matcher, node: *const Node, kind: FrameKind, used: u32, group_mark: u32, at: u32, end: u32, k: ?*const Frame) Error!bool {
        const mark = m.store.matches.len;
        for (node.kids, 0..) |*kid, i| {
            const bit = @as(u32, 1) << @intCast(i);
            if (used & bit != 0) continue;
            const start = m.skipSpace(at, end);
            const part_mark = try m.record(.{ .node = kid, .role = .part, .start = start, .end = start, .payload = @intCast(i) });
            const after_group = Frame{ .kind = kind, .node = node, .next = k, .index = used | bit, .mark = group_mark, .part_from = start };
            const after_part = Frame{ .kind = .close, .node = kid, .next = &after_group, .mark = part_mark };
            if (try m.run(kid, at, end, &after_part)) return true;
            m.store.matches.len = mark;
        }
        const all: u32 = (@as(u32, 1) << @intCast(node.kids.len)) - 1;
        // A `&&` group's parts that may be empty need not be there.
        var may_lack: u32 = 0;
        if (kind == .all_order) for (node.kids, 0..) |*kid, i| {
            if (m.mayBeEmpty(kid, 0)) may_lack |= @as(u32, 1) << @intCast(i);
        };
        const enough = if (kind == .any_order) used != 0 else used | may_lack == all;
        if (!enough) return false;
        const items = m.store.matches.items();
        items[group_mark].inner = @intCast(m.store.matches.len - group_mark - 1);
        items[group_mark].end = at;
        if (try m.proceed(k, at, end)) return true;
        m.store.matches.len = mark;
        return false;
    }

    /// Whether a node matches nothing too (`<color>?`).
    fn mayBeEmpty(m: *const Matcher, node: *const Node, depth: u32) bool {
        if (depth > 16) return false;
        return switch (node.kind) {
            .repeat => node.min == 0 or m.mayBeEmpty(&node.kids[0], depth + 1),
            .sequence, .all_order => for (node.kids) |*kid| {
                if (!m.mayBeEmpty(kid, depth + 1)) break false;
            } else true,
            .one_of => for (node.kids) |*kid| {
                if (m.mayBeEmpty(kid, depth + 1)) break true;
            } else false,
            .named => if (m.lookup.named(node.text)) |target| m.mayBeEmpty(target, depth + 1) else false,
            .property => if (m.lookup.property(node.text)) |target| m.mayBeEmpty(target, depth + 1) else false,
            else => false,
        };
    }

    /// A repetition: as many as match one after another, then fewer while
    /// what follows does not match.
    fn repeat(m: *Matcher, node: *const Node, at: u32, end: u32, k: ?*const Frame) Error!bool {
        const kid = &node.kids[0];
        if (node.max == 1 and !node.comma) {
            // `?`: the part with what follows, each way it can match,
            // then without it.
            const mark = m.store.matches.len;
            if (try m.run(kid, at, end, k)) return true;
            m.store.matches.len = mark;
            return node.min == 0 and try m.proceed(k, at, end);
        }
        // The matches' length and the position after each count, for
        // the last counts reached: what falling back needs.
        const keep = 32;
        var marks: [keep]u32 = undefined;
        var positions: [keep]u32 = undefined;
        var count: u32 = 0;
        var pos = at;
        marks[0] = @intCast(m.store.matches.len);
        positions[0] = at;
        const stop = Frame{ .kind = .stop, .node = node, .next = null };
        while (count < node.max) {
            const before_mark = m.store.matches.len;
            var item_at = pos;
            if (node.comma and count > 0) {
                const comma_at = m.skipSpace(pos, end);
                if (comma_at >= end or m.values.items()[comma_at].kind != .comma) break;
                _ = try m.record(.{ .node = node, .role = .separator, .start = comma_at, .end = comma_at + 1 });
                item_at = comma_at + 1;
            }
            if (!try m.run(kid, item_at, end, &stop)) {
                m.store.matches.len = before_mark;
                break;
            }
            // A repetition that reads nothing would repeat for ever.
            if (m.skipSpace(m.stopped_at, end) == m.skipSpace(pos, end) and m.stopped_at <= pos) {
                m.store.matches.len = before_mark;
                break;
            }
            count += 1;
            pos = m.stopped_at;
            marks[count % keep] = @intCast(m.store.matches.len);
            positions[count % keep] = pos;
        }
        var n = count;
        while (n >= node.min) : (n -= 1) {
            if (count - n >= keep) break;
            m.store.matches.len = marks[n % keep];
            if (try m.proceed(k, positions[n % keep], end)) return true;
            if (n == 0) break;
        }
        m.store.matches.len = marks[0];
        return false;
    }

    /// A keyword, literal or basic type at `at` (white space passed);
    /// where it ends, or null.
    fn leaf(m: *Matcher, node: *const Node, at: u32, end: u32) Error!?u32 {
        const items = m.values.items();
        const token = items[at];
        switch (node.kind) {
            .keyword => {
                if (token.kind != .ident or !std.ascii.eqlIgnoreCase(m.values.string(token.value), node.text)) return null;
                _ = try m.record(.{ .node = node, .role = .leaf, .start = at, .end = token.end });
                return token.end;
            },
            .literal => {
                const ok = switch (node.text[0]) {
                    ',' => token.kind == .comma,
                    else => token.kind == .delim and m.values.text[token.from] == node.text[0],
                };
                if (!ok) return null;
                _ = try m.record(.{ .node = node, .role = .separator, .start = at, .end = token.end });
                return token.end;
            },
            else => return m.basicLeaf(node, at, end),
        }
    }

    fn basicLeaf(m: *Matcher, node: *const Node, at: u32, end: u32) Error!?u32 {
        const items = m.values.items();
        const token = items[at];
        var match = Match{ .node = node, .role = .leaf, .start = at, .end = token.end };
        const anchor_function = token.kind == .function and m.anchors.any() and (node.basic == .length_percentage or node.basic == .length) and
            calc.isAnchorFunction(m.values.string(token.value));
        if (anchor_function or (token.kind == .function and node.basic != .colour and node.basic != .url and calc.isMathFunction(m.values.string(token.value)))) {
            // An angle's unitless zero (`<number [0,0]>`) is the token
            // `0` alone: Chrome 159 takes no `calc(0)` for it (1.44).
            if (node.basic == .number and node.low == 0 and node.high == 0) return null;
            const want = wantOf(node.basic) orelse return null;
            const anchors: calc.Anchors = if (node.basic == .length_percentage or node.basic == .length) m.anchors else .{};
            const parsed = try calc.parse(&m.store.tree, m.memory, m.values, at, .{ .want = want, .anchors = anchors }) orelse return null;
            match.payload = parsed.root;
            match.is_calc = true;
            _ = try m.record(match);
            return token.end;
        }
        const ok: bool = switch (node.basic) {
            .length => (token.kind == .dimension and isUnitOf(m.values, token, .length) and inRange(node, canonical(m.values, token))) or
                (isZero(token) and inRange(node, 0)) or (m.unitless and token.kind == .number and inRange(node, token.number)),
            .percentage => token.kind == .percentage and inRange(node, token.number),
            .length_percentage => (token.kind == .dimension and isUnitOf(m.values, token, .length) and inRange(node, canonical(m.values, token))) or
                (token.kind == .percentage and inRange(node, token.number)) or (isZero(token) and inRange(node, 0)) or
                (m.unitless and token.kind == .number and inRange(node, token.number)),
            .number => token.kind == .number and inRange(node, token.number),
            .integer => token.kind == .number and token.flags.integer and inRange(node, token.number),
            .angle => token.kind == .dimension and isUnitOf(m.values, token, .angle) and inRange(node, canonical(m.values, token)),
            .time => token.kind == .dimension and isUnitOf(m.values, token, .time) and inRange(node, canonical(m.values, token)),
            .frequency => token.kind == .dimension and isUnitOf(m.values, token, .frequency) and inRange(node, canonical(m.values, token)),
            .resolution => token.kind == .dimension and isUnitOf(m.values, token, .resolution) and inRange(node, canonical(m.values, token)),
            .flex => token.kind == .dimension and isUnitOf(m.values, token, .flex) and inRange(node, token.number),
            .colour => colour: {
                const parsed = try colour.parse(m.memory, m.values, at, null) orelse break :colour false;
                if (!m.store.colours.append(m.memory, parsed)) return error.OutOfMemory;
                match.payload = @intCast(m.store.colours.len - 1);
                break :colour true;
            },
            .string => token.kind == .string,
            .opentype_tag => tag: {
                if (token.kind != .string) break :tag false;
                const text = m.values.string(token.value);
                if (text.len != 4) break :tag false;
                for (text) |c| if (c < 0x20 or c > 0x7E) break :tag false;
                break :tag true;
            },
            .url => urlAt(m.values, at),
            .angle_percentage => (token.kind == .dimension and isUnitOf(m.values, token, .angle) and inRange(node, canonical(m.values, token))) or
                (token.kind == .percentage and inRange(node, token.number)),
            .custom_ident => token.kind == .ident and isCustomIdent(m.values.string(token.value), node.excluded),
            .dashed_ident => token.kind == .ident and syntax.isCustomName(m.values.string(token.value)),
            .ident => token.kind == .ident,
            .family_name => family: {
                if (token.kind == .string) break :family true;
                if (token.kind != .ident) break :family false;
                // Words up to what is not one.
                var last = at;
                var i = token.end;
                var words: u32 = 1;
                while (true) {
                    const next = m.skipSpace(i, end);
                    if (next >= end or items[next].kind != .ident) break;
                    last = next;
                    i = items[next].end;
                    words += 1;
                }
                if (words == 1 and !isCustomIdent(m.values.string(token.value), &generic_families)) break :family false;
                for (at..last + 1) |j| {
                    if (items[j].kind == .ident and !isCustomIdent(m.values.string(items[j].value), &.{})) break :family false;
                }
                match.end = items[last].end;
                break :family true;
            },
        };
        if (!ok) return null;
        _ = try m.record(match);
        return match.end;
    }
};

/// The generic families, which a family's name of one word may not be.
pub const generic_families = [_][]const u8{
    "serif",    "sans-serif",    "monospace",    "cursive",    "fantasy", "system-ui", "math", "emoji", "fangsong",
    "ui-serif", "ui-sans-serif", "ui-monospace", "ui-rounded",
};

fn wantOf(b: Basic) ?Want {
    return switch (b) {
        .length => Want.length,
        .percentage => Want.percentage,
        .length_percentage => Want.length_percentage,
        .number => Want.number,
        .integer => Want.integer_value,
        .angle => Want.angle,
        .angle_percentage => Want.angle_percentage,
        .time => Want.time,
        .frequency => Want.frequency,
        .resolution => Want.resolution,
        .flex => Want.flex,
        else => null,
    };
}

fn isZero(token: syntax.Value) bool {
    return token.kind == .number and token.number == 0;
}

fn isUnitOf(values: *const syntax.Values, token: syntax.Value, b: values_module.Base) bool {
    const unit = values_module.unitOf(values.string(token.value)) orelse return false;
    return unit.base() == b;
}

/// A dimension token's value in its kind's canonical unit (for a
/// range's check; a relative unit's value as written).
fn canonical(values: *const syntax.Values, token: syntax.Value) f64 {
    const unit = values_module.unitOf(values.string(token.value)) orelse return token.number;
    return token.number * (unit.canonicalFactor() orelse 1);
}

fn inRange(node: *const Node, number: f64) bool {
    return number >= node.low and number <= node.high;
}

/// Whether a name may be a `<custom-ident>`: none of the CSS-wide
/// keywords, nor `default`, nor the words excluded.
pub fn isCustomIdent(name: []const u8, excluded: []const []const u8) bool {
    for (wide_keywords) |word| if (std.ascii.eqlIgnoreCase(name, word)) return false;
    if (std.ascii.eqlIgnoreCase(name, "default")) return false;
    for (excluded) |word| if (std.ascii.eqlIgnoreCase(name, word)) return false;
    return true;
}

/// A `url(...)` token, or the url() or src() function with a string.
pub fn urlAt(values: *const syntax.Values, at: u32) bool {
    const token = values.items()[at];
    if (token.kind == .url) return true;
    if (token.kind != .function) return false;
    const name = values.string(token.value);
    if (!std.ascii.eqlIgnoreCase(name, "url") and !std.ascii.eqlIgnoreCase(name, "src")) return false;
    var cursor = syntax.Cursor.of(values, syntax.inside(values, at));
    cursor.skipWhitespace();
    if (cursor.kind() != .string) return false;
    cursor.skip();
    cursor.skipWhitespace();
    return cursor.done();
}

/// A url's address: the token's, or the string's in the function.
pub fn urlText(values: *const syntax.Values, at: u32) []const u8 {
    const token = values.items()[at];
    if (token.kind == .url) return values.string(token.value);
    var cursor = syntax.Cursor.of(values, syntax.inside(values, at));
    cursor.skipWhitespace();
    return values.string(cursor.value().value);
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_module.test_memory;

const test_grammars = struct {
    const line_style = compile("none | hidden | dotted | dashed | solid | double | groove | ridge | inset | outset");
    const line_width = compile("<length [0,∞]> | thin | medium | thick");

    fn property(name: []const u8) ?*const Node {
        if (std.mem.eql(u8, name, "border-top-width")) return &line_width;
        return null;
    }

    fn named(name: []const u8) ?*const Node {
        if (std.mem.eql(u8, name, "line-style")) return &line_style;
        if (std.mem.eql(u8, name, "line-width")) return &line_width;
        return null;
    }
};

fn expectMatch(comptime grammar: []const u8, text: []const u8, expected: bool) !void {
    const node = comptime compile(grammar);
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: Store = .{};
    defer store.deinit(test_memory);
    var m = Matcher{
        .values = &values,
        .store = &store,
        .memory = test_memory,
        .lookup = .{ .property = test_grammars.property, .named = test_grammars.named },
    };
    const matched = try m.matchAll(&node, values.all());
    if (matched != expected) {
        std.debug.print("'{s}' against '{s}': {}\n", .{ text, grammar, matched });
        return error.TestUnexpectedResult;
    }
}

test "values matched against CSS's notation" {
    // A `?` part each way it matches (`circle || <length>` takes 10px,
    // then what follows wants the second form), and a `&&` group's
    // empty parts left out, in a list too.
    try expectMatch("[ circle || <length> | ellipse || <length>{2} ]? , <color>", "10px 10px, red", true);
    try expectMatch("[ <color>? && <length>{2} && inset? ]#", "4px 4px green, inset 1px 2px", true);
    try expectMatch("[ <color>? && <length>{2} && inset? ]#", "green inset", false);
    try expectMatch("<length-percentage [0,∞]> | auto", "10px", true);
    try expectMatch("<length-percentage [0,∞]> | auto", "-10px", false);
    try expectMatch("<length-percentage [0,∞]> | auto", "calc(-10px)", true);
    try expectMatch("<length-percentage [0,∞]> | auto", "AUTO", true);
    try expectMatch("<length-percentage [0,∞]> | auto", "auto 1px", false);
    try expectMatch("<line-width> || <line-style> || <color>", "solid 1px red", true);
    try expectMatch("<line-width> || <line-style> || <color>", "red red", false);
    try expectMatch("<line-width> || <line-style> || <color>", "", false);
    try expectMatch("<length>{1,4}", "1px 2px 3px 4px", true);
    try expectMatch("<length>{1,4}", "1px 2px 3px 4px 5px", false);
    try expectMatch("[ <string> <string> ]+", "'a' 'b' 'c' 'd'", true);
    try expectMatch("[ <string> <string> ]+", "'a' 'b' 'c'", false);
    try expectMatch("<family-name>#", "Times New Roman, 'Arial', serif foo", true);
    try expectMatch("<family-name>#", "serif", false);
    try expectMatch("<family-name>#", "a,", false);
    try expectMatch("fit-content( <length-percentage [0,∞]> )", "fit-content(10%)", true);
    try expectMatch("fit-content( <length-percentage [0,∞]> )", "fit-content(10% 1px)", false);
    try expectMatch("<'border-top-width'> && <line-style>", "solid thin", true);
    try expectMatch("<length>+ <length>", "1px 2px 3px", true);
    try expectMatch("[ a? b? ]!", "", false);
    try expectMatch("[ a? b? ]! c", "b c", true);
    try expectMatch("<custom-ident !none>+", "a none", false);
    try expectMatch("<custom-ident !none>+", "a b", true);
    try expectMatch("oblique <angle [-90deg,90deg]>?", "oblique 20deg", true);
    try expectMatch("oblique <angle [-90deg,90deg]>?", "oblique 0.3turn", false);
}
