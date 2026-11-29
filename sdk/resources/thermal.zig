// SPDX-License-Identifier: MIT
//! thermal.resource: the machine's temperatures, as its sensors last read
//! them - the chip's own, any other the board describes, and the thermal
//! zones the machine's firmware describes - its fans, and who is told
//! when a sensor runs hot.
//!
//! What a board has is its PARTKIND_THERMAL parts (expansion.library),
//! the resource's first units in the order the board lists them: unit 0
//! is the first. Each names its chip (PART_Chip), where it is
//! (PART_Address) and what it measures (PART_Label). A processor that
//! reports its own temperature is such a part where the kernel found it.
//! On a machine whose firmware has code to run, the thermal zones that
//! code describes follow, once it is started (`C:Acpi START`), each named
//! by its path (`\_TZ.TZ01`): its temperature as the firmware answers it,
//! its hot and critical temperatures the firmware's, and the zone read
//! as often as the firmware asks, and whenever it says the temperature
//! changed.
//!
//! The resource reads every sensor every two seconds on a task of its
//! own, so ReadTemperature answers at once. Each sensor has two
//! temperatures its chip or the firmware sets: hot, where the chip
//! should be spared, and critical, where it must stop. A program that
//! wants to hear when a sensor passes one of them, either way, asks with
//! AddThermalNotify. A thermal zone at its critical temperature has the
//! machine shut down (power.resource's ShutDown): that is what the
//! firmware gives the temperature for.
//!
//! **Fans.** The board's PARTKIND_FAN parts come first, which the
//! resource turns as fast as the board's first sensor asks; then the
//! fans the firmware describes, whose speed it reads. ReadFan answers
//! either as last read.
//!
//! Get its base with OpenResource(THERMALNAME); its functions are in
//! sdk/interface/thermal.zig.

/// The resource's name, for OpenResource.
pub const THERMALNAME = "thermal.resource";

/// A sensor's state, as ReadTemperature fills it.
pub const ThermalState = extern struct {
    /// THERMF_*.
    flags: u32 = 0,
    /// The temperature as last read, in thousandths of a degree Celsius.
    millicelsius: i32 = 0,
    /// Where THERMF_HOT and THERMF_CRITICAL are set: the sensor's chip's
    /// limits, in thousandths of a degree Celsius; 0 where its chip names
    /// none, and the flag is never set.
    hot_millicelsius: i32 = 0,
    critical_millicelsius: i32 = 0,
    /// What the sensor measures, from its part (PART_Label, else
    /// PART_ChipName); null if the part names nothing.
    name: ?[*:0]const u8 = null,
    /// How many times the sensor has been read since the resource
    /// started; a program that asks again sees whether it is newer.
    serial: u32 = 0,
};

/// The sensor gave a reading: `millicelsius` holds it.
pub const THERMF_MEASURED: u32 = 1 << 0;
/// The reading is at the hot temperature or above; at the critical one
/// or above. Each is cleared THERMAL_HYSTERESIS below it.
pub const THERMF_HOT: u32 = 1 << 1;
pub const THERMF_CRITICAL: u32 = 1 << 2;

/// The flags whose change a notification is sent for.
pub const THERMF_CHANGES: u32 = THERMF_HOT | THERMF_CRITICAL;

/// How far below its temperature THERMF_HOT or THERMF_CRITICAL is
/// cleared again, in thousandths of a degree: 2 degrees, so a reading
/// that wavers at the limit does not set and clear it in turn.
pub const THERMAL_HYSTERESIS: i32 = 2000;

/// A program told of changes (AddThermalNotify): the resource's, given
/// back with RemThermalNotify.
pub const ThermalNotify = opaque {};

/// A fan's state, as ReadFan fills it.
pub const FanState = extern struct {
    /// FANF_*.
    flags: u32 = 0,
    /// Where FANF_SPEED is set: how fast it turns, in turns a minute.
    rpm: u32 = 0,
    /// Where FANF_LEVEL is set: how hard it is driven, in hundredths of
    /// its full speed.
    percent: u32 = 0,
    /// What the fan is, from its part (PART_Label, else PART_ChipName) or
    /// the firmware's path to it; null where neither names it.
    name: ?[*:0]const u8 = null,
    /// How many times the fan has been read or turned since the resource
    /// started.
    serial: u32 = 0,
};

/// `rpm` holds the fan's speed, as it was last read.
pub const FANF_SPEED: u32 = 1 << 0;
/// `percent` holds how hard the fan is driven.
pub const FANF_LEVEL: u32 = 1 << 1;
/// The resource sets the fan's speed itself, as the temperature asks.
pub const FANF_TURNED: u32 = 1 << 2;

pub const ThermalBase = @import("../interface/thermal.zig").ThermalBase;
