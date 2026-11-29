// SPDX-License-Identifier: MPL-2.0
//! thermal.resource: the machine's temperatures, as its sensors last read
//! them, who is told when one runs hot, and its fans.
//!
//! What a board has is its PARTKIND_THERMAL parts: each is a unit, in the
//! order the board lists them, started at init by its chip's code
//! (`sense/_sense.zig`; the JH7110's own sensor, `jh7110/sensor.zig`,
//! the BCM2712's, `bcm2712/sensor.zig`, and the temperature AMD's
//! processors report of themselves, `amd/sensor.zig`). On a machine
//! whose firmware has code to run, the thermal zones that code describes
//! are units after them, and the fans it describes come after the
//! board's, both taken once the code is started (`acpi/_acpi.zig`).
//! A task of the resource's reads every sensor every two seconds
//! (`sense/task.zig`) - a zone as often as the firmware asks, and when it
//! says its temperature changed -, so ReadTemperature answers at once,
//! and the programs that asked with AddThermalNotify are signalled when a
//! reading passes its sensor's hot or critical temperature, either way. A
//! zone at its critical temperature has the machine shut down. The same
//! task turns the board's PARTKIND_FAN parts as fast as its first
//! sensor's temperature asks (`fan/_fan.zig`; a fan on the RP1's PWM,
//! `rp1/fan.zig`), and reads the firmware's fans; ReadFan answers both.
//!
//! Each call is a file of its own under `state/` and `notify/`. The jump
//! table is thermal_lvo.zig, the ROM tag and init thermal_init.zig, the
//! base thermal_base.zig. This file holds the names the rest of the
//! kernel reaches the resource by, and the tests of it working as a
//! whole.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const thermal = sdk.resources.thermal;

const thermal_base = @import("thermal_base.zig");
const thermal_init = @import("thermal_init.zig");

// The tag is an export in .resident, found there by its address; this
// keeps it in whatever is built from thermal.resource.
comptime {
    _ = &thermal_init.thermal_resource_tag;
}

/// The resource's base.
pub const ThermalBase = thermal_base.ThermalBase;
/// What the resource is on exec's list as.
pub const RESOURCE_NAME = thermal_init.RESOURCE_NAME;
/// The ROM tag, for the host tests that make the resource from it.
pub const thermal_resource_tag = thermal_init.thermal_resource_tag;

// --- tests ------------------------------------------------------------------------

const testing = std.testing;
const kexec = @import("../../libs/exec/exec.zig");
const task = @import("sense/task.zig");
const sense = @import("sense/_sense.zig");
const sensor = @import("jh7110/sensor.zig");
const bcm2712 = @import("bcm2712/sensor.zig");
const fan = @import("fan/_fan.zig");
const rp1_fan = @import("rp1/fan.zig");
const amd = @import("amd/sensor.zig");
const zone = @import("acpi/zone.zig");
const firmware_fan = @import("acpi/fan.zig");
const acpi = sdk.resources.acpi;

test {
    _ = @import("thermal_lvo.zig");
}

test "with no sensor on the board: no unit, and told so" {
    const tb = try setUp();
    defer kexec.deinit();
    var state: thermal.ThermalState = .{ .flags = 0xFF, .millicelsius = 1 };
    try testing.expect(!call(tb).ReadTemperature(0, &state));
    try testing.expectEqual(@as(u32, 0), state.flags);
    try testing.expectEqual(@as(i32, 0), state.millicelsius);
    try testing.expect(state.name == null);
    try testing.expect(tb.stack == null);
    try testing.expectEqual(@as(u32, 0), tb.fan_count);
    try tearDown(tb);
}

test "readings: the limits with their hysteresis, and a notification on each change" {
    const tb = try setUp();
    defer kexec.deinit();
    // As a board with the JH7110's sensor would have it.
    tb.sensors[0] = .{ .hot = sensor.hot, .critical = sensor.critical, .name = "SoC", .started = true };
    tb.states[0] = .{ .hot_millicelsius = sensor.hot, .critical_millicelsius = sensor.critical, .name = "SoC" };
    tb.units = 1;
    const sys = tb.sys_base;
    const bit: u32 = 1 << 20;
    const notify = call(tb).AddThermalNotify(sys.FindTask(null).?, bit) orelse return error.NoNotify;
    _ = sys.SetSignal(0, bit);

    // Before the first reading: the name and the limits, no temperature.
    var state: thermal.ThermalState = .{};
    try testing.expect(!call(tb).ReadTemperature(0, &state));
    try testing.expectEqual(@as(i32, 85_000), state.hot_millicelsius);
    try testing.expectEqualStrings("SoC", std.mem.span(state.name.?));

    // A reading below the limits: measured, and no change to tell.
    task.update(tb, 0, 47_250);
    try testing.expect(call(tb).ReadTemperature(0, &state));
    try testing.expectEqual(@as(i32, 47_250), state.millicelsius);
    try testing.expectEqual(thermal.THERMF_MEASURED, state.flags);
    try testing.expect(sys.SetSignal(0, bit) & bit == 0);

    // Hot, told; still hot within the hysteresis, not told again.
    task.update(tb, 0, 85_000);
    try testing.expect(sys.SetSignal(0, bit) & bit != 0);
    task.update(tb, 0, 83_500);
    _ = call(tb).ReadTemperature(0, &state);
    try testing.expect(state.flags & thermal.THERMF_HOT != 0);
    try testing.expect(sys.SetSignal(0, bit) & bit == 0);
    // Two degrees below: cleared, told.
    task.update(tb, 0, 83_000);
    _ = call(tb).ReadTemperature(0, &state);
    try testing.expect(state.flags & thermal.THERMF_HOT == 0);
    try testing.expect(sys.SetSignal(0, bit) & bit != 0);

    // Critical is hot as well.
    task.update(tb, 0, 100_500);
    _ = call(tb).ReadTemperature(0, &state);
    try testing.expectEqual(thermal.THERMF_MEASURED | thermal.THERMF_HOT | thermal.THERMF_CRITICAL, state.flags);
    try testing.expect(sys.SetSignal(0, bit) & bit != 0);

    // No reading any more: neither limit, told.
    task.update(tb, 0, null);
    try testing.expect(!call(tb).ReadTemperature(0, &state));
    try testing.expectEqual(@as(u32, 0), state.flags);
    try testing.expect(sys.SetSignal(0, bit) & bit != 0);

    // A unit past the board's: all 0.
    try testing.expect(!call(tb).ReadTemperature(1, &state));
    try testing.expect(state.name == null);

    call(tb).RemThermalNotify(notify);
    tb.units = 0;
    try tearDown(tb);
}

test "the JH7110's conversion: DOUT * 237.5 / 4094 - 81.1 degrees" {
    // Worked by hand, in whole thousandths as Linux's integer arithmetic
    // has them.
    try testing.expectEqual(@as(i32, -81_042), sensor.millicelsius(1));
    try testing.expectEqual(@as(i32, 25_525), sensor.millicelsius(1838));
    try testing.expectEqual(@as(i32, 37_708), sensor.millicelsius(2048));
    try testing.expectEqual(@as(i32, 156_458), sensor.millicelsius(4095));
}

test "the BCM2712's conversion: 450 - 0.55 * code degrees" {
    // As cpu-thermal's coefficients have it; 685 and 702 were read on a
    // CM5, at 73.25 and 63.9 degrees.
    try testing.expectEqual(@as(i32, 73_250), bcm2712.millicelsius(685));
    try testing.expectEqual(@as(i32, 63_900), bcm2712.millicelsius(702));
    try testing.expectEqual(@as(i32, 450_000), bcm2712.millicelsius(0));
}

test "the fan's steps: each trip taken where it is, given up 5 degrees below" {
    // No reading: full speed.
    try testing.expectEqual(fan.top, fan.stepFor(0, null));
    // Up, a step at each trip, and from cold to hot at once.
    try testing.expectEqual(@as(u8, 0), fan.stepFor(0, 49_999));
    try testing.expectEqual(@as(u8, 1), fan.stepFor(0, 50_000));
    try testing.expectEqual(@as(u8, 2), fan.stepFor(1, 60_000));
    try testing.expectEqual(@as(u8, 3), fan.stepFor(2, 67_500));
    try testing.expectEqual(@as(u8, 4), fan.stepFor(3, 75_000));
    try testing.expectEqual(@as(u8, 4), fan.stepFor(0, 80_000));
    // Down: a step held to 5 degrees below its trip, then given up.
    try testing.expectEqual(@as(u8, 4), fan.stepFor(4, 70_000));
    try testing.expectEqual(@as(u8, 3), fan.stepFor(4, 69_999));
    try testing.expectEqual(@as(u8, 1), fan.stepFor(1, 45_000));
    try testing.expectEqual(@as(u8, 0), fan.stepFor(1, 44_999));
    // A step not taken is not held: within 5 degrees of it, still below.
    try testing.expectEqual(@as(u8, 1), fan.stepFor(1, 58_000));
    // From full speed at the start, down to what the reading asks.
    try testing.expectEqual(@as(u8, 0), fan.stepFor(fan.top, 40_000));
    try testing.expectEqual(@as(u8, 3), fan.stepFor(fan.top, 68_000));
}

test "an AMD processor's register: eighths of a degree from bit 21, 49 below where the range is selected" {
    try testing.expectEqual(@as(i32, 45_000), amd.millicelsiusOf(360 << 21, 0));
    // The range selected, or both of the other two bits: 49 degrees off.
    try testing.expectEqual(@as(i32, 46_000), amd.millicelsiusOf(760 << 21 | 1 << 19, 0));
    try testing.expectEqual(@as(i32, 46_000), amd.millicelsiusOf(760 << 21 | 3 << 16, 0));
    try testing.expectEqual(@as(i32, 95_000), amd.millicelsiusOf(760 << 21 | 1 << 16, 0));
    // The part's offset taken off; nothing below zero; the most it holds.
    try testing.expectEqual(@as(i32, 25_000), amd.millicelsiusOf(360 << 21, 20_000));
    try testing.expectEqual(@as(i32, 0), amd.millicelsiusOf(1 << 19, 0));
    try testing.expectEqual(@as(i32, 255_875), amd.millicelsiusOf(0xFFE0_0000, 0));
}

test "a thermal zone's tenths of a kelvin: counted from what its critical temperature shows" {
    // The NucBox's zone: 2932 and 3832 counted from 273.2, 20 and 110
    // degrees.
    const offset = zone.offsetOf(3832);
    try testing.expectEqual(@as(i32, 273_200), offset);
    try testing.expectEqual(@as(?i32, 20_000), zone.millicelsiusOf(2932, offset));
    try testing.expectEqual(@as(i32, 110_000), zone.limitOf(3832, offset));
    // A critical temperature written from 273.0 or 273.1; none.
    try testing.expectEqual(@as(i32, 100_000), zone.limitOf(3730, zone.offsetOf(3730)));
    try testing.expectEqual(@as(i32, 100_000), zone.limitOf(3731, zone.offsetOf(3731)));
    try testing.expectEqual(@as(i32, 273_200), zone.offsetOf(0));
    // A limit at or below zero degrees is none; just above, it is one.
    try testing.expectEqual(@as(i32, 0), zone.limitOf(null, offset));
    try testing.expectEqual(@as(i32, 0), zone.limitOf(2732, offset));
    try testing.expectEqual(@as(i32, 100), zone.limitOf(2733, offset));
    // A temperature beyond 10 000 kelvin is none; zero kelvin is one.
    try testing.expectEqual(@as(?i32, null), zone.millicelsiusOf(100_001, offset));
    try testing.expectEqual(@as(?i32, -273_200), zone.millicelsiusOf(0, offset));
}

test "a thermal zone's period: tenths of a second in rounds, a part of one counted whole" {
    try testing.expectEqual(@as(u32, 0), zone.periodOf(null, 2000));
    try testing.expectEqual(@as(u32, 0), zone.periodOf(0, 2000));
    try testing.expectEqual(@as(u32, 1), zone.periodOf(1, 2000));
    try testing.expectEqual(@as(u32, 1), zone.periodOf(20, 2000));
    try testing.expectEqual(@as(u32, 3), zone.periodOf(50, 2000));
    try testing.expectEqual(@as(u32, 1 << 16), zone.periodOf(0xFFFF_FFFF_FFFF, 2000));

    // A zone read every third round, the first at once; one with no
    // period read when it says so alone.
    var every: sense.Sensor = .{ .period = 3, .left = 3, .due = true };
    try testing.expect(task.dueNow(&every));
    try testing.expect(!task.dueNow(&every));
    try testing.expect(!task.dueNow(&every));
    try testing.expect(task.dueNow(&every));
    var told: sense.Sensor = .{ .due = true };
    try testing.expect(task.dueNow(&told));
    try testing.expect(!task.dueNow(&told));
    told.due = true;
    try testing.expect(task.dueNow(&told));
}

test "a fan's _FST: its speed, none where it is all ones or no such package" {
    const speed = [_]acpi.AcpiValue{
        .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 0 },
        .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 50 },
        .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 2400 },
    };
    const package: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_PACKAGE, .to = .{ .elements = &speed }, .count = 3 };
    try testing.expectEqual(@as(?u32, 2400), firmware_fan.speedOf(&package));
    const unknown = [_]acpi.AcpiValue{ speed[0], speed[1], .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 0xFFFF_FFFF } };
    try testing.expectEqual(@as(?u32, null), firmware_fan.speedOf(&.{ .kind = acpi.ACPI_VALUE_PACKAGE, .to = .{ .elements = &unknown }, .count = 3 }));
    try testing.expectEqual(@as(?u32, null), firmware_fan.speedOf(&.{ .kind = acpi.ACPI_VALUE_PACKAGE, .to = .{ .elements = &speed }, .count = 2 }));
    try testing.expectEqual(@as(?u32, null), firmware_fan.speedOf(&.{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 2400 }));
}

test "the fans: the board's first, by how hard each is driven, then the firmware's, by speed" {
    const tb = try setUp();
    defer kexec.deinit();
    // As a board with a fan the resource turns, and firmware that
    // describes one, would have it.
    tb.fans[0] = .{ .started = true, .step = 2, .name = "fan" };
    tb.fan_count = 1;
    tb.firmware_fans[0] = .{ .name = "\\_SB_.FAN0", .rpm = 2400, .measured = true, .serial = 7 };
    tb.firmware_fan_count = 1;

    var state: thermal.FanState = .{};
    try testing.expect(call(tb).ReadFan(0, &state));
    try testing.expectEqual(thermal.FANF_LEVEL | thermal.FANF_TURNED, state.flags);
    try testing.expectEqual(@as(u32, 59), state.percent);
    try testing.expectEqualStrings("fan", std.mem.span(state.name.?));
    try testing.expect(call(tb).ReadFan(1, &state));
    try testing.expectEqual(thermal.FANF_SPEED, state.flags);
    try testing.expectEqual(@as(u32, 2400), state.rpm);
    try testing.expectEqual(@as(u32, 7), state.serial);
    // Past them: nothing, and no name.
    try testing.expect(!call(tb).ReadFan(2, &state));
    try testing.expect(state.name == null);
    // A board's fan that did not start, and a firmware's that gave no
    // speed: there, named, and nothing to say.
    tb.fans[0].started = false;
    tb.firmware_fans[0].measured = false;
    try testing.expect(!call(tb).ReadFan(0, &state));
    try testing.expect(state.name != null);
    try testing.expect(!call(tb).ReadFan(1, &state));
    try testing.expect(state.name != null);
    // Full speed and none.
    try testing.expectEqual(@as(u32, 98), fan.percentOf(fan.top));
    try testing.expectEqual(@as(u32, 0), fan.percentOf(0));

    tb.fan_count = 0;
    tb.firmware_fan_count = 0;
    try tearDown(tb);
}

test "the RP1 fan's duty: pwm-fan's share of 41566 ns, in 20 ns ticks" {
    try testing.expectEqual(@as(u32, 2078), rp1_fan.range_ticks);
    try testing.expectEqual(@as(u32, 0), rp1_fan.dutyTicks(0));
    try testing.expectEqual(@as(u32, 611), rp1_fan.dutyTicks(75));
    try testing.expectEqual(@as(u32, 1426), rp1_fan.dutyTicks(175));
    try testing.expectEqual(@as(u32, 2078), rp1_fan.dutyTicks(rp1_fan.full));
}

fn setUp() !*ThermalBase {
    try kexec.setUp();
    const made = kexec.InitResident(kexec.SysBase, &thermal_resource_tag, null) orelse return error.NoResource;
    return @fieldParentPtr("lib", @as(*exec.Library, @ptrCast(@alignCast(made))));
}

fn tearDown(tb: *ThermalBase) !void {
    kexec.RemResource(kexec.SysBase, @ptrCast(&tb.lib));
    kexec.freeLibraryMemory(kexec.SysBase, &tb.lib);
    try kexec.expectNoLeaks();
}

/// The resource as a program calls it, through its jump table.
fn call(tb: *ThermalBase) *sdk.interface.thermal.ThermalBase {
    return @ptrCast(tb);
}
