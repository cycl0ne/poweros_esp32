// SPDX-License-Identifier: MIT
//! RegExp: regexp.library tried on the machine. Built against the SDK
//! only.
//!
//!   RegExp PATTERN,TEXT,FLAGS,ALL/S,REPLACE/K,CHECK/S,STACK/S
//!
//! With a PATTERN it is compiled with FLAGS, letters of `imsuvy`, and
//! the time that took printed - or the error, and the byte it stopped
//! at. With a TEXT the pattern is matched from its start: each group of
//! the match, its number, its name where it has one, its bytes and what
//! they hold, and the time; with ALL every match in turn, the next from
//! the end of the one before (a character on past an empty one). With
//! REPLACE the text with the first match - with ALL every match -
//! replaced by REPLACE's template (`$&`, `$1`, `$<name>`, ...).
//!
//! CHECK runs a set of patterns over texts and holds the answers and
//! groups against the host tests' - text read as UTF-8 both ways, stray
//! bytes, Latin-1, case folding, lookbehind, the properties, the `v`
//! flag's class sets, a sticky match -, replacing and escaping, and an
//! error found at its byte; it prints a line for each that fails and a
//! count. The checks of properties are left out, and counted, where
//! unicode.library has no sets.
//!
//! STACK measures how much of the task's stack compiling takes: groups
//! nested 1, 2, 4, ... deep around a letter, around a class of ranges
//! and around a property, each compiled caseless, its characters mapped
//! through unicode.library, and classes nested in the `v` flag's way,
//! until the library refuses the depth with its nesting error rather
//! than run out of stack, and then the deepest it takes. The stack
//! below this program's frame is filled with a pattern first and looked
//! at after: the bytes taken, what one level more takes, and at the
//! deepest how much of the stack was left untouched above the guard at
//! its bottom.
//!
//! The return code is 0, 10 when a check fails or a pattern does not
//! compile, 20 when the library cannot be opened.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const regexp = sdk.regexp;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const RegExpBase = sdk.interface.regexp.RegExpBase;
const TimerBase = sdk.interface.timer.TimerBase;
const timer = sdk.devices.timer;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "RegExp";
const VERSION_STRING = "\x00$VER: RegExp 1.0 (09.12.2026)\r\n";

const template = "PATTERN,TEXT,FLAGS,ALL/S,REPLACE/K,CHECK/S,STACK/S";
const arg_pattern = 0;
const arg_text = 1;
const arg_flags = 2;
const arg_all = 3;
const arg_replace = 4;
const arg_check = 5;
const arg_stack = 6;

/// The groups a match is given room for.
const most_groups = 64;

const Run = struct {
    sys: *ExecBase,
    dl: *DosBase,
    rb: *RegExpBase,
    clock: ?*TimerBase = null,
    passed: u32 = 0,
    failed: u32 = 0,
    /// The checks of properties where unicode.library has no sets.
    skipped: u32 = 0,

    fn check(run: *Run, name: [*:0]const u8, good: bool) void {
        if (good) {
            run.passed += 1;
        } else {
            run.failed += 1;
            _ = Printf(run.dl, "%s: FAIL %s\n", .{ COMMAND_NAME, name });
        }
    }

    fn write(run: *Run, bytes: []const u8) void {
        if (bytes.len != 0) _ = run.dl.Write(run.dl.Output(), bytes.ptr, @intCast(bytes.len));
    }

    /// The E-clock in microseconds; 0 without timer.device.
    fn micros(run: *Run) u64 {
        const clock = run.clock orelse return 0;
        var value: timer.EClockVal = .{};
        const rate_hz = clock.ReadEClock(&value);
        const count = @as(u64, value.hi) << 32 | value.lo;
        return count / rate_hz * 1_000_000 + count % rate_hz * 1_000_000 / rate_hz;
    }
};

/// The library's flags by their letters; null for a letter that is none.
fn flagsOf(letters: []const u8) ?u32 {
    var flags: u32 = 0;
    for (letters) |letter| flags |= switch (letter) {
        'i' => regexp.REGEXPF_IGNORECASE,
        'm' => regexp.REGEXPF_MULTILINE,
        's' => regexp.REGEXPF_DOTALL,
        'u' => regexp.REGEXPF_UNICODE,
        'v' => regexp.REGEXPF_UNICODESETS,
        'y' => regexp.REGEXPF_STICKY,
        else => return null,
    };
    return flags;
}

fn printFault(run: *Run, report: regexp.Error) void {
    var words: [160]u8 = undefined;
    _ = run.rb.Fault(report.code, COMMAND_NAME, &words, words.len);
    _ = Printf(run.dl, "%s at byte %lu\n", .{ @as([*:0]const u8, @ptrCast(&words)), @as(u64, report.offset) });
}

// --- PATTERN TEXT: one pattern tried ------------------------------------------

fn tryPattern(run: *Run, pattern: []const u8, text: ?[]const u8, flags: u32, all: bool, replacement: ?[*:0]const u8) bool {
    const rb = run.rb;
    var report = regexp.Error{};
    const compile_start = run.micros();
    const re = rb.CompileRegExp(pattern.ptr, pattern.len, flags, &report) orelse {
        printFault(run, report);
        return false;
    };
    defer rb.FreeRegExp(re);
    const groups = rb.CountRegExpGroups(re);
    _ = Printf(run.dl, "compiled in %ld us, %u groups with the whole match\n", .{ run.micros() - compile_start, groups });
    const subject = text orelse return true;

    var captures: [most_groups]regexp.Capture = undefined;
    if (groups > most_groups) {
        _ = Printf(run.dl, "%s: more than %u groups, not matched\n", .{ COMMAND_NAME, @as(u32, most_groups) });
        return false;
    }
    var start: usize = 0;
    var matches: u32 = 0;
    while (start <= subject.len) {
        const match_start = run.micros();
        const result = rb.MatchRegExp(re, subject.ptr, subject.len, start, &captures, 0);
        const took = run.micros() - match_start;
        if (result < 0) {
            var words: [160]u8 = undefined;
            _ = rb.Fault(result, COMMAND_NAME, &words, words.len);
            _ = Printf(run.dl, "%s\n", .{@as([*:0]const u8, @ptrCast(&words))});
            return false;
        }
        if (result == 0) {
            if (matches == 0) _ = Printf(run.dl, "no match (%ld us)\n", .{took});
            break;
        }
        matches += 1;
        _ = Printf(run.dl, "match %u (%ld us)\n", .{ matches, took });
        for (captures[0..groups], 0..) |capture, index| {
            _ = Printf(run.dl, "  %u", .{@as(u32, @intCast(index))});
            if (rb.GetRegExpGroupName(re, @intCast(index))) |name| _ = Printf(run.dl, " <%s>", .{name});
            if (capture.start == regexp.REGEXP_UNSET) {
                _ = Printf(run.dl, " -\n", .{});
                continue;
            }
            _ = Printf(run.dl, " %lu-%lu: ", .{ @as(u64, capture.start), @as(u64, capture.end) });
            run.write(subject[capture.start..capture.end]);
            run.write("\n");
        }
        if (!all) break;
        const whole = captures[0];
        start = if (whole.end > whole.start) whole.end else whole.end + 1;
    }
    if (replacement) |with| {
        var length: usize = 0;
        const replaced = rb.ReplaceRegExp(re, subject.ptr, subject.len, with, if (all) regexp.REGEXPRF_ALL else 0, &length) orelse {
            _ = Printf(run.dl, "%s: not replaced\n", .{COMMAND_NAME});
            return false;
        };
        defer run.sys.FreeVec(replaced);
        run.write(replaced[0..length]);
        run.write("\n");
    }
    return true;
}

// --- CHECK: answers held against the host tests' -----------------------------

const Case = struct {
    pattern: []const u8,
    flags: []const u8 = "",
    text: []const u8,
    start: usize = 0,
    latin1: bool = false,
    result: i32,
    /// Each group's start and end, -1 for none.
    groups: []const i32 = &.{},
};

const cases = [_]Case{
    .{ .pattern = "(a|ab)(c|bcd)(d*)", .text = "abcd", .result = 1, .groups = &.{ 0, 4, 0, 1, 1, 4, 4, 4 } },
    .{ .pattern = "a{2,3}?", .text = "aaaa", .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "^b", .flags = "m", .text = "a\nb", .result = 1, .groups = &.{ 2, 3 } },
    .{ .pattern = "\\bfoo\\b", .text = "a foo b", .result = 1, .groups = &.{ 2, 5 } },
    .{ .pattern = "(?<n>a)\\k<n>", .text = "xaa", .result = 1, .groups = &.{ 1, 3, 1, 2 } },
    .{ .pattern = "(?=(a+))a*b\\1", .text = "baaabac", .result = 1, .groups = &.{ 3, 6, 3, 4 } },
    .{ .pattern = "(?<=\\$)\\d+", .text = "cost $42", .result = 1, .groups = &.{ 6, 8 } },
    .{ .pattern = "(?<=(\\d)(\\d))x", .text = "12x", .result = 1, .groups = &.{ 2, 3, 0, 1, 1, 2 } },
    .{ .pattern = "(?<=\\1(a))b", .flags = "i", .text = "Aab", .result = 1, .groups = &.{ 2, 3, 1, 2 } },
    .{ .pattern = "(z)((a+)?(b+)?(c))*", .text = "zaacbbbcac", .result = 1, .groups = &.{ 0, 10, 0, 1, 8, 10, 8, 9, -1, -1, 9, 10 } },
    .{ .pattern = "(?:(?<y>a)|(?<y>b))\\k<y>", .text = "bb", .result = 1, .groups = &.{ 0, 2, -1, -1, 0, 1 } },
    .{ .pattern = "a", .flags = "y", .text = "ba", .result = 0 },
    .{ .pattern = "a", .flags = "y", .text = "ba", .start = 1, .result = 1, .groups = &.{ 1, 2 } },
    .{ .pattern = "(?:a|b)*c", .text = "ab" ** 200 ++ "c", .result = 1, .groups = &.{ 0, 401 } },
    // Characters above U+FFFF, stray bytes, a start inside a character.
    .{ .pattern = "^.$", .text = "\u{1F600}", .result = 1, .groups = &.{ 0, 4 } },
    .{ .pattern = "\\u{1F600}", .flags = "u", .text = "x\u{1F600}", .result = 1, .groups = &.{ 1, 5 } },
    .{ .pattern = "\\uDCFF", .text = "a\xffb", .result = 1, .groups = &.{ 1, 2 } },
    .{ .pattern = "(?<=\u{e9}\\uDCA9)x", .text = "\xc3\xa9\xa9x", .result = 1, .groups = &.{ 3, 4 } },
    .{ .pattern = "(?<=(.)\\1)$", .text = "\u{1F600}\u{1F600}", .result = 1, .groups = &.{ 8, 8, 4, 8 } },
    .{ .pattern = "", .text = "\u{1F600}", .start = 1, .result = 1, .groups = &.{ 4, 4 } },
    .{ .pattern = "\u{e9}", .flags = "i", .text = "x\xc9", .latin1 = true, .result = 1, .groups = &.{ 1, 2 } },
    .{ .pattern = "^...$", .text = "\xc3\xa9x", .latin1 = true, .result = 1, .groups = &.{ 0, 3 } },
    // Case folding: the simple folding with u, upper case without.
    .{ .pattern = "\u{212a}", .flags = "iu", .text = "k", .result = 1, .groups = &.{ 0, 1 } },
    .{ .pattern = "\u{212a}", .flags = "i", .text = "k", .result = 0 },
    .{ .pattern = "\\W", .flags = "iu", .text = "\u{17f}", .result = 0 },
    .{ .pattern = "(k)\\1", .flags = "iu", .text = "k\u{212a}", .result = 1, .groups = &.{ 0, 4, 0, 1 } },
    // Properties, and the v flag's sets and strings.
    .{ .pattern = "\\p{Script=Greek}+", .flags = "u", .text = "abc \u{3b1}\u{3b2}\u{3b3}", .result = 1, .groups = &.{ 4, 10 } },
    .{ .pattern = "\\p{Lu}", .flags = "u", .text = "abc\u{c4}", .result = 1, .groups = &.{ 3, 5 } },
    .{ .pattern = "[\\p{L}--[a-z]]+", .flags = "v", .text = "abc\u{c4}\u{d6}x", .result = 1, .groups = &.{ 3, 7 } },
    .{ .pattern = "[\\q{abc|ab}]c", .flags = "v", .text = "abc", .result = 1, .groups = &.{ 0, 3 } },
    .{ .pattern = "^\\p{RGI_Emoji_Modifier_Sequence}$", .flags = "v", .text = "\u{1F44D}\u{1F3FD}", .result = 1, .groups = &.{ 0, 8 } },
    .{ .pattern = "[\\q{KK}]", .flags = "iv", .text = "kk", .result = 1, .groups = &.{ 0, 2 } },
    // Modifiers.
    .{ .pattern = "(?i:a)b", .text = "Ab", .result = 1, .groups = &.{ 0, 2 } },
    .{ .pattern = "(?-i:a)b", .flags = "i", .text = "AB", .result = 0 },
};

fn checks(run: *Run) void {
    const rb = run.rb;
    var name: [96]u8 = undefined;
    for (cases, 0..) |case, number| {
        const label = std.fmt.bufPrintZ(&name, "match {d}: /{s}/{s}", .{ number + 1, case.pattern[0..@min(case.pattern.len, 48)], case.flags }) catch "match";
        var report = regexp.Error{};
        const re = rb.CompileRegExp(case.pattern.ptr, case.pattern.len, flagsOf(case.flags).?, &report) orelse {
            // unicode.library without its sets, as an ESP32's ROM may
            // be, knows no property: such a case is left out.
            if (report.code == regexp.REGEXPERR_PROPERTY and std.mem.indexOf(u8, case.pattern, "\\p{") != null) {
                run.skipped += 1;
                continue;
            }
            run.check(label, false);
            continue;
        };
        defer rb.FreeRegExp(re);
        var captures: [16]regexp.Capture = undefined;
        const count = rb.CountRegExpGroups(re);
        if (count > captures.len) {
            run.check(label, false);
            continue;
        }
        const result = rb.MatchRegExp(re, case.text.ptr, case.text.len, case.start, &captures, if (case.latin1) regexp.REGEXPMF_LATIN1 else 0);
        var good = result == case.result;
        if (good and result == 1) {
            good = case.groups.len == 2 * count;
            if (good) for (captures[0..count], 0..) |capture, group| {
                const want_start = case.groups[2 * group];
                const want_end = case.groups[2 * group + 1];
                if (want_start < 0) {
                    good = good and capture.start == regexp.REGEXP_UNSET and capture.end == regexp.REGEXP_UNSET;
                } else {
                    good = good and capture.start == @as(usize, @intCast(want_start)) and capture.end == @as(usize, @intCast(want_end));
                }
            };
        }
        run.check(label, good);
    }

    // An error at its byte.
    {
        var report = regexp.Error{};
        const re = rb.CompileRegExp("ab(c", 4, 0, &report);
        if (re) |made| rb.FreeRegExp(made);
        run.check("an unclosed group refused at its end", re == null and report.code == regexp.REGEXPERR_PAREN and report.offset == 4);
        const quantifier = rb.CompileRegExp("a**", 3, 0, &report);
        if (quantifier) |made| rb.FreeRegExp(made);
        run.check("a quantifier with nothing to repeat at its byte", quantifier == null and report.code == regexp.REGEXPERR_REPEAT and report.offset == 2);
    }

    // Replacing and escaping.
    {
        const pattern = "(?<word>\\w+)@(\\w+)";
        const re = rb.CompileRegExp(pattern, pattern.len, 0, null) orelse {
            run.check("replace: compiled", false);
            return;
        };
        defer rb.FreeRegExp(re);
        const text = "mail ann@host and bob@box";
        var length: usize = 0;
        if (rb.ReplaceRegExp(re, text, text.len, "$2:$<word>", regexp.REGEXPRF_ALL, &length)) |replaced| {
            defer run.sys.FreeVec(replaced);
            run.check("ReplaceRegExp every match", std.mem.eql(u8, replaced[0..length], "mail host:ann and box:bob"));
        } else run.check("ReplaceRegExp every match", false);
        if (rb.ReplaceRegExp(re, text, text.len, "[$&]", 0, &length)) |replaced| {
            defer run.sys.FreeVec(replaced);
            run.check("ReplaceRegExp the first match", std.mem.eql(u8, replaced[0..length], "mail [ann@host] and bob@box"));
        } else run.check("ReplaceRegExp the first match", false);
        var captures: [3]regexp.Capture = undefined;
        _ = rb.MatchRegExp(re, text, text.len, 0, &captures, 0);
        var into: [32]u8 = undefined;
        const taken = rb.SubstituteRegExp(re, text, text.len, &captures, "$`|$'", &into, into.len);
        run.check("SubstituteRegExp $` and $'", taken < into.len and std.mem.eql(u8, into[0..taken], "mail | and bob@box"));
        run.check("FindRegExpGroup", rb.FindRegExpGroup(re, "word", null) == 1);
    }
    {
        var into: [32]u8 = undefined;
        const taken = rb.EscapeRegExp("1+1=2?", 6, &into, into.len);
        run.check("EscapeRegExp", taken < into.len and std.mem.eql(u8, into[0..taken], "\\x31\\+1\\x3d2\\?"));
    }
    _ = Printf(run.dl, "%s: %u passed, %u failed", .{ COMMAND_NAME, run.passed, run.failed });
    if (run.skipped != 0) _ = Printf(run.dl, ", %u left out: unicode.library has no sets", .{run.skipped});
    _ = Printf(run.dl, "\n", .{});
}

// --- STACK: what compiling takes of the stack -----------------------------------

const paint: u8 = 0xA5;

/// The stack's bottom bytes neither filled nor looked at: exec's guard
/// is there, which the dispatcher checks.
const guard_room = 256;

/// What compiling a pattern took of the stack: the bytes below this
/// program's frame it wrote, and those it left untouched above the
/// guard's room.
const Taken = struct { bytes: usize, left: usize };

/// The stack below this frame filled, `pattern` compiled, and what it
/// wrote looked for; null where the stack is not the task's.
noinline fn stackTaken(run: *Run, pattern: []const u8, flags: u32, report: *regexp.Error) ?Taken {
    const task = run.sys.FindTask(null) orelse return null;
    var marker: u8 = 0;
    const here = @intFromPtr(&marker);
    if (task.sp_lower == 0 or here <= task.sp_lower or here > task.sp_upper) return null;
    // Above the guard, to clear of this frame.
    const low = task.sp_lower + guard_room;
    const high = here - 128;
    if (high <= low) return null;
    const painted: [*]volatile u8 = @ptrFromInt(low);
    for (0..high - low) |index| painted[index] = paint;
    const re = run.rb.CompileRegExp(pattern.ptr, pattern.len, flags, report);
    if (re) |made| run.rb.FreeRegExp(made);
    var lowest: usize = 0;
    while (lowest < high - low and painted[lowest] == paint) lowest += 1;
    return .{ .bytes = here - (low + lowest), .left = lowest };
}

/// `depth` openings, `middle`, `depth` closings, into `buffer`.
fn nested(buffer: []u8, depth: usize, open: []const u8, middle: []const u8, close: []const u8) ?[]const u8 {
    const length = depth * (open.len + close.len) + middle.len;
    if (length > buffer.len) return null;
    var at: usize = 0;
    for (0..depth) |_| {
        @memcpy(buffer[at..][0..open.len], open);
        at += open.len;
    }
    @memcpy(buffer[at..][0..middle.len], middle);
    at += middle.len;
    for (0..depth) |_| {
        @memcpy(buffer[at..][0..close.len], close);
        at += close.len;
    }
    return buffer[0..length];
}

/// One kind of nesting, 1, 2, 4, ... deep until the library refuses
/// it, then the deepest it takes: what that leaves of the stack is the
/// margin's proof.
fn stackSeries(run: *Run, buffer: []u8, what: [*:0]const u8, open: []const u8, middle: []const u8, close: []const u8, flags: u32) void {
    _ = Printf(run.dl, "%s:\n", .{what});
    var depth: usize = 1;
    var last_taken: usize = 0;
    var last_depth: usize = 0;
    var refused: usize = 0;
    while (depth <= 4096) : (depth *= 2) {
        const pattern = nested(buffer, depth, open, middle, close) orelse break;
        var report = regexp.Error{};
        const taken = stackTaken(run, pattern, flags, &report) orelse {
            _ = Printf(run.dl, "  the stack is not this task's\n", .{});
            return;
        };
        if (report.code == regexp.REGEXPERR_NESTING) {
            refused = depth;
            break;
        }
        if (report.code != regexp.REGEXPERR_OK) {
            _ = Printf(run.dl, "  %5lu deep: error %d at byte %lu\n", .{ @as(u64, depth), report.code, @as(u64, report.offset) });
            return;
        }
        _ = Printf(run.dl, "  %5lu deep: %lu bytes", .{ @as(u64, depth), @as(u64, taken.bytes) });
        // The first levels may take less than one alone did: what a
        // call asks of the heap varies with what is free there.
        if (last_depth != 0 and taken.bytes > last_taken) _ = Printf(run.dl, ", %lu a level", .{@as(u64, (taken.bytes - last_taken) / (depth - last_depth))});
        _ = Printf(run.dl, "\n", .{});
        last_taken = taken.bytes;
        last_depth = depth;
    }
    if (refused == 0) return;
    // The deepest taken, between the last taken and the first refused.
    var taken_depth = last_depth;
    var refused_depth = refused;
    while (refused_depth - taken_depth > 1) {
        const middle_depth = taken_depth + (refused_depth - taken_depth) / 2;
        const pattern = nested(buffer, middle_depth, open, middle, close) orelse return;
        var report = regexp.Error{};
        _ = stackTaken(run, pattern, flags, &report) orelse return;
        if (report.code == regexp.REGEXPERR_OK) taken_depth = middle_depth else refused_depth = middle_depth;
    }
    const pattern = nested(buffer, taken_depth, open, middle, close) orelse return;
    var report = regexp.Error{};
    const deepest = stackTaken(run, pattern, flags, &report) orelse return;
    _ = Printf(run.dl, "  %5lu deep, the deepest taken: %lu bytes, %lu left above the guard\n", .{ @as(u64, taken_depth), @as(u64, deepest.bytes), @as(u64, deepest.left) });
}

fn stack(run: *Run) void {
    const task = run.sys.FindTask(null) orelse return;
    _ = Printf(run.dl, "the task's stack: %lu bytes\n", .{@as(u64, task.sp_upper - task.sp_lower)});
    const buffer_memory = run.sys.AllocVec(64 * 1024, exec.MEMF_ANY) orelse return;
    defer run.sys.FreeVec(buffer_memory);
    const buffer: [*]u8 = @ptrCast(buffer_memory);
    stackSeries(run, buffer[0 .. 64 * 1024], "groups around a letter", "(?:", "a", ")", 0);
    stackSeries(run, buffer[0 .. 64 * 1024], "groups around a class, caseless", "(?:", "[a-z\u{e0}-\u{ff}\u{370}-\u{3ff}]", ")", regexp.REGEXPF_IGNORECASE);
    stackSeries(run, buffer[0 .. 64 * 1024], "groups around \\p{L}, caseless", "(?:", "\\p{L}", ")", regexp.REGEXPF_IGNORECASE | regexp.REGEXPF_UNICODE);
    stackSeries(run, buffer[0 .. 64 * 1024], "classes in classes (v)", "[", "\\p{Lu}", "]", regexp.REGEXPF_UNICODESETS | regexp.REGEXPF_IGNORECASE);
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [7]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    const regexp_lib = sys.OpenLibrary(regexp.REGEXPNAME, 1) orelse {
        _ = Printf(dl, "%s: cannot open %s\n", .{ COMMAND_NAME, regexp.REGEXPNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(regexp_lib);

    var run: Run = .{ .sys = sys, .dl = dl, .rb = @ptrCast(regexp_lib) };
    var request: timer.TimeRequest = .{};
    const clock_open = sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &request.node, 0) == 0;
    defer if (clock_open) sys.CloseDevice(&request.node);
    if (clock_open) run.clock = @ptrCast(@alignCast(request.node.device.?));

    var good = true;
    if (argv[arg_pattern] != 0) {
        const pattern = std.mem.span(@as([*:0]const u8, @ptrFromInt(argv[arg_pattern])));
        const text: ?[]const u8 = if (argv[arg_text] != 0) std.mem.span(@as([*:0]const u8, @ptrFromInt(argv[arg_text]))) else null;
        const letters = if (argv[arg_flags] != 0) std.mem.span(@as([*:0]const u8, @ptrFromInt(argv[arg_flags]))) else "";
        const flags = flagsOf(letters) orelse {
            _ = Printf(dl, "%s: FLAGS are letters of imsuvy\n", .{COMMAND_NAME});
            return dos.RETURN_ERROR;
        };
        const replacement: ?[*:0]const u8 = if (argv[arg_replace] != 0) @ptrFromInt(argv[arg_replace]) else null;
        good = tryPattern(&run, pattern, text, flags, argv[arg_all] != 0, replacement);
    }
    if (argv[arg_check] != 0) checks(&run);
    if (argv[arg_stack] != 0) stack(&run);
    if (argv[arg_pattern] == 0 and argv[arg_check] == 0 and argv[arg_stack] == 0) {
        _ = Printf(dl, "%s: a PATTERN, CHECK or STACK\n", .{COMMAND_NAME});
        return dos.RETURN_WARN;
    }
    return if (good and run.failed == 0) dos.RETURN_OK else dos.RETURN_ERROR;
}

/// The "$VER:" string, which `Version <file>` looks for. Nothing refers to
/// it, so it needs an export and a section of its own that program.ld KEEPs.
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
