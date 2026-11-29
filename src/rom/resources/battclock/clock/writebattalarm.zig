// SPDX-License-Identifier: MPL-2.0
//! WriteBattAlarm: the clock's alarm set, or taken away.

const _clock = @import("_clock.zig");
const BattClockBase = @import("../battclock_base.zig").BattClockBase;

/// The clock's alarm set to a date, or taken away.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteBattAlarm(cb: *BattClockBase, seconds: u32) u32
/// ```
///
/// SINCE: 1.3. LVO -16.
///
/// INPUTS:
/// - `seconds` - when the alarm is to come, in seconds since 1 January
///   1978, 00:00:00, as the clock counts them; 0 takes the alarm away.
///
/// RESULT:
/// BATTALARM_SET where the alarm is set, or taken away; BATTALARM_NONE
/// where the clock has no alarm, or did not take it; BATTALARM_PAST
/// where the date is not ahead of the clock's; BATTALARM_FAR where the
/// alarm would come round before it.
///
/// BEHAVIOR:
/// The alarm matches the clock's time of day, and its day of the month
/// and its month where it has registers for them, so it is set only
/// where it comes first at the date given: less than a day ahead where
/// it matches the time alone, before the same day and time of the next
/// month where it matches the day as well, before those of the next year
/// where it matches the month too. Set, it raises the clock's interrupt
/// as it comes - which is what wakes a machine whose firmware is told to
/// wake on it -, and it stays set until it is taken away or set again:
/// it comes round again a day, a month or a year later. What the clock
/// raised before it is cleared as it is set.
///
/// CONTEXT:
/// - Waits: yes, for the resource's semaphore, and for the clock to
///   carry a second over, two milliseconds at most.
/// - Interrupts: no.
/// - Locks: the resource's semaphore, for the call.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands.
///
/// NOTES:
/// The date is the clock's and not the system time: a program that wants
/// the alarm some time from now adds that time to what ReadBattClock
/// answers, which is what power.resource's SetPowerWake does. Setting the
/// clock moves no alarm - it comes when the clock shows its date.
///
/// BUGS:
/// Only an x86-64 machine's clock has an alarm here; every other clock
/// answers BATTALARM_NONE.
///
/// SEE ALSO:
/// `ReadBattClock`, `WriteBattClock`, power.resource's `SetPowerWake`
///
/// EXAMPLES:
/// ```zig
/// const now = cb.ReadBattClock();
/// if (now != 0 and cb.WriteBattAlarm(now + 600) == battclock.BATTALARM_SET) {
///     // the clock's interrupt in ten minutes
/// }
/// ```
pub fn WriteBattAlarm(cb: *BattClockBase, seconds: u32) u32 {
    const sys = cb.sys_base;
    sys.ObtainSemaphore(&cb.lock);
    defer sys.ReleaseSemaphore(&cb.lock);
    return _clock.setAlarm(cb, seconds);
}
