// SPDX-License-Identifier: MPL-2.0
//! GetAcpiEvents: the machine's events the resource serves, with how
//! often each was raised.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const _events = @import("_events.zig");

/// The machine's events the resource serves.
///
/// SYNOPSIS:
/// ```zig
/// fn GetAcpiEvents(ab: *AcpiBase, events: ?[*]acpi.AcpiEvent, count: u32) u32
/// ```
///
/// SINCE: 1.6; the embedded controller's event since 1.8, the clock's
/// alarm turned on since 1.9. LVO -48.
///
/// INPUTS:
/// - `events` - where they go; null only counts them.
/// - `count` - how many `events` has room for.
///
/// RESULT:
/// How many there are, which may be more than `count`: the first `count`
/// of them are written.
///
/// BEHAVIOR:
/// The fixed events the resource answers come first (ACPI_EVENT_FIXED,
/// `number` ACPI_FIXED_*): the firmware giving back the lock it shares,
/// where the machine has one; the sleep button, where it is fixed
/// hardware; the clock's alarm, where the fixed block reports it - on
/// while SetAcpiWake has the machine wake on it, and off again once it
/// came. Then
/// each general event (ACPI_EVENT_GENERAL, by its number) that has a
/// method, that wakes the machine, that is the embedded controller's, or
/// that was raised: whether it is level-triggered, has a method, wakes
/// the machine, is on and is the controller's (ACPI_EVENTF_*), and how
/// many times it was raised since StartAcpi turned the events on. An
/// event wakes the machine where a device's `_PRW` names it, whether the
/// device is there or not, but for the buttons' and the lid's: theirs is
/// an event of the running machine too. The controller's event is raised
/// once each time the controller's status changes and runs the methods
/// its answers name (`_Qxx`), with no method of its own; it is on
/// whether it wakes the machine or not. The power button is
/// power.resource's, and not among them.
///
/// Before StartAcpi, and on a machine without the fixed hardware, there
/// are none.
///
/// CONTEXT:
/// - Waits: for the namespace, while a method changes it.
/// - Interrupts: no.
/// - Locks: takes the namespace, shared with other readers.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `events` is the caller's.
///
/// NOTES:
/// The counts go on while the call reads them: two calls a second apart
/// say how often each was raised in between.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StartAcpi`, `AddAcpiNotify`, `SetAcpiWake`
///
/// EXAMPLES:
/// ```zig
/// var events: [64]acpi.AcpiEvent = undefined;
/// const count = @min(ab.GetAcpiEvents(&events, events.len), events.len);
/// for (events[0..count]) |event| {
///     if (event.flags & acpi.ACPI_EVENTF_ENABLED != 0) on += 1;
/// }
/// ```
pub fn GetAcpiEvents(ab: *AcpiBase, events: ?[*]acpi.AcpiEvent, count: u32) u32 {
    ab.machine.lock(ab, true);
    defer ab.machine.unlock(ab);
    const state = &ab.events;
    var total: u32 = 0;
    for (_events.FIXED, 0..) |number, index| {
        const bit = @as(u16, 1) << @intCast(number);
        if (state.fixed_served & bit == 0) continue;
        const flags: u8 = if (state.fixed_enabled & bit != 0) acpi.ACPI_EVENTF_ENABLED else 0;
        put(events, count, total, .{ .kind = acpi.ACPI_EVENT_FIXED, .flags = flags, .number = number, .raised = state.fixed_raised[index] });
        total += 1;
    }
    const table = state.table orelse return total;
    var slot: u32 = 0;
    while (slot < state.count) : (slot += 1) {
        const gpe = table[slot];
        if (gpe.flags & (acpi.ACPI_EVENTF_METHOD | acpi.ACPI_EVENTF_WAKE | acpi.ACPI_EVENTF_CONTROLLER) == 0 and gpe.raised == 0) continue;
        put(events, count, total, .{ .kind = acpi.ACPI_EVENT_GENERAL, .flags = gpe.flags, .number = @intCast(_events.numberOf(state, slot)), .raised = gpe.raised });
        total += 1;
    }
    return total;
}

/// The event `index` written where `events` has room for it.
fn put(events: ?[*]acpi.AcpiEvent, count: u32, index: u32, event: acpi.AcpiEvent) void {
    const into = events orelse return;
    if (index < count) into[index] = event;
}
