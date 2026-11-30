// SPDX-License-Identifier: MPL-2.0
//! battclock.resource's base: which clock it keeps the date in, and what
//! that clock needs.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;

/// No clock: the board lists no clock chip that answers, and the RTC
/// timer does not count.
pub const CLOCK_NONE: u32 = 0;
/// The chip's own RTC timer (source/rtctimer.zig).
pub const CLOCK_RTC_TIMER: u32 = 1;
/// A PCF8563 on I2C (source/pcf8563.zig).
pub const CLOCK_PCF8563: u32 = 2;
/// The JH7110's own RTC (source/jh7110rtc.zig).
pub const CLOCK_JH7110_RTC: u32 = 3;
/// The Raspberry Pi's RTC, through the VideoCore's firmware
/// (source/rpirtc.zig).
pub const CLOCK_RPI_RTC: u32 = 4;
/// The battery-backed clock of an x86-64 machine, in the I/O port space
/// (source/cmos.zig).
pub const CLOCK_CMOS: u32 = 5;

pub const BattClockBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// utility.library, for Amiga2Date and Date2Amiga: opened at init
    /// and kept.
    utility_base: ?*UtilityBase,
    /// CLOCK_*.
    clock: u32,
    /// The PCF8563's bus - i2c.device's unit - and its address.
    i2c_unit: u32,
    i2c_address: u32,
    /// The JH7110's RTC: its registers. The Raspberry Pi's: the
    /// VideoCore's mailbox, and the buffer its messages are written in.
    /// An x86-64 machine's: the first of its two ports.
    rtc_address: usize,
    rtc_buffer: usize,
    /// An x86-64 machine's clock: the index of the register that holds
    /// the century, 0 where it has none, and how the clock keeps its
    /// figures, which the firmware set up and nothing here changes.
    rtc_century: u32,
    rtc_settings: u32,
    /// An x86-64 machine's clock: the indexes of its alarm's registers
    /// for the day of the month and the month, 0 where it has none - the
    /// month only with the day.
    rtc_day_alarm: u32,
    rtc_month_alarm: u32,
    /// The RTC timer's slow clock: microseconds per cycle, 19 bits of them
    /// fraction - measured at this start, then over the time since.
    period: u32,
    /// The edge of the slow clock this start's measurement began at: its
    /// count, and the system timer's then.
    start_count: u64,
    start_ticks: u64,
    /// Held for each call: one caller at a time at the clock, since
    /// setting one is several steps.
    lock: exec.SignalSemaphore,
};
