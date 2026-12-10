// SPDX-License-Identifier: MIT
//! The encoding a page is read in against html5lib-tests' encoding
//! cases (MIT, fetched by scripts/fetch-html5lib-tests.sh into
//! toolchain/html5lib-tests): each case's bytes read as a whole page,
//! with no encoding given, and the encoding the standard settles on -
//! the prescan's, or a later `<meta>`'s that has the page read again -
//! compared with the one the case names. The `scripted` cases, whose
//! scripts write the `<meta>`, are not read: the library runs none.
//! A case that fails is listed in `encoding-known-failures.txt` with
//! why; one that fails unlisted, or passes listed, fails the test.
//!
//! And the decoders of the Chinese, Japanese and Korean encodings
//! against the Encoding Standard's index files (the WHATWG's, CC BY 4.0,
//! fetched by scripts/fetch-whatwg.sh into toolchain/whatwg): every
//! pointer the bytes of each reach - two bytes, or EUC-JP's three for
//! JIS X 0212, and gb18030's four - written as the standard's encoders
//! write it and read back, each the code point its index has, or an
//! error where it has none.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const test_options = @import("test_options");
const memory_mod = @import("../memory.zig");
const encoding = @import("../encoding.zig");
const parse_mod = @import("../parse.zig");
const List = memory_mod.List;

const Case = struct { index: usize, data: []const u8, expected: []const u8 };

fn readCases(arena: mem.Allocator, text: []const u8) ![]Case {
    var cases: std.ArrayList(Case) = .empty;
    var at: usize = 0;
    while (mem.indexOfPos(u8, text, at, "#data\n")) |start| {
        const data_start = start + "#data\n".len;
        const mark = mem.indexOfPos(u8, text, data_start, "\n#encoding\n") orelse break;
        const value_start = mark + "\n#encoding\n".len;
        const value_end = mem.indexOfScalarPos(u8, text, value_start, '\n') orelse text.len;
        try cases.append(arena, .{ .index = cases.items.len, .data = text[data_start..mark], .expected = text[value_start..value_end] });
        at = value_end;
    }
    return cases.items;
}

const Known = struct { name: []const u8, seen: bool = false };

test "html5lib-tests' encoding cases" {
    if (test_options.html5lib_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;

    var known: std.ArrayList(Known) = .empty;
    var lines = mem.splitScalar(u8, @embedFile("encoding-known-failures.txt"), '\n');
    while (lines.next()) |l| {
        if (l.len == 0 or l[0] == '#') continue;
        const end = mem.indexOf(u8, l, " -- ") orelse l.len;
        try known.append(arena, .{ .name = l[0..end] });
    }

    const dir_path = try std.fmt.allocPrint(arena, "{s}/encoding", .{test_options.html5lib_dir});
    var dir = try std.Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true });
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind == .file and mem.endsWith(u8, entry.name, ".dat")) try names.append(arena, try arena.dupe(u8, entry.name));
    }
    mem.sort([]const u8, names.items, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return mem.order(u8, a, b) == .lt;
        }
    }.less);

    var total: usize = 0;
    var passed: usize = 0;
    var unexpected: usize = 0;
    for (names.items) |file| {
        const text = try dir.readFileAlloc(io, file, arena, .limited(16 << 20));
        for (try readCases(arena, text)) |case| {
            total += 1;
            const expected = encoding.getEncoding(case.expected) orelse return error.UnknownEncodingInCase;
            const parsed = try parse_mod.parse(memory_mod.test_memory, case.data, .{});
            parsed.doc.destroy();
            const ok = parsed.encoding == expected;
            const name = try std.fmt.allocPrint(arena, "{s} #{d}", .{ file, case.index });
            var listed = false;
            for (known.items) |*k| {
                if (mem.eql(u8, k.name, name)) {
                    k.seen = true;
                    listed = true;
                }
            }
            if (ok) passed += 1;
            if (ok == listed) {
                unexpected += 1;
                if (unexpected <= 20) std.debug.print("\n{s}: {s}: expected {s}, got {s}\n  data: {f}\n", .{
                    if (ok) "passes, but listed" else "FAILS",
                    name,
                    case.expected,
                    encoding.nameOf(parsed.encoding),
                    std.json.fmt(case.data[0..@min(case.data.len, 300)], .{}),
                });
            }
        }
    }
    std.debug.print("\nhtml5lib-tests' encoding: {d} of {d} cases pass\n", .{ passed, total });
    for (known.items) |k| {
        if (!k.seen) std.debug.print("  listed, but no such case: {s}\n", .{k.name});
    }
    try testing.expectEqual(@as(usize, 0), unexpected);
}

/// An index file of toolchain/whatwg read into a map, pointer to code
/// point; null where the file is not there.
fn readIndexFile(arena: mem.Allocator, name: []const u8) !?std.AutoHashMap(u32, u21) {
    const path = try std.fmt.allocPrint(arena, "{s}/index-{s}.txt", .{ test_options.whatwg_dir, name });
    const text = std.Io.Dir.cwd().readFileAlloc(testing.io, path, arena, .limited(4 << 20)) catch |err| switch (err) {
        error.FileNotFound => return null,
        else => return err,
    };
    var map = std.AutoHashMap(u32, u21).init(arena);
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const trimmed = mem.trim(u8, line, " \t\r");
        if (trimmed.len == 0 or trimmed[0] == '#') continue;
        var fields = mem.tokenizeAny(u8, trimmed, " \t");
        const pointer = try std.fmt.parseInt(u32, fields.next().?, 10);
        const point = try std.fmt.parseInt(u21, fields.next().?[2..], 16);
        try map.put(pointer, point);
    }
    return map;
}

/// How a pointer of an index is written: the Encoding Standard's
/// encoders' bytes for it.
const Way = enum { shift_jis, euc_jp, euc_jp_0212, iso_2022_jp, euc_kr, gb18030, big5 };

/// How many pointers the way's bytes reach.
fn pointersOf(way: Way) u32 {
    return switch (way) {
        .shift_jis => 60 * 188,
        .euc_jp, .euc_jp_0212, .iso_2022_jp => 94 * 94,
        .euc_kr, .gb18030 => 126 * 190,
        .big5 => 126 * 157,
    };
}

/// The bytes `pointer` is written as, into `into`; the trail byte last.
fn pointerBytes(way: Way, pointer: u32, into: *[3]u8) []const u8 {
    switch (way) {
        .shift_jis => {
            const lead = pointer / 188;
            const trail = pointer % 188;
            into[0] = @intCast(lead + @as(u32, if (lead < 0x1F) 0x81 else 0xC1));
            into[1] = @intCast(trail + @as(u32, if (trail < 0x3F) 0x40 else 0x41));
            return into[0..2];
        },
        .euc_jp, .euc_jp_0212 => {
            const at: usize = if (way == .euc_jp_0212) 1 else 0;
            into[0] = 0x8F;
            into[at] = @intCast(pointer / 94 + 0xA1);
            into[at + 1] = @intCast(pointer % 94 + 0xA1);
            return into[0 .. at + 2];
        },
        .iso_2022_jp => {
            into[0] = @intCast(pointer / 94 + 0x21);
            into[1] = @intCast(pointer % 94 + 0x21);
            return into[0..2];
        },
        .euc_kr => {
            into[0] = @intCast(pointer / 190 + 0x81);
            into[1] = @intCast(pointer % 190 + 0x41);
            return into[0..2];
        },
        .gb18030 => {
            const trail = pointer % 190;
            into[0] = @intCast(pointer / 190 + 0x81);
            into[1] = @intCast(trail + @as(u32, if (trail < 0x3F) 0x40 else 0x41));
            return into[0..2];
        },
        .big5 => {
            const trail = pointer % 157;
            into[0] = @intCast(pointer / 157 + 0x81);
            into[1] = @intCast(trail + @as(u32, if (trail < 0x3F) 0x40 else 0x62));
            return into[0..2];
        },
    }
}

fn appendPoint(arena: mem.Allocator, list: *std.ArrayList(u8), cp: u21) !void {
    var buffer: [4]u8 = undefined;
    const n = try std.unicode.utf8Encode(cp, &buffer);
    try list.appendSlice(arena, buffer[0..n]);
}

/// Where two texts first differ, the code point of each there printed.
fn expectSameText(what: []const u8, expected: []const u8, found: []const u8) !void {
    if (mem.eql(u8, expected, found)) return;
    const at = mem.indexOfDiff(u8, expected, found).?;
    const from = at -| 12;
    std.debug.print("{s}: unlike at byte {d}: expected {x}, found {x}\n", .{ what, at, expected[from..@min(expected.len, at + 12)], found[from..@min(found.len, at + 12)] });
    return error.TestExpectedEqual;
}

test "every pointer of the Encoding Standard's indexes for Chinese, Japanese and Korean, as its decoders read it" {
    if (test_options.whatwg_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const Check = struct { way: Way, index: []const u8, encoding: encoding.Encoding };
    const checks = [_]Check{
        .{ .way = .shift_jis, .index = "jis0208", .encoding = .shift_jis },
        .{ .way = .euc_jp, .index = "jis0208", .encoding = .euc_jp },
        .{ .way = .iso_2022_jp, .index = "jis0208", .encoding = .iso_2022_jp },
        .{ .way = .euc_jp_0212, .index = "jis0212", .encoding = .euc_jp },
        .{ .way = .euc_kr, .index = "euc-kr", .encoding = .euc_kr },
        .{ .way = .gb18030, .index = "gb18030", .encoding = .gb18030 },
        .{ .way = .gb18030, .index = "gb18030", .encoding = .gbk },
        .{ .way = .big5, .index = "big5", .encoding = .big5 },
    };
    var had: usize = 0;
    for (checks) |check| {
        const index = (try readIndexFile(arena, check.index)) orelse return error.SkipZigTest;
        // Every pointer the bytes reach, one after another: what the
        // index has as its code point, Shift_JIS's user-defined area as
        // the private use area's, Big5's four as two code points each,
        // the rest an error - its trail byte read again where it is ASCII.
        var input: std.ArrayList(u8) = .empty;
        var expected: std.ArrayList(u8) = .empty;
        if (check.way == .iso_2022_jp) try input.appendSlice(arena, "\x1B$B");
        var pointer: u32 = 0;
        while (pointer < pointersOf(check.way)) : (pointer += 1) {
            var room: [3]u8 = undefined;
            const bytes = pointerBytes(check.way, pointer, &room);
            try input.appendSlice(arena, bytes);
            const big5_pair: ?[2]u21 = if (check.way != .big5) null else switch (pointer) {
                1133 => .{ 0x00CA, 0x0304 },
                1135 => .{ 0x00CA, 0x030C },
                1164 => .{ 0x00EA, 0x0304 },
                1166 => .{ 0x00EA, 0x030C },
                else => null,
            };
            if (check.way == .shift_jis and pointer >= 8836 and pointer <= 10715) {
                try appendPoint(arena, &expected, @intCast(0xE000 - 8836 + pointer));
            } else if (big5_pair) |pair| {
                try appendPoint(arena, &expected, pair[0]);
                try appendPoint(arena, &expected, pair[1]);
            } else if (index.get(pointer)) |cp| {
                try appendPoint(arena, &expected, cp);
                had += 1;
            } else {
                try appendPoint(arena, &expected, 0xFFFD);
                const trail = bytes[bytes.len - 1];
                if (trail < 0x80 and check.way != .iso_2022_jp) try expected.append(arena, trail);
            }
        }
        if (check.way == .iso_2022_jp) try input.appendSlice(arena, "\x1B(B");
        var out: List(u8) = .{};
        defer out.deinit(memory_mod.test_memory);
        try encoding.decode(memory_mod.test_memory, input.items, check.encoding, &out);
        try expectSameText(encoding.nameOf(check.encoding), expected.items, out.items());
    }
    // jis0208's 7724 code points by Shift_JIS, the 7336 of them below
    // pointer 8836 by EUC-JP and ISO-2022-JP, jis0212's 6067, euc-kr's
    // 17048, gb18030's 23940 by gb18030 and GBK, big5's 18590.
    try testing.expectEqual(@as(usize, 7724 + 7336 * 2 + 6067 + 17048 + 23940 * 2 + 18590), had);
}

test "every pointer of gb18030's four bytes, as its ranges have it" {
    if (test_options.whatwg_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const ranges = (try readIndexFile(arena, "gb18030-ranges")) orelse return error.SkipZigTest;
    var starts: std.ArrayList(u32) = .empty;
    var keys = ranges.keyIterator();
    while (keys.next()) |key| try starts.append(arena, key.*);
    mem.sort(u32, starts.items, {}, std.sort.asc(u32));
    try testing.expectEqual(@as(usize, 207), starts.items.len);
    var input: std.ArrayList(u8) = .empty;
    var expected: std.ArrayList(u8) = .empty;
    var range: usize = 0;
    var pointer: u32 = 0;
    // Every pointer four bytes reach: those past the BMP's and short of
    // the planes', and those past U+10FFFF, an error each.
    while (pointer < 126 * 10 * 126 * 10) : (pointer += 1) {
        try input.appendSlice(arena, &.{
            @intCast(pointer / 12600 + 0x81),
            @intCast(pointer / 1260 % 10 + 0x30),
            @intCast(pointer / 10 % 126 + 0x81),
            @intCast(pointer % 10 + 0x30),
        });
        while (range + 1 < starts.items.len and starts.items[range + 1] <= pointer) range += 1;
        if ((pointer > 39419 and pointer < 189000) or pointer > 1237575) {
            try appendPoint(arena, &expected, 0xFFFD);
        } else if (pointer == 7457) {
            try appendPoint(arena, &expected, 0xE7C7);
        } else {
            const start = starts.items[range];
            try appendPoint(arena, &expected, @intCast(ranges.get(start).? + pointer - start));
        }
    }
    var out: List(u8) = .{};
    defer out.deinit(memory_mod.test_memory);
    try encoding.decode(memory_mod.test_memory, input.items, .gb18030, &out);
    try expectSameText("gb18030's four bytes", expected.items, out.items());
}
