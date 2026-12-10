// SPDX-License-Identifier: MIT
//! The tokenizer against html5lib-tests' tokenizer cases (MIT, fetched
//! by scripts/fetch-html5lib-tests.sh into toolchain/html5lib-tests):
//! each case's input read in each state it names, and the tokens
//! compared with those it expects, runs of characters joined. The parse
//! errors a case lists are not compared: the tokenizer reports none.
//! A case that fails is listed in `tokenizer-known-failures.txt` with
//! why; one that fails unlisted, or passes listed, fails the test.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const json = std.json;
const test_options = @import("test_options");
const memory_mod = @import("../memory.zig");
const tokenizer = @import("../tokenizer.zig");

const Token = tokenizer.Token;

/// The tokens a case made, as the cases write them.
const Recorder = struct {
    arena: mem.Allocator,
    out: std.ArrayList(json.Value) = .empty,

    pub fn inForeignContent(r: *Recorder) bool {
        _ = r;
        return false;
    }

    fn string(r: *Recorder, s: []const u8) memory_mod.Error!json.Value {
        return .{ .string = r.arena.dupe(u8, s) catch return error.OutOfMemory };
    }

    fn optString(r: *Recorder, s: ?[]const u8) memory_mod.Error!json.Value {
        return if (s) |v| r.string(v) else .null;
    }

    pub fn token(r: *Recorder, t: Token) memory_mod.Error!void {
        const a = r.arena;
        var list = json.Array.init(a);
        const add = struct {
            fn add(l: *json.Array, v: json.Value) memory_mod.Error!void {
                l.append(v) catch return error.OutOfMemory;
            }
        }.add;
        switch (t) {
            .chars => |s| {
                // Runs joined, as the cases have them.
                if (r.out.items.len > 0) {
                    const last = &r.out.items[r.out.items.len - 1];
                    if (mem.eql(u8, last.array.items[0].string, "Character")) {
                        const old = last.array.items[1].string;
                        const joined = mem.concat(a, u8, &.{ old, s }) catch return error.OutOfMemory;
                        last.array.items[1] = .{ .string = joined };
                        return;
                    }
                }
                try add(&list, .{ .string = "Character" });
                try add(&list, try r.string(s));
            },
            .start => |tag| {
                try add(&list, .{ .string = "StartTag" });
                try add(&list, try r.string(tag.name));
                var attrs: json.ObjectMap = .empty;
                for (tag.attrs) |attr| attrs.put(a, a.dupe(u8, attr.name) catch return error.OutOfMemory, try r.string(attr.value)) catch return error.OutOfMemory;
                try add(&list, .{ .object = attrs });
                if (tag.self_closing) try add(&list, .{ .bool = true });
            },
            .end => |tag| {
                try add(&list, .{ .string = "EndTag" });
                try add(&list, try r.string(tag.name));
            },
            .comment => |s| {
                try add(&list, .{ .string = "Comment" });
                try add(&list, try r.string(s));
            },
            .doctype => |d| {
                try add(&list, .{ .string = "DOCTYPE" });
                try add(&list, try r.optString(d.name));
                try add(&list, try r.optString(d.public_id));
                try add(&list, try r.optString(d.system_id));
                try add(&list, .{ .bool = !d.force_quirks });
            },
            .pi => |p| {
                try add(&list, .{ .string = "ProcessingInstruction" });
                try add(&list, try r.string(p.target));
                try add(&list, try r.string(p.data));
            },
            .eof => return,
        }
        r.out.append(a, .{ .array = list }) catch return error.OutOfMemory;
    }
};

/// A case's string with its `\uXXXX` escapes undone a second time, as
/// `doubleEscaped` asks: surrogates on their own written as WTF-8.
fn unescape(arena: mem.Allocator, s: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] == '\\' and i + 5 < s.len + 0 and s[i + 1] == 'u') {
            var cp: u21 = try std.fmt.parseInt(u21, s[i + 2 .. i + 6], 16);
            i += 6;
            if (cp >= 0xD800 and cp <= 0xDBFF and i + 5 < s.len and s[i] == '\\' and s[i + 1] == 'u') {
                const low = try std.fmt.parseInt(u21, s[i + 2 .. i + 6], 16);
                if (low >= 0xDC00 and low <= 0xDFFF) {
                    cp = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00);
                    i += 6;
                }
            }
            var list: memory_mod.List(u8) = .{};
            defer list.deinit(memory_mod.test_memory);
            try tokenizer.appendCodePoint(&list, memory_mod.test_memory, cp);
            try out.appendSlice(arena, list.items());
        } else {
            try out.append(arena, s[i]);
            i += 1;
        }
    }
    return out.items;
}

fn unescapeValue(arena: mem.Allocator, v: json.Value) !json.Value {
    return switch (v) {
        .string => |s| .{ .string = try unescape(arena, s) },
        .array => |a| blk: {
            var copy = json.Array.init(arena);
            for (a.items) |item| try copy.append(try unescapeValue(arena, item));
            break :blk .{ .array = copy };
        },
        .object => |o| blk: {
            var copy: json.ObjectMap = .empty;
            var it = o.iterator();
            while (it.next()) |e| try copy.put(arena, try unescape(arena, e.key_ptr.*), try unescapeValue(arena, e.value_ptr.*));
            break :blk .{ .object = copy };
        },
        else => v,
    };
}

/// Line ends made LF, as the input stream's preprocessing makes them.
fn normalize(arena: mem.Allocator, s: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < s.len) : (i += 1) {
        if (s[i] == '\r') {
            try out.append(arena, '\n');
            if (i + 1 < s.len and s[i + 1] == '\n') i += 1;
        } else {
            try out.append(arena, s[i]);
        }
    }
    return out.items;
}

fn equal(a: json.Value, b: json.Value) bool {
    switch (a) {
        .null => return b == .null,
        .bool => |x| return b == .bool and b.bool == x,
        .integer => |x| return b == .integer and b.integer == x,
        .string => |x| return b == .string and mem.eql(u8, x, b.string),
        .array => |x| {
            if (b != .array or b.array.items.len != x.items.len) return false;
            for (x.items, b.array.items) |p, q| if (!equal(p, q)) return false;
            return true;
        },
        .object => |x| {
            if (b != .object or b.object.count() != x.count()) return false;
            var it = x.iterator();
            while (it.next()) |e| {
                const other = b.object.get(e.key_ptr.*) orelse return false;
                if (!equal(e.value_ptr.*, other)) return false;
            }
            return true;
        },
        else => return false,
    }
}

fn stateOf(name: []const u8) ?tokenizer.State {
    const states = [_]struct { []const u8, tokenizer.State }{
        .{ "Data state", .data },
        .{ "PLAINTEXT state", .plaintext },
        .{ "RCDATA state", .rcdata },
        .{ "RAWTEXT state", .rawtext },
        .{ "Script data state", .script_data },
        .{ "CDATA section state", .cdata_section },
    };
    for (states) |s| if (mem.eql(u8, s[0], name)) return s[1];
    return null;
}

const Known = struct { name: []const u8, seen: bool = false };

test "html5lib-tests' tokenizer cases" {
    if (test_options.html5lib_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;

    var known: std.ArrayList(Known) = .empty;
    var lines = mem.splitScalar(u8, @embedFile("tokenizer-known-failures.txt"), '\n');
    while (lines.next()) |line| {
        if (line.len == 0 or line[0] == '#') continue;
        const end = mem.indexOf(u8, line, " -- ") orelse line.len;
        try known.append(arena, .{ .name = line[0..end] });
    }

    const dir_path = try std.fmt.allocPrint(arena, "{s}/tokenizer", .{test_options.html5lib_dir});
    var dir = try std.Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true });
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (mem.endsWith(u8, entry.name, ".test")) try names.append(arena, try arena.dupe(u8, entry.name));
    }
    mem.sort([]const u8, names.items, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return mem.order(u8, a, b) == .lt;
        }
    }.less);

    var cases: usize = 0;
    var passed: usize = 0;
    var unexpected: usize = 0;
    for (names.items) |file| {
        const text = try dir.readFileAlloc(io, file, arena, .limited(16 << 20));
        const root = try json.parseFromSliceLeaky(json.Value, arena, text, .{});
        const tests = root.object.get("tests") orelse continue;
        for (tests.array.items, 0..) |case, index| {
            const description = if (case.object.get("description")) |d| d.string else "";
            const double = if (case.object.get("doubleEscaped")) |d| d.bool else false;
            var input = case.object.get("input").?.string;
            var expected = case.object.get("output").?;
            if (double) {
                input = try unescape(arena, input);
                expected = try unescapeValue(arena, expected);
            }
            input = try normalize(arena, input);
            const last_start: ?[]const u8 = if (case.object.get("lastStartTag")) |l| l.string else null;
            var states_buffer = [_]json.Value{.{ .string = "Data state" }};
            const states: []const json.Value = if (case.object.get("initialStates")) |s| s.array.items else &states_buffer;
            for (states) |state_name| {
                cases += 1;
                var recorder: Recorder = .{ .arena = arena };
                var t = tokenizer.Tokenizer(Recorder).init(memory_mod.test_memory, &recorder, input);
                defer t.deinit();
                t.state = stateOf(state_name.string).?;
                if (last_start) |l| try t.setLastStartTag(l);
                try t.run();
                const got: json.Value = .{ .array = .{ .items = recorder.out.items, .capacity = recorder.out.items.len, .allocator = arena } };
                const ok = equal(expected, got);
                const name = try std.fmt.allocPrint(arena, "{s} #{d} ({s}): {s}", .{ file, index, state_name.string, description });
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
                    if (unexpected <= 30) {
                        std.debug.print("\n{s}: {s}\n  input: {f}\n", .{ if (ok) "passes, but listed" else "FAILS", name, std.json.fmt(input, .{}) });
                        std.debug.print("  expected: {f}\n  got:      {f}\n", .{ std.json.fmt(expected, .{}), std.json.fmt(got, .{}) });
                    }
                }
            }
        }
    }
    std.debug.print("\nhtml5lib-tests' tokenizer: {d} of {d} cases pass\n", .{ passed, cases });
    for (known.items) |k| {
        if (!k.seen) std.debug.print("  listed, but no such case: {s}\n", .{k.name});
    }
    try testing.expectEqual(@as(usize, 0), unexpected);
}
