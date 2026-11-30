// SPDX-License-Identifier: MPL-2.0
//! What the calls share: the date read from, and set on, whichever clock
//! the resource keeps it in, in seconds since 1 January 1978, and the
//! clock's alarm.

const sdk = @import("sdk");
const utility = sdk.utility;
const battclock = sdk.resources.battclock;
const _base = @import("../battclock_base.zig");
const BattClockBase = _base.BattClockBase;
const rtctimer = @import("../source/rtctimer.zig");
const pcf8563 = @import("../source/pcf8563.zig");
const jh7110rtc = @import("../source/jh7110rtc.zig");
const rpirtc = @import("../source/rpirtc.zig");
const cmos = @import("../source/cmos.zig");

/// The ESP32s' RTC timer, the JH7110's RTC, the Raspberry Pi's and the
/// one an x86-64 machine has in its port space, each on its own chip.
const has_rtc_timer = sdk.hardware.chip == .esp32s3 or sdk.hardware.chip == .esp32p4;
const has_jh7110_rtc = sdk.hardware.chip == .rv64sbi;
const has_rpi_rtc = sdk.hardware.chip == .a64psci;
const has_cmos = sdk.hardware.chip == .x64uefi;

fn rpiBuffer(cb: *BattClockBase) *align(rpirtc.buffer_bytes) rpirtc.Buffer {
    return @ptrFromInt(cb.rtc_buffer);
}

/// The RTC timer's period timed again, over the whole time since the
/// start.
fn refinePeriod(cb: *BattClockBase) void {
    cb.period = rtctimer.refine(cb.sys_base, .{ .count = cb.start_count, .ticks = cb.start_ticks }, cb.period);
}

/// The date the clock says, in seconds since 1 January 1978; null when
/// it holds none, or there is no clock.
pub fn secondsNow(cb: *BattClockBase) ?u32 {
    switch (cb.clock) {
        _base.CLOCK_RTC_TIMER => if (comptime has_rtc_timer) {
            refinePeriod(cb);
            const micros = rtctimer.read(cb.period) orelse return null;
            if (micros < 0) return null;
            const seconds = @divTrunc(micros, 1_000_000);
            return if (seconds > 0xFFFF_FFFF) null else @intCast(seconds);
        } else return null,
        _base.CLOCK_PCF8563 => {
            const regs = pcf8563.read(cb) orelse return null;
            const date = pcf8563.dateOf(regs) orelse return null;
            const ub = cb.utility_base orelse return null;
            return ub.Date2Amiga(&date);
        },
        _base.CLOCK_JH7110_RTC => if (comptime has_jh7110_rtc) {
            if (!jh7110rtc.counting(cb.rtc_address)) return null;
            const date = jh7110rtc.dateOf(jh7110rtc.read(cb.rtc_address)) orelse return null;
            const ub = cb.utility_base orelse return null;
            return ub.Date2Amiga(&date);
        } else return null,
        _base.CLOCK_RPI_RTC => if (comptime has_rpi_rtc) {
            const count = rpirtc.read(cb.sys_base, cb.rtc_address, rpiBuffer(cb)) orelse return null;
            return rpirtc.secondsOf(count);
        } else return null,
        _base.CLOCK_CMOS => if (comptime has_cmos) {
            const regs = cmos.read(@intCast(cb.rtc_century)) orelse return null;
            const date = cmos.dateOf(regs, @intCast(cb.rtc_settings)) orelse return null;
            const ub = cb.utility_base orelse return null;
            return ub.Date2Amiga(&date);
        } else return null,
        else => return null,
    }
}

/// The clock set to `seconds` since 1 January 1978. A PCF8563 and the
/// JH7110's RTC keep the years to 2099: a later date is kept as the last
/// second of 2099. The JH7110's RTC starts in 2000: an earlier date is
/// no date there, and it stops. The Raspberry Pi's counts seconds since
/// 1970 in 32 bits: a date past February 2106 is kept as its last.
pub fn setSeconds(cb: *BattClockBase, seconds: u32) void {
    switch (cb.clock) {
        _base.CLOCK_RTC_TIMER => if (comptime has_rtc_timer) {
            refinePeriod(cb);
            rtctimer.write(cb.period, @as(i64, seconds) * 1_000_000);
        },
        _base.CLOCK_PCF8563 => {
            const ub = cb.utility_base orelse return;
            var date: utility.ClockData = .{};
            ub.Amiga2Date(seconds, &date);
            if (date.year > 2099) date = .{ .sec = 59, .min = 59, .hour = 23, .mday = 31, .month = 12, .year = 2099, .wday = 4 };
            pcf8563.write(cb, pcf8563.registersOf(date));
        },
        _base.CLOCK_JH7110_RTC => if (comptime has_jh7110_rtc) {
            const ub = cb.utility_base orelse return;
            jh7110rtc.write(cb.sys_base, cb.rtc_address, jh7110rtc.registersAt(ub, seconds));
        },
        _base.CLOCK_RPI_RTC => if (comptime has_rpi_rtc) {
            _ = rpirtc.write(cb.sys_base, cb.rtc_address, rpiBuffer(cb), rpirtc.countOf(seconds));
        },
        _base.CLOCK_CMOS => if (comptime has_cmos) {
            const ub = cb.utility_base orelse return;
            var date: utility.ClockData = .{};
            ub.Amiga2Date(seconds, &date);
            // The clock keeps two digits of the year and, where the
            // tables named no register for the century, nothing else: a
            // date it cannot hold is kept as the last it can.
            if (cb.rtc_century == 0 and (date.year < 2000 or date.year > 2099)) {
                date = .{ .sec = 59, .min = 59, .hour = 23, .mday = 31, .month = 12, .year = 2099, .wday = 4 };
            }
            cmos.write(date, @intCast(cb.rtc_settings), @intCast(cb.rtc_century));
        },
        else => {},
    }
}

/// The clock's alarm set to `seconds` since 1 January 1978, or taken away
/// for 0: BATTALARM_*. Only an x86-64 machine's clock has one here; it
/// is set only where it comes first at that date - an alarm matches the
/// time of day, the day of the month where it has a register for it, and
/// the month where it has that too, so it is set less than a day ahead,
/// before the same day and time of the next month, or before those of
/// the next year.
pub fn setAlarm(cb: *BattClockBase, seconds: u32) u32 {
    if (comptime has_cmos) {
        if (cb.clock == _base.CLOCK_CMOS) return setCmosAlarm(cb, seconds);
    }
    return battclock.BATTALARM_NONE;
}

/// The x86-64 machine's clock's alarm set, or taken away.
fn setCmosAlarm(cb: *BattClockBase, seconds: u32) u32 {
    if (seconds == 0) {
        cmos.clearAlarm();
        return battclock.BATTALARM_SET;
    }
    const ub = cb.utility_base orelse return battclock.BATTALARM_NONE;
    const now = secondsNow(cb) orelse return battclock.BATTALARM_NONE;
    if (seconds <= now) return battclock.BATTALARM_PAST;
    if (cb.rtc_day_alarm == 0) {
        if (seconds - now >= seconds_a_day) return battclock.BATTALARM_FAR;
    } else {
        var today: utility.ClockData = .{};
        ub.Amiga2Date(now, &today);
        const again = nextSameDay(today, cb.rtc_month_alarm != 0);
        if (seconds >= ub.Date2Amiga(&again)) return battclock.BATTALARM_FAR;
    }
    var date: utility.ClockData = .{};
    ub.Amiga2Date(seconds, &date);
    const alarm = cmos.alarmOf(date, @intCast(cb.rtc_settings));
    if (!cmos.setAlarm(alarm, @intCast(cb.rtc_day_alarm), @intCast(cb.rtc_month_alarm))) return battclock.BATTALARM_NONE;
    return battclock.BATTALARM_SET;
}

const seconds_a_day: u32 = 24 * 60 * 60;

/// The same day and time as `today` in the next month - or the next
/// year, for `a_year` -, on that month's last day where it is shorter:
/// when an alarm that matches the day, or the day and the month, and the
/// time would come round again.
pub fn nextSameDay(today: utility.ClockData, a_year: bool) utility.ClockData {
    var again = today;
    if (a_year) {
        again.year += 1;
    } else if (again.month == 12) {
        again.month = 1;
        again.year += 1;
    } else {
        again.month += 1;
    }
    const last = daysIn(again.month, again.year);
    if (again.mday > last) again.mday = last;
    return again;
}

/// The days in `month` (1 to 12) of `year`.
fn daysIn(month: u16, year: u16) u16 {
    const days = [12]u16{ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    const leap = year % 4 == 0 and (year % 100 != 0 or year % 400 == 0);
    if (month == 2 and leap) return 29;
    return days[month - 1];
}

/// The clock put in working order: a PCF8563's control registers
/// cleared, so that it runs with no test mode and no interrupt. The RTC
/// timer, the JH7110's RTC, the Raspberry Pi's and an x86-64 machine's
/// need nothing - the last was set up by the firmware, and how it keeps
/// its figures is read rather than changed.
pub fn restart(cb: *BattClockBase) void {
    if (cb.clock == _base.CLOCK_PCF8563) pcf8563.restart(cb);
}
