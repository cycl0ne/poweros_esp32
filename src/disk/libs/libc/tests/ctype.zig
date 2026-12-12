// SPDX-License-Identifier: MIT
//! Host tests of libc.library's `ctype/` calls, through the jump table.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const Rig = @import("rig.zig").Rig;

const testing = std.testing;

test "libc: the character classes are ASCII's, and nothing outside a byte is in any" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // EOF, the bytes, and numbers past them.
    var c: c_int = -3;
    while (c < 600) : (c += 1) {
        const byte: ?u8 = if (c >= 0 and c <= 127) @intCast(c) else null;
        const is = struct {
            fn is(ok: bool) c_int {
                return @intFromBool(ok);
            }
        }.is;
        const alpha = if (byte) |b| std.ascii.isAlphabetic(b) else false;
        const digit = if (byte) |b| std.ascii.isDigit(b) else false;
        const print = if (byte) |b| std.ascii.isPrint(b) else false;
        try testing.expectEqual(is(alpha or digit), lb.isalnum(c));
        try testing.expectEqual(is(alpha), lb.isalpha(c));
        try testing.expectEqual(is(c == ' ' or c == '\t'), lb.isblank(c));
        try testing.expectEqual(is(if (byte) |b| std.ascii.isControl(b) else false), lb.iscntrl(c));
        try testing.expectEqual(is(digit), lb.isdigit(c));
        try testing.expectEqual(is(print and c != ' '), lb.isgraph(c));
        try testing.expectEqual(is(if (byte) |b| std.ascii.isLower(b) else false), lb.islower(c));
        try testing.expectEqual(is(print), lb.isprint(c));
        try testing.expectEqual(is(print and c != ' ' and !alpha and !digit), lb.ispunct(c));
        try testing.expectEqual(is(if (byte) |b| std.ascii.isWhitespace(b) else false), lb.isspace(c));
        try testing.expectEqual(is(if (byte) |b| std.ascii.isUpper(b) else false), lb.isupper(c));
        try testing.expectEqual(is(if (byte) |b| std.ascii.isHex(b) else false), lb.isxdigit(c));
        try testing.expectEqual(if (byte) |b| @as(c_int, std.ascii.toLower(b)) else c, lb.tolower(c));
        try testing.expectEqual(if (byte) |b| @as(c_int, std.ascii.toUpper(b)) else c, lb.toupper(c));
    }
    // The counts C's classes have in ASCII.
    var letters: usize = 0;
    var punctuation: usize = 0;
    var spaces: usize = 0;
    c = 0;
    while (c < 256) : (c += 1) {
        letters += @intCast(lb.isalpha(c));
        punctuation += @intCast(lb.ispunct(c));
        spaces += @intCast(lb.isspace(c));
    }
    try testing.expectEqual(@as(usize, 52), letters);
    try testing.expectEqual(@as(usize, 32), punctuation);
    try testing.expectEqual(@as(usize, 6), spaces);
    try testing.expectEqual(libc.EOF, lb.tolower(libc.EOF));
    try testing.expectEqual(@as(c_int, 0xE4), lb.toupper(0xE4)); // Latin-1's a with dots: no letter here
    try rig.deinit();
}
