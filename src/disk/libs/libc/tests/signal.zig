// SPDX-License-Identifier: MIT
//! Host tests of libc.library's `locale/` and `signal/` calls, through
//! the jump table.
//!
//! A signal's default action ends the program through the way out its
//! start hands the library, and does not come back: that is the C test
//! `csignal`'s to show, on a machine. Here: what `signal` keeps, what
//! `raise` calls, that Ctrl-C is SIGINT when a stream is written, and
//! that an opener who handed no way out is left alone.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const libc = sdk.libc;
const Rig = @import("rig.zig").Rig;
const LibCBase = @import("rig.zig").LibCBase;

const testing = std.testing;

fn sys() *sdk.interface.exec.ExecBase {
    return @import("host_rom").exec.SysBase.iface();
}

fn errno(lb: *LibCBase) c_int {
    return lb.libc_errno().*;
}

/// What the handlers below were called with, in the order they were.
var seen: [8]c_int = @splat(0);
var seen_count: usize = 0;

fn note(number: c_int) callconv(.c) void {
    seen[seen_count] = number;
    seen_count += 1;
}

fn noteTwice(number: c_int) callconv(.c) void {
    note(number);
    note(-number);
}

fn handler(function: libc.SignalFn) libc.SignalHandler {
    return @intFromPtr(function);
}

/// Whether Ctrl-C is waiting for the test's task, left as it was.
fn breakWaits() bool {
    return sys().SetSignal(0, 0) & exec.SIGBREAKF_CTRL_C != 0;
}

fn pressBreak() void {
    _ = sys().SetSignal(exec.SIGBREAKF_CTRL_C, exec.SIGBREAKF_CTRL_C);
}

test "libc: setlocale knows the C locale under its three names, and localeconv says what it says" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const categories = [_]c_int{ libc.LC_CTYPE, libc.LC_NUMERIC, libc.LC_TIME, libc.LC_COLLATE, libc.LC_MONETARY, libc.LC_MESSAGES, libc.LC_ALL };
    for (categories) |category| {
        // Asked, and asked for by each of its names.
        try testing.expectEqualStrings("C", std.mem.span(lb.setlocale(category, null).?));
        try testing.expectEqualStrings("C", std.mem.span(lb.setlocale(category, "C").?));
        try testing.expectEqualStrings("C", std.mem.span(lb.setlocale(category, "POSIX").?));
        try testing.expectEqualStrings("C", std.mem.span(lb.setlocale(category, "").?));
        // No other is there, and asking for one changes nothing.
        try testing.expect(lb.setlocale(category, "de_DE.UTF-8") == null);
        try testing.expect(lb.setlocale(category, "c") == null);
        try testing.expect(lb.setlocale(category, "C.UTF-8") == null);
        try testing.expect(lb.setlocale(category, "en_US") == null);
        try testing.expectEqualStrings("C", std.mem.span(lb.setlocale(category, null).?));
    }
    try testing.expect(lb.setlocale(-1, "C") == null);
    try testing.expect(lb.setlocale(7, null) == null);
    try testing.expect(lb.setlocale(libc.LC_ALL, null).? == lb.setlocale(libc.LC_TIME, "C").?);

    const conv = lb.localeconv();
    try testing.expect(lb.localeconv() == conv);
    try testing.expectEqualStrings(".", std.mem.span(conv.decimal_point));
    for ([_][*:0]const u8{
        conv.thousands_sep,     conv.grouping,     conv.int_curr_symbol, conv.currency_symbol, conv.mon_decimal_point,
        conv.mon_thousands_sep, conv.mon_grouping, conv.positive_sign,   conv.negative_sign,
    }) |text| try testing.expectEqualStrings("", std.mem.span(text));
    const char_max: c_char = std.math.maxInt(c_char);
    for ([_]c_char{
        conv.int_frac_digits,   conv.frac_digits,        conv.p_cs_precedes,   conv.p_sep_by_space,    conv.n_cs_precedes,
        conv.n_sep_by_space,    conv.p_sign_posn,        conv.n_sign_posn,     conv.int_p_cs_precedes, conv.int_p_sep_by_space,
        conv.int_n_cs_precedes, conv.int_n_sep_by_space, conv.int_p_sign_posn, conv.int_n_sign_posn,
    }) |number| try testing.expectEqual(char_max, number);
    // What the library writes and reads is what the locale says.
    try testing.expectEqual(@as(f64, 1.5), lb.strtod("1.5", null));
    try rig.deinit();
}

test "libc: signal keeps a handler for each of the six signals, and raise calls it" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const six = [_]c_int{ libc.SIGINT, libc.SIGILL, libc.SIGABRT, libc.SIGFPE, libc.SIGSEGV, libc.SIGTERM };
    try testing.expectEqualSlices(c_int, &.{ 2, 4, 6, 8, 11, 15 }, &six);
    seen_count = 0;

    for (six) |number| {
        // The default action at first; what was set before, after.
        try testing.expectEqual(libc.SIG_DFL, lb.signal(number, handler(&note)));
        try testing.expectEqual(handler(&note), lb.signal(number, handler(&noteTwice)));
        try testing.expectEqual(handler(&noteTwice), lb.signal(number, handler(&note)));
        // The handler is called with the number, before raise answers,
        // and stays the handler.
        const before = seen_count;
        try testing.expectEqual(@as(c_int, 0), lb.raise(number));
        try testing.expectEqual(before + 1, seen_count);
        try testing.expectEqual(number, seen[before]);
        try testing.expectEqual(@as(c_int, 0), lb.raise(number));
        try testing.expectEqual(before + 2, seen_count);
        seen_count = before;
        // Ignored: nothing happens.
        try testing.expectEqual(handler(&note), lb.signal(number, libc.SIG_IGN));
        try testing.expectEqual(@as(c_int, 0), lb.raise(number));
        try testing.expectEqual(before, seen_count);
        try testing.expectEqual(libc.SIG_IGN, lb.signal(number, handler(&noteTwice)));
    }
    // Each signal has its own.
    try testing.expectEqual(handler(&noteTwice), lb.signal(libc.SIGTERM, handler(&note)));
    seen_count = 0;
    try testing.expectEqual(@as(c_int, 0), lb.raise(libc.SIGTERM));
    try testing.expectEqual(@as(c_int, 0), lb.raise(libc.SIGFPE));
    try testing.expectEqualSlices(c_int, &.{ libc.SIGTERM, libc.SIGFPE, -libc.SIGFPE }, seen[0..seen_count]);

    // What is no signal.
    for ([_]c_int{ 0, 1, 3, 9, 16, 64, -1, std.math.maxInt(c_int), std.math.minInt(c_int) }) |number| {
        lb.libc_errno().* = 0;
        try testing.expectEqual(libc.SIG_ERR, lb.signal(number, handler(&note)));
        try testing.expectEqual(libc.EINVAL, errno(lb));
        lb.libc_errno().* = 0;
        try testing.expectEqual(@as(c_int, -1), lb.raise(number));
        try testing.expectEqual(libc.EINVAL, errno(lb));
    }
    lb.libc_errno().* = 0;
    try testing.expectEqual(libc.SIG_ERR, lb.signal(libc.SIGINT, libc.SIG_ERR));
    try testing.expectEqual(libc.EINVAL, errno(lb));

    // The default action has no program to end here - no start handed a
    // way out: raise says so and comes back.
    try testing.expectEqual(handler(&noteTwice), lb.signal(libc.SIGABRT, libc.SIG_DFL));
    lb.libc_errno().* = 0;
    seen_count = 0;
    try testing.expectEqual(@as(c_int, -1), lb.raise(libc.SIGABRT));
    try testing.expectEqual(libc.ENOSYS, errno(lb));
    try testing.expectEqual(@as(usize, 0), seen_count);

    // Another opener has its own six.
    const other = try rig.open();
    try testing.expectEqual(libc.SIG_DFL, other.signal(libc.SIGTERM, libc.SIG_IGN));
    try testing.expectEqual(handler(&note), lb.signal(libc.SIGTERM, handler(&note)));
    sys().CloseLibrary(other.lib());
    try rig.deinit();
}

test "libc: Ctrl-C is SIGINT when a stream is written, for an opener that listens" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const file = lb.fopen("WORK:written", "w").?;
    _ = sys().SetSignal(0, exec.SIGBREAKF_CTRL_C);
    seen_count = 0;

    // Nobody said what SIGINT does and there is no program to end: the
    // break is the task's, and a write leaves it there.
    pressBreak();
    try testing.expect(lb.fputs("one\n", file) >= 0);
    try testing.expect(breakWaits());
    try testing.expectEqual(@as(usize, 0), seen_count);

    // With a handler the next write takes the break and calls it, once.
    try testing.expectEqual(libc.SIG_DFL, lb.signal(libc.SIGINT, handler(&note)));
    try testing.expect(lb.fputs("two\n", file) >= 0);
    try testing.expect(!breakWaits());
    try testing.expectEqualSlices(c_int, &.{libc.SIGINT}, seen[0..seen_count]);
    try testing.expect(lb.fputs("three\n", file) >= 0);
    try testing.expectEqual(@as(usize, 1), seen_count);
    // Every write looks: a character, a formatted line.
    pressBreak();
    try testing.expectEqual(@as(c_int, 'x'), lb.fputc('x', file));
    try testing.expectEqual(@as(usize, 2), seen_count);
    try testing.expect(!breakWaits());

    // Ignored: the break is taken and nothing happens.
    _ = lb.signal(libc.SIGINT, libc.SIG_IGN);
    pressBreak();
    try testing.expect(lb.fputs("four\n", file) >= 0);
    try testing.expect(!breakWaits());
    try testing.expectEqual(@as(usize, 2), seen_count);

    // Back to the default: left alone again.
    _ = lb.signal(libc.SIGINT, libc.SIG_DFL);
    pressBreak();
    try testing.expect(lb.fputs("five\n", file) >= 0);
    try testing.expect(breakWaits());
    _ = sys().SetSignal(0, exec.SIGBREAKF_CTRL_C);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(file));
    try rig.deinit();
}
