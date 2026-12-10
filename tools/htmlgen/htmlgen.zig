// SPDX-License-Identifier: MPL-2.0
//! htmlgen: the `html` module's tables from the WHATWG's lists, which
//! scripts/fetch-whatwg.sh fetches into toolchain/whatwg. Run by hand;
//! the tables it writes are committed, and the build never runs it.
//!
//!   htmlgen entities <entities.json> <out.zig>
//!   htmlgen encodings <encodings.json> <index directory> <out.zig>
//!   htmlgen cjk <index directory> <out.zig>
//!
//! `entities` writes the HTML standard's named character references
//! (src/disk/libs/html/engine/entities_table.zig): every name, with its
//! semicolon or, for the 106 a page may write without one, without it,
//! sorted by its bytes so that the tokenizer narrows a range of them a
//! character at a time; each with the one or two code points it stands
//! for. The names are one string, each entry its place in it.
//!
//! `encodings` writes the Encoding Standard's encodings
//! (src/disk/libs/html/engine/encodings_table.zig): each one's name, as
//! an enum in the standard's order; every label, sorted, with the
//! encoding it names; and for each single-byte encoding the code points
//! of the bytes 0x80 to 0xFF from its index file - 0 where the index has
//! none, which no index maps a byte to.
//!
//! `cjk` writes the indexes of the Chinese, Japanese and Korean
//! multi-byte encodings (src/disk/libs/html/engine/encodings_cjk_table.zig):
//! jis0208 (Shift_JIS, EUC-JP, ISO-2022-JP), jis0212 (EUC-JP), euc-kr,
//! gb18030 (gb18030 and GBK) and big5, each as pieces of pointers that
//! follow one another - a run of `piece_gap` pointers or more the index
//! has no code point for starts a new piece, a shorter one is kept as 0s,
//! which no index maps a pointer to - with the low 16 bits of each code
//! point; Big5's code points past the BMP, all in plane 2, a bit each
//! beside. And gb18030's ranges, each pointer with its code point. It
//! stops where an index is not that: a pointer out of order, a code
//! point of 0, one past the BMP outside Big5's plane 2.

const std = @import("std");
const mem = std.mem;
const Io = std.Io;

fn fatal(comptime fmt: []const u8, args: anytype) noreturn {
    std.debug.print("htmlgen: " ++ fmt ++ "\n", args);
    std.process.exit(1);
}

const usage = "usage: htmlgen entities <entities.json> <out.zig> | htmlgen encodings <encodings.json> <index directory> <out.zig> | htmlgen cjk <index directory> <out.zig>";

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 2) fatal(usage, .{});
    const cwd = Io.Dir.cwd();
    const limit: Io.Limit = .limited(16 * 1024 * 1024);
    var out: std.ArrayList(u8) = .empty;

    if (mem.eql(u8, args[1], "entities")) {
        if (args.len != 4) fatal(usage, .{});
        const text = try cwd.readFileAlloc(io, args[2], arena, limit);
        try writeEntities(arena, &out, text);
        try cwd.writeFile(io, .{ .sub_path = args[3], .data = out.items });
        return;
    }
    if (mem.eql(u8, args[1], "encodings")) {
        if (args.len != 5) fatal(usage, .{});
        const text = try cwd.readFileAlloc(io, args[2], arena, limit);
        const indexes = try cwd.openDir(io, args[3], .{});
        try writeEncodings(io, arena, &out, text, indexes, limit);
        try cwd.writeFile(io, .{ .sub_path = args[4], .data = out.items });
        return;
    }
    if (mem.eql(u8, args[1], "cjk")) {
        if (args.len != 4) fatal(usage, .{});
        const indexes = try cwd.openDir(io, args[2], .{});
        try writeCjk(io, arena, &out, indexes, limit);
        try cwd.writeFile(io, .{ .sub_path = args[3], .data = out.items });
        return;
    }
    fatal(usage, .{});
}

// --- entities ----------------------------------------------------------------

const Entity = struct { name: []const u8, first: u21, second: u21 };

fn lessByName(_: void, a: Entity, b: Entity) bool {
    return mem.order(u8, a.name, b.name) == .lt;
}

fn writeEntities(arena: mem.Allocator, out: *std.ArrayList(u8), text: []const u8) !void {
    const parsed = try std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{});
    if (parsed != .object) fatal("entities.json: not an object", .{});
    var list: std.ArrayList(Entity) = .empty;
    var it = parsed.object.iterator();
    while (it.next()) |entry| {
        const key = entry.key_ptr.*;
        if (key.len < 2 or key[0] != '&') fatal("entities.json: a name without its &: {s}", .{key});
        const points = (entry.value_ptr.object.get("codepoints") orelse fatal("{s}: no code points", .{key})).array.items;
        if (points.len < 1 or points.len > 2) fatal("{s}: {d} code points", .{ key, points.len });
        const first: u21 = @intCast(points[0].integer);
        const second: u21 = if (points.len == 2) @intCast(points[1].integer) else 0;
        if (second > 0xFFFF) fatal("{s}: a second code point past the BMP", .{key});
        try list.append(arena, .{ .name = key[1..], .first = first, .second = second });
    }
    mem.sort(Entity, list.items, {}, lessByName);
    var bytes: usize = 0;
    var longest: usize = 0;
    var bare: usize = 0;
    for (list.items) |e| {
        bytes += e.name.len;
        longest = @max(longest, e.name.len);
        if (e.name[e.name.len - 1] != ';') bare += 1;
    }
    if (bytes > 0xFFFF) fatal("the names take {d} bytes, more than an entry's u16 reaches", .{bytes});
    try out.print(arena,
        \\// SPDX-License-Identifier: MIT
        \\//! The HTML standard's named character references (its entities.json,
        \\//! the WHATWG's, CC BY 4.0), written by tools/htmlgen. {d} names, {d}
        \\//! of them without the semicolon a page may leave out; the longest is
        \\//! {d} bytes. Sorted by their bytes: the names that begin with what the
        \\//! tokenizer has read so far are one range of them.
        \\
        \\/// Every name, without its `&`, one after another in the order of
        \\/// `entities`.
        \\pub const names: []const u8 =
        \\
    , .{ list.items.len, bare, longest });
    var at: usize = 0;
    while (at < list.items.len) {
        try out.appendSlice(arena, "    \"");
        var line: usize = 0;
        while (at < list.items.len and line < 80) : (at += 1) {
            try out.appendSlice(arena, list.items[at].name);
            line += list.items[at].name.len;
        }
        try out.appendSlice(arena, if (at < list.items.len) "\" ++\n" else "\";\n");
    }
    try out.print(arena,
        \\
        \\/// The longest name, in bytes.
        \\pub const longest = {d};
        \\
        \\/// A name - `len` bytes of `names` from `at` - and what it stands for:
        \\/// `first`, and `second` after it where it is two code points (0 where
        \\/// it is one).
        \\pub const Entity = struct {{ at: u16, len: u8, second: u16 = 0, first: u21 }};
        \\
        \\pub const entities = [_]Entity{{
        \\
    , .{longest});
    var place: usize = 0;
    for (list.items) |e| {
        if (e.second != 0) {
            try out.print(arena, "    .{{ .at = {d}, .len = {d}, .first = 0x{X}, .second = 0x{X} }},\n", .{ place, e.name.len, e.first, e.second });
        } else {
            try out.print(arena, "    .{{ .at = {d}, .len = {d}, .first = 0x{X} }},\n", .{ place, e.name.len, e.first });
        }
        place += e.name.len;
    }
    try out.appendSlice(arena, "};\n");
}

// --- encodings ---------------------------------------------------------------

const Named = struct { name: []const u8, ident: []const u8, single: bool };
const Label = struct { label: []const u8, ident: []const u8 };

fn lessByLabel(_: void, a: Label, b: Label) bool {
    return mem.order(u8, a.label, b.label) == .lt;
}

/// The enum's name for an encoding's: lower case, `-` as `_`.
fn identOf(arena: mem.Allocator, name: []const u8) ![]const u8 {
    const ident = try arena.alloc(u8, name.len);
    for (name, ident) |c, *d| d.* = if (c == '-') '_' else std.ascii.toLower(c);
    return ident;
}

fn writeEncodings(io: Io, arena: mem.Allocator, out: *std.ArrayList(u8), text: []const u8, indexes: Io.Dir, limit: Io.Limit) !void {
    const parsed = try std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{});
    if (parsed != .array) fatal("encodings.json: not an array", .{});
    var named: std.ArrayList(Named) = .empty;
    var labels: std.ArrayList(Label) = .empty;
    for (parsed.array.items) |group| {
        const heading = group.object.get("heading").?.string;
        const single = mem.eql(u8, heading, "Legacy single-byte encodings");
        for (group.object.get("encodings").?.array.items) |encoding| {
            const name = encoding.object.get("name").?.string;
            const ident = try identOf(arena, name);
            try named.append(arena, .{ .name = name, .ident = ident, .single = single });
            for (encoding.object.get("labels").?.array.items) |label| try labels.append(arena, .{ .label = label.string, .ident = ident });
        }
    }
    mem.sort(Label, labels.items, {}, lessByLabel);
    try out.print(arena,
        \\// SPDX-License-Identifier: MIT
        \\//! The Encoding Standard's encodings (encodings.json and its index
        \\//! files, the WHATWG's, CC BY 4.0), written by tools/htmlgen: {d}
        \\//! encodings, {d} labels.
        \\
        \\/// Every encoding, in the standard's order.
        \\pub const Encoding = enum(u8) {{
        \\
    , .{ named.items.len, labels.items.len });
    for (named.items) |n| try out.print(arena, "    {s},\n", .{n.ident});
    try out.appendSlice(arena,
        \\};
        \\
        \\/// Each encoding's name as the standard writes it, by `Encoding`.
        \\pub const names = [_][:0]const u8{
        \\
    );
    for (named.items) |n| try out.print(arena, "    \"{s}\",\n", .{n.name});
    try out.appendSlice(arena,
        \\};
        \\
        \\/// A label - in lower case, as a page's is once it is - and the
        \\/// encoding it names. Sorted by the label's bytes.
        \\pub const Label = struct { label: []const u8, encoding: Encoding };
        \\
        \\pub const labels = [_]Label{
        \\
    );
    for (labels.items) |l| try out.print(arena, "    .{{ .label = \"{s}\", .encoding = .{s} }},\n", .{ l.label, l.ident });
    try out.appendSlice(arena,
        \\};
        \\
        \\/// A single-byte encoding's code points for the bytes 0x80 to 0xFF, by
        \\/// `Encoding`; null for an encoding of another kind. 0 is a byte the
        \\/// index maps to nothing: an error, read as U+FFFD.
        \\pub const single_byte = [_]?*const [128]u16{
        \\
    );
    for (named.items) |n| {
        if (n.single) try out.print(arena, "    &{s},\n", .{n.ident}) else try out.appendSlice(arena, "    null,\n");
    }
    try out.appendSlice(arena, "};\n");
    for (named.items) |n| {
        if (!n.single) continue;
        // ISO-8859-8-I is ISO-8859-8's bytes, read in logical order.
        const index_name = if (mem.eql(u8, n.ident, "iso_8859_8_i")) "iso-8859-8" else try std.ascii.allocLowerString(arena, n.name);
        const file = try mem.concat(arena, u8, &.{ "index-", index_name, ".txt" });
        const index = try indexes.readFileAlloc(io, file, arena, limit);
        var points = [_]u16{0} ** 128;
        var lines = mem.splitScalar(u8, index, '\n');
        while (lines.next()) |line| {
            const trimmed = mem.trim(u8, line, " \t\r");
            if (trimmed.len == 0 or trimmed[0] == '#') continue;
            var fields = mem.tokenizeAny(u8, trimmed, " \t");
            const pointer = try std.fmt.parseInt(u8, fields.next().?, 10);
            const point_text = fields.next().?;
            if (!mem.startsWith(u8, point_text, "0x")) fatal("{s}: {s} is no code point", .{ file, point_text });
            points[pointer] = try std.fmt.parseInt(u16, point_text[2..], 16);
        }
        try out.print(arena, "\nconst {s} = [128]u16{{", .{n.ident});
        for (points, 0..) |p, i| {
            if (i % 8 == 0) try out.appendSlice(arena, "\n   ");
            try out.print(arena, " 0x{X:0>4},", .{p});
        }
        try out.appendSlice(arena, "\n};\n");
    }
}

// --- the CJK indexes -----------------------------------------------------------

/// Pointers an index has no code point for, this many in a row or more,
/// start a new piece; fewer are kept as 0s.
const piece_gap = 32;

const Pair = struct { pointer: u32, point: u21 };

/// An index file's pointers and code points, in the file's order, which
/// is the pointers'.
fn readIndex(io: Io, arena: mem.Allocator, indexes: Io.Dir, name: []const u8, limit: Io.Limit) ![]Pair {
    const file = try mem.concat(arena, u8, &.{ "index-", name, ".txt" });
    const text = try indexes.readFileAlloc(io, file, arena, limit);
    var pairs: std.ArrayList(Pair) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const trimmed = mem.trim(u8, line, " \t\r");
        if (trimmed.len == 0 or trimmed[0] == '#') continue;
        var fields = mem.tokenizeAny(u8, trimmed, " \t");
        const pointer = try std.fmt.parseInt(u32, fields.next().?, 10);
        const point_text = fields.next() orelse fatal("{s}: pointer {d} has no code point", .{ file, pointer });
        if (!mem.startsWith(u8, point_text, "0x")) fatal("{s}: {s} is no code point", .{ file, point_text });
        const point = try std.fmt.parseInt(u21, point_text[2..], 16);
        if (pairs.items.len > 0 and pointer <= pairs.items[pairs.items.len - 1].pointer) fatal("{s}: pointer {d} out of order", .{ file, pointer });
        try pairs.append(arena, .{ .pointer = pointer, .point = point });
    }
    if (pairs.items.len == 0) fatal("{s}: no pointers", .{file});
    return pairs.items;
}

/// One index as pieces and their code points' low 16 bits; with
/// `plane2`, Big5's, a bit for each code point past the BMP.
fn writeIndex(arena: mem.Allocator, out: *std.ArrayList(u8), name: []const u8, ident: []const u8, pairs: []const Pair, plane2: bool) !void {
    const Piece = struct { first: u32, count: u32, at: u32 };
    var pieces: std.ArrayList(Piece) = .empty;
    var points: std.ArrayList(u16) = .empty;
    var high: std.ArrayList(u8) = .empty;
    var wide: usize = 0;
    for (pairs, 0..) |pair, i| {
        if (pair.point == 0) fatal("index-{s}.txt: pointer {d} has code point 0", .{ name, pair.pointer });
        if (pair.point > 0xFFFF and !(plane2 and pair.point >> 16 == 2)) fatal("index-{s}.txt: pointer {d}'s code point {X} is past the BMP", .{ name, pair.pointer, pair.point });
        if (pair.point & 0xFFFF == 0) fatal("index-{s}.txt: pointer {d}'s code point {X} reads as none", .{ name, pair.pointer, pair.point });
        if (i == 0 or pair.pointer - pairs[i - 1].pointer - 1 >= piece_gap) {
            try pieces.append(arena, .{ .first = pair.pointer, .count = 0, .at = @intCast(points.items.len) });
        } else {
            for (pairs[i - 1].pointer + 1..pair.pointer) |_| try points.append(arena, 0);
        }
        try points.append(arena, @truncate(pair.point));
        const at = points.items.len - 1;
        while (high.items.len * 8 < points.items.len) try high.append(arena, 0);
        if (pair.point > 0xFFFF) {
            high.items[at / 8] |= @as(u8, 1) << @intCast(at % 8);
            wide += 1;
        }
        const last = &pieces.items[pieces.items.len - 1];
        last.count = @intCast(points.items.len - last.at);
    }
    if (pairs[pairs.len - 1].pointer > 0xFFFF or points.items.len > 0xFFFF) fatal("index-{s}.txt: past what a piece's u16 holds", .{name});
    try out.print(arena,
        \\
        \\/// index-{s}.txt: {d} code points, pointers {d} to {d}; {d}
        \\/// pieces, {d} entries.
        \\pub const {s}: Index = .{{ .pieces = &{s}_pieces, .points = &{s}_points }};
        \\
        \\const {s}_pieces = [_]Piece{{
        \\
    , .{ name, pairs.len, pairs[0].pointer, pairs[pairs.len - 1].pointer, pieces.items.len, points.items.len, ident, ident, ident, ident });
    for (pieces.items) |p| try out.print(arena, "    .{{ .first = {d}, .count = {d}, .at = {d} }},\n", .{ p.first, p.count, p.at });
    try out.print(arena, "}};\n\nconst {s}_points = [_]u16{{", .{ident});
    for (points.items, 0..) |p, i| {
        if (i % 12 == 0) try out.appendSlice(arena, "\n   ");
        try out.print(arena, " 0x{X:0>4},", .{p});
    }
    try out.appendSlice(arena, "\n};\n");
    if (!plane2) return;
    try out.print(arena,
        \\
        \\/// A bit for each of `big5`'s code points, the first of each byte its
        \\/// low bit: set where the code point is 0x20000 above its 16 bits, in
        \\/// plane 2. {d} of them.
        \\pub const big5_plane2 = [_]u8{{
    , .{wide});
    for (high.items, 0..) |byte, i| {
        if (i % 16 == 0) try out.appendSlice(arena, "\n   ");
        try out.print(arena, " 0x{X:0>2},", .{byte});
    }
    try out.appendSlice(arena, "\n};\n");
}

fn writeCjk(io: Io, arena: mem.Allocator, out: *std.ArrayList(u8), indexes: Io.Dir, limit: Io.Limit) !void {
    const Table = struct { name: []const u8, ident: []const u8, plane2: bool = false };
    const tables = [_]Table{
        .{ .name = "jis0208", .ident = "jis0208" },
        .{ .name = "jis0212", .ident = "jis0212" },
        .{ .name = "euc-kr", .ident = "euc_kr" },
        .{ .name = "gb18030", .ident = "gb18030" },
        .{ .name = "big5", .ident = "big5", .plane2 = true },
    };
    try out.appendSlice(arena,
        \\// SPDX-License-Identifier: MIT
        \\//! The Encoding Standard's indexes of the Chinese, Japanese and Korean
        \\//! multi-byte encodings (its index files, the WHATWG's, CC BY 4.0),
        \\//! written by tools/htmlgen (`htmlgen cjk`); never edited by hand.
        \\//! Each index is pieces of pointers that follow one another, each
        \\//! pointer's code point in `points` - its low 16 bits, 0 where the
        \\//! index has none -, the pieces sorted by their first pointer.
        \\
        \\/// The pointers `first` to `first + count - 1`, their code points
        \\/// from `at` on in the index's `points`.
        \\pub const Piece = struct { first: u16, count: u16, at: u16 };
        \\
        \\pub const Index = struct { pieces: []const Piece, points: []const u16 };
        \\
    );
    for (tables) |n| {
        const pairs = try readIndex(io, arena, indexes, n.name, limit);
        try writeIndex(arena, out, n.name, n.ident, pairs, n.plane2);
    }
    const ranges = try readIndex(io, arena, indexes, "gb18030-ranges", limit);
    try out.print(arena,
        \\
        \\/// index-gb18030-ranges.txt: {d} pointers of gb18030's four bytes,
        \\/// each with the code point it stands for; a pointer up to the next
        \\/// stands for as many past it.
        \\pub const gb18030_ranges = [_][2]u32{{
        \\
    , .{ranges.len});
    for (ranges) |r| try out.print(arena, "    .{{ {d}, 0x{X:0>4} }},\n", .{ r.pointer, r.point });
    try out.appendSlice(arena, "};\n");
}
