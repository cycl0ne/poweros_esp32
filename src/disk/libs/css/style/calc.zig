// SPDX-License-Identifier: MIT
//! Math functions (CSS Values 4 and 5): `calc()` and every function that
//! computes - `min()`, `max()`, `clamp()`, `round()`, `mod()`, `rem()`,
//! the trigonometric and exponential ones, `abs()`, `sign()`,
//! `progress()` -, with the constants `e`, `pi`, `infinity` and `NaN`,
//! `sibling-index()` and `sibling-count()`, a relative colour's
//! channels, and anchor positioning's `anchor()` and `anchor-size()`
//! (1.42), in the properties that take them (`Context.anchors`).
//!
//! An expression is read into a tree (`Tree`) and typed as it is read:
//! a length plus an angle is no expression, a length over a length is a
//! number. It is then simplified as CSS Values 4 says, as far as what is
//! known allows: when the sheet is read, the absolute units are folded
//! (`calc(1in + 4px)` is `100px`); when the element is styled, the units
//! of the font and the viewport, the sibling counts and the channels
//! (`Environment`); when the layout knows what a percentage is of, the
//! rest (`resolve`). What is left is written back as CSS writes it,
//! its terms in CSS's order.

const std = @import("std");
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const values_module = @import("values.zig");
const Unit = values_module.Unit;
const Base = values_module.Base;
const Type = values_module.Type;
const Want = values_module.Want;

pub const Error = error{OutOfMemory};

/// An expression too long to be one a sheet means (more terms than a
/// node holds): read as no expression.
pub const Fail = error{ OutOfMemory, Complex };

pub const Op = enum(u8) {
    /// A number, a percentage or a dimension: `number` in `unit`.
    value,
    /// `none`, as `clamp()` takes for a bound it does not set.
    none,
    /// A relative colour's channel; `number` is its index.
    channel,
    sibling_index,
    sibling_count,
    sum,
    product,
    negate,
    invert,
    min,
    max,
    clamp,
    round,
    mod,
    rem,
    sin,
    cos,
    tan,
    asin,
    acos,
    atan,
    atan2,
    pow,
    sqrt,
    hypot,
    log,
    exp,
    abs,
    sign,
    progress,
    /// `anchor()` (1.42): `side` an `AnchorSide`, `number` its
    /// percentage, `name` its anchor's (`Node.name`); its children the
    /// side's math function where `side` is `percent_calc`, then its
    /// fallback where `fallback`.
    anchor,
    /// `anchor-size()` (1.42): `side` an `AnchorSize`, the fallback its
    /// child where `fallback`.
    anchor_size,

    /// The functions' names, in the order of the ops from `min` on.
    const function_names = [_][]const u8{
        "min",      "max",  "clamp", "round", "mod",  "rem",   "sin", "cos", "tan", "asin",
        "acos",     "atan", "atan2", "pow",   "sqrt", "hypot", "log", "exp", "abs", "sign",
        "progress",
    };

    fn isFunction(op: Op) bool {
        return @intFromEnum(op) >= @intFromEnum(Op.min) and @intFromEnum(op) <= @intFromEnum(Op.progress);
    }

    fn isAnchor(op: Op) bool {
        return op == .anchor or op == .anchor_size;
    }

    fn functionName(op: Op) []const u8 {
        return function_names[@intFromEnum(op) - @intFromEnum(Op.min)];
    }
};

pub const Rounding = enum(u8) { nearest, up, down, to_zero };

/// An `anchor()`'s side (1.42).
pub const AnchorSide = enum(u8) { inside, outside, top, left, right, bottom, start, end, self_start, self_end, center, percent, percent_calc };

/// An `anchor-size()`'s size (1.42); `implied` where it names none.
pub const AnchorSize = enum(u8) { implied, width, height, block, @"inline", self_block, self_inline };

/// The writing mode an anchor function is read by (`Node.mode`), its
/// element's as it was computed: whether the start of the horizontal
/// and of the vertical axis are their right and bottom ends, and whether
/// its lines run down (the inline axis vertical).
pub const anchor_x_high: u8 = 1;
pub const anchor_y_high: u8 = 2;
pub const anchor_vertical: u8 = 4;

pub const Node = struct {
    op: Op,
    unit: Unit = .none,
    rounding: Rounding = .nearest,
    /// progress()'s `no-clamp`: the progress is not held to 0 to 1.
    no_clamp: bool = false,
    /// An anchor function's side or size (`AnchorSide`, `AnchorSize`),
    /// whether it has a fallback (its last child), and the writing mode
    /// its logical words are read by (`anchor_x_high` ...), set as its
    /// element is styled (1.42).
    side: u8 = 0,
    fallback: bool = false,
    mode: u8 = 0,
    number: f64 = 0,
    /// The children: `count` indices from `kids` on in the tree's list.
    kids: u32 = 0,
    count: u32 = 0,
    /// An anchor function's anchor name (1.42): 0 for none; in a sheet's
    /// tree its `<dashed-ident>`'s token index in the component values
    /// plus one; in a style's, the address of the name as the style
    /// keeps it.
    name: usize = 0,

    fn isValue(node: Node) bool {
        return node.op == .value;
    }

    fn isNumber(node: Node) bool {
        return node.op == .value and node.unit == .none;
    }
};

/// Expressions' nodes; one tree holds many (each a root index), as a
/// sheet's do.
pub const Tree = struct {
    nodes: List(Node) = .{},
    kids: List(u32) = .{},

    pub fn deinit(tree: *Tree, memory: Memory) void {
        tree.nodes.deinit(memory);
        tree.kids.deinit(memory);
    }

    pub fn node(tree: *const Tree, index: u32) Node {
        return tree.nodes.items()[index];
    }

    pub fn children(tree: *const Tree, index: u32) []const u32 {
        const n = tree.nodes.items()[index];
        return tree.kids.items()[n.kids..][0..n.count];
    }

    pub fn add(tree: *Tree, memory: Memory, node_value: Node, kid_list: []const u32) Error!u32 {
        var n = node_value;
        n.kids = @intCast(tree.kids.len);
        n.count = @intCast(kid_list.len);
        if (!tree.kids.appendSlice(memory, kid_list)) return error.OutOfMemory;
        if (!tree.nodes.append(memory, n)) return error.OutOfMemory;
        return @intCast(tree.nodes.len - 1);
    }

    fn value(tree: *Tree, memory: Memory, number: f64, unit: Unit) Error!u32 {
        return tree.add(memory, .{ .op = .value, .number = number, .unit = unit }, &.{});
    }
};

/// What an expression is read for.
pub const Context = struct {
    want: Want,
    /// A relative colour's channels, by name: each a number. The names
    /// are those of `channel_names`.
    channels: []const []const u8 = &.{},
    /// The anchor functions the property takes (1.42): `anchor()` in an
    /// inset, `anchor-size()` in an inset, a size or a margin.
    anchors: Anchors = .{},
};

/// Which anchor functions an expression may hold (1.42).
pub const Anchors = struct {
    anchor: bool = false,
    size: bool = false,

    pub fn any(a: Anchors) bool {
        return a.anchor or a.size;
    }
};

/// Whether a function of this name is `anchor()` or `anchor-size()`.
pub fn isAnchorFunction(name: []const u8) bool {
    return eql(name, "anchor") or eql(name, "anchor-size");
}

pub const Parsed = struct { root: u32, type: Type };

/// Whether a function of this name is a math function.
pub fn isMathFunction(name: []const u8) bool {
    const f = functionOf(name) orelse return false;
    return f.kind != .anchor and f.kind != .anchor_size;
}

const Function = enum { calc, op, sibling_index, sibling_count, anchor, anchor_size };

fn functionOf(name: []const u8) ?struct { kind: Function, op: Op = .sum } {
    if (eql(name, "calc")) return .{ .kind = .calc };
    if (eql(name, "anchor")) return .{ .kind = .anchor };
    if (eql(name, "anchor-size")) return .{ .kind = .anchor_size };
    if (eql(name, "sibling-index")) return .{ .kind = .sibling_index };
    if (eql(name, "sibling-count")) return .{ .kind = .sibling_count };
    for (Op.function_names, 0..) |function, i| {
        if (eql(name, function)) return .{ .kind = .op, .op = @enumFromInt(@intFromEnum(Op.min) + i) };
    }
    return null;
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

const side_words = [_][]const u8{ "inside", "outside", "top", "left", "right", "bottom", "start", "end", "self-start", "self-end", "center" };
const size_words = [_][]const u8{ "width", "height", "block", "inline", "self-block", "self-inline" };

fn sideWord(word: []const u8) ?AnchorSide {
    for (side_words, 0..) |known, i| if (eql(word, known)) return @enumFromInt(i);
    return null;
}

fn sizeWord(word: []const u8) ?AnchorSize {
    for (size_words, 0..) |known, i| if (eql(word, known)) return @enumFromInt(i + 1);
    return null;
}

/// Reads the math function at `index` - its token a function's - into
/// `tree`, simplified as far as the sheet knows; null when it is no
/// expression of the type the context wants.
pub fn parse(tree: *Tree, memory: Memory, values: *const syntax.Values, index: u32, context: Context) Error!?Parsed {
    var parser = Parser{ .tree = tree, .memory = memory, .values = values, .context = context };
    defer parser.deinit();
    const read = try parser.function(index) orelse return null;
    if (!read.type.matches(context.want)) return null;
    const root = simplify(tree, read.node, tree, memory, .{ .hint = context.want.base }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Complex => return null,
    };
    return .{ .root = root, .type = read.type };
}

const Read = struct { node: u32, type: Type };

const Parser = struct {
    tree: *Tree,
    memory: Memory,
    values: *const syntax.Values,
    context: Context,
    depth: u8 = 0,
    /// The terms and factors of the sums and products being read, and
    /// the arguments of the functions, each level's on top of those of
    /// the level it is in: what a level has read is not on the stack
    /// while the levels in it are read.
    nodes: List(u32) = .{},
    reads: List(Read) = .{},

    const max_depth = 32;
    const max_terms = 64;

    fn deinit(p: *Parser) void {
        p.nodes.deinit(p.memory);
        p.reads.deinit(p.memory);
    }

    fn function(p: *Parser, index: u32) Error!?Read {
        const token = p.values.items()[index];
        if (token.kind != .function) return null;
        const known = functionOf(p.values.string(token.value)) orelse return null;
        if (p.depth >= max_depth) return null;
        p.depth += 1;
        defer p.depth -= 1;
        const range = syntax.inside(p.values, index);
        switch (known.kind) {
            .calc => return p.wholeSum(range),
            .anchor => return if (p.context.anchors.anchor) p.anchorFunction(range) else null,
            .anchor_size => return if (p.context.anchors.size) p.anchorSizeFunction(range) else null,
            .sibling_index, .sibling_count => {
                var cursor = syntax.Cursor.of(p.values, range);
                cursor.skipWhitespace();
                if (!cursor.done()) return null;
                const op: Op = if (known.kind == .sibling_index) .sibling_index else .sibling_count;
                return .{ .node = try p.tree.add(p.memory, .{ .op = op }, &.{}), .type = .number };
            },
            .op => return p.mathFunction(known.op, range),
        }
    }

    /// A sum filling a range, white space around it.
    fn wholeSum(p: *Parser, range: syntax.Range) Error!?Read {
        var cursor = syntax.Cursor.of(p.values, range);
        const read = try p.sum(&cursor) orelse return null;
        cursor.skipWhitespace();
        if (!cursor.done()) return null;
        return read;
    }

    fn sum(p: *Parser, cursor: *syntax.Cursor) Error!?Read {
        var first = try p.product(cursor) orelse return null;
        const base = p.nodes.len;
        defer p.nodes.len = base;
        if (!p.nodes.append(p.memory, first.node)) return error.OutOfMemory;
        while (true) {
            const before = cursor.at;
            cursor.skipWhitespace();
            const spaced_before = cursor.at > before;
            if (cursor.kind() != .delim) {
                cursor.at = before;
                break;
            }
            const sign = p.values.text[cursor.value().from];
            if (sign != '+' and sign != '-') {
                cursor.at = before;
                break;
            }
            // + and - stand between white space, or they would be
            // read as a number's sign.
            if (!spaced_before) return null;
            cursor.skip();
            if (cursor.kind() != .whitespace) return null;
            const next = try p.product(cursor) orelse return null;
            first.type = Type.add(first.type, next.type, p.context.want.base) orelse return null;
            if (p.nodes.len - base == max_terms) return null;
            const term = if (sign == '-') try p.tree.add(p.memory, .{ .op = .negate }, &.{next.node}) else next.node;
            if (!p.nodes.append(p.memory, term)) return error.OutOfMemory;
        }
        if (p.nodes.len - base == 1) return first;
        return .{ .node = try p.tree.add(p.memory, .{ .op = .sum }, p.nodes.items()[base..]), .type = first.type };
    }

    fn product(p: *Parser, cursor: *syntax.Cursor) Error!?Read {
        var first = try p.leaf(cursor) orelse return null;
        const base = p.nodes.len;
        defer p.nodes.len = base;
        if (!p.nodes.append(p.memory, first.node)) return error.OutOfMemory;
        while (true) {
            const before = cursor.at;
            cursor.skipWhitespace();
            if (cursor.kind() != .delim) {
                cursor.at = before;
                break;
            }
            const op = p.values.text[cursor.value().from];
            if (op != '*' and op != '/') {
                cursor.at = before;
                break;
            }
            cursor.skip();
            const next = try p.leaf(cursor) orelse return null;
            if (p.nodes.len - base == max_terms) return null;
            var factor = next.node;
            if (op == '/') {
                first.type = Type.multiply(first.type, next.type.invert()) orelse return null;
                factor = try p.tree.add(p.memory, .{ .op = .invert }, &.{next.node});
            } else {
                first.type = Type.multiply(first.type, next.type) orelse return null;
            }
            if (!p.nodes.append(p.memory, factor)) return error.OutOfMemory;
        }
        if (p.nodes.len - base == 1) return first;
        return .{ .node = try p.tree.add(p.memory, .{ .op = .product }, p.nodes.items()[base..]), .type = first.type };
    }

    fn leaf(p: *Parser, cursor: *syntax.Cursor) Error!?Read {
        cursor.skipWhitespace();
        if (cursor.done()) return null;
        const index = cursor.at;
        const token = cursor.value();
        cursor.skip();
        switch (token.kind) {
            .number => return .{ .node = try p.tree.value(p.memory, token.number, .none), .type = .number },
            .percentage => {
                if (!p.context.want.percent and p.context.want.base != .percent) return null;
                return .{ .node = try p.tree.value(p.memory, token.number, .percent), .type = Type.ofPercent(p.context.want.base) };
            },
            .dimension => {
                const unit = values_module.unitOf(p.values.string(token.value)) orelse return null;
                return .{ .node = try p.tree.value(p.memory, token.number, unit), .type = Type.of(unit) };
            },
            .ident => {
                const name = p.values.string(token.value);
                const constant: ?f64 = if (eql(name, "e"))
                    std.math.e
                else if (eql(name, "pi"))
                    std.math.pi
                else if (eql(name, "infinity"))
                    std.math.inf(f64)
                else if (eql(name, "-infinity"))
                    -std.math.inf(f64)
                else if (eql(name, "nan"))
                    std.math.nan(f64)
                else
                    null;
                if (constant) |number| return .{ .node = try p.tree.value(p.memory, number, .none), .type = .number };
                for (p.context.channels) |channel| {
                    if (!eql(name, channel)) continue;
                    const i = for (channel_names, 0..) |known, j| {
                        if (eql(known, channel)) break j;
                    } else continue;
                    return .{
                        .node = try p.tree.add(p.memory, .{ .op = .channel, .number = @floatFromInt(i) }, &.{}),
                        .type = .number,
                    };
                }
                return null;
            },
            .function => return p.function(index),
            .open_paren => {
                if (p.depth >= max_depth) return null;
                p.depth += 1;
                defer p.depth -= 1;
                return p.wholeSum(syntax.inside(p.values, index));
            },
            else => return null,
        }
    }

    /// A function's arguments, split at its commas, each a sum, put on
    /// `reads`: how many.
    fn arguments(p: *Parser, range: syntax.Range) Error!?usize {
        var cursor = syntax.Cursor.of(p.values, range);
        var count: usize = 0;
        while (true) {
            if (count == max_terms) return null;
            // round()'s strategy and clamp()'s `none` are read by the
            // function; here an argument is a sum, or one of those words.
            cursor.skipWhitespace();
            if (cursor.kind() == .ident) {
                const word = p.values.string(cursor.value().value);
                const rounding: ?Rounding = if (eql(word, "nearest")) .nearest else if (eql(word, "up")) .up else if (eql(word, "down")) .down else if (eql(word, "to-zero")) .to_zero else null;
                if (rounding != null or eql(word, "none")) {
                    const after = cursor.at;
                    cursor.skip();
                    cursor.skipWhitespace();
                    if (cursor.done() or cursor.kind() == .comma) {
                        const node: Node = if (rounding) |r| .{ .op = .round, .rounding = r } else .{ .op = .none };
                        const word_node = try p.tree.add(p.memory, node, &.{});
                        if (!p.reads.append(p.memory, .{ .node = word_node, .type = .number })) return error.OutOfMemory;
                        count += 1;
                        if (cursor.done()) return count;
                        cursor.skip();
                        continue;
                    }
                    cursor.at = after;
                }
            }
            const argument = try p.sum(&cursor) orelse return null;
            if (!p.reads.append(p.memory, argument)) return error.OutOfMemory;
            count += 1;
            cursor.skipWhitespace();
            if (cursor.done()) return count;
            if (cursor.kind() != .comma) return null;
            cursor.skip();
        }
    }

    /// `anchor( <anchor-name>? && <anchor-side> , <length-percentage>? )`
    /// (CSS Anchor Positioning 1 §5.1), as Chrome 159 reads it: the side
    /// a keyword, a percentage or a math function of a percentage alone,
    /// kept as written; a length.
    fn anchorFunction(p: *Parser, range: syntax.Range) Error!?Read {
        var cursor = syntax.Cursor.of(p.values, range);
        var node = Node{ .op = .anchor };
        var side_given = false;
        var side_kid: ?u32 = null;
        var name_given = false;
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done() or cursor.kind() == .comma) break;
            const at = cursor.at;
            const token = cursor.value();
            if (token.kind == .ident and syntax.isCustomName(p.values.string(token.value))) {
                if (name_given) return null;
                name_given = true;
                node.name = at + 1;
                cursor.skip();
                continue;
            }
            if (side_given) return null;
            side_given = true;
            switch (token.kind) {
                .ident => {
                    const word = p.values.string(token.value);
                    const side = sideWord(word) orelse return null;
                    node.side = @intFromEnum(side);
                    if (side == .center) node.number = 50;
                },
                .percentage => {
                    node.side = @intFromEnum(AnchorSide.percent);
                    node.number = token.number;
                },
                .function => {
                    // A math function of a percentage, kept as written.
                    var sub = Parser{ .tree = p.tree, .memory = p.memory, .values = p.values, .context = .{ .want = Want.percentage }, .depth = p.depth };
                    defer sub.deinit();
                    const read = try sub.function(at) orelse return null;
                    if (!read.type.matches(Want.percentage)) return null;
                    node.side = @intFromEnum(AnchorSide.percent_calc);
                    side_kid = read.node;
                },
                else => return null,
            }
            cursor.skip();
        }
        if (!side_given) return null;
        const fallback = try p.anchorFallback(&cursor, true) orelse return null;
        var kids: [2]u32 = undefined;
        var n: usize = 0;
        if (side_kid) |k| {
            kids[n] = k;
            n += 1;
        }
        if (fallback.given) {
            kids[n] = fallback.node;
            n += 1;
            node.fallback = true;
        }
        return .{ .node = try p.tree.add(p.memory, node, kids[0..n]), .type = Type.of(.px) };
    }

    /// `anchor-size( [ <anchor-name> || <anchor-size> ]? , <length-percentage>? )`,
    /// as Chrome 159 reads it: the comma only after a name or a size.
    fn anchorSizeFunction(p: *Parser, range: syntax.Range) Error!?Read {
        var cursor = syntax.Cursor.of(p.values, range);
        var node = Node{ .op = .anchor_size };
        var size_given = false;
        var name_given = false;
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done() or cursor.kind() == .comma) break;
            const token = cursor.value();
            if (token.kind != .ident) break;
            const word = p.values.string(token.value);
            if (syntax.isCustomName(word)) {
                if (name_given) return null;
                name_given = true;
                node.name = cursor.at + 1;
            } else {
                if (size_given) return null;
                const size = sizeWord(word) orelse break;
                size_given = true;
                node.side = @intFromEnum(size);
            }
            cursor.skip();
        }
        const fallback = try p.anchorFallback(&cursor, name_given or size_given) orelse return null;
        if (fallback.given) node.fallback = true;
        const kids: []const u32 = if (fallback.given) &.{fallback.node} else &.{};
        return .{ .node = try p.tree.add(p.memory, node, kids), .type = Type.of(.px) };
    }

    const Fallback = struct { given: bool = false, node: u32 = 0 };

    /// An anchor function's fallback: after a comma where `comma`, a
    /// length-percentage filling the rest - a 0 a length -; none where
    /// nothing is left. Null where what is left is no fallback.
    fn anchorFallback(p: *Parser, cursor: *syntax.Cursor, comma: bool) Error!?Fallback {
        cursor.skipWhitespace();
        if (cursor.done()) return .{};
        if (comma) {
            if (cursor.kind() != .comma) return null;
            cursor.skip();
        }
        const read = try p.sum(cursor) orelse return null;
        cursor.skipWhitespace();
        if (!cursor.done()) return null;
        var node = read.node;
        var t = read.type;
        const n = p.tree.node(node);
        if (n.isNumber() and n.number == 0) {
            node = try p.tree.value(p.memory, 0, .px);
            t = Type.of(.px);
        }
        if (!t.matches(Want.length_percentage)) return null;
        return .{ .given = true, .node = node };
    }

    fn mathFunction(p: *Parser, op: Op, whole: syntax.Range) Error!?Read {
        // progress()'s `no-clamp`, before its first argument.
        var range = whole;
        var no_clamp = false;
        if (op == .progress) {
            var cursor = syntax.Cursor.of(p.values, range);
            cursor.skipWhitespace();
            if (!cursor.done() and cursor.kind() == .ident and eql(p.values.string(cursor.value().value), "no-clamp")) {
                cursor.skip();
                no_clamp = true;
                range.start = cursor.at;
            }
        }
        const base = p.reads.len;
        defer p.reads.len = base;
        const count = try p.arguments(range) orelse return null;
        return p.mathResult(op, p.reads.items()[base..][0..count], no_clamp);
    }

    /// A math function whose arguments are read: what it comes to. A
    /// function of its own, which the recursion through the arguments
    /// does not keep on the stack.
    noinline fn mathResult(p: *Parser, op: Op, args: []const Read, no_clamp: bool) Error!?Read {
        // The words read in place of an argument: a rounding strategy
        // (round()'s first only) and none (clamp()'s bounds only).
        var rounding: Rounding = .nearest;
        var start: usize = 0;
        for (args, 0..) |arg, i| {
            const n = p.tree.node(arg.node);
            if (n.op == .round and n.count == 0) {
                if (op != .round or i != 0) return null;
                rounding = n.rounding;
                start = 1;
            } else if (n.op == .none) {
                if (op != .clamp or i == 1) return null;
            }
        }
        const given = args[start..];
        var kid_list: [max_terms + 1]u32 = undefined;
        var kid_count = given.len;
        for (given, 0..) |arg, i| kid_list[i] = arg.node;
        const result_type: Type = switch (op) {
            .min, .max, .hypot => consistent(given, p.context.want.base) orelse return null,
            .clamp => clamp: {
                if (given.len != 3) return null;
                var bounded: [3]Read = undefined;
                var n: usize = 0;
                for (given) |arg| if (p.tree.node(arg.node).op != .none) {
                    bounded[n] = arg;
                    n += 1;
                };
                break :clamp consistent(bounded[0..n], p.context.want.base) orelse return null;
            },
            .round => round: {
                if (given.len == 1) {
                    // B left out: 1, for a number.
                    if (!given[0].type.isUnitless()) return null;
                    kid_list[1] = try p.tree.value(p.memory, 1, .none);
                    kid_count = 2;
                    break :round Type.number;
                }
                if (given.len != 2) return null;
                break :round consistent(given, p.context.want.base) orelse return null;
            },
            .mod, .rem => if (given.len != 2) return null else consistent(given, p.context.want.base) orelse return null,
            .atan2 => atan2: {
                if (given.len != 2) return null;
                _ = consistent(given, p.context.want.base) orelse return null;
                break :atan2 Type.of(.deg);
            },
            .sin, .cos, .tan => trig: {
                if (given.len != 1) return null;
                const t = given[0].type;
                if (!t.isUnitless() and !(t.single() == .angle and t.hint == null)) return null;
                break :trig Type.number;
            },
            .asin, .acos, .atan => inverse: {
                if (given.len != 1 or !given[0].type.isUnitless()) return null;
                break :inverse Type.of(.deg);
            },
            .pow => if (given.len != 2 or !given[0].type.isUnitless() or !given[1].type.isUnitless()) return null else Type.number,
            .sqrt, .exp => if (given.len != 1 or !given[0].type.isUnitless()) return null else Type.number,
            .log => log: {
                if (given.len < 1 or given.len > 2) return null;
                for (given) |arg| if (!arg.type.isUnitless()) return null;
                break :log Type.number;
            },
            .abs => if (given.len != 1) return null else given[0].type,
            .sign => if (given.len != 1) return null else Type.number,
            .progress => progress: {
                if (given.len != 3) return null;
                const t = consistent(given, p.context.want.base) orelse return null;
                // Of a number, a percentage or one dimension: Chrome 159
                // takes no `10px * 10px` (1.44).
                if (!t.isUnitless() and t.single() == null) return null;
                break :progress Type.number;
            },
            else => return null,
        };
        const node = try p.tree.add(p.memory, .{ .op = op, .rounding = rounding, .no_clamp = no_clamp }, kid_list[0..kid_count]);
        return .{ .node = node, .type = result_type };
    }
};

/// The one type all the arguments add up to.
fn consistent(args: []const Read, of: ?Base) ?Type {
    if (args.len == 0) return null;
    var t = args[0].type;
    for (args[1..]) |arg| t = Type.add(t, arg.type, of) orelse return null;
    return t;
}

// --- simplification -------------------------------------------------------------

/// What is known when an expression is simplified, beyond its absolute
/// units.
pub const Known = struct {
    /// The element's units, its siblings, a relative colour's channels.
    environment: ?*const Environment = null,
    /// What 100% is, in the canonical unit of `hint`.
    basis: ?f64 = null,
    /// What the expression's percentages are of.
    hint: ?Base = null,
    /// A relative colour's channels, by their index in `channel_names`:
    /// known while the sheet is read, where the element's units are not.
    channels: []const f64 = &.{},
    /// Where the anchor functions' names are kept, and the writing mode
    /// they are read by, as the element is styled (1.42).
    anchor_keep: ?*const AnchorKeep = null,
    /// What the anchor functions come to in the layout (1.42).
    anchors: ?*const AnchorHook = null,
    /// The anchor functions taken out: each its fallback, as if no anchor
    /// answered it (`stripAnchors`).
    strip: bool = false,
};

/// An expression with each anchor function its fallback (1.42), in
/// `to`; `hook.invalid` set where one has none.
pub fn stripAnchors(from: *const Tree, root: u32, to: *Tree, memory: Memory, hook: *const AnchorHook) Fail!u32 {
    return simplify(from, root, to, memory, .{ .strip = true, .anchors = hook });
}

/// An element's anchor functions kept with its style (1.42): a name, by
/// its token index, kept where the style keeps its strings - its
/// address -, and the mode (`anchor_x_high` ...).
pub const AnchorKeep = struct {
    context: *anyopaque,
    keep: *const fn (context: *anyopaque, token: u32) Error!usize,
    mode: u8,
};

/// The layout's answers to anchor functions (1.42): `answer` the
/// function's value in px - an inset's length, a size -, null where it
/// has none; `invalid` set where one without a fallback had none.
pub const AnchorHook = struct {
    context: *const anyopaque,
    answer: *const fn (context: *const anyopaque, node: Node, percent: f64, basis: f64) ?f64,
    invalid: *bool,
};

/// Where the units of a font's measures - `ex`, `cap`, `ch` and `ic`,
/// and the root's - are worked out when a value first needs one: the
/// font hook asked then, not for every value.
pub const Measures = struct {
    context: *anyopaque,
    /// Which of the context's fonts the units are of.
    font: u8,
    /// `ex`, `cap`, `ch` and `ic` of `font`, or with `root` of the
    /// root's, in px, and its line of `line-height: normal` - 0 where the
    /// font cannot say (since 1.36).
    measure: *const fn (context: *anyopaque, font: u8, root: bool) [5]f64,
};

/// What one of each unit that needs the element is, in px, and what the
/// element's tree-counting functions and a relative colour's channels
/// are.
pub const Environment = struct {
    em: f64 = 16,
    rem: f64 = 16,
    ex: f64 = 8,
    rex: f64 = 8,
    cap: f64 = 11.2,
    rcap: f64 = 11.2,
    ch: f64 = 8,
    rch: f64 = 8,
    ic: f64 = 16,
    ric: f64 = 16,
    /// Where `ex` to `ric` are worked out, in place of the values above,
    /// where they are not given.
    measures: ?Measures = null,
    lh: f64 = 19.2,
    rlh: f64 = 19.2,
    /// Whether the line height `lh` and `rlh` are of is `normal`: the
    /// font's own line then (`Measures`' fifth), as Chrome takes it, and
    /// `lh` or `rlh` above where it cannot say; and the context's font
    /// `lh` is of where it is not `measures`' - the parent's, for
    /// `line-height` itself (since 1.36).
    lh_normal: bool = false,
    rlh_normal: bool = false,
    lh_font: ?u8 = null,
    /// The viewport's width and height: small, large and dynamic.
    small: [2]f64 = .{ 800, 600 },
    large: [2]f64 = .{ 800, 600 },
    dynamic: [2]f64 = .{ 800, 600 },
    /// The element's lines run down the page: vi and vb swap.
    vertical: bool = false,
    /// The `cq` units' containers, width and height (row 13): whether
    /// there is a size container on the axis, and its size once laid
    /// out; the small viewport's is taken without. A `cq` unit of an axis
    /// with a container sets `queried`.
    container_found: [2]bool = .{ false, false },
    container: [2]?f64 = .{ null, null },
    queried: ?*bool = null,
    sibling_index: f64 = 1,
    sibling_count: f64 = 1,
    /// Set where `sibling-index()` or `sibling-count()` was worked out:
    /// the value is the element's own, not its siblings'.
    sibling_read: ?*bool = null,
    channels: []const f64 = &.{},

    /// A unit of a font's measures, the `which`th of `ex`, `cap`, `ch`
    /// and `ic`, or of the root's: `given` where there is no `measures`.
    fn fontUnit(env: *const Environment, root: bool, which: usize, given: f64) f64 {
        const m = env.measures orelse return given;
        return m.measure(m.context, m.font, root)[which];
    }

    /// `lh`, or with `root` `rlh`: `given` where its line height is not
    /// `normal` or its font cannot say (since 1.36).
    fn lineUnit(env: *const Environment, root: bool, given: f64) f64 {
        if (!(if (root) env.rlh_normal else env.lh_normal)) return given;
        const m = env.measures orelse return given;
        const font = if (root) m.font else env.lh_font orelse m.font;
        const line = m.measure(m.context, font, root)[4];
        return if (line > 0) line else given;
    }

    /// One `cq` unit of an axis, 0 width and 1 height, in px.
    fn containerPx(env: *const Environment, axis: usize) f64 {
        if (env.container_found[axis]) {
            if (env.queried) |q| q.* = true;
        }
        return (env.container[axis] orelse env.small[axis]) / 100;
    }

    /// A unit that needs the element, in px; null for one that does
    /// not.
    pub fn px(env: *const Environment, unit: Unit) ?f64 {
        const inline_axis: usize = if (env.vertical) 1 else 0;
        const block_axis: usize = 1 - inline_axis;
        return switch (unit) {
            .em => env.em,
            .rem => env.rem,
            .ex => env.fontUnit(false, 0, env.ex),
            .rex => env.fontUnit(true, 0, env.rex),
            .cap => env.fontUnit(false, 1, env.cap),
            .rcap => env.fontUnit(true, 1, env.rcap),
            .ch => env.fontUnit(false, 2, env.ch),
            .rch => env.fontUnit(true, 2, env.rch),
            .ic => env.fontUnit(false, 3, env.ic),
            .ric => env.fontUnit(true, 3, env.ric),
            .lh => env.lineUnit(false, env.lh),
            .rlh => env.lineUnit(true, env.rlh),
            .vw, .lvw => env.large[0] / 100,
            .vh, .lvh => env.large[1] / 100,
            .vi, .lvi => env.large[inline_axis] / 100,
            .vb, .lvb => env.large[block_axis] / 100,
            .vmin, .lvmin => @min(env.large[0], env.large[1]) / 100,
            .vmax, .lvmax => @max(env.large[0], env.large[1]) / 100,
            .svw => env.small[0] / 100,
            .svh => env.small[1] / 100,
            .svi => env.small[inline_axis] / 100,
            .svb => env.small[block_axis] / 100,
            .svmin => @min(env.small[0], env.small[1]) / 100,
            .svmax => @max(env.small[0], env.small[1]) / 100,
            .cqw => env.containerPx(0),
            .cqh => env.containerPx(1),
            .cqi => env.containerPx(inline_axis),
            .cqb => env.containerPx(block_axis),
            .cqmin => @min(env.containerPx(inline_axis), env.containerPx(block_axis)),
            .cqmax => @max(env.containerPx(inline_axis), env.containerPx(block_axis)),
            .dvw => env.dynamic[0] / 100,
            .dvh => env.dynamic[1] / 100,
            .dvi => env.dynamic[inline_axis] / 100,
            .dvb => env.dynamic[block_axis] / 100,
            .dvmin => @min(env.dynamic[0], env.dynamic[1]) / 100,
            .dvmax => @max(env.dynamic[0], env.dynamic[1]) / 100,
            else => null,
        };
    }
};

/// The node `root` of `from` simplified into `to` (which may be the same
/// tree), as CSS Values 4 simplifies a calculation with what is known;
/// the index of the result in `to`.
pub fn simplify(from: *const Tree, root: u32, to: *Tree, memory: Memory, known: Known) Fail!u32 {
    const node = from.node(root);
    switch (node.op) {
        .value => {
            var v = node;
            if (v.unit == .percent) {
                if (known.basis) |basis| if (known.hint) |hint| {
                    return to.value(memory, v.number * basis / 100, Unit.canonical(hint));
                };
                return to.value(memory, v.number, .percent);
            }
            if (Unit.canonicalFactor(v.unit)) |factor| {
                if (v.unit.base()) |b| v.unit = Unit.canonical(b);
                v.number *= factor;
            } else if (known.environment) |env| {
                if (env.px(v.unit)) |px| {
                    v.number *= px;
                    v.unit = .px;
                }
            }
            return to.value(memory, v.number, v.unit);
        },
        .none => return to.add(memory, node, &.{}),
        .channel => {
            const i: usize = @intFromFloat(node.number);
            if (i < known.channels.len) return to.value(memory, known.channels[i], .none);
            if (known.environment) |env| {
                if (i < env.channels.len) return to.value(memory, env.channels[i], .none);
            }
            return to.add(memory, node, &.{});
        },
        .sibling_index, .sibling_count => {
            const env = known.environment orelse return to.add(memory, node, &.{});
            if (env.sibling_read) |read| read.* = true;
            return to.value(memory, if (node.op == .sibling_index) env.sibling_index else env.sibling_count, .none);
        },
        .anchor, .anchor_size => return simplifyAnchor(from, root, to, memory, known),
        else => {},
    }
    // An operator: its children first.
    // The indices are copied first: `to` may be `from`, and what is
    // added to it may move its lists.
    var kid_buffer: [Parser.max_terms * 2]u32 = undefined;
    const kid_count = from.children(root).len;
    if (kid_count > kid_buffer.len) return error.Complex;
    @memcpy(kid_buffer[0..kid_count], from.children(root));
    for (kid_buffer[0..kid_count]) |*kid| kid.* = try simplify(from, kid.*, to, memory, known);
    // A length's percentages wait for their basis in a comparison (1.46).
    const wait = known.hint == .length and known.basis == null;
    return combine(node, to, memory, kid_buffer[0..kid_count], known.environment != null, wait);
}

/// An anchor function simplified (1.42): with what its percentages are
/// of known - in the layout -, what the anchors answer it (`Known.anchors`)
/// or its fallback - NaN with neither, `AnchorHook.invalid` set -;
/// else kept, its fallback simplified, its side as written, its name
/// and its element's writing mode kept with it where `Known.anchor_keep`
/// says.
noinline fn simplifyAnchor(from: *const Tree, root: u32, to: *Tree, memory: Memory, known: Known) Fail!u32 {
    var node = from.node(root);
    var kids: [2]u32 = undefined;
    const count = @min(from.children(root).len, 2);
    @memcpy(kids[0..count], from.children(root)[0..count]);
    const side_kid: ?u32 = if (node.op == .anchor and node.side == @intFromEnum(AnchorSide.percent_calc)) kids[0] else null;
    const fallback: ?u32 = if (node.fallback) kids[count - 1] else null;
    if (known.basis != null or known.strip) {
        const basis = known.basis orelse 0;
        if (known.anchors) |hook| {
            // The side's percentage, where a math function gives it.
            var percent = node.number;
            if (side_kid) |k| percent = sidePercent(from, k, memory) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.Complex => std.math.nan(f64),
            };
            if (hook.answer(hook.context, node, percent, basis)) |v| return to.value(memory, v, .px);
        }
        if (fallback) |f| return simplify(from, f, to, memory, known);
        if (known.anchors) |hook| hook.invalid.* = true;
        return to.value(memory, std.math.nan(f64), .px);
    }
    if (known.anchor_keep) |keep| {
        if (node.name != 0) node.name = try keep.keep(keep.context, @intCast(node.name - 1));
        node.mode = keep.mode;
    }
    var out: [2]u32 = undefined;
    var n: usize = 0;
    if (side_kid) |k| {
        out[n] = try copyTree(from, k, to, memory);
        n += 1;
    }
    if (fallback) |f| {
        out[n] = try simplify(from, f, to, memory, known);
        n += 1;
    }
    return to.add(memory, node, out[0..n]);
}

/// The percentage a side's math function comes to.
fn sidePercent(from: *const Tree, root: u32, memory: Memory) Fail!f64 {
    var scratch: Tree = .{};
    defer scratch.deinit(memory);
    const simple = try simplify(from, root, &scratch, memory, .{});
    const n = scratch.node(simple);
    return if (n.op == .value and n.unit == .percent) n.number else std.math.nan(f64);
}

/// The node `root` of `from` and all under it copied into `to` as they
/// are.
fn copyTree(from: *const Tree, root: u32, to: *Tree, memory: Memory) Fail!u32 {
    const node = from.node(root);
    var kid_buffer: [Parser.max_terms * 2]u32 = undefined;
    const kid_count = from.children(root).len;
    if (kid_count > kid_buffer.len) return error.Complex;
    @memcpy(kid_buffer[0..kid_count], from.children(root));
    for (kid_buffer[0..kid_count]) |*kid| kid.* = try copyTree(from, kid.*, to, memory);
    return to.add(memory, node, kid_buffer[0..kid_count]);
}

/// Whether an expression holds an anchor function.
pub fn hasAnchor(tree: *const Tree, root: u32) bool {
    if (tree.node(root).op.isAnchor()) return true;
    for (tree.children(root)) |kid| if (hasAnchor(tree, kid)) return true;
    return false;
}

/// What an anchor function asks (`askOf`): for `anchor()` the percentage
/// of the way from its anchor's left or top edge to its right or bottom
/// one, for `anchor-size()` whether it is the height.
pub const Asked = union(enum) { at: f64, height: bool };

/// What an anchor function asks, read for an inset (`side` 0 to 3:
/// top, right, bottom, left) or a size or margin (4) on `axis` (0
/// across, 1 down) by the writing mode it was styled in (`Node.mode`);
/// null for a side of the other axis, which takes the fallback.
pub fn askOf(node: Node, percent: f64, axis: u8, side: u8) ?Asked {
    const high = if (axis == 0) node.mode & anchor_x_high != 0 else node.mode & anchor_y_high != 0;
    const vertical = node.mode & anchor_vertical != 0;
    if (node.op == .anchor_size) {
        const size: AnchorSize = @enumFromInt(node.side);
        return .{ .height = switch (size) {
            .implied => axis == 1,
            .width => false,
            .height => true,
            .block, .self_block => !vertical,
            .@"inline", .self_inline => vertical,
        } };
    }
    const s: AnchorSide = @enumFromInt(node.side);
    return .{ .at = switch (s) {
        .left => if (axis == 0) 0 else return null,
        .right => if (axis == 0) 100 else return null,
        .top => if (axis == 1) 0 else return null,
        .bottom => if (axis == 1) 100 else return null,
        .center => 50,
        .start, .self_start => if (high) 100 else 0,
        .end, .self_end => if (high) 0 else 100,
        .percent, .percent_calc => if (high) 100 - percent else percent,
        .inside => if (side == 1 or side == 2) 100 else 0,
        .outside => if (side == 1 or side == 2) 0 else 100,
    } };
}

/// An operator whose children are simplified: what it comes to. A
/// function of its own, which the recursion of `simplify` calls once its
/// children are done: what this works with is not on the stack for each
/// level of a tree, only their indices are. `computed`: the lengths are
/// absolute, as a computed value's are.
noinline fn combine(node: Node, to: *Tree, memory: Memory, children: []const u32, computed: bool, wait: bool) Fail!u32 {
    switch (node.op) {
        .negate => {
            const child = to.node(children[0]);
            if (child.isValue()) return to.value(memory, -child.number, child.unit);
            if (child.op == .negate) return to.children(children[0])[0];
            return to.add(memory, .{ .op = .negate }, children);
        },
        .invert => {
            const child = to.node(children[0]);
            if (child.isNumber()) return to.value(memory, 1 / child.number, .none);
            if (child.op == .invert) return to.children(children[0])[0];
            return to.add(memory, .{ .op = .invert }, children);
        },
        .sum => return simplifySum(to, memory, children, computed),
        .product => return simplifyProduct(to, memory, children),
        .min, .max => {
            // Children of one unit are compared now; the rest wait - a
            // length's percentage too (`wait`), whose basis may be
            // negative (a background's position: Chrome 159 resolves
            // `min(0%, 100%)` there; since 1.46).
            var kept: [Parser.max_terms * 2]u32 = undefined;
            var n: usize = 0;
            outer: for (children) |kid| {
                const k = to.node(kid);
                if (k.isValue() and !(wait and k.unit == .percent)) {
                    for (kept[0..n]) |*other| {
                        const o = to.node(other.*);
                        if (o.isValue() and o.unit == k.unit) {
                            const pick = if (node.op == .min) k.number < o.number else k.number > o.number;
                            if (pick or std.math.isNan(k.number)) other.* = kid;
                            continue :outer;
                        }
                    }
                }
                kept[n] = kid;
                n += 1;
            }
            if (n == 1) return kept[0];
            return to.add(memory, .{ .op = node.op }, kept[0..n]);
        },
        else => {},
    }
    // A function of numbers known in one unit is computed; a clamp of
    // percentages waits for their basis, as `min` does (1.46).
    if (sameUnit(to, children)) |unit| compute: {
        if (wait and node.op == .clamp and unit == .percent) break :compute;
        var numbers: [Parser.max_terms * 2]f64 = undefined;
        var bounds: [3]?f64 = .{ null, null, null };
        for (children, 0..) |kid, i| {
            const k = to.node(kid);
            numbers[i] = k.number;
            if (i < 3) bounds[i] = if (k.op == .none) null else k.number;
        }
        if (compute(node, numbers[0..children.len], bounds, unit)) |result| return to.value(memory, result.number, result.unit);
    }
    return to.add(memory, .{ .op = node.op, .rounding = node.rounding, .no_clamp = node.no_clamp }, children);
}

/// How many nodes deep the tree goes from `root`: 1 for a value alone.
pub fn depthOf(tree: *const Tree, root: u32) u32 {
    var most: u32 = 0;
    for (tree.children(root)) |kid| most = @max(most, depthOf(tree, kid));
    return most + 1;
}

fn allValues(tree: *const Tree, kids: []const u32) bool {
    for (kids) |kid| if (!tree.node(kid).isValue()) return false;
    return true;
}

/// The one unit every child is a value in (none counting as any for
/// clamp's bounds); null when they are not all values of one unit.
fn sameUnit(tree: *const Tree, kids: []const u32) ?Unit {
    var unit: ?Unit = null;
    for (kids) |kid| {
        const k = tree.node(kid);
        if (k.op == .none) continue;
        if (!k.isValue()) return null;
        if (unit) |u| {
            if (u != k.unit) return null;
        } else unit = k.unit;
    }
    return unit orelse .none;
}

/// A sum's children flattened, and those of one unit added up. In a
/// computed value a length that comes to 0 is left out of a sum that
/// has more, as browsers write it: `calc(200% - 0px)` is `200%`.
fn simplifySum(to: *Tree, memory: Memory, children: []const u32, computed: bool) Fail!u32 {
    var flat: [Parser.max_terms * 4]u32 = undefined;
    var n: usize = 0;
    for (children) |kid| {
        const k = to.node(kid);
        if (k.op == .sum) {
            for (to.children(kid)) |grandchild| {
                if (n == flat.len) return error.Complex;
                flat[n] = grandchild;
                n += 1;
            }
        } else {
            if (n == flat.len) return error.Complex;
            flat[n] = kid;
            n += 1;
        }
    }
    // Values of one unit added up, where the first of them stood.
    var out: [Parser.max_terms * 4]u32 = undefined;
    var m: usize = 0;
    outer: for (flat[0..n]) |kid| {
        const k = to.node(kid);
        if (k.isValue()) {
            for (out[0..m]) |*other| {
                const o = to.node(other.*);
                if (o.isValue() and o.unit == k.unit) {
                    other.* = try to.value(memory, o.number + k.number, k.unit);
                    continue :outer;
                }
            }
        }
        out[m] = kid;
        m += 1;
    }
    if (computed and m > 1) {
        var kept: usize = 0;
        for (out[0..m]) |kid| {
            const k = to.node(kid);
            if (k.isValue() and k.number == 0 and k.unit == .px) continue;
            out[kept] = kid;
            kept += 1;
        }
        // All of them 0: the first, which nothing was written over.
        m = @max(kept, 1);
    }
    if (m == 1) return out[0];
    return foldDimensions(to, memory, try to.add(memory, .{ .op = .sum }, out[0..m]));
}

fn simplifyProduct(to: *Tree, memory: Memory, children: []const u32) Fail!u32 {
    var flat: [Parser.max_terms * 4]u32 = undefined;
    var n: usize = 0;
    for (children) |kid| {
        const k = to.node(kid);
        if (k.op == .product) {
            for (to.children(kid)) |grandchild| {
                if (n == flat.len) return error.Complex;
                flat[n] = grandchild;
                n += 1;
            }
        } else {
            if (n == flat.len) return error.Complex;
            flat[n] = kid;
            n += 1;
        }
    }
    // The numbers multiplied into one, where the first stood.
    var out: [Parser.max_terms * 4]u32 = undefined;
    var m: usize = 0;
    var number_at: ?usize = null;
    for (flat[0..n]) |kid| {
        const k = to.node(kid);
        if (k.isNumber()) {
            if (number_at) |at| {
                out[at] = try to.value(memory, to.node(out[at]).number * k.number, .none);
                continue;
            }
            number_at = m;
        }
        out[m] = kid;
        m += 1;
    }
    // A number and one value among what is not known (`sibling-index()`):
    // the number multiplied into the value, as browsers do.
    if (number_at) |at| {
        var value_at: ?usize = null;
        var values: usize = 0;
        for (out[0..m], 0..) |kid, i| {
            if (to.node(kid).isValue() and !to.node(kid).isNumber()) {
                value_at = i;
                values += 1;
            }
        }
        if (values == 1 and m > 2) {
            const v = to.node(out[value_at.?]);
            out[value_at.?] = try to.value(memory, v.number * to.node(out[at]).number, v.unit);
            std.mem.copyForwards(u32, out[at .. m - 1], out[at + 1 .. m]);
            m -= 1;
        }
    }
    const factors = out[0..m];
    if (factors.len == 1) return factors[0];
    // A number times a sum of values: the sum, each value multiplied.
    if (factors.len == 2) {
        for (0..2) |i| {
            const number = to.node(factors[i]);
            const other = factors[1 - i];
            if (!number.isNumber() or to.node(other).op != .sum) continue;
            if (!allValues(to, to.children(other))) continue;
            var terms: [Parser.max_terms * 4]u32 = undefined;
            const term_count = to.children(other).len;
            if (term_count > terms.len) return error.Complex;
            @memcpy(terms[0..term_count], to.children(other));
            for (terms[0..term_count]) |*term| {
                const t = to.node(term.*);
                term.* = try to.value(memory, t.number * number.number, t.unit);
            }
            return to.add(memory, .{ .op = .sum }, terms[0..term_count]);
        }
    }
    // Values and inverted values only: multiplied out when what comes
    // out is a single kind of value (or a number).
    var t = Type.number;
    var product: f64 = 1;
    var all_known = true;
    for (factors) |kid| {
        const k = to.node(kid);
        if (k.isValue()) {
            t = Type.multiply(t, Type.of(k.unit)) orelse return to.add(memory, .{ .op = .product }, factors);
            product *= k.number;
        } else if (k.op == .invert and to.node(to.children(kid)[0]).isValue()) {
            const inner = to.node(to.children(kid)[0]);
            t = Type.multiply(t, Type.of(inner.unit).invert()) orelse return to.add(memory, .{ .op = .product }, factors);
            product /= inner.number;
        } else all_known = false;
    }
    if (all_known) {
        if (t.isNumber()) {
            // Units that cancel cancel only when they are the same unit.
            if (unitsCancel(to, factors)) return to.value(memory, product, .none);
        } else if (t.single()) |b| {
            if (unitOfProduct(to, factors, b)) |unit| return to.value(memory, product, unit);
        }
    }
    return foldDimensions(to, memory, try to.add(memory, .{ .op = .product }, factors));
}

/// A product or a sum whose values are all in canonical units worked
/// out, when what comes out is a number or one kind of dimension: CSS
/// Values 4's typed arithmetic, where `(2px * 3px) / 1px` is 6px though
/// no value of its own holds the px² on the way. `index` itself when it
/// cannot be.
fn foldDimensions(to: *Tree, memory: Memory, index: u32) Error!u32 {
    const worked = dimensionsOf(to, index, 0) orelse return index;
    if (worked.type.isNumber()) return to.value(memory, worked.number, .none);
    const b = worked.type.single() orelse return index;
    return to.value(memory, worked.number, Unit.canonical(b));
}

const Dimensioned = struct { number: f64, type: Type };

/// A node's number and type when every value under it is a number or in
/// its kind's canonical unit; null for anything else (a percentage, a
/// unit only the element knows, a function).
fn dimensionsOf(tree: *const Tree, index: u32, depth: u32) ?Dimensioned {
    if (depth > Parser.max_depth * 4) return null;
    const node = tree.node(index);
    switch (node.op) {
        .value => {
            if (node.unit == .none) return .{ .number = node.number, .type = .number };
            const b = node.unit.base() orelse return null;
            if (b == .percent or node.unit != Unit.canonical(b)) return null;
            return .{ .number = node.number, .type = Type.of(node.unit) };
        },
        .negate => {
            const v = dimensionsOf(tree, tree.children(index)[0], depth + 1) orelse return null;
            return .{ .number = -v.number, .type = v.type };
        },
        .invert => {
            const v = dimensionsOf(tree, tree.children(index)[0], depth + 1) orelse return null;
            return .{ .number = 1 / v.number, .type = v.type.invert() };
        },
        .product => {
            var result = Dimensioned{ .number = 1, .type = .number };
            for (tree.children(index)) |kid| {
                const v = dimensionsOf(tree, kid, depth + 1) orelse return null;
                result.number *= v.number;
                result.type = Type.multiply(result.type, v.type) orelse return null;
            }
            return result;
        },
        .sum => {
            var result: ?Dimensioned = null;
            for (tree.children(index)) |kid| {
                const v = dimensionsOf(tree, kid, depth + 1) orelse return null;
                if (result) |*r| {
                    if (!std.mem.eql(i8, &r.type.powers, &v.type.powers)) return null;
                    r.number += v.number;
                } else result = v;
            }
            return result;
        },
        else => return null,
    }
}

/// Whether the units of a product of values that is a number cancel one
/// for one (`1px / 1px` does; `1em / 1px` waits for the element).
fn unitsCancel(tree: *const Tree, factors: []const u32) bool {
    var counts: [@typeInfo(Unit).@"enum".fields.len]i8 = @splat(0);
    for (factors) |kid| {
        const k = tree.node(kid);
        if (k.isValue()) {
            counts[@intFromEnum(k.unit)] += 1;
        } else counts[@intFromEnum(tree.node(tree.children(kid)[0]).unit)] -= 1;
    }
    counts[@intFromEnum(Unit.none)] = 0;
    for (counts) |c| if (c != 0) return false;
    return true;
}

/// The unit of a product of values whose type is one kind to the first
/// power: the one unit of that kind left once the others cancel.
fn unitOfProduct(tree: *const Tree, factors: []const u32, b: Base) ?Unit {
    var counts: [@typeInfo(Unit).@"enum".fields.len]i8 = @splat(0);
    for (factors) |kid| {
        const k = tree.node(kid);
        if (k.isValue()) {
            counts[@intFromEnum(k.unit)] += 1;
        } else counts[@intFromEnum(tree.node(tree.children(kid)[0]).unit)] -= 1;
    }
    counts[@intFromEnum(Unit.none)] = 0;
    var left: ?Unit = null;
    for (counts, 0..) |c, i| {
        if (c == 0) continue;
        if (c != 1 or left != null) return null;
        left = @enumFromInt(i);
    }
    const unit = left orelse return null;
    return if (unit.base() == b) unit else null;
}

pub const Numeric = struct { number: f64, unit: Unit };

/// A function of values in one unit computed (CSS Values 4's rules for
/// each, infinities and NaN and the signs of zeros among them); null for
/// what cannot be computed without more.
fn compute(node: Node, args: []const f64, bounds: [3]?f64, unit: Unit) ?Numeric {
    const inf = std.math.inf(f64);
    const nan = std.math.nan(f64);
    const a = if (args.len > 0) args[0] else 0;
    const b = if (args.len > 1) args[1] else 0;
    const to_rad = std.math.pi / 180.0;
    return switch (node.op) {
        .clamp => clamp: {
            const middle = args[1];
            if (std.math.isNan(middle)) break :clamp .{ .number = nan, .unit = unit };
            var result = middle;
            if (bounds[2]) |high| {
                if (std.math.isNan(high)) break :clamp .{ .number = nan, .unit = unit };
                result = @min(result, high);
            }
            if (bounds[0]) |low| {
                if (std.math.isNan(low)) break :clamp .{ .number = nan, .unit = unit };
                result = @max(low, result);
            }
            break :clamp .{ .number = result, .unit = unit };
        },
        .round => .{ .number = roundValue(node.rounding, a, b), .unit = unit },
        .mod => .{ .number = modValue(a, b), .unit = unit },
        .rem => .{ .number = remValue(a, b), .unit = unit },
        .sin, .cos, .tan => trig: {
            const degrees = if (unit == .deg) a else a / to_rad;
            break :trig .{ .number = trigValue(node.op, degrees), .unit = .none };
        },
        .asin => if (unit != .none) null else .{ .number = std.math.asin(a) / to_rad, .unit = .deg },
        .acos => if (unit != .none) null else .{ .number = std.math.acos(a) / to_rad, .unit = .deg },
        .atan => if (unit != .none) null else .{ .number = std.math.atan(a) / to_rad, .unit = .deg },
        .atan2 => if (!unit.absolute() and unit != .none) null else .{ .number = std.math.atan2(a, b) / to_rad, .unit = .deg },
        .pow => .{ .number = std.math.pow(f64, a, b), .unit = .none },
        .sqrt => .{ .number = @sqrt(a), .unit = .none },
        .hypot => hypot: {
            var total: f64 = 0;
            var infinite = false;
            for (args) |v| {
                if (std.math.isInf(v)) infinite = true;
                total += v * v;
            }
            break :hypot .{ .number = if (infinite) inf else @sqrt(total), .unit = unit };
        },
        .log => .{ .number = if (args.len == 2) @log(a) / @log(b) else @log(a), .unit = .none },
        .exp => .{ .number = @exp(a), .unit = .none },
        .abs => .{ .number = @abs(a), .unit = unit },
        .sign => if (!unit.absolute() and unit != .none) null else .{
            .number = if (std.math.isNan(a)) nan else if (a > 0) 1 else if (a < 0) -1 else a,
            .unit = .none,
        },
        .progress => progress: {
            if (!unit.absolute() and unit != .none and unit != .percent) break :progress null;
            break :progress .{ .number = progressValue(a, b, args[2], node.no_clamp), .unit = .none };
        },
        else => null,
    };
}

/// progress(): how far `at` is from `start` to `end`, held to 0 to 1
/// unless `no-clamp` (CSS Values 5). Where start and end are the same the
/// progress is 0, and without the clamp infinity on the side `at` is on.
fn progressValue(at: f64, start: f64, end: f64, no_clamp: bool) f64 {
    if (start == end) {
        if (!no_clamp or at == start) return 0;
        return if (at > start) std.math.inf(f64) else -std.math.inf(f64);
    }
    const progress = (at - start) / (end - start);
    if (no_clamp or std.math.isNan(progress)) return progress;
    return std.math.clamp(progress, 0, 1);
}

/// sin(), cos() and tan() of an angle in degrees, exact where the angle
/// is a multiple of 90 degrees as CSS asks (tan(90deg) is infinity).
fn trigValue(op: Op, degrees: f64) f64 {
    if (!std.math.isFinite(degrees)) return std.math.nan(f64);
    const turn = @mod(degrees, 360);
    if (@mod(turn, 90) == 0) {
        const quarter: u2 = @intFromFloat(turn / 90);
        const zero_sign: f64 = if (degrees < 0 or (degrees == 0 and std.math.signbit(degrees))) -0.0 else 0.0;
        return switch (op) {
            .sin => switch (quarter) {
                0 => if (degrees == 0) degrees else zero_sign,
                1 => 1,
                2 => zero_sign,
                3 => -1,
            },
            .cos => switch (quarter) {
                0 => 1,
                1, 3 => 0,
                2 => -1,
            },
            else => switch (quarter) {
                0 => if (degrees == 0) degrees else zero_sign,
                1 => std.math.inf(f64),
                2 => zero_sign,
                3 => -std.math.inf(f64),
            },
        };
    }
    const radians = degrees * std.math.pi / 180;
    return switch (op) {
        .sin => @sin(radians),
        .cos => @cos(radians),
        else => @tan(radians),
    };
}

/// round(strategy, a, b), as CSS Values 4 defines it.
fn roundValue(rounding: Rounding, a: f64, b: f64) f64 {
    const inf = std.math.inf(f64);
    if (std.math.isNan(a) or std.math.isNan(b)) return std.math.nan(f64);
    if (b == 0) return std.math.nan(f64);
    if (std.math.isInf(a)) return if (std.math.isInf(b)) std.math.nan(f64) else a;
    const negative_a = a < 0 or (a == 0 and std.math.signbit(a));
    if (std.math.isInf(b)) return switch (rounding) {
        .nearest, .to_zero => if (negative_a) -0.0 else 0.0,
        .up => if (a > 0) inf else if (negative_a) -0.0 else 0.0,
        .down => if (a < 0) -inf else if (negative_a) -0.0 else 0.0,
    };
    const step = @abs(b);
    const lower = @floor(a / step) * step;
    const upper = if (lower == a) a else lower + step;
    const result = switch (rounding) {
        .nearest => if (a - lower < upper - a) lower else upper,
        .up => upper,
        .down => lower,
        .to_zero => if (negative_a) upper else lower,
    };
    if (result == 0 and negative_a) return -0.0;
    return result;
}

fn modValue(a: f64, b: f64) f64 {
    const nan = std.math.nan(f64);
    if (std.math.isNan(a) or std.math.isNan(b) or b == 0 or std.math.isInf(a)) return nan;
    if (std.math.isInf(b)) {
        const a_negative = a < 0 or (a == 0 and std.math.signbit(a));
        return if (a_negative != (b < 0)) nan else a;
    }
    const result = a - b * @floor(a / b);
    if (result == 0) return if (b < 0) -0.0 else 0.0;
    return result;
}

fn remValue(a: f64, b: f64) f64 {
    const nan = std.math.nan(f64);
    if (std.math.isNan(a) or std.math.isNan(b) or b == 0 or std.math.isInf(a)) return nan;
    if (std.math.isInf(b)) return a;
    const result = @rem(a, b);
    if (result == 0) return if (a < 0 or std.math.signbit(a)) -0.0 else 0.0;
    return result;
}

/// The number an expression comes to once everything is known; null
/// while something is not (a percentage without its basis, a unit of the
/// element without the element).
pub fn numeric(tree: *const Tree, root: u32) ?Numeric {
    const node = tree.node(root);
    if (node.op != .value) return null;
    return .{ .number = node.number, .unit = node.unit };
}

/// What a percentage of `basis` and the rest of a length-percentage come
/// to: the expression simplified with the basis known, into a scratch
/// tree, then read. NaN where something is still unknown.
pub fn resolve(tree: *const Tree, root: u32, memory: Memory, basis: f64, hint: Base, environment: ?*const Environment) Error!f64 {
    return resolveWith(tree, root, memory, basis, hint, environment, null);
}

/// `resolve`, its anchor functions answered by `anchors` (1.42).
pub fn resolveWith(tree: *const Tree, root: u32, memory: Memory, basis: f64, hint: Base, environment: ?*const Environment, anchors: ?*const AnchorHook) Error!f64 {
    var scratch: Tree = .{};
    defer scratch.deinit(memory);
    const simple = simplify(tree, root, &scratch, memory, .{ .environment = environment, .basis = basis, .hint = hint, .anchors = anchors }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Complex => return std.math.nan(f64),
    };
    const result = numeric(&scratch, simple) orelse return std.math.nan(f64);
    return result.number;
}

// --- serialization -------------------------------------------------------------

/// Writes a simplified expression back as CSS Values 4 serializes a math
/// function: `calc(...)` around a value or a sum, product, negation or
/// inversion; a function as itself.
pub fn write(out: anytype, tree: *const Tree, root: u32) !void {
    return writeWith(out, tree, root, null);
}

/// `write`, the anchor functions' names those of a sheet's tree - token
/// indices in `names` -, or with none a style's (`Node.name`).
pub fn writeWith(out: anytype, tree: *const Tree, root: u32, names: ?*const syntax.Values) !void {
    const node = tree.node(root);
    if (node.op == .value and !std.math.isFinite(node.number)) {
        try out.writeAll("calc(");
        try writeInfinite(out, node);
        return out.writeAll(")");
    }
    const wrap = switch (node.op) {
        .value, .sum, .product, .negate, .invert, .channel, .none => true,
        else => false,
    };
    if (wrap) try out.writeAll("calc(");
    try writeNode(out, tree, names, root, true);
    if (wrap) try out.writeAll(")");
}

fn writeInfinite(out: anytype, node: Node) !void {
    try out.writeAll(if (std.math.isNan(node.number)) "NaN" else if (node.number > 0) "infinity" else "-infinity");
    if (node.unit != .none) {
        try out.writeAll(" * 1");
        try out.writeAll(node.unit.name());
    }
}

/// A node: `top` when it stands at the top of a math function or of one
/// of its arguments, where a sum or a product needs no parentheses.
fn writeNode(out: anytype, tree: *const Tree, names: ?*const syntax.Values, index: u32, top: bool) !void {
    const node = tree.node(index);
    switch (node.op) {
        .value => {
            if (!std.math.isFinite(node.number)) return writeInfinite(out, node);
            try values_module.writeDimension(out, node.number, node.unit);
        },
        .none => try out.writeAll("none"),
        .channel => try out.print("{s}", .{channelName(node)}),
        .sibling_index => try out.writeAll("sibling-index()"),
        .sibling_count => try out.writeAll("sibling-count()"),
        .anchor, .anchor_size => try writeAnchor(out, tree, names, index),
        .negate => {
            try out.writeAll("(-1 * ");
            try writeNode(out, tree, names, tree.children(index)[0], false);
            try out.writeAll(")");
        },
        .invert => {
            try out.writeAll("(1 / ");
            try writeNode(out, tree, names, tree.children(index)[0], false);
            try out.writeAll(")");
        },
        .sum, .product => {
            var sorted: [Parser.max_terms * 4]u32 = undefined;
            const kids = sortChildren(tree, tree.children(index), &sorted);
            if (!top) try out.writeAll("(");
            for (kids, 0..) |kid, i| {
                const k = tree.node(kid);
                if (node.op == .sum) {
                    if (i == 0) {
                        try writeNode(out, tree, names, kid, false);
                    } else if (k.op == .negate) {
                        try out.writeAll(" - ");
                        try writeNode(out, tree, names, tree.children(kid)[0], false);
                    } else if (k.isValue() and (k.number < 0 or (k.number == 0 and std.math.signbit(k.number))) and std.math.isFinite(k.number)) {
                        try out.writeAll(" - ");
                        try values_module.writeDimension(out, -k.number, k.unit);
                    } else {
                        try out.writeAll(" + ");
                        try writeNode(out, tree, names, kid, false);
                    }
                } else {
                    if (i == 0) {
                        try writeNode(out, tree, names, kid, false);
                    } else if (k.op == .invert) {
                        try out.writeAll(" / ");
                        try writeNode(out, tree, names, tree.children(kid)[0], false);
                    } else {
                        try out.writeAll(" * ");
                        try writeNode(out, tree, names, kid, false);
                    }
                }
            }
            if (!top) try out.writeAll(")");
        },
        else => {
            try out.writeAll(node.op.functionName());
            try out.writeAll("(");
            if (node.op == .round and node.rounding != .nearest) {
                try out.writeAll(roundingName(node.rounding));
                try out.writeAll(", ");
            }
            if (node.op == .progress and node.no_clamp) try out.writeAll("no-clamp ");
            for (tree.children(index), 0..) |kid, i| {
                if (i > 0) try out.writeAll(", ");
                try writeNode(out, tree, names, kid, true);
            }
            try out.writeAll(")");
        },
    }
}

/// An anchor function as Chrome 159 writes it back: its name first, then
/// its side or size, then its fallback - a value alone as itself.
fn writeAnchor(out: anytype, tree: *const Tree, names: ?*const syntax.Values, index: u32) @TypeOf(out.writeAll("")) {
    const node = tree.node(index);
    const kids = tree.children(index);
    try out.writeAll(if (node.op == .anchor) "anchor(" else "anchor-size(");
    var any = false;
    if (node.name != 0) {
        try out.writeAll(anchorName(names, node.name));
        any = true;
    }
    var next: usize = 0;
    if (node.op == .anchor) {
        if (any) try out.writeAll(" ");
        const side: AnchorSide = @enumFromInt(node.side);
        switch (side) {
            .percent => try values_module.writeDimension(out, node.number, .percent),
            .percent_calc => {
                try writeWith(out, tree, kids[0], names);
                next = 1;
            },
            else => try out.writeAll(side_words[node.side]),
        }
        any = true;
    } else if (node.side != 0) {
        if (any) try out.writeAll(" ");
        try out.writeAll(size_words[node.side - 1]);
        any = true;
    }
    if (node.fallback) {
        if (any) try out.writeAll(", ");
        const fb = kids[next];
        const f = tree.node(fb);
        if (f.op == .value and std.math.isFinite(f.number)) try values_module.writeDimension(out, f.number, f.unit) else try writeWith(out, tree, fb, names);
    }
    try out.writeAll(")");
}

/// An anchor function's name as a tree keeps it (`Node.name`).
pub fn anchorName(names: ?*const syntax.Values, name: usize) []const u8 {
    if (names) |values| {
        const token = values.items()[name - 1];
        return values.string(token.value);
    }
    const kept: [*:0]const u8 = @ptrFromInt(name);
    return std.mem.span(kept);
}

fn roundingName(rounding: Rounding) []const u8 {
    return switch (rounding) {
        .nearest => "nearest",
        .up => "up",
        .down => "down",
        .to_zero => "to-zero",
    };
}

/// The channels' names a relative colour may use, in the order the
/// colour module numbers them.
pub const channel_names = [_][]const u8{ "r", "g", "b", "h", "s", "l", "w", "c", "a", "x", "y", "z", "alpha" };

fn channelName(node: Node) []const u8 {
    const i: usize = @intFromFloat(node.number);
    return if (i < channel_names.len) channel_names[i] else "?";
}

/// A sum's or product's children in CSS's order: the number, the
/// percentage, the dimensions by their units' names, then the rest as
/// they stood.
fn sortChildren(tree: *const Tree, kids: []const u32, out: []u32) []const u32 {
    var n: usize = 0;
    for (kids) |kid| if (tree.node(kid).isNumber()) {
        out[n] = kid;
        n += 1;
    };
    for (kids) |kid| {
        const k = tree.node(kid);
        if (k.isValue() and k.unit == .percent) {
            out[n] = kid;
            n += 1;
        }
    }
    const dimensions_start = n;
    for (kids) |kid| {
        const k = tree.node(kid);
        if (k.isValue() and k.unit != .none and k.unit != .percent) {
            out[n] = kid;
            n += 1;
        }
    }
    const Sort = struct {
        fn less(t: *const Tree, x: u32, y: u32) bool {
            return std.ascii.lessThanIgnoreCase(t.node(x).unit.name(), t.node(y).unit.name());
        }
    };
    std.sort.insertion(u32, out[dimensions_start..n], tree, Sort.less);
    for (kids) |kid| if (!tree.node(kid).isValue()) {
        out[n] = kid;
        n += 1;
    };
    return out[0..n];
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_module.test_memory;

fn expectSerialized(text: []const u8, want: Want, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var tree: Tree = .{};
    defer tree.deinit(test_memory);
    const parsed = try parse(&tree, test_memory, &values, 0, .{ .want = want });
    if (expected == null) {
        if (parsed != null) {
            std.debug.print("{s}: expected invalid\n", .{text});
            return error.TestUnexpectedResult;
        }
        return;
    }
    const result = parsed orelse {
        std.debug.print("{s}: invalid\n", .{text});
        return error.TestUnexpectedResult;
    };
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try write(&writer, &tree, result.root);
    try testing.expectEqualStrings(expected.?, writer.buffered());
}

test "calc() serialized as CSS Values 4 and WPT have it" {
    const lp = Want.length_percentage;
    try expectSerialized("calc(10px + 1vmin + 10%)", lp, "calc(10% + 10px + 1vmin)");
    try expectSerialized("calc(1vmin - 10px)", lp, "calc(-10px + 1vmin)");
    try expectSerialized("calc(-10px + 1em)", lp, "calc(1em - 10px)");
    try expectSerialized("calc(1in + 4px)", lp, "calc(100px)");
    try expectSerialized("min(1px, 2px)", lp, "calc(1px)");
    try expectSerialized("min(20px, 10%)", lp, "min(20px, 10%)");
    try expectSerialized("min(10% + 30px, 5em + 5%)", lp, "min(10% + 30px, 5% + 5em)");
    try expectSerialized("calc(min(10% + 1px) + max(1em + 10%) + min(10% + 20px))", lp, "calc(30% + 1em + 21px)");
    try expectSerialized("max((min(10%, 30px) + 10px) * 2 + 10px, 5em + 5%)", lp, "max(10px + (2 * (10px + min(10%, 30px))), 5% + 5em)");
    try expectSerialized("calc(1px * NaN)", lp, "calc(NaN * 1px)");
    try expectSerialized("calc(1px * -infinity)", lp, "calc(-infinity * 1px)");
    try expectSerialized("calc(1px * 1/infinity)", lp, "calc(0px)");
    try expectSerialized("calc(1 * min(NaN * 2px, NaN * 4em))", lp, "calc(1 * min(NaN * 1px, NaN * 1em))");
    try expectSerialized("calc(1px * clamp(-inFinity, infinity, 10))", lp, "calc(10px)");
    try expectSerialized("calc(1px+2px)", lp, null);
    try expectSerialized("calc(1px + 2)", lp, null);
    try expectSerialized("calc(1px * 2px)", lp, null);
    try expectSerialized("calc(10px / 1px)", Want.number, "calc(10)");
    try expectSerialized("round(1.1,1)", Want.number, "calc(1)");
    try expectSerialized("calc(round(1,0))", Want.number, "calc(NaN)");
    try expectSerialized("round(up, 1.1, 1)", Want.number, "calc(2)");
    try expectSerialized("sin(90deg)", Want.number, "calc(1)");
    try expectSerialized("tan(90deg)", Want.number, "calc(infinity)");
    try expectSerialized("atan2(1px, 1px)", Want.angle, "calc(45deg)");
    try expectSerialized("calc(sibling-index() * 2px)", lp, "calc(2px * sibling-index())");
}

test "an expression resolved once the element and the basis are known" {
    var values = try syntax.read(test_memory, "calc(50% - 2em + 1vw)", .{});
    defer values.deinit(test_memory);
    var tree: Tree = .{};
    defer tree.deinit(test_memory);
    const parsed = (try parse(&tree, test_memory, &values, 0, .{ .want = Want.length_percentage })).?;
    const env = Environment{ .em = 10, .large = .{ 1000, 500 } };
    try testing.expectApproxEqAbs(@as(f64, 100 - 20 + 10), try resolve(&tree, parsed.root, test_memory, 200, .length, &env), 1e-9);
    try testing.expectEqual(@as(f64, 2), roundValue(.nearest, 1.5, 1));
    try testing.expectEqual(@as(f64, -1), roundValue(.nearest, -1.5, 1));
    try testing.expect(std.math.signbit(roundValue(.nearest, -0.4, 1)));
    try testing.expectEqual(@as(f64, 1), modValue(-5, 3));
    try testing.expectEqual(@as(f64, -2), remValue(-5, 3));
}
