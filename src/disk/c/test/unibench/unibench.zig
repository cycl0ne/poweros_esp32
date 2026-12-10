// SPDX-License-Identifier: MIT
//! UniBench: what a call of unicode.library costs against the same
//! look-up compiled into the caller. Built against the SDK, with
//! unicode.library's tables compiled in for the comparison (the build's
//! `unicode_tables`).
//!
//!   UniBench ROUNDS/K/N,CONSOLE/S
//!
//! A text of 520 bytes - English, German with its marks, Greek,
//! Japanese, Hindi, emoji with skin tones and joiners - is walked ROUNDS
//! times (200) each way:
//!
//! - **width**, **class**, **fold**: a character at a time, the cells it
//!   takes, its class, its folding.
//! - **clusters**: a cluster at a time, where it ends.
//! - **compare**: two names of 40 bytes compared once folded, 100 times
//!   a round.
//!
//! With CONSOLE the text is written ROUNDS times instead, a line of it
//! after another, into a window of the console (`CON:`), and the time
//! that takes is given: what the console's handler, the console device
//! and graphics.library make of a long text, a machine against itself
//! before and after a change.
//!
//! Each line gives the time per character, cluster or compare through
//! the library, then compiled in, and the difference: what the call
//! costs. A sum of every answer is printed so neither way can be left
//! out by the compiler, and the two sums must agree. Ctrl-C stops it.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const timer = sdk.devices.timer;
const utf8 = sdk.utility.utf8;
const unicode = @import("unicode_tables");
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const TimerBase = sdk.interface.timer.TimerBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "UniBench";
const VERSION_STRING = "\x00$VER: UniBench 1.0 (08.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "ROUNDS/K/N,CONSOLE/S";
const arg_rounds = 0;
const arg_console = 1;
const default_rounds: u32 = 200;
const compares_per_round = 100;

/// What the walks read.
const text = "The quick brown fox jumps over the lazy dog. " ++
    "Grüße aus Köln: Straße, Öl, Ärger, Übermut, e\u{301}tude. " ++
    "Ἐν ἀρχῇ ἦν ὁ λόγος, καὶ ὁ λόγος ἦν πρὸς τὸν θεόν. " ++
    "日本語のテキストを表示します。漢字とかなを混ぜた文です。 " ++
    "यह हिन्दी का एक वाक्य है, जिसमें मात्राएँ हैं। " ++
    "\u{1F44B}\u{1F3FD} \u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467} \u{2764}\u{FE0F} \u{1F1E9}\u{1F1EA} " ++
    "The end of the text, in ASCII again, as most of what a console shows.";

const one = "Documents/Projects/Ärger mit Übermut.txt";
const other = "documents/projects/ärger mit übermut.TXT";

const Run = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ub: *UnicodeBase,
    timer_base: *TimerBase,
    rounds: u32,
    /// The text and the names, copied into memory at run time: what the
    /// compiler cannot know, so neither way is worked out ahead.
    text: []const u8 = "",
    one: []const u8 = "",
    other: []const u8 = "",
    broken: bool = false,

    /// The E-clock in nanoseconds.
    fn now(run: *Run) u64 {
        var value: timer.EClockVal = .{};
        const rate = run.timer_base.ReadEClock(&value);
        const count = value.toTicks();
        return count / rate * 1_000_000_000 + count % rate * 1_000_000_000 / rate;
    }

    fn stopped(run: *Run) bool {
        if (run.broken) return true;
        if (run.dl.CheckSignal(exec.SIGBREAKF_CTRL_C) == 0) return false;
        _ = run.dl.PutStr("***Break\n");
        run.broken = true;
        return true;
    }

    /// `what`: `count` steps each way, the times and the sums.
    fn report(run: *Run, what: [*:0]const u8, count: u64, called: u64, compiled: u64, sums: [2]u64) void {
        const each_called = called * 10 / @max(count, 1);
        const each_compiled = compiled * 10 / @max(count, 1);
        const cost: i64 = @as(i64, @intCast(each_called)) - @as(i64, @intCast(each_compiled));
        const sign: [*:0]const u8 = if (cost < 0) "-" else "+";
        const size: u64 = @abs(cost);
        _ = Printf(run.dl, "  %-9s %8lu  called %5lu.%lu ns  compiled in %5lu.%lu ns  %s%lu.%lu ns%s\n", .{
            what,               count, each_called / 10, each_called % 10, each_compiled / 10,
            each_compiled % 10, sign,  size / 10,        size % 10,        if (sums[0] == sums[1]) "" else "  (the sums differ)",
        });
    }
};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);

    var argv: [2]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    const rounds: u32 = if (argv[arg_rounds] == 0) default_rounds else @max(@as(u32, @bitCast(@as(*const i32, @ptrFromInt(argv[arg_rounds])).*)), 1);

    const opened = sys.OpenLibrary(sdk.unicode.UNICODENAME, 1) orelse {
        _ = Printf(dl, "%s: no %s\n", .{ COMMAND_NAME, sdk.unicode.UNICODENAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(opened);
    var clock: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &clock.node, 0) != 0) return dos.RETURN_FAIL;
    defer sys.CloseDevice(&clock.node);
    var run = Run{ .sys = sys, .dl = dl, .ub = @ptrCast(opened), .timer_base = @ptrCast(@alignCast(clock.node.device.?)), .rounds = rounds };
    const copies: [*]u8 = @ptrCast(sys.AllocVec(text.len + one.len + other.len, exec.MEMF_ANY) orelse return dos.RETURN_FAIL);
    defer sys.FreeVec(copies);
    @memcpy(copies[0..text.len], text);
    @memcpy(copies[text.len..][0..one.len], one);
    @memcpy(copies[text.len + one.len ..][0..other.len], other);
    run.text = copies[0..text.len];
    run.one = copies[text.len..][0..one.len];
    run.other = copies[text.len + one.len ..][0..other.len];

    if (argv[arg_console] != 0) return console(&run);
    _ = Printf(dl, "%s: %lu rounds over %lu bytes; per step, through unicode.library and compiled in, and what the call costs\n", .{ COMMAND_NAME, @as(u64, rounds), @as(u64, text.len) });
    const walks = [_]*const fn (*Run, bool) [2]u64{ width, class, fold, clusters, compare };
    const names = [_][*:0]const u8{ "width", "class", "fold", "clusters", "compare" };
    for (walks, names) |walk, name| {
        var sums: [2]u64 = undefined;
        var times: [2]u64 = undefined;
        var count: u64 = 0;
        for ([2]bool{ true, false }, 0..) |called, at| {
            const started = run.now();
            const result = walk(&run, called);
            times[at] = run.now() - started;
            sums[at] = result[0];
            count = result[1];
            if (run.broken) return dos.RETURN_WARN;
        }
        run.report(name, count, times[0], times[1], sums);
    }
    return dos.RETURN_OK;
}

/// The text written ROUNDS times into a window of the console, a line at
/// a time, and how long that took.
fn console(run: *Run) i32 {
    const window = run.dl.Open("CON:0/0/800/480/UniBench", dos.MODE_NEWFILE) orelse {
        _ = run.dl.PrintFault(run.dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    var written: u64 = 0;
    const started = run.now();
    for (0..run.rounds) |_| {
        if (run.stopped()) break;
        written += @intCast(@max(run.dl.Write(window, run.text.ptr, @intCast(run.text.len)), 0));
        written += @intCast(@max(run.dl.Write(window, "\n", 1), 0));
    }
    const took = run.now() - started;
    _ = run.dl.Close(window);
    if (run.broken) return dos.RETURN_WARN;
    _ = Printf(run.dl, "%s: %lu bytes into a console window in %lu.%03lu ms, %lu bytes a millisecond\n", .{
        COMMAND_NAME, written, took / 1_000_000, took / 1000 % 1000, written * 1_000_000 / @max(took, 1),
    });
    return dos.RETURN_OK;
}

/// Each walk: the sum of its answers, and how many steps it took.
fn width(run: *Run, called: bool) [2]u64 {
    var sum: u64 = 0;
    var steps: u64 = 0;
    for (0..run.rounds) |_| {
        if (run.stopped()) break;
        var at: usize = 0;
        while (at < run.text.len) : (steps += 1) {
            const char = utf8.next(run.text, &at);
            sum += if (called) run.ub.CharWidth(char) else unicode.width(char);
        }
    }
    return .{ sum, steps };
}

fn class(run: *Run, called: bool) [2]u64 {
    var sum: u64 = 0;
    var steps: u64 = 0;
    for (0..run.rounds) |_| {
        if (run.stopped()) break;
        var at: usize = 0;
        while (at < run.text.len) : (steps += 1) {
            const char = utf8.next(run.text, &at);
            sum += @intFromEnum(if (called) run.ub.CharClass(char) else unicode.class(char));
        }
    }
    return .{ sum, steps };
}

fn fold(run: *Run, called: bool) [2]u64 {
    var sum: u64 = 0;
    var steps: u64 = 0;
    for (0..run.rounds) |_| {
        if (run.stopped()) break;
        var at: usize = 0;
        while (at < run.text.len) : (steps += 1) {
            const char = utf8.next(run.text, &at);
            sum += if (called) run.ub.FoldChar(char) else unicode.fold(char);
        }
    }
    return .{ sum, steps };
}

fn clusters(run: *Run, called: bool) [2]u64 {
    var sum: u64 = 0;
    var steps: u64 = 0;
    for (0..run.rounds) |_| {
        if (run.stopped()) break;
        var at: usize = 0;
        while (at < run.text.len) : (steps += 1) {
            at = if (called) run.ub.ClusterEnd(run.text.ptr, run.text.len, at) else unicode.clusterEnd(run.text, at);
            sum += at;
        }
    }
    return .{ sum, steps };
}

fn compare(run: *Run, called: bool) [2]u64 {
    var sum: u64 = 0;
    var steps: u64 = 0;
    for (0..run.rounds) |_| {
        if (run.stopped()) break;
        for (0..compares_per_round) |_| {
            // The lengths read anew each time: a compare compiled in has
            // no effects, and would otherwise be made once a round.
            const one_length = @as(*volatile usize, &run.one.len).*;
            const other_length = @as(*volatile usize, &run.other.len).*;
            const order = if (called) run.ub.CompareFolded(run.one.ptr, one_length, run.other.ptr, other_length) else unicode.compareFolded(run.one.ptr[0..one_length], run.other.ptr[0..other_length]);
            sum +%= @as(u64, @bitCast(@as(i64, order))) +% 1;
            steps += 1;
        }
    }
    return .{ sum, steps };
}
