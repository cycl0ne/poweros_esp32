// SPDX-License-Identifier: MIT
//! Host tests of libc.library's `string/` calls, through the jump table.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const Rig = @import("rig.zig").Rig;

const testing = std.testing;

/// The address a call answered, as a number, 0 for null: to compare it
/// with a place in the text it was handed.
fn addressOf(pointer: anytype) usize {
    return if (pointer) |p| @intFromPtr(p) else 0;
}

fn sign(order: c_int) c_int {
    return if (order < 0) -1 else if (order > 0) 1 else 0;
}

test "libc: strlen and strnlen count bytes up to the NUL, strnlen no further than it is told" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try testing.expectEqual(@as(usize, 0), lb.strlen(""));
    try testing.expectEqual(@as(usize, 3), lb.strlen("abc"));
    try testing.expectEqual(@as(usize, 3), lb.strlen("abc\x00def"));
    try testing.expectEqual(@as(usize, 7), lb.strlen("gr\xc3\xb6\xc3\x9fe")); // bytes, not characters
    var long: [1000:0]u8 = @splat('x');
    try testing.expectEqual(@as(usize, 1000), lb.strlen(&long));

    try testing.expectEqual(@as(usize, 0), lb.strnlen("", 10));
    try testing.expectEqual(@as(usize, 3), lb.strnlen("abc", 10));
    try testing.expectEqual(@as(usize, 3), lb.strnlen("abc", 3));
    try testing.expectEqual(@as(usize, 2), lb.strnlen("abc", 2));
    try testing.expectEqual(@as(usize, 0), lb.strnlen("abc", 0));
    const no_nul = [4]u8{ 'a', 'b', 'c', 'd' };
    try testing.expectEqual(@as(usize, 4), lb.strnlen(&no_nul, 4));
    try rig.deinit();
}

test "libc: memcmp, strcmp and strncmp compare unsigned bytes and stop where each has to" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;

    try testing.expectEqual(@as(c_int, 0), lb.memcmp("abc", "abc", 3));
    try testing.expectEqual(@as(c_int, -1), lb.memcmp("abc", "abd", 3));
    try testing.expectEqual(@as(c_int, 1), lb.memcmp("abd", "abc", 3));
    try testing.expectEqual(@as(c_int, 0), lb.memcmp("abc", "abd", 2));
    try testing.expectEqual(@as(c_int, 0), lb.memcmp("abc", "xyz", 0));
    try testing.expectEqual(@as(c_int, 0), lb.memcmp(null, null, 0));
    // 0x80 stands above 0x7F: the bytes are not signed.
    try testing.expectEqual(@as(c_int, 1), lb.memcmp("\x80", "\x7f", 1));
    try testing.expectEqual(@as(c_int, -255), lb.memcmp("\x00", "\xff", 1));
    // A NUL ends nothing.
    try testing.expectEqual(@as(c_int, -1), lb.memcmp("a\x00b", "a\x00c", 3));

    try testing.expectEqual(@as(c_int, 0), lb.strcmp("", ""));
    try testing.expectEqual(@as(c_int, 0), lb.strcmp("abc", "abc"));
    try testing.expectEqual(@as(c_int, -1), lb.strcmp("abc", "abd"));
    try testing.expectEqual(@as(c_int, 2), lb.strcmp("abe", "abc"));
    // The shorter string is the lower: its NUL against a byte.
    try testing.expectEqual(@as(c_int, -'c'), lb.strcmp("ab", "abc"));
    try testing.expectEqual(@as(c_int, 'c'), lb.strcmp("abc", "ab"));
    try testing.expectEqual(@as(c_int, -'a'), lb.strcmp("", "a"));
    try testing.expect(lb.strcmp("\xff", "a") > 0);
    try testing.expect(lb.strcmp("a", "\xc3\xa4") < 0);
    try testing.expect(lb.strcmp("Z", "a") < 0);
    // What stands behind the NUL is not looked at.
    try testing.expectEqual(@as(c_int, 0), lb.strcmp("ab\x00x", "ab\x00y"));

    try testing.expectEqual(@as(c_int, 0), lb.strncmp("abcd", "abxy", 2));
    try testing.expectEqual(@as(c_int, 'c' - 'x'), lb.strncmp("abcd", "abxy", 3));
    try testing.expectEqual(@as(c_int, 0), lb.strncmp("abc", "xyz", 0));
    try testing.expectEqual(@as(c_int, 0), lb.strncmp("abc", "abc", 100));
    try testing.expectEqual(@as(c_int, 0), lb.strncmp("ab\x00x", "ab\x00y", 4));
    try testing.expectEqual(@as(c_int, -'c'), lb.strncmp("ab", "abc", 3));
    try testing.expectEqual(@as(c_int, 0), lb.strncmp("ab", "abc", 2));
    try testing.expect(lb.strncmp("\x80", "\x7f", 1) > 0);
    // Bytes with no NUL, compared up to the count and no further.
    const a = [3]u8{ 'x', 'y', 'z' };
    const b = [3]u8{ 'x', 'y', 'z' };
    try testing.expectEqual(@as(c_int, 0), lb.strncmp(&a, &b, 3));
    try rig.deinit();
}

test "libc: strcpy and strncpy copy, strncpy fills up with NULs and leaves none when it cuts" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [16]u8 = @splat(0xAA);

    try testing.expectEqual(@intFromPtr(&buffer), @intFromPtr(lb.strcpy(&buffer, "hello")));
    try testing.expectEqualSlices(u8, "hello\x00\xaa", buffer[0..7]);
    _ = lb.strcpy(&buffer, "");
    try testing.expectEqualSlices(u8, "\x00ello\x00\xaa", buffer[0..7]);

    // Shorter than the count: the rest of the count is NULs, and
    // nothing behind it is touched.
    buffer = @splat(0xAA);
    try testing.expectEqual(@intFromPtr(&buffer), @intFromPtr(lb.strncpy(&buffer, "ab", 5)));
    try testing.expectEqualSlices(u8, "ab\x00\x00\x00\xaa", buffer[0..6]);
    // Longer: cut at the count, and no NUL.
    buffer = @splat(0xAA);
    _ = lb.strncpy(&buffer, "abcdef", 3);
    try testing.expectEqualSlices(u8, "abc\xaa", buffer[0..4]);
    // As long as the count: all of it, and no NUL either.
    buffer = @splat(0xAA);
    _ = lb.strncpy(&buffer, "abc", 3);
    try testing.expectEqualSlices(u8, "abc\xaa", buffer[0..4]);
    // One more than its length: the NUL fits.
    _ = lb.strncpy(&buffer, "abc", 4);
    try testing.expectEqualSlices(u8, "abc\x00\xaa", buffer[0..5]);
    buffer = @splat(0xAA);
    _ = lb.strncpy(&buffer, "abc", 0);
    try testing.expectEqual(@as(u8, 0xAA), buffer[0]);
    _ = lb.strncpy(&buffer, "", 4);
    try testing.expectEqualSlices(u8, "\x00\x00\x00\x00\xaa", buffer[0..5]);
    try rig.deinit();
}

test "libc: strcat and strncat add at the NUL, strncat a NUL always" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [16]u8 = @splat(0xAA);
    const to: [*:0]u8 = @ptrCast(&buffer);

    buffer[0] = 0;
    try testing.expectEqual(to, lb.strcat(to, "foo"));
    try testing.expectEqualSlices(u8, "foo\x00\xaa", buffer[0..5]);
    _ = lb.strcat(to, "bar");
    try testing.expectEqualSlices(u8, "foobar\x00\xaa", buffer[0..8]);
    _ = lb.strcat(to, "");
    try testing.expectEqualSlices(u8, "foobar\x00\xaa", buffer[0..8]);

    buffer = @splat(0xAA);
    _ = lb.strcpy(&buffer, "foo");
    try testing.expectEqual(to, lb.strncat(to, "barbaz", 3));
    try testing.expectEqualSlices(u8, "foobar\x00\xaa", buffer[0..8]);
    // A count beyond the string's length ends at its NUL.
    _ = lb.strncat(to, "!?", 100);
    try testing.expectEqualSlices(u8, "foobar!?\x00\xaa", buffer[0..10]);
    _ = lb.strncat(to, "never", 0);
    try testing.expectEqualSlices(u8, "foobar!?\x00\xaa", buffer[0..10]);
    // Bytes with no NUL of their own.
    const bytes = [3]u8{ 'x', 'y', 'z' };
    buffer = @splat(0xAA);
    buffer[0] = 0;
    _ = lb.strncat(to, &bytes, 3);
    try testing.expectEqualSlices(u8, "xyz\x00\xaa", buffer[0..5]);
    try rig.deinit();
}

test "libc: memchr, strchr and strrchr find a byte, the string's NUL among them" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;

    const block = "abc\x00abc\xff";
    try testing.expectEqual(@intFromPtr(block) + 1, addressOf(lb.memchr(block, 'b', 8)));
    try testing.expectEqual(@intFromPtr(block) + 3, addressOf(lb.memchr(block, 0, 8)));
    try testing.expectEqual(@intFromPtr(block) + 7, addressOf(lb.memchr(block, 0xFF, 8)));
    // The value is made an unsigned char.
    try testing.expectEqual(@intFromPtr(block) + 7, addressOf(lb.memchr(block, -1, 8)));
    try testing.expectEqual(@intFromPtr(block), addressOf(lb.memchr(block, 0x100 + 'a', 8)));
    try testing.expect(lb.memchr(block, 'c', 2) == null);
    try testing.expect(lb.memchr(block, 'x', 8) == null);
    try testing.expect(lb.memchr(block, 'a', 0) == null);
    try testing.expect(lb.memchr(null, 'a', 0) == null);
    // A count past the byte found is not a count of bytes read.
    try testing.expectEqual(@intFromPtr(block) + 2, addressOf(lb.memchr(block, 'c', std.math.maxInt(usize))));

    const text: [*:0]const u8 = "hello, world";
    try testing.expectEqual(@intFromPtr(text) + 4, addressOf(lb.strchr(text, 'o')));
    try testing.expectEqual(@intFromPtr(text), addressOf(lb.strchr(text, 'h')));
    try testing.expect(lb.strchr(text, 'x') == null);
    try testing.expectEqual(@intFromPtr(text) + 12, addressOf(lb.strchr(text, 0)));
    try testing.expectEqual(@intFromPtr(text) + 4, addressOf(lb.strchr(text, 0x100 + 'o')));
    const empty: [*:0]const u8 = "";
    try testing.expectEqual(@intFromPtr(empty), addressOf(lb.strchr(empty, 0)));
    try testing.expect(lb.strchr(empty, 'a') == null);
    const high: [*:0]const u8 = "a\xe4b";
    try testing.expectEqual(@intFromPtr(high) + 1, addressOf(lb.strchr(high, 0xE4)));
    try testing.expectEqual(@intFromPtr(high) + 1, addressOf(lb.strchr(high, @as(i8, @bitCast(@as(u8, 0xE4))))));

    try testing.expectEqual(@intFromPtr(text) + 8, addressOf(lb.strrchr(text, 'o')));
    try testing.expectEqual(@intFromPtr(text), addressOf(lb.strrchr(text, 'h')));
    try testing.expectEqual(@intFromPtr(text) + 10, addressOf(lb.strrchr(text, 'l')));
    try testing.expect(lb.strrchr(text, 'x') == null);
    try testing.expectEqual(@intFromPtr(text) + 12, addressOf(lb.strrchr(text, 0)));
    try testing.expectEqual(@intFromPtr(empty), addressOf(lb.strrchr(empty, 0)));
    try testing.expect(lb.strrchr(empty, 'a') == null);
    try rig.deinit();
}

test "libc: strstr finds the first place of a part, and the string itself for an empty one" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;

    const text: [*:0]const u8 = "one two three two one";
    try testing.expectEqual(@intFromPtr(text), addressOf(lb.strstr(text, "")));
    try testing.expectEqual(@intFromPtr(text), addressOf(lb.strstr(text, "one")));
    try testing.expectEqual(@intFromPtr(text) + 4, addressOf(lb.strstr(text, "two")));
    try testing.expectEqual(@intFromPtr(text) + 8, addressOf(lb.strstr(text, "three")));
    try testing.expectEqual(@intFromPtr(text) + 17, addressOf(lb.strstr(text, " one")));
    try testing.expectEqual(@intFromPtr(text) + 2, addressOf(lb.strstr(text, "e")));
    try testing.expectEqual(@intFromPtr(text) + 11, addressOf(lb.strstr(text, "ee")));
    try testing.expectEqual(@intFromPtr(text), addressOf(lb.strstr(text, "one two three two one")));
    try testing.expect(lb.strstr(text, "four") == null);
    try testing.expect(lb.strstr(text, "one two three two one!") == null);
    try testing.expect(lb.strstr(text, "onf") == null);
    try testing.expect(lb.strstr(text, "x") == null);
    const empty: [*:0]const u8 = "";
    try testing.expectEqual(@intFromPtr(empty), addressOf(lb.strstr(empty, "")));
    try testing.expect(lb.strstr(empty, "a") == null);
    // A part that nearly stands there several times before it does.
    const again: [*:0]const u8 = "aaaaaaaaab";
    try testing.expectEqual(@intFromPtr(again) + 6, addressOf(lb.strstr(again, "aaab")));
    try testing.expectEqual(@intFromPtr(again) + 8, addressOf(lb.strstr(again, "ab")));
    try testing.expect(lb.strstr(again, "aaaaaaaaaab") == null);
    try testing.expect(lb.strstr(again, "ba") == null);
    // A character of several bytes is found whole.
    const umlaut: [*:0]const u8 = "Gr\xc3\xb6\xc3\x9fe";
    try testing.expectEqual(@intFromPtr(umlaut) + 4, addressOf(lb.strstr(umlaut, "\xc3\x9f")));

    // A long text and a part that repeats: both of the search's ways.
    var long: [1201:0]u8 = undefined;
    for (long[0..1200], 0..) |*byte, i| byte.* = if (i % 2 == 0) 'a' else 'b';
    long[1200] = 'c';
    long[1201] = 0;
    var part: [201:0]u8 = undefined;
    for (part[0..200], 0..) |*byte, i| byte.* = if (i % 2 == 0) 'a' else 'b';
    part[200] = 'c';
    part[201] = 0;
    try testing.expectEqual(@intFromPtr(&long) + 1000, addressOf(lb.strstr(&long, &part)));
    part[200] = 'd';
    try testing.expect(lb.strstr(&long, &part) == null);
    part[200] = 'a';
    try testing.expectEqual(@intFromPtr(&long), addressOf(lb.strstr(&long, &part)));
    try rig.deinit();
}

test "libc: strstr answers what a plain search answers, for parts and texts of few letters" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var random: std.Random.DefaultPrng = .init(0x5eed);
    const r = random.random();
    var text: [64:0]u8 = undefined;
    var part: [16:0]u8 = undefined;
    for (0..20_000) |round| {
        // Two letters make parts that repeat; three and four, some
        // that do not.
        const letters: u8 = @intCast(2 + round % 3);
        const text_length = r.uintAtMost(usize, 60);
        const part_length = r.uintAtMost(usize, 12);
        for (text[0..text_length]) |*byte| byte.* = 'a' + r.uintLessThan(u8, letters);
        text[text_length] = 0;
        if (round % 4 == 0 and part_length <= text_length) {
            // A part taken out of the text, so that it is found often.
            const from = r.uintAtMost(usize, text_length - part_length);
            @memcpy(part[0..part_length], text[from..][0..part_length]);
        } else {
            for (part[0..part_length]) |*byte| byte.* = 'a' + r.uintLessThan(u8, letters);
        }
        part[part_length] = 0;
        const expected: usize = if (std.mem.indexOf(u8, text[0..text_length], part[0..part_length])) |at| @intFromPtr(&text) + at else 0;
        try testing.expectEqual(expected, addressOf(lb.strstr(&text, &part)));
    }
    try rig.deinit();
}

test "libc: strspn, strcspn and strpbrk go by a set of bytes" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;

    try testing.expectEqual(@as(usize, 3), lb.strspn("123abc", "0123456789"));
    try testing.expectEqual(@as(usize, 0), lb.strspn("abc", "0123456789"));
    try testing.expectEqual(@as(usize, 3), lb.strspn("abc", "cba"));
    try testing.expectEqual(@as(usize, 6), lb.strspn("aabbcc", "abcabc"));
    try testing.expectEqual(@as(usize, 0), lb.strspn("abc", ""));
    try testing.expectEqual(@as(usize, 0), lb.strspn("", "abc"));
    try testing.expectEqual(@as(usize, 2), lb.strspn("\xff\x80a", "\x80\xff"));

    try testing.expectEqual(@as(usize, 3), lb.strcspn("abc123", "0123456789"));
    try testing.expectEqual(@as(usize, 0), lb.strcspn("123", "0123456789"));
    try testing.expectEqual(@as(usize, 3), lb.strcspn("abc", "xyz"));
    try testing.expectEqual(@as(usize, 3), lb.strcspn("abc", ""));
    try testing.expectEqual(@as(usize, 0), lb.strcspn("", "abc"));
    try testing.expectEqual(@as(usize, 4), lb.strcspn("line\nnext", "\r\n"));
    try testing.expectEqual(@as(usize, 1), lb.strcspn("a\xffb", "\xff"));

    const text: [*:0]const u8 = "key = value; rest";
    try testing.expectEqual(@intFromPtr(text) + 3, addressOf(lb.strpbrk(text, "=; ")));
    try testing.expectEqual(@intFromPtr(text) + 11, addressOf(lb.strpbrk(text, ";")));
    try testing.expectEqual(@intFromPtr(text), addressOf(lb.strpbrk(text, "yek")));
    try testing.expect(lb.strpbrk(text, "XYZ") == null);
    try testing.expect(lb.strpbrk(text, "") == null);
    try testing.expect(lb.strpbrk("", "abc") == null);
    try rig.deinit();
}

test "libc: strtok_r cuts a string into tokens, in place, with the place in the caller's hands" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;

    var line = "  alpha,beta ,, gamma ".*;
    var state: ?[*:0]u8 = null;
    const first = lb.strtok_r(&line, " ,", &state) orelse return error.NoToken;
    try testing.expectEqualStrings("alpha", std.mem.span(first));
    try testing.expectEqual(@intFromPtr(&line) + 2, @intFromPtr(first));
    try testing.expectEqualStrings("beta", std.mem.span(lb.strtok_r(null, " ,", &state).?));
    try testing.expectEqualStrings("gamma", std.mem.span(lb.strtok_r(null, " ,", &state).?));
    try testing.expect(lb.strtok_r(null, " ,", &state) == null);
    try testing.expect(lb.strtok_r(null, " ,", &state) == null);
    // The separators behind the tokens are NULs now, the others as
    // they were.
    try testing.expectEqualSlices(u8, "  alpha\x00beta\x00,, gamma\x00", &line);

    // Other separators on each call, and two strings in turns.
    var pair = "name=some value".*;
    var path = "a/b".*;
    var pair_state: ?[*:0]u8 = null;
    var path_state: ?[*:0]u8 = null;
    try testing.expectEqualStrings("name", std.mem.span(lb.strtok_r(&pair, "=", &pair_state).?));
    try testing.expectEqualStrings("a", std.mem.span(lb.strtok_r(&path, "/", &path_state).?));
    try testing.expectEqualStrings("some value", std.mem.span(lb.strtok_r(null, "", &pair_state).?));
    try testing.expectEqualStrings("b", std.mem.span(lb.strtok_r(null, "/", &path_state).?));
    try testing.expect(lb.strtok_r(null, "=", &pair_state) == null);
    try testing.expect(lb.strtok_r(null, "/", &path_state) == null);

    var nothing = "".*;
    try testing.expect(lb.strtok_r(&nothing, " ", &state) == null);
    try testing.expect(lb.strtok_r(null, " ", &state) == null);
    var blank = " \t ".*;
    try testing.expect(lb.strtok_r(&blank, " \t", &state) == null);
    try testing.expectEqualSlices(u8, " \t ", &blank);
    var whole = "whole".*;
    try testing.expectEqualStrings("whole", std.mem.span(lb.strtok_r(&whole, " ", &state).?));
    try testing.expect(lb.strtok_r(null, " ", &state) == null);
    // No string and no place kept: nothing to cut.
    state = null;
    try testing.expect(lb.strtok_r(null, " ", &state) == null);
    try rig.deinit();
}

test "libc: strdup copies onto the heap, and says ENOMEM when the heap has no room" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const text: [*:0]const u8 = "a copy of this";
    const copy = lb.strdup(text) orelse return error.NoMemory;
    try testing.expect(@intFromPtr(copy) != @intFromPtr(text));
    try testing.expectEqualStrings("a copy of this", std.mem.span(copy));
    copy[0] = 'A'; // the caller's own to write into
    const empty = lb.strdup("") orelse return error.NoMemory;
    try testing.expectEqual(@as(u8, 0), empty[0]);
    try testing.expect(@intFromPtr(empty) != @intFromPtr(copy));
    lb.free(copy);
    lb.free(empty);

    // More than the test machine has altogether.
    const Big = struct {
        const bytes: [256 * 1024:0]u8 = @splat('x');
    };
    lb.libc_errno().* = 0;
    try testing.expect(lb.strdup(&Big.bytes) == null);
    try testing.expectEqual(libc.ENOMEM, lb.libc_errno().*);
    try rig.deinit();
}

test "libc: strerror has a text of its own for every errno value, and one for all the others" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try testing.expectEqualStrings("No error", std.mem.span(lb.strerror(0)));
    try testing.expectEqualStrings("No such file or directory", std.mem.span(lb.strerror(libc.ENOENT)));
    try testing.expectEqualStrings("Out of memory", std.mem.span(lb.strerror(libc.ENOMEM)));
    try testing.expectEqualStrings("Result out of range", std.mem.span(lb.strerror(libc.ERANGE)));
    const unknown = lb.strerror(-1);
    try testing.expectEqualStrings("Unknown error", std.mem.span(unknown));
    try testing.expectEqual(unknown, lb.strerror(41));
    try testing.expectEqual(unknown, lb.strerror(9999));
    try testing.expectEqual(unknown, lb.strerror(std.math.minInt(c_int)));

    // Every E* of the SDK, whatever is added to it.
    var texts: [128][*:0]const u8 = undefined;
    var count: usize = 0;
    inline for (@typeInfo(libc).@"struct".decls) |decl| {
        const is_errno = comptime decl.name[0] == 'E' and !std.mem.eql(u8, decl.name, "EOF") and
            !std.mem.startsWith(u8, decl.name, "EXIT_") and @TypeOf(@field(libc, decl.name)) == c_int;
        if (is_errno) {
            const text = lb.strerror(@field(libc, decl.name));
            const words = std.mem.span(text);
            try testing.expect(words.len > 0);
            try testing.expect(std.ascii.isUpper(words[0]));
            try testing.expect(words[words.len - 1] != '.' and words[words.len - 1] != '\n');
            try testing.expect(text != unknown);
            for (texts[0..count]) |other| try testing.expect(other != text);
            // The same text on every call.
            try testing.expectEqual(text, lb.strerror(@field(libc, decl.name)));
            texts[count] = text;
            count += 1;
        }
    }
    try testing.expectEqual(@as(usize, 74), count);
    // errno is not what strerror reports through.
    lb.libc_errno().* = libc.EIO;
    _ = lb.strerror(libc.ENOENT);
    try testing.expectEqual(libc.EIO, lb.libc_errno().*);
    try rig.deinit();
}

test "libc: strtok keeps its place for the opener, and another opener has another" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const other = try rig.open();
    var text = "one, two;three,,".*;
    var numbers = "1 2 3".*;
    try testing.expectEqualStrings("one", std.mem.span(lb.strtok(&text, ", ").?));
    try testing.expectEqualStrings("1", std.mem.span(other.strtok(&numbers, " ").?));
    try testing.expectEqualStrings("two;three", std.mem.span(lb.strtok(null, ", ").?));
    try testing.expectEqualStrings("2", std.mem.span(other.strtok(null, " ").?));
    try testing.expect(lb.strtok(null, ", ") == null);
    try testing.expect(lb.strtok(null, ", ") == null);
    try testing.expectEqualStrings("3", std.mem.span(other.strtok(null, " ").?));
    try testing.expect(other.strtok(null, " ") == null);
    // The separators may change between two calls.
    var pairs = "key=value;next=last".*;
    try testing.expectEqualStrings("key", std.mem.span(lb.strtok(&pairs, "=").?));
    try testing.expectEqualStrings("value", std.mem.span(lb.strtok(null, ";").?));
    try testing.expectEqualStrings("next", std.mem.span(lb.strtok(null, "=").?));
    try testing.expectEqualStrings("last", std.mem.span(lb.strtok(null, ";").?));
    try testing.expect(lb.strtok(null, ";") == null);
    // Nothing but separators, and nothing at all.
    var only = ",,,".*;
    try testing.expect(lb.strtok(&only, ",") == null);
    var empty = "".*;
    try testing.expect(lb.strtok(&empty, ",") == null);
    @import("host_rom").exec.SysBase.iface().CloseLibrary(other.lib());
    try rig.deinit();
}

test "libc: strxfrm copies as much as fits and answers the whole length" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var to: [8]u8 = @splat('#');
    try testing.expectEqual(@as(usize, 5), lb.strxfrm(&to, "hello", to.len));
    try testing.expectEqualSlices(u8, "hello\x00##", &to);
    // It fits to the byte.
    to = @splat('#');
    try testing.expectEqual(@as(usize, 7), lb.strxfrm(&to, "sevenxx", to.len));
    try testing.expectEqualSlices(u8, "sevenxx\x00", &to);
    // It does not: no NUL.
    to = @splat('#');
    try testing.expectEqual(@as(usize, 8), lb.strxfrm(&to, "eight ch", to.len));
    try testing.expectEqualSlices(u8, "eight ch", &to);
    to = @splat('#');
    try testing.expectEqual(@as(usize, 11), lb.strxfrm(&to, "eleven char", 3));
    try testing.expectEqualSlices(u8, "ele#####", &to);
    // Asked for the length alone.
    try testing.expectEqual(@as(usize, 11), lb.strxfrm(null, "eleven char", 0));
    try testing.expectEqual(@as(usize, 0), lb.strxfrm(&to, "", 1));
    try testing.expectEqual(@as(u8, 0), to[0]);
    // Two strings transformed compare as they did.
    var a: [8]u8 = undefined;
    var b: [8]u8 = undefined;
    _ = lb.strxfrm(&a, "abc", a.len);
    _ = lb.strxfrm(&b, "abd", b.len);
    try testing.expect(lb.strcmp(@ptrCast(&a), @ptrCast(&b)) < 0);
    try rig.deinit();
}
