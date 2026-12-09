// SPDX-License-Identifier: MIT
//! regexpsuite: regexp.library held against test262's generated tests of
//! regular expressions - the Unicode property escapes of every property
//! a pattern may name, at the Unicode version of unicode.library's
//! tables; the properties of strings and the `v` flag's class sets; the
//! class escapes `\d`, `\s`, `\w` and their complements. Run by
//! `./zig build regexp-suite` on what scripts/fetch-test262.sh put in
//! toolchain/test262, from the build's root.
//!
//! The suite's files are JavaScript a generator writes in a few fixed
//! shapes, and only those shapes are read; a file holding anything else
//! is a failure of its own, so that nothing is passed by not being read.
//! Each case is patterns compiled and texts matched through the
//! library's jump table:
//!
//! - `testPropertyEscapes(re, symbols, ...)`: the text of every code
//!   point of a `buildString` list matched whole by `re`
//!   (`^\p{...}+$`), and where it is not, each code point alone - the
//!   suite's harness asks the same.
//! - `testPropertyOfStrings` and `testExtendedCharacterClass`: the
//!   strings that must match matched joined, or each alone; those that
//!   must not, not joined, or none alone.
//! - The class escapes: each of the file's three patterns (no flag, `u`,
//!   `v`) against its text, to match where the file's name says
//!   positive and not to where it says negative, joined or each code
//!   point alone.
//! - A file the suite marks negative: each pattern in it refused by the
//!   compiler; any other pattern standing alone must compile, and an
//!   `assert(re.test("..."))` must match.
//!
//! A code point goes into a text as UTF-8. A surrogate, which UTF-8
//! never holds, goes in as the stray byte the library reads as it where
//! there is one (U+DC80 to U+DCFF) and is left out elsewhere; the counts
//! at the end say how many were left out.
//!
//! A case that fails is named with what failed. One that is on
//! tools/regexpsuite/suite-fail.txt is known; one that fails and is not
//! there, or is there and passes, fails the run.
//!
//! It is a test, because exec stands up on the host only in a test
//! build, run as a program rather than by the test runner, so that it
//! may print. The library's memory is a region of its own added to
//! exec's, large enough for the backtracking of a text of every code
//! point.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const host_rom = @import("host_rom");
const regexp_init = @import("regexp_init");
const ExecBase = sdk.interface.exec.ExecBase;
const RegExpBase = sdk.interface.regexp.RegExpBase;

const Allocator = std.mem.Allocator;

/// Where the suite is, from the build's root, and the folders of it read.
const suite_root = "toolchain/test262/test/built-ins/RegExp";
const folders = [_][]const u8{ "property-escapes", "unicodeSets", "CharacterClassEscapes" };
/// The cases known to fail today.
const known_path = "tools/regexpsuite/suite-fail.txt";
/// The memory added to exec's for the library: a text of every code
/// point backtracks over a point a character, four words each.
const region_size = 512 * 1024 * 1024;
/// The code points named of a failing case, at most.
const most_named = 8;

/// A value of the suite's JavaScript.
const Value = union(enum) {
    number: u32,
    string: Text,
    pattern: Pattern,
    array: []const Value,
    object: []const Field,
    /// `buildString`'s list of code points.
    code_points: CodePoints,
};

const Field = struct { name: []const u8, value: Value };

/// A pattern literal: its source as written and its flags.
const Pattern = struct {
    source: []const u8,
    flags: []const u8,
};

/// A string as UTF-8, and how many of its characters could not be
/// written (surrogates outside the stray bytes' range).
const Text = struct {
    bytes: []const u8,
    left_out: u32 = 0,
};

const CodePoints = struct {
    lone: []const u32,
    ranges: []const [2]u32,
};

/// The counts of a run.
const Counts = struct {
    files: u32 = 0,
    cases: u32 = 0,
    passed: u32 = 0,
    failed: u32 = 0,
    known: u32 = 0,
    code_points: u64 = 0,
    left_out: u64 = 0,
};

const Suite = struct {
    gpa: Allocator,
    rb: *RegExpBase,
    counts: Counts = .{},
    /// The cases of suite-fail.txt, `path #n`, and whether each failed.
    known: std.StringHashMapUnmanaged(bool) = .empty,
    /// The failures not known.
    unknown: u32 = 0,
    /// The file being read, from the suite's root, and its case count.
    path: []const u8 = "",
    case_number: u32 = 0,

    /// A case's result: null when it passed, else what failed.
    fn finish(suite: *Suite, what: []const u8, failure: ?[]const u8) void {
        suite.counts.cases += 1;
        const name = std.fmt.allocPrint(suite.gpa, "{s} #{d}", .{ suite.path, suite.case_number }) catch @panic("OOM");
        if (failure) |reason| {
            suite.counts.failed += 1;
            if (suite.known.getPtr(name)) |seen| {
                seen.* = true;
                suite.counts.known += 1;
            } else {
                suite.unknown += 1;
                std.debug.print("FAIL {s} {s}: {s}\n", .{ name, what, reason });
            }
        } else {
            suite.counts.passed += 1;
            if (suite.known.contains(name)) std.debug.print("PASS {s} {s}: listed in " ++ known_path ++ ", take it off\n", .{ name, what });
        }
    }

    fn compile(suite: *Suite, pattern: Pattern, report: *regexp.Error) !?*regexp.RegExp {
        const flags = try flagsOf(pattern.flags);
        return suite.rb.CompileRegExp(pattern.source.ptr, pattern.source.len, flags, report);
    }

    /// 1 if `re` matches somewhere in `text`, 0 if not, a negative code
    /// for an error.
    fn matches(suite: *Suite, re: *const regexp.RegExp, text: []const u8) i32 {
        return suite.rb.MatchRegExp(re, text.ptr, text.len, 0, null, 0);
    }
};

/// The library's flags by a pattern literal's letters; `g` and `d`, the
/// callers' own, change nothing here.
fn flagsOf(letters: []const u8) !u32 {
    var flags: u32 = 0;
    for (letters) |letter| flags |= switch (letter) {
        'i' => regexp.REGEXPF_IGNORECASE,
        'm' => regexp.REGEXPF_MULTILINE,
        's' => regexp.REGEXPF_DOTALL,
        'u' => regexp.REGEXPF_UNICODE,
        'v' => regexp.REGEXPF_UNICODESETS,
        'y' => regexp.REGEXPF_STICKY,
        'g', 'd' => 0,
        else => return error.UnknownFlag,
    };
    return flags;
}

// ---------------------------------------------------------------------
// Reading the suite's JavaScript

const Token = union(enum) {
    name: []const u8,
    number: u32,
    string: Text,
    pattern: Pattern,
    punctuation: u8,
    end,
};

const Reader = struct {
    gpa: Allocator,
    source: []const u8,
    place: usize = 0,
    /// The token read ahead, if any.
    ahead: ?Token = null,
    /// The token before, to tell a pattern from a division (there is
    /// none in the suite: a slash after a value is an error).
    after_value: bool = false,

    fn peek(reader: *Reader) !Token {
        if (reader.ahead == null) reader.ahead = try reader.read();
        return reader.ahead.?;
    }

    fn next(reader: *Reader) !Token {
        const token = try reader.peek();
        reader.ahead = null;
        return token;
    }

    fn expect(reader: *Reader, mark: u8) !void {
        const token = try reader.next();
        if (token != .punctuation or token.punctuation != mark) return error.Unreadable;
    }

    /// Whether the next token is `mark`, taken if it is.
    fn take(reader: *Reader, mark: u8) !bool {
        const token = try reader.peek();
        if (token == .punctuation and token.punctuation == mark) {
            reader.ahead = null;
            return true;
        }
        return false;
    }

    fn expectName(reader: *Reader) ![]const u8 {
        const token = try reader.next();
        if (token != .name) return error.Unreadable;
        return token.name;
    }

    fn read(reader: *Reader) !Token {
        const source = reader.source;
        while (reader.place < source.len) {
            const at = source[reader.place];
            if (at == ' ' or at == '\t' or at == '\n' or at == '\r') {
                reader.place += 1;
            } else if (at == '/' and reader.place + 1 < source.len and source[reader.place + 1] == '/') {
                while (reader.place < source.len and source[reader.place] != '\n') reader.place += 1;
            } else if (at == '/' and reader.place + 1 < source.len and source[reader.place + 1] == '*') {
                const end = std.mem.indexOfPos(u8, source, reader.place + 2, "*/") orelse return error.Unreadable;
                reader.place = end + 2;
            } else break;
        }
        if (reader.place >= source.len) return .end;
        const at = source[reader.place];
        const token: Token = token: {
            if (std.ascii.isAlphabetic(at) or at == '_' or at == '$') {
                const start = reader.place;
                while (reader.place < source.len and (std.ascii.isAlphanumeric(source[reader.place]) or source[reader.place] == '_' or source[reader.place] == '$')) reader.place += 1;
                break :token .{ .name = source[start..reader.place] };
            }
            if (std.ascii.isDigit(at)) {
                const start = reader.place;
                while (reader.place < source.len and std.ascii.isAlphanumeric(source[reader.place])) reader.place += 1;
                const digits = source[start..reader.place];
                const value = if (std.mem.startsWith(u8, digits, "0x")) std.fmt.parseInt(u32, digits[2..], 16) else std.fmt.parseInt(u32, digits, 10);
                break :token .{ .number = value catch return error.Unreadable };
            }
            if (at == '"' or at == '\'') break :token .{ .string = try reader.readString(at) };
            if (at == '/') {
                if (reader.after_value) return error.Unreadable;
                break :token .{ .pattern = try reader.readPattern() };
            }
            reader.place += 1;
            break :token .{ .punctuation = at };
        };
        reader.after_value = switch (token) {
            .name, .number, .string, .pattern => true,
            .punctuation => |mark| mark == ')' or mark == ']' or mark == '}',
            .end => false,
        };
        return token;
    }

    /// A pattern literal, the place at its opening slash: its source up
    /// to the closing slash outside a class, and its flags.
    fn readPattern(reader: *Reader) !Pattern {
        const source = reader.source;
        reader.place += 1;
        const start = reader.place;
        var in_class = false;
        while (true) {
            if (reader.place >= source.len or source[reader.place] == '\n') return error.Unreadable;
            const at = source[reader.place];
            if (at == '\\') {
                reader.place += 2;
                continue;
            }
            if (at == '[') in_class = true;
            if (at == ']') in_class = false;
            if (at == '/' and !in_class) break;
            reader.place += 1;
        }
        const body = source[start..reader.place];
        reader.place += 1;
        const flags_start = reader.place;
        while (reader.place < source.len and std.ascii.isAlphabetic(source[reader.place])) reader.place += 1;
        return .{ .source = body, .flags = source[flags_start..reader.place] };
    }

    /// A string literal, the place at its quote, as UTF-8.
    fn readString(reader: *Reader, quote: u8) !Text {
        const source = reader.source;
        reader.place += 1;
        var bytes: std.ArrayList(u8) = .empty;
        var left_out: u32 = 0;
        // A high surrogate of a \u pair, waiting for its low half.
        var high: ?u32 = null;
        while (true) {
            if (reader.place >= source.len) return error.Unreadable;
            const at = source[reader.place];
            if (at == quote) {
                reader.place += 1;
                break;
            }
            var code: u32 = undefined;
            if (at == '\\') {
                if (reader.place + 1 >= source.len) return error.Unreadable;
                const escape = source[reader.place + 1];
                reader.place += 2;
                code = switch (escape) {
                    'u' => try reader.readUnicodeEscape(),
                    'x' => hex: {
                        if (reader.place + 2 > source.len) return error.Unreadable;
                        const value = std.fmt.parseInt(u32, source[reader.place..][0..2], 16) catch return error.Unreadable;
                        reader.place += 2;
                        break :hex value;
                    },
                    'n' => '\n',
                    'r' => '\r',
                    't' => '\t',
                    '0' => 0,
                    'b' => 8,
                    'f' => 12,
                    'v' => 11,
                    '\n', '\r' => return error.Unreadable,
                    // Any other character stands for itself.
                    else => if (escape < 0x80) escape else return error.Unreadable,
                };
            } else {
                // A character as written, UTF-8 already.
                const length = std.unicode.utf8ByteSequenceLength(at) catch return error.Unreadable;
                if (reader.place + length > source.len) return error.Unreadable;
                code = std.unicode.utf8Decode(source[reader.place..][0..length]) catch return error.Unreadable;
                reader.place += length;
            }
            if (high) |first| {
                high = null;
                if (code >= 0xDC00 and code <= 0xDFFF) {
                    try put(reader.gpa, &bytes, 0x10000 + ((first - 0xD800) << 10) + (code - 0xDC00));
                    continue;
                }
                left_out += putLone(reader.gpa, &bytes, first);
            }
            if (code >= 0xD800 and code <= 0xDBFF) {
                high = code;
                continue;
            }
            left_out += putLone(reader.gpa, &bytes, code);
        }
        if (high) |first| left_out += putLone(reader.gpa, &bytes, first);
        return .{ .bytes = try bytes.toOwnedSlice(reader.gpa), .left_out = left_out };
    }

    /// After `\u`: four hex digits or a braced code point.
    fn readUnicodeEscape(reader: *Reader) !u32 {
        const source = reader.source;
        if (reader.place < source.len and source[reader.place] == '{') {
            const end = std.mem.indexOfScalarPos(u8, source, reader.place, '}') orelse return error.Unreadable;
            const value = std.fmt.parseInt(u32, source[reader.place + 1 .. end], 16) catch return error.Unreadable;
            reader.place = end + 1;
            return value;
        }
        if (reader.place + 4 > source.len) return error.Unreadable;
        const value = std.fmt.parseInt(u32, source[reader.place..][0..4], 16) catch return error.Unreadable;
        reader.place += 4;
        return value;
    }

    /// A value: a number, string, pattern, array, object, a name bound
    /// before, or `buildString(...)`.
    fn readValue(reader: *Reader, bound: *const std.StringHashMapUnmanaged(Value)) anyerror!Value {
        const token = try reader.next();
        switch (token) {
            .number => |value| return .{ .number = value },
            .string => |text| return .{ .string = text },
            .pattern => |pattern| return .{ .pattern = pattern },
            .name => |name| {
                if (std.mem.eql(u8, name, "buildString")) {
                    try reader.expect('(');
                    const argument = try reader.readValue(bound);
                    try reader.expect(')');
                    return .{ .code_points = try codePointsOf(reader.gpa, argument) };
                }
                return bound.get(name) orelse error.Unreadable;
            },
            .punctuation => |mark| switch (mark) {
                '[' => {
                    var items: std.ArrayList(Value) = .empty;
                    while (!try reader.take(']')) {
                        try items.append(reader.gpa, try reader.readValue(bound));
                        if (!try reader.take(',')) {
                            try reader.expect(']');
                            break;
                        }
                    }
                    return .{ .array = try items.toOwnedSlice(reader.gpa) };
                },
                '{' => {
                    var fields: std.ArrayList(Field) = .empty;
                    while (!try reader.take('}')) {
                        const name = try reader.expectName();
                        try reader.expect(':');
                        try fields.append(reader.gpa, .{ .name = name, .value = try reader.readValue(bound) });
                        if (!try reader.take(',')) {
                            try reader.expect('}');
                            break;
                        }
                    }
                    return .{ .object = try fields.toOwnedSlice(reader.gpa) };
                },
                else => return error.Unreadable,
            },
            .end => return error.Unreadable,
        }
    }
};

/// UTF-8 of `code`, which is no surrogate.
fn put(gpa: Allocator, bytes: *std.ArrayList(u8), code: u32) !void {
    var buffer: [4]u8 = undefined;
    const length = std.unicode.utf8Encode(@intCast(code), &buffer) catch return error.Unreadable;
    try bytes.appendSlice(gpa, buffer[0..length]);
}

/// `code` into a text: UTF-8, a stray byte for U+DC80 to U+DCFF; another
/// surrogate is left out, which the answer, 1, counts.
fn putLone(gpa: Allocator, bytes: *std.ArrayList(u8), code: u32) u32 {
    if (code >= 0xD800 and code <= 0xDFFF) {
        if (code < 0xDC80 or code > 0xDCFF) return 1;
        bytes.append(gpa, @intCast(code - 0xDC00)) catch @panic("OOM");
        return 0;
    }
    put(gpa, bytes, code) catch @panic("OOM");
    return 0;
}

fn fieldOf(object: Value, name: []const u8) ?Value {
    if (object != .object) return null;
    for (object.object) |field| {
        if (std.mem.eql(u8, field.name, name)) return field.value;
    }
    return null;
}

/// `buildString`'s argument, `{ loneCodePoints: [...], ranges: [[a, b], ...] }`.
fn codePointsOf(gpa: Allocator, argument: Value) !CodePoints {
    const lone_value = fieldOf(argument, "loneCodePoints") orelse return error.Unreadable;
    const ranges_value = fieldOf(argument, "ranges") orelse return error.Unreadable;
    if (lone_value != .array or ranges_value != .array) return error.Unreadable;
    const lone = try gpa.alloc(u32, lone_value.array.len);
    for (lone_value.array, lone) |item, *code| {
        if (item != .number) return error.Unreadable;
        code.* = item.number;
    }
    const ranges = try gpa.alloc([2]u32, ranges_value.array.len);
    for (ranges_value.array, ranges) |item, *range| {
        if (item != .array or item.array.len != 2 or item.array[0] != .number or item.array[1] != .number) return error.Unreadable;
        range.* = .{ item.array[0].number, item.array[1].number };
        if (range[0] > range[1]) return error.Unreadable;
    }
    return .{ .lone = lone, .ranges = ranges };
}

/// A list's texts: the whole, and each unit alone.
const Units = struct {
    whole: []const u8,
    /// Where each unit ends in `whole`; a unit left out has none.
    ends: []const usize,
    left_out: u64,

    fn unit(units: Units, index: usize) []const u8 {
        const start = if (index == 0) 0 else units.ends[index - 1];
        return units.whole[start..units.ends[index]];
    }
};

/// The code points of `list` written out, each a unit.
fn unitsOfCodePoints(gpa: Allocator, list: CodePoints) !Units {
    var bytes: std.ArrayList(u8) = .empty;
    var ends: std.ArrayList(usize) = .empty;
    var left_out: u64 = 0;
    const Add = struct {
        fn one(allocator: Allocator, into: *std.ArrayList(u8), unit_ends: *std.ArrayList(usize), missing: *u64, code: u32) !void {
            if (putLone(allocator, into, code) != 0) {
                missing.* += 1;
                return;
            }
            try unit_ends.append(allocator, into.items.len);
        }
    };
    for (list.lone) |code| try Add.one(gpa, &bytes, &ends, &left_out, code);
    for (list.ranges) |range| {
        var code = range[0];
        while (true) : (code += 1) {
            try Add.one(gpa, &bytes, &ends, &left_out, code);
            if (code == range[1]) break;
        }
    }
    return .{ .whole = try bytes.toOwnedSlice(gpa), .ends = try ends.toOwnedSlice(gpa), .left_out = left_out };
}

/// The strings of `list` (an array of strings), each a unit.
fn unitsOfStrings(gpa: Allocator, list: Value) !Units {
    if (list != .array) return error.Unreadable;
    var bytes: std.ArrayList(u8) = .empty;
    var ends: std.ArrayList(usize) = .empty;
    var left_out: u64 = 0;
    for (list.array) |item| {
        if (item != .string) return error.Unreadable;
        left_out += item.string.left_out;
        try bytes.appendSlice(gpa, item.string.bytes);
        try ends.append(gpa, bytes.items.len);
    }
    return .{ .whole = try bytes.toOwnedSlice(gpa), .ends = try ends.toOwnedSlice(gpa), .left_out = left_out };
}

// ---------------------------------------------------------------------
// The checks of a case

/// Whether `re` gives `want` (1 match, 0 none) for the units: joined,
/// or failing that each alone, as the suite's harness asks. Null when
/// it does; else what did not, in `arena`.
fn checkUnits(suite: *Suite, arena: Allocator, re: *const regexp.RegExp, units: Units, want: i32) ?[]const u8 {
    suite.counts.code_points += units.ends.len;
    suite.counts.left_out += units.left_out;
    const joined = suite.matches(re, units.whole);
    if (joined == want) return null;
    if (joined < 0 and joined != 0) return std.fmt.allocPrint(arena, "the whole text: error {d}", .{-joined}) catch "?";
    var wrong: usize = 0;
    var named: std.ArrayList(u8) = .empty;
    for (0..units.ends.len) |index| {
        const text = units.unit(index);
        const result = suite.matches(re, text);
        if (result == want) continue;
        wrong += 1;
        if (wrong <= most_named) {
            named.appendSlice(arena, if (wrong == 1) "" else ", ") catch {};
            if (result < 0) named.print(arena, "error {d} at ", .{-result}) catch {};
            describe(arena, &named, text);
        }
    }
    if (wrong == 0) return null;
    return std.fmt.allocPrint(arena, "{s} {d} of {d}: {s}{s}", .{
        if (want == 1) "does not match" else "matches",
        wrong,
        units.ends.len,
        named.items,
        if (wrong > most_named) ", ..." else "",
    }) catch "?";
}

/// A unit's characters as `U+XXXX`, a stray byte as `<XX>`.
fn describe(arena: Allocator, into: *std.ArrayList(u8), text: []const u8) void {
    var place: usize = 0;
    while (place < text.len) {
        if (place > 0) into.append(arena, ' ') catch {};
        const length = std.unicode.utf8ByteSequenceLength(text[place]) catch 1;
        if (place + length <= text.len) {
            if (std.unicode.utf8Decode(text[place..][0..length])) |code| {
                into.print(arena, "U+{X:0>4}", .{code}) catch {};
                place += length;
                continue;
            } else |_| {}
        }
        into.print(arena, "<{X:0>2}>", .{text[place]}) catch {};
        place += 1;
    }
}

/// A pattern compiled, or what kept it from compiling.
fn compiled(suite: *Suite, arena: Allocator, pattern: Pattern, failure: *?[]const u8) ?*regexp.RegExp {
    var report: regexp.Error = undefined;
    const re = suite.compile(pattern, &report) catch {
        failure.* = std.fmt.allocPrint(arena, "flags {s} not known", .{pattern.flags}) catch "?";
        return null;
    };
    if (re == null) failure.* = std.fmt.allocPrint(arena, "does not compile: error {d} at byte {d}", .{ report.code, report.offset }) catch "?";
    return re;
}

/// `re` against the units, a case; `what` names it.
fn caseOfUnits(suite: *Suite, arena: Allocator, pattern: Pattern, units: Units, want: i32) void {
    suite.case_number += 1;
    const what = std.fmt.allocPrint(arena, "/{s}/{s}", .{ pattern.source, pattern.flags }) catch "?";
    var failure: ?[]const u8 = null;
    if (compiled(suite, arena, pattern, &failure)) |re| {
        defer suite.rb.FreeRegExp(re);
        failure = checkUnits(suite, arena, re, units, want);
    }
    suite.finish(what, failure);
}

/// A pattern that must compile, or must not.
fn caseOfCompiling(suite: *Suite, arena: Allocator, pattern: Pattern, must: bool) void {
    suite.case_number += 1;
    const what = std.fmt.allocPrint(arena, "/{s}/{s}", .{ pattern.source, pattern.flags }) catch "?";
    var report: regexp.Error = undefined;
    const re = suite.compile(pattern, &report) catch null;
    defer if (re) |made| suite.rb.FreeRegExp(made);
    const failure: ?[]const u8 = if (must and re == null)
        std.fmt.allocPrint(arena, "does not compile: error {d} at byte {d}", .{ report.code, report.offset }) catch "?"
    else if (!must and re != null) "compiles, and must not" else null;
    suite.finish(what, failure);
}

// ---------------------------------------------------------------------
// A file

fn readFile(suite: *Suite, arena: Allocator, source: []const u8, file_name: []const u8) !void {
    const header_end = std.mem.indexOf(u8, source, "---*/") orelse return error.Unreadable;
    const header_start = std.mem.indexOf(u8, source, "/*---") orelse return error.Unreadable;
    const header = source[header_start..header_end];
    const negative = std.mem.indexOf(u8, header, "\nnegative:") != null;
    var reader: Reader = .{ .gpa = arena, .source = source[header_end + 5 ..] };
    var bound: std.StringHashMapUnmanaged(Value) = .empty;
    // The class escapes' files: their name says whether `str` matches.
    const class_escapes = std.mem.startsWith(u8, file_name, "character-class-") and std.mem.endsWith(u8, file_name, "-cases.js");
    const class_escapes_want: i32 = if (std.mem.endsWith(u8, file_name, "-positive-cases.js")) 1 else 0;

    while (true) {
        const token = try reader.next();
        switch (token) {
            .end => break,
            .punctuation => |mark| if (mark != ';') return error.Unreadable,
            .pattern => |pattern| {
                caseOfCompiling(suite, arena, pattern, !negative);
                // `/re/.test(...)` standing alone is not one of the shapes.
                if (try reader.take('.')) return error.Unreadable;
            },
            .name => |name| {
                if (std.mem.eql(u8, name, "const") or std.mem.eql(u8, name, "let") or std.mem.eql(u8, name, "var")) {
                    const bound_name = try reader.expectName();
                    try reader.expect('=');
                    try bound.put(arena, bound_name, try reader.readValue(&bound));
                } else if (std.mem.eql(u8, name, "$DONOTEVALUATE")) {
                    try reader.expect('(');
                    try reader.expect(')');
                } else if (std.mem.eql(u8, name, "testPropertyEscapes")) {
                    try reader.expect('(');
                    const pattern = try reader.readValue(&bound);
                    try reader.expect(',');
                    const symbols = try reader.readValue(&bound);
                    try reader.expect(',');
                    _ = try reader.readValue(&bound);
                    try reader.expect(')');
                    if (pattern != .pattern or symbols != .code_points) return error.Unreadable;
                    caseOfUnits(suite, arena, pattern.pattern, try unitsOfCodePoints(arena, symbols.code_points), 1);
                } else if (std.mem.eql(u8, name, "testPropertyOfStrings") or std.mem.eql(u8, name, "testExtendedCharacterClass")) {
                    try reader.expect('(');
                    const argument = try reader.readValue(&bound);
                    try reader.expect(')');
                    const pattern = fieldOf(argument, "regExp") orelse return error.Unreadable;
                    const must = fieldOf(argument, "matchStrings") orelse return error.Unreadable;
                    const must_not = fieldOf(argument, "nonMatchStrings") orelse return error.Unreadable;
                    if (pattern != .pattern) return error.Unreadable;
                    caseOfUnits(suite, arena, pattern.pattern, try unitsOfStrings(arena, must), 1);
                    caseOfUnits(suite, arena, pattern.pattern, try unitsOfStrings(arena, must_not), 0);
                } else if (std.mem.eql(u8, name, "assert")) {
                    // assert(/re/.test("text"), "message"), or with a
                    // `!` that the text is not matched.
                    try reader.expect('(');
                    const want: i32 = if (try reader.take('!')) 0 else 1;
                    const pattern = try reader.next();
                    if (pattern != .pattern) return error.Unreadable;
                    try reader.expect('.');
                    if (!std.mem.eql(u8, try reader.expectName(), "test")) return error.Unreadable;
                    try reader.expect('(');
                    const text = try reader.readValue(&bound);
                    try reader.expect(')');
                    try reader.expect(',');
                    _ = try reader.readValue(&bound);
                    try reader.expect(')');
                    if (text != .string) return error.Unreadable;
                    const units: Units = .{ .whole = text.string.bytes, .ends = &.{text.string.bytes.len}, .left_out = text.string.left_out };
                    caseOfUnits(suite, arena, pattern.pattern, units, want);
                } else if (class_escapes and std.mem.eql(u8, name, "for")) {
                    // The harness's loop over `regexes` and `str`; the
                    // rest of the file is that loop and its assert.
                    const text = bound.get("str") orelse return error.Unreadable;
                    const patterns = bound.get("regexes") orelse return error.Unreadable;
                    if (text != .code_points or patterns != .array) return error.Unreadable;
                    const units = try unitsOfCodePoints(arena, text.code_points);
                    for (patterns.array) |pattern| {
                        if (pattern != .pattern) return error.Unreadable;
                        caseOfUnits(suite, arena, pattern.pattern, units, class_escapes_want);
                    }
                    return;
                } else return error.Unreadable;
            },
            else => return error.Unreadable,
        }
    }
    if (class_escapes) return error.Unreadable;
}

/// Every `.js` file under `folder` of the suite, from the suite's root,
/// sorted.
fn listFiles(gpa: Allocator, io: std.Io, root: std.Io.Dir, folder: []const u8, into: *std.ArrayList([]const u8)) !void {
    var dir = root.openDir(io, folder, .{ .iterate = true }) catch |err| {
        std.debug.print("regexp-suite: no {s}/{s} - scripts/fetch-test262.sh fetches it\n", .{ suite_root, folder });
        return err;
    };
    defer dir.close(io);
    var walker = try dir.walk(gpa);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.basename, ".js")) continue;
        try into.append(gpa, try std.fmt.allocPrint(gpa, "{s}/{s}", .{ folder, entry.path }));
    }
}

fn earlier(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

/// suite-fail.txt's cases, `path #n` a line; `#` starts a comment line.
fn readKnown(suite: *Suite, io: std.Io) !void {
    const text = std.Io.Dir.cwd().readFileAlloc(io, known_path, suite.gpa, .limited(1 << 20)) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    var lines = std.mem.tokenizeScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (trimmed.len == 0 or trimmed[0] == '#') continue;
        try suite.known.put(suite.gpa, trimmed, false);
    }
}

test "regexp-suite" {
    const io = std.testing.io;
    const gpa = std.heap.page_allocator;

    // The region outlives exec, which goes through it as it goes.
    const region = try gpa.alignedAlloc(u8, .@"16", region_size);
    defer gpa.free(region);
    _ = try host_rom.unicode.setUpForTests();
    defer host_rom.exec.deinit();
    const sys = host_rom.exec.SysBase.iface();
    _ = sys.AddMemList(region.len, exec.MEMF_ANY, 0, region.ptr, "suite ram") orelse return error.NoRegion;
    _ = host_rom.exec.InitResident(host_rom.exec.SysBase, &regexp_init.regexp_library_tag, null) orelse return error.NoLibrary;
    const rb: *RegExpBase = @ptrCast(sys.OpenLibrary(regexp.REGEXPNAME, 1) orelse return error.NoBase);
    defer sys.CloseLibrary(rb.lib());

    var suite: Suite = .{ .gpa = gpa, .rb = rb };
    try readKnown(&suite, io);

    var root = std.Io.Dir.cwd().openDir(io, suite_root, .{}) catch {
        std.debug.print("regexp-suite: there is no " ++ suite_root ++ " - scripts/fetch-test262.sh fetches it\n", .{});
        return error.NoSuite;
    };
    defer root.close(io);
    var files: std.ArrayList([]const u8) = .empty;
    for (folders) |folder| try listFiles(gpa, io, root, folder, &files);
    std.mem.sort([]const u8, files.items, {}, earlier);

    const start = std.Io.Timestamp.now(io, .awake);
    for (files.items) |path| {
        var arena_state: std.heap.ArenaAllocator = .init(gpa);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        const source = try root.readFileAlloc(io, path, arena, .limited(64 << 20));
        suite.path = path;
        suite.case_number = 0;
        suite.counts.files += 1;
        readFile(&suite, arena, source, std.fs.path.basename(path)) catch |err| {
            suite.case_number += 1;
            suite.finish("the file", std.fmt.allocPrint(arena, "not read ({s})", .{@errorName(err)}) catch "?");
        };
    }
    const end = std.Io.Timestamp.now(io, .awake);
    const milliseconds = @divTrunc(start.durationTo(end).nanoseconds, std.time.ns_per_ms);

    var known_passing: u32 = 0;
    var listed = suite.known.iterator();
    while (listed.next()) |entry| {
        if (!entry.value_ptr.*) known_passing += 1;
    }
    const counts = suite.counts;
    std.debug.print(
        \\regexp-suite: {d} files, {d} cases: {d} pass, {d} fail ({d} of them known), {d} known ones pass
        \\  {d} code points and strings matched, {d} surrogates left out (no UTF-8 text holds them), {d} ms
        \\
    , .{ counts.files, counts.cases, counts.passed, counts.failed, counts.known, known_passing, counts.code_points, counts.left_out, milliseconds });
    if (suite.unknown != 0 or known_passing != 0) return error.SuiteChanged;
}
