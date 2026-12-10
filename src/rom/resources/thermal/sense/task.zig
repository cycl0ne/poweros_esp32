// SPDX-License-Identifier: MPL-2.0
//! The task that reads: every two seconds - a round - each of the
//! board's sensors is read (`_sense.zig`), its state stored, and the
//! programs that asked told when a flag of THERMF_CHANGES changed; the
//! board's fans turned as the first sensor's reading asks
//! (`../fan/_fan.zig`); and the firmware's fans read. A thermal zone the
//! firmware describes (`../acpi/_acpi.zig`) is read in the rounds its
//! period asks for, and between them as soon as the firmware says its
//! temperature changed: the task waits for the round's time and for the
//! firmware's notifications both.
//!
//! **The limits.** THERMF_HOT is set at the sensor's hot temperature and
//! above, and cleared again only THERMAL_HYSTERESIS below it; THERMF_CRITICAL
//! the same at its critical one. A sensor that gives no reading has
//! neither. A zone that comes to its critical temperature has the machine
//! shut down.

const sdk = @import("sdk");
const exec = sdk.exec;
const thermal = sdk.resources.thermal;
const timer = sdk.devices.timer;
const ExecBase = sdk.interface.exec.ExecBase;
const ThermalBase = @import("../thermal_base.zig").ThermalBase;
const _sense = @import("_sense.zig");
const Sensor = _sense.Sensor;
const _notify = @import("../notify/_notify.zig");
const _fan = @import("../fan/_fan.zig");
const _acpi = @import("../acpi/_acpi.zig");

/// How often the sensors are read: a round.
const period_us: u32 = 2_000_000;
const round_ms: u32 = period_us / 1000;
/// The readings' frames; where the firmware has code to run, the frames of
/// the zones' and fans' methods as well, as much as acpi.resource's own
/// task has for them; elsewhere as every task's, 16 KiB on the 32-bit
/// chips, 32 KiB on the 64-bit ones.
const stack_size: u32 = if (_acpi.on_firmware) 32 * 1024 else 4096 * @sizeOf(usize);
/// Below every program: it reads and nothing waits for it.
const task_pri = -5;
const task_name = "thermal.resource";

/// The task started, on a machine with a sensor or whose firmware's code
/// may describe one. False without memory for its stack.
pub fn start(tb: *ThermalBase) bool {
    const sys = tb.sys_base;
    const stack = sys.AllocMem(stack_size, exec.MEMF_CLEAR) orelse return false;
    tb.stack = stack;
    tb.task = .{
        .node = .{ .type = .task, .pri = task_pri, .name = task_name },
        .sp_lower = @intFromPtr(stack),
        .sp_upper = @intFromPtr(stack) + stack_size,
    };
    _ = sys.AddTask(&tb.task, &thermalTask, null);
    return true;
}

fn thermalTask(sys: *ExecBase) callconv(.c) void {
    const tb: *ThermalBase = @alignCast(@fieldParentPtr("task", sys.FindTask(null).?));
    const port = sys.CreateMsgPort() orelse return;
    var wait: timer.TimeRequest = .{};
    wait.node.message.reply_port = port;
    wait.node.message.length = @sizeOf(timer.TimeRequest);
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_VBLANK, &wait.node, 0) != 0) return;
    _acpi.listen(tb, round_ms);
    while (true) {
        round(tb);
        wait.node.command = timer.TR_ADDREQUEST;
        wait.time = timer.TimeVal.fromMicros(period_us);
        sys.SendIO(&wait.node);
        // Until the round's time is up: what the firmware notifies, as it
        // comes. A signal left from a round before wakes the wait once,
        // and finds the request still out.
        while (sys.CheckIO(&wait.node) == null) {
            const woken = sys.Wait(port.sigMask() | tb.notice_signal);
            if (woken & tb.notice_signal != 0) {
                _acpi.heard(tb, round_ms);
                readDue(tb);
            }
        }
        _ = sys.WaitIO(&wait.node);
    }
}

/// A round: each of the board's sensors read, and each zone whose period
/// came round or that said it changed; the board's fans turned as the
/// first sensor's reading asks, and the firmware's read.
fn round(tb: *ThermalBase) void {
    for (0..tb.units) |index| {
        const unit: u32 = @intCast(index);
        const sensor = &tb.sensors[unit];
        if (sensor.zone != null and !dueNow(sensor)) continue;
        const reading = readUnit(tb, unit);
        if (unit == 0) _fan.turn(tb, reading);
    }
    _acpi.readFans(tb);
}

/// Each zone that said it changed read at once.
fn readDue(tb: *ThermalBase) void {
    for (tb.sensors[0..tb.units], 0..) |*sensor, unit| {
        if (sensor.zone == null or !sensor.due) continue;
        sensor.due = false;
        sensor.left = sensor.period;
        _ = readUnit(tb, @intCast(unit));
    }
}

/// Whether a zone is read in this round: it said it changed, or its
/// period came round.
pub fn dueNow(sensor: *Sensor) bool {
    if (sensor.due) {
        sensor.due = false;
        sensor.left = sensor.period;
        return true;
    }
    if (sensor.period == 0) return false;
    if (sensor.left > 1) {
        sensor.left -= 1;
        return false;
    }
    sensor.left = sensor.period;
    return true;
}

/// Sensor `unit` read and its state stored, and the reading answered. A
/// zone that comes to its critical temperature has the machine shut down.
fn readUnit(tb: *ThermalBase, unit: u32) ?i32 {
    const sensor = &tb.sensors[unit];
    const zone = _acpi.on_firmware and sensor.zone != null;
    const reading = if (zone) _acpi.read(tb, unit) else _sense.read(sensor);
    // The task is the one that writes the state: its own read of it needs
    // no lock.
    const was = tb.states[unit].flags;
    update(tb, unit, reading);
    const now = tb.states[unit].flags;
    if (zone and was & thermal.THERMF_CRITICAL == 0 and now & thermal.THERMF_CRITICAL != 0) _acpi.critical(tb, unit);
    return reading;
}

/// A reading of sensor `unit` (null: none) stored, and the programs told
/// if a limit's flag changed.
pub fn update(tb: *ThermalBase, unit: u32, reading: ?i32) void {
    const sys = tb.sys_base;
    const sensor = &tb.sensors[unit];
    sys.ObtainSemaphore(&tb.lock);
    defer sys.ReleaseSemaphore(&tb.lock);
    const state = &tb.states[unit];
    const was = state.flags;
    var flags: u32 = 0;
    if (reading) |value| {
        flags = thermal.THERMF_MEASURED;
        if (reached(was & thermal.THERMF_HOT != 0, value, sensor.hot)) flags |= thermal.THERMF_HOT;
        if (reached(was & thermal.THERMF_CRITICAL != 0, value, sensor.critical)) flags |= thermal.THERMF_CRITICAL;
    }
    state.flags = flags;
    state.millicelsius = reading orelse 0;
    state.serial +%= 1;
    if ((was ^ flags) & thermal.THERMF_CHANGES != 0) _notify.changed(tb);
}

/// Whether a reading of `value` holds a limit at `limit` (0: none),
/// whose flag was set or not.
fn reached(was_set: bool, value: i32, limit: i32) bool {
    if (limit == 0) return false;
    if (value >= limit) return true;
    return was_set and value > limit - thermal.THERMAL_HYSTERESIS;
}
