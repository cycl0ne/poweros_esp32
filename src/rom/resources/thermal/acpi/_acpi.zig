// SPDX-License-Identifier: MPL-2.0
//! The thermal zones and the fans the machine's firmware describes, read
//! through acpi.resource, on a machine whose firmware has code to run.
//!
//! The resource's task asks to be told of every notification the code
//! sends (AddAcpiNotify) and, once the code is started - its own
//! notification says so, or it was before the task asked -, takes what
//! the code describes: each zone a unit after the board's sensors
//! (`zone.zig`), each fan after the board's fans (`fan.zig`), each named
//! by its path. Taking them again takes only what is new. A zone's 0x80
//! - its temperature changed - has it read at the next chance, which is
//! at once; its 0x81 - its limits changed - has those asked again first.
//! Notifications the request fell behind on have every zone read.
//!
//! **At its critical temperature** a zone has the machine shut down by
//! power.resource, which stops the drives first (ShutDown): the firmware
//! gives a zone a critical temperature as the one the machine is to be
//! off at. It is said in the log first.

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const power = sdk.resources.power;
const AcpiBase = acpi.AcpiBase;
const PowerBase = power.PowerBase;
const _base = @import("../thermal_base.zig");
const ThermalBase = _base.ThermalBase;
const zone = @import("zone.zig");
const fan = @import("fan.zig");

/// The chips whose machines have firmware code to run.
pub const on_firmware = sdk.hardware.chip == .x64uefi;

/// What a thermal zone's notification says: its temperature changed; its
/// limits did.
const TEMPERATURE_CHANGED: u32 = 0x80;
const LIMITS_CHANGED: u32 = 0x81;

/// What ShutDown is given to say.
const AT_CRITICAL = "a thermal zone is at its critical temperature";

/// acpi.resource, where the machine has firmware code to run.
pub fn open(tb: *ThermalBase) ?*AcpiBase {
    if (comptime !on_firmware) return null;
    const resource = tb.sys_base.OpenResource(acpi.ACPINAME) orelse return null;
    return @ptrCast(@alignCast(resource));
}

/// The task told of every notification, and what the code describes
/// taken, in case it was started before: from the task, its rounds
/// `round_ms` long.
pub fn listen(tb: *ThermalBase, round_ms: u32) void {
    if (comptime !on_firmware) return;
    const ab = tb.acpi orelse return;
    const bit = tb.sys_base.AllocSignal(-1);
    if (bit < 0) return;
    tb.notice_signal = @as(u32, 1) << @intCast(bit);
    tb.acpi_notify = ab.AddAcpiNotify(null, &tb.task, tb.notice_signal);
    take(tb, ab, round_ms);
}

/// Every notification that waits taken: the start's has what the code
/// describes taken, a zone's has it read at the next chance.
pub fn heard(tb: *ThermalBase, round_ms: u32) void {
    if (comptime !on_firmware) return;
    const ab = tb.acpi orelse return;
    const notify = tb.acpi_notify orelse return;
    var notice: acpi.AcpiNotice = .{};
    while (ab.NextAcpiNotify(notify, &notice)) {
        if (notice.missed != 0) {
            for (tb.sensors[0..tb.units]) |*sensor| sensor.due = sensor.zone != null;
        }
        if (notice.value == acpi.ACPI_NOTIFY_STARTED) {
            take(tb, ab, round_ms);
            continue;
        }
        if (notice.value != TEMPERATURE_CHANGED and notice.value != LIMITS_CHANGED) continue;
        const node = notice.node orelse continue;
        for (tb.sensors[0..tb.units], 0..) |*sensor, unit| {
            if (sensor.zone != node) continue;
            if (notice.value == LIMITS_CHANGED) setLimits(tb, @intCast(unit), zone.limits(ab, node));
            sensor.due = true;
        }
    }
}

/// Zone `unit`'s temperature, in thousandths of a degree; null where it
/// answers none.
pub fn read(tb: *ThermalBase, unit: u32) ?i32 {
    const ab = tb.acpi orelse return null;
    const sensor = &tb.sensors[unit];
    return zone.read(ab, sensor.zone orelse return null, sensor.kelvin);
}

/// Every fan the firmware describes read, its speed stored.
pub fn readFans(tb: *ThermalBase) void {
    if (comptime !on_firmware) return;
    const ab = tb.acpi orelse return;
    const sys = tb.sys_base;
    for (tb.firmware_fans[0..tb.firmware_fan_count]) |*described| {
        const speed = fan.read(ab, described.node orelse continue);
        sys.ObtainSemaphore(&tb.lock);
        described.rpm = speed orelse 0;
        described.measured = speed != null;
        described.serial +%= 1;
        sys.ReleaseSemaphore(&tb.lock);
    }
}

/// Zone `unit` at its critical temperature: said, and the machine shut
/// down.
pub fn critical(tb: *ThermalBase, unit: u32) void {
    const sys = tb.sys_base;
    // The task is the one that writes the state: its own read needs no
    // lock.
    const state = tb.states[unit];
    const name: [*:0]const u8 = state.name orelse "?";
    exec.klog(sys, exec.LOG_WARNING, "thermal: the zone %s is at %u.%u °C, at or above its critical %u.%u °C\n", .{
        name, whole(state.millicelsius), tenth(state.millicelsius), whole(state.critical_millicelsius), tenth(state.critical_millicelsius),
    });
    const resource = sys.OpenResource(power.POWERNAME) orelse return;
    const pb: *PowerBase = @ptrCast(@alignCast(resource));
    pb.ShutDown(AT_CRITICAL);
}

/// What the started code describes and the resource has not taken yet:
/// each zone a unit, as far as there is room, its limits asked before its
/// temperature, which is read in the next round; and each fan.
fn take(tb: *ThermalBase, ab: *AcpiBase, round_ms: u32) void {
    const sys = tb.sys_base;
    var at: ?*acpi.AcpiNode = null;
    while (ab.NextAcpiZone(at)) |found| : (at = found) {
        if (tb.units == _base.max_units) break;
        if (isUnit(tb, found)) continue;
        const unit = tb.units;
        const name = nameOf(tb, ab, found, unit);
        const given = zone.limits(ab, found);
        const rounds = zone.period(ab, found, round_ms);
        tb.sensors[unit] = .{
            .name = name,
            .hot = given.hot,
            .critical = given.critical,
            .started = true,
            .zone = found,
            .kelvin = given.offset,
            .period = rounds,
            .left = rounds,
            .due = true,
        };
        sys.ObtainSemaphore(&tb.lock);
        tb.states[unit] = .{ .hot_millicelsius = given.hot, .critical_millicelsius = given.critical, .name = name };
        tb.units += 1;
        sys.ReleaseSemaphore(&tb.lock);
        if (rounds == 0) {
            exec.klog(sys, exec.LOG_INFO, "thermal: the zone %s, read when it says it changed\n", .{name});
        } else {
            exec.klog(sys, exec.LOG_INFO, "thermal: the zone %s, read every %u s\n", .{ name, rounds * round_ms / 1000 });
        }
        if (given.critical != 0) {
            exec.klog(sys, exec.LOG_INFO, "thermal: %s: critical at %u.%u °C, where the machine goes off\n", .{ name, whole(given.critical), tenth(given.critical) });
        }
        if (given.hot != 0) {
            exec.klog(sys, exec.LOG_INFO, "thermal: %s: hot at %u.%u °C\n", .{ name, whole(given.hot), tenth(given.hot) });
        }
    }
    var device: ?*acpi.AcpiNode = null;
    while (ab.NextAcpiDevice(device, fan.FAN_ID)) |found| : (device = found) {
        if (tb.firmware_fan_count == fan.max_fans) break;
        if (isFan(tb, found)) continue;
        const index = tb.firmware_fan_count;
        const name = nameOf(tb, ab, found, _base.max_units + index);
        sys.ObtainSemaphore(&tb.lock);
        tb.firmware_fans[index] = .{ .node = found, .name = name };
        tb.firmware_fan_count += 1;
        sys.ReleaseSemaphore(&tb.lock);
        exec.klog(sys, exec.LOG_INFO, "thermal: the fan %s\n", .{name});
    }
}

/// Zone `unit`'s limits set to `given`, its state's with them.
fn setLimits(tb: *ThermalBase, unit: u32, given: zone.Limits) void {
    const sys = tb.sys_base;
    const sensor = &tb.sensors[unit];
    sensor.hot = given.hot;
    sensor.critical = given.critical;
    sensor.kelvin = given.offset;
    sys.ObtainSemaphore(&tb.lock);
    tb.states[unit].hot_millicelsius = given.hot;
    tb.states[unit].critical_millicelsius = given.critical;
    sys.ReleaseSemaphore(&tb.lock);
}

fn isUnit(tb: *const ThermalBase, node: *acpi.AcpiNode) bool {
    for (tb.sensors[0..tb.units]) |sensor| {
        if (sensor.zone == node) return true;
    }
    return false;
}

fn isFan(tb: *const ThermalBase, node: *acpi.AcpiNode) bool {
    for (tb.firmware_fans[0..tb.firmware_fan_count]) |described| {
        if (described.node == node) return true;
    }
    return false;
}

/// `node`'s path, in the base's name `slot`.
fn nameOf(tb: *ThermalBase, ab: *AcpiBase, node: *acpi.AcpiNode, slot: u32) [*:0]const u8 {
    const buffer = &tb.names[slot];
    _ = ab.GetAcpiPath(node, buffer, _base.name_size);
    buffer[_base.name_size - 1] = 0;
    return @ptrCast(buffer);
}

/// Thousandths of a degree as whole degrees and the tenth after them,
/// rounded, for the log: what is not above zero says 0.0.
fn whole(millicelsius: i32) u32 {
    return tenthsOf(millicelsius) / 10;
}
fn tenth(millicelsius: i32) u32 {
    return tenthsOf(millicelsius) % 10;
}
fn tenthsOf(millicelsius: i32) u32 {
    if (millicelsius <= 0) return 0;
    return @intCast(@divTrunc(millicelsius + 50, 100));
}
