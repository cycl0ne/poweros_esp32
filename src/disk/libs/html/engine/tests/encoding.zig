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

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const test_options = @import("test_options");
const memory_mod = @import("../memory.zig");
const encoding = @import("../encoding.zig");
const parse_mod = @import("../parse.zig");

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
