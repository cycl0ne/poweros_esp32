// SPDX-License-Identifier: MIT
//! Media queries (`media.zig`) against web-platform-tests'
//! css/mediaqueries (3-clause BSD), which `scripts/fetch-wpt.sh` fetches
//! into toolchain/wpt; skipped where it is not there.
//!
//! The tests are scripts, but what they check is mostly data: a call of
//! one of their helpers - `query_should_be_known("(hover: none)")`,
//! `test_parsing(" ( color   ", "(color)")` - with strings for
//! arguments. Those calls are read here without running anything, and
//! checked as each helper checks: what a query is written back as
//! (`matchMedia(q).media`, a rule's `mediaText`) and whether it is known
//! (`q, not all and q` matches). A call whose arguments the script works
//! out is counted and passed over, and so is a `should_apply` whose
//! answer depends on the window the test sizes: the query is matched in
//! each of those windows, and checked only where it matches the same in
//! all.

const std = @import("std");
const test_options = @import("test_options");
const memory_zig = @import("../memory.zig");
const media = @import("../media.zig");

const testing = std.testing;
const gpa = testing.allocator;
const memory = memory_zig.test_memory;

/// The helpers of css/mediaqueries: resources/matchmedia-utils.js's,
/// test_media_queries.html's own, match-media-parsing.html's
/// `test_parsing`, and at-custom-media-parsing.html's `test_valid` and
/// `test_invalid`.
const Helper = enum {
    query_should_be_known,
    query_should_be_unknown,
    query_should_be_parseable,
    query_should_not_be_parseable,
    query_should_be_css_parseable,
    query_should_not_be_css_parseable,
    query_should_be_js_parseable,
    query_should_not_be_js_parseable,
    expression_should_be_known,
    expression_should_be_unknown,
    should_apply,
    should_not_apply,
    test_parsing,
    test_valid,
    test_invalid,
};

const helper_count = @typeInfo(Helper).@"enum".fields.len;

const Call = struct {
    helper: Helper,
    /// The arguments: strings, null for one left out (`undefined`).
    args: []const ?[]const u8,
    file: []const u8,
};

/// A script's text read as JavaScript literals, as far as it is them.
const Reader = struct {
    text: []const u8,
    at: usize = 0,
    arena: std.mem.Allocator,

    fn space(r: *Reader) void {
        while (r.at < r.text.len) {
            const c = r.text[r.at];
            if (c == ' ' or c == '\n' or c == '\t' or c == '\r') {
                r.at += 1;
            } else if (std.mem.startsWith(u8, r.text[r.at..], "//")) {
                while (r.at < r.text.len and r.text[r.at] != '\n') r.at += 1;
            } else if (std.mem.startsWith(u8, r.text[r.at..], "/*")) {
                const end = std.mem.indexOfPos(u8, r.text, r.at + 2, "*/") orelse r.text.len;
                r.at = @min(end + 2, r.text.len);
            } else break;
        }
    }

    fn peek(r: *Reader) u8 {
        r.space();
        return if (r.at < r.text.len) r.text[r.at] else 0;
    }

    /// A string literal's value, its escapes decoded; null for a
    /// template with `${}` in it.
    fn string(r: *Reader, quote: u8) error{OutOfMemory}!?[]const u8 {
        r.at += 1;
        var out: std.ArrayList(u8) = .empty;
        while (r.at < r.text.len) {
            const c = r.text[r.at];
            r.at += 1;
            if (c == quote) return out.items;
            if (quote == '`' and c == '$' and r.at < r.text.len and r.text[r.at] == '{') return null;
            if (c != '\\') {
                try out.append(r.arena, c);
                continue;
            }
            if (r.at >= r.text.len) return null;
            const e = r.text[r.at];
            r.at += 1;
            switch (e) {
                'n' => try out.append(r.arena, '\n'),
                't' => try out.append(r.arena, '\t'),
                'r' => try out.append(r.arena, '\r'),
                'f' => try out.append(r.arena, 0x0C),
                '\n' => {},
                'u' => {
                    var code: u21 = 0;
                    if (r.at < r.text.len and r.text[r.at] == '{') {
                        const end = std.mem.indexOfScalarPos(u8, r.text, r.at, '}') orelse return null;
                        code = std.fmt.parseInt(u21, r.text[r.at + 1 .. end], 16) catch return null;
                        r.at = end + 1;
                    } else {
                        if (r.at + 4 > r.text.len) return null;
                        code = std.fmt.parseInt(u16, r.text[r.at..][0..4], 16) catch return null;
                        r.at += 4;
                    }
                    var buffer: [4]u8 = undefined;
                    const n = std.unicode.utf8Encode(code, &buffer) catch return null;
                    try out.appendSlice(r.arena, buffer[0..n]);
                },
                else => try out.append(r.arena, e),
            }
        }
        return null;
    }

    /// The arguments of a call, the cursor after its `(`; null when one
    /// is not a string (or `undefined`) as written.
    fn arguments(r: *Reader) error{OutOfMemory}!?[]const ?[]const u8 {
        var args: std.ArrayList(?[]const u8) = .empty;
        while (true) {
            const c = r.peek();
            if (c == ')') {
                r.at += 1;
                return args.items;
            }
            if (c == '"' or c == '\'' or c == '`') {
                const text = try r.string(c) orelse return null;
                // `'a' + b` is worked out by the script.
                if (r.peek() == '+') return null;
                try args.append(r.arena, text);
            } else if (std.mem.startsWith(u8, r.text[r.at..], "undefined")) {
                r.at += "undefined".len;
                try args.append(r.arena, null);
            } else return null;
            const next = r.peek();
            if (next == ',') {
                r.at += 1;
            } else if (next != ')') return null;
        }
    }
};

fn isNameChar(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_' or c == '$';
}

/// Where a name stands in a text as a word of its own.
fn findWord(text: []const u8, from: usize, word: []const u8) ?usize {
    var at = from;
    while (std.mem.indexOfPos(u8, text, at, word)) |found| {
        const before_ok = found == 0 or !(isNameChar(text[found - 1]) or text[found - 1] == '.');
        const end = found + word.len;
        const after_ok = end >= text.len or !isNameChar(text[end]);
        if (before_ok and after_ok) return found;
        at = found + 1;
    }
    return null;
}

/// Whether a place in a script is in a comment: after `//` on its line,
/// or after a `/*` not yet closed.
fn inComment(text: []const u8, at: usize) bool {
    const line_start = if (std.mem.lastIndexOfScalar(u8, text[0..at], '\n')) |nl| nl + 1 else 0;
    if (std.mem.indexOf(u8, text[line_start..at], "//") != null) return true;
    const open = std.mem.lastIndexOf(u8, text[0..at], "/*") orelse return false;
    const close = std.mem.lastIndexOf(u8, text[0..at], "*/") orelse return true;
    return open > close;
}

/// The calls of each helper with literals, and those worked out by the
/// script.
const Tally = struct {
    data: [helper_count]usize = @splat(0),
    script: [helper_count]usize = @splat(0),
};

fn readCalls(arena: std.mem.Allocator, file: []const u8, text: []const u8, calls: *std.ArrayList(Call), tally: *Tally) !void {
    var at: usize = 0;
    while (at < text.len) {
        // The next helper's name.
        var best: ?usize = null;
        var best_helper: Helper = .test_parsing;
        inline for (@typeInfo(Helper).@"enum".fields) |field| {
            if (findWord(text, at, field.name)) |found| {
                if (best == null or found < best.?) {
                    best = found;
                    best_helper = @field(Helper, field.name);
                }
            }
        }
        const found = best orelse break;
        at = found + @tagName(best_helper).len;
        if (inComment(text, found)) continue;
        var r = Reader{ .text = text, .at = at, .arena = arena };
        if (r.peek() != '(') continue;
        // Its definition.
        if (std.mem.endsWith(u8, std.mem.trimEnd(u8, text[0..found], " \t"), "function")) continue;
        r.at += 1;
        const h = @intFromEnum(best_helper);
        const args = try r.arguments() orelse {
            tally.script[h] += 1;
            continue;
        };
        // test_media_queries.html runs its queries through a template:
        // `${...}` in a string is worked out too.
        var templated = args.len == 0;
        for (args) |arg| if (arg) |s| {
            if (std.mem.indexOf(u8, s, "${") != null) templated = true;
        };
        if (templated) {
            tally.script[h] += 1;
            continue;
        }
        tally.data[h] += 1;
        try calls.append(arena, .{ .helper = best_helper, .args = args, .file = file });
    }
}

// --- checking ---------------------------------------------------------------------

const Outcome = enum { passed, failed, window };

const Check = struct {
    outcome: Outcome,
    got: []const u8 = "",
};

/// A query list written back, as `mediaText` has it.
fn written(arena: std.mem.Allocator, text: []const u8) ![]const u8 {
    var list = try media.parseText(memory, text);
    defer list.deinit(memory);
    var buffer: [8192]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    media.serialize(&writer, &list) catch return "(too long to write)";
    return arena.dupe(u8, writer.buffered());
}

fn matches(text: []const u8, env: media.Environment) !bool {
    var list = try media.parseText(memory, text);
    defer list.deinit(memory);
    return media.evaluate(&list, &env, memory);
}

/// `q, not all and q` matches when `q` is known, whether it matches or
/// not.
fn known(arena: std.mem.Allocator, query: []const u8) !bool {
    return matches(try std.fmt.allocPrint(arena, "{s}, not all and {s}", .{ query, query }), .{});
}

/// The windows test_media_queries.html sizes its frame to, and one on a
/// screen of another size and resolution.
const windows = [_]media.Environment{
    .{ .width = 117, .height = 76 },
    .{ .width = 0, .height = 76 },
    .{ .width = 0, .height = 0 },
    .{ .width = 117, .height = 0 },
    .{ .width = 236, .height = 160 },
    .{ .width = 236, .height = 320 },
    .{ .width = 100, .height = 0 },
    .{ .width = 800, .height = 600, .device_width = 1920, .device_height = 1080, .resolution = 2 },
};

fn passedIf(ok: bool, got: []const u8) Check {
    return .{ .outcome = if (ok) .passed else .failed, .got = got };
}

fn check(arena: std.mem.Allocator, call: Call) !Check {
    const q = (if (call.args.len > 0) call.args[0] else null) orelse return .{ .outcome = .failed, .got = "no query" };
    switch (call.helper) {
        .query_should_be_known, .query_should_be_unknown => {
            const w = try written(arena, q);
            if (!std.mem.eql(u8, w, q) or std.mem.eql(u8, w, "not all")) return .{ .outcome = .failed, .got = w };
            const is_known = try known(arena, q);
            return passedIf(is_known == (call.helper == .query_should_be_known), if (is_known) "known" else "unknown");
        },
        .query_should_be_parseable, .query_should_not_be_parseable => {
            const w = try written(arena, try std.fmt.allocPrint(arena, "screen, {s}", .{q}));
            const parseable = !std.mem.eql(u8, w, "screen, not all");
            return passedIf(parseable == (call.helper == .query_should_be_parseable), w);
        },
        .query_should_be_css_parseable, .query_should_not_be_css_parseable => {
            const w = try written(arena, q);
            return passedIf(!std.mem.eql(u8, w, "not all") == (call.helper == .query_should_be_css_parseable), w);
        },
        .query_should_be_js_parseable, .query_should_not_be_js_parseable => {
            const w = try written(arena, q);
            return passedIf(std.mem.eql(u8, w, q) == (call.helper == .query_should_be_js_parseable), w);
        },
        .expression_should_be_known, .expression_should_be_unknown => {
            const is_known = try matches(try std.fmt.allocPrint(arena, "({s}), not all and ({s})", .{ q, q }), .{});
            if (call.helper == .expression_should_be_unknown) {
                const w = try written(arena, try std.fmt.allocPrint(arena, "screen, ({s})", .{q}));
                if (std.mem.eql(u8, w, "screen, not all")) return .{ .outcome = .failed, .got = w };
            }
            return passedIf(is_known == (call.helper == .expression_should_be_known), if (is_known) "known" else "unknown");
        },
        .should_apply, .should_not_apply => {
            const first = try matches(q, windows[0]);
            for (windows[1..]) |window| {
                if (try matches(q, window) != first) return .{ .outcome = .window };
            }
            return passedIf(first == (call.helper == .should_apply), if (first) "applies" else "does not apply");
        },
        .test_parsing => {
            const expected = (if (call.args.len > 1) call.args[1] else null) orelse q;
            const w = try written(arena, q);
            return passedIf(std.mem.eql(u8, w, expected), w);
        },
        // `@custom-media` is not read: no browser has it.
        .test_valid => return .{ .outcome = .failed, .got = "@custom-media not read" },
        .test_invalid => return .{ .outcome = .passed },
    }
}

test "web-platform-tests: media queries" {
    if (test_options.wpt_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;

    // The scripts, in a fixed order.
    const root = "css/mediaqueries";
    var files: std.ArrayList([]const u8) = .empty;
    {
        const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ test_options.wpt_dir, root });
        var dir = std.Io.Dir.cwd().openDir(io, path, .{ .iterate = true }) catch |err| switch (err) {
            error.FileNotFound => return error.SkipZigTest,
            else => return err,
        };
        defer dir.close(io);
        var walker = try dir.walk(gpa);
        defer walker.deinit();
        while (try walker.next(io)) |entry| {
            if (entry.kind != .file) continue;
            const name = entry.basename;
            if (!(std.mem.endsWith(u8, name, ".html") or std.mem.endsWith(u8, name, ".htm") or
                std.mem.endsWith(u8, name, ".svg") or std.mem.endsWith(u8, name, ".xht"))) continue;
            try files.append(arena, try std.fmt.allocPrint(arena, "{s}/{s}", .{ root, entry.path }));
        }
    }
    std.mem.sort([]const u8, files.items, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.less);

    var calls: std.ArrayList(Call) = .empty;
    var tally = Tally{};
    for (files.items) |file| {
        const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ test_options.wpt_dir, file });
        const text = try std.Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(4 << 20));
        try readCalls(arena, file, text, &calls, &tally);
    }

    // Each call checked; the outcomes counted by helper.
    var counts: [helper_count][@typeInfo(Outcome).@"enum".fields.len]usize = @splat(@splat(0));
    var report: std.ArrayList(u8) = .empty;
    var unexpected: std.ArrayList(u8) = .empty;
    const known_list = try readKnown(arena);
    var known_failures: usize = 0;
    for (calls.items) |call| {
        const result = try check(arena, call);
        counts[@intFromEnum(call.helper)][@intFromEnum(result.outcome)] += 1;
        if (result.outcome == .passed) continue;
        var line: std.ArrayList(u8) = .empty;
        try line.print(arena, "{s} {s}(", .{ @tagName(result.outcome), @tagName(call.helper) });
        for (call.args, 0..) |arg, i| {
            if (i > 0) try line.appendSlice(arena, ", ");
            if (arg) |s| try line.print(arena, "\"{s}\"", .{s}) else try line.appendSlice(arena, "undefined");
        }
        try line.print(arena, ") -> {s}   [{s}]\n", .{ result.got, call.file });
        try report.appendSlice(arena, line.items);
        if (result.outcome != .failed) continue;
        if (knownFailure(known_list, call.file, line.items)) {
            known_failures += 1;
        } else try unexpected.appendSlice(arena, line.items);
    }

    std.debug.print("\nweb-platform-tests, media queries ({s}/{s}):\n", .{ test_options.wpt_dir, root });
    std.debug.print("  {s:<34} {s:>6} {s:>6} {s:>7} {s:>7} {s:>7}\n", .{ "helper", "data", "script", "passed", "failed", "window" });
    inline for (@typeInfo(Helper).@"enum".fields, 0..) |field, h| {
        const c = counts[h];
        if (tally.data[h] + tally.script[h] > 0) {
            std.debug.print("  {s:<34} {d:>6} {d:>6} {d:>7} {d:>7} {d:>7}\n", .{
                field.name,
                tally.data[h],
                tally.script[h],
                c[@intFromEnum(Outcome.passed)],
                c[@intFromEnum(Outcome.failed)],
                c[@intFromEnum(Outcome.window)],
            });
        }
    }
    // The report beside the one tests/wpt.zig writes.
    if (test_options.wpt_report.len > 0) {
        const dir = std.fs.path.dirname(test_options.wpt_report) orelse ".";
        const path = try std.fmt.allocPrint(arena, "{s}/wpt-media-report.txt", .{dir});
        try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = report.items });
        std.debug.print("  failures and checks left to the window written to {s}\n", .{path});
    }
    std.debug.print("  {d} failures known (tests/wpt-media-known-failures.txt)\n", .{known_failures});
    for (known_list) |entry| if (!entry.used) {
        std.debug.print("  passed now, to be taken off the list: {s} {s}\n", .{ entry.file, entry.pattern });
    };
    if (unexpected.items.len > 0) {
        std.debug.print("  failures not on the list:\n{s}", .{unexpected.items});
        return error.TestUnexpectedResult;
    }
}

/// An entry of `wpt-media-known-failures.txt`.
const Known = struct {
    file: []const u8,
    pattern: []const u8,
    reason: []const u8,
    used: bool = false,
};

fn readKnown(arena: std.mem.Allocator) ![]Known {
    var list: std.ArrayList(Known) = .empty;
    var lines = std.mem.splitScalar(u8, @embedFile("wpt-media-known-failures.txt"), '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r ");
        if (line.len == 0 or line[0] == '#') continue;
        var fields = std.mem.splitScalar(u8, line, '\t');
        const file = fields.next() orelse continue;
        const pattern = fields.next() orelse continue;
        try list.append(arena, .{ .file = file, .pattern = pattern, .reason = fields.rest() });
    }
    return list.items;
}

/// Whether a failing call is one the list knows; the entry marked used.
fn knownFailure(list: []Known, file: []const u8, line: []const u8) bool {
    for (list) |*entry| {
        if (!std.mem.eql(u8, entry.file, file)) continue;
        if (std.mem.eql(u8, entry.pattern, "*") or std.mem.indexOf(u8, line, entry.pattern) != null) {
            entry.used = true;
            return true;
        }
    }
    return false;
}
