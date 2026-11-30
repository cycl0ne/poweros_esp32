// SPDX-License-Identifier: MPL-2.0
//! thermal.resource's base: the machine's sensors - the board's, and the
//! thermal zones its firmware describes -, each one's state as last read,
//! who is told of a change, the fans - the board's, which it turns, and
//! the firmware's, whose speed it reads -, and the task that reads and
//! turns them.

const sdk = @import("sdk");
const exec = sdk.exec;
const thermal = sdk.resources.thermal;
const acpi = sdk.resources.acpi;
const ExecBase = sdk.interface.exec.ExecBase;
const Sensor = @import("sense/_sense.zig").Sensor;
const _fan = @import("fan/_fan.zig");
const fan = @import("acpi/fan.zig");

/// The sensors the resource reads at the most - the board's first, then
/// the firmware's zones -; any beyond them are left out.
pub const max_units = 4;

/// How long a name the firmware's path gives a zone or a fan is kept,
/// its NUL with it: a longer path is cut.
pub const name_size = 32;

pub const ThermalBase = extern struct {
    lib: exec.Library,
    sys_base: *ExecBase,
    /// The board's sensors, found once at init, and how many there are.
    sensors: [max_units]Sensor = @splat(.{}),
    units: u32 = 0,
    /// Each sensor's state as last read, and the programs told of a
    /// change: both under `lock`.
    states: [max_units]thermal.ThermalState = @splat(.{}),
    notify: exec.List = .{},
    lock: exec.SignalSemaphore = .{},
    /// The board's fans, found once at init, and how many there are:
    /// only the task turns them.
    fans: [_fan.max_fans]_fan.Fan = @splat(.{}),
    fan_count: u32 = 0,
    /// The fans the firmware describes, found as its code is started,
    /// and each one's speed as last read: under `lock`.
    firmware_fans: [fan.max_fans]fan.FirmwareFan = @splat(.{}),
    firmware_fan_count: u32 = 0,
    /// The paths that name the zones - at their units - and the
    /// firmware's fans, after them.
    names: [max_units + fan.max_fans][name_size]u8 = @splat(@splat(0)),
    /// acpi.resource, where the machine has firmware code to run; the
    /// task's request to be told of what that code notifies, and the
    /// signal it is told with.
    acpi: ?*acpi.AcpiBase = null,
    acpi_notify: ?*acpi.AcpiNotify = null,
    notice_signal: u32 = 0,
    /// The task that reads, and its stack; none on a machine with
    /// neither a sensor nor firmware code that may describe one.
    task: exec.Task = .{},
    stack: ?*anyopaque = null,
};
