// SPDX-License-Identifier: MIT
//! The WebVTT reader (`webvtt.zig`) against web-platform-tests'
//! webvtt/parsing cases (BSD-3, fetched by scripts/fetch-wpt.sh into
//! toolchain/wpt), and on cases of its own.
//!
//! The cue text cases (cue-text-parsing/dat/*.dat, html5lib's form) are
//! each put after a cue's timings, as the harness puts them, the file
//! read and its cue's text made a tree, which is written out as the
//! harness writes `getCueAsHTML()`'s fragment and compared. The file
//! cases (file-parsing/support/*.test) hold JavaScript assertions on the
//! cues of a track, which run here on the track read, through an
//! evaluator of just the JavaScript they are written in; the files whose
//! signature is wrong (file-parsing/support/*.vtt) must not load. A case
//! that fails fails the test: none is known to.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const Allocator = mem.Allocator;
const test_options = @import("test_options");
const memory_mod = @import("../memory.zig");
const webvtt = @import("../webvtt.zig");

const test_memory = memory_mod.test_memory;

// --- Python's escapes ----------------------------------------------------------

/// A code point appended as UTF-8; a surrogate as UTF-8 would write it.
fn appendUtf8(out: *std.ArrayList(u8), arena: Allocator, cp: u21) !void {
    var buffer: [4]u8 = undefined;
    const n = std.unicode.utf8Encode(cp, &buffer) catch blk: {
        buffer[0] = @intCast(0xE0 | (cp >> 12));
        buffer[1] = @intCast(0x80 | ((cp >> 6) & 0x3F));
        buffer[2] = @intCast(0x80 | (cp & 0x3F));
        break :blk 3;
    };
    try out.appendSlice(arena, buffer[0..n]);
}

fn hexValue(text: []const u8) ?u21 {
    return std.fmt.parseInt(u21, text, 16) catch null;
}

/// `text` as Python's `bytes(text, 'utf-8').decode('unicode_escape')`
/// makes it, written as UTF-8 again: its escapes read - `\n`, `\x00`,
/// `�`, `\0`, a backslash at a line's end joining it to the next -
/// and every byte past ASCII a Latin-1 character, as that decode reads
/// it.
fn pyUnescape(arena: Allocator, text: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < text.len) {
        const c = text[i];
        if (c != '\\' or i + 1 >= text.len) {
            try appendUtf8(&out, arena, c);
            i += 1;
            continue;
        }
        const e = text[i + 1];
        i += 2;
        switch (e) {
            '\n' => {},
            '\\', '\'', '"' => try out.append(arena, e),
            'a' => try out.append(arena, 0x07),
            'b' => try out.append(arena, 0x08),
            'f' => try out.append(arena, 0x0C),
            'n' => try out.append(arena, '\n'),
            'r' => try out.append(arena, '\r'),
            't' => try out.append(arena, '\t'),
            'v' => try out.append(arena, 0x0B),
            '0'...'7' => {
                var value: u21 = e - '0';
                var k: usize = 0;
                while (k < 2 and i < text.len and text[i] >= '0' and text[i] <= '7') : (k += 1) {
                    value = value * 8 + (text[i] - '0');
                    i += 1;
                }
                try appendUtf8(&out, arena, value);
            },
            'x', 'u', 'U' => {
                const n: usize = switch (e) {
                    'x' => 2,
                    'u' => 4,
                    else => 8,
                };
                if (i + n > text.len) return error.BadEscape;
                try appendUtf8(&out, arena, hexValue(text[i..][0..n]) orelse return error.BadEscape);
                i += n;
            },
            else => {
                try out.append(arena, '\\');
                try appendUtf8(&out, arena, e);
            },
        }
    }
    return out.items;
}

/// `text` without its last character, as Python's `text[:-1]`.
fn withoutLast(text: []const u8) []const u8 {
    if (text.len == 0) return text;
    var n = text.len - 1;
    while (n > 0 and text[n] & 0xC0 == 0x80) n -= 1;
    return text[0..n];
}

// --- cue text cases ------------------------------------------------------------

const TextCase = struct { data: []const u8, expected: []const u8 };

/// The cases of a `.dat` file, read as buildtests.py reads them: each
/// line unescaped, the data and the expected tree each without the line
/// end after their last line.
fn readTextCases(arena: Allocator, text: []const u8) ![]TextCase {
    var cases: std.ArrayList(TextCase) = .empty;
    var data: std.ArrayList(u8) = .empty;
    var expected: std.ArrayList(u8) = .empty;
    const State = enum { none, data, errors, fragment };
    var state: State = .none;
    var at: usize = 0;
    while (at < text.len) {
        const end = if (mem.indexOfScalarPos(u8, text, at, '\n')) |n| n + 1 else text.len;
        const line = text[at..end];
        at = end;
        if (line[0] == '#') {
            if (mem.eql(u8, line, "#data\n")) {
                state = .data;
            } else if (mem.eql(u8, line, "#errors\n")) {
                state = .errors;
            } else if (mem.eql(u8, line, "#document-fragment\n")) {
                state = .fragment;
                try expected.appendSlice(arena, try pyUnescape(arena, line));
            } else return error.BadCase;
            continue;
        }
        switch (state) {
            .data => try data.appendSlice(arena, try pyUnescape(arena, line)),
            .errors => {},
            .fragment => if (mem.eql(u8, line, "\n")) {
                try cases.append(arena, .{ .data = withoutLast(try arena.dupe(u8, data.items)), .expected = withoutLast(try arena.dupe(u8, expected.items)) });
                data.clearRetainingCapacity();
                expected.clearRetainingCapacity();
                state = .none;
            } else {
                try expected.appendSlice(arena, try pyUnescape(arena, line));
            },
            .none => return error.BadCase,
        }
    }
    if (state != .none) try cases.append(arena, .{ .data = withoutLast(data.items), .expected = withoutLast(expected.items) });
    return cases.items;
}

/// A timestamp as `getCueAsHTML()` writes one: `HH:MM:SS.mmm`, the hours
/// two digits or more.
fn writeTime(out: *std.ArrayList(u8), arena: Allocator, seconds: f64) !void {
    const ms: u64 = @intFromFloat(@round(seconds * 1000));
    try out.print(arena, "{d:0>2}:{d:0>2}:{d:0>2}.{d:0>3}", .{ ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000 });
}

fn newLine(out: *std.ArrayList(u8), arena: Allocator, depth: usize) !void {
    try out.appendSlice(arena, "\n| ");
    try out.appendNTimes(arena, ' ', depth * 2);
}

/// The children of `index` written as the harness writes the DOM
/// fragment `getCueAsHTML()` makes of them (§6.5): an element per span,
/// its attributes sorted by name, a processing instruction per
/// timestamp, a string per text.
fn writeChildren(out: *std.ArrayList(u8), arena: Allocator, nodes: []const webvtt.Node, index: u32, depth: usize) !void {
    var child = nodes[index].first;
    while (child != webvtt.none) : (child = nodes[child].next) {
        const n = nodes[child];
        try newLine(out, arena, depth);
        switch (n.kind) {
            .root => return error.RootInTree,
            .text => {
                try out.print(arena, "\"{s}\"", .{n.text});
                continue;
            },
            .timestamp => {
                try out.appendSlice(arena, "<?timestamp ");
                try writeTime(out, arena, n.time);
                try out.append(arena, '>');
                continue;
            },
            else => {},
        }
        const name = switch (n.kind) {
            .italic => "i",
            .bold => "b",
            .underline => "u",
            .ruby => "ruby",
            .ruby_text => "rt",
            else => "span",
        };
        try out.print(arena, "<{s}>", .{name});
        if (n.classes.len > 0) {
            try newLine(out, arena, depth + 1);
            try out.print(arena, "class=\"{s}\"", .{try mem.join(arena, " ", n.classes)});
        }
        if (n.kind == .language) {
            try newLine(out, arena, depth + 1);
            try out.print(arena, "lang=\"{s}\"", .{n.lang});
        }
        if (n.kind == .voice) {
            try newLine(out, arena, depth + 1);
            try out.print(arena, "title=\"{s}\"", .{n.annotation});
        }
        try writeChildren(out, arena, nodes, child, depth + 1);
    }
}

/// A case's cue text as the harness reads it - after a cue's timings in
/// a file -, made a tree and written out.
fn runTextCase(arena: Allocator, data: []const u8) ![]const u8 {
    const file = try mem.concat(arena, u8, &.{ "WEBVTT\n\n00:00.000 --> 00:01.000\n", data });
    var track = (try webvtt.parseFile(test_memory, file)) orelse return error.NotLoaded;
    defer track.deinit(test_memory);
    if (track.cues.len == 0) return error.NoCue;
    var tree = try webvtt.parseCueText(test_memory, track.cues[0].text);
    defer tree.deinit(test_memory);
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(arena, "#document-fragment");
    try writeChildren(&out, arena, tree.nodes, 0, 0);
    return out.items;
}

/// The names of the files of `dir` ending in `suffix`, sorted.
fn listFiles(arena: Allocator, dir: std.Io.Dir, suffix: []const u8) ![][]const u8 {
    const io = testing.io;
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (!mem.endsWith(u8, entry.name, suffix)) continue;
        try names.append(arena, try arena.dupe(u8, entry.name));
    }
    std.sort.insertion([]const u8, names.items, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return mem.order(u8, a, b) == .lt;
        }
    }.less);
    return names.items;
}

test "web-platform-tests' WebVTT cue text cases" {
    if (test_options.wpt_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;
    const dir_path = try std.fmt.allocPrint(arena, "{s}/webvtt/parsing/cue-text-parsing/dat", .{test_options.wpt_dir});
    var dir = std.Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true }) catch return error.SkipZigTest;
    defer dir.close(io);
    var total: usize = 0;
    var passed: usize = 0;
    for (try listFiles(arena, dir, ".dat")) |file| {
        const text = try dir.readFileAlloc(io, file, arena, .limited(1 << 20));
        for (try readTextCases(arena, text), 0..) |case, i| {
            total += 1;
            const got = runTextCase(arena, case.data) catch |err| @errorName(err);
            if (mem.eql(u8, got, case.expected)) {
                passed += 1;
            } else {
                std.debug.print("\nFAILS: {s} #{d}\n--- data:\n{s}\n--- expected:\n{s}\n--- got:\n{s}\n", .{ file, i, case.data, case.expected, got });
            }
        }
    }
    std.debug.print("\nweb-platform-tests' WebVTT cue text parsing: {d} of {d} cases pass\n", .{ passed, total });
    try testing.expect(total > 0);
    try testing.expectEqual(total, passed);
}

// --- JavaScript, as much as the file cases are written in -------------------------

const Tok = struct {
    kind: enum { ident, number, string, punct, eof },
    text: []const u8,
    /// A string's value, its escapes read.
    value: []const u8 = "",
};

const puncts = [_][]const u8{ "===", "!==", "==", "!=", "<=", ">=", "&&", "||", "++", "--", "(", ")", "{", "}", "[", "]", ",", ";", ".", "+", "-", "*", "/", "<", ">", "!", "=", ":", "?" };

fn isIdentByte(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_' or c == '$';
}

fn lex(arena: Allocator, src: []const u8) ![]Tok {
    var toks: std.ArrayList(Tok) = .empty;
    var i: usize = 0;
    outer: while (i < src.len) {
        const c = src[i];
        if (std.ascii.isWhitespace(c)) {
            i += 1;
            continue;
        }
        if (mem.startsWith(u8, src[i..], "//")) {
            i = mem.indexOfScalarPos(u8, src, i, '\n') orelse src.len;
            continue;
        }
        if (mem.startsWith(u8, src[i..], "/*")) {
            i = (mem.indexOfPos(u8, src, i + 2, "*/") orelse return error.JsSyntax) + 2;
            continue;
        }
        if (std.ascii.isDigit(c) or (c == '.' and i + 1 < src.len and std.ascii.isDigit(src[i + 1]))) {
            const start = i;
            while (i < src.len and (std.ascii.isDigit(src[i]) or src[i] == '.')) i += 1;
            if (i < src.len and (src[i] == 'e' or src[i] == 'E')) {
                i += 1;
                if (i < src.len and (src[i] == '+' or src[i] == '-')) i += 1;
                while (i < src.len and std.ascii.isDigit(src[i])) i += 1;
            }
            try toks.append(arena, .{ .kind = .number, .text = src[start..i] });
            continue;
        }
        if (isIdentByte(c)) {
            const start = i;
            while (i < src.len and isIdentByte(src[i])) i += 1;
            try toks.append(arena, .{ .kind = .ident, .text = src[start..i] });
            continue;
        }
        if (c == '\'' or c == '"') {
            const start = i;
            var value: std.ArrayList(u8) = .empty;
            i += 1;
            while (true) : (i += 1) {
                if (i >= src.len) return error.JsSyntax;
                const d = src[i];
                if (d == c) break;
                if (d != '\\') {
                    try value.append(arena, d);
                    continue;
                }
                i += 1;
                if (i >= src.len) return error.JsSyntax;
                switch (src[i]) {
                    'n' => try value.append(arena, '\n'),
                    't' => try value.append(arena, '\t'),
                    'r' => try value.append(arena, '\r'),
                    'b' => try value.append(arena, 0x08),
                    'f' => try value.append(arena, 0x0C),
                    'v' => try value.append(arena, 0x0B),
                    '0' => try value.append(arena, 0),
                    'x' => {
                        if (i + 2 >= src.len) return error.JsSyntax;
                        try appendUtf8(&value, arena, hexValue(src[i + 1 ..][0..2]) orelse return error.JsSyntax);
                        i += 2;
                    },
                    'u' => {
                        if (i + 4 >= src.len) return error.JsSyntax;
                        try appendUtf8(&value, arena, hexValue(src[i + 1 ..][0..4]) orelse return error.JsSyntax);
                        i += 4;
                    },
                    else => |e| try value.append(arena, e),
                }
            }
            i += 1;
            try toks.append(arena, .{ .kind = .string, .text = src[start..i], .value = value.items });
            continue;
        }
        for (puncts) |p| {
            if (mem.startsWith(u8, src[i..], p)) {
                try toks.append(arena, .{ .kind = .punct, .text = p });
                i += p.len;
                continue :outer;
            }
        }
        std.debug.print("\nJavaScript: no token at {s}\n", .{src[i..@min(i + 20, src.len)]});
        return error.JsSyntax;
    }
    try toks.append(arena, .{ .kind = .eof, .text = "" });
    return toks.items;
}

const Expr = union(enum) {
    number: f64,
    string: []const u8,
    ident: []const u8,
    array: []*Expr,
    member: struct { object: *Expr, name: []const u8 },
    index: struct { object: *Expr, index: *Expr },
    call: struct { callee: *Expr, args: []*Expr },
    unary: struct { op: []const u8, operand: *Expr },
    binary: struct { op: []const u8, left: *Expr, right: *Expr },
    function: struct { params: [][]const u8, body: []Stmt },
    /// `name++` or `name--`.
    update: struct { name: []const u8, delta: f64 },
    assign: struct { name: []const u8, value: *Expr },
};

const Stmt = union(enum) {
    declare: struct { name: []const u8, value: ?*Expr },
    expr: *Expr,
    loop: struct { init: ?*Stmt, cond: ?*Expr, update: ?*Expr, body: *Stmt },
    block: []Stmt,
    ret: ?*Expr,
    branch: struct { cond: *Expr, then: *Stmt, otherwise: ?*Stmt },
    empty,
};

const JsParser = struct {
    arena: Allocator,
    toks: []Tok,
    i: usize = 0,

    fn peek(p: *JsParser) Tok {
        return p.toks[p.i];
    }

    fn isPunct(p: *JsParser, s: []const u8) bool {
        const t = p.toks[p.i];
        return t.kind == .punct and mem.eql(u8, t.text, s);
    }

    fn isWord(p: *JsParser, s: []const u8) bool {
        const t = p.toks[p.i];
        return t.kind == .ident and mem.eql(u8, t.text, s);
    }

    fn eat(p: *JsParser, s: []const u8) bool {
        if (!p.isPunct(s)) return false;
        p.i += 1;
        return true;
    }

    fn expect(p: *JsParser, s: []const u8) !void {
        if (p.eat(s)) return;
        std.debug.print("\nJavaScript: {s} wanted, {s} found\n", .{ s, p.peek().text });
        return error.JsSyntax;
    }

    fn name(p: *JsParser) ![]const u8 {
        const t = p.peek();
        if (t.kind != .ident) return error.JsSyntax;
        p.i += 1;
        return t.text;
    }

    fn new(p: *JsParser, e: Expr) !*Expr {
        const node = try p.arena.create(Expr);
        node.* = e;
        return node;
    }

    fn newStmt(p: *JsParser, s: Stmt) !*Stmt {
        const node = try p.arena.create(Stmt);
        node.* = s;
        return node;
    }

    fn program(p: *JsParser) ![]Stmt {
        var stmts: std.ArrayList(Stmt) = .empty;
        while (p.peek().kind != .eof) try stmts.append(p.arena, try p.statement());
        return stmts.items;
    }

    fn block(p: *JsParser) ![]Stmt {
        try p.expect("{");
        var stmts: std.ArrayList(Stmt) = .empty;
        while (!p.eat("}")) try stmts.append(p.arena, try p.statement());
        return stmts.items;
    }

    fn statement(p: *JsParser) anyerror!Stmt {
        if (p.isPunct("{")) return .{ .block = try p.block() };
        if (p.eat(";")) return .empty;
        if (p.isWord("var") or p.isWord("let") or p.isWord("const")) {
            p.i += 1;
            const n = try p.name();
            const value = if (p.eat("=")) try p.expression() else null;
            _ = p.eat(";");
            return .{ .declare = .{ .name = n, .value = value } };
        }
        if (p.isWord("for")) {
            p.i += 1;
            try p.expect("(");
            const init: ?*Stmt = if (p.isPunct(";")) null else try p.newStmt(try p.statement());
            if (init == null) try p.expect(";");
            const cond = if (p.isPunct(";")) null else try p.expression();
            try p.expect(";");
            const update = if (p.isPunct(")")) null else try p.expression();
            try p.expect(")");
            const body = try p.newStmt(try p.statement());
            return .{ .loop = .{ .init = init, .cond = cond, .update = update, .body = body } };
        }
        if (p.isWord("if")) {
            p.i += 1;
            try p.expect("(");
            const cond = try p.expression();
            try p.expect(")");
            const then = try p.newStmt(try p.statement());
            var otherwise: ?*Stmt = null;
            if (p.isWord("else")) {
                p.i += 1;
                otherwise = try p.newStmt(try p.statement());
            }
            return .{ .branch = .{ .cond = cond, .then = then, .otherwise = otherwise } };
        }
        if (p.isWord("return")) {
            p.i += 1;
            const value = if (p.isPunct(";") or p.isPunct("}")) null else try p.expression();
            _ = p.eat(";");
            return .{ .ret = value };
        }
        const e = try p.expression();
        _ = p.eat(";");
        return .{ .expr = e };
    }

    fn expression(p: *JsParser) anyerror!*Expr {
        const left = try p.binary(0);
        if (p.isPunct("=")) {
            if (left.* != .ident) return error.JsSyntax;
            p.i += 1;
            return p.new(.{ .assign = .{ .name = left.ident, .value = try p.expression() } });
        }
        return left;
    }

    const levels = [_][]const []const u8{
        &.{"||"},
        &.{"&&"},
        &.{ "===", "!==", "==", "!=" },
        &.{ "<", ">", "<=", ">=" },
        &.{ "+", "-" },
        &.{ "*", "/" },
    };

    fn binary(p: *JsParser, level: usize) anyerror!*Expr {
        if (level == levels.len) return p.unary();
        var left = try p.binary(level + 1);
        loop: while (true) {
            for (levels[level]) |op| {
                if (p.isPunct(op)) {
                    p.i += 1;
                    const right = try p.binary(level + 1);
                    left = try p.new(.{ .binary = .{ .op = op, .left = left, .right = right } });
                    continue :loop;
                }
            }
            return left;
        }
    }

    fn unary(p: *JsParser) anyerror!*Expr {
        for ([_][]const u8{ "!", "-", "+" }) |op| {
            if (p.isPunct(op)) {
                p.i += 1;
                return p.new(.{ .unary = .{ .op = op, .operand = try p.unary() } });
            }
        }
        return p.postfix();
    }

    fn postfix(p: *JsParser) anyerror!*Expr {
        var e = try p.primary();
        while (true) {
            if (p.eat(".")) {
                e = try p.new(.{ .member = .{ .object = e, .name = try p.name() } });
            } else if (p.eat("[")) {
                const index = try p.expression();
                try p.expect("]");
                e = try p.new(.{ .index = .{ .object = e, .index = index } });
            } else if (p.eat("(")) {
                var args: std.ArrayList(*Expr) = .empty;
                while (!p.eat(")")) {
                    try args.append(p.arena, try p.expression());
                    if (!p.isPunct(")")) try p.expect(",");
                }
                e = try p.new(.{ .call = .{ .callee = e, .args = args.items } });
            } else if (p.isPunct("++") or p.isPunct("--")) {
                if (e.* != .ident) return error.JsSyntax;
                const delta: f64 = if (p.isPunct("++")) 1 else -1;
                p.i += 1;
                e = try p.new(.{ .update = .{ .name = e.ident, .delta = delta } });
            } else return e;
        }
    }

    fn primary(p: *JsParser) anyerror!*Expr {
        const t = p.peek();
        switch (t.kind) {
            .number => {
                p.i += 1;
                return p.new(.{ .number = try std.fmt.parseFloat(f64, t.text) });
            },
            .string => {
                p.i += 1;
                return p.new(.{ .string = t.value });
            },
            .ident => {
                if (mem.eql(u8, t.text, "function")) {
                    p.i += 1;
                    if (p.peek().kind == .ident) p.i += 1;
                    try p.expect("(");
                    var params: std.ArrayList([]const u8) = .empty;
                    while (!p.eat(")")) {
                        try params.append(p.arena, try p.name());
                        if (!p.isPunct(")")) try p.expect(",");
                    }
                    return p.new(.{ .function = .{ .params = params.items, .body = try p.block() } });
                }
                p.i += 1;
                return p.new(.{ .ident = t.text });
            },
            .punct => {
                if (p.eat("(")) {
                    const e = try p.expression();
                    try p.expect(")");
                    return e;
                }
                if (p.eat("[")) {
                    var items: std.ArrayList(*Expr) = .empty;
                    while (!p.eat("]")) {
                        try items.append(p.arena, try p.expression());
                        if (!p.isPunct("]")) try p.expect(",");
                    }
                    return p.new(.{ .array = items.items });
                }
            },
            .eof => {},
        }
        std.debug.print("\nJavaScript: no expression at {s}\n", .{t.text});
        return error.JsSyntax;
    }
};

const Array = struct { items: std.ArrayList(Value) = .empty };

const Closure = struct { params: [][]const u8, body: []Stmt, scope: *Scope };

/// A value of the cases' JavaScript: its own, a cue or a region of the
/// track (by index), and the few objects of the page they reach.
const Value = union(enum) {
    undefined,
    null,
    boolean: bool,
    number: f64,
    string: []const u8,
    array: *Array,
    cue: usize,
    region: usize,
    cues,
    document,
    style_sheets,
    number_object,
    array_object,
    function: *const Closure,
    native: []const u8,
};

const Scope = struct {
    parent: ?*Scope,
    names: std.ArrayList([]const u8) = .empty,
    values: std.ArrayList(Value) = .empty,

    fn find(scope: *Scope, n: []const u8) ?*Value {
        var s: ?*Scope = scope;
        while (s) |at| : (s = at.parent) {
            for (at.names.items, at.values.items) |k, *v| if (mem.eql(u8, k, n)) return v;
        }
        return null;
    }
};

const Interp = struct {
    arena: Allocator,
    track: *const webvtt.Track,
    failures: std.ArrayList([]const u8) = .empty,
    asserts: usize = 0,

    fn declare(in: *Interp, scope: *Scope, n: []const u8, value: Value) !void {
        for (scope.names.items, scope.values.items) |k, *v| {
            if (mem.eql(u8, k, n)) {
                v.* = value;
                return;
            }
        }
        try scope.names.append(in.arena, n);
        try scope.values.append(in.arena, value);
    }

    fn run(in: *Interp, stmts: []Stmt, scope: *Scope) anyerror!?Value {
        for (stmts) |*s| if (try in.exec(s, scope)) |v| return v;
        return null;
    }

    fn exec(in: *Interp, stmt: *Stmt, scope: *Scope) anyerror!?Value {
        switch (stmt.*) {
            .declare => |d| try in.declare(scope, d.name, if (d.value) |e| try in.eval(e, scope) else .undefined),
            .expr => |e| _ = try in.eval(e, scope),
            .block => |b| return in.run(b, scope),
            .empty => {},
            .ret => |e| return if (e) |x| try in.eval(x, scope) else .undefined,
            .branch => |b| {
                if (truthy(try in.eval(b.cond, scope))) return in.exec(b.then, scope);
                if (b.otherwise) |o| return in.exec(o, scope);
            },
            .loop => |l| {
                if (l.init) |init| _ = try in.exec(init, scope);
                var guard: usize = 0;
                while (true) : (guard += 1) {
                    if (guard > 1_000_000) return error.JsEndless;
                    if (l.cond) |cond| if (!truthy(try in.eval(cond, scope))) break;
                    if (try in.exec(l.body, scope)) |v| return v;
                    if (l.update) |u| _ = try in.eval(u, scope);
                }
            },
        }
        return null;
    }

    fn call(in: *Interp, f: Value, args: []const Value) anyerror!Value {
        const closure = switch (f) {
            .function => |c| c,
            else => return error.JsNotAFunction,
        };
        const scope = try in.arena.create(Scope);
        scope.* = .{ .parent = closure.scope };
        for (closure.params, 0..) |param, i| try in.declare(scope, param, if (i < args.len) args[i] else .undefined);
        return (try in.run(closure.body, scope)) orelse .undefined;
    }

    fn global(n: []const u8) ?Value {
        const names = [_]struct { []const u8, Value }{
            .{ "cues", .cues },
            .{ "document", .document },
            .{ "Number", .number_object },
            .{ "Array", .array_object },
            .{ "undefined", .undefined },
            .{ "null", .null },
            .{ "true", .{ .boolean = true } },
            .{ "false", .{ .boolean = false } },
            .{ "assert_equals", .{ .native = "assert_equals" } },
            .{ "assert_not_equals", .{ .native = "assert_not_equals" } },
            .{ "assert_true", .{ .native = "assert_true" } },
            .{ "assert_false", .{ .native = "assert_false" } },
        };
        for (names) |g| if (mem.eql(u8, g[0], n)) return g[1];
        return null;
    }

    fn eval(in: *Interp, expr: *Expr, scope: *Scope) anyerror!Value {
        switch (expr.*) {
            .number => |n| return .{ .number = n },
            .string => |s| return .{ .string = s },
            .ident => |n| {
                if (scope.find(n)) |v| return v.*;
                if (global(n)) |v| return v;
                std.debug.print("\nJavaScript: no variable {s}\n", .{n});
                return error.JsUnknownName;
            },
            .array => |items| {
                const array = try in.arena.create(Array);
                array.* = .{};
                for (items) |e| try array.items.append(in.arena, try in.eval(e, scope));
                return .{ .array = array };
            },
            .function => |f| {
                const closure = try in.arena.create(Closure);
                closure.* = .{ .params = f.params, .body = f.body, .scope = scope };
                return .{ .function = closure };
            },
            .member => |m| return in.get(try in.eval(m.object, scope), m.name),
            .index => |x| {
                const object = try in.eval(x.object, scope);
                const key = try in.eval(x.index, scope);
                const i: usize = switch (key) {
                    .number => |n| if (n >= 0 and @floor(n) == n) @intFromFloat(n) else return .undefined,
                    else => return error.JsBadIndex,
                };
                return switch (object) {
                    .array => |a| if (i < a.items.items.len) a.items.items[i] else .undefined,
                    .cues => if (i < in.track.cues.len) .{ .cue = i } else .undefined,
                    else => error.JsBadIndex,
                };
            },
            .update => |u| {
                const v = scope.find(u.name) orelse return error.JsUnknownName;
                const old = try number(v.*);
                v.* = .{ .number = old + u.delta };
                return .{ .number = old };
            },
            .assign => |a| {
                const value = try in.eval(a.value, scope);
                const v = scope.find(a.name) orelse return error.JsUnknownName;
                v.* = value;
                return value;
            },
            .unary => |u| {
                const v = try in.eval(u.operand, scope);
                return switch (u.op[0]) {
                    '!' => .{ .boolean = !truthy(v) },
                    '-' => .{ .number = -(try number(v)) },
                    else => .{ .number = try number(v) },
                };
            },
            .binary => |b| return in.binary(b.op, try in.eval(b.left, scope), b.right, scope),
            .call => |c| {
                var args: std.ArrayList(Value) = .empty;
                for (c.args) |a| try args.append(in.arena, try in.eval(a, scope));
                if (c.callee.* == .member) {
                    const object = try in.eval(c.callee.member.object, scope);
                    return in.method(object, c.callee.member.name, args.items);
                }
                const f = try in.eval(c.callee, scope);
                if (f == .native) return in.native(f.native, args.items);
                return in.call(f, args.items);
            },
        }
    }

    fn binary(in: *Interp, op: []const u8, left: Value, right_expr: *Expr, scope: *Scope) anyerror!Value {
        if (mem.eql(u8, op, "&&")) return if (!truthy(left)) left else in.eval(right_expr, scope);
        if (mem.eql(u8, op, "||")) return if (truthy(left)) left else in.eval(right_expr, scope);
        const right = try in.eval(right_expr, scope);
        if (mem.eql(u8, op, "+")) {
            if (left == .string or right == .string) {
                return .{ .string = try std.fmt.allocPrint(in.arena, "{s}{s}", .{ try in.toString(left), try in.toString(right) }) };
            }
            return .{ .number = try number(left) + try number(right) };
        }
        if (mem.eql(u8, op, "-")) return .{ .number = try number(left) - try number(right) };
        if (mem.eql(u8, op, "*")) return .{ .number = try number(left) * try number(right) };
        if (mem.eql(u8, op, "/")) return .{ .number = try number(left) / try number(right) };
        if (mem.eql(u8, op, "<")) return .{ .boolean = try number(left) < try number(right) };
        if (mem.eql(u8, op, ">")) return .{ .boolean = try number(left) > try number(right) };
        if (mem.eql(u8, op, "<=")) return .{ .boolean = try number(left) <= try number(right) };
        if (mem.eql(u8, op, ">=")) return .{ .boolean = try number(left) >= try number(right) };
        if (mem.eql(u8, op, "===") or mem.eql(u8, op, "==")) return .{ .boolean = strictEquals(left, right) };
        if (mem.eql(u8, op, "!==") or mem.eql(u8, op, "!=")) return .{ .boolean = !strictEquals(left, right) };
        return error.JsSyntax;
    }

    fn method(in: *Interp, object: Value, n: []const u8, args: []const Value) anyerror!Value {
        switch (object) {
            .array_object => if (mem.eql(u8, n, "from") and args.len > 0) {
                const array = try in.arena.create(Array);
                array.* = .{};
                switch (args[0]) {
                    .cues => for (0..in.track.cues.len) |i| try array.items.append(in.arena, .{ .cue = i }),
                    .array => |a| try array.items.appendSlice(in.arena, a.items.items),
                    else => return error.JsBadCall,
                }
                return .{ .array = array };
            },
            .array => |a| {
                if (mem.eql(u8, n, "forEach") or mem.eql(u8, n, "map")) {
                    if (args.len == 0) return error.JsBadCall;
                    const mapped = try in.arena.create(Array);
                    mapped.* = .{};
                    for (a.items.items, 0..) |item, i| {
                        const v = try in.call(args[0], &.{ item, .{ .number = @floatFromInt(i) }, object });
                        try mapped.items.append(in.arena, v);
                    }
                    return if (n[0] == 'm') .{ .array = mapped } else .undefined;
                }
            },
            else => {},
        }
        std.debug.print("\nJavaScript: no method {s} of a {s}\n", .{ n, @tagName(object) });
        return error.JsBadCall;
    }

    fn native(in: *Interp, n: []const u8, args: []const Value) anyerror!Value {
        in.asserts += 1;
        const message = if (args.len > 2 and args[2] == .string) args[2].string else "";
        if (mem.eql(u8, n, "assert_equals") or mem.eql(u8, n, "assert_not_equals")) {
            if (args.len < 2) return error.JsBadCall;
            const want_equal = n.len == "assert_equals".len;
            if (sameValue(args[0], args[1]) != want_equal) {
                try in.failures.append(in.arena, try std.fmt.allocPrint(in.arena, "{s}: got {s}, {s}{s} {s}", .{
                    n,
                    try in.describe(args[0]),
                    if (want_equal) "expected " else "not expected ",
                    try in.describe(args[1]),
                    message,
                }));
            }
            return .undefined;
        }
        if (mem.eql(u8, n, "assert_true") or mem.eql(u8, n, "assert_false")) {
            if (args.len < 1) return error.JsBadCall;
            const want: Value = .{ .boolean = n.len == "assert_true".len };
            const msg = if (args.len > 1 and args[1] == .string) args[1].string else "";
            if (!sameValue(args[0], want)) {
                try in.failures.append(in.arena, try std.fmt.allocPrint(in.arena, "{s}: got {s} {s}", .{ n, try in.describe(args[0]), msg }));
            }
            return .undefined;
        }
        return error.JsBadCall;
    }

    /// A property of a value, as the page's objects - VTTCue, VTTRegion,
    /// TextTrackCueList, Array - have it.
    fn get(in: *Interp, object: Value, n: []const u8) anyerror!Value {
        const eq = struct {
            fn f(a: []const u8, b: []const u8) bool {
                return mem.eql(u8, a, b);
            }
        }.f;
        switch (object) {
            .array => |a| if (eq(n, "length")) return .{ .number = @floatFromInt(a.items.items.len) },
            .cues => if (eq(n, "length")) return .{ .number = @floatFromInt(in.track.cues.len) },
            .string => |s| if (eq(n, "length")) return .{ .number = @floatFromInt(s.len) },
            .document => if (eq(n, "styleSheets")) return .style_sheets,
            // A track's style sheets are its own, not the page's.
            .style_sheets => if (eq(n, "length")) return .{ .number = 0 },
            .number_object => {
                if (eq(n, "MAX_VALUE")) return .{ .number = std.math.floatMax(f64) };
                if (eq(n, "MIN_VALUE")) return .{ .number = std.math.floatTrueMin(f64) };
            },
            .cue => |i| {
                const cue = &in.track.cues[i];
                if (eq(n, "id")) return .{ .string = cue.id };
                if (eq(n, "text")) return .{ .string = cue.text };
                if (eq(n, "startTime")) return .{ .number = cue.start };
                if (eq(n, "endTime")) return .{ .number = cue.end };
                if (eq(n, "vertical")) return .{ .string = switch (cue.vertical) {
                    .horizontal => "",
                    .rl => "rl",
                    .lr => "lr",
                } };
                if (eq(n, "snapToLines")) return .{ .boolean = cue.snap_to_lines };
                if (eq(n, "line")) return if (cue.line) |l| .{ .number = l } else .{ .string = "auto" };
                if (eq(n, "lineAlign")) return .{ .string = @tagName(cue.line_align) };
                if (eq(n, "position")) return if (cue.position) |p| .{ .number = p } else .{ .string = "auto" };
                if (eq(n, "positionAlign")) return .{ .string = switch (cue.position_align) {
                    .line_left => "line-left",
                    .center => "center",
                    .line_right => "line-right",
                    .auto => "auto",
                } };
                if (eq(n, "size")) return .{ .number = cue.size };
                if (eq(n, "align")) return .{ .string = @tagName(cue.text_align) };
                if (eq(n, "region")) {
                    const region = in.track.regionOf(cue) orelse return .null;
                    return .{ .region = (@intFromPtr(region) - @intFromPtr(in.track.regions.ptr)) / @sizeOf(webvtt.Region) };
                }
            },
            .region => |i| {
                const r = in.track.regions[i];
                if (eq(n, "id")) return .{ .string = r.id };
                if (eq(n, "width")) return .{ .number = r.width };
                if (eq(n, "lines")) return .{ .number = @floatFromInt(r.lines) };
                if (eq(n, "regionAnchorX")) return .{ .number = r.anchor_x };
                if (eq(n, "regionAnchorY")) return .{ .number = r.anchor_y };
                if (eq(n, "viewportAnchorX")) return .{ .number = r.viewport_x };
                if (eq(n, "viewportAnchorY")) return .{ .number = r.viewport_y };
                if (eq(n, "scroll")) return .{ .string = if (r.scroll_up) "up" else "" };
            },
            else => {},
        }
        std.debug.print("\nJavaScript: no property {s} of a {s}\n", .{ n, @tagName(object) });
        return error.JsNoProperty;
    }

    /// A number as JavaScript's `String()` writes it - whole ones without
    /// a point -, or any other value.
    fn toString(in: *Interp, v: Value) ![]const u8 {
        return switch (v) {
            .string => |s| s,
            .number => |n| if (std.math.isNan(n))
                "NaN"
            else if (@floor(n) == n and @abs(n) < 1e21)
                try std.fmt.allocPrint(in.arena, "{d}", .{@as(i128, @intFromFloat(n))})
            else
                try std.fmt.allocPrint(in.arena, "{d}", .{n}),
            .boolean => |b| if (b) "true" else "false",
            .null => "null",
            .undefined => "undefined",
            else => try std.fmt.allocPrint(in.arena, "[{s}]", .{@tagName(v)}),
        };
    }

    fn describe(in: *Interp, v: Value) ![]const u8 {
        return switch (v) {
            .string => |s| std.fmt.allocPrint(in.arena, "\"{s}\"", .{s}),
            .cue, .region => |i| std.fmt.allocPrint(in.arena, "{s} {d}", .{ @tagName(v), i }),
            else => in.toString(v),
        };
    }
};

fn truthy(v: Value) bool {
    return switch (v) {
        .undefined, .null => false,
        .boolean => |b| b,
        .number => |n| n != 0 and !std.math.isNan(n),
        .string => |s| s.len > 0,
        else => true,
    };
}

fn number(v: Value) !f64 {
    return switch (v) {
        .number => |n| n,
        .boolean => |b| if (b) 1 else 0,
        .null => 0,
        else => error.JsNotANumber,
    };
}

fn strictEquals(a: Value, b: Value) bool {
    if (a == .number and b == .number) return a.number == b.number;
    return sameValue(a, b);
}

/// testharness.js's `same_value`: NaN is NaN, and 0 is not -0.
fn sameValue(a: Value, b: Value) bool {
    if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
    return switch (a) {
        .number => |x| blk: {
            const y = b.number;
            if (std.math.isNan(x) or std.math.isNan(y)) break :blk std.math.isNan(x) and std.math.isNan(y);
            if (x == 0 and y == 0) break :blk std.math.signbit(x) == std.math.signbit(y);
            break :blk x == y;
        },
        .string => |s| mem.eql(u8, s, b.string),
        .boolean => |x| x == b.boolean,
        .array => |x| x == b.array,
        .cue => |x| x == b.cue,
        .region => |x| x == b.region,
        .function => |x| x == b.function,
        .native => |x| mem.eql(u8, x, b.native),
        else => true,
    };
}

/// A file case's JavaScript run on the track `file` is read into: null
/// where every assertion holds, else what went wrong.
fn runScript(arena: Allocator, js: []const u8, file: []const u8) !?[]const u8 {
    var track = (try webvtt.parseFile(test_memory, file)) orelse return "the track fails to load";
    defer track.deinit(test_memory);
    var parser: JsParser = .{ .arena = arena, .toks = try lex(arena, js) };
    const stmts = try parser.program();
    var in: Interp = .{ .arena = arena, .track = &track };
    const scope = try arena.create(Scope);
    scope.* = .{ .parent = null };
    _ = in.run(stmts, scope) catch |err| return try std.fmt.allocPrint(arena, "the script stops: {s}", .{@errorName(err)});
    if (in.asserts == 0) return "the script asserts nothing";
    if (in.failures.items.len > 0) return try mem.join(arena, "\n  ", in.failures.items);
    return null;
}

/// A `.test` file split as tools/build.py splits it - its title and
/// metadata, its JavaScript, and after `===` its WebVTT file, Python's
/// escapes read - and run.
fn runTestFile(arena: Allocator, source: []const u8) !?[]const u8 {
    const head = mem.indexOf(u8, source, "\n\n") orelse return error.BadCase;
    const body = source[head + 2 ..];
    const split = mem.indexOf(u8, body, "\n===\n") orelse return error.BadCase;
    return runScript(arena, body[0..split], try pyUnescape(arena, body[split + 5 ..]));
}

test "web-platform-tests' WebVTT file cases" {
    if (test_options.wpt_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;
    const base = try std.fmt.allocPrint(arena, "{s}/webvtt/parsing/file-parsing", .{test_options.wpt_dir});
    var dir = std.Io.Dir.cwd().openDir(io, base, .{}) catch return error.SkipZigTest;
    defer dir.close(io);
    var support = try dir.openDir(io, "support", .{ .iterate = true });
    defer support.close(io);
    var total: usize = 0;
    var passed: usize = 0;

    // The cases written as `.test` files.
    for (try listFiles(arena, support, ".test")) |file| {
        total += 1;
        const source = try support.readFileAlloc(io, file, arena, .limited(1 << 20));
        if (try runTestFile(arena, source)) |why| {
            std.debug.print("\nFAILS: {s}\n  {s}\n", .{ file, why });
        } else passed += 1;
    }
    // The case generated into tests/ without its `.test` file: its
    // JavaScript is in the page, its file beside it.
    {
        total += 1;
        const page = try dir.readFileAlloc(io, "tests/regions-edge-case.html", arena, .limited(1 << 20));
        const open = "var cues = video.textTracks[0].cues;\n    {\n";
        const from = (mem.indexOf(u8, page, open) orelse return error.BadCase) + open.len;
        const to = mem.indexOfPos(u8, page, from, "\n    }\n    this.done();") orelse return error.BadCase;
        const vtt = try dir.readFileAlloc(io, "tests/support/regions-edge-case.vtt", arena, .limited(1 << 20));
        if (try runScript(arena, page[from..to], vtt)) |why| {
            std.debug.print("\nFAILS: regions-edge-case.html\n  {s}\n", .{why});
        } else passed += 1;
    }
    // Every `.vtt` of support/ has a signature that is not one, which
    // signature-invalid.html checks fails to load.
    for (try listFiles(arena, support, ".vtt")) |file| {
        total += 1;
        const bytes = try support.readFileAlloc(io, file, arena, .limited(1 << 20));
        if (try webvtt.parseFile(test_memory, bytes)) |loaded| {
            var track = loaded;
            track.deinit(test_memory);
            std.debug.print("\nFAILS: {s}\n  loads, its signature wrong\n", .{file});
        } else passed += 1;
    }
    std.debug.print("\nweb-platform-tests' WebVTT file parsing: {d} of {d} files pass\n", .{ passed, total });
    try testing.expect(total >= 52);
    try testing.expectEqual(total, passed);
}

test "the WebVTT header-regions case" {
    // tests/header-regions.html checks each cue's region against the JSON
    // its text is; written out here, as that is past the evaluator.
    if (test_options.wpt_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;
    const path = try std.fmt.allocPrint(arena, "{s}/webvtt/parsing/file-parsing/tests/support/header-regions.vtt", .{test_options.wpt_dir});
    const bytes = std.Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(1 << 20)) catch return error.SkipZigTest;
    var track = (try webvtt.parseFile(test_memory, bytes)).?;
    defer track.deinit(test_memory);
    try testing.expectEqual(@as(usize, 10), track.cues.len);
    const Want = struct { width: f64 = 100, lines: u32 = 3, ax: f64 = 0, ay: f64 = 100, vx: f64 = 0, vy: f64 = 100, up: bool = false };
    const wants = [10]?Want{
        null,                                                                             null,                                                    null,             null, .{},
        .{ .width = 32, .lines = 5, .ax = 41, .ay = 20, .vx = 31, .vy = 84, .up = true }, .{ .ax = 41.125, .ay = 20.25, .vx = 32.75, .vy = 32.5 }, .{ .width = 67 }, null, .{ .width = 10, .lines = 5, .ax = 40, .ay = 20, .vx = 30, .vy = 80, .up = true },
    };
    for (track.cues, wants) |*cue, want| {
        const region = track.regionOf(cue);
        if (want) |w| {
            const r = region orelse return error.TestUnexpectedResult;
            try testing.expectEqual(w.width, r.width);
            try testing.expectEqual(w.lines, r.lines);
            try testing.expectEqual(w.ax, r.anchor_x);
            try testing.expectEqual(w.ay, r.anchor_y);
            try testing.expectEqual(w.vx, r.viewport_x);
            try testing.expectEqual(w.vy, r.viewport_y);
            try testing.expectEqual(w.up, r.scroll_up);
        } else try testing.expect(region == null);
    }
}

// --- the reader's own cases ------------------------------------------------------

fn timestamp(text: []const u8) ?f64 {
    var pos: usize = 0;
    const t = webvtt.collectTimestamp(text, &pos) orelse return null;
    return if (pos == text.len) t else null;
}

test "WebVTT timestamps" {
    try testing.expectEqual(@as(?f64, 0), timestamp("00:00.000"));
    try testing.expectEqual(@as(?f64, 62.003), timestamp("01:02.003"));
    try testing.expectEqual(@as(?f64, 59.999), timestamp("00:59.999"));
    try testing.expectEqual(@as(?f64, 3600), timestamp("1:00:00.000"));
    try testing.expectEqual(@as(?f64, 442800.5), timestamp("123:00:00.500"));
    // Two digits over 59 are hours, which want minutes after them.
    try testing.expectEqual(@as(?f64, null), timestamp("60:00.000"));
    try testing.expectEqual(@as(?f64, 216000), timestamp("60:00:00.000"));
    try testing.expectEqual(@as(?f64, null), timestamp("00:60.000"));
    try testing.expectEqual(@as(?f64, null), timestamp("00:00:60.000"));
    try testing.expectEqual(@as(?f64, null), timestamp("00:00.00"));
    try testing.expectEqual(@as(?f64, null), timestamp("00:00,000"));
    try testing.expectEqual(@as(?f64, null), timestamp("0:00.000"));
}

test "a WebVTT cue's settings, the last of a name winning" {
    const file =
        "WEBVTT\n\nfirst\n00:01.000 --> 00:02.500 line:-2,end position:30%,line-right size:50% align:left vertical:rl" ++
        " align:bogus size:200% line:x\nHello\nthere\n\n" ++
        "00:03.000 --> 00:04.000 line:25%,center position:10% region:r\nplain\n";
    var track = (try webvtt.parseFile(test_memory, file)).?;
    defer track.deinit(test_memory);
    try testing.expectEqual(@as(usize, 2), track.cues.len);
    const a = track.cues[0];
    try testing.expectEqualStrings("first", a.id);
    try testing.expectEqualStrings("Hello\nthere", a.text);
    try testing.expectEqual(@as(f64, 1), a.start);
    try testing.expectEqual(@as(f64, 2.5), a.end);
    try testing.expectEqual(@as(?f64, -2), a.line);
    try testing.expect(a.snap_to_lines);
    try testing.expectEqual(webvtt.LineAlign.end, a.line_align);
    try testing.expectEqual(@as(?f64, 30), a.position);
    try testing.expectEqual(webvtt.PositionAlign.line_right, a.position_align);
    try testing.expectEqual(@as(f64, 50), a.size);
    try testing.expectEqual(webvtt.Align.left, a.text_align);
    try testing.expectEqual(webvtt.Vertical.rl, a.vertical);
    const b = track.cues[1];
    try testing.expectEqual(@as(?f64, 25), b.line);
    try testing.expect(!b.snap_to_lines);
    try testing.expectEqual(webvtt.LineAlign.center, b.line_align);
    try testing.expectEqual(webvtt.PositionAlign.auto, b.position_align);
    // No region of that name.
    try testing.expectEqualStrings("", b.region);
}

test "WebVTT STYLE and REGION blocks only before the first cue" {
    const file =
        "WEBVTT\r\n\r\nSTYLE\r\n::cue { color: lime }\r\n\r\n" ++
        "REGION\nid:r1 lines:2\n\n" ++
        "STYLE\n00:00.000 --> 00:01.000 region:r1\nnot a sheet\n\n" ++
        "STYLE\n::cue(b) { color: red }\n\n" ++
        "REGION\nid:r2\n\n" ++
        "00:02.000 --> 00:03.000 region:r2\nlast\x00one\n";
    var track = (try webvtt.parseFile(test_memory, file)).?;
    defer track.deinit(test_memory);
    try testing.expectEqual(@as(usize, 1), track.styles.len);
    try testing.expectEqualStrings("::cue { color: lime }", track.styles[0]);
    try testing.expectEqual(@as(usize, 1), track.regions.len);
    try testing.expectEqual(@as(u32, 2), track.regions[0].lines);
    // A STYLE line before timings is the cue's identifier; after the
    // first cue, a STYLE or REGION block is a cue block without timings,
    // dropped.
    try testing.expectEqual(@as(usize, 2), track.cues.len);
    try testing.expectEqualStrings("STYLE", track.cues[0].id);
    try testing.expectEqualStrings("r1", track.cues[0].region);
    try testing.expectEqual(&track.regions[0], track.regionOf(&track.cues[0]).?);
    try testing.expectEqualStrings("", track.cues[1].region);
    try testing.expectEqualStrings("last\u{FFFD}one", track.cues[1].text);
}

test "WebVTT signatures" {
    const good = [_][]const u8{ "WEBVTT", "WEBVTT\n", "\u{FEFF}WEBVTT\n", "WEBVTT - title\n", "WEBVTT\t", "WEBVTT\r\n" };
    for (good) |file| {
        var track = (try webvtt.parseFile(test_memory, file)) orelse return error.TestUnexpectedResult;
        track.deinit(test_memory);
    }
    const bad = [_][]const u8{ "", "WEBVT", "webvtt\n", "WEBVTTX\n", "\u{FEFF}\u{FEFF}WEBVTT\n", "\xFF\xFEW\x00E\x00B\x00V\x00T\x00T\x00\n\x00", "\x00WEBVTT\n" };
    for (bad) |file| try testing.expect((try webvtt.parseFile(test_memory, file)) == null);
}

test "a WebVTT cue's text tree: languages, voices, references" {
    var tree = try webvtt.parseCueText(test_memory, "<lang en-GB><i.x.y>a&amp;b</i></lang><v  Bob \n Smith>hi&#x41;</v><00:01.500>&bogus;");
    defer tree.deinit(test_memory);
    const nodes = tree.nodes;
    // root, lang, i, "a&b", v, "hiA", timestamp, "&bogus;"
    try testing.expectEqual(@as(usize, 8), nodes.len);
    try testing.expectEqual(webvtt.NodeKind.language, nodes[1].kind);
    try testing.expectEqualStrings("en-GB", nodes[1].annotation);
    try testing.expectEqualStrings("en-GB", nodes[1].lang);
    try testing.expectEqual(webvtt.NodeKind.italic, nodes[2].kind);
    try testing.expectEqualStrings("en-GB", nodes[2].lang);
    try testing.expectEqual(@as(usize, 2), nodes[2].classes.len);
    try testing.expectEqualStrings("y", nodes[2].classes[1]);
    try testing.expectEqualStrings("a&b", nodes[3].text);
    try testing.expectEqualStrings("en-GB", nodes[3].lang);
    try testing.expectEqual(webvtt.NodeKind.voice, nodes[4].kind);
    try testing.expectEqualStrings("Bob Smith", nodes[4].annotation);
    try testing.expectEqualStrings("", nodes[4].lang);
    try testing.expectEqual(@as(u32, 0), nodes[4].parent);
    try testing.expectEqualStrings("hiA", nodes[5].text);
    try testing.expectEqual(webvtt.NodeKind.timestamp, nodes[6].kind);
    try testing.expectEqual(@as(f64, 1.5), nodes[6].time);
    try testing.expectEqualStrings("&bogus;", nodes[7].text);
    try testing.expectEqual(@as(u32, 7), nodes[6].next);
    try testing.expectEqual(webvtt.none, nodes[7].next);
}

/// Memory that runs out after `left` more blocks.
const Failing = struct {
    var left: usize = 0;

    fn alloc(context: ?*anyopaque, n: usize) ?[*]align(8) u8 {
        if (left == 0) return null;
        left -= 1;
        return test_memory.allocFn(context, n);
    }

    fn free(context: ?*anyopaque, block: [*]align(8) u8, n: usize) void {
        test_memory.freeFn(context, block, n);
    }

    const memory: memory_mod.Memory = .{ .allocFn = alloc, .freeFn = free };
};

test "WebVTT read with memory running out gives back what it took" {
    const file = "WEBVTT\n\nSTYLE\n::cue {}\n\nREGION\nid:r\n\n1\n00:00.000 --> 00:01.000 region:r\n<v.a Ann>x\x00<c.b>y</c>&amp;<00:00.500>\n";
    var budget: usize = 0;
    while (true) : (budget += 1) {
        Failing.left = budget;
        const read = webvtt.parseFile(Failing.memory, file) catch continue;
        var track = read.?;
        defer track.deinit(Failing.memory);
        try testing.expectEqual(@as(usize, 1), track.cues.len);
        break;
    }
    budget = 0;
    while (true) : (budget += 1) {
        Failing.left = budget;
        var tree = webvtt.parseCueText(Failing.memory, "<v.a Ann>x<c.b>y</c>&amp;<lang en>z</lang><00:00.500>") catch continue;
        defer tree.deinit(Failing.memory);
        try testing.expectEqual(@as(usize, 9), tree.nodes.len);
        break;
    }
}

test "WebVTT read from noise: no fault, every tree linked whole" {
    const pieces = [_][]const u8{
        "WEBVTT", "\n",     "\n\n", "\r",   "\r\n",   "-->",      " ",      "\t",        "\x0C",   "\x00",
        "<",      ">",      "/",    ".",    "&",      "amp;",     "#x",     "#",         "41;",    "lt",
        "c",      "i",      "b",    "u",    "v",      "lang",     "ruby",   "rt",        "en",     "00:00.000",
        ":",      "00",     "1",    "%",    ",",      "line:",    "size:",  "position:", "align:", "region:",
        "STYLE",  "REGION", "id:",  "NOTE", "\u{E9}", "\u{FEFF}", "lines:", "start",     "center", "end",
    };
    var prng = std.Random.DefaultPrng.init(0x7E87);
    const random = prng.random();
    var buffer: [512]u8 = undefined;
    for (0..3000) |round| {
        var len: usize = 0;
        if (round % 2 == 0) {
            @memcpy(buffer[0..8], "WEBVTT\n\n");
            len = 8;
        }
        const count = random.uintLessThan(usize, 40);
        for (0..count) |_| {
            const piece = pieces[random.uintLessThan(usize, pieces.len)];
            if (len + piece.len > buffer.len) break;
            @memcpy(buffer[len..][0..piece.len], piece);
            len += piece.len;
        }
        const text = buffer[0..len];
        if (try webvtt.parseFile(test_memory, text)) |read| {
            var track = read;
            defer track.deinit(test_memory);
            for (track.cues) |cue| try checkTree(cue.text);
        }
        try checkTree(text);
    }
}

/// `text` made a tree, each node after its parent and found once among
/// its children.
fn checkTree(text: []const u8) !void {
    var tree = try webvtt.parseCueText(test_memory, text);
    defer tree.deinit(test_memory);
    const nodes = tree.nodes;
    try testing.expect(nodes.len > 0 and nodes[0].kind == .root and nodes[0].parent == webvtt.none);
    var seen: usize = 1;
    for (nodes, 0..) |n, i| {
        if (i > 0) try testing.expect(n.parent < i and n.kind != .root);
        var child = n.first;
        while (child != webvtt.none) : (child = nodes[child].next) {
            try testing.expectEqual(@as(u32, @intCast(i)), nodes[child].parent);
            seen += 1;
        }
    }
    try testing.expectEqual(nodes.len, seen);
}
