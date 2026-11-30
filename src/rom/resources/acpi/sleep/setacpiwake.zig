// SPDX-License-Identifier: MPL-2.0
//! SetAcpiWake: what wakes the machine from a sleep state, turned on or
//! off - the clock's alarm.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const _events = @import("../events/_events.zig");

/// What wakes the machine from a sleep state, turned on or off.
///
/// SYNOPSIS:
/// ```zig
/// fn SetAcpiWake(ab: *AcpiBase, wakes: u32) u32
/// ```
///
/// SINCE: 1.9. LVO -56.
///
/// INPUTS:
/// - `wakes` - what is to wake the machine (ACPI_WAKEF_*):
///   ACPI_WAKEF_ALARM, the clock's alarm; 0 for nothing.
///
/// RESULT:
/// ACPIERR_OK; ACPIERR_NOT_STARTED, the firmware's code not started;
/// ACPIERR_NO_WAKE, a wake this machine does not have - its fixed event
/// block does not report the clock's alarm, as its fixed description
/// says (FIX_RTC) or for want of the block, or a bit that names nothing:
/// nothing was changed.
///
/// BEHAVIOR:
/// The clock's alarm is one of the fixed event block's events. Turned
/// on, its status is cleared first, so that an alarm that came before
/// does not count, and then its enable bit is set: from then on the
/// alarm raises the machine's event, and wakes the machine from a sleep
/// state - EnterAcpiState turns every general event off and clears every
/// status, and keeps the fixed events' enable bits as they are. Turned
/// off, its enable bit is cleared. An alarm that comes while the machine
/// runs is said in the log and turns the event off: the wake it was set
/// for is past.
///
/// The alarm itself is the clock's to set: this only has the machine
/// wake on it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no - from a task.
/// - Locks: holds the event server off for its writes.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// It is a service's to call - power.resource's SetPowerWake, which sets
/// the clock's alarm (battclock.resource) and turns this on - and not a
/// program's.
///
/// BUGS:
/// The clock's alarm is the one wake there is: an event a device's
/// `_PRW` names is not made to wake the machine.
///
/// SEE ALSO:
/// `EnterAcpiState`, `GetAcpiEvents`, power.resource's `SetPowerWake`,
/// battclock.resource's `WriteBattAlarm`
///
/// EXAMPLES:
/// ```zig
/// if (ab.SetAcpiWake(acpi.ACPI_WAKEF_ALARM) == acpi.ACPIERR_OK) {
///     _ = ab.EnterAcpiState(acpi.ACPI_STATE_OFF);
/// }
/// ```
pub fn SetAcpiWake(ab: *AcpiBase, wakes: u32) u32 {
    if (wakes & ~acpi.ACPI_WAKEF_ALARM != 0) return acpi.ACPIERR_NO_WAKE;
    if (!ab.started) return acpi.ACPIERR_NOT_STARTED;
    if (!_events.setAlarm(ab, wakes & acpi.ACPI_WAKEF_ALARM != 0)) return acpi.ACPIERR_NO_WAKE;
    return acpi.ACPIERR_OK;
}
