// SPDX-License-Identifier: MIT
//! Host tests of what libc.library 1.1 added to `string/`, through the
//! jump table: the calls of `strings.h`, and those of POSIX and BSD that
//! `string.h` has beside C's own.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const Rig = @import("rig.zig").Rig;

const testing = std.testing;

fn addressOf(pointer: anytype) usize {
    return if (pointer) |p| @intFromPtr(p) else 0;
}

fn sign(order: c_int) c_int {
    return if (order < 0) -1 else if (order > 0) 1 else 0;
}

test "libc: strcasecmp and strncasecmp fold ASCII's letters and nothing else" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try testing.expectEqual(@as(c_int, 0), lb.strcasecmp("", ""));
    try testing.expectEqual(@as(c_int, 0), lb.strcasecmp("Hello", "hELLO"));
    try testing.expectEqual(@as(c_int, 0), lb.strcasecmp("a1_Z", "A1_z"));
    try testing.expectEqual(@as(c_int, -1), sign(lb.strcasecmp("abc", "ABD")));
    try testing.expectEqual(@as(c_int, 1), sign(lb.strcasecmp("ABD", "abc")));
    try testing.expectEqual(@as(c_int, -'c'), lb.strcasecmp("AB", "abc"));
    // The order is the small letters': `_` (0x5F) stands before `a`, though
    // it stands after `A`.
    try testing.expect(lb.strcasecmp("_", "A") < 0);
    try testing.expect(lb.strcasecmp("Z", "a") > 0);
    // Above 127 nothing is folded: Ä and ä are different strings.
    try testing.expect(lb.strcasecmp("\xc3\x84", "\xc3\xa4") != 0);
    try testing.expect(lb.strcasecmp("\xff", "a") > 0);
    // `@` and `` ` `` are 32 apart as the letters are, and are no letters.
    try testing.expect(lb.strcasecmp("@", "`") != 0);
    try testing.expect(lb.strcasecmp("[", "{") != 0);

    try testing.expectEqual(@as(c_int, 0), lb.strncasecmp("HELLO world", "hello WORLD", 11));
    try testing.expectEqual(@as(c_int, 0), lb.strncasecmp("abcX", "ABCy", 3));
    try testing.expect(lb.strncasecmp("abcX", "ABCy", 4) < 0);
    try testing.expectEqual(@as(c_int, 0), lb.strncasecmp("abc", "xyz", 0));
    try testing.expectEqual(@as(c_int, 0), lb.strncasecmp("ab", "AB", 100));
    const no_nul = [3]u8{ 'A', 'b', 'C' };
    try testing.expectEqual(@as(c_int, 0), lb.strncasecmp(&no_nul, "aBc", 3));
    try rig.deinit();
}

test "libc: strndup copies no more than it is told, and ends the copy" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const whole = lb.strndup("hello", 10).?;
    try testing.expectEqualStrings("hello", std.mem.span(whole));
    const cut = lb.strndup("hello", 3).?;
    try testing.expectEqualStrings("hel", std.mem.span(cut));
    const none = lb.strndup("hello", 0).?;
    try testing.expectEqualStrings("", std.mem.span(none));
    const no_nul = [4]u8{ 'a', 'b', 'c', 'd' };
    const exact = lb.strndup(&no_nul, 4).?;
    try testing.expectEqualStrings("abcd", std.mem.span(exact));
    try testing.expect(whole != cut);
    lb.free(whole);
    lb.free(cut);
    lb.free(none);
    lb.free(exact);
    try rig.deinit();
}

test "libc: stpcpy and stpncpy answer where the copy ends" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [16]u8 = @splat('#');
    const end = lb.stpcpy(&buffer, "abc");
    try testing.expectEqual(@intFromPtr(&buffer) + 3, @intFromPtr(end));
    try testing.expectEqualSlices(u8, "abc\x00#", buffer[0..5]);
    // One string after another, without counting again.
    const more = lb.stpcpy(end, "def");
    try testing.expectEqualStrings("abcdef", std.mem.span(@as([*:0]u8, @ptrCast(&buffer))));
    try testing.expectEqual(@intFromPtr(&buffer) + 6, @intFromPtr(more));
    const empty = lb.stpcpy(&buffer, "");
    try testing.expectEqual(@intFromPtr(&buffer), @intFromPtr(empty));

    buffer = @splat('#');
    const short = lb.stpncpy(&buffer, "ab", 5);
    try testing.expectEqual(@intFromPtr(&buffer) + 2, @intFromPtr(short));
    try testing.expectEqualSlices(u8, "ab\x00\x00\x00#", buffer[0..6]);
    buffer = @splat('#');
    const full = lb.stpncpy(&buffer, "abcdef", 4);
    try testing.expectEqual(@intFromPtr(&buffer) + 4, @intFromPtr(full));
    try testing.expectEqualSlices(u8, "abcd#", buffer[0..5]);
    const nothing = lb.stpncpy(&buffer, "xyz", 0);
    try testing.expectEqual(@intFromPtr(&buffer), @intFromPtr(nothing));
    try testing.expectEqual(@as(u8, 'a'), buffer[0]);
    try rig.deinit();
}

test "libc: memccpy stops behind the byte, memmem finds bytes among bytes" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [16]u8 = @splat('#');
    const behind = lb.memccpy(&buffer, "ab:cd", ':', 5);
    try testing.expectEqual(@intFromPtr(&buffer) + 3, addressOf(behind));
    try testing.expectEqualSlices(u8, "ab:#", buffer[0..4]);
    buffer = @splat('#');
    try testing.expectEqual(@as(usize, 0), addressOf(lb.memccpy(&buffer, "abcd", ':', 4)));
    try testing.expectEqualSlices(u8, "abcd#", buffer[0..5]);
    // The byte is there, but past the length.
    buffer = @splat('#');
    try testing.expectEqual(@as(usize, 0), addressOf(lb.memccpy(&buffer, "ab:cd", ':', 2)));
    try testing.expectEqualSlices(u8, "ab#", buffer[0..3]);
    try testing.expectEqual(@as(usize, 0), addressOf(lb.memccpy(null, null, 0, 0)));
    // A NUL is a byte like another, and the int is cut to a byte.
    const nul = lb.memccpy(&buffer, "x\x00y", 0x100, 3);
    try testing.expectEqual(@intFromPtr(&buffer) + 2, addressOf(nul));

    const hay: []const u8 = "one\x00two\x00three\x00two";
    try testing.expectEqual(@intFromPtr(hay.ptr) + 4, addressOf(lb.memmem(hay.ptr, hay.len, "two", 3)));
    try testing.expectEqual(@intFromPtr(hay.ptr) + 3, addressOf(lb.memmem(hay.ptr, hay.len, "\x00two\x00", 5)));
    try testing.expectEqual(@intFromPtr(hay.ptr) + 13, addressOf(lb.memmem(hay.ptr + 4, hay.len - 4, "\x00two", 4)));
    try testing.expectEqual(@intFromPtr(hay.ptr), addressOf(lb.memmem(hay.ptr, hay.len, "x", 0)));
    try testing.expectEqual(@as(usize, 0), addressOf(lb.memmem(hay.ptr, hay.len, "four", 4)));
    try testing.expectEqual(@as(usize, 0), addressOf(lb.memmem(hay.ptr, 2, "one", 3)));
    try testing.expectEqual(@intFromPtr(hay.ptr) + 2, addressOf(lb.memmem(hay.ptr, hay.len, "e", 1)));
    try testing.expectEqual(@as(usize, 0), addressOf(lb.memmem(hay.ptr, hay.len, "z", 1)));
    // The part at the very end, and one byte short of it.
    try testing.expectEqual(@intFromPtr(hay.ptr) + hay.len - 3, addressOf(lb.memmem(hay.ptr + 5, hay.len - 5, "two", 3)));
    try testing.expectEqual(@as(usize, 0), addressOf(lb.memmem(hay.ptr + 5, hay.len - 6, "two", 3)));
    // A part that repeats, in a block of the same byte.
    var many: [300]u8 = @splat('a');
    many[299] = 'b';
    try testing.expectEqual(@intFromPtr(&many) + 290, addressOf(lb.memmem(&many, many.len, "aaaaaaaaab", 10)));
    try rig.deinit();
}

test "libc: strcasestr finds a part whatever the case of ASCII's letters" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const text: [*:0]const u8 = "The Quick brown FOX";
    try testing.expectEqual(@intFromPtr(text) + 4, addressOf(lb.strcasestr(text, "quick")));
    try testing.expectEqual(@intFromPtr(text) + 16, addressOf(lb.strcasestr(text, "fox")));
    try testing.expectEqual(@intFromPtr(text), addressOf(lb.strcasestr(text, "")));
    try testing.expectEqual(@intFromPtr(text), addressOf(lb.strcasestr(text, "THE q")));
    try testing.expectEqual(@as(usize, 0), addressOf(lb.strcasestr(text, "foxes")));
    try testing.expectEqual(@as(usize, 0), addressOf(lb.strcasestr(text, "quack")));
    try testing.expectEqual(@as(usize, 0), addressOf(lb.strcasestr("", "a")));
    const empty: [*:0]const u8 = "";
    try testing.expectEqual(@intFromPtr(empty), addressOf(lb.strcasestr(empty, "")));
    // A start that matches and then fails does not hide the next one.
    const again: [*:0]const u8 = "ababAC";
    try testing.expectEqual(@intFromPtr(again) + 2, addressOf(lb.strcasestr(again, "ABAC")));
    try rig.deinit();
}

test "libc: strsep cuts fields, the empty ones too, and ends with null" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var line = "a,b;;c".*;
    var rest: ?[*:0]u8 = &line;
    try testing.expectEqualStrings("a", std.mem.span(lb.strsep(&rest, ",;").?));
    try testing.expectEqualStrings("b", std.mem.span(lb.strsep(&rest, ",;").?));
    try testing.expectEqualStrings("", std.mem.span(lb.strsep(&rest, ",;").?));
    try testing.expectEqualStrings("c", std.mem.span(lb.strsep(&rest, ",;").?));
    try testing.expectEqual(@as(usize, 0), addressOf(rest));
    try testing.expectEqual(@as(usize, 0), addressOf(lb.strsep(&rest, ",;")));
    // No separator at all: the whole string, once.
    var whole = "plain".*;
    rest = &whole;
    try testing.expectEqualStrings("plain", std.mem.span(lb.strsep(&rest, "").?));
    try testing.expectEqual(@as(usize, 0), addressOf(rest));
    // A separator at the end leaves an empty last field.
    var trailing = "x:".*;
    rest = &trailing;
    try testing.expectEqualStrings("x", std.mem.span(lb.strsep(&rest, ":").?));
    try testing.expectEqualStrings("", std.mem.span(lb.strsep(&rest, ":").?));
    try testing.expectEqual(@as(usize, 0), addressOf(lb.strsep(&rest, ":")));
    try rig.deinit();
}

test "libc: strlcpy and strlcat cut to the buffer and say how long the whole is" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [8]u8 = @splat('#');
    try testing.expectEqual(@as(usize, 3), lb.strlcpy(&buffer, "abc", buffer.len));
    try testing.expectEqualSlices(u8, "abc\x00####", &buffer);
    try testing.expectEqual(@as(usize, 10), lb.strlcpy(&buffer, "0123456789", buffer.len));
    try testing.expectEqualSlices(u8, "0123456\x00", &buffer);
    buffer = @splat('#');
    try testing.expectEqual(@as(usize, 3), lb.strlcpy(&buffer, "abc", 1));
    try testing.expectEqualSlices(u8, "\x00#", buffer[0..2]);
    buffer = @splat('#');
    try testing.expectEqual(@as(usize, 3), lb.strlcpy(&buffer, "abc", 0));
    try testing.expectEqual(@as(u8, '#'), buffer[0]);
    try testing.expectEqual(@as(usize, 3), lb.strlcpy(null, "abc", 0));

    buffer = "ab\x00#####".*;
    try testing.expectEqual(@as(usize, 4), lb.strlcat(&buffer, "cd", buffer.len));
    try testing.expectEqualSlices(u8, "abcd\x00###", &buffer);
    try testing.expectEqual(@as(usize, 10), lb.strlcat(&buffer, "efghij", buffer.len));
    try testing.expectEqualSlices(u8, "abcdefg\x00", &buffer);
    // A full buffer takes nothing more.
    try testing.expectEqual(@as(usize, 8), lb.strlcat(&buffer, "k", buffer.len));
    try testing.expectEqualSlices(u8, "abcdefg\x00", &buffer);
    // No NUL within `size`: nothing is written, and the answer is size + length.
    buffer = @splat('#');
    try testing.expectEqual(@as(usize, 4 + 2), lb.strlcat(&buffer, "xy", 4));
    try testing.expectEqualSlices(u8, "########", &buffer);
    try testing.expectEqual(@as(usize, 2), lb.strlcat(&buffer, "xy", 0));
    try rig.deinit();
}

test "libc: strerror_r copies strerror's text and says when it did not fit" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [64]u8 = @splat('#');
    lb.libc_errno().* = 77;
    try testing.expectEqual(@as(c_int, 0), lb.strerror_r(libc.ENOENT, &buffer, buffer.len));
    try testing.expectEqualStrings("No such file or directory", std.mem.span(@as([*:0]u8, @ptrCast(&buffer))));
    try testing.expectEqual(@as(c_int, 0), lb.strerror_r(0, &buffer, buffer.len));
    try testing.expectEqualStrings("No error", std.mem.span(@as([*:0]u8, @ptrCast(&buffer))));
    try testing.expectEqual(libc.EINVAL, lb.strerror_r(9999, &buffer, buffer.len));
    try testing.expectEqualStrings("Unknown error", std.mem.span(@as([*:0]u8, @ptrCast(&buffer))));
    try testing.expectEqual(libc.EINVAL, lb.strerror_r(-5, &buffer, buffer.len));
    buffer = @splat('#');
    try testing.expectEqual(libc.ERANGE, lb.strerror_r(libc.ENOENT, &buffer, 8));
    try testing.expectEqualSlices(u8, "No such\x00#", buffer[0..9]);
    // The text and its NUL fit exactly.
    try testing.expectEqual(@as(c_int, 0), lb.strerror_r(0, &buffer, 9));
    try testing.expectEqual(libc.ERANGE, lb.strerror_r(0, &buffer, 8));
    buffer = @splat('#');
    try testing.expectEqual(libc.ERANGE, lb.strerror_r(0, &buffer, 0));
    try testing.expectEqual(@as(u8, '#'), buffer[0]);
    // errno itself is not the call's to change.
    try testing.expectEqual(@as(c_int, 77), lb.libc_errno().*);
    try rig.deinit();
}

test "libc: bzero, bcopy, bcmp and ffs, as BSD has them" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [8]u8 = "abcdefgh".*;
    lb.bzero(&buffer[2], 3);
    try testing.expectEqualSlices(u8, "ab\x00\x00\x00fgh", &buffer);
    lb.bzero(null, 0);
    lb.bzero(&buffer, 0);
    try testing.expectEqual(@as(u8, 'a'), buffer[0]);

    // The source comes first; the two may overlap, either way.
    buffer = "abcdefgh".*;
    lb.bcopy(&buffer[0], &buffer[2], 5);
    try testing.expectEqualSlices(u8, "ababcdeh", &buffer);
    buffer = "abcdefgh".*;
    lb.bcopy(&buffer[2], &buffer[0], 5);
    try testing.expectEqualSlices(u8, "cdefgfgh", &buffer);
    lb.bcopy(null, null, 0);

    try testing.expectEqual(@as(c_int, 0), lb.bcmp("abc", "abc", 3));
    try testing.expect(lb.bcmp("abc", "abd", 3) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.bcmp("abc", "abd", 2));
    try testing.expectEqual(@as(c_int, 0), lb.bcmp(null, null, 0));
    try testing.expect(lb.bcmp("a\x00b", "a\x00c", 3) != 0);

    try testing.expectEqual(@as(c_int, 0), lb.ffs(0));
    try testing.expectEqual(@as(c_int, 1), lb.ffs(1));
    try testing.expectEqual(@as(c_int, 1), lb.ffs(-1));
    try testing.expectEqual(@as(c_int, 4), lb.ffs(0x18));
    try testing.expectEqual(@as(c_int, 32), lb.ffs(std.math.minInt(c_int)));
    try testing.expectEqual(@as(c_int, 31), lb.ffs(0x4000_0000));
    try rig.deinit();
}
