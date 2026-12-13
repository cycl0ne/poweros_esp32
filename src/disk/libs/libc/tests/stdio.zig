// SPDX-License-Identifier: MIT
//! Host tests of libc.library's `stdio/` calls, through the jump table:
//! streams on files of the rig's RAM disk - written, read back, added
//! to, moved in, pushed back into, refused the way they were not opened
//! for -, the standard streams of a process that has them and of one
//! that has none, and printf's formats against the text glibc makes of
//! them (the tables below are its output, taken on the build's Linux
//! host).

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const rig_zig = @import("rig.zig");
const Rig = rig_zig.Rig;
const LibCBase = rig_zig.LibCBase;

const testing = std.testing;

// --- what the tests stand on ---------------------------------------------------

fn hostSys() *sdk.interface.exec.ExecBase {
    return @import("host_rom").exec.SysBase.iface();
}

/// A file made through dos, beside the library.
fn putFile(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_NEWFILE) orelse return error.NoFile;
    const written = rig.dl.Write(file, bytes.ptr, @intCast(bytes.len));
    try testing.expect(rig.dl.Close(file));
    try testing.expectEqual(@as(isize, @intCast(bytes.len)), written);
}

/// What a file holds, read through dos, beside the library.
fn expectFile(rig: *Rig, name: [*:0]const u8, want: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    var buffer: [1024]u8 = undefined;
    const count = rig.dl.Read(file, &buffer, buffer.len);
    try testing.expect(rig.dl.Close(file));
    try testing.expect(count >= 0);
    try testing.expectEqualStrings(want, buffer[0..@intCast(count)]);
}

/// errno, read and cleared.
fn takeErrno(lb: *LibCBase) c_int {
    const code = lb.libc_errno().*;
    lb.libc_errno().* = 0;
    return code;
}

/// One argument of a format, and the kind the format is to ask it as.
const Arg = struct { kind: c_int, value: libc.Value };

fn int(value: i64) Arg {
    return .{ .kind = libc.ARG_INT, .value = .{ .integer = value } };
}
fn uint(value: u64) Arg {
    return .{ .kind = libc.ARG_UINT, .value = .{ .unsigned = value } };
}
fn long(value: i64) Arg {
    return .{ .kind = libc.ARG_LONG, .value = .{ .integer = value } };
}
fn ulong(value: u64) Arg {
    return .{ .kind = libc.ARG_ULONG, .value = .{ .unsigned = value } };
}
fn dbl(value: f64) Arg {
    return .{ .kind = libc.ARG_DOUBLE, .value = .{ .number = value } };
}
fn ldbl(value: f64) Arg {
    return .{ .kind = libc.ARG_LONG_DOUBLE, .value = .{ .number = value } };
}
fn ptr(address: usize) Arg {
    return .{ .kind = libc.ARG_POINTER, .value = .{ .pointer = @ptrFromInt(address) } };
}
fn str(text: [*:0]const u8) Arg {
    return .{ .kind = libc.ARG_POINTER, .value = .{ .pointer = @constCast(text) } };
}
fn at(where: *anyopaque) Arg {
    return .{ .kind = libc.ARG_POINTER, .value = .{ .pointer = where } };
}

const inf = std.math.inf(f64);
const nan = std.math.nan(f64);
const minus_nan: f64 = @bitCast(@as(u64, 0xFFF8_0000_0000_0000));
const minus_zero: f64 = @bitCast(@as(u64, 0x8000_0000_0000_0000));

/// A format's arguments from an array: `sdk.libc.Arguments` as a test
/// has it. It notes an argument asked as another kind than the test
/// named, and one asked that is not there.
const List = struct {
    arguments: libc.Arguments = .{ .next = next },
    args: []const Arg,
    asked: usize = 0,
    wrong: bool = false,

    fn next(arguments: *libc.Arguments, kind: c_int, value: *libc.Value) callconv(.c) void {
        const list: *List = @fieldParentPtr("arguments", arguments);
        value.* = .{ .unsigned = 0 };
        if (list.asked < list.args.len) {
            value.* = list.args[list.asked].value;
            if (list.args[list.asked].kind != kind) list.wrong = true;
        } else {
            list.wrong = true;
        }
        list.asked += 1;
    }
};

/// A format, its arguments and the text they make.
const Case = struct { want: []const u8, format: [*:0]const u8, args: []const Arg };

/// The text `libc_print_buffer` makes is `want`, its answer `want`'s
/// length, and every argument was asked once, as its kind.
fn expectText(lb: *LibCBase, want: []const u8, format: [*:0]const u8, args: []const Arg) !void {
    errdefer std.debug.print("the format was \"{s}\"\n", .{format});
    var list = List{ .args = args };
    var buffer: [1100]u8 = undefined;
    const length = lb.libc_print_buffer(&buffer, buffer.len, format, &list.arguments);
    try testing.expect(length >= 0 and length < buffer.len);
    try testing.expectEqualStrings(want, buffer[0..@intCast(length)]);
    try testing.expectEqual(@as(u8, 0), buffer[@intCast(length)]);
    try testing.expect(!list.wrong);
    try testing.expectEqual(args.len, list.asked);
}

fn expectCases(lb: *LibCBase, cases: []const Case) !void {
    for (cases) |case| try expectText(lb, case.want, case.format, case.args);
}

// --- glibc's text for whole numbers, bytes, strings and pointers -----------------

const whole_cases = [_]Case{
    .{ .want = "plain text", .format = "plain text", .args = &.{} },
    .{ .want = "", .format = "", .args = &.{} },
    .{ .want = "100%", .format = "100%%", .args = &.{} },
    .{ .want = "%d", .format = "%%d", .args = &.{} },
    .{ .want = "0", .format = "%d", .args = &.{int(0)} },
    .{ .want = "42", .format = "%d", .args = &.{int(42)} },
    .{ .want = "-42", .format = "%d", .args = &.{int(-42)} },
    .{ .want = "2147483647", .format = "%d", .args = &.{int(2147483647)} },
    .{ .want = "-2147483648", .format = "%d", .args = &.{int(-2147483648)} },
    .{ .want = "-7", .format = "%i", .args = &.{int(-7)} },
    .{ .want = "   42", .format = "%5d", .args = &.{int(42)} },
    .{ .want = "42   |", .format = "%-5d|", .args = &.{int(42)} },
    .{ .want = "00042", .format = "%05d", .args = &.{int(42)} },
    .{ .want = "-0042", .format = "%05d", .args = &.{int(-42)} },
    .{ .want = "+42", .format = "%+d", .args = &.{int(42)} },
    .{ .want = "-42", .format = "%+d", .args = &.{int(-42)} },
    .{ .want = " 42", .format = "% d", .args = &.{int(42)} },
    .{ .want = "-42", .format = "% d", .args = &.{int(-42)} },
    .{ .want = "+0042", .format = "%+05d", .args = &.{int(42)} },
    .{ .want = " 0042", .format = "% 05d", .args = &.{int(42)} },
    .{ .want = "007", .format = "%.3d", .args = &.{int(7)} },
    .{ .want = "-007", .format = "%.3d", .args = &.{int(-7)} },
    .{ .want = "     007", .format = "%8.3d", .args = &.{int(7)} },
    .{ .want = "007     |", .format = "%-8.3d|", .args = &.{int(7)} },
    .{ .want = "     007", .format = "%08.3d", .args = &.{int(7)} },
    .{ .want = "+007", .format = "%+.3d", .args = &.{int(7)} },
    .{ .want = "", .format = "%.0d", .args = &.{int(0)} },
    .{ .want = "     |", .format = "%5.0d|", .args = &.{int(0)} },
    .{ .want = "+", .format = "%+.0d", .args = &.{int(0)} },
    .{ .want = "5", .format = "%.0d", .args = &.{int(5)} },
    .{ .want = "", .format = "%.d", .args = &.{int(0)} },
    .{ .want = "42   |", .format = "%-05d|", .args = &.{int(42)} },
    .{ .want = "12345", .format = "%1d", .args = &.{int(12345)} },
    .{ .want = "0", .format = "%u", .args = &.{uint(0)} },
    .{ .want = "4294967295", .format = "%u", .args = &.{uint(4294967295)} },
    .{ .want = "   42", .format = "%5u", .args = &.{uint(42)} },
    .{ .want = "42   |", .format = "%-5u|", .args = &.{uint(42)} },
    .{ .want = "00042", .format = "%05u", .args = &.{uint(42)} },
    .{ .want = "0042", .format = "%.4u", .args = &.{uint(42)} },
    .{ .want = "10", .format = "%o", .args = &.{uint(8)} },
    .{ .want = "010", .format = "%#o", .args = &.{uint(8)} },
    .{ .want = "0", .format = "%#o", .args = &.{uint(0)} },
    .{ .want = "0", .format = "%#.0o", .args = &.{uint(0)} },
    .{ .want = "", .format = "%.0o", .args = &.{uint(0)} },
    .{ .want = "  010", .format = "%#5o", .args = &.{uint(8)} },
    .{ .want = "010", .format = "%#.3o", .args = &.{uint(8)} },
    .{ .want = "010", .format = "%#.2o", .args = &.{uint(8)} },
    .{ .want = "00010", .format = "%#05o", .args = &.{uint(8)} },
    .{ .want = "37777777777", .format = "%o", .args = &.{uint(4294967295)} },
    .{ .want = "ff", .format = "%x", .args = &.{uint(255)} },
    .{ .want = "FF", .format = "%X", .args = &.{uint(255)} },
    .{ .want = "0xff", .format = "%#x", .args = &.{uint(255)} },
    .{ .want = "0XFF", .format = "%#X", .args = &.{uint(255)} },
    .{ .want = "0", .format = "%#x", .args = &.{uint(0)} },
    .{ .want = "0", .format = "%x", .args = &.{uint(0)} },
    .{ .want = "", .format = "%.0x", .args = &.{uint(0)} },
    .{ .want = "", .format = "%#.0x", .args = &.{uint(0)} },
    .{ .want = "0x000000ff", .format = "%#010x", .args = &.{uint(255)} },
    .{ .want = "0xff      |", .format = "%#-10x|", .args = &.{uint(255)} },
    .{ .want = "      0xff", .format = "%#10x", .args = &.{uint(255)} },
    .{ .want = "000ff", .format = "%.5x", .args = &.{uint(255)} },
    .{ .want = "0x000ff", .format = "%#.5x", .args = &.{uint(255)} },
    .{ .want = "   0x000ff", .format = "%#10.5x", .args = &.{uint(255)} },
    .{ .want = "deadbeef", .format = "%x", .args = &.{uint(3735928559)} },
    .{ .want = "DEADBEEF", .format = "%X", .args = &.{uint(3735928559)} },
    .{ .want = "0000BEEF", .format = "%08X", .args = &.{uint(48879)} },
    .{ .want = "44", .format = "%hhd", .args = &.{int(300)} },
    .{ .want = "-56", .format = "%hhd", .args = &.{int(200)} },
    .{ .want = "127", .format = "%hhd", .args = &.{int(-129)} },
    .{ .want = "127", .format = "%hhi", .args = &.{int(127)} },
    .{ .want = "44", .format = "%hhu", .args = &.{uint(300)} },
    .{ .want = "255", .format = "%hhu", .args = &.{uint(255)} },
    .{ .want = "f1", .format = "%hhx", .args = &.{uint(4294967281)} },
    .{ .want = "377", .format = "%hho", .args = &.{uint(511)} },
    .{ .want = "4464", .format = "%hd", .args = &.{int(70000)} },
    .{ .want = "-32768", .format = "%hd", .args = &.{int(32768)} },
    .{ .want = "32767", .format = "%hd", .args = &.{int(-32769)} },
    .{ .want = "4464", .format = "%hu", .args = &.{uint(70000)} },
    .{ .want = "ffff", .format = "%hx", .args = &.{uint(4294967295)} },
    .{ .want = "0x2345", .format = "%#hx", .args = &.{uint(74565)} },
    .{ .want = "0", .format = "%ld", .args = &.{long(0)} },
    .{ .want = "9223372036854775807", .format = "%ld", .args = &.{long(9223372036854775807)} },
    .{ .want = "-9223372036854775808", .format = "%ld", .args = &.{long(-9223372036854775808)} },
    .{ .want = "-1", .format = "%li", .args = &.{long(-1)} },
    .{ .want = "18446744073709551615", .format = "%lu", .args = &.{ulong(18446744073709551615)} },
    .{ .want = "-9223372036854775808", .format = "%lld", .args = &.{long(-9223372036854775808)} },
    .{ .want = "18446744073709551615", .format = "%llu", .args = &.{ulong(18446744073709551615)} },
    .{ .want = "ffffffffffffffff", .format = "%lx", .args = &.{ulong(18446744073709551615)} },
    .{ .want = "123456789ABCDEF", .format = "%llX", .args = &.{ulong(81985529216486895)} },
    .{ .want = "1777777777777777777777", .format = "%lo", .args = &.{ulong(18446744073709551615)} },
    .{ .want = "01777777777777777777777", .format = "%#lo", .args = &.{ulong(18446744073709551615)} },
    .{ .want = "0x100000000", .format = "%#lx", .args = &.{ulong(4294967296)} },
    .{ .want = "-9000000000", .format = "%jd", .args = &.{long(-9000000000)} },
    .{ .want = "9000000000", .format = "%ju", .args = &.{ulong(9000000000)} },
    .{ .want = "12345678901", .format = "%zu", .args = &.{ulong(12345678901)} },
    .{ .want = "-5", .format = "%zd", .args = &.{long(-5)} },
    .{ .want = "-12345678901", .format = "%td", .args = &.{long(-12345678901)} },
    .{ .want = "ff", .format = "%jx", .args = &.{ulong(255)} },
    .{ .want = "+5000000000", .format = "%+ld", .args = &.{long(5000000000)} },
    .{ .want = "     -9223372036854775808|", .format = "%25ld|", .args = &.{long(-9223372036854775808)} },
    .{ .want = "-9223372036854775808     |", .format = "%-25ld|", .args = &.{long(-9223372036854775808)} },
    .{ .want = "-000009223372036854775808", .format = "%025ld", .args = &.{long(-9223372036854775808)} },
    .{ .want = "-0000009223372036854775808", .format = "%.25ld", .args = &.{long(-9223372036854775808)} },
    .{ .want = "   42", .format = "%*d", .args = &.{ int(5), int(42) } },
    .{ .want = "42   |", .format = "%*d|", .args = &.{ int(-5), int(42) } },
    .{ .want = "007", .format = "%.*d", .args = &.{ int(3), int(7) } },
    .{ .want = "7", .format = "%.*d", .args = &.{ int(-1), int(7) } },
    .{ .want = "", .format = "%.*d", .args = &.{ int(0), int(0) } },
    .{ .want = "-00042", .format = "%0*d", .args = &.{ int(6), int(-42) } },
    .{ .want = "     007", .format = "%*.*d", .args = &.{ int(8), int(3), int(7) } },
    .{ .want = "007     |", .format = "%*.*d|", .args = &.{ int(-8), int(3), int(7) } },
    .{ .want = "       7", .format = "%*.*d", .args = &.{ int(8), int(-3), int(7) } },
    .{ .want = "00000007", .format = "%0*.*d", .args = &.{ int(8), int(-3), int(7) } },
    .{ .want = "A", .format = "%c", .args = &.{int(65)} },
    .{ .want = "    A", .format = "%5c", .args = &.{int(65)} },
    .{ .want = "A    |", .format = "%-5c|", .args = &.{int(65)} },
    .{ .want = "A", .format = "%c", .args = &.{int(321)} },
    .{ .want = "  x", .format = "%*c", .args = &.{ int(3), int(120) } },
    .{ .want = "A", .format = "%lc", .args = &.{int(65)} },
    .{ .want = "hello", .format = "%s", .args = &.{str("hello")} },
    .{ .want = "", .format = "%s", .args = &.{str("")} },
    .{ .want = "     hello", .format = "%10s", .args = &.{str("hello")} },
    .{ .want = "hello     |", .format = "%-10s|", .args = &.{str("hello")} },
    .{ .want = "hel", .format = "%.3s", .args = &.{str("hello")} },
    .{ .want = "       hel", .format = "%10.3s", .args = &.{str("hello")} },
    .{ .want = "hel       |", .format = "%-10.3s|", .args = &.{str("hello")} },
    .{ .want = "", .format = "%.0s", .args = &.{str("hello")} },
    .{ .want = "hello", .format = "%.10s", .args = &.{str("hello")} },
    .{ .want = "hello", .format = "%2s", .args = &.{str("hello")} },
    .{ .want = "     abc", .format = "%*s", .args = &.{ int(8), str("abc") } },
    .{ .want = "abc     |", .format = "%*s|", .args = &.{ int(-8), str("abc") } },
    .{ .want = "ab", .format = "%.*s", .args = &.{ int(2), str("abc") } },
    .{ .want = "abc", .format = "%.*s", .args = &.{ int(-1), str("abc") } },
    .{ .want = "0x1234", .format = "%p", .args = &.{ptr(0x1234)} },
    .{ .want = "0xdeadbeefcafe", .format = "%p", .args = &.{ptr(0xdeadbeefcafe)} },
    .{ .want = "(nil)", .format = "%p", .args = &.{ptr(0x0)} },
    .{ .want = "    0x1234", .format = "%10p", .args = &.{ptr(0x1234)} },
    .{ .want = "0x1234    |", .format = "%-10p|", .args = &.{ptr(0x1234)} },
    .{ .want = "     (nil)", .format = "%10p", .args = &.{ptr(0x0)} },
    .{ .want = "(nil)     |", .format = "%-10p|", .args = &.{ptr(0x0)} },
};

// --- glibc's text for floating-point numbers --------------------------------------

const float_cases = [_]Case{
    .{ .want = "0.000000", .format = "%f", .args = &.{dbl(0x0p+0)} },
    .{ .want = "-0.000000", .format = "%f", .args = &.{dbl(minus_zero)} },
    .{ .want = "1.000000", .format = "%f", .args = &.{dbl(0x1p+0)} },
    .{ .want = "-1.000000", .format = "%f", .args = &.{dbl(-0x1p+0)} },
    .{ .want = "0.500000", .format = "%f", .args = &.{dbl(0x1p-1)} },
    .{ .want = "3.141593", .format = "%f", .args = &.{dbl(0x1.921fb54442d11p+1)} },
    .{ .want = "1000000000000000.000000", .format = "%f", .args = &.{dbl(0x1.c6bf52634p+49)} },
    .{ .want = "10000000000000000000000.000000", .format = "%f", .args = &.{dbl(0x1.0f0cf064dd592p+73)} },
    .{ .want = "99999999999999991611392.000000", .format = "%f", .args = &.{dbl(0x1.52d02c7e14af6p+76)} },
    .{ .want = "123456789.123457", .format = "%f", .args = &.{dbl(0x1.d6f34547e6b75p+26)} },
    .{ .want = "0", .format = "%.0f", .args = &.{dbl(0x1p-1)} },
    .{ .want = "2", .format = "%.0f", .args = &.{dbl(0x1.8p+0)} },
    .{ .want = "2", .format = "%.0f", .args = &.{dbl(0x1.4p+1)} },
    .{ .want = "4", .format = "%.0f", .args = &.{dbl(0x1.cp+1)} },
    .{ .want = "0", .format = "%.0f", .args = &.{dbl(0x1.fffffffffffffp-2)} },
    .{ .want = "1", .format = "%.0f", .args = &.{dbl(0x1.0000000000001p-1)} },
    .{ .want = "2.", .format = "%#.0f", .args = &.{dbl(0x1.4p+1)} },
    .{ .want = "0", .format = "%.0f", .args = &.{dbl(0x0p+0)} },
    .{ .want = "100000000000000000000", .format = "%.0f", .args = &.{dbl(0x1.5af1d78b58c4p+66)} },
    .{ .want = "0.12", .format = "%.2f", .args = &.{dbl(0x1p-3)} },
    .{ .want = "0.38", .format = "%.2f", .args = &.{dbl(0x1.8p-2)} },
    .{ .want = "9.99", .format = "%.2f", .args = &.{dbl(0x1.3fd70a3d70a3dp+3)} },
    .{ .want = "1.00", .format = "%.2f", .args = &.{dbl(0x1.0147ae147ae14p+0)} },
    .{ .want = "1.000", .format = "%.3f", .args = &.{dbl(0x1.fffffca501acbp-1)} },
    .{ .want = "100.00", .format = "%.2f", .args = &.{dbl(0x1.8fffe5c91d14ep+6)} },
    .{ .want = "0.2", .format = "%.1f", .args = &.{dbl(0x1p-2)} },
    .{ .want = "0.3", .format = "%.1f", .args = &.{dbl(0x1.6666666666666p-2)} },
    .{ .want = "0.1", .format = "%.1f", .args = &.{dbl(0x1.999999999999ap-5)} },
    .{ .want = "0.9", .format = "%.1f", .args = &.{dbl(0x1.e666666666666p-1)} },
    .{ .want = "2.001", .format = "%.3f", .args = &.{dbl(0x1.0010624dd2f1bp+1)} },
    .{ .want = "1000.0", .format = "%.1f", .args = &.{dbl(0x1.f3f999999999ap+9)} },
    .{ .want = "0.10000000000000000555", .format = "%.20f", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "0.1000000000000000055511151231257827021181583404541015625", .format = "%.55f", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "0.100000000000000005551115123125782702118158340454101562500000", .format = "%.60f", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "0.333333333333333314829616256247", .format = "%.30f", .args = &.{dbl(0x1.5555555555555p-2)} },
    .{ .want = "0.0000000001", .format = "%.10f", .args = &.{dbl(0x1.b7cdfd9d7bdbbp-34)} },
    .{ .want = "0.00000", .format = "%.5f", .args = &.{dbl(0x1.b7cdfd9d7bdbbp-34)} },
    .{ .want = "0.000", .format = "%.3f", .args = &.{dbl(0x0.0000000000001p-1022)} },
    .{ .want = "123456789012345680.0000000000000000000000000", .format = "%.25f", .args = &.{dbl(0x1.b69b4ba630f35p+56)} },
    .{ .want = "179769313486231570814527423731704356798070567525844996598917476803157260780028538760589558632766878171540458953514382464234321326889464182768467546703537516986049910576551282076245490090389328944075868508455133942304583236903222948165808559332123348274797826204144723168738177180919299881250404026184124858368.000000", .format = "%f", .args = &.{dbl(0x1.fffffffffffffp+1023)} },
    .{ .want = "-179769313486231570814527423731704356798070567525844996598917476803157260780028538760589558632766878171540458953514382464234321326889464182768467546703537516986049910576551282076245490090389328944075868508455133942304583236903222948165808559332123348274797826204144723168738177180919299881250404026184124858368.00", .format = "%.2f", .args = &.{dbl(-0x1.fffffffffffffp+1023)} },
    .{ .want = "0.000000", .format = "%f", .args = &.{dbl(0x1p-1022)} },
    .{ .want = "0.000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000022250738585072013830902", .format = "%.330f", .args = &.{dbl(0x1p-1022)} },
    .{ .want = "1000000000000000052504760255204420248704468581108159154915854115511802457988908195786371375080447864043704443832883878176942523235360430575644792184786706982848387200926575803737830233794788090059368953234970799945081119038967640880074652742780142494579258788820056842838115669472196386865459400540160.0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000", .format = "%.400f", .args = &.{dbl(0x1.7e43c8800759cp+996)} },
    .{ .want = "4503599627370496.0", .format = "%.1f", .args = &.{dbl(0x1p+52)} },
    .{ .want = "2251799813685248.0", .format = "%.1f", .args = &.{dbl(0x1p+51)} },
    .{ .want = "9007199254740992", .format = "%.0f", .args = &.{dbl(0x1p+53)} },
    .{ .want = "     3.142", .format = "%10.3f", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = "3.142     |", .format = "%-10.3f|", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = "000003.142", .format = "%010.3f", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = "-00003.142", .format = "%010.3f", .args = &.{dbl(-0x1.921f9f01b866ep+1)} },
    .{ .want = "+3.000000", .format = "%+f", .args = &.{dbl(0x1.8p+1)} },
    .{ .want = " 3.000000", .format = "% f", .args = &.{dbl(0x1.8p+1)} },
    .{ .want = "+000003.14", .format = "%+010.2f", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = " 000003.14", .format = "% 010.2f", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = "+0", .format = "%+.0f", .args = &.{dbl(0x1.999999999999ap-2)} },
    .{ .want = "    0|", .format = "%5.0f|", .args = &.{dbl(0x1.999999999999ap-2)} },
    .{ .want = "12      |", .format = "%-8.0f|", .args = &.{dbl(0x1.8p+3)} },
    .{ .want = "12.     |", .format = "%#-8.0f|", .args = &.{dbl(0x1.8p+3)} },
    .{ .want = "123.5", .format = "%1.1f", .args = &.{dbl(0x1.edd2f1a9fbe77p+6)} },
    .{ .want = "2.500000", .format = "%lf", .args = &.{dbl(0x1.4p+1)} },
    .{ .want = "2.500000", .format = "%F", .args = &.{dbl(0x1.4p+1)} },
    .{ .want = "inf", .format = "%f", .args = &.{dbl(inf)} },
    .{ .want = "-inf", .format = "%f", .args = &.{dbl(-inf)} },
    .{ .want = "nan", .format = "%f", .args = &.{dbl(nan)} },
    .{ .want = "-nan", .format = "%f", .args = &.{dbl(minus_nan)} },
    .{ .want = "INF", .format = "%F", .args = &.{dbl(inf)} },
    .{ .want = "NAN", .format = "%F", .args = &.{dbl(nan)} },
    .{ .want = "       inf|", .format = "%10f|", .args = &.{dbl(inf)} },
    .{ .want = "inf       |", .format = "%-10f|", .args = &.{dbl(inf)} },
    .{ .want = "       inf|", .format = "%010f|", .args = &.{dbl(inf)} },
    .{ .want = "      -inf|", .format = "%010f|", .args = &.{dbl(-inf)} },
    .{ .want = "+inf", .format = "%+f", .args = &.{dbl(inf)} },
    .{ .want = " inf", .format = "% f", .args = &.{dbl(inf)} },
    .{ .want = "+nan", .format = "%+f", .args = &.{dbl(nan)} },
    .{ .want = "inf", .format = "%.0f", .args = &.{dbl(inf)} },
    .{ .want = "  nan", .format = "%5.1f", .args = &.{dbl(nan)} },
    .{ .want = "       NAN", .format = "%010F", .args = &.{dbl(nan)} },
    .{ .want = "0.000000e+00", .format = "%e", .args = &.{dbl(0x0p+0)} },
    .{ .want = "-0.000000e+00", .format = "%e", .args = &.{dbl(minus_zero)} },
    .{ .want = "1.000000e+00", .format = "%e", .args = &.{dbl(0x1p+0)} },
    .{ .want = "1.234568e+05", .format = "%e", .args = &.{dbl(0x1.e240c9fbe76c9p+16)} },
    .{ .want = "-1.234568e+05", .format = "%e", .args = &.{dbl(-0x1.e240c9fbe76c9p+16)} },
    .{ .want = "1.000000e+100", .format = "%e", .args = &.{dbl(0x1.249ad2594c37dp+332)} },
    .{ .want = "1.000000e-100", .format = "%e", .args = &.{dbl(0x1.bff2ee48e053p-333)} },
    .{ .want = "4.940656e-324", .format = "%e", .args = &.{dbl(0x0.0000000000001p-1022)} },
    .{ .want = "1.797693e+308", .format = "%e", .args = &.{dbl(0x1.fffffffffffffp+1023)} },
    .{ .want = "2.225074e-308", .format = "%e", .args = &.{dbl(0x1p-1022)} },
    .{ .want = "1.234568E+03", .format = "%E", .args = &.{dbl(0x1.34a456d5cfaadp+10)} },
    .{ .want = "1e+04", .format = "%.0e", .args = &.{dbl(0x1.81c8p+13)} },
    .{ .want = "1.e+04", .format = "%#.0e", .args = &.{dbl(0x1.81c8p+13)} },
    .{ .want = "2e+00", .format = "%.0e", .args = &.{dbl(0x1.4p+1)} },
    .{ .want = "4e+00", .format = "%.0e", .args = &.{dbl(0x1.cp+1)} },
    .{ .want = "1e+01", .format = "%.0e", .args = &.{dbl(0x1.3p+3)} },
    .{ .want = "0e+00", .format = "%.0e", .args = &.{dbl(0x0p+0)} },
    .{ .want = "1.00e+10", .format = "%.2e", .args = &.{dbl(0x1.2a052ebp+33)} },
    .{ .want = "1.00e+10", .format = "%.2e", .args = &.{dbl(0x1.29dfcc6p+33)} },
    .{ .want = "1.000e+03", .format = "%.3e", .args = &.{dbl(0x1.f3f999999999ap+9)} },
    .{ .want = "1.0e-03", .format = "%.1e", .args = &.{dbl(0x1.05e1c15097c81p-10)} },
    .{ .want = "3.3333333333e-01", .format = "%.10e", .args = &.{dbl(0x1.5555555555555p-2)} },
    .{ .want = "4.94065645841246544177e-324", .format = "%.20e", .args = &.{dbl(0x0.0000000000001p-1022)} },
    .{ .want = "1.0000000000000000555111512312578270211816e-01", .format = "%.40e", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "1.79769313486231570815e+308", .format = "%.20e", .args = &.{dbl(0x1.fffffffffffffp+1023)} },
    .{ .want = "1.000000000000000000000000000000e+00", .format = "%.30e", .args = &.{dbl(0x1p+0)} },
    .{ .want = "1.7976931348623157e+308", .format = "%.16e", .args = &.{dbl(0x1.fffffffffffffp+1023)} },
    .{ .want = "2.22507385850720138e-308", .format = "%.17e", .args = &.{dbl(0x1p-1022)} },
    .{ .want = "1.000e+09", .format = "%.3e", .args = &.{dbl(0x1.dcd65p+29)} },
    .{ .want = "1.000e+10", .format = "%.3e", .args = &.{dbl(0x1.2a05f2p+33)} },
    .{ .want = "1.000e-09", .format = "%.3e", .args = &.{dbl(0x1.12e0be826d695p-30)} },
    .{ .want = "1.000e-10", .format = "%.3e", .args = &.{dbl(0x1.b7cdfd9d7bdbbp-34)} },
    .{ .want = "1.000000000000000e-01", .format = "%.15e", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "1.0000000000000001e-01", .format = "%.16e", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "     3.1416e+00", .format = "%15.4e", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = "3.1416e+00     |", .format = "%-15.4e|", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = "000003.1416e+00", .format = "%015.4e", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = "-00003.1416e+00", .format = "%015.4e", .args = &.{dbl(-0x1.921f9f01b866ep+1)} },
    .{ .want = "+3.142e+00", .format = "%+.3e", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = " 3.142e+00", .format = "% .3e", .args = &.{dbl(0x1.921f9f01b866ep+1)} },
    .{ .want = "inf", .format = "%e", .args = &.{dbl(inf)} },
    .{ .want = "-INF", .format = "%E", .args = &.{dbl(-inf)} },
    .{ .want = "nan", .format = "%e", .args = &.{dbl(nan)} },
    .{ .want = "NAN", .format = "%E", .args = &.{dbl(nan)} },
    .{ .want = "1.000E-320", .format = "%.3E", .args = &.{dbl(0x0.00000000007e8p-1022)} },
    .{ .want = "2.500000e+00", .format = "%le", .args = &.{dbl(0x1.4p+1)} },
    .{ .want = "0", .format = "%g", .args = &.{dbl(0x0p+0)} },
    .{ .want = "-0", .format = "%g", .args = &.{dbl(minus_zero)} },
    .{ .want = "1", .format = "%g", .args = &.{dbl(0x1p+0)} },
    .{ .want = "-1.5", .format = "%g", .args = &.{dbl(-0x1.8p+0)} },
    .{ .want = "100000", .format = "%g", .args = &.{dbl(0x1.86ap+16)} },
    .{ .want = "1e+06", .format = "%g", .args = &.{dbl(0x1.e848p+19)} },
    .{ .want = "0.0001", .format = "%g", .args = &.{dbl(0x1.a36e2eb1c432dp-14)} },
    .{ .want = "1e-05", .format = "%g", .args = &.{dbl(0x1.4f8b588e368f1p-17)} },
    .{ .want = "1.23457e+08", .format = "%g", .args = &.{dbl(0x1.d6f3454p+26)} },
    .{ .want = "0.000123457", .format = "%g", .args = &.{dbl(0x1.02e85be111841p-13)} },
    .{ .want = "123457", .format = "%g", .args = &.{dbl(0x1.e240b33333333p+16)} },
    .{ .want = "1e+06", .format = "%g", .args = &.{dbl(0x1.e847fp+19)} },
    .{ .want = "99999.9", .format = "%g", .args = &.{dbl(0x1.869ff33333333p+16)} },
    .{ .want = "999999", .format = "%g", .args = &.{dbl(0x1.e847ecccccccdp+19)} },
    .{ .want = "0.1", .format = "%g", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "1e+100", .format = "%g", .args = &.{dbl(0x1.249ad2594c37dp+332)} },
    .{ .want = "1e-100", .format = "%g", .args = &.{dbl(0x1.bff2ee48e053p-333)} },
    .{ .want = "4.94066e-324", .format = "%g", .args = &.{dbl(0x0.0000000000001p-1022)} },
    .{ .want = "1.79769e+308", .format = "%g", .args = &.{dbl(0x1.fffffffffffffp+1023)} },
    .{ .want = "3.14159", .format = "%g", .args = &.{dbl(0x1.921fb54442d11p+1)} },
    .{ .want = "1.23e+03", .format = "%.3g", .args = &.{dbl(0x1.34ap+10)} },
    .{ .want = "0.000123", .format = "%.3g", .args = &.{dbl(0x1.02e4b6ce5dc68p-13)} },
    .{ .want = "0.5", .format = "%.0g", .args = &.{dbl(0x1p-1)} },
    .{ .want = "1e+03", .format = "%.0g", .args = &.{dbl(0x1.348p+10)} },
    .{ .want = "0.9", .format = "%.1g", .args = &.{dbl(0x1.e666666666666p-1)} },
    .{ .want = "1", .format = "%.1g", .args = &.{dbl(0x1.eb851eb851eb8p-1)} },
    .{ .want = "9.9", .format = "%.2g", .args = &.{dbl(0x1.3e66666666666p+3)} },
    .{ .want = "1e+02", .format = "%.2g", .args = &.{dbl(0x1.8ep+6)} },
    .{ .want = "0.1", .format = "%.10g", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "0.10000000000000001", .format = "%.17g", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "0.1", .format = "%.15g", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "0.33333333333333331", .format = "%.17g", .args = &.{dbl(0x1.5555555555555p-2)} },
    .{ .want = "1e+20", .format = "%.20g", .args = &.{dbl(0x1.5af1d78b58c4p+66)} },
    .{ .want = "10000000000000000000000", .format = "%.25g", .args = &.{dbl(0x1.0f0cf064dd592p+73)} },
    .{ .want = "1e+05", .format = "%.4g", .args = &.{dbl(0x1.869fp+16)} },
    .{ .want = "99999", .format = "%.5g", .args = &.{dbl(0x1.869fp+16)} },
    .{ .want = "0.001", .format = "%.3g", .args = &.{dbl(0x1.060a053c7fe31p-10)} },
    .{ .want = "0.0001", .format = "%.3g", .args = &.{dbl(0x1.a3433b93ffd1bp-14)} },
    .{ .want = "0.1000000000000000055511151231257827021181583404541", .format = "%.50g", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "1e+02", .format = "%.2g", .args = &.{dbl(0x1.9p+6)} },
    .{ .want = "100", .format = "%.3g", .args = &.{dbl(0x1.9p+6)} },
    .{ .want = "100", .format = "%.4g", .args = &.{dbl(0x1.9p+6)} },
    .{ .want = "1.00000", .format = "%#g", .args = &.{dbl(0x1p+0)} },
    .{ .want = "0.00000", .format = "%#g", .args = &.{dbl(0x0p+0)} },
    .{ .want = "1.00", .format = "%#.3g", .args = &.{dbl(0x1p+0)} },
    .{ .want = "1.", .format = "%#.0g", .args = &.{dbl(0x1p+0)} },
    .{ .want = "1.00000e+10", .format = "%#g", .args = &.{dbl(0x1.2a05f2p+33)} },
    .{ .want = "123456.", .format = "%#g", .args = &.{dbl(0x1.e24p+16)} },
    .{ .want = "1.23e+03", .format = "%#.3g", .args = &.{dbl(0x1.34ap+10)} },
    .{ .want = "0.5000000000", .format = "%#.10g", .args = &.{dbl(0x1p-1)} },
    .{ .want = "1E-10", .format = "%G", .args = &.{dbl(0x1.b7cdfd9d7bdbbp-34)} },
    .{ .want = "1E+20", .format = "%G", .args = &.{dbl(0x1.5af1d78b58c4p+66)} },
    .{ .want = "0.5", .format = "%G", .args = &.{dbl(0x1p-1)} },
    .{ .want = "       1.5|", .format = "%10g|", .args = &.{dbl(0x1.8p+0)} },
    .{ .want = "1.5       |", .format = "%-10g|", .args = &.{dbl(0x1.8p+0)} },
    .{ .want = "00000001.5", .format = "%010g", .args = &.{dbl(0x1.8p+0)} },
    .{ .want = "-0000001.5", .format = "%010g", .args = &.{dbl(-0x1.8p+0)} },
    .{ .want = "+1.5", .format = "%+g", .args = &.{dbl(0x1.8p+0)} },
    .{ .want = " 1.5", .format = "% g", .args = &.{dbl(0x1.8p+0)} },
    .{ .want = "+01.23e+03", .format = "%+010.3g", .args = &.{dbl(0x1.34ap+10)} },
    .{ .want = "inf", .format = "%g", .args = &.{dbl(inf)} },
    .{ .want = "-INF", .format = "%G", .args = &.{dbl(-inf)} },
    .{ .want = "nan", .format = "%g", .args = &.{dbl(nan)} },
    .{ .want = "NAN", .format = "%G", .args = &.{dbl(nan)} },
    .{ .want = "     1e-07|", .format = "%10.3g|", .args = &.{dbl(0x1.ad7f29abcaf48p-24)} },
    .{ .want = "1E-07       |", .format = "%-12.3G|", .args = &.{dbl(0x1.ad7f29abcaf48p-24)} },
    .{ .want = "2.5", .format = "%lg", .args = &.{dbl(0x1.4p+1)} },
    .{ .want = "0x0p+0", .format = "%a", .args = &.{dbl(0x0p+0)} },
    .{ .want = "-0x0p+0", .format = "%a", .args = &.{dbl(minus_zero)} },
    .{ .want = "0x1p+0", .format = "%a", .args = &.{dbl(0x1p+0)} },
    .{ .want = "-0x1p+0", .format = "%a", .args = &.{dbl(-0x1p+0)} },
    .{ .want = "0x1p-1", .format = "%a", .args = &.{dbl(0x1p-1)} },
    .{ .want = "0x1p+1", .format = "%a", .args = &.{dbl(0x1p+1)} },
    .{ .want = "0x1.91eb851eb851fp+1", .format = "%a", .args = &.{dbl(0x1.91eb851eb851fp+1)} },
    .{ .want = "0x1.999999999999ap-4", .format = "%a", .args = &.{dbl(0x1.999999999999ap-4)} },
    .{ .want = "0x1.7e43c8800759cp+996", .format = "%a", .args = &.{dbl(0x1.7e43c8800759cp+996)} },
    .{ .want = "0x0.0000000000001p-1022", .format = "%a", .args = &.{dbl(0x0.0000000000001p-1022)} },
    .{ .want = "0x1p-1022", .format = "%a", .args = &.{dbl(0x1p-1022)} },
    .{ .want = "0x1.fffffffffffffp+1023", .format = "%a", .args = &.{dbl(0x1.fffffffffffffp+1023)} },
    .{ .want = "0x0.fffffffffffffp-1022", .format = "%a", .args = &.{dbl(0x0.fffffffffffffp-1022)} },
    .{ .want = "0X1.91EB851EB851FP+1", .format = "%A", .args = &.{dbl(0x1.91eb851eb851fp+1)} },
    .{ .want = "0X1.4F8B588E368F1P-17", .format = "%A", .args = &.{dbl(0x1.4f8b588e368f1p-17)} },
    .{ .want = "0x1.92p+1", .format = "%.2a", .args = &.{dbl(0x1.91eb851eb851fp+1)} },
    .{ .want = "0x2p+0", .format = "%.0a", .args = &.{dbl(0x1.8p+0)} },
    .{ .want = "0x1p+1", .format = "%.0a", .args = &.{dbl(0x1.4p+1)} },
    .{ .want = "0x1p+0", .format = "%.0a", .args = &.{dbl(0x1p+0)} },
    .{ .want = "0x2p+0", .format = "%.0a", .args = &.{dbl(0x1.cp+0)} },
    .{ .want = "0x2.0p+0", .format = "%.1a", .args = &.{dbl(0x1.f8p+0)} },
    .{ .want = "0x1.0p+0", .format = "%.1a", .args = &.{dbl(0x1.08p+0)} },
    .{ .want = "0x1.2p+0", .format = "%.1a", .args = &.{dbl(0x1.18p+0)} },
    .{ .want = "0x1.2p+0", .format = "%.1a", .args = &.{dbl(0x1.28p+0)} },
    .{ .want = "0x0.000p-1022", .format = "%.3a", .args = &.{dbl(0x0.0000000000001p-1022)} },
    .{ .want = "0x1.000p-1022", .format = "%.3a", .args = &.{dbl(0x1p-1022)} },
    .{ .want = "0x2.000000000000p+1023", .format = "%.12a", .args = &.{dbl(0x1.fffffffffffffp+1023)} },
    .{ .want = "0x1.91eb851eb851fp+1", .format = "%.13a", .args = &.{dbl(0x1.91eb851eb851fp+1)} },
    .{ .want = "0x1.000000000000000p+0", .format = "%.15a", .args = &.{dbl(0x1p+0)} },
    .{ .want = "0x1.91eb851eb851f0000000p+1", .format = "%.20a", .args = &.{dbl(0x1.91eb851eb851fp+1)} },
    .{ .want = "0x0p+0", .format = "%.0a", .args = &.{dbl(0x0p+0)} },
    .{ .want = "0x0.000p+0", .format = "%.3a", .args = &.{dbl(0x0p+0)} },
    .{ .want = "0x2p+1023", .format = "%.0a", .args = &.{dbl(0x1.fffffffffffffp+1023)} },
    .{ .want = "0x1.00000p-1022", .format = "%.5a", .args = &.{dbl(0x0.fffffffffffffp-1022)} },
    .{ .want = "0x1p-1022", .format = "%.0a", .args = &.{dbl(0x0.fffffffffffffp-1022)} },
    .{ .want = "0x2.0p+0", .format = "%.1a", .args = &.{dbl(0x1.ffbe76c8b4396p+0)} },
    .{ .want = "0x1.p+0", .format = "%#a", .args = &.{dbl(0x1p+0)} },
    .{ .want = "0x2.p+0", .format = "%#.0a", .args = &.{dbl(0x1.8p+0)} },
    .{ .want = "              0x1p+0|", .format = "%20a|", .args = &.{dbl(0x1p+0)} },
    .{ .want = "0x1p+0              |", .format = "%-20a|", .args = &.{dbl(0x1p+0)} },
    .{ .want = "0x000000000000001p+0", .format = "%020a", .args = &.{dbl(0x1p+0)} },
    .{ .want = "-0x1.91eb851eb851fp+1", .format = "%020a", .args = &.{dbl(-0x1.91eb851eb851fp+1)} },
    .{ .want = "+0x1p+0", .format = "%+a", .args = &.{dbl(0x1p+0)} },
    .{ .want = " 0x1p+0", .format = "% a", .args = &.{dbl(0x1p+0)} },
    .{ .want = "inf", .format = "%a", .args = &.{dbl(inf)} },
    .{ .want = "-INF", .format = "%A", .args = &.{dbl(-inf)} },
    .{ .want = "nan", .format = "%a", .args = &.{dbl(nan)} },
    .{ .want = "NAN", .format = "%A", .args = &.{dbl(nan)} },
    .{ .want = "                 inf|", .format = "%020a|", .args = &.{dbl(inf)} },
    .{ .want = "+0X00001.91FP+1", .format = "%+015.3A", .args = &.{dbl(0x1.91eb851eb851fp+1)} },
    .{ .want = "0x1.4p+1", .format = "%la", .args = &.{dbl(0x1.4p+1)} },
    .{ .want = "    3.141590", .format = "%*f", .args = &.{ int(12), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "3.141590    |", .format = "%*f|", .args = &.{ int(-12), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "3.14", .format = "%.*f", .args = &.{ int(2), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "3.141590", .format = "%.*f", .args = &.{ int(-2), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "3.142e+00", .format = "%.*e", .args = &.{ int(3), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "3.14", .format = "%.*g", .args = &.{ int(3), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "3.14159", .format = "%.*g", .args = &.{ int(-1), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "0x1.92p+1", .format = "%.*a", .args = &.{ int(2), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "       3.142", .format = "%*.*f", .args = &.{ int(12), int(3), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "3.142       |", .format = "%*.*f|", .args = &.{ int(-12), int(3), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "      3.14e+04", .format = "%*.*e", .args = &.{ int(14), int(2), dbl(0x1.eadf99999999ap+14) } },
    .{ .want = "00003.141590", .format = "%0*.*f", .args = &.{ int(12), int(-3), dbl(0x1.921f9f01b866ep+1) } },
    .{ .want = "3.142e+04   |", .format = "%*.*g|", .args = &.{ int(-12), int(4), dbl(0x1.eadf99999999ap+14) } },
};

// --- formats ------------------------------------------------------------------------

test "libc: whole numbers, bytes, strings and pointers are formatted as glibc formats them" {
    var rig: Rig = undefined;
    try rig.init();
    try expectCases(rig.lb, &whole_cases);
    try rig.deinit();
}

test "libc: floating-point numbers are formatted digit for digit as glibc formats them" {
    var rig: Rig = undefined;
    try rig.init();
    try expectCases(rig.lb, &float_cases);
    try rig.deinit();
}

test "libc: a format asks a long double as one, takes a NUL byte and a null string, and stores %n" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // `L` asks a long double, and prints the double it comes as; before
    // a whole number it is `ll`.
    try expectText(lb, "2.500000 2.5e+00 2.5 0x1.4p+1", "%Lf %.1Le %Lg %La", &.{ ldbl(2.5), ldbl(2.5), ldbl(2.5), ldbl(2.5) });
    try expectText(lb, "-5 5", "%Ld %Lu", &.{ long(-5), ulong(5) });
    // %#g of a number that rounds up into the next power of ten keeps
    // its zeros, as C says; glibc prints "1.e+06" here.
    try expectText(lb, "1.00000e+06 1.00000", "%#g %#g", &.{ dbl(999999.9999999998), dbl(0.9999999999999999) });
    // `l` before a byte or a string asks a wide character and a wide
    // string, from 1.1 (tests/wchar.zig has the rest of them).
    try expectText(lb, "A hello", "%lc %ls", &.{ int('A'), at(@constCast(&[_:0]libc.wchar_t{ 'h', 'e', 'l', 'l', 'o' })) });
    // A NUL is a byte of the text like any other.
    {
        var list = List{ .args = &.{int(0)} };
        var buffer: [8]u8 = @splat('#');
        try testing.expectEqual(@as(c_int, 3), lb.libc_print_buffer(&buffer, buffer.len, "a%cb", &list.arguments));
        try testing.expectEqualSlices(u8, "a\x00b\x00#", buffer[0..5]);
    }
    // A null string is "(null)", cut and padded as a string is.
    try expectText(lb, "(null) (nu|    (null)|", "%s %.3s|%10s|", &.{ ptr(0), ptr(0), ptr(0) });
    // With a precision a string needs no NUL within it.
    {
        var bytes = [4]u8{ 'a', 'b', 'c', 'd' };
        try expectText(lb, "abcd|abc", "%.4s|%.*s", &.{ at(&bytes), int(3), at(&bytes) });
    }
    // %n: the bytes so far, in the type the length names; null gets
    // nothing.
    {
        var as_int: c_int = -1;
        var as_char: i8 = -1;
        var as_short: i16 = -1;
        var as_long: i64 = -1;
        var beside: [2]i8 = .{ -1, 99 };
        try expectText(lb, "abc def 12345", "abc%n def%hhn %d%hn%ln%hhn%n", &.{ at(&as_int), at(&as_char), int(12345), at(&as_short), at(&as_long), at(&beside), ptr(0) });
        try testing.expectEqual(@as(c_int, 3), as_int);
        try testing.expectEqual(@as(i8, 7), as_char);
        try testing.expectEqual(@as(i16, 13), as_short);
        try testing.expectEqual(@as(i64, 13), as_long);
        try testing.expectEqual([2]i8{ 13, 99 }, beside);
    }
    // What is no conversion is written as it stands and asks nothing;
    // a `*` in front of it was asked already.
    try expectText(lb, "%y|%5.2k!|abc%", "%y|%5.2k!|abc%", &.{});
    try expectText(lb, "50%%-", "%d%%%-", &.{int(50)});
    try expectText(lb, "x%ll", "x%ll", &.{});
    try expectText(lb, "%*y", "%*y", &.{int(5)});
    try rig.deinit();
}

test "libc: libc_print_buffer cuts the text to the buffer and still answers its whole length" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const args = [_]Arg{ str("hello"), int(12345) };
    var buffer: [16]u8 = @splat('#');

    // It fits: the text and a NUL, and nothing after it.
    var list = List{ .args = &args };
    try testing.expectEqual(@as(c_int, 11), lb.libc_print_buffer(&buffer, buffer.len, "%s %d", &list.arguments));
    try testing.expectEqualSlices(u8, "hello 12345\x00####", &buffer);

    // It does not: `size` - 1 bytes and a NUL, the answer as before,
    // and every argument asked all the same.
    buffer = @splat('#');
    list = List{ .args = &args };
    try testing.expectEqual(@as(c_int, 11), lb.libc_print_buffer(&buffer, 8, "%s %d", &list.arguments));
    try testing.expectEqualSlices(u8, "hello 1\x00########", &buffer);
    try testing.expectEqual(args.len, list.asked);

    // A buffer of one byte holds the NUL; one of none is not touched,
    // and need not be there.
    buffer = @splat('#');
    list = List{ .args = &args };
    try testing.expectEqual(@as(c_int, 11), lb.libc_print_buffer(&buffer, 1, "%s %d", &list.arguments));
    try testing.expectEqualSlices(u8, "\x00###", buffer[0..4]);
    buffer = @splat('#');
    list = List{ .args = &args };
    try testing.expectEqual(@as(c_int, 11), lb.libc_print_buffer(&buffer, 0, "%s %d", &list.arguments));
    try testing.expectEqualSlices(u8, "####", buffer[0..4]);
    list = List{ .args = &args };
    try testing.expectEqual(@as(c_int, 11), lb.libc_print_buffer(null, 0, "%s %d", &list.arguments));
    list = List{ .args = &args };
    try testing.expectEqual(@as(c_int, 11), lb.libc_print_buffer(null, 8, "%s %d", &list.arguments));

    // Padding and digits are cut like any text.
    buffer = @splat('#');
    list = List{ .args = &.{ int(7), dbl(1.0 / 3.0), int(7) } };
    try testing.expectEqual(@as(c_int, 32), lb.libc_print_buffer(&buffer, 14, "%10d%.10f%010d", &list.arguments));
    try testing.expectEqualSlices(u8, "         70.3\x00##", &buffer);
    buffer = @splat('#');
    list = List{ .args = &.{dbl(1e300)} };
    try testing.expectEqual(@as(c_int, 702), lb.libc_print_buffer(&buffer, 8, "%.400f", &list.arguments));
    try testing.expectEqualSlices(u8, "1000000\x00########", &buffer);

    // A text of INT_MAX bytes is the longest there is: one more is
    // EOVERFLOW. Padding costs a buffer that has no room nothing.
    _ = takeErrno(lb);
    list = List{ .args = &.{int(7)} };
    try testing.expectEqual(@as(c_int, std.math.maxInt(c_int)), lb.libc_print_buffer(null, 0, "%2147483647d", &list.arguments));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    const too_long = [_][*:0]const u8{ "%2147483647d!", "!%2147483647d", "%2147483648d", "%99999999999999999999d", "%.2147483648d", "%-2147483647d%c" };
    for (too_long) |format| {
        list = List{ .args = &.{ int(7), int('!') } };
        try testing.expectEqual(@as(c_int, -1), lb.libc_print_buffer(null, 0, format, &list.arguments));
        try testing.expectEqual(libc.EOVERFLOW, takeErrno(lb));
    }
    list = List{ .args = &.{dbl(0.5)} };
    try testing.expectEqual(@as(c_int, -1), lb.libc_print_buffer(null, 0, "%.2147483647f", &list.arguments));
    try testing.expectEqual(libc.EOVERFLOW, takeErrno(lb));
    list = List{ .args = &.{ int(std.math.maxInt(c_int)), int(1), int(std.math.maxInt(c_int)), int(2) } };
    try testing.expectEqual(@as(c_int, -1), lb.libc_print_buffer(null, 0, "%*d%*d", &list.arguments));
    try testing.expectEqual(libc.EOVERFLOW, takeErrno(lb));
    // What a buffer holds of a text that is too long is a string still.
    buffer = @splat('#');
    list = List{ .args = &.{int(7)} };
    try testing.expectEqual(@as(c_int, -1), lb.libc_print_buffer(&buffer, 6, "ab%2147483647d", &list.arguments));
    try testing.expectEqualSlices(u8, "ab\x00###", buffer[0..6]);
    _ = takeErrno(lb);
    try rig.deinit();
}

test "libc: libc_print_stream writes the text to a stream and answers its length" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const out = lb.fopen("WORK:print", "w") orelse return error.NoStream;
    var list = List{ .args = &.{ int(42), str("text"), dbl(0.5) } };
    try testing.expectEqual(@as(c_int, 13), lb.libc_print_stream(out, "%d %s %.2f\n", &list.arguments));
    try testing.expect(!list.wrong);
    try testing.expectEqual(@as(usize, 3), list.asked);
    // Pieces longer than what the call gathers before it writes.
    const long_text = "a text of some hundred and fifty bytes, which is more than libc_print_stream gathers before it hands a piece to the stream: 0123456789 0123456789 012345";
    const args = [_]Arg{ int(7), str(long_text), dbl(0.1), int(-3) };
    const format = "%200d|%s|%.130f|%-140d|";
    list = List{ .args = &args };
    var expected: [1024]u8 = undefined;
    const length = lb.libc_print_buffer(&expected, expected.len, format, &list.arguments);
    const made: usize = 200 + 1 + long_text.len + 1 + 132 + 1 + 140 + 1;
    try testing.expectEqual(@as(c_int, @intCast(made)), length);
    list = List{ .args = &args };
    try testing.expectEqual(length, lb.libc_print_stream(out, format, &list.arguments));
    list = List{ .args = &.{} };
    try testing.expectEqual(@as(c_int, 0), lb.libc_print_stream(out, "", &list.arguments));
    try testing.expectEqual(@as(c_long, @intCast(13 + made)), lb.ftell(out));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(out));

    const in = lb.fopen("WORK:print", "r") orelse return error.NoStream;
    var buffer: [1024]u8 = undefined;
    try testing.expectEqual(13 + made, lb.fread(&buffer, 1, buffer.len, in));
    try testing.expectEqualStrings("42 text 0.50\n", buffer[0..13]);
    try testing.expectEqualStrings(expected[0..made], buffer[13..][0..made]);
    // A stream that may not be written is asked no argument.
    _ = takeErrno(lb);
    list = List{ .args = &.{int(1)} };
    try testing.expectEqual(@as(c_int, -1), lb.libc_print_stream(in, "%d", &list.arguments));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expect(lb.ferror(in) != 0);
    try testing.expectEqual(@as(usize, 0), list.asked);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(in));

    // On a stream that adds to its file the text goes to the end.
    const more = lb.fopen("WORK:print", "a") orelse return error.NoStream;
    list = List{ .args = &.{uint(255)} };
    try testing.expectEqual(@as(c_int, 6), lb.libc_print_stream(more, "<%#x>", &list.arguments));
    try testing.expectEqual(@as(c_long, @intCast(13 + made + 6)), lb.ftell(more));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(more));
    try rig.deinit();
}

// --- streams ------------------------------------------------------------------------

test "libc: a stream writes a file, another reads it back, and each refuses the other way" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [64]u8 = undefined;

    const out = lb.fopen("WORK:plain", "w") orelse return error.NoStream;
    try testing.expectEqual(@as(usize, 3), lb.fwrite("abcdefghi", 3, 3, out));
    try testing.expectEqual(@as(c_int, 'X'), lb.fputc('X', out));
    try testing.expectEqual(@as(c_int, 'Y'), lb.fputc(0x100 + 'Y', out));
    try testing.expect(lb.fputs("\nline two\n", out) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fputs("", out));
    try testing.expectEqual(@as(usize, 0), lb.fwrite("zzz", 0, 3, out));
    try testing.expectEqual(@as(usize, 0), lb.fwrite("zzz", 3, 0, out));
    try testing.expectEqual(@as(c_int, 0), lb.ferror(out));
    // It was opened to be written: every read is refused.
    _ = takeErrno(lb);
    try testing.expectEqual(libc.EOF, lb.fgetc(out));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expect(lb.ferror(out) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.feof(out));
    lb.clearerr(out);
    try testing.expectEqual(@as(c_int, 0), lb.ferror(out));
    try testing.expectEqual(@as(usize, 0), lb.fread(&buffer, 1, 4, out));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expect(lb.ferror(out) != 0);
    lb.clearerr(out);
    try testing.expect(lb.fgets(&buffer, buffer.len, out) == null);
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expect(lb.ferror(out) != 0);
    lb.clearerr(out);
    try testing.expectEqual(libc.EOF, lb.ungetc('a', out));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(out));
    try expectFile(&rig, "WORK:plain", "abcdefghiXY\nline two\n");

    const in = lb.fopen("WORK:plain", "rb") orelse return error.NoStream;
    try testing.expectEqual(@as(usize, 2), lb.fread(&buffer, 4, 2, in));
    try testing.expectEqualStrings("abcdefgh", buffer[0..8]);
    try testing.expectEqual(@as(c_int, 'i'), lb.fgetc(in));
    try testing.expectEqualStrings("XY\n", std.mem.span(lb.fgets(&buffer, buffer.len, in).?));
    try testing.expectEqualStrings("line two\n", std.mem.span(lb.fgets(&buffer, buffer.len, in).?));
    // The last byte is read; the end is found by the read after it.
    try testing.expectEqual(@as(c_int, 0), lb.feof(in));
    try testing.expectEqual(libc.EOF, lb.fgetc(in));
    try testing.expect(lb.feof(in) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.ferror(in));
    try testing.expect(lb.fgets(&buffer, buffer.len, in) == null);
    try testing.expectEqual(@as(usize, 0), lb.fread(&buffer, 1, 1, in));
    try testing.expectEqual(@as(c_int, 0), lb.ferror(in));
    // It was opened to be read: every write is refused.
    _ = takeErrno(lb);
    try testing.expectEqual(libc.EOF, lb.fputc('a', in));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expect(lb.ferror(in) != 0);
    lb.clearerr(in);
    try testing.expectEqual(@as(c_int, 0), lb.feof(in));
    try testing.expectEqual(@as(usize, 0), lb.fwrite("abc", 1, 3, in));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expect(lb.ferror(in) != 0);
    lb.clearerr(in);
    try testing.expectEqual(libc.EOF, lb.fputs("abc", in));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expect(lb.ferror(in) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(in));
    try expectFile(&rig, "WORK:plain", "abcdefghiXY\nline two\n");
    try rig.deinit();
}

test "libc: fread counts whole items, stops at the file's end and leaves a stream alone for no items" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try putFile(&rig, "WORK:items", "0123456789");
    const in = lb.fopen("WORK:items", "r") orelse return error.NoStream;
    var buffer: [16]u8 = @splat('#');
    try testing.expectEqual(@as(usize, 0), lb.fread(&buffer, 0, 5, in));
    try testing.expectEqual(@as(usize, 0), lb.fread(&buffer, 5, 0, in));
    try testing.expectEqual(@as(u8, '#'), buffer[0]);
    try testing.expectEqual(@as(c_long, 0), lb.ftell(in));
    // Ten bytes are two items of four, and half of a third.
    try testing.expectEqual(@as(usize, 2), lb.fread(&buffer, 4, 5, in));
    try testing.expectEqualStrings("0123456789######", &buffer);
    try testing.expect(lb.feof(in) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.ferror(in));
    try testing.expectEqual(@as(usize, 0), lb.fread(&buffer, 1, 1, in));
    // More bytes than there can be.
    _ = takeErrno(lb);
    try testing.expectEqual(@as(usize, 0), lb.fread(&buffer, std.math.maxInt(usize), 2, in));
    try testing.expectEqual(libc.EOVERFLOW, takeErrno(lb));
    try testing.expect(lb.ferror(in) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(in));

    const out = lb.fopen("WORK:items", "w") orelse return error.NoStream;
    try testing.expectEqual(@as(usize, 0), lb.fwrite(&buffer, std.math.maxInt(usize) / 2, 3, out));
    try testing.expectEqual(libc.EOVERFLOW, takeErrno(lb));
    try testing.expect(lb.ferror(out) != 0);
    try testing.expectEqual(@as(usize, 2), lb.fwrite(&buffer, 5, 2, out));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(out));
    try expectFile(&rig, "WORK:items", "0123456789");
    try rig.deinit();
}

test "libc: fgets reads a line with its newline, a long one in pieces, and the last without one" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try putFile(&rig, "WORK:lines", "one\n\nthe third line is long\nlast");
    const in = lb.fopen("WORK:lines", "r") orelse return error.NoStream;
    var buffer: [16]u8 = @splat('#');
    try testing.expectEqualStrings("one\n", std.mem.span(lb.fgets(&buffer, buffer.len, in).?));
    // A buffer of one byte gets its NUL and the stream is not read;
    // one of none, or less, is not touched.
    buffer[0] = '#';
    try testing.expect(lb.fgets(&buffer, 1, in) != null);
    try testing.expectEqual(@as(u8, 0), buffer[0]);
    buffer[0] = '#';
    try testing.expect(lb.fgets(&buffer, 0, in) == null);
    try testing.expect(lb.fgets(&buffer, -1, in) == null);
    try testing.expectEqual(@as(u8, '#'), buffer[0]);
    try testing.expectEqual(@as(c_long, 4), lb.ftell(in));
    try testing.expectEqualStrings("\n", std.mem.span(lb.fgets(&buffer, buffer.len, in).?));
    try testing.expectEqualStrings("the thi", std.mem.span(lb.fgets(&buffer, 8, in).?));
    try testing.expectEqualStrings("rd line", std.mem.span(lb.fgets(&buffer, 8, in).?));
    try testing.expectEqualStrings(" is long\n", std.mem.span(lb.fgets(&buffer, buffer.len, in).?));
    try testing.expectEqual(@as(c_int, 0), lb.feof(in));
    // The file's end cuts the last line short, and marks the stream.
    try testing.expectEqualStrings("last", std.mem.span(lb.fgets(&buffer, buffer.len, in).?));
    try testing.expect(lb.feof(in) != 0);
    // After it there is nothing, and the buffer stays as it was.
    try testing.expect(lb.fgets(&buffer, buffer.len, in) == null);
    try testing.expectEqualStrings("last", std.mem.span(@as([*:0]u8, @ptrCast(&buffer))));
    try testing.expectEqual(@as(c_int, 0), lb.ferror(in));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(in));
    try rig.deinit();
}

test "libc: a stream opened by \"a\" writes at its file's end, wherever it was moved to" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [32]u8 = undefined;

    // The file is made when it is not there.
    var log = lb.fopen("WORK:log", "a") orelse return error.NoStream;
    try testing.expectEqual(@as(c_long, 0), lb.ftell(log));
    try testing.expect(lb.fputs("one\n", log) >= 0);
    try testing.expectEqual(@as(c_long, 4), lb.ftell(log));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(log));

    // And kept when it is: the stream stands at its start and writes
    // at its end, also after a seek.
    log = lb.fopen("WORK:log", "a") orelse return error.NoStream;
    try testing.expectEqual(@as(c_long, 0), lb.ftell(log));
    try testing.expect(lb.fputs("two\n", log) >= 0);
    try testing.expectEqual(@as(c_long, 8), lb.ftell(log));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(log, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(c_long, 0), lb.ftell(log));
    try testing.expect(lb.fputs("three\n", log) >= 0);
    try testing.expectEqual(@as(c_long, 14), lb.ftell(log));
    try testing.expectEqual(libc.EOF, lb.fgetc(log));
    try testing.expect(lb.ferror(log) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(log));
    try expectFile(&rig, "WORK:log", "one\ntwo\nthree\n");

    // "a+" reads from the start, and writes at the end all the same.
    log = lb.fopen("WORK:log", "a+") orelse return error.NoStream;
    try testing.expectEqualStrings("one\n", std.mem.span(lb.fgets(&buffer, buffer.len, log).?));
    try testing.expect(lb.fputs("four\n", log) >= 0);
    try testing.expectEqual(@as(c_long, 19), lb.ftell(log));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(log, 4, libc.SEEK_SET));
    try testing.expectEqualStrings("two\n", std.mem.span(lb.fgets(&buffer, buffer.len, log).?));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(log, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, '!'), lb.fputc('!', log));
    try testing.expectEqual(@as(c_int, '?'), lb.fputc('?', log));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(log));
    try expectFile(&rig, "WORK:log", "one\ntwo\nthree\nfour\n!?");
    _ = takeErrno(lb);
    try rig.deinit();
}

test "libc: a stream opened with \"+\" is read and written, and a mode that is none is refused" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [32]u8 = undefined;

    // "w+": written, moved back and read.
    const both = lb.fopen("WORK:both", "w+") orelse return error.NoStream;
    try testing.expect(lb.fputs("hello world", both) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fseek(both, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(usize, 5), lb.fread(&buffer, 1, 5, both));
    try testing.expectEqualStrings("hello", buffer[0..5]);
    // A write right after a read, which C wants a seek between: it
    // goes where the stream stands, not where dos had read ahead to.
    try testing.expectEqual(@as(c_int, ','), lb.fputc(',', both));
    try testing.expectEqual(@as(c_int, 0), lb.fflush(both));
    // A read after the flush goes on behind the write.
    try testing.expectEqualStrings("world", std.mem.span(lb.fgets(&buffer, buffer.len, both).?));
    try testing.expect(lb.feof(both) != 0);
    // At the end a write may follow a read.
    try testing.expectEqual(@as(c_int, '!'), lb.fputc('!', both));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(both));
    try expectFile(&rig, "WORK:both", "hello,world!");

    // "r+": the file neither made nor emptied, and written in place.
    const update = lb.fopen("WORK:both", "r+b") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 0), lb.fseek(update, -6, libc.SEEK_END));
    try testing.expect(lb.fputs("WORLD", update) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fseek(update, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 'h'), lb.fgetc(update));
    // A read right after a write, without the flush C wants: the byte
    // is written, and the read is of the one after it.
    try testing.expectEqual(@as(c_int, 0), lb.fseek(update, 1, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 'E'), lb.fputc('E', update));
    try testing.expectEqual(@as(c_int, 'l'), lb.fgetc(update));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(update));
    try expectFile(&rig, "WORK:both", "hEllo,WORLD!");

    // A file that is not there is not made by "r" or "r+".
    _ = takeErrno(lb);
    try testing.expect(lb.fopen("WORK:missing", "r+") == null);
    try testing.expectEqual(libc.ENOENT, takeErrno(lb));
    try testing.expect(lb.fopen("WORK:missing", "r") == null);
    try testing.expectEqual(libc.ENOENT, takeErrno(lb));
    try testing.expect(lb.fopen("NOWHERE:file", "w") == null);
    try testing.expect(takeErrno(lb) != 0);

    const refused = [_][*:0]const u8{ "", "x", "rw", "r++", "rbb", "rx", "wxx", "+r", "br", "R", "r ", "a+bx", "w+b+" };
    for (refused) |mode| {
        try testing.expect(lb.fopen("WORK:both", mode) == null);
        try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    }
    try expectFile(&rig, "WORK:both", "hEllo,WORLD!");
    const kept = [_][*:0]const u8{ "r", "rb", "r+", "rb+", "r+b", "a", "ab", "a+", "ab+", "a+b" };
    for (kept) |mode| {
        const stream = lb.fopen("WORK:both", mode) orelse return error.NoStream;
        try testing.expectEqual(@as(c_int, 0), lb.fclose(stream));
    }
    try expectFile(&rig, "WORK:both", "hEllo,WORLD!");
    const emptied = [_][*:0]const u8{ "w", "wb", "w+", "wb+", "w+b" };
    for (emptied) |mode| {
        try putFile(&rig, "WORK:empty", "full");
        const stream = lb.fopen("WORK:empty", mode) orelse return error.NoStream;
        try testing.expectEqual(@as(c_int, 0), lb.fclose(stream));
        try expectFile(&rig, "WORK:empty", "");
    }

    // A file opened by "w" is shared (since 1.5): another stream reads
    // what has been written out, and another "w" empties it again.
    const own = lb.fopen("WORK:own", "w") orelse return error.NoStream;
    try testing.expect(lb.fputs("written", own) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fflush(own));
    const reader = lb.fopen("WORK:own", "r") orelse return error.NoStream;
    var seen: [16]u8 = undefined;
    try testing.expectEqual(@as(usize, 7), lb.fread(&seen, 1, seen.len, reader));
    try testing.expectEqualStrings("written", seen[0..7]);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(reader));
    const again = lb.fopen("WORK:own", "w") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 0), lb.fclose(again));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(own));
    try expectFile(&rig, "WORK:own", "");
    // A file whose protection forbids writing is not emptied.
    try putFile(&rig, "WORK:kept", "kept");
    try testing.expect(rig.dl.SetProtection("WORK:kept", dos.FIBF_WRITE));
    try testing.expect(lb.fopen("WORK:kept", "w") == null);
    try testing.expectEqual(libc.EACCES, takeErrno(lb));
    try expectFile(&rig, "WORK:kept", "kept");
    try testing.expect(rig.dl.SetProtection("WORK:kept", 0));
    try rig.deinit();
}

test "libc: fseek and ftell agree with what was written, read ahead and pushed back" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const f = lb.fopen("WORK:seek", "w+") orelse return error.NoStream;
    // A hundred bytes, each its own place.
    for (0..100) |i| try testing.expectEqual(@as(c_int, @intCast(i)), lb.fputc(@intCast(i), f));
    // They wait in dos's buffer, and are counted.
    try testing.expectEqual(@as(c_long, 100), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 10, libc.SEEK_SET));
    try testing.expectEqual(@as(c_long, 10), lb.ftell(f));
    // One byte read: dos has read ahead to the file's end, and the
    // stream is one byte on.
    try testing.expectEqual(@as(c_int, 10), lb.fgetc(f));
    try testing.expectEqual(@as(c_long, 11), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 11), lb.fgetc(f));
    // A byte pushed back is a byte less, and is read again.
    try testing.expectEqual(@as(c_int, 11), lb.ungetc(11, f));
    try testing.expectEqual(@as(c_long, 11), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 11), lb.fgetc(f));
    try testing.expectEqual(@as(c_long, 12), lb.ftell(f));
    // SEEK_CUR counts from where the stream is, and drops what is
    // pushed back.
    try testing.expectEqual(@as(c_int, 'x'), lb.ungetc('x', f));
    try testing.expectEqual(@as(c_int, 'y'), lb.ungetc('y', f));
    try testing.expectEqual(@as(c_long, 10), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 5, libc.SEEK_CUR));
    try testing.expectEqual(@as(c_long, 15), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 15), lb.fgetc(f));
    // SEEK_END, and the end mark, which a seek clears.
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, -1, libc.SEEK_END));
    try testing.expectEqual(@as(c_int, 99), lb.fgetc(f));
    try testing.expectEqual(libc.EOF, lb.fgetc(f));
    try testing.expect(lb.feof(f) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 0, libc.SEEK_END));
    try testing.expectEqual(@as(c_int, 0), lb.feof(f));
    try testing.expectEqual(@as(c_long, 100), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, -100, libc.SEEK_CUR));
    try testing.expectEqual(@as(c_long, 0), lb.ftell(f));
    // No place before the start, and no fourth way: the stream stays
    // where it is. (A place past the end: tests/stdio_more.zig, since
    // 1.1 grows the file of a stream that may be written.)
    _ = takeErrno(lb);
    try testing.expectEqual(@as(c_int, -1), lb.fseek(f, -1, libc.SEEK_SET));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_int, -1), lb.fseek(f, 0, 7));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_long, 0), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 0), lb.ferror(f));
    // A byte pushed back at the file's start: the place stays 0.
    try testing.expectEqual(@as(c_int, 'a'), lb.ungetc('a', f));
    try testing.expectEqual(@as(c_long, 0), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 'a'), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 0), lb.fgetc(f));
    // Eight bytes are pushed back at most, and come out the last first.
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 50, libc.SEEK_SET));
    for (0..8) |i| try testing.expectEqual(@as(c_int, @intCast('a' + i)), lb.ungetc(@intCast('a' + i), f));
    try testing.expectEqual(libc.EOF, lb.ungetc('z', f));
    try testing.expectEqual(libc.EOF, lb.ungetc(libc.EOF, f));
    try testing.expectEqual(@as(c_long, 42), lb.ftell(f));
    var buffer: [10]u8 = undefined;
    try testing.expectEqual(@as(usize, 10), lb.fread(&buffer, 1, buffer.len, f));
    try testing.expectEqualSlices(u8, "hgfedcba\x32\x33", &buffer);
    try testing.expectEqual(@as(c_long, 52), lb.ftell(f));
    // A byte pushed back clears the end mark, need not be one the file
    // gave, and is no EOF when its high bit is set.
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 0, libc.SEEK_END));
    try testing.expectEqual(libc.EOF, lb.fgetc(f));
    try testing.expect(lb.feof(f) != 0);
    try testing.expectEqual(@as(c_int, 0xFF), lb.ungetc(0xFF, f));
    try testing.expectEqual(@as(c_int, 0), lb.feof(f));
    try testing.expectEqual(@as(c_int, 0xFF), lb.fgetc(f));
    try testing.expectEqual(libc.EOF, lb.fgetc(f));
    try testing.expect(lb.feof(f) != 0);
    // A write drops what is pushed back, and goes where ftell said the
    // stream was.
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 20, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 20), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 20), lb.ungetc(20, f));
    try testing.expectEqual(@as(c_int, 'W'), lb.fputc('W', f));
    try testing.expectEqual(@as(c_long, 21), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 21), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 19, libc.SEEK_SET));
    try testing.expectEqual(@as(usize, 3), lb.fread(&buffer, 1, 3, f));
    try testing.expectEqualSlices(u8, "\x13W\x15", buffer[0..3]);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));
    try rig.deinit();
}

test "libc: remove deletes a file and rename gives it another name, each with errno when it cannot" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try putFile(&rig, "WORK:old", "content");
    try testing.expectEqual(@as(c_int, 0), lb.rename("WORK:old", "WORK:new"));
    _ = takeErrno(lb);
    try testing.expect(lb.fopen("WORK:old", "r") == null);
    try testing.expectEqual(libc.ENOENT, takeErrno(lb));
    try expectFile(&rig, "WORK:new", "content");
    // A name that is taken is not taken over.
    try putFile(&rig, "WORK:other", "x");
    try testing.expectEqual(@as(c_int, -1), lb.rename("WORK:other", "WORK:new"));
    try testing.expectEqual(libc.EEXIST, takeErrno(lb));
    try expectFile(&rig, "WORK:new", "content");
    try expectFile(&rig, "WORK:other", "x");
    try testing.expectEqual(@as(c_int, -1), lb.rename("WORK:nothing", "WORK:something"));
    try testing.expectEqual(libc.ENOENT, takeErrno(lb));
    // A file a stream has open stays.
    const open = lb.fopen("WORK:new", "r") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, -1), lb.remove("WORK:new"));
    try testing.expectEqual(libc.EBUSY, takeErrno(lb));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(open));
    try testing.expectEqual(@as(c_int, 0), lb.remove("WORK:new"));
    try testing.expectEqual(@as(c_int, -1), lb.remove("WORK:new"));
    try testing.expectEqual(libc.ENOENT, takeErrno(lb));
    try testing.expectEqual(@as(c_int, 0), lb.remove("WORK:other"));
    try rig.deinit();
}

test "libc: fflush writes out one stream or all of them, and setvbuf says how much a stream holds back" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try putFile(&rig, "WORK:first", "....");
    const first = lb.fopen("WORK:first", "r+") orelse return error.NoStream;
    const second = lb.fopen("WORK:second", "a") orelse return error.NoStream;
    try testing.expect(lb.fputs("ab", first) >= 0);
    try testing.expect(lb.fputs("cd", second) >= 0);
    // dos holds the bytes back until they are asked out.
    try expectFile(&rig, "WORK:first", "....");
    try expectFile(&rig, "WORK:second", "");
    try testing.expectEqual(@as(c_int, 0), lb.fflush(null));
    try expectFile(&rig, "WORK:first", "ab..");
    try expectFile(&rig, "WORK:second", "cd");
    try testing.expect(lb.fputs("X", first) >= 0);
    try testing.expect(lb.fputs("Y", second) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fflush(first));
    try expectFile(&rig, "WORK:first", "abX.");
    try expectFile(&rig, "WORK:second", "cd");

    // Unbuffered, a byte is in the file when the call is back.
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(second, null, libc._IONBF, 0));
    try expectFile(&rig, "WORK:second", "cdY");
    try testing.expectEqual(@as(c_int, 'Z'), lb.fputc('Z', second));
    try testing.expect(lb.fputs("!!", second) >= 0);
    try expectFile(&rig, "WORK:second", "cdYZ!!");
    // With a buffer of the caller's, the bytes wait in it.
    var mine: [16]u8 = @splat('#');
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(second, &mine, libc._IOFBF, mine.len));
    try testing.expect(lb.fputs("mine", second) >= 0);
    try testing.expectEqualStrings("mine#", mine[0..5]);
    try expectFile(&rig, "WORK:second", "cdYZ!!");
    // A buffer that fills goes out.
    try testing.expect(lb.fputs("0123456789ab", second) >= 0);
    try expectFile(&rig, "WORK:second", "cdYZ!!mine0123456789ab");
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(second, null, libc._IOLBF, 64));
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(second, null, libc._IOFBF, 0));
    _ = takeErrno(lb);
    try testing.expectEqual(@as(c_int, -1), lb.setvbuf(second, null, 3, 64));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_int, -1), lb.setvbuf(second, null, libc._IOFBF, 1 << 32));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));

    // A stream that is read is left as it is.
    const reader = lb.fopen("WORK:first", "r") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 'a'), lb.fgetc(reader));
    try testing.expectEqual(@as(c_int, 0), lb.fflush(reader));
    try testing.expectEqual(@as(c_int, 'b'), lb.fgetc(reader));

    // No stream, and a pointer that is no stream of this opener's.
    try testing.expectEqual(libc.EOF, lb.fclose(null));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    var stranger: [64]u8 align(16) = @splat(0);
    try testing.expectEqual(libc.EOF, lb.fclose(@ptrCast(&stranger)));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));

    try testing.expectEqual(@as(c_int, 0), lb.fclose(reader));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(second));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(first));
    try rig.deinit();
}

test "libc: the standard streams are the process's handles, which are written out and left open" {
    var rig: Rig = undefined;
    try rig.init();
    const dl = rig.dl;
    try putFile(&rig, "WORK:in", "typed line\nmore\n");
    const in = dl.Open("WORK:in", dos.MODE_OLDFILE) orelse return error.NoFile;
    const out = dl.Open("WORK:out", dos.MODE_READWRITE) orelse return error.NoFile;
    const err = dl.Open("WORK:err", dos.MODE_READWRITE) orelse return error.NoFile;
    rig.proc.cis = in;
    rig.proc.cos = out;
    rig.proc.ces = err;
    // An opener that has the three handles.
    const lb = try rig.open();
    const stdin = lb.libc_stream(0).?;
    const stdout = lb.libc_stream(1).?;
    const stderr = lb.libc_stream(2).?;
    var buffer: [32]u8 = undefined;

    try testing.expectEqualStrings("typed line\n", std.mem.span(lb.fgets(&buffer, buffer.len, stdin).?));
    try testing.expect(lb.fputs("to out\n", stdout) >= 0);
    // The output waits in dos's buffer; the error stream holds nothing
    // back.
    var list = List{ .args = &.{int(5)} };
    try testing.expectEqual(@as(c_int, 8), lb.libc_print_stream(stderr, "error %d\n", &list.arguments));
    try testing.expectEqual(@as(c_int, '.'), lb.fputc('.', stderr));
    try expectFile(&rig, "WORK:out", "");
    try expectFile(&rig, "WORK:err", "error 5\n.");
    // The input is not written, the outputs are not read.
    try testing.expectEqual(libc.EOF, lb.fputc('x', stdin));
    try testing.expectEqual(libc.EOF, lb.fgetc(stdout));
    try testing.expectEqual(libc.EOF, lb.fgetc(stderr));
    lb.clearerr(stdin);
    lb.clearerr(stdout);
    lb.clearerr(stderr);

    // setvbuf on a handle that outlives the program: never the
    // caller's buffer, and the mode it had is put back at the close.
    const mode_before = out.buf_mode;
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(stdout, null, libc._IONBF, 0));
    try testing.expectEqual(@as(u8, @intCast(dos.stdio.BUF_NONE)), out.buf_mode);
    try expectFile(&rig, "WORK:out", "to out\n");
    try testing.expect(lb.fputs("unbuffered\n", stdout) >= 0);
    try expectFile(&rig, "WORK:out", "to out\nunbuffered\n");
    var mine: [64]u8 = @splat('#');
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(stdout, &mine, libc._IOFBF, mine.len));
    try testing.expectEqual(@as(u8, @intCast(dos.stdio.BUF_FULL)), out.buf_mode);
    try testing.expectEqual(@as(u32, mine.len), out.buf_size);
    try testing.expect(out.buf != @as(?[*]u8, &mine));
    try testing.expect(lb.fputs("held", stdout) >= 0);
    try testing.expectEqual(@as(u8, '#'), mine[0]);
    try expectFile(&rig, "WORK:out", "to out\nunbuffered\n");

    // A write the handler refuses shows when the buffer goes out; the
    // bytes stay for the next try.
    try testing.expectEqual(@as(c_int, 0), lb.ferror(stdout));
    const out_port = out.task;
    out.task = null;
    _ = takeErrno(lb);
    try testing.expectEqual(libc.EOF, lb.fflush(stdout));
    try testing.expect(takeErrno(lb) != 0);
    try testing.expect(lb.ferror(stdout) != 0);
    lb.clearerr(stdout);
    try testing.expectEqual(@as(c_long, -1), lb.ftell(stdout));
    try testing.expect(lb.ferror(stdout) != 0);
    lb.clearerr(stdout);
    try testing.expectEqual(@as(c_int, -1), lb.fseek(stdout, 0, libc.SEEK_SET));
    try testing.expect(lb.ferror(stdout) != 0);
    try testing.expectEqual(libc.EOF, lb.fflush(null));
    out.task = out_port;
    lb.clearerr(stdout);

    // fclose of a standard stream writes it out and leaves the handle
    // open; the stream is good for nothing after it.
    try testing.expectEqual(@as(c_int, 0), lb.fclose(stdout));
    try expectFile(&rig, "WORK:out", "to out\nunbuffered\nheld");
    try testing.expectEqual(mode_before, out.buf_mode);
    _ = takeErrno(lb);
    try testing.expectEqual(libc.EOF, lb.fputs("x", stdout));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expectEqual(libc.EOF, lb.fflush(stdout));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expectEqual(libc.EOF, lb.fclose(stdout));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    // Every stream written out passes over it.
    try testing.expectEqual(@as(c_int, 0), lb.fflush(null));
    try testing.expectEqual(@as(isize, 1), dl.Write(out, "!", 1));

    // A read the handler refuses: the error mark, not the end mark.
    try testing.expectEqual(@as(c_int, 0), lb.fseek(stdin, 0, libc.SEEK_SET));
    const in_port = in.task;
    in.task = null;
    try testing.expectEqual(libc.EOF, lb.fgetc(stdin));
    try testing.expect(takeErrno(lb) != 0);
    try testing.expect(lb.ferror(stdin) != 0);
    try testing.expectEqual(@as(c_int, 0), lb.feof(stdin));
    try testing.expect(lb.fgets(&buffer, buffer.len, stdin) == null);
    try testing.expectEqual(@as(usize, 0), lb.fread(&buffer, 1, 4, stdin));
    in.task = in_port;
    // The mark stays until it is cleared, though the next read is good.
    try testing.expectEqual(@as(c_int, 't'), lb.fgetc(stdin));
    try testing.expect(lb.ferror(stdin) != 0);
    lb.clearerr(stdin);
    try testing.expectEqual(@as(c_int, 0), lb.ferror(stdin));
    // An error mark from before does not make a file's end an error.
    try testing.expectEqual(@as(c_int, 0), lb.fseek(stdin, -5, libc.SEEK_END));
    in.task = null;
    try testing.expectEqual(libc.EOF, lb.fgetc(stdin));
    in.task = in_port;
    try testing.expect(lb.ferror(stdin) != 0);
    try testing.expectEqual(@as(c_int, 'm'), lb.fgetc(stdin));
    try testing.expect(lb.fgets(&buffer, 3, stdin) != null);
    try testing.expectEqualStrings("or", std.mem.span(@as([*:0]u8, @ptrCast(&buffer))));
    try testing.expectEqual(@as(usize, 2), lb.fread(&buffer, 1, 4, stdin));
    try testing.expect(lb.feof(stdin) != 0);
    try testing.expect(lb.fgets(&buffer, buffer.len, stdin) == null);

    // The error stream tells of a refusal at once; told by setvbuf to
    // buffer, it holds its bytes as any stream does.
    const err_port = err.task;
    err.task = null;
    try testing.expectEqual(libc.EOF, lb.fputs("lost", stderr));
    try testing.expect(takeErrno(lb) != 0);
    try testing.expect(lb.ferror(stderr) != 0);
    err.task = err_port;
    lb.clearerr(stderr);
    try testing.expectEqual(@as(c_int, 0), lb.fflush(stderr));
    try expectFile(&rig, "WORK:err", "error 5\n.lost");
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(stderr, null, libc._IOFBF, 0));
    try testing.expect(lb.fputs("\nlate\n", stderr) >= 0);
    try expectFile(&rig, "WORK:err", "error 5\n.lost");

    // The library closed: the error stream written out, the handles
    // the process's as before.
    hostSys().CloseLibrary(lb.lib());
    try expectFile(&rig, "WORK:err", "error 5\n.lost\nlate\n");
    try testing.expectEqual(@as(isize, 1), dl.Write(err, "!", 1));
    rig.proc.cis = null;
    rig.proc.cos = null;
    rig.proc.ces = null;
    try testing.expect(dl.Close(in));
    try testing.expect(dl.Close(out));
    try testing.expect(dl.Close(err));
    try expectFile(&rig, "WORK:out", "to out\nunbuffered\nheld!");
    try expectFile(&rig, "WORK:err", "error 5\n.lost\nlate\n!");
    try rig.deinit();
}

test "libc: a process without an error output has its output for the standard error stream" {
    var rig: Rig = undefined;
    try rig.init();
    const dl = rig.dl;
    const out = dl.Open("WORK:out", dos.MODE_READWRITE) orelse return error.NoFile;
    rig.proc.cos = out;
    const lb = try rig.open();
    const stdout = lb.libc_stream(1).?;
    const stderr = lb.libc_stream(2).?;
    const mode_before = out.buf_mode;
    // One handle, one buffer: what is written comes out in its order,
    // and a write to the error stream takes what waited with it.
    try testing.expect(lb.fputs("out, ", stdout) >= 0);
    try expectFile(&rig, "WORK:out", "");
    try testing.expect(lb.fputs("err, ", stderr) >= 0);
    try expectFile(&rig, "WORK:out", "out, err, ");
    // Both told how to buffer: the handle's own mode is put back when
    // the second of them is closed, whichever that is.
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(stdout, null, libc._IONBF, 0));
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(stderr, null, libc._IOFBF, 0));
    try testing.expectEqual(@as(u8, @intCast(dos.stdio.BUF_FULL)), out.buf_mode);
    try testing.expect(lb.fputs("out again, ", stdout) >= 0);
    // Closing the one leaves the other its handle, buffering as it
    // was told to.
    try testing.expectEqual(@as(c_int, 0), lb.fclose(stdout));
    try testing.expectEqual(@as(u8, @intCast(dos.stdio.BUF_FULL)), out.buf_mode);
    try testing.expect(lb.fputs("err again", stderr) >= 0);
    try testing.expectEqual(libc.EOF, lb.fputs("x", stdout));
    hostSys().CloseLibrary(lb.lib());
    try testing.expectEqual(mode_before, out.buf_mode);
    rig.proc.cos = null;
    try testing.expect(dl.Close(out));
    try expectFile(&rig, "WORK:out", "out, err, out again, err again");
    try rig.deinit();
}

test "libc: the standard streams of an opener without handles fail every call, and none crashes" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [8]u8 = undefined;
    for (0..3) |which| {
        const stream = lb.libc_stream(@intCast(which)).?;
        _ = takeErrno(lb);
        try testing.expectEqual(libc.EOF, lb.fgetc(stream));
        try testing.expectEqual(libc.EBADF, takeErrno(lb));
        try testing.expect(lb.ferror(stream) != 0);
        try testing.expectEqual(@as(c_int, 0), lb.feof(stream));
        lb.clearerr(stream);
        try testing.expectEqual(libc.EOF, lb.fputc('x', stream));
        try testing.expectEqual(libc.EBADF, takeErrno(lb));
        try testing.expect(lb.ferror(stream) != 0);
        try testing.expectEqual(libc.EOF, lb.fputs("x", stream));
        try testing.expectEqual(@as(usize, 0), lb.fread(&buffer, 1, 8, stream));
        try testing.expectEqual(@as(usize, 0), lb.fwrite(&buffer, 1, 8, stream));
        try testing.expect(lb.fgets(&buffer, buffer.len, stream) == null);
        try testing.expectEqual(libc.EOF, lb.ungetc('x', stream));
        try testing.expectEqual(@as(c_long, -1), lb.ftell(stream));
        try testing.expectEqual(@as(c_int, -1), lb.fseek(stream, 0, libc.SEEK_SET));
        try testing.expectEqual(@as(c_int, -1), lb.setvbuf(stream, null, libc._IONBF, 0));
        try testing.expectEqual(libc.EOF, lb.fflush(stream));
        var list = List{ .args = &.{int(1)} };
        try testing.expectEqual(@as(c_int, -1), lb.libc_print_stream(stream, "%d", &list.arguments));
        try testing.expectEqual(@as(usize, 0), list.asked);
        try testing.expectEqual(libc.EBADF, takeErrno(lb));
        try testing.expectEqual(libc.EOF, lb.fclose(stream));
        try testing.expectEqual(libc.EBADF, takeErrno(lb));
    }
    // Every stream written out: there is none to fail.
    try testing.expectEqual(@as(c_int, 0), lb.fflush(null));
    try rig.deinit();
}

test "libc: a write the disk has no room for sets the error mark, and errno says ENOSPC" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const big = lb.fopen("WORK:big", "w") orelse return error.NoStream;
    // The rig's machine has 128 KiB in all: the disk is full long
    // before these are written.
    const block: [1024]u8 = @splat('x');
    var blocks: usize = 0;
    _ = takeErrno(lb);
    while (blocks < 512) : (blocks += 1) {
        if (lb.fwrite(&block, 1, block.len, big) != block.len) break;
    }
    try testing.expect(blocks > 0 and blocks < 512);
    try testing.expectEqual(libc.ENOSPC, takeErrno(lb));
    try testing.expect(lb.ferror(big) != 0);
    _ = lb.fclose(big);
    try testing.expectEqual(@as(c_int, 0), lb.remove("WORK:big"));
    try rig.deinit();
}

test "libc: closing the library writes out and closes the streams a program left open" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = try rig.open();
    const left = lb.fopen("WORK:left", "w") orelse return error.NoStream;
    try testing.expect(lb.fputs("never closed", left) >= 0);
    const read = lb.fopen("WORK:read", "w+") orelse return error.NoStream;
    try testing.expect(lb.fputs("nor this", read) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fseek(read, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 'n'), lb.fgetc(read));
    // A stream with a buffer of the program's, which closing leaves be.
    var mine: [32]u8 = @splat('#');
    const buffered = lb.fopen("WORK:buffered", "w") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(buffered, &mine, libc._IOFBF, mine.len));
    try testing.expect(lb.fputs("in my buffer", buffered) >= 0);
    try testing.expectEqualStrings("in my buffer#", mine[0..13]);
    // One closed in between the others, which the list has to mend.
    const middle = lb.fopen("WORK:middle", "w") orelse return error.NoStream;
    const last = lb.fopen("WORK:last", "w") orelse return error.NoStream;
    try testing.expect(lb.fputs("last", last) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(middle));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(left));
    const again = lb.fopen("WORK:left", "a") orelse return error.NoStream;
    try testing.expect(lb.fputs(", then left open", again) >= 0);

    hostSys().CloseLibrary(lb.lib());
    try expectFile(&rig, "WORK:left", "never closed, then left open");
    try expectFile(&rig, "WORK:read", "nor this");
    try expectFile(&rig, "WORK:buffered", "in my buffer");
    try expectFile(&rig, "WORK:last", "last");
    // Nothing holds the files any more: each can be made anew.
    try putFile(&rig, "WORK:left", "again");
    try putFile(&rig, "WORK:read", "again");
    try rig.deinit();
}

test "libc: puts, putchar, getchar and perror are the standard streams', and rewind goes back to a stream's start" {
    var rig: Rig = undefined;
    try rig.init();
    const dl = rig.dl;
    try putFile(&rig, "WORK:in", "ab");
    const in = dl.Open("WORK:in", dos.MODE_OLDFILE) orelse return error.NoFile;
    const out = dl.Open("WORK:out", dos.MODE_READWRITE) orelse return error.NoFile;
    const err = dl.Open("WORK:err", dos.MODE_READWRITE) orelse return error.NoFile;
    rig.proc.cis = in;
    rig.proc.cos = out;
    rig.proc.ces = err;
    const lb = try rig.open();

    try testing.expectEqual(@as(c_int, 0), lb.puts("a line"));
    try testing.expectEqual(@as(c_int, 0), lb.puts(""));
    try testing.expectEqual(@as(c_int, '!'), lb.putchar('!'));
    try testing.expectEqual(@as(c_int, 0xE9), lb.putchar(0x1E9)); // its low 8 bits
    try testing.expectEqual(@as(c_int, 0), lb.fflush(lb.libc_stream(1).?));
    try expectFile(&rig, "WORK:out", "a line\n\n!\xe9");

    try testing.expectEqual(@as(c_int, 'a'), lb.getchar());
    try testing.expectEqual(@as(c_int, 'b'), lb.getchar());
    try testing.expectEqual(libc.EOF, lb.getchar());
    try testing.expect(lb.feof(lb.libc_stream(0).?) != 0);
    // rewind: the start again, and the end mark gone.
    lb.rewind(lb.libc_stream(0).?);
    try testing.expectEqual(@as(c_int, 0), lb.feof(lb.libc_stream(0).?));
    try testing.expectEqual(@as(c_long, 0), lb.ftell(lb.libc_stream(0).?));
    try testing.expectEqual(@as(c_int, 'a'), lb.getchar());
    // And the error mark, which fseek leaves.
    try testing.expectEqual(libc.EOF, lb.fputc('x', lb.libc_stream(0).?));
    try testing.expect(lb.ferror(lb.libc_stream(0).?) != 0);
    lb.rewind(lb.libc_stream(0).?);
    try testing.expectEqual(@as(c_int, 0), lb.ferror(lb.libc_stream(0).?));
    try testing.expectEqual(@as(c_int, 'a'), lb.getchar());

    // perror: errno's words, with what the program says in front or not.
    lb.libc_errno().* = libc.ENOENT;
    lb.perror("WORK:missing");
    lb.libc_errno().* = libc.ERANGE;
    lb.perror(null);
    lb.libc_errno().* = libc.ENOMEM;
    lb.perror("");
    lb.libc_errno().* = 0;
    lb.perror("fine");
    lb.libc_errno().* = 9999;
    lb.perror("odd");
    var want: [256]u8 = undefined;
    const text = try std.fmt.bufPrint(&want, "WORK:missing: {s}\n{s}\n{s}\nfine: {s}\nodd: {s}\n", .{
        std.mem.span(lb.strerror(libc.ENOENT)),
        std.mem.span(lb.strerror(libc.ERANGE)),
        std.mem.span(lb.strerror(libc.ENOMEM)),
        std.mem.span(lb.strerror(0)),
        std.mem.span(lb.strerror(9999)),
    });
    try expectFile(&rig, "WORK:err", text);

    hostSys().CloseLibrary(lb.lib());
    rig.proc.cis = null;
    rig.proc.cos = null;
    rig.proc.ces = null;
    try testing.expect(dl.Close(in));
    try testing.expect(dl.Close(out));
    try testing.expect(dl.Close(err));
    try rig.deinit();
}

test "libc: libc_complain and libc_assertion say their line on the standard error stream" {
    var rig: Rig = undefined;
    try rig.init();
    const dl = rig.dl;
    const err = dl.Open("WORK:err", dos.MODE_READWRITE) orelse return error.NoFile;
    rig.proc.ces = err;
    const lb = try rig.open();
    // The test's process has no name dos knows: the line alone.
    lb.libc_complain("aborted");
    lb.libc_assertion("x > 0", "dir/file.c", 415, "main");
    lb.libc_assertion("p != NULL", "f.c", 0, null);
    lb.libc_assertion("1 == 2", "g.c", 4294967295, "f");
    try expectFile(&rig, "WORK:err", "aborted\n" ++
        "dir/file.c:415: main: assertion failed: x > 0\n" ++
        "f.c:0: assertion failed: p != NULL\n" ++
        "g.c:4294967295: f: assertion failed: 1 == 2\n");
    hostSys().CloseLibrary(lb.lib());
    rig.proc.ces = null;
    try testing.expect(dl.Close(err));
    // An opener without an error output: nothing is said, nothing breaks.
    const quiet = try rig.open();
    quiet.libc_complain("nobody hears");
    quiet.libc_assertion("x", "f.c", 1, null);
    quiet.perror("nothing");
    try testing.expectEqual(libc.EOF, quiet.puts("nothing"));
    try testing.expectEqual(libc.EOF, quiet.putchar('x'));
    try testing.expectEqual(libc.EOF, quiet.getchar());
    hostSys().CloseLibrary(quiet.lib());
    try rig.deinit();
}
