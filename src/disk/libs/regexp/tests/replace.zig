// SPDX-License-Identifier: MIT
//! Host tests of regexp.library's replacing, every call made through its
//! jump table: a match's `$` forms written out, cut to the room given;
//! texts with their first match and every match replaced - empty
//! matches, sticky patterns, UTF-8 and Latin-1, a Ctrl-C and too little
//! memory -; and texts escaped into patterns that match them alone, as
//! ECMAScript's `RegExp.escape` escapes them. Nothing is left behind.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const compile_tests = @import("compile.zig");
const Rig = compile_tests.Rig;
const flagsOf = compile_tests.flagsOf;

const testing = std.testing;

/// `template` written out for the first match of `pattern` in `text`.
fn substitute(rig: *Rig, pattern: []const u8, text: []const u8, template: [*:0]const u8, into: []u8) ![]const u8 {
    const re = rig.compile(pattern, 0, null) orelse return error.NotCompiled;
    defer rig.rb.FreeRegExp(re);
    var groups: [16]regexp.Capture = undefined;
    if (rig.rb.CountRegExpGroups(re) > groups.len) return error.TooManyGroups;
    if (rig.rb.MatchRegExp(re, text.ptr, text.len, 0, &groups, 0) != 1) return error.NoMatch;
    const len = rig.rb.SubstituteRegExp(re, text.ptr, text.len, &groups, template, into.ptr, into.len);
    try testing.expectEqual(len, rig.rb.SubstituteRegExp(re, text.ptr, text.len, &groups, template, null, 0));
    try testing.expect(len < into.len);
    return into[0..len];
}

test "a match's $ forms written out" {
    var rig = try Rig.init();
    {
        const Case = struct { pattern: []const u8, text: []const u8, template: [*:0]const u8, want: []const u8 };
        const cases = [_]Case{
            .{ .pattern = "b(c)", .text = "abcd", .template = "[$$|$&|$`|$'|$1]", .want = "[$|bc|a|d|c]" },
            .{ .pattern = "(a)(b)?", .text = "ac", .template = "<$1$2>", .want = "<a>" },
            .{ .pattern = "(a)", .text = "a", .template = "$0 $00 $01 $10 $2 $9", .want = "$0 $00 a a0 $2 $9" },
            .{ .pattern = "(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)(k)", .text = "abcdefghijk", .template = "$11-$10-$1", .want = "k-j-a" },
            .{ .pattern = "(?<year>\\d{4})-(?<m>\\d\\d)", .text = "2026-12", .template = "$<m>/$<year>", .want = "12/2026" },
            .{ .pattern = "(?<a>x)|(?<a>y)", .text = "y", .template = "[$<a>]", .want = "[y]" },
            .{ .pattern = "(?<a>x)|(?<b>y)", .text = "y", .template = "[$<a>][$<nope>]", .want = "[][]" },
            .{ .pattern = "(?<a>x)", .text = "x", .template = "$<a", .want = "$<a" },
            .{ .pattern = "(x)", .text = "x", .template = "$<1>", .want = "$<1>" },
            .{ .pattern = "x", .text = "x", .template = "$z $", .want = "$z $" },
            .{ .pattern = "\u{e9}", .text = "c\u{e9}t\u{e9}", .template = "\u{1F600}$'", .want = "\u{1F600}t\u{e9}" },
        };
        for (cases) |case| {
            var room: [64]u8 = undefined;
            const got = try substitute(&rig, case.pattern, case.text, case.template, &room);
            testing.expectEqualStrings(case.want, got) catch |failure| {
                std.debug.print("/{s}/ with \"{s}\"\n", .{ case.pattern, case.template });
                return failure;
            };
            try testing.expectEqual(@as(u8, 0), room[got.len]);
        }
        // Cut to the room, before a character, the whole length answered.
        const re = rig.compile("x", 0, null) orelse return error.NotCompiled;
        defer rig.rb.FreeRegExp(re);
        var groups: [1]regexp.Capture = undefined;
        try testing.expectEqual(@as(i32, 1), rig.rb.MatchRegExp(re, "x", 1, 0, &groups, 0));
        var room: [6]u8 = undefined;
        try testing.expectEqual(@as(usize, 8), rig.rb.SubstituteRegExp(re, "x", 1, &groups, "ab\u{1F600}cd", &room, 4));
        try testing.expectEqualStrings("ab", std.mem.sliceTo(&room, 0));
        try testing.expectEqual(@as(usize, 8), rig.rb.SubstituteRegExp(re, "x", 1, &groups, "ab\u{1F600}cd", &room, room.len));
        try testing.expectEqualStrings("ab", std.mem.sliceTo(&room, 0));
        try testing.expectEqual(@as(usize, 3), rig.rb.SubstituteRegExp(re, "x", 1, &groups, "a$&b", &room, 0));
    }
    try rig.deinit();
}

/// `text` with `pattern`'s matches replaced by `template`, held against
/// `want`.
fn expectReplaced(rig: *Rig, pattern: []const u8, pattern_flags: u32, text: []const u8, template: [*:0]const u8, flags: u32, want: []const u8) !void {
    const re = rig.compile(pattern, pattern_flags, null) orelse return error.NotCompiled;
    defer rig.rb.FreeRegExp(re);
    var len: usize = 0;
    const result = rig.rb.ReplaceRegExp(re, text.ptr, text.len, template, flags, &len) orelse return error.NoResult;
    defer rig.sys.FreeVec(result);
    testing.expectEqualStrings(want, result[0..len]) catch |failure| {
        std.debug.print("/{s}/ on \"{s}\" by \"{s}\"\n", .{ pattern, text, template });
        return failure;
    };
    try testing.expectEqual(@as(u8, 0), result[len]);
}

test "the first match replaced, or every one" {
    var rig = try Rig.init();
    const all = regexp.REGEXPRF_ALL;
    try expectReplaced(&rig, "o", 0, "foo boo", "0", 0, "f0o boo");
    try expectReplaced(&rig, "o", 0, "foo boo", "0", all, "f00 b00");
    try expectReplaced(&rig, "z", 0, "foo", "0", all, "foo");
    try expectReplaced(&rig, "x", 0, "", "y", all, "");
    try expectReplaced(&rig, "x*", 0, "abc", "-", all, "-a-b-c-");
    try expectReplaced(&rig, "", 0, "\u{e9}\u{1F600}", "-", all, "-\u{e9}-\u{1F600}-");
    try expectReplaced(&rig, "a", flagsOf("y"), "aaba", "x", all, "xxba");
    try expectReplaced(&rig, "a", flagsOf("y"), "baa", "x", all, "baa");
    try expectReplaced(&rig, "(\\w+)\\s(\\w+)", 0, "John Smith", "$2, $1", 0, "Smith, John");
    try expectReplaced(&rig, "\\s+", 0, "a  b\t\tc\u{3000}d", " ", all, "a b c d");
    try expectReplaced(&rig, "(?<=\u{e9})t", 0, "\u{e9}t\u{e9}t", "T", all, "\u{e9}T\u{e9}T");
    try expectReplaced(&rig, "\\uDCFF", 0, "a\xffb", "?", all, "a?b");
    try expectReplaced(&rig, "\u{e9}", 0, "\xe9t\xe9", "e", all | regexp.REGEXPMF_LATIN1, "ete");
    try rig.deinit();
}

test "a Ctrl-C or too little memory gives no text, and nothing left behind" {
    var rig = try Rig.init();
    {
        const sys = rig.sys;
        const slow = rig.compile("(a*)*b", 0, null) orelse return error.NotCompiled;
        defer rig.rb.FreeRegExp(slow);
        const text = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
        {
            _ = sys.SetSignal(exec.SIGBREAKF_CTRL_C, exec.SIGBREAKF_CTRL_C);
            defer _ = sys.SetSignal(0, exec.SIGBREAKF_CTRL_C);
            try testing.expect(rig.rb.ReplaceRegExp(slow, text, text.len, "x", 0, null) == null);
            try testing.expect(sys.SetSignal(0, 0) & exec.SIGBREAKF_CTRL_C != 0);
        }
        // Too little memory at every point: a text, or none and nothing kept.
        const re = rig.compile("b", 0, null) orelse return error.NotCompiled;
        defer rig.rb.FreeRegExp(re);
        const long = "ab" ** 300;
        var left: usize = 0;
        var made = false;
        while (left < 8 * 1024 and !made) : (left += 32) {
            const largest = sys.AvailMem(exec.MEMF_LARGEST);
            const filler = if (largest > left + 64) sys.AllocVec(largest - left, exec.MEMF_ANY) else null;
            defer sys.FreeVec(filler);
            if (rig.rb.ReplaceRegExp(re, long, long.len, "[$&]", regexp.REGEXPRF_ALL, null)) |result| {
                try testing.expectEqualStrings("a[b]", std.mem.span(result)[0..4]);
                sys.FreeVec(result);
                made = true;
            }
        }
        try testing.expect(made);
    }
    try rig.deinit();
}

test "a text escaped into a pattern that matches it alone" {
    var rig = try Rig.init();
    {
        const Case = struct { text: []const u8, want: []const u8 };
        const cases = [_]Case{
            .{ .text = "foo", .want = "\\x66oo" },
            .{ .text = "The Quick Brown Fox", .want = "\\x54he\\x20Quick\\x20Brown\\x20Fox" },
            .{ .text = "(*.*)", .want = "\\(\\*\\.\\*\\)" },
            .{ .text = "1+1=2", .want = "\\x31\\+1\\x3d2" },
            .{ .text = "_", .want = "_" },
            .{ .text = "\u{201E}\u{e9}\u{1F600}", .want = "\u{201E}\u{e9}\u{1F600}" },
            .{ .text = ",-=<>#&!%:;@~'`\"", .want = "\\x2c\\x2d\\x3d\\x3c\\x3e\\x23\\x26\\x21\\x25\\x3a\\x3b\\x40\\x7e\\x27\\x60\\x22" },
            .{ .text = "\t\n\x0b\x0c\r", .want = "\\t\\n\\v\\f\\r" },
            .{ .text = "_\u{a0}\u{3000}\u{2028}\u{feff}", .want = "_\\xa0\\u3000\\u2028\\ufeff" },
            .{ .text = "_\xff\xc3", .want = "_\\udcff\\udcc3" },
            .{ .text = "", .want = "" },
        };
        for (cases) |case| {
            var room: [128]u8 = undefined;
            const len = rig.rb.EscapeRegExp(case.text.ptr, case.text.len, &room, room.len);
            try testing.expectEqual(len, rig.rb.EscapeRegExp(case.text.ptr, case.text.len, null, 0));
            testing.expectEqualStrings(case.want, room[0..len]) catch |failure| {
                std.debug.print("\"{s}\"\n", .{case.text});
                return failure;
            };
        }
        // Each pattern matches its text whole, with every set of flags.
        const text = "a.b*c(d)[e]{f}|g^h$i\\j/k-l,m=n<o>p#q&r!s%t:u;v@w~x'y`z\"\u{2028}\u{1F600}\u{212a}\xff 1";
        var room: [512]u8 = undefined;
        room[0] = '^';
        const len = rig.rb.EscapeRegExp(text, text.len, room[1..].ptr, room.len - 2);
        try testing.expect(len + 2 < room.len);
        room[1 + len] = '$';
        const pattern = room[0 .. len + 2];
        for ([_][]const u8{ "", "i", "u", "iu", "v", "iv", "imsy" }) |letters| {
            var flags: u32 = 0;
            for (letters) |letter| flags |= switch (letter) {
                'i' => regexp.REGEXPF_IGNORECASE,
                'm' => regexp.REGEXPF_MULTILINE,
                's' => regexp.REGEXPF_DOTALL,
                'u' => regexp.REGEXPF_UNICODE,
                'v' => regexp.REGEXPF_UNICODESETS,
                'y' => regexp.REGEXPF_STICKY,
                else => unreachable,
            };
            var report = regexp.Error{};
            const re = rig.compile(pattern, flags, &report) orelse {
                std.debug.print("/{s}/ {s}: error {d} at {d}\n", .{ pattern, letters, report.code, report.offset });
                return error.NotCompiled;
            };
            defer rig.rb.FreeRegExp(re);
            var groups: [1]regexp.Capture = undefined;
            try testing.expectEqual(@as(i32, 1), rig.rb.MatchRegExp(re, text, text.len, 0, &groups, 0));
            try testing.expectEqual(@as(usize, text.len), groups[0].end);
        }
        // After a back reference, its digits stay its own; inside a class
        // of v, a `-` stays a character.
        const Inside = struct { before: []const u8, word: []const u8, after: []const u8, flags: u32, text: []const u8 };
        const insides = [_]Inside{
            .{ .before = "(a)\\1", .word = "1", .after = "", .flags = 0, .text = "aa1" },
            .{ .before = "^[", .word = "a-c", .after = "]+$", .flags = flagsOf("v"), .text = "a-ca" },
        };
        for (insides) |inside| {
            var built: [64]u8 = undefined;
            @memcpy(built[0..inside.before.len], inside.before);
            const escaped = rig.rb.EscapeRegExp(inside.word.ptr, inside.word.len, built[inside.before.len..].ptr, built.len - inside.before.len);
            const at = inside.before.len + escaped;
            @memcpy(built[at..][0..inside.after.len], inside.after);
            const re = rig.compile(built[0 .. at + inside.after.len], inside.flags, null) orelse return error.NotCompiled;
            defer rig.rb.FreeRegExp(re);
            try testing.expectEqual(@as(i32, 1), rig.rb.MatchRegExp(re, inside.text.ptr, inside.text.len, 0, null, 0));
            try testing.expectEqual(@as(i32, 0), rig.rb.MatchRegExp(re, "b", 1, 0, null, 0));
        }
    }
    try rig.deinit();
}
