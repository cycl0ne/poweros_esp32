// SPDX-License-Identifier: MIT
//! What the calls of `time/` share: the clocks, the zone and the
//! calendar.
//!
//! **The clocks.** PowerOS keeps one clock of the day, timer.device's
//! system time: seconds from 1.1.1978 in the *local* time of the
//! system's zone. C's `time_t` is seconds from 1.1.1970 in UTC, so `now`
//! reads the system time and has utility.library take the zone off
//! (`DateToUtc`, which knows the rule battmem.resource keeps). The other
//! clock is exec's: microseconds since the machine came up, which nobody
//! sets (`UptimeUs`). timer.device and utility.library are opened for an
//! opener when a call first needs them and closed with its base.
//!
//! **The zone.** What `localtime` and `mktime` go by, read when a call
//! first needs it and again at every `tzset`:
//! - the variable `TZ`, the process's own or ENV:'s, when it holds a
//!   POSIX rule (`CET-1CEST,M3.5.0,M10.5.0/3`);
//! - else the system's rule, the first line of `ENV:Sys/timezone` that
//!   is no comment;
//! - else what utility.library says the clock's zone is at each moment
//!   (`ZoneOffset`), under names made of the offsets (`+01`); UTC when
//!   it says nothing.
//! The rule itself is `sdk.dos.timezone`'s to read and to apply.
//!
//! **The calendar** is the proleptic Gregorian one, without leap
//! seconds: every day has 86400 seconds.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const libc = sdk.libc;
const timer = sdk.devices.timer;
const timezone = dos.timezone;
const LibCBase = @import("../libc_base.zig").LibCBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const TimerBase = sdk.interface.timer.TimerBase;

/// A zone's name with its NUL: `TZNAME_MAX` is one less.
pub const name_room = 12;
/// What `asctime` writes, with its NUL: "Thu Jan  1 00:00:00 1970\n".
pub const text_size = 26;
/// The utility.library 1.x that has `ZoneOffset` and `DateToUtc`.
const utility_revision = 3;
/// UTC's name, which `gmtime` puts into `tm_zone`.
pub const utc_name: [*:0]const u8 = "UTC";

/// What an opener's base holds of time.
pub const State = extern struct {
    /// `tzname`, `timezone` and `daylight`: what `libc_timezone` answers
    /// the address of.
    public: libc.TimeZone = .{},
    /// The two names `public.tzname` points at.
    names: [2][name_room]u8 = @splat(@splat(0)),
    /// Whether the zone was read: `load` does, once, and `tzset` again.
    loaded: bool = false,
    /// Whether `rule` holds a rule. Without one the offset of a moment
    /// is asked of utility.library.
    ruled: bool = false,
    has_summer: bool = false,
    /// Seconds east of UTC in standard time and in summer time.
    standard: i32 = 0,
    summer: i32 = 0,
    /// A `timezone.Zone`, which is no extern type: `ruleOf` reads it.
    rule: [@sizeOf(timezone.Zone)]u8 align(@alignOf(timezone.Zone)) = undefined,
    /// What `gmtime` and `localtime` answer the address of.
    tm: libc.tm = .{},
    /// What `asctime` and `ctime` answer the address of.
    text: [text_size]u8 = @splat(0),
    /// utility.library, once asked for; null when it is too old.
    utility: ?*UtilityBase = null,
    utility_asked: bool = false,
    /// timer.device's request, open once asked for and found: the
    /// device's base is in it, and a wait is a copy of it.
    timer_request: timer.TimeRequest = .{},
    timer_open: bool = false,
    timer_asked: bool = false,
    /// exec's clock when the base was made: where `clock` counts from.
    started: u64 = 0,
};

/// The base is made: `clock` counts from now.
pub fn open(base: *LibCBase) void {
    base.time.started = base.sys_base.UptimeUs();
}

/// The base goes: what was opened for it is closed.
pub fn close(base: *LibCBase) void {
    const state = &base.time;
    const sys = base.sys_base;
    if (state.timer_open) sys.CloseDevice(&state.timer_request.node);
    if (state.utility) |utility| sys.CloseLibrary(utility.lib());
    state.timer_open = false;
    state.utility = null;
}

fn utilityOf(base: *LibCBase) ?*UtilityBase {
    const state = &base.time;
    if (!state.utility_asked) {
        state.utility_asked = true;
        if (base.sys_base.OpenLibrary(sdk.interface.utility.NAME, 1)) |lib| {
            if (lib.version > 1 or lib.revision >= utility_revision) {
                state.utility = @ptrCast(@alignCast(lib));
            } else {
                base.sys_base.CloseLibrary(lib);
            }
        }
    }
    return state.utility;
}

/// timer.device's request of this opener, opened at the first call;
/// null on a machine without the device.
pub fn timerOf(base: *LibCBase) ?*exec.IORequest {
    const state = &base.time;
    if (!state.timer_asked) {
        state.timer_asked = true;
        state.timer_request = .{};
        state.timer_request.node.message.length = @sizeOf(timer.TimeRequest);
        state.timer_open = base.sys_base.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &state.timer_request.node, 0) == 0;
    }
    return if (state.timer_open) &state.timer_request.node else null;
}

// --- the clocks ---------------------------------------------------------------

/// A moment: seconds since 1.1.1970 UTC and the billionths of the one
/// begun.
pub const Moment = struct { seconds: i64, nanoseconds: u32 };

/// The time of day. Without timer.device it is dos's `DateStamp`, which
/// counts fiftieths of a second.
pub fn now(base: *LibCBase) Moment {
    var seconds: u32 = 0;
    var micro: u32 = 0;
    if (timerOf(base)) |request| {
        const device: *TimerBase = @ptrCast(@alignCast(request.device.?));
        var system: timer.TimeVal = .{};
        device.GetSysTime(&system);
        seconds = system.secs;
        micro = system.micro;
    } else {
        var stamp: dos.DateStamp = .{};
        _ = base.dos.DateStamp(&stamp);
        const days: u32 = @intCast(@max(stamp.days, 0));
        const minute: u32 = @intCast(std.math.clamp(stamp.minute, 0, 1439));
        const tick: u32 = @intCast(std.math.clamp(stamp.tick, 0, 2999));
        seconds = days *% 86400 +% minute * 60 + tick / 50;
        micro = tick % 50 * 20_000;
    }
    return .{ .seconds = fromSystem(base, seconds), .nanoseconds = micro * 1000 };
}

/// The system clock's seconds - from 1.1.1978, in the system's zone - as
/// seconds since 1.1.1970 UTC. Without a utility.library that knows the
/// zone the clock is taken to keep UTC.
fn fromSystem(base: *LibCBase, seconds: u32) i64 {
    const utility = utilityOf(base) orelse return @as(i64, seconds) + timezone.datestamp_epoch;
    const stamp: dos.DateStamp = .{
        .days = @intCast(seconds / 86400),
        .minute = @intCast(seconds % 86400 / 60),
        .tick = @intCast(seconds % 60 * 50),
    };
    return utility.DateToUtc(&stamp, null);
}

/// Microseconds since the machine came up.
pub fn uptime(base: *LibCBase) u64 {
    return base.sys_base.UptimeUs();
}

// --- the zone -----------------------------------------------------------------

/// How far a zone is from UTC at one moment.
pub const Offset = struct {
    /// Seconds east of UTC.
    seconds: i32 = 0,
    /// Whether that is the zone's summer time.
    summer: bool = false,
};

fn ruleOf(state: *State) *timezone.Zone {
    return @ptrCast(&state.rule);
}

/// The opener's zone, read if it was not.
pub fn zone(base: *LibCBase) *State {
    if (!base.time.loaded) load(base);
    return &base.time;
}

/// The zone read: `tzset`.
pub fn load(base: *LibCBase) void {
    const state = &base.time;
    var text: [256]u8 = undefined;
    var parsed: ?timezone.Zone = null;
    var source: []const u8 = "";
    if (variable(base, &text)) |rule| {
        parsed = timezone.parse(rule);
        source = rule;
    }
    if (parsed == null) {
        if (systemRule(base, &text)) |rule| {
            parsed = timezone.parse(rule);
            source = rule;
        }
    }
    if (parsed) |rule| {
        state.ruled = true;
        ruleOf(state).* = rule;
        state.standard = rule.standard;
        state.summer = rule.summer;
        state.has_summer = rule.has_summer and rule.summer != rule.standard;
        ruleNames(source, &state.names);
    } else {
        // No rule to read: what the clock's zone is in this year's
        // January and July tells its two offsets, and whether it has
        // two.
        state.ruled = false;
        const year = timezone.civilFromDays(@divFloor(now(base).seconds, 86400)).year;
        const january = systemOffset(base, timezone.daysFromCivil(year, 1, 1) * 86400);
        const july = systemOffset(base, timezone.daysFromCivil(year, 7, 1) * 86400);
        state.standard = @min(january, july);
        state.summer = @max(january, july);
        state.has_summer = january != july;
        offsetName(state.standard, &state.names[0]);
        offsetName(state.summer, &state.names[1]);
    }
    if (!state.has_summer) {
        state.summer = state.standard;
        state.names[1] = state.names[0];
    }
    state.public = .{
        .tzname = .{ @ptrCast(&state.names[0]), @ptrCast(&state.names[1]) },
        .timezone = -@as(c_long, state.standard),
        .daylight = @intFromBool(state.has_summer),
    };
    state.loaded = true;
}

/// The variable `TZ`'s value, without the colon POSIX allows in front;
/// null when there is none.
fn variable(base: *LibCBase, text: []u8) ?[]const u8 {
    const got = base.dos.GetVar("TZ", text.ptr, @intCast(text.len), dos.LV_VAR);
    if (got <= 0) return null;
    const value = std.mem.trim(u8, text[0..@intCast(got)], " \t\r\n");
    return if (value.len > 0 and value[0] == ':') value[1..] else value;
}

/// The system's rule: the first line of `ENV:Sys/timezone` that is not
/// empty and no comment. Null when there is no such file or line.
fn systemRule(base: *LibCBase, text: []u8) ?[]const u8 {
    const dl = base.dos;
    const file = dl.Open(timezone.zone_file, dos.MODE_OLDFILE) orelse return null;
    defer _ = dl.Close(file);
    // A line longer than the buffer comes in pieces: only a piece that
    // starts a line is looked at.
    var starts_line = true;
    while (dl.FGets(file, text.ptr, @intCast(text.len))) |got| {
        const piece = std.mem.span(@as([*:0]const u8, @ptrCast(got)));
        const whole = piece.len > 0 and piece[piece.len - 1] == '\n';
        const line = std.mem.trim(u8, piece, " \t\r\n");
        if (starts_line and line.len > 0 and line[0] != '#') return line;
        starts_line = whole;
    }
    return null;
}

/// The seconds the system clock's zone is east of UTC at `utc`, as
/// utility.library has it; 0 without one that knows.
fn systemOffset(base: *LibCBase, utc: i64) i32 {
    const utility = utilityOf(base) orelse return 0;
    return utility.ZoneOffset(utc);
}

/// The two names of a rule that `timezone.parse` took: the standard
/// zone's, and the summer zone's or the standard one's again.
fn ruleNames(rule: []const u8, names: *[2][name_room]u8) void {
    var at: usize = 0;
    takeName(rule, &at, &names[0]);
    while (at < rule.len and std.mem.indexOfScalar(u8, "+-0123456789:", rule[at]) != null) at += 1;
    if (at < rule.len and rule[at] != ',') {
        takeName(rule, &at, &names[1]);
    } else {
        names[1] = names[0];
    }
}

/// A name at `at`: letters, or what stands between `<` and `>`. What
/// does not fit is cut.
fn takeName(rule: []const u8, at: *usize, name: *[name_room]u8) void {
    name.* = @splat(0);
    var length: usize = 0;
    const quoted = at.* < rule.len and rule[at.*] == '<';
    if (quoted) at.* += 1;
    while (at.* < rule.len) : (at.* += 1) {
        const char = rule[at.*];
        if (quoted) {
            if (char == '>') break;
        } else if (!std.ascii.isAlphabetic(char)) break;
        if (length < name_room - 1) {
            name[length] = char;
            length += 1;
        }
    }
    if (quoted and at.* < rule.len) at.* += 1;
}

/// A zone that has no name, named by its offset: `UTC`, `+01`, `-0330`.
fn offsetName(seconds: i32, name: *[name_room]u8) void {
    name.* = @splat(0);
    if (seconds == 0) {
        @memcpy(name[0..3], "UTC");
        return;
    }
    var out: Out = .{ .buffer = name[0 .. name_room - 1] };
    const minutes = @abs(seconds) / 60;
    out.byte(if (seconds < 0) '-' else '+');
    out.number(minutes / 60, 2, '0');
    if (minutes % 60 != 0) out.number(minutes % 60, 2, '0');
}

/// The moments `offsetAt` is asked about: what lies beyond - a billion
/// years either way - is answered as the nearest of them, so that no
/// year in the rule's arithmetic outgrows its type.
const offset_reach: i64 = 1 << 55;

/// How far the opener's zone is from UTC at the moment `utc`.
pub fn offsetAt(base: *LibCBase, utc: i64) Offset {
    const state = zone(base);
    const at = std.math.clamp(utc, -offset_reach, offset_reach);
    const seconds = if (state.ruled) ruleOf(state).offsetAt(at) else systemOffset(base, at);
    return .{ .seconds = seconds, .summer = state.has_summer and seconds != state.standard };
}

/// The moment a local time names: `wall` is the calendar's seconds as if
/// the zone were UTC, `is_summer` what `tm_isdst` says of it.
///
/// Said to be standard time or summer time, it is taken so, whatever
/// the date. Not said (below 0), the zone decides: an hour the clocks
/// show twice - when summer time ends - is the second of the two, the
/// one in standard time, and an hour they skip is counted on in
/// standard time, which makes it the hour after.
pub fn fromLocal(base: *LibCBase, wall: i64, is_summer: c_int) i64 {
    const state = zone(base);
    const standard = wall -| state.standard;
    if (is_summer == 0 or !state.has_summer) return standard;
    const summer = wall -| state.summer;
    if (is_summer > 0) return summer;
    if (offsetAt(base, standard).seconds == state.standard) return standard;
    if (offsetAt(base, summer).seconds == state.summer) return summer;
    return standard;
}

// --- the calendar -------------------------------------------------------------

/// The calendar repeats every 400 years, which are this many days. The
/// last 1900 years a `tm` holds are past what the calendar's arithmetic
/// counts in (an i32 of years): they are counted as the years `turned`
/// before them, and that many days added.
const days_400_years = 146097;
const turned = 2000;
const turned_days = turned / 400 * days_400_years;

/// The last year the calendar's arithmetic takes as it is.
const plain_year = std.math.maxInt(i32);
const plain_day = timezone.daysFromCivil(plain_year, 12, 31);

/// The days a `tm` holds the year of: `tm_year` is an int, and the year
/// 1900 more.
const first_day = timezone.daysFromCivil(std.math.minInt(i32) + 1900, 1, 1);
const last_day = timezone.daysFromCivil(plain_year + 1900 - turned, 12, 31) + turned_days;

/// A moment as the calendar has it, `offset` from UTC, under the zone's
/// `name`. False, and `fields` as it was, when the year is none an int
/// holds.
pub fn split(seconds: i64, offset: Offset, name: ?[*:0]const u8, fields: *libc.tm) bool {
    const local = std.math.add(i64, seconds, offset.seconds) catch return false;
    const days = @divFloor(local, 86400);
    if (days < first_day or days > last_day) return false;
    const rest = @mod(local, 86400);
    const late = days > plain_day;
    const counted = if (late) days - turned_days else days;
    const date = timezone.civilFromDays(counted);
    fields.* = .{
        .tm_sec = @intCast(@mod(rest, 60)),
        .tm_min = @intCast(@mod(@divFloor(rest, 60), 60)),
        .tm_hour = @intCast(@divFloor(rest, 3600)),
        .tm_mday = date.day,
        .tm_mon = @as(c_int, date.month) - 1,
        .tm_year = @intCast(@as(i64, date.year) - 1900 + @as(i64, if (late) turned else 0)),
        // 1.1.1970 was a Thursday.
        .tm_wday = @intCast(@mod(days + 4, 7)),
        .tm_yday = @intCast(counted - timezone.daysFromCivil(date.year, 1, 1)),
        .tm_isdst = @intFromBool(offset.summer),
        .tm_gmtoff = offset.seconds,
        .tm_zone = name,
    };
    return true;
}

/// A moment in the opener's zone.
pub fn zoned(base: *LibCBase, seconds: i64, fields: *libc.tm) bool {
    const offset = offsetAt(base, seconds);
    const name: [*:0]const u8 = @ptrCast(&base.time.names[@intFromBool(offset.summer)]);
    return split(seconds, offset, name, fields);
}

/// A moment in UTC.
pub fn universal(seconds: i64, fields: *libc.tm) bool {
    return split(seconds, .{}, utc_name, fields);
}

/// The seconds since 1.1.1970 the first six fields of a `tm` name, as
/// if in UTC. A field outside its range is carried into the next: the
/// 32nd of January is the 1st of February, month 12 is the next
/// January, hour -1 is 23 o'clock the day before. Null when the year is
/// beyond the calendar's arithmetic.
pub fn join(fields: *const libc.tm) ?i64 {
    const year = @as(i64, fields.tm_year) + 1900 + @divFloor(@as(i64, fields.tm_mon), 12);
    if (year <= std.math.minInt(i32) or year > plain_year + 1900) return null;
    const month: u8 = @intCast(@mod(fields.tm_mon, 12) + 1);
    const late = year > plain_year;
    const counted: i32 = @intCast(if (late) year - turned else year);
    const days = timezone.daysFromCivil(counted, month, 1) + @as(i64, if (late) turned_days else 0) + (@as(i64, fields.tm_mday) - 1);
    return days * 86400 + @as(i64, fields.tm_hour) * 3600 + @as(i64, fields.tm_min) * 60 + fields.tm_sec;
}

// --- as text ------------------------------------------------------------------

pub const day_names = [7][]const u8{ "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" };
pub const month_names = [12][]const u8{ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" };

/// The day's name for a `tm_wday`, `short` its first three letters; "?"
/// for a number that is no day.
pub fn dayName(day: c_int, short: bool) []const u8 {
    if (day < 0 or day > 6) return "?";
    const name = day_names[@intCast(day)];
    return if (short) name[0..3] else name;
}

/// The month's name for a `tm_mon`.
pub fn monthName(month: c_int, short: bool) []const u8 {
    if (month < 0 or month > 11) return "?";
    const name = month_names[@intCast(month)];
    return if (short) name[0..3] else name;
}

/// Text put into a buffer of a known size: what does not fit is left
/// out and `full` says so.
pub const Out = struct {
    buffer: []u8,
    at: usize = 0,
    full: bool = false,

    pub fn byte(out: *Out, char: u8) void {
        if (out.at >= out.buffer.len) {
            out.full = true;
            return;
        }
        out.buffer[out.at] = char;
        out.at += 1;
    }

    pub fn text(out: *Out, bytes: []const u8) void {
        for (bytes) |char| out.byte(char);
    }

    /// A whole number in decimal, at least `width` characters wide,
    /// filled in front with `fill`: zeros go after a minus, spaces
    /// before it.
    pub fn number(out: *Out, value: i64, width: usize, fill: u8) void {
        var digits: [20]u8 = undefined;
        var count: usize = 0;
        var rest: u64 = @abs(value);
        while (true) {
            digits[count] = @intCast('0' + rest % 10);
            count += 1;
            rest /= 10;
            if (rest == 0) break;
        }
        const negative = value < 0;
        var length = count + @intFromBool(negative);
        if (negative and fill == '0') out.byte('-');
        while (length < width) : (length += 1) out.byte(fill);
        if (negative and fill != '0') out.byte('-');
        while (count > 0) : (count -= 1) out.byte(digits[count - 1]);
    }
};

/// A `tm` as `asctime` writes it - "Thu Jan  1 00:00:00 1970\n" - with
/// its NUL. False when that takes more than the 26 bytes there are,
/// which a year of five digits does.
pub fn describe(fields: *const libc.tm, text: *[text_size]u8) bool {
    var out: Out = .{ .buffer = text[0 .. text_size - 1] };
    out.text(dayName(fields.tm_wday, true));
    out.byte(' ');
    out.text(monthName(fields.tm_mon, true));
    out.byte(' ');
    out.number(fields.tm_mday, 2, ' ');
    out.byte(' ');
    out.number(fields.tm_hour, 2, '0');
    out.byte(':');
    out.number(fields.tm_min, 2, '0');
    out.byte(':');
    out.number(fields.tm_sec, 2, '0');
    out.byte(' ');
    out.number(@as(i64, fields.tm_year) + 1900, 1, ' ');
    out.byte('\n');
    if (out.full) return false;
    text[out.at] = 0;
    return true;
}
