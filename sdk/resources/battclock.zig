// SPDX-License-Identifier: MIT
//! battclock.resource: the clock that keeps the date while the system is
//! off or restarting. Get its base with OpenResource(BATTCLOCKNAME); its
//! functions are in sdk/interface/battclock.zig. The date is seconds since
//! 1 January 1978, as timer.device's system time counts them;
//! utility.library's Amiga2Date and Date2Amiga turn them into a date and
//! back.
//!
//! The clock is the board's clock chip (PARTKIND_RTC) when it lists one,
//! and otherwise the chip's own RTC timer, which keeps counting through a
//! reset but not through a power cut. At its start the resource sets the
//! system time from the clock; `C:SetClock SAVE` writes the system time
//! back to it.
//!
//! **Its alarm** (WriteBattAlarm) raises the clock's interrupt at a date,
//! which is what wakes a machine whose firmware is told to wake on it -
//! power.resource's SetPowerWake does both. Only an x86-64 machine's
//! clock has one here.

/// The resource's name, for OpenResource.
pub const BATTCLOCKNAME = "battclock.resource";

/// What WriteBattAlarm answers: the alarm set, or taken away;
pub const BATTALARM_SET: u32 = 0;
/// the clock has no alarm, or did not take it;
pub const BATTALARM_NONE: u32 = 1;
/// the date is not ahead of the clock's;
pub const BATTALARM_PAST: u32 = 2;
/// the alarm would come round before it: an alarm that matches the time
/// of day alone reaches less than a day ahead, one that matches the day
/// of the month too to the same day and time of the next month, one
/// that matches the month as well to those of the next year.
pub const BATTALARM_FAR: u32 = 3;

/// The resource's base, with its functions.
pub const BattClockBase = @import("../interface/battclock.zig").BattClockBase;
