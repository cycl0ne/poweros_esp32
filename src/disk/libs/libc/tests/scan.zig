// SPDX-License-Identifier: MIT
//! Host tests of the scanf family's two calls, `libc_scan_buffer` and
//! `libc_scan_stream`, through the jump table: every conversion and
//! length, widths, scansets, what the answer is when the input does not
//! match or ends, and the one byte a stream is left with.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const rig_zig = @import("rig.zig");
const Rig = rig_zig.Rig;
const LibCBase = rig_zig.LibCBase;

const testing = std.testing;
const W = libc.wchar_t;
const EOF = libc.EOF;

fn takeErrno(lb: *LibCBase) c_int {
    const code = lb.libc_errno().*;
    lb.libc_errno().* = 0;
    return code;
}

/// A format's arguments from an array of pointers. It notes an argument
/// asked as anything but a pointer, and one asked that is not there.
const Pointers = struct {
    arguments: libc.Arguments = .{ .next = next },
    list: []const ?*anyopaque,
    asked: usize = 0,
    wrong: bool = false,

    fn next(arguments: *libc.Arguments, kind: c_int, value: *libc.Value) callconv(.c) void {
        const pointers: *Pointers = @fieldParentPtr("arguments", arguments);
        value.* = .{ .unsigned = 0 };
        if (kind != libc.ARG_POINTER or pointers.asked >= pointers.list.len) {
            pointers.wrong = true;
        } else {
            value.pointer = pointers.list[pointers.asked];
        }
        pointers.asked += 1;
    }
};

/// `sscanf`.
fn scan(lb: *LibCBase, text: [*:0]const u8, format: [*:0]const u8, list: []const ?*anyopaque) !c_int {
    errdefer std.debug.print("the input was \"{s}\", the format \"{s}\"\n", .{ text, format });
    var pointers = Pointers{ .list = list };
    const count = lb.libc_scan_buffer(text, format, &pointers.arguments);
    try testing.expect(!pointers.wrong);
    return count;
}

/// `fscanf`.
fn scanStream(lb: *LibCBase, stream: *libc.FILE, format: [*:0]const u8, list: []const ?*anyopaque) !c_int {
    errdefer std.debug.print("the format was \"{s}\"\n", .{format});
    var pointers = Pointers{ .list = list };
    const count = lb.libc_scan_stream(stream, format, &pointers.arguments);
    try testing.expect(!pointers.wrong);
    return count;
}

/// What one directive made of an input: the answer, the number stored
/// and how many bytes were taken (by a `%n` put behind the directive;
/// -1 when the walk did not come that far).
fn expectWhole(lb: *LibCBase, text: [*:0]const u8, comptime directive: []const u8, comptime T: type, want_count: c_int, want: T, want_taken: c_int) !void {
    errdefer std.debug.print("the input was \"{s}\", the directive \"{s}\"\n", .{ text, directive });
    // Guards on both sides: the directive writes its own width.
    var cell: extern struct { before: u64 = 0xAAAA_AAAA_AAAA_AAAA, value: T = undefined, after: u64 align(1) = 0xBBBB_BBBB_BBBB_BBBB } = .{};
    const untouched: T = @bitCast(@as(std.meta.Int(.unsigned, @bitSizeOf(T)), @truncate(@as(u64, 0x5C5C_5C5C_5C5C_5C5C))));
    cell.value = untouched;
    var taken: c_int = -1;
    try testing.expectEqual(want_count, try scan(lb, text, directive ++ "%n", &.{ &cell.value, &taken }));
    try testing.expectEqual(if (want_count == 1) want else untouched, cell.value);
    try testing.expectEqual(@as(u64, 0xAAAA_AAAA_AAAA_AAAA), cell.before);
    try testing.expectEqual(@as(u64, 0xBBBB_BBBB_BBBB_BBBB), cell.after);
    try testing.expectEqual(want_taken, taken);
}

test "libc: scanf's whole numbers - bases, signs, widths, lengths, and what is none" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const I = c_int;
    const U = c_uint;

    try expectWhole(lb, "42", "%d", I, 1, 42, 2);
    try expectWhole(lb, "  \t\n-17 ", "%d", I, 1, -17, 7);
    try expectWhole(lb, "+5", "%d", I, 1, 5, 2);
    try expectWhole(lb, "007", "%d", I, 1, 7, 3);
    try expectWhole(lb, "12abc", "%d", I, 1, 12, 2);
    try expectWhole(lb, "0x1F", "%d", I, 1, 0, 1);
    try expectWhole(lb, "2147483647", "%d", I, 1, 2147483647, 10);
    try expectWhole(lb, "-2147483648", "%d", I, 1, -2147483648, 11);
    // %i takes the base from the prefix.
    try expectWhole(lb, "0x1F", "%i", I, 1, 31, 4);
    try expectWhole(lb, "0X1f", "%i", I, 1, 31, 4);
    try expectWhole(lb, "-0x10", "%i", I, 1, -16, 5);
    try expectWhole(lb, "017", "%i", I, 1, 15, 3);
    try expectWhole(lb, "17", "%i", I, 1, 17, 2);
    try expectWhole(lb, "0", "%i", I, 1, 0, 1);
    try expectWhole(lb, "08", "%i", I, 1, 0, 1);
    try expectWhole(lb, "-0", "%i", I, 1, 0, 2);
    // Unsigned ones, a sign and all.
    try expectWhole(lb, "4294967295", "%u", U, 1, 4294967295, 10);
    try expectWhole(lb, "-1", "%u", U, 1, 4294967295, 2);
    try expectWhole(lb, "777", "%o", U, 1, 0o777, 3);
    try expectWhole(lb, "789", "%o", U, 1, 7, 1);
    try expectWhole(lb, "ff", "%x", U, 1, 255, 2);
    try expectWhole(lb, "0XfF", "%x", U, 1, 255, 4);
    try expectWhole(lb, "0xfFg", "%X", U, 1, 255, 4);
    try expectWhole(lb, "-ff", "%x", U, 1, 0xFFFF_FF01, 3);
    try expectWhole(lb, "DeadBeef", "%x", U, 1, 0xDEADBEEF, 8);
    try expectWhole(lb, "0", "%x", U, 1, 0, 1);
    // A width is the most bytes, the sign and the prefix among them.
    try expectWhole(lb, "123456", "%3d", I, 1, 123, 3);
    try expectWhole(lb, "-123", "%2d", I, 1, -1, 2);
    try expectWhole(lb, "  123", "%2d", I, 1, 12, 4);
    try expectWhole(lb, "0x1F", "%3i", I, 1, 1, 3);
    try expectWhole(lb, "0x1F", "%1i", I, 1, 0, 1);
    try expectWhole(lb, "0777", "%2i", I, 1, 7, 2);
    try expectWhole(lb, "ffff", "%2x", U, 1, 255, 2);
    try expectWhole(lb, "12", "%10d", I, 1, 12, 2);
    try expectWhole(lb, "12", "%0d", I, 1, 12, 2);
    // No number: the walk ends, with what was taken taken.
    try expectWhole(lb, "abc", "%d", I, 0, 0, -1);
    try expectWhole(lb, "+", "%d", I, 0, 0, -1);
    try expectWhole(lb, "-x", "%d", I, 0, 0, -1);
    try expectWhole(lb, "- 5", "%d", I, 0, 0, -1);
    try expectWhole(lb, "0x", "%x", U, 0, 0, -1);
    try expectWhole(lb, "0xg", "%i", I, 0, 0, -1);
    try expectWhole(lb, "0x1F", "%2x", U, 0, 0, -1);
    try expectWhole(lb, "-5", "%1d", I, 0, 0, -1);
    try expectWhole(lb, "9", "%o", U, 0, 0, -1);
    // No input at all.
    try expectWhole(lb, "", "%d", I, EOF, 0, -1);
    try expectWhole(lb, " \n\t ", "%d", I, EOF, 0, -1);
    try expectWhole(lb, "", "%x", U, EOF, 0, -1);

    // The lengths: each writes its own width and no more.
    try expectWhole(lb, "100", "%hhd", i8, 1, 100, 3);
    try expectWhole(lb, "300", "%hhd", i8, 1, 44, 3);
    try expectWhole(lb, "-1", "%hhu", u8, 1, 255, 2);
    try expectWhole(lb, "7f", "%hhx", u8, 1, 0x7F, 2);
    try expectWhole(lb, "-32768", "%hd", i16, 1, -32768, 6);
    try expectWhole(lb, "70000", "%hd", i16, 1, 4464, 5);
    try expectWhole(lb, "65535", "%hu", u16, 1, 65535, 5);
    try expectWhole(lb, "9223372036854775807", "%ld", c_long, 1, std.math.maxInt(c_long), 19);
    try expectWhole(lb, "-9223372036854775808", "%lld", c_longlong, 1, std.math.minInt(c_longlong), 20);
    try expectWhole(lb, "18446744073709551615", "%lu", c_ulong, 1, std.math.maxInt(c_ulong), 20);
    try expectWhole(lb, "ffffffffffffffff", "%llx", c_ulonglong, 1, std.math.maxInt(c_ulonglong), 16);
    try expectWhole(lb, "-5", "%jd", i64, 1, -5, 2);
    try expectWhole(lb, "5", "%zu", usize, 1, 5, 1);
    try expectWhole(lb, "-5", "%td", isize, 1, -5, 2);
    try expectWhole(lb, "0x7fffffffffffffff", "%li", c_long, 1, std.math.maxInt(c_long), 18);
    try expectWhole(lb, "01777777777777777777777", "%lo", c_ulong, 1, std.math.maxInt(c_ulong), 23);
    try expectWhole(lb, "12345678901", "%Ld", c_longlong, 1, 12345678901, 11);
    // Too large: the largest of its sign, cut to the width asked for;
    // every digit is taken, and errno is left alone.
    try expectWhole(lb, "99999999999999999999", "%ld", c_long, 1, std.math.maxInt(c_long), 20);
    try expectWhole(lb, "-99999999999999999999", "%ld", c_long, 1, std.math.minInt(c_long), 21);
    try expectWhole(lb, "99999999999999999999", "%lu", c_ulong, 1, std.math.maxInt(c_ulong), 20);
    try expectWhole(lb, "-99999999999999999999", "%lu", c_ulong, 1, std.math.maxInt(c_ulong), 21);
    try expectWhole(lb, "99999999999999999999", "%d", I, 1, -1, 20);
    try expectWhole(lb, "4294967296", "%d", I, 1, 0, 10);
    try expectWhole(lb, "2147483648", "%d", I, 1, -2147483648, 10);
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));

    // %p reads what printf's %p writes.
    try expectWhole(lb, "0x1234abcd", "%p", usize, 1, 0x1234abcd, 10);
    try expectWhole(lb, " ffff800000001000", "%p", usize, 1, 0xffff800000001000, 17);
    try expectWhole(lb, "(nil)", "%p", usize, 1, 0, 5);
    try expectWhole(lb, "(nil", "%p", usize, 0, 0, -1);
    try expectWhole(lb, "(null)", "%p", usize, 0, 0, -1);
    try expectWhole(lb, "", "%p", usize, EOF, 0, -1);
    try rig.deinit();
}

fn expectNumber(lb: *LibCBase, text: [*:0]const u8, comptime directive: []const u8, comptime T: type, want_count: c_int, want: T, want_taken: c_int) !void {
    errdefer std.debug.print("the input was \"{s}\", the directive \"{s}\"\n", .{ text, directive });
    var cell: extern struct { before: u64 = 0xAAAA_AAAA_AAAA_AAAA, value: T = 77.5, after: u64 align(1) = 0xBBBB_BBBB_BBBB_BBBB } = .{};
    var taken: c_int = -1;
    try testing.expectEqual(want_count, try scan(lb, text, directive ++ "%n", &.{ &cell.value, &taken }));
    const expected: T = if (want_count == 1) want else 77.5;
    if (std.math.isNan(expected)) {
        try testing.expect(std.math.isNan(cell.value));
    } else {
        // The bits: a zero's sign too.
        const Bits = std.meta.Int(.unsigned, @bitSizeOf(T));
        try testing.expectEqual(@as(Bits, @bitCast(expected)), @as(Bits, @bitCast(cell.value)));
    }
    try testing.expectEqual(@as(u64, 0xAAAA_AAAA_AAAA_AAAA), cell.before);
    try testing.expectEqual(@as(u64, 0xBBBB_BBBB_BBBB_BBBB), cell.after);
    try testing.expectEqual(want_taken, taken);
}

test "libc: scanf's floating-point numbers - every shape strtod reads, rounded once, and the beginnings that are none" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const inf32 = std.math.inf(f32);
    const inf64 = std.math.inf(f64);

    try expectNumber(lb, "3.25", "%f", f32, 1, 3.25, 4);
    try expectNumber(lb, "  -1.5e3,", "%f", f32, 1, -1500, 8);
    try expectNumber(lb, "+.5", "%f", f32, 1, 0.5, 3);
    try expectNumber(lb, "5.", "%f", f32, 1, 5, 2);
    try expectNumber(lb, "5.e1", "%f", f32, 1, 50, 4);
    try expectNumber(lb, "1E+2", "%f", f32, 1, 100, 4);
    try expectNumber(lb, "1e-2x", "%f", f32, 1, 0.01, 4);
    try expectNumber(lb, "-0", "%f", f32, 1, -0.0, 2);
    try expectNumber(lb, "12abc", "%f", f32, 1, 12, 2);
    try expectNumber(lb, "1.2.3", "%f", f32, 1, 1.2, 3);
    // The conversions are one, capitals and all.
    inline for (.{ "%a", "%A", "%e", "%E", "%F", "%g", "%G" }) |directive| try expectNumber(lb, "0.75", directive, f32, 1, 0.75, 4);
    // Hexadecimal, and the words.
    try expectNumber(lb, "0x1.8p1", "%f", f32, 1, 3, 7);
    try expectNumber(lb, "0X.8P+2", "%lf", f64, 1, 2, 7);
    try expectNumber(lb, "0x10", "%lf", f64, 1, 16, 4);
    try expectNumber(lb, "-0x1p-1074", "%lf", f64, 1, -4.9406564584124654e-324, 10);
    try expectNumber(lb, "inf", "%f", f32, 1, inf32, 3);
    try expectNumber(lb, "-INFINITY", "%lf", f64, 1, -inf64, 9);
    try expectNumber(lb, "Infx", "%lf", f64, 1, inf64, 3);
    try expectNumber(lb, "nan", "%lf", f64, 1, std.math.nan(f64), 3);
    try expectNumber(lb, "NaN(a_1)z", "%f", f32, 1, std.math.nan(f32), 8);
    try expectNumber(lb, "nanx", "%f", f32, 1, std.math.nan(f32), 3);
    // The lengths.
    try expectNumber(lb, "0.1", "%lf", f64, 1, 0.1, 3);
    try expectNumber(lb, "0.1", "%f", f32, 1, 0.1, 3);
    try expectNumber(lb, "2.5", "%Lf", c_longdouble, 1, 2.5, 3);
    try expectNumber(lb, "-1e10", "%Lg", c_longdouble, 1, -1e10, 5);
    try expectNumber(lb, "1e308", "%le", f64, 1, 1e308, 5);
    // Rounded once from the digits: a tie goes to the even float, which
    // a double in between would have decided the other way.
    try expectNumber(lb, "16777217", "%f", f32, 1, 16777216, 8);
    try expectNumber(lb, "16777219", "%f", f32, 1, 16777220, 8);
    try expectNumber(lb, "1.00000017881393432617187499", "%f", f32, 1, 1.00000011920928955078125, 28);
    try expectNumber(lb, "9007199254740993", "%lf", f64, 1, 9007199254740992, 16);
    try expectNumber(lb, "9007199254740995", "%lf", f64, 1, 9007199254740996, 16);
    // Out of range: what strtod answers, and no errno.
    try expectNumber(lb, "1e999", "%lf", f64, 1, inf64, 5);
    try expectNumber(lb, "-1e39", "%f", f32, 1, -inf32, 5);
    try expectNumber(lb, "1e-999", "%lf", f64, 1, 0, 6);
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    // A width.
    try expectNumber(lb, "3.14159", "%4f", f32, 1, 3.14, 4);
    try expectNumber(lb, "-1.5", "%2f", f32, 1, -1, 2);
    try expectNumber(lb, "1e10", "%3lf", f64, 1, 10, 3);
    try expectNumber(lb, "infinity", "%3f", f32, 1, inf32, 3);
    try expectNumber(lb, "0x1p4", "%5lf", f64, 1, 16, 5);
    // The beginning of a number that never comes: taken, and none.
    for ([_][*:0]const u8{ "1e", "1e+", "1e+x", "1.5e-", ".", "+", "-.", ".e5", "+.e", "e5", "0x", "0xg", "0x.", "0x.p1", "0x1p", "0x1p+", "in", "infin", "infinitx", "na", "n", "nan(", "nan(12", "nan(1.2)", "abc", "-" }) |text| {
        try expectNumber(lb, text, "%lf", f64, 0, 0, -1);
    }
    try expectNumber(lb, "1e10", "%2lf", f64, 0, 0, -1);
    try expectNumber(lb, "0x1", "%2f", f32, 0, 0, -1);
    try expectNumber(lb, "nan", "%2f", f32, 0, 0, -1);
    try expectNumber(lb, "", "%f", f32, EOF, 0, -1);
    try expectNumber(lb, "   ", "%lf", f64, EOF, 0, -1);

    // Many digits: past the gathering buffer's own room, into the heap.
    var long: [700:0]u8 = undefined;
    @memset(long[0..300], '0');
    long[0] = '1';
    long[300] = 0;
    try expectNumber(lb, &long, "%lf", f64, 1, 1e299, 300);
    @memset(long[0..600], '0');
    long[1] = '.';
    long[600] = '7';
    long[601] = 'e';
    long[602] = '6';
    long[603] = '0';
    long[604] = '0';
    long[605] = ';';
    long[606] = 0;
    try expectNumber(lb, &long, "%lf", f64, 1, 7e1, 605);
    try rig.deinit();
}

test "libc: scanf's bytes and strings - %c, %s, scansets, widths, and wide characters from UTF-8" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var a: [16]u8 = @splat('#');
    var b: [16]u8 = @splat('#');
    var n: c_int = -1;

    try testing.expectEqual(@as(c_int, 2), try scan(lb, "hello  world", "%s %s%n", &.{ &a, &b, &n }));
    try testing.expectEqualSlices(u8, "hello\x00#", a[0..7]);
    try testing.expectEqualSlices(u8, "world\x00#", b[0..7]);
    try testing.expectEqual(@as(c_int, 12), n);
    // White space before a string is passed over; a width cuts it.
    a = @splat('#');
    b = @splat('#');
    try testing.expectEqual(@as(c_int, 2), try scan(lb, " \t\nabcdefgh ", "%5s%s", &.{ &a, &b }));
    try testing.expectEqualSlices(u8, "abcde\x00#", a[0..7]);
    try testing.expectEqualSlices(u8, "fgh\x00#", b[0..5]);
    try testing.expectEqual(EOF, try scan(lb, "   ", "%s", &.{&a}));
    try testing.expectEqual(EOF, try scan(lb, "", "%s", &.{&a}));

    // %c: no white space passed over, no NUL, exactly the width.
    a = @splat('#');
    try testing.expectEqual(@as(c_int, 1), try scan(lb, " x", "%c", &.{&a}));
    try testing.expectEqualSlices(u8, " #", a[0..2]);
    try testing.expectEqual(@as(c_int, 1), try scan(lb, " x", " %c", &.{&a}));
    try testing.expectEqualSlices(u8, "x#", a[0..2]);
    b = @splat('#');
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "abcdef", "%3c%2c%n", &.{ &a, &b, &n }));
    try testing.expectEqualSlices(u8, "abc#", a[0..4]);
    try testing.expectEqualSlices(u8, "de#", b[0..3]);
    try testing.expectEqual(@as(c_int, 5), n);
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "a\nb", "%*c%c", &.{&a}));
    try testing.expectEqual(@as(u8, '\n'), a[0]);
    // Fewer bytes than the width are no item.
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "ab", "%3c", &.{&a}));
    try testing.expectEqual(EOF, try scan(lb, "", "%c", &.{&a}));

    // Scansets.
    const sets = [_]struct { text: [*:0]const u8, format: [*:0]const u8, count: c_int, want: []const u8 }{
        .{ .text = "abcXYZ", .format = "%[a-z]", .count = 1, .want = "abc" },
        .{ .text = "abcXYZ", .format = "%[^A-Z]", .count = 1, .want = "abc" },
        .{ .text = "one,two", .format = "%[^,]", .count = 1, .want = "one" },
        .{ .text = "  two", .format = "%[ ]", .count = 1, .want = "  " },
        .{ .text = "]x]]y", .format = "%[]x]", .count = 1, .want = "]x]]" },
        .{ .text = "ab]c", .format = "%[^]]", .count = 1, .want = "ab" },
        .{ .text = "a-b-c", .format = "%[a-]", .count = 1, .want = "a-" },
        .{ .text = "-a-b", .format = "%[-a]", .count = 1, .want = "-a-" },
        .{ .text = "a^b", .format = "%[a^]", .count = 1, .want = "a^" },
        .{ .text = "DeadBeef!", .format = "%[0-9a-fA-F]", .count = 1, .want = "DeadBeef" },
        .{ .text = "x9y-z", .format = "%[x-z0-9]", .count = 1, .want = "x9y" },
        .{ .text = "zamz", .format = "%[z-a]", .count = 1, .want = "za" },
        .{ .text = "aaaa", .format = "%2[a]", .count = 1, .want = "aa" },
        .{ .text = "\xc3\xa9\xc3\xa9!", .format = "%[\xc3\xa9]", .count = 1, .want = "\xc3\xa9\xc3\xa9" },
        .{ .text = "a b\tc\nd", .format = "%[^\n]", .count = 1, .want = "a b\tc" },
        .{ .text = "b", .format = "%[a]", .count = 0, .want = "" },
        .{ .text = " a", .format = "%[a]", .count = 0, .want = "" },
        .{ .text = "", .format = "%[a]", .count = EOF, .want = "" },
        .{ .text = "abc", .format = "%[abc", .count = 0, .want = "" },
        .{ .text = "abc", .format = "%[", .count = 0, .want = "" },
        .{ .text = "abc", .format = "%[^", .count = 0, .want = "" },
        .{ .text = "abc", .format = "%[]", .count = 0, .want = "" },
    };
    for (sets) |one| {
        a = @splat('#');
        try testing.expectEqual(one.count, try scan(lb, one.text, one.format, &.{&a}));
        if (one.count == 1) {
            try testing.expectEqualSlices(u8, one.want, a[0..one.want.len]);
            try testing.expectEqual(@as(u8, 0), a[one.want.len]);
            try testing.expectEqual(@as(u8, '#'), a[one.want.len + 1]);
        } else {
            try testing.expectEqual(@as(u8, '#'), a[0]);
        }
    }
    a = @splat('#');
    b = @splat('#');
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "key = some value\n", "%[^ =] = %[^\n]", &.{ &a, &b }));
    try testing.expectEqualSlices(u8, "key\x00", a[0..4]);
    try testing.expectEqualSlices(u8, "some value\x00", b[0..11]);

    // With `l`: wide characters, read from UTF-8; the width counts bytes.
    var wide: [8]W = @splat(0xAAAA);
    var more: [8]W = @splat(0xAAAA);
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "h\xc3\xa9llo  w\xc3\xb6rld\xe2\x82\xac", "%ls %ls%n", &.{ &wide, &more, &n }));
    try testing.expectEqualSlices(W, &.{ 'h', 0xE9, 'l', 'l', 'o', 0, 0xAAAA }, wide[0..7]);
    try testing.expectEqualSlices(W, &.{ 'w', 0xF6, 'r', 'l', 'd', 0x20AC, 0, 0xAAAA }, &more);
    try testing.expectEqual(@as(c_int, 17), n);
    wide = @splat(0xAAAA);
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "\xf0\x9f\x98\x80!", "%4lc", &.{&wide}));
    try testing.expectEqualSlices(W, &.{ 0x1F600, 0xAAAA }, wide[0..2]);
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "ab", "%lc", &.{&wide}));
    try testing.expectEqualSlices(W, &.{ 'a', 0xAAAA }, wide[0..2]);
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "a\xc3\xa9b", "%4lc", &.{&wide}));
    try testing.expectEqualSlices(W, &.{ 'a', 0xE9, 'b', 0xAAAA }, wide[0..4]);
    wide = @splat(0xAAAA);
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "w\xc3\xb6rld x", "%l[^ ]", &.{&wide}));
    try testing.expectEqualSlices(W, &.{ 'w', 0xF6, 'r', 'l', 'd', 0, 0xAAAA }, wide[0..7]);
    wide = @splat(0xAAAA);
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "ab\xe2\x82\xacz", "%5ls", &.{&wide}));
    try testing.expectEqualSlices(W, &.{ 'a', 'b', 0x20AC, 0, 0xAAAA }, wide[0..5]);
    // An item that ends inside a character, and bytes that are none:
    // the input failed.
    _ = takeErrno(lb);
    for ([_]struct { text: [*:0]const u8, format: [*:0]const u8 }{
        .{ .text = "\xc3\xa9", .format = "%lc" },
        .{ .text = "ab\xe2\x82\xacz", .format = "%4ls" },
        .{ .text = "\xff", .format = "%ls" },
        .{ .text = "a\xc0\x80", .format = "%ls" },
        .{ .text = "\xed\xa0\x80", .format = "%3lc" },
        .{ .text = "ab\xe2\x82", .format = "%l[^,]" },
        .{ .text = "\xe2\x82 x", .format = "%ls" },
    }) |one| {
        try testing.expectEqual(EOF, try scan(lb, one.text, one.format, &.{&wide}));
        try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    }
    // After an item was stored the answer is their count.
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "5 \xff", "%d %ls", &.{ &n, &wide }));
    try testing.expectEqual(libc.EILSEQ, takeErrno(lb));
    try rig.deinit();
}

test "libc: scanf's walk - literals, white space, %n, %%, *, and the answer when it ends early" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var x: c_int = -1;
    var y: c_int = -1;
    var z: c_int = -1;
    var n: c_int = -1;
    var text: [16]u8 = @splat('#');

    // Bytes of the format must be the input's.
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "a=5", "a=%d", &.{&x}));
    try testing.expectEqual(@as(c_int, 5), x);
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "a 5", "a=%d", &.{&x}));
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "x=5", "a=%d", &.{&x}));
    try testing.expectEqual(@as(c_int, 3), try scan(lb, "12:34:56", "%d:%d:%d", &.{ &x, &y, &z }));
    try testing.expectEqual(@as(c_int, 56), z);
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "12:34-56", "%d:%d:%d", &.{ &x, &y, &z }));
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "12;34", "%d:%d", &.{ &x, &y }));
    // White space in the format is any white space of the input, none
    // as well; a number passes over what stands before it anyway.
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "1 \n\t 2", "%d %d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "1 2", "%d%d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "1,2", "%d , %d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "1  ,  2", "%d , %d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "1 ,2", "%d,%d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "  1 2  ", " \n %d \t %d \n ", &.{ &x, &y }));
    // %%: a percent sign, white space before it passed over.
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "50%, 7", "%d%%, %d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "50  % 7", "%d%% %d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "50x 7", "%d%% %d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 7), y);

    // The input's end before the first item is EOF; after it, the count.
    try testing.expectEqual(EOF, try scan(lb, "", "%d", &.{&x}));
    try testing.expectEqual(EOF, try scan(lb, "", "a", &.{}));
    try testing.expectEqual(EOF, try scan(lb, "  ", " a", &.{}));
    try testing.expectEqual(EOF, try scan(lb, "a", "a%d", &.{&x}));
    try testing.expectEqual(EOF, try scan(lb, "", "%%", &.{}));
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "1", "%d %d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "1 ", "%d %d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "1", "%d,", &.{&x}));
    // A format of nothing, or of white space, asks for nothing.
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "", "", &.{}));
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "", " \n", &.{}));
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "abc", "", &.{}));
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "abc", "abc", &.{}));
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "abc", "abd", &.{}));

    // `*`: read, not stored, not counted, no argument asked.
    x = -1;
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "1 2 three 4.5 x", "%*d %d %*s %*f %*c%n", &.{ &x, &n }));
    try testing.expectEqual(@as(c_int, 2), x);
    try testing.expectEqual(@as(c_int, 15), n);
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "5", "%*d", &.{}));
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "x", "%*d", &.{}));
    try testing.expectEqual(EOF, try scan(lb, "", "%*d", &.{}));
    // Nothing was stored when the input ended: EOF, as glibc and musl
    // answer it.
    try testing.expectEqual(EOF, try scan(lb, "5", "%*d%d", &.{&x}));
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "12345", "%2d%*2d%d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 12), x);
    try testing.expectEqual(@as(c_int, 5), y);

    // %n: the bytes taken so far, in the type the length names; not
    // counted, and not reached after a directive that failed.
    var first: c_int = -1;
    var second: c_long = -1;
    var third: i8 = -1;
    var fourth: i16 = -1;
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "abc  def ", "%n%s%ln %s%hhn %hn", &.{ &first, &text, &second, &text, &third, &fourth }));
    try testing.expectEqual(@as(c_int, 0), first);
    try testing.expectEqual(@as(c_long, 3), second);
    try testing.expectEqual(@as(i8, 8), third);
    try testing.expectEqual(@as(i16, 9), fourth);
    n = -1;
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "7 x", "%d %d%n", &.{ &x, &y, &n }));
    try testing.expectEqual(@as(c_int, -1), n);
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "", "%n", &.{&n}));
    try testing.expectEqual(@as(c_int, 0), n);
    try testing.expectEqual(@as(c_int, 0), try scan(lb, "abc", "%*n", &.{}));

    // A null pointer is stored nothing, and its item counts.
    y = -1;
    try testing.expectEqual(@as(c_int, 3), try scan(lb, "5 six 7", "%d %s %d", &.{ null, null, &y }));
    try testing.expectEqual(@as(c_int, 7), y);
    // What is no directive ends the walk.
    for ([_][*:0]const u8{ "%y", "%", "%5", "%l", "%hh", "%*", "%md", "%1$d", "%-d", "% d" }) |format| {
        try testing.expectEqual(@as(c_int, 0), try scan(lb, "5", format, &.{ &x, &y }));
    }
    try testing.expectEqual(@as(c_int, 1), try scan(lb, "5 6", "%d %y %d", &.{ &x, &y }));

    // A few lines as programs read them.
    var name: [16]u8 = @splat('#');
    var price: f64 = 0;
    var flag: u8 = 0;
    try testing.expectEqual(@as(c_int, 4), try scan(lb, "item: widget  qty=12 price=$3.75 [Y]", "item: %15s qty=%d price=$%lf [%c]", &.{ &name, &x, &price, &flag }));
    try testing.expectEqualSlices(u8, "widget\x00", name[0..7]);
    try testing.expectEqual(@as(c_int, 12), x);
    try testing.expectEqual(@as(f64, 3.75), price);
    try testing.expectEqual(@as(u8, 'Y'), flag);
    var red: u8 = 0;
    var green: u8 = 0;
    var blue: u8 = 0;
    try testing.expectEqual(@as(c_int, 3), try scan(lb, "#1a2B3c", "#%2hhx%2hhx%2hhx", &.{ &red, &green, &blue }));
    try testing.expectEqualSlices(u8, &.{ 0x1A, 0x2B, 0x3C }, &.{ red, green, blue });
    var major: c_int = 0;
    var minor: c_int = 0;
    try testing.expectEqual(@as(c_int, 2), try scan(lb, "Lua 5.4", "%*s %d.%d", &.{ &major, &minor }));
    try testing.expectEqual(@as(c_int, 5), major);
    try testing.expectEqual(@as(c_int, 4), minor);
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try rig.deinit();
}

fn putFile(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_NEWFILE) orelse return error.NoFile;
    const written = rig.dl.Write(file, bytes.ptr, @intCast(bytes.len));
    try testing.expect(rig.dl.Close(file));
    try testing.expectEqual(@as(isize, @intCast(bytes.len)), written);
}

test "libc: scanf from a stream leaves the one byte it looked at, and marks the end" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try putFile(&rig, "WORK:input", "42 abc\n0xg 1e+x 3.5\n-7rest");
    const f = lb.fopen("WORK:input", "r") orelse return error.NoStream;
    var x: c_int = -1;
    var text: [16]u8 = @splat('#');
    var number: f32 = 0;

    try testing.expectEqual(@as(c_int, 1), try scanStream(lb, f, "%d", &.{&x}));
    try testing.expectEqual(@as(c_int, 42), x);
    // The space behind the number was looked at and is still to come.
    try testing.expectEqual(@as(c_long, 2), lb.ftell(f));
    try testing.expectEqual(@as(c_int, ' '), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 1), try scanStream(lb, f, "%s", &.{&text}));
    try testing.expectEqualSlices(u8, "abc\x00", text[0..4]);
    try testing.expectEqual(@as(c_int, '\n'), lb.fgetc(f));
    // "0x" is taken before the g shows that no number comes.
    try testing.expectEqual(@as(c_int, 0), try scanStream(lb, f, "%x", &.{&x}));
    try testing.expectEqual(@as(c_int, 'g'), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 0), try scanStream(lb, f, "%f", &.{&number}));
    try testing.expectEqual(@as(c_int, 'x'), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 1), try scanStream(lb, f, "%f", &.{&number}));
    try testing.expectEqual(@as(f32, 3.5), number);
    // White space at a format's end reads on to what is none.
    try testing.expectEqual(@as(c_int, 0), try scanStream(lb, f, " ", &.{}));
    try testing.expectEqual(@as(c_int, '-'), lb.fgetc(f));
    // A byte pushed back is read first.
    try testing.expectEqual(@as(c_int, '9'), lb.ungetc('9', f));
    try testing.expectEqual(@as(c_int, 2), try scanStream(lb, f, "%d%s", &.{ &x, &text }));
    try testing.expectEqual(@as(c_int, 97), x);
    try testing.expectEqualSlices(u8, "rest\x00", text[0..5]);
    // The end was looked at: the mark is set, and the next call says EOF.
    try testing.expect(lb.feof(f) != 0);
    try testing.expectEqual(EOF, try scanStream(lb, f, "%d", &.{&x}));
    try testing.expectEqual(EOF, try scanStream(lb, f, " %c", &.{&text}));
    try testing.expectEqual(@as(c_int, 0), try scanStream(lb, f, " ", &.{}));
    try testing.expectEqual(@as(c_int, 0), lb.ferror(f));
    // Back at the start it is all there again.
    lb.rewind(f);
    var words: [3][16]u8 = undefined;
    try testing.expectEqual(@as(c_int, 4), try scanStream(lb, f, "%d %s %s %s", &.{ &x, &words[0], &words[1], &words[2] }));
    try testing.expectEqualSlices(u8, "1e+x\x00", words[2][0..5]);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));

    // A stream that may not be read: EOF, EBADF, and no argument asked.
    const w = lb.fopen("WORK:output", "w") orelse return error.NoStream;
    _ = takeErrno(lb);
    var pointers = Pointers{ .list = &.{&x} };
    try testing.expectEqual(EOF, lb.libc_scan_stream(w, "%d", &pointers.arguments));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expectEqual(@as(usize, 0), pointers.asked);
    try testing.expect(lb.ferror(w) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(w));

    // The standard input, a line at a time as a program asks.
    try putFile(&rig, "WORK:typed", "12 34\nname\n");
    const in = rig.dl.Open("WORK:typed", dos.MODE_OLDFILE) orelse return error.NoFile;
    rig.proc.cis = in;
    const other = try rig.open();
    const stdin = other.libc_stream(0).?;
    var y: c_int = -1;
    try testing.expectEqual(@as(c_int, 2), try scanStream(other, stdin, "%d%d", &.{ &x, &y }));
    try testing.expectEqual(@as(c_int, 34), y);
    try testing.expectEqual(@as(c_int, '\n'), other.fgetc(stdin));
    try testing.expectEqualStrings("name\n", std.mem.span(other.fgets(&text, text.len, stdin).?));
    try testing.expectEqual(EOF, try scanStream(other, stdin, "%d", &.{&x}));
    @import("host_rom").exec.SysBase.iface().CloseLibrary(other.lib());
    rig.proc.cis = null;
    try testing.expect(rig.dl.Close(in));
    try rig.deinit();
}
