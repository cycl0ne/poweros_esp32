// SPDX-License-Identifier: MPL-2.0
//! SetPowerWake: the machine woken at a time once it is off.

const PowerBase = @import("../power_base.zig").PowerBase;
const _machine = @import("_machine.zig");

/// The machine woken at a time once it is off.
///
/// SYNOPSIS:
/// ```zig
/// fn SetPowerWake(pb: *PowerBase, seconds: u32) u32
/// ```
///
/// SINCE: 1.2. LVO -20.
///
/// INPUTS:
/// - `seconds` - how long from now the machine is to come back on; 0
///   takes a wake away.
///
/// RESULT:
/// POWERERR_OK where the wake is set, or taken away; POWERERR_NO_WAKE
/// where nothing wakes this machine at a time, or its clock did not take
/// the alarm, and no wake is left set; POWERERR_TOO_FAR where that is
/// further ahead than the clock's alarm reaches, and a wake set before
/// is kept.
///
/// BEHAVIOR:
/// The clock's alarm is set to that time - on the clock's own count, so
/// that the wake comes that long from now whatever the system time says
/// - and the firmware told to wake the machine on it: once PowerOff has
/// turned the machine off, the alarm turns it back on. The alarm matches
/// the time of day, and the day of the month and the month where the
/// clock has registers for them, so it reaches less than a day ahead, a
/// month or a year. A second wake takes the place of the first; 0 takes
/// it away, the alarm with it.
///
/// A wake whose time has come by the time the machine goes off - less
/// than two seconds ahead of the clock as PowerOff is called - is taken
/// away, and the machine goes off without it, which the log says: it
/// would only come round again a day, a month or a year later. One that
/// comes while the machine runs is said in the log, and is past.
///
/// CONTEXT:
/// - Waits: yes, for the resource's semaphore and battclock.resource's,
///   and for the clock to carry a second over.
/// - Interrupts: no.
/// - Locks: the resource's semaphore, for the call.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// It wakes the machine from the off state its firmware describes, which
/// is where PowerOff puts it once the firmware's code is started
/// (`C:Acpi START`): PowerAbilities answers POWERF_WAKE from then on,
/// where the machine's fixed event block reports the clock's alarm.
/// Whether the machine then comes back is its chipset's and its
/// firmware's - one may keep the alarm from waking it from off, or let it
/// only where its setup says so. `C:Shutdown WAKE` sets a wake.
///
/// BUGS:
/// Only an x86-64 machine whose firmware's code is started is woken;
/// every other answers POWERERR_NO_WAKE.
///
/// SEE ALSO:
/// `PowerOff`, `PowerAbilities`, battclock.resource's `WriteBattAlarm`,
/// acpi.resource's `SetAcpiWake`
///
/// EXAMPLES:
/// ```zig
/// if (pb.SetPowerWake(8 * 60 * 60) == power.POWERERR_OK) pb.PowerOff();
/// ```
pub fn SetPowerWake(pb: *PowerBase, seconds: u32) u32 {
    const sys = pb.sys_base;
    sys.ObtainSemaphore(&pb.lock);
    defer sys.ReleaseSemaphore(&pb.lock);
    return _machine.wake(pb, seconds);
}
