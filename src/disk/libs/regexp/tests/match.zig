// SPDX-License-Identifier: MIT
//! Host tests of regexp.library's matcher, every call made through its
//! jump table: a set of patterns matched against texts, the result and
//! every group held against what the engine the matcher follows answers,
//! taken from it on the host; then what is the library's own - a
//! character above U+FFFF as one character without `u`, bytes that
//! start no UTF-8 sequence, a start inside a character, Latin-1 text,
//! finding a group by its name, every match of a text in turn, a Ctrl-C
//! and running out of memory while backtracking. Nothing is left behind.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const regexp = sdk.regexp;
const compile_tests = @import("compile.zig");
const Rig = compile_tests.Rig;
const flagsOf = compile_tests.flagsOf;

const testing = std.testing;

const Case = struct {
    pattern: []const u8,
    flags: u32,
    text: []const u8,
    start: usize = 0,
    /// MatchRegExp's answer.
    result: i32,
    /// Each group's start and end, -1 for none; empty without a match.
    groups: []const i64 = &.{},
};

/// The case's pattern compiled and matched, the answer and the groups
/// held against the case's.
fn check(rig: *Rig, case: Case, match_flags: u32) !void {
    var report = regexp.Error{};
    const re = rig.compile(case.pattern, case.flags, &report) orelse {
        std.debug.print("{s}: error {d} at {d}\n", .{ case.pattern, report.code, report.offset });
        return error.NotCompiled;
    };
    defer rig.rb.FreeRegExp(re);
    var groups: [64]regexp.Capture = undefined;
    const result = rig.rb.MatchRegExp(re, case.text.ptr, case.text.len, case.start, &groups, match_flags);
    testing.expectEqual(case.result, result) catch |failure| {
        std.debug.print("/{s}/ on \"{s}\" from {d}: {d}\n", .{ case.pattern, case.text, case.start, result });
        return failure;
    };
    if (result != 1) return;
    const count = rig.rb.CountRegExpGroups(re);
    try testing.expectEqual(case.groups.len, 2 * @as(usize, count));
    for (0..count) |group| {
        const want_start = case.groups[2 * group];
        const want_end = case.groups[2 * group + 1];
        const got = groups[group];
        const same = if (want_start < 0)
            got.start == regexp.REGEXP_UNSET and got.end == regexp.REGEXP_UNSET
        else
            got.start == @as(usize, @intCast(want_start)) and got.end == @as(usize, @intCast(want_end));
        if (!same) {
            std.debug.print("/{s}/ on \"{s}\": group {d} is {d}..{d}, not {d}..{d}\n", .{ case.pattern, case.text, group, got.start, got.end, want_start, want_end });
            return error.WrongGroup;
        }
    }
}

test "matches as the engine the matcher follows does" {
    var rig = try Rig.init();
    for (golden) |case| try check(&rig, case, 0);
    try rig.deinit();
}

test "a character above U+FFFF is one character, a stray byte one too" {
    var rig = try Rig.init();
    const cases = [_]Case{
        .{ .pattern = "^.$", .flags = 0, .text = "\u{1F600}", .result = 1, .groups = &.{ 0, 4 } },
        .{ .pattern = "^..$", .flags = 0, .text = "\u{1F600}", .result = 0 },
        .{ .pattern = "[\u{1F600}x]+", .flags = 0, .text = "x\u{1F600}x", .result = 1, .groups = &.{ 0, 6 } },
        .{ .pattern = "\u{1F600}", .flags = flagsOf("i"), .text = "a\u{1F600}", .result = 1, .groups = &.{ 1, 5 } },
        .{ .pattern = ".", .flags = 0, .text = "a\xffb", .start = 1, .result = 1, .groups = &.{ 1, 2 } },
        .{ .pattern = "a.b", .flags = 0, .text = "a\xffb", .result = 1, .groups = &.{ 0, 3 } },
        .{ .pattern = "\\uDCFF", .flags = 0, .text = "a\xffb", .result = 1, .groups = &.{ 1, 2 } },
        .{ .pattern = "\\u{DCFF}", .flags = flagsOf("u"), .text = "a\xffb", .result = 1, .groups = &.{ 1, 2 } },
        .{ .pattern = "[^a]", .flags = 0, .text = "a\xff", .result = 1, .groups = &.{ 1, 2 } },
        .{ .pattern = "\\xff", .flags = 0, .text = "\xff", .result = 0 },
        // An incomplete sequence: its lead byte alone, then what follows.
        .{ .pattern = "^.b", .flags = 0, .text = "\xc3b", .result = 1, .groups = &.{ 0, 2 } },
        .{ .pattern = "^...$", .flags = 0, .text = "\xe2\x82x", .result = 1, .groups = &.{ 0, 3 } },
        // Read back the same way: a stray byte after a whole character.
        .{ .pattern = "(?<=\u{e9}\\uDCA9)x", .flags = 0, .text = "\xc3\xa9\xa9x", .result = 1, .groups = &.{ 3, 4 } },
        .{ .pattern = "(?<=^\\uDCC3)b", .flags = 0, .text = "\xc3b", .result = 1, .groups = &.{ 1, 2 } },
        .{ .pattern = "(.)\\1", .flags = 0, .text = "\xff\xff", .result = 1, .groups = &.{ 0, 2, 0, 1 } },
        .{ .pattern = "(?<=(.)\\1)$", .flags = 0, .text = "\u{1F600}\u{1F600}", .result = 1, .groups = &.{ 8, 8, 4, 8 } },
    };
    for (cases) |case| try check(&rig, case, 0);
    try rig.deinit();
}

test "a start inside a character goes on to the next, one past the end matches nothing" {
    var rig = try Rig.init();
    const cases = [_]Case{
        .{ .pattern = "", .flags = 0, .text = "\u{1F600}", .start = 1, .result = 1, .groups = &.{ 4, 4 } },
        .{ .pattern = "x?", .flags = 0, .text = "\u{e9}", .start = 1, .result = 1, .groups = &.{ 2, 2 } },
        .{ .pattern = ".", .flags = 0, .text = "a\u{e9}", .start = 2, .result = 0 },
        .{ .pattern = "", .flags = 0, .text = "ab", .start = 2, .result = 1, .groups = &.{ 2, 2 } },
        .{ .pattern = "", .flags = 0, .text = "ab", .start = 3, .result = 0 },
        // Not inside one: a continuation byte after a stray byte.
        .{ .pattern = ".", .flags = 0, .text = "\xff\xa9", .start = 1, .result = 1, .groups = &.{ 1, 2 } },
    };
    for (cases) |case| try check(&rig, case, 0);
    try rig.deinit();
}

test "Latin-1 text, a byte a character" {
    var rig = try Rig.init();
    const cases = [_]Case{
        .{ .pattern = "\u{e9}", .flags = 0, .text = "\xe9", .result = 1, .groups = &.{ 0, 1 } },
        .{ .pattern = "\u{e9}", .flags = flagsOf("i"), .text = "x\xc9", .result = 1, .groups = &.{ 1, 2 } },
        .{ .pattern = "^.$", .flags = 0, .text = "\xe9", .result = 1, .groups = &.{ 0, 1 } },
        .{ .pattern = "(?<=\u{e9})x", .flags = 0, .text = "\xe9x", .result = 1, .groups = &.{ 1, 2 } },
        .{ .pattern = "\\w", .flags = 0, .text = "\xe9", .result = 0 },
        .{ .pattern = "\\xff", .flags = 0, .text = "\xff", .result = 1, .groups = &.{ 0, 1 } },
        .{ .pattern = "^...$", .flags = 0, .text = "\xc3\xa9x", .result = 1, .groups = &.{ 0, 3 } },
    };
    for (cases) |case| try check(&rig, case, regexp.REGEXPMF_LATIN1);
    try rig.deinit();
}

test "a group found by its name, the one that took part" {
    var rig = try Rig.init();
    {
        const pattern = "(?<y>a)|(?<y>b)|(?<z>c)";
        const re = rig.compile(pattern, 0, null) orelse return error.NotCompiled;
        defer rig.rb.FreeRegExp(re);
        try testing.expectEqual(@as(i32, 1), rig.rb.FindRegExpGroup(re, "y", null));
        try testing.expectEqual(@as(i32, 3), rig.rb.FindRegExpGroup(re, "z", null));
        try testing.expectEqual(@as(i32, -1), rig.rb.FindRegExpGroup(re, "w", null));
        try testing.expectEqual(@as(i32, -1), rig.rb.FindRegExpGroup(re, "", null));
        var groups: [4]regexp.Capture = undefined;
        try testing.expectEqual(@as(i32, 1), rig.rb.MatchRegExp(re, "b", 1, 0, &groups, 0));
        try testing.expectEqual(@as(i32, 2), rig.rb.FindRegExpGroup(re, "y", &groups));
        try testing.expectEqual(@as(i32, 1), rig.rb.MatchRegExp(re, "c", 1, 0, &groups, 0));
        // None of them took part: the first.
        try testing.expectEqual(@as(i32, 1), rig.rb.FindRegExpGroup(re, "y", &groups));
        try testing.expectEqual(@as(i32, 3), rig.rb.FindRegExpGroup(re, "z", &groups));
        // Without names.
        const plain = rig.compile("(a)", 0, null) orelse return error.NotCompiled;
        defer rig.rb.FreeRegExp(plain);
        try testing.expectEqual(@as(i32, -1), rig.rb.FindRegExpGroup(plain, "a", null));
    }
    try rig.deinit();
}

test "every match of a text in turn, and only whether" {
    var rig = try Rig.init();
    {
        const Want = struct { pattern: []const u8, text: []const u8, places: []const [2]usize };
        const wants = [_]Want{
            .{ .pattern = "\\d+", .text = "a1b22c333", .places = &.{ .{ 1, 2 }, .{ 3, 5 }, .{ 6, 9 } } },
            .{ .pattern = "x*", .text = "ab", .places = &.{ .{ 0, 0 }, .{ 1, 1 }, .{ 2, 2 } } },
            .{ .pattern = "", .text = "\u{e9}\u{1F600}", .places = &.{ .{ 0, 0 }, .{ 2, 2 }, .{ 6, 6 } } },
        };
        for (wants) |want| {
            const re = rig.compile(want.pattern, 0, null) orelse return error.NotCompiled;
            defer rig.rb.FreeRegExp(re);
            var groups: [1]regexp.Capture = undefined;
            var start: usize = 0;
            var found: usize = 0;
            while (start <= want.text.len and rig.rb.MatchRegExp(re, want.text.ptr, want.text.len, start, &groups, 0) == 1) : (found += 1) {
                try testing.expect(found < want.places.len);
                try testing.expectEqual(want.places[found][0], groups[0].start);
                try testing.expectEqual(want.places[found][1], groups[0].end);
                start = if (groups[0].end > groups[0].start) groups[0].end else groups[0].end + 1;
            }
            try testing.expectEqual(want.places.len, found);
        }
        const re = rig.compile("b+", 0, null) orelse return error.NotCompiled;
        defer rig.rb.FreeRegExp(re);
        try testing.expectEqual(@as(i32, 1), rig.rb.MatchRegExp(re, "abb", 3, 0, null, 0));
        try testing.expectEqual(@as(i32, 0), rig.rb.MatchRegExp(re, "aaa", 3, 0, null, 0));
    }
    try rig.deinit();
}

test "a Ctrl-C stops a match that would take ages, and stays set" {
    var rig = try Rig.init();
    {
        const sys = rig.sys;
        const re = rig.compile("(a*)*b", 0, null) orelse return error.NotCompiled;
        defer rig.rb.FreeRegExp(re);
        const text = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
        _ = sys.SetSignal(exec.SIGBREAKF_CTRL_C, exec.SIGBREAKF_CTRL_C);
        defer _ = sys.SetSignal(0, exec.SIGBREAKF_CTRL_C);
        try testing.expectEqual(-regexp.REGEXPERR_BREAK, rig.rb.MatchRegExp(re, text, text.len, 0, null, 0));
        try testing.expect(sys.SetSignal(0, 0) & exec.SIGBREAKF_CTRL_C != 0);
    }
    try rig.deinit();
}

test "running out of memory while backtracking fails cleanly" {
    var rig = try Rig.init();
    {
        const sys = rig.sys;
        const re = rig.compile("(?:a|b)*c", 0, null) orelse return error.NotCompiled;
        defer rig.rb.FreeRegExp(re);
        const text = "ab" ** 200 ++ "c";
        var groups: [1]regexp.Capture = undefined;
        {
            const largest = sys.AvailMem(exec.MEMF_LARGEST);
            const filler = sys.AllocVec(largest - 512, exec.MEMF_ANY);
            defer sys.FreeVec(filler);
            try testing.expectEqual(-regexp.REGEXPERR_NOMEM, rig.rb.MatchRegExp(re, text, text.len, 0, &groups, 0));
        }
        try testing.expectEqual(@as(i32, 1), rig.rb.MatchRegExp(re, text, text.len, 0, &groups, 0));
        try testing.expectEqual(@as(usize, text.len), groups[0].end);
    }
    try rig.deinit();
}

/// Patterns, texts and what the engine the matcher follows answers for
/// them, taken from it on the host: the answer, then each group's first
/// byte and the byte after its last.
const golden = [_]Case{
    .{ .pattern = "a", .flags = flagsOf(""), .text = "bab", .start = 0, .result = 1, .groups = &.{ 1, 2 } },
    .{ .pattern = "a", .flags = flagsOf(""), .text = "bab", .start = 2, .result = 0, .groups = &.{} },
    .{ .pattern = "abc", .flags = flagsOf(""), .text = "xxabcxx", .start = 0, .result = 1, .groups = &.{ 2, 5 } },
    .{ .pattern = "a|ab", .flags = flagsOf(""), .text = "abc", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "(a|ab)(c|bcd)(d*)", .flags = flagsOf(""), .text = "abcd", .start = 0, .result = 1, .groups = &.{ 0, 4, 0, 1, 1, 4, 4, 4 } },
    .{ .pattern = "a*", .flags = flagsOf(""), .text = "aaa", .start = 0, .result = 1, .groups = &.{ 0, 3 } },
    .{ .pattern = "a*?", .flags = flagsOf(""), .text = "aaa", .start = 0, .result = 1, .groups = &.{ 0, 0 } },
    .{ .pattern = "a+?b", .flags = flagsOf(""), .text = "aaab", .start = 0, .result = 1, .groups = &.{ 0, 4 } },
    .{ .pattern = "a{2,3}", .flags = flagsOf(""), .text = "aaaa", .start = 0, .result = 1, .groups = &.{ 0, 3 } },
    .{ .pattern = "a{2,3}?", .flags = flagsOf(""), .text = "aaaa", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "(a{2}){2}", .flags = flagsOf(""), .text = "aaaaa", .start = 0, .result = 1, .groups = &.{ 0, 4, 2, 4 } },
    .{ .pattern = "x*", .flags = flagsOf(""), .text = "", .start = 0, .result = 1, .groups = &.{ 0, 0 } },
    .{ .pattern = "b", .flags = flagsOf(""), .text = "aab", .start = 1, .result = 1, .groups = &.{ 2, 3 } },
    .{ .pattern = "^abc$", .flags = flagsOf(""), .text = "abc", .start = 0, .result = 1, .groups = &.{ 0, 3 } },
    .{ .pattern = "^b", .flags = flagsOf("m"), .text = "a\nb", .start = 0, .result = 1, .groups = &.{ 2, 3 } },
    .{ .pattern = "b$", .flags = flagsOf("m"), .text = "b\na", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "^b", .flags = flagsOf(""), .text = "a\nb", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "^b", .flags = flagsOf("m"), .text = "a\nb", .start = 2, .result = 1, .groups = &.{ 2, 3 } },
    .{ .pattern = "^b", .flags = flagsOf(""), .text = "ab", .start = 1, .result = 0, .groups = &.{} },
    .{ .pattern = ".", .flags = flagsOf(""), .text = "\n", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = ".", .flags = flagsOf("s"), .text = "\n", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = ".+", .flags = flagsOf(""), .text = "ab\ncd", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = ".", .flags = flagsOf(""), .text = "\u{2028}x", .start = 0, .result = 1, .groups = &.{ 3, 4 } },
    .{ .pattern = "\\d+", .flags = flagsOf(""), .text = "ab123c", .start = 0, .result = 1, .groups = &.{ 2, 5 } },
    .{ .pattern = "\\w+", .flags = flagsOf(""), .text = "  foo_bar1 ", .start = 0, .result = 1, .groups = &.{ 2, 10 } },
    .{ .pattern = "\\s+", .flags = flagsOf(""), .text = "a \x09\u{a0}\u{3000}\u{feff}b", .start = 0, .result = 1, .groups = &.{ 1, 11 } },
    .{ .pattern = "\\S+", .flags = flagsOf(""), .text = "  xy ", .start = 0, .result = 1, .groups = &.{ 2, 4 } },
    .{ .pattern = "[a-c]+", .flags = flagsOf(""), .text = "xxabcabd", .start = 0, .result = 1, .groups = &.{ 2, 7 } },
    .{ .pattern = "[^a-c]+", .flags = flagsOf(""), .text = "abcxyz", .start = 0, .result = 1, .groups = &.{ 3, 6 } },
    .{ .pattern = "[a-z]+", .flags = flagsOf("i"), .text = "123ABcd", .start = 0, .result = 1, .groups = &.{ 3, 7 } },
    .{ .pattern = "[\u{e0}-\u{ff}]+", .flags = flagsOf("i"), .text = "x\u{c0}\u{c9}\u{e9}", .start = 0, .result = 1, .groups = &.{ 1, 7 } },
    .{ .pattern = "\\bfoo\\b", .flags = flagsOf(""), .text = "a foo b", .start = 0, .result = 1, .groups = &.{ 2, 5 } },
    .{ .pattern = "\\Bo", .flags = flagsOf(""), .text = "foo", .start = 0, .result = 1, .groups = &.{ 1, 2 } },
    .{ .pattern = "\\b", .flags = flagsOf(""), .text = "ab", .start = 1, .result = 1, .groups = &.{ 2, 2 } },
    .{ .pattern = "\\B", .flags = flagsOf(""), .text = "a b", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "\\w", .flags = flagsOf("iu"), .text = "\u{17f}", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "x\\b", .flags = flagsOf("iu"), .text = "x\u{212a}", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "x\\b", .flags = flagsOf("i"), .text = "x\u{212a}", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "\\b\u{17f}", .flags = flagsOf("iu"), .text = "a\u{17f}", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "(a)\\1", .flags = flagsOf(""), .text = "aa", .start = 0, .result = 1, .groups = &.{ 0, 2, 0, 1 } },
    .{ .pattern = "(a)\\1", .flags = flagsOf("i"), .text = "aA", .start = 0, .result = 1, .groups = &.{ 0, 2, 0, 1 } },
    .{ .pattern = "(?<n>a)\\k<n>", .flags = flagsOf(""), .text = "xaa", .start = 0, .result = 1, .groups = &.{ 1, 3, 1, 2 } },
    .{ .pattern = "(a)|\\1b", .flags = flagsOf(""), .text = "b", .start = 0, .result = 1, .groups = &.{ 0, 1, -1, -1 } },
    .{ .pattern = "\\1(a)", .flags = flagsOf(""), .text = "a", .start = 0, .result = 1, .groups = &.{ 0, 1, 0, 1 } },
    .{ .pattern = "(\u{e4})\\1", .flags = flagsOf("i"), .text = "\u{c4}\u{e4}", .start = 0, .result = 1, .groups = &.{ 0, 4, 0, 2 } },
    .{ .pattern = "(k)\\1", .flags = flagsOf("iu"), .text = "k\u{212a}", .start = 0, .result = 1, .groups = &.{ 0, 4, 0, 1 } },
    .{ .pattern = "(k)\\1", .flags = flagsOf("i"), .text = "k\u{212a}", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "a(?=b)", .flags = flagsOf(""), .text = "acab", .start = 0, .result = 1, .groups = &.{ 2, 3 } },
    .{ .pattern = "a(?!b)", .flags = flagsOf(""), .text = "abac", .start = 0, .result = 1, .groups = &.{ 2, 3 } },
    .{ .pattern = "(?=(a+))a*b\\1", .flags = flagsOf(""), .text = "baaabac", .start = 0, .result = 1, .groups = &.{ 3, 6, 3, 4 } },
    .{ .pattern = "(?=(a+?))(\\1ab)", .flags = flagsOf(""), .text = "aaab", .start = 0, .result = 1, .groups = &.{ 1, 4, 1, 2, 1, 4 } },
    .{ .pattern = "(?!(a)b)\\w", .flags = flagsOf(""), .text = "abc", .start = 0, .result = 1, .groups = &.{ 1, 2, -1, -1 } },
    .{ .pattern = "(?=a)*a", .flags = flagsOf(""), .text = "a", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "(?<=\\$)\\d+", .flags = flagsOf(""), .text = "cost $42", .start = 0, .result = 1, .groups = &.{ 6, 8 } },
    .{ .pattern = "(?<!\\$)\\b\\d+", .flags = flagsOf(""), .text = "$42 17", .start = 0, .result = 1, .groups = &.{ 4, 6 } },
    .{ .pattern = "(?<=(\\d)(\\d))x", .flags = flagsOf(""), .text = "12x", .start = 0, .result = 1, .groups = &.{ 2, 3, 0, 1, 1, 2 } },
    .{ .pattern = "(?<=\\1(a))b", .flags = flagsOf(""), .text = "aab", .start = 0, .result = 1, .groups = &.{ 2, 3, 1, 2 } },
    .{ .pattern = "(?<=(a)\\1)b", .flags = flagsOf(""), .text = "aab", .start = 0, .result = 1, .groups = &.{ 2, 3, 1, 2 } },
    .{ .pattern = "(?<=\\1(a))b", .flags = flagsOf("i"), .text = "Aab", .start = 0, .result = 1, .groups = &.{ 2, 3, 1, 2 } },
    .{ .pattern = "(?<=a)b", .flags = flagsOf(""), .text = "ab", .start = 1, .result = 1, .groups = &.{ 1, 2 } },
    .{ .pattern = "(?<=\u{e4})b", .flags = flagsOf(""), .text = "\u{e4}b", .start = 0, .result = 1, .groups = &.{ 2, 3 } },
    .{ .pattern = "(?<=([ab]+)([bc]+))$", .flags = flagsOf(""), .text = "abbc", .start = 0, .result = 1, .groups = &.{ 4, 4, 0, 1, 1, 4 } },
    .{ .pattern = "(?<!abc)\\w\\w\\w", .flags = flagsOf(""), .text = "abcdef", .start = 0, .result = 1, .groups = &.{ 0, 3 } },
    .{ .pattern = "(?<=^|,)\\w+", .flags = flagsOf(""), .text = "ab,cd", .start = 1, .result = 1, .groups = &.{ 3, 5 } },
    .{ .pattern = "(a*)*b", .flags = flagsOf(""), .text = "aab", .start = 0, .result = 1, .groups = &.{ 0, 3, 0, 2 } },
    .{ .pattern = "(?:a?)*?b", .flags = flagsOf(""), .text = "ab", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "(a|)*b", .flags = flagsOf(""), .text = "aab", .start = 0, .result = 1, .groups = &.{ 0, 3, 1, 2 } },
    .{ .pattern = "(?:)*", .flags = flagsOf(""), .text = "x", .start = 0, .result = 1, .groups = &.{ 0, 0 } },
    .{ .pattern = "(a*)+", .flags = flagsOf(""), .text = "b", .start = 0, .result = 1, .groups = &.{ 0, 0, 0, 0 } },
    .{ .pattern = "(a*?)*", .flags = flagsOf(""), .text = "aa", .start = 0, .result = 1, .groups = &.{ 0, 2, 1, 2 } },
    .{ .pattern = "(?:a*)+?b", .flags = flagsOf(""), .text = "aab", .start = 0, .result = 1, .groups = &.{ 0, 3 } },
    .{ .pattern = "(a|b)*?c", .flags = flagsOf(""), .text = "abbc", .start = 0, .result = 1, .groups = &.{ 0, 4, 2, 3 } },
    .{ .pattern = "(?:(a)|b)*", .flags = flagsOf(""), .text = "ab", .start = 0, .result = 1, .groups = &.{ 0, 2, -1, -1 } },
    .{ .pattern = "(z)((a+)?(b+)?(c))*", .flags = flagsOf(""), .text = "zaacbbbcac", .start = 0, .result = 1, .groups = &.{ 0, 10, 0, 1, 8, 10, 8, 9, -1, -1, 9, 10 } },
    .{ .pattern = "(a)|b", .flags = flagsOf(""), .text = "b", .start = 0, .result = 1, .groups = &.{ 0, 1, -1, -1 } },
    .{ .pattern = "((a)|b)+", .flags = flagsOf(""), .text = "ab", .start = 0, .result = 1, .groups = &.{ 0, 2, 1, 2, -1, -1 } },
    .{ .pattern = "(?<y>a)|(?<y>b)", .flags = flagsOf(""), .text = "b", .start = 0, .result = 1, .groups = &.{ 0, 1, -1, -1, 0, 1 } },
    .{ .pattern = "(?:(?<y>a)|(?<y>b))\\k<y>", .flags = flagsOf(""), .text = "bb", .start = 0, .result = 1, .groups = &.{ 0, 2, -1, -1, 0, 1 } },
    .{ .pattern = "a", .flags = flagsOf("y"), .text = "ba", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "a", .flags = flagsOf("y"), .text = "ba", .start = 1, .result = 1, .groups = &.{ 1, 2 } },
    .{ .pattern = "\\d", .flags = flagsOf("y"), .text = "a1", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "(?:ab)*", .flags = flagsOf("y"), .text = "ababx", .start = 0, .result = 1, .groups = &.{ 0, 4 } },
    .{ .pattern = "\\u{1F600}", .flags = flagsOf("u"), .text = "x\u{1f600}", .start = 0, .result = 1, .groups = &.{ 1, 5 } },
    .{ .pattern = "[\u{1f600}-\u{1f602}]", .flags = flagsOf("u"), .text = "\u{1f601}", .start = 0, .result = 1, .groups = &.{ 0, 4 } },
    .{ .pattern = ".", .flags = flagsOf("u"), .text = "\u{1f600}", .start = 0, .result = 1, .groups = &.{ 0, 4 } },
    .{ .pattern = "^.$", .flags = flagsOf("u"), .text = "\u{1f600}", .start = 0, .result = 1, .groups = &.{ 0, 4 } },
    .{ .pattern = "\\p{Script=Greek}+", .flags = flagsOf("u"), .text = "abc \u{3b1}\u{3b2}\u{3b3}", .start = 0, .result = 1, .groups = &.{ 4, 10 } },
    .{ .pattern = "\\p{Lu}", .flags = flagsOf("u"), .text = "abc\u{c4}", .start = 0, .result = 1, .groups = &.{ 3, 5 } },
    .{ .pattern = "\u{e4}", .flags = flagsOf("i"), .text = "\u{c4}", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "\u{17f}", .flags = flagsOf("i"), .text = "s", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "\u{17f}", .flags = flagsOf("iu"), .text = "s", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "\u{212a}", .flags = flagsOf("iu"), .text = "k", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "[a-z]", .flags = flagsOf("iu"), .text = "\u{212a}", .start = 0, .result = 1, .groups = &.{ 0, 3 } },
    .{ .pattern = "\u{212a}", .flags = flagsOf("i"), .text = "k", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "[^a]", .flags = flagsOf("i"), .text = "A", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "[^a]", .flags = flagsOf("iu"), .text = "A", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "\\W", .flags = flagsOf("iu"), .text = "\u{17f}", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "[\\W]", .flags = flagsOf("iu"), .text = "\u{17f}", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "[\\p{L}--[a-z]]+", .flags = flagsOf("v"), .text = "abc\u{c4}\u{d6}x", .start = 0, .result = 1, .groups = &.{ 3, 7 } },
    .{ .pattern = "[\\q{abc|d}]", .flags = flagsOf("v"), .text = "xabc", .start = 0, .result = 1, .groups = &.{ 1, 4 } },
    .{ .pattern = "[\\q{abc|ab}]c", .flags = flagsOf("v"), .text = "abc", .start = 0, .result = 1, .groups = &.{ 0, 3 } },
    .{ .pattern = "^\\p{RGI_Emoji_Modifier_Sequence}$", .flags = flagsOf("v"), .text = "\u{1f44d}\u{1f3fd}", .start = 0, .result = 1, .groups = &.{ 0, 8 } },
    .{ .pattern = "[\\p{L}&&\\p{Script=Latin}]+", .flags = flagsOf("v"), .text = "\u{3b1}abc", .start = 0, .result = 1, .groups = &.{ 2, 5 } },
    .{ .pattern = "[\\q{KK}]", .flags = flagsOf("iv"), .text = "kk", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "(?i:a)b", .flags = flagsOf(""), .text = "AB", .start = 0, .result = 0, .groups = &.{} },
    .{ .pattern = "(?i:a)b", .flags = flagsOf(""), .text = "Ab", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "(?-i:a)b", .flags = flagsOf("i"), .text = "aB", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "(?m:^b)", .flags = flagsOf(""), .text = "a\nb", .start = 0, .result = 1, .groups = &.{ 2, 3 } },
    .{ .pattern = "(?s:.)", .flags = flagsOf(""), .text = "\n", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "<(.+?)>", .flags = flagsOf(""), .text = "<a><b>", .start = 0, .result = 1, .groups = &.{ 0, 3, 1, 2 } },
    .{ .pattern = "(?:a|b)*c", .flags = flagsOf(""), .text = "ab" ** 100 ++ "c", .start = 0, .result = 1, .groups = &.{ 0, 201 } },
    .{ .pattern = "(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)(k)(l)(m)(n)(o)(p)(q)(r)(s)(t)", .flags = flagsOf(""), .text = "abcdefghijklmnopqrst", .start = 0, .result = 1, .groups = &.{ 0, 20, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 14, 14, 15, 15, 16, 16, 17, 17, 18, 18, 19, 19, 20 } },
    .{ .pattern = "(?:a{2}|b){3,}c", .flags = flagsOf(""), .text = "aabaabc", .start = 0, .result = 1, .groups = &.{ 0, 7 } },
    .{ .pattern = "a{0,3}b{2}?", .flags = flagsOf(""), .text = "aaabbb", .start = 0, .result = 1, .groups = &.{ 0, 5 } },
    .{ .pattern = "(?:ab){2,}?", .flags = flagsOf(""), .text = "ababab", .start = 0, .result = 1, .groups = &.{ 0, 4 } },
    .{ .pattern = "[\\d-z]+", .flags = flagsOf(""), .text = "1-z", .start = 0, .result = 1, .groups = &.{ 0, 3 } },
    .{ .pattern = "\\cJ", .flags = flagsOf(""), .text = "\n", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "[\\b]", .flags = flagsOf(""), .text = "\x08", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "\\0", .flags = flagsOf(""), .text = "\x00", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "\\x41\\u0042", .flags = flagsOf(""), .text = "AB", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "\\u{61}", .flags = flagsOf(""), .text = "uuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuuu", .start = 0, .result = 1, .groups = &.{ 0, 61 } },
    .{ .pattern = "a{", .flags = flagsOf(""), .text = "a{", .start = 0, .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "]", .flags = flagsOf(""), .text = "]", .start = 0, .result = 1, .groups = &.{ 0, 1 } },
};
