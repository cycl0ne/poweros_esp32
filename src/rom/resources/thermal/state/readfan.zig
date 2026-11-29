// SPDX-License-Identifier: MPL-2.0
//! ReadFan: a fan as last read or turned.

const sdk = @import("sdk");
const thermal = sdk.resources.thermal;
const ThermalBase = @import("../thermal_base.zig").ThermalBase;
const _fan = @import("../fan/_fan.zig");

/// A fan as last read or turned.
///
/// SYNOPSIS:
/// ```zig
/// fn ReadFan(tb: *ThermalBase, unit: u32, state: *thermal.FanState) bool
/// ```
///
/// SINCE: 1.2. LVO -16.
///
/// INPUTS:
/// - `unit` - the fan: the board's fans first, in the order the board
///   lists them, then the ones the firmware describes, in its namespace's
///   order; 0 is the first.
/// - `state` - filled in; all 0 for a unit there is no fan for.
///
/// RESULT:
/// True where `state` holds the fan's speed or how hard it is driven;
/// false where there is no such fan, or it has given neither yet.
///
/// BEHAVIOR:
/// A board's fan, which the resource turns, says how hard it is driven:
/// FANF_LEVEL and FANF_TURNED, `percent` the share of its full speed it
/// was last set to as the board's first sensor asked; one that did not
/// start gives nothing. A fan the firmware describes says its speed -
/// FANF_SPEED, `rpm` - as its `_FST` last answered, which is read every
/// two seconds; the firmware turns it, and one that answers no speed
/// gives nothing. Every fan there is has its name: its part's label or
/// chip, or its path in the firmware's namespace. The firmware's fans
/// are there once its code is started (`C:Acpi START`).
///
/// CONTEXT:
/// - Waits: for the resource's lock, which is held only while a reading
///   is stored.
/// - Interrupts: no.
/// - Locks: none held on return.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `state` is the caller's. The name it points at is the resource's, and
/// stays for as long as the system runs.
///
/// NOTES:
/// A program that lists the fans asks unit 0 on and stops at the first
/// that has no name.
///
/// BUGS:
/// A board's fan says how hard it is driven, not how fast it turns.
///
/// SEE ALSO:
/// `ReadTemperature`
///
/// EXAMPLES:
/// ```zig
/// var state: thermal.FanState = .{};
/// var unit: u32 = 0;
/// while (true) : (unit += 1) {
///     const read = tb.ReadFan(unit, &state);
///     if (state.name == null) break;
///     if (read and state.flags & thermal.FANF_SPEED != 0) {
///         // state.rpm turns a minute
///     }
/// }
/// ```
pub fn ReadFan(tb: *ThermalBase, unit: u32, state: *thermal.FanState) bool {
    const sys = tb.sys_base;
    sys.ObtainSemaphoreShared(&tb.lock);
    defer sys.ReleaseSemaphore(&tb.lock);
    if (unit < tb.fan_count) {
        // Only the task turns a board's fan: its step and its count are
        // each one word, read as the task last left them.
        const fan = &tb.fans[unit];
        state.* = .{ .name = fan.name, .serial = fan.serial };
        if (!fan.started) return false;
        state.flags = thermal.FANF_LEVEL | thermal.FANF_TURNED;
        state.percent = _fan.percentOf(fan.step);
        return true;
    }
    const index = unit - tb.fan_count;
    if (index >= tb.firmware_fan_count) {
        state.* = .{};
        return false;
    }
    const described = &tb.firmware_fans[index];
    state.* = .{ .name = described.name, .serial = described.serial };
    if (!described.measured) return false;
    state.flags = thermal.FANF_SPEED;
    state.rpm = described.rpm;
    return true;
}
