// SPDX-License-Identifier: MIT
//! Where a word may be broken with a hyphen: the files of
//! `LOCALE:Hyphenation`, how they are made and read, and which of them
//! a language's text takes.
//!
//! **The patterns** are Liang's, as TeX hyphenates by them (hyph-utf8's,
//! one set for each spelling: `de-1996`, `de-1901`, `de-ch-1901`,
//! `en-gb`, `en-us`). A pattern is a piece of a word with a digit
//! between its letters - `.ab3a`, `4mocr`; `.` is the edge of the word -
//! and a word is looked at through every pattern that fits a piece of
//! it: between two of its letters stands the highest digit any of them
//! puts there, and an odd one is a place it may break. A set's own
//! exceptions - words that break where the patterns would not, written
//! with their hyphens (`as-so-ciate`) - become patterns of the whole word
//! that outweigh every other: 11 where it breaks, 10 where it does not.
//!
//! **A file** (`LOCALE:Hyphenation/<set>.patterns`) holds the patterns
//! as a tree of their letters, every number little-endian:
//!
//!     header    "HYPH", form 1, before, after, 0 (8 bytes);
//!               letters, nodes, values, pool (4 bytes each)
//!     alphabet  letters x { code point u32, code u8, 0, 0, 0 },
//!               by code point - a capital the same code as its small
//!               letter; code 0 is the word's edge, `.`
//!     nodes     nodes x { first u32, value u16, code u8, count u8 }:
//!               the root first, a node's `count` children together
//!               from `first`, by code; `value` the pattern ending
//!               there (1 for the first of `values`), 0 for none
//!     values    values x { at u32 }: where in the pool each is
//!     pool      at each: { start u8, count u8, count digits u8 }: the
//!               digits from the place `start` places after the
//!               pattern's start - before its first letter is 0
//!
//! `before` and `after` are the fewest letters the set's language leaves
//! before and after a hyphen (hyph-utf8's own). The patterns are read
//! from a file of the bytes alone: `Patterns.open` checks that every
//! part is where the header says and nothing points past it, and
//! `hyphenate` allocates nothing.
//!
//! **A language**, as a page or a program names it (BCP 47, `de-CH`),
//! takes the set Chrome takes for it (`setOf`): the tag is read in any
//! case, its last subtag dropped until a set has its name - `de-1901`,
//! `de-ch-1901`, `en-us` - or one is given for it: `de` the reformed
//! spelling, `de-li-1901` the Swiss one, English where the United States'
//! spelling is used (`en-pr`, `en-vi`, ...) `en-us`, any other `en-gb`;
//! `en` alone is `en-us`. So `de-CH` breaks as `de`, and `de-DE-1901`
//! too: only `de-1901`, `de-CH-1901` and `de-LI-1901` take the
//! traditional spelling.

const std = @import("std");
const utf8 = @import("../utility/utf8.zig");

/// The drawer the sets are in, and what a set's file name ends with.
pub const DRAWER = "LOCALE:Hyphenation";
pub const SUFFIX = ".patterns";

/// A set of patterns: its name, the fewest letters its language leaves
/// before and after a hyphen - hyph-utf8's own, which its file holds -,
/// and whether hyph-utf8 has a file of exceptions for it.
pub const Set = struct {
    name: []const u8,
    before: u8,
    after: u8,
    exceptions: bool,
};

/// The sets there are.
pub const sets = [_]Set{
    .{ .name = "de-1996", .before = 2, .after = 2, .exceptions = false },
    .{ .name = "de-1901", .before = 2, .after = 2, .exceptions = false },
    .{ .name = "de-ch-1901", .before = 2, .after = 2, .exceptions = false },
    .{ .name = "en-gb", .before = 2, .after = 3, .exceptions = true },
    .{ .name = "en-us", .before = 2, .after = 3, .exceptions = true },
};

/// Where the set `name` is in `sets`.
pub fn find(name: []const u8) ?usize {
    for (sets, 0..) |set, i| if (std.mem.eql(u8, set.name, name)) return i;
    return null;
}

/// The most letters of a word that is hyphenated, as Chrome's - 64 with
/// the word's two edges -; a longer one is not.
pub const most_letters = 62;

const MAGIC = "HYPH";
const FORM = 1;
const header_size = 24;
const letter_size = 8;
const node_size = 8;

/// The value a set's exception gives a place it breaks at, and one it
/// does not: above every pattern's digit.
const exception_break = 11;
const exception_whole = 10;

/// The set a language is hyphenated by, as Chrome picks it; null where
/// there is none.
pub fn setOf(language: []const u8) ?[]const u8 {
    if (std.ascii.eqlIgnoreCase(language, "en")) return "en-us";
    var tag = language;
    while (tag.len > 0) {
        for (sets) |set| if (std.ascii.eqlIgnoreCase(tag, set.name)) return set.name;
        for (fallbacks) |pair| if (std.ascii.eqlIgnoreCase(tag, pair[0])) return pair[1];
        tag = tag[0 .. std.mem.lastIndexOfScalar(u8, tag, '-') orelse return null];
    }
    return null;
}

/// A tag and the set it takes, where the set is not named after it.
const fallbacks = [_][2][]const u8{
    .{ "de", "de-1996" },
    .{ "de-li-1901", "de-ch-1901" },
    .{ "en-as", "en-us" },
    .{ "en-gu", "en-us" },
    .{ "en-mh", "en-us" },
    .{ "en-mp", "en-us" },
    .{ "en-pr", "en-us" },
    .{ "en-um", "en-us" },
    .{ "en-vi", "en-us" },
    .{ "en", "en-gb" },
};

/// A set read from its file's bytes, which it points into: kept as it
/// is by whoever keeps the bytes (locale.library's base), and checked
/// once, by `open`.
pub const Patterns = extern struct {
    bytes: [*]const u8,
    size: usize,
    letters: u32,
    nodes: u32,
    values: u32,
    pool: u32,
    before: u8,
    after: u8,

    /// The set in `bytes`; null where they are not one.
    pub fn open(bytes: []const u8) ?Patterns {
        if (bytes.len < header_size or !std.mem.eql(u8, bytes[0..4], MAGIC) or bytes[4] != FORM) return null;
        const p = Patterns{
            .bytes = bytes.ptr,
            .size = bytes.len,
            .before = bytes[5],
            .after = bytes[6],
            .letters = word32(bytes, 8),
            .nodes = word32(bytes, 12),
            .values = word32(bytes, 16),
            .pool = word32(bytes, 20),
        };
        const size = @as(u64, header_size) + @as(u64, p.letters) * letter_size + @as(u64, p.nodes) * node_size + @as(u64, p.values) * 4 + p.pool;
        if (size != bytes.len or p.nodes == 0) return null;
        var i: u32 = 0;
        while (i < p.nodes) : (i += 1) {
            const n = p.nodeAt(i);
            if (@as(u64, n.first) + n.count > p.nodes or n.value > p.values) return null;
        }
        i = 0;
        while (i < p.values) : (i += 1) {
            const at = word32(bytes, p.valuesAt() + i * 4);
            if (@as(u64, at) + 2 > p.pool) return null;
            const count = bytes[p.poolAt() + at + 1];
            if (@as(u64, at) + 2 + count > p.pool) return null;
        }
        return p;
    }

    /// The places `word` (UTF-8) may break with a hyphen: `points[i]`
    /// set to 1 where it may before byte `i`, every other of its first
    /// `word.len` to 0. At least `before` letters stay before a hyphen
    /// and `after` after it - the set's own for 0. The number of places;
    /// 0 for a word of more than `most_letters`, or with a character
    /// the set has no letter for.
    pub fn hyphenate(p: *const Patterns, word: []const u8, points: []u8, before: u32, after: u32) u32 {
        @memset(points[0..word.len], 0);
        var codes: [most_letters + 2]u8 = undefined;
        var starts: [most_letters]usize = undefined;
        var n: usize = 0;
        var at: usize = 0;
        codes[0] = 0;
        while (at < word.len) {
            if (n == most_letters) return 0;
            const read = utf8.read(word[at..]);
            if (read.broken) return 0;
            starts[n] = at;
            n += 1;
            codes[n] = p.codeOf(read.char) orelse return 0;
            at += read.length;
        }
        codes[n + 1] = 0;
        // A hyphen stands between two letters, whatever is asked.
        const least_before = @max(1, if (before == 0) p.before else before);
        const least_after = @max(1, if (after == 0) p.after else after);
        if (n < least_before + least_after) return 0;

        // `found[k]` is the highest digit before `codes[k]`.
        var found: [most_letters + 3]u8 = @splat(0);
        const total = n + 2;
        for (0..total) |start| {
            var node = p.nodeAt(0);
            for (start..total) |end| {
                node = p.nodeAt(p.child(node, codes[end]) orelse break);
                if (node.value == 0) continue;
                const value = p.poolAt() + word32(p.data(), p.valuesAt() + (@as(usize, node.value) - 1) * 4);
                const first = start + p.data()[value];
                const count = p.data()[value + 1];
                for (0..count) |k| {
                    if (first + k >= found.len) break;
                    found[first + k] = @max(found[first + k], p.data()[value + 2 + k]);
                }
            }
        }
        var count: u32 = 0;
        var m: usize = least_before;
        while (m + least_after <= n) : (m += 1) {
            if (found[m + 1] & 1 == 0) continue;
            points[starts[m]] = 1;
            count += 1;
        }
        return count;
    }

    const Node = struct { first: u32, value: u16, code: u8, count: u8 };

    fn nodeAt(p: *const Patterns, index: u32) Node {
        const at = header_size + @as(usize, p.letters) * letter_size + @as(usize, index) * node_size;
        return .{
            .first = word32(p.data(), at),
            .value = std.mem.readInt(u16, p.data()[at + 4 ..][0..2], .little),
            .code = p.data()[at + 6],
            .count = p.data()[at + 7],
        };
    }

    /// The child of `parent` for `code`, by its children's codes.
    fn child(p: *const Patterns, parent: Node, code: u8) ?u32 {
        var low: u32 = parent.first;
        var high: u32 = parent.first + parent.count;
        while (low < high) {
            const middle = low + (high - low) / 2;
            const c = p.nodeAt(middle).code;
            if (c == code) return middle;
            if (c < code) low = middle + 1 else high = middle;
        }
        return null;
    }

    /// The code of a letter, null for a character the set has none for.
    fn codeOf(p: *const Patterns, char: u32) ?u8 {
        var low: u32 = 0;
        var high: u32 = p.letters;
        while (low < high) {
            const middle = low + (high - low) / 2;
            const at = header_size + @as(usize, middle) * letter_size;
            const c = word32(p.data(), at);
            if (c == char) return p.data()[at + 4];
            if (c < char) low = middle + 1 else high = middle;
        }
        return null;
    }

    fn data(p: *const Patterns) []const u8 {
        return p.bytes[0..p.size];
    }

    fn valuesAt(p: *const Patterns) usize {
        return header_size + @as(usize, p.letters) * letter_size + @as(usize, p.nodes) * node_size;
    }

    fn poolAt(p: *const Patterns) usize {
        return p.valuesAt() + @as(usize, p.values) * 4;
    }
};

fn word32(bytes: []const u8, at: usize) u32 {
    return std.mem.readInt(u32, bytes[at..][0..4], .little);
}

pub const BuildError = error{
    /// A letter of a pattern the builder knows no capital for: a script
    /// it is not made for yet.
    UnknownLetter,
    /// A pattern or an exception that is not one.
    BadPattern,
    /// More letters, values or children than the file has room for.
    TooMany,
} || std.mem.Allocator.Error;

/// A set's file made of hyph-utf8's patterns (`hyph-*.pat.txt`, the
/// patterns apart by white space) and its exceptions (`hyph-*.hyp.txt`,
/// the words apart by white space, their hyphens in them), `before` and
/// `after` its language's fewest letters before and after a hyphen. The
/// letters are those of the patterns, each with its capital: Latin
/// letters, the capital of `ß` its own `ẞ`.
pub fn build(gpa: std.mem.Allocator, patterns: []const u8, exceptions: []const u8, before: u8, after: u8) BuildError![]u8 {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    // The letters, and a code for each.
    var letters: std.AutoArrayHashMapUnmanaged(u32, void) = .empty;
    var words = std.mem.tokenizeAny(u8, patterns, " \t\r\n");
    while (words.next()) |word| try lettersOf(arena, &letters, word);
    var hyphenated = std.mem.tokenizeAny(u8, exceptions, " \t\r\n");
    while (hyphenated.next()) |word| try lettersOf(arena, &letters, word);
    const small = try arena.dupe(u32, letters.keys());
    std.mem.sort(u32, small, {}, std.sort.asc(u32));
    if (small.len > 255) return error.TooMany;
    var codes: std.AutoHashMapUnmanaged(u32, u8) = .empty;
    for (small, 1..) |char, code| {
        try codes.put(arena, char, @intCast(code));
        const capital = capitalOf(char) orelse return error.UnknownLetter;
        if (capital != char) try codes.put(arena, capital, @intCast(code));
    }

    // The tree.
    var tree = Tree{ .arena = arena };
    try tree.nodes.append(arena, .{ .code = 0 });
    words = std.mem.tokenizeAny(u8, patterns, " \t\r\n");
    while (words.next()) |word| {
        var path: [64]u8 = undefined;
        var digits: [65]u8 = @splat(0);
        var n: usize = 0;
        var at: usize = 0;
        while (at < word.len) {
            const read = utf8.read(word[at..]);
            at += read.length;
            if (read.char >= '0' and read.char <= '9') {
                digits[n] = @intCast(read.char - '0');
                continue;
            }
            if (n == path.len) return error.BadPattern;
            path[n] = if (read.char == '.') 0 else codes.get(read.char) orelse return error.BadPattern;
            n += 1;
        }
        if (n == 0) return error.BadPattern;
        try tree.add(path[0..n], digits[0 .. n + 1]);
    }
    hyphenated = std.mem.tokenizeAny(u8, exceptions, " \t\r\n");
    while (hyphenated.next()) |word| {
        var path: [most_letters + 2]u8 = undefined;
        var digits: [most_letters + 3]u8 = @splat(0);
        path[0] = 0;
        var n: usize = 1;
        var at: usize = 0;
        var breaks = false;
        while (at < word.len) {
            const read = utf8.read(word[at..]);
            at += read.length;
            if (read.char == '-') {
                breaks = true;
                continue;
            }
            if (n == path.len - 1) return error.BadPattern;
            path[n] = codes.get(read.char) orelse return error.BadPattern;
            // Before the letter: from the one after the edge on.
            if (n > 1) digits[n] = if (breaks) exception_break else exception_whole;
            breaks = false;
            n += 1;
        }
        if (n == 1) return error.BadPattern;
        path[n] = 0;
        digits[1] = exception_whole;
        digits[n] = exception_whole;
        try tree.add(path[0 .. n + 1], digits[0 .. n + 2]);
    }
    return tree.write(gpa, small, &codes, before, after);
}

/// The letters of a pattern or an exception that are not digits, `.` or
/// a hyphen, each once.
fn lettersOf(arena: std.mem.Allocator, letters: *std.AutoArrayHashMapUnmanaged(u32, void), word: []const u8) BuildError!void {
    var at: usize = 0;
    while (at < word.len) {
        const read = utf8.read(word[at..]);
        if (read.broken) return error.BadPattern;
        at += read.length;
        if ((read.char >= '0' and read.char <= '9') or read.char == '.' or read.char == '-') continue;
        try letters.put(arena, read.char, {});
    }
}

/// The capital of a small Latin letter, as hyph-utf8's patterns have
/// them: a to z, the Latin-1 letters from à to þ, ß and ÿ; null for any
/// other character.
fn capitalOf(char: u32) ?u32 {
    return switch (char) {
        'a'...'z' => char - 0x20,
        0xE0...0xF6, 0xF8...0xFE => char - 0x20,
        0xDF => 0x1E9E,
        0xFF => 0x178,
        else => null,
    };
}

/// The patterns' tree as it is made.
const Tree = struct {
    arena: std.mem.Allocator,
    nodes: std.ArrayList(Branch) = .empty,
    /// The values, each once, and their index (from 1).
    values: std.StringArrayHashMapUnmanaged(void) = .empty,

    const Branch = struct {
        code: u8,
        children: std.ArrayList(u32) = .empty,
        /// The digits before each of its letters and after the last,
        /// as long as the path; empty for none.
        digits: []u8 = &.{},
    };

    fn add(t: *Tree, path: []const u8, digits: []const u8) BuildError!void {
        var at: u32 = 0;
        for (path) |code| {
            const found = for (t.nodes.items[at].children.items) |c| {
                if (t.nodes.items[c].code == code) break c;
            } else blk: {
                const index: u32 = @intCast(t.nodes.items.len);
                try t.nodes.append(t.arena, .{ .code = code });
                try t.nodes.items[at].children.append(t.arena, index);
                break :blk index;
            };
            at = found;
        }
        const branch = &t.nodes.items[at];
        if (branch.digits.len == 0) {
            branch.digits = try t.arena.dupe(u8, digits);
        } else {
            for (branch.digits, digits) |*d, e| d.* = @max(d.*, e);
        }
    }

    /// The file: the nodes in the order they are reached a level at a
    /// time, so a node's children stand together.
    fn write(t: *Tree, gpa: std.mem.Allocator, small: []const u32, codes: *const std.AutoHashMapUnmanaged(u32, u8), before: u8, after: u8) BuildError![]u8 {
        const arena = t.arena;
        const count = t.nodes.items.len;
        // Each node's place in the file, its children sorted by code.
        const order = try arena.alloc(u32, count);
        const place = try arena.alloc(u32, count);
        order[0] = 0;
        place[0] = 0;
        var filled: usize = 1;
        var next: usize = 0;
        while (next < filled) : (next += 1) {
            const children = t.nodes.items[order[next]].children.items;
            if (children.len > 255) return error.TooMany;
            std.mem.sort(u32, children, t, struct {
                fn less(tree: *Tree, a: u32, b: u32) bool {
                    return tree.nodes.items[a].code < tree.nodes.items[b].code;
                }
            }.less);
            for (children) |c| {
                order[filled] = c;
                place[c] = @intCast(filled);
                filled += 1;
            }
        }

        // The values, each once: from the first digit that is not 0 to
        // the last.
        var pool: std.ArrayList(u8) = .empty;
        var offsets: std.ArrayList(u32) = .empty;
        const value_of = try arena.alloc(u16, count);
        for (t.nodes.items, 0..) |branch, i| {
            value_of[i] = 0;
            if (branch.digits.len == 0) continue;
            var first: usize = 0;
            while (first < branch.digits.len and branch.digits[first] == 0) first += 1;
            if (first == branch.digits.len) continue;
            var end = branch.digits.len;
            while (branch.digits[end - 1] == 0) end -= 1;
            if (first > 255 or end - first > 255) return error.TooMany;
            var entry: [257]u8 = undefined;
            entry[0] = @intCast(first);
            entry[1] = @intCast(end - first);
            @memcpy(entry[2..][0 .. end - first], branch.digits[first..end]);
            const key = try arena.dupe(u8, entry[0 .. 2 + end - first]);
            const got = try t.values.getOrPut(arena, key);
            if (!got.found_existing) {
                try offsets.append(arena, @intCast(pool.items.len));
                try pool.appendSlice(arena, key);
            }
            if (got.index + 1 > std.math.maxInt(u16)) return error.TooMany;
            value_of[i] = @intCast(got.index + 1);
        }

        // The alphabet: each letter and its capital, by code point.
        var alphabet: std.ArrayList(u32) = .empty;
        for (small) |char| {
            try alphabet.append(arena, char);
            const capital = capitalOf(char).?;
            if (capital != char) try alphabet.append(arena, capital);
        }
        std.mem.sort(u32, alphabet.items, {}, std.sort.asc(u32));

        const size = header_size + alphabet.items.len * letter_size + count * node_size + offsets.items.len * 4 + pool.items.len;
        const out = try gpa.alloc(u8, size);
        errdefer gpa.free(out);
        @memcpy(out[0..4], MAGIC);
        out[4] = FORM;
        out[5] = before;
        out[6] = after;
        out[7] = 0;
        std.mem.writeInt(u32, out[8..12], @intCast(alphabet.items.len), .little);
        std.mem.writeInt(u32, out[12..16], @intCast(count), .little);
        std.mem.writeInt(u32, out[16..20], @intCast(offsets.items.len), .little);
        std.mem.writeInt(u32, out[20..24], @intCast(pool.items.len), .little);
        var at: usize = header_size;
        for (alphabet.items) |char| {
            std.mem.writeInt(u32, out[at..][0..4], char, .little);
            out[at + 4] = codes.get(char).?;
            @memset(out[at + 5 ..][0..3], 0);
            at += letter_size;
        }
        for (order) |i| {
            const branch = t.nodes.items[i];
            const children = branch.children.items;
            const first: u32 = if (children.len == 0) 0 else place[children[0]];
            std.mem.writeInt(u32, out[at..][0..4], first, .little);
            std.mem.writeInt(u16, out[at + 4 ..][0..2], value_of[i], .little);
            out[at + 6] = branch.code;
            out[at + 7] = @intCast(children.len);
            at += node_size;
        }
        for (offsets.items) |o| {
            std.mem.writeInt(u32, out[at..][0..4], o, .little);
            at += 4;
        }
        @memcpy(out[at..], pool.items);
        return out;
    }
};
