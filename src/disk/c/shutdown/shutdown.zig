// SPDX-License-Identifier: MIT
//! Shutdown: the machine turned off, with every drive held still first so
//! that what its file system is holding is written out. Built against the
//! SDK only.
//!
//!   Shutdown FORCE/S,QUIET/S,WAKE/K
//!
//!   Shutdown                         after one question
//!   Shutdown FORCE                   asking nothing
//!   Shutdown WAKE=07:30              and back on at the next 07:30
//!   Shutdown WAKE="tomorrow 18:00"   and back on then
//!
//! Nothing is written out as a machine goes off, so every drive a device
//! feeds is inhibited first: the handler writes out what it has and
//! closes the medium before it answers. One that will not stop - a
//! program still has something open on it - is named, and the machine
//! goes off anyway, since what was asked for was the machine off.
//!
//! **Not every machine can do this.** It takes hardware that turns its
//! own power off, and firmware that says how (power.resource,
//! PowerAbilities): a machine without it is told to go off and goes on
//! running, which it says rather than leaving the machine looking hung.
//! Restarting such a machine is `Reboot`.
//!
//! **Back on at a time.** WAKE names when the machine is to come back on
//! by itself: a time of day, hh:mm or hh:mm:ss, and a date beside it if
//! the day is not the next one with that time - the country's short
//! form, a weekday (the coming one), today or tomorrow -, each word read
//! as `Date` reads it. The machine's clock's alarm brings it back
//! (power.resource's SetPowerWake), which takes firmware that wakes the
//! machine on that alarm, and reaches as far ahead as the alarm matches:
//! a day, a month or a year. What cannot be done is said before anything
//! is held still, and the machine is left running.
//!
//! The return code is 0 for a machine on its way off - which nothing
//! reads, since the machine goes first - 5 for a question answered with
//! Ctrl-C, a machine that cannot turn itself off or be woken when WAKE
//! says, 10 for a WAKE that names no time, and 20 for one that was asked
//! and went on running, which is a machine still to be seen to.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const power = sdk.resources.power;
const drives = dos.blockdrives;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const PowerBase = sdk.interface.power.PowerBase;
const rdargs = dos.rdargs;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "Shutdown";
const VERSION_STRING = "\x00$VER: Shutdown 1.1 (29.11.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FORCE/S,QUIET/S,WAKE/K";
const arg_force = 0;
const arg_quiet = 1;
const arg_wake = 2;
const arg_count = 3;

const ticks_per_second = 50;
const seconds_a_day = 24 * 60 * 60;

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);

    var argv: [arg_count]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    const quiet = argv[arg_quiet] != 0;

    // Whether this machine can do it at all is asked before anything is
    // held still, so that a machine that cannot is left running and
    // working.
    const pb = powerBase(sys) orelse {
        _ = Printf(dl, "%s: this machine does not turn itself off\n", .{COMMAND_NAME});
        return dos.RETURN_WARN;
    };
    const wake_text = rdargs.string(argv[arg_wake]);
    var wake: ?dos.DateStamp = null;
    if (wake_text) |text| {
        wake = wakeOf(dl, text) orelse {
            _ = Printf(dl, "%s: WAKE=%s names no time to come back on at\n", .{ COMMAND_NAME, text });
            return dos.RETURN_ERROR;
        };
        if (pb.PowerAbilities() & power.POWERF_WAKE == 0) {
            _ = Printf(dl, "%s: this machine cannot be woken at a time\n", .{COMMAND_NAME});
            return dos.RETURN_WARN;
        }
    }

    if (argv[arg_force] == 0) {
        _ = dl.PutStr("Turning the machine off.\n");
        _ = dl.PutStr("Press RETURN to go on, or CTRL-C to stop: ");
        _ = dl.Flush(dl.Output());
        if (!confirm(dl)) {
            _ = dl.PutStr("\n");
            _ = dl.PrintFault(dos.ERROR_BREAK, null);
            return dos.RETURN_WARN;
        }
        _ = dl.PutStr("\n");
    }

    // The wake is set after the question, so that it is as far from now
    // as WAKE says however long the answer took.
    if (wake) |at| {
        const ahead = secondsUntil(dl, at) orelse {
            _ = Printf(dl, "%s: WAKE=%s has passed\n", .{ COMMAND_NAME, wake_text.? });
            return dos.RETURN_WARN;
        };
        switch (pb.SetPowerWake(ahead)) {
            power.POWERERR_OK => {},
            power.POWERERR_TOO_FAR => {
                _ = Printf(dl, "%s: WAKE=%s is further ahead than this machine's clock wakes it\n", .{ COMMAND_NAME, wake_text.? });
                return dos.RETURN_WARN;
            },
            else => {
                _ = Printf(dl, "%s: this machine cannot be woken at a time\n", .{COMMAND_NAME});
                return dos.RETURN_WARN;
            },
        }
    }

    var mounted: drives.List = .{};
    mounted.gather(dl);
    var refused: drives.List = .{};
    if (drives.holdAll(dl, &mounted, &refused) != 0 and !quiet) {
        for (refused.all()) |*name| {
            _ = Printf(dl, "  %s would not stop: what it holds may not be written out\n", .{drives.path(name)});
        }
    }
    if (!quiet) sayGoing(dl, wake);
    _ = dl.Flush(dl.Output());
    pb.PowerOff();

    // Still here: the machine would not go off. The drives are let go
    // again, since it is still a machine to be used, and the wake taken
    // away.
    if (wake != null) _ = pb.SetPowerWake(0);
    drives.releaseAll(dl, &mounted);
    _ = Printf(dl, "%s: the machine was told to go off and did not\n", .{COMMAND_NAME});
    return dos.RETURN_FAIL;
}

/// power.resource, where this machine has it and it can turn the machine
/// off; null where either is missing.
fn powerBase(sys: *ExecBase) ?*PowerBase {
    const base: *PowerBase = @ptrCast(sys.OpenResource(power.POWERNAME) orelse return null);
    return if (base.PowerAbilities() & power.POWERF_OFF != 0) base else null;
}

/// The time WAKE names, as a date stamp: each word read as a date and
/// else as a time, a time among them. Without a date, the next time the
/// clock shows it - today, where it is still ahead, else tomorrow. Null
/// where a word is neither, or none is a time.
fn wakeOf(dl: *DosBase, text: [*:0]const u8) ?dos.DateStamp {
    var datetime: dos.DateTime = .{ .format = dos.datetime.FORMAT_DEF, .flags = dos.datetime.DTF_FUTURE };
    _ = dl.DateStamp(&datetime.stamp);
    const now = datetime.stamp;
    var dated = false;
    var timed = false;
    var word: [dos.datetime.LEN_DATSTRING:0]u8 = @splat(0);
    var at: usize = 0;
    while (true) {
        while (text[at] == ' ' or text[at] == '\t') at += 1;
        if (text[at] == 0) break;
        var length: usize = 0;
        while (text[at] != 0 and text[at] != ' ' and text[at] != '\t') : (at += 1) {
            if (length == word.len) return null;
            word[length] = text[at];
            length += 1;
        }
        word[length] = 0;
        datetime.str_date = &word;
        datetime.str_time = null;
        if (dl.StrToDate(&datetime)) {
            dated = true;
            continue;
        }
        datetime.str_date = null;
        datetime.str_time = &word;
        if (!dl.StrToDate(&datetime)) return null;
        timed = true;
    }
    if (!timed) return null;
    var wake = datetime.stamp;
    if (!dated and secondsOf(wake) <= secondsOf(now)) wake.days += 1;
    return wake;
}

/// How many seconds from now `at` is; null where it is not ahead.
fn secondsUntil(dl: *DosBase, at: dos.DateStamp) ?u32 {
    var now: dos.DateStamp = .{};
    _ = dl.DateStamp(&now);
    const ahead = secondsOf(at) - secondsOf(now);
    if (ahead <= 0) return null;
    return if (ahead > 0xFFFF_FFFF) 0xFFFF_FFFF else @intCast(ahead);
}

/// A date stamp's seconds.
fn secondsOf(stamp: dos.DateStamp) i64 {
    return @as(i64, stamp.days) * seconds_a_day + @as(i64, stamp.minute) * 60 + @divTrunc(stamp.tick, ticks_per_second);
}

/// That the machine goes off - and when it comes back on, where WAKE set
/// a time: the day, the date and the time, as `Date` prints them.
fn sayGoing(dl: *DosBase, wake: ?dos.DateStamp) void {
    const at = wake orelse {
        _ = dl.PutStr("Going off.\n");
        return;
    };
    var day: [dos.datetime.LEN_DATSTRING]u8 = @splat(0);
    var date: [dos.datetime.LEN_DATSTRING]u8 = @splat(0);
    var time: [dos.datetime.LEN_DATSTRING]u8 = @splat(0);
    var named: dos.DateTime = .{ .stamp = at, .format = dos.datetime.FORMAT_DEF, .str_day = @ptrCast(&day), .str_date = @ptrCast(&date) };
    var clock: dos.DateTime = .{ .stamp = at, .format = dos.datetime.FORMAT_DOS, .str_time = @ptrCast(&time) };
    if (!dl.DateToStr(&named) or !dl.DateToStr(&clock)) {
        _ = dl.PutStr("Going off, to come back on.\n");
        return;
    }
    _ = Printf(dl, "Going off, to come back on %s %s %s.\n", .{ @as([*:0]const u8, @ptrCast(&day)), @as([*:0]const u8, @ptrCast(&date)), @as([*:0]const u8, @ptrCast(&time)) });
}

/// A line waited for: true for RETURN, false for Ctrl-C or a stream that
/// has ended.
fn confirm(dl: *DosBase) bool {
    while (true) {
        if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) return false;
        const char = dl.FGetC(dl.Input());
        if (char < 0) return false;
        if (char == '\n') return true;
    }
}
