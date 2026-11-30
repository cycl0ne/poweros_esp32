// SPDX-License-Identifier: MPL-2.0
//! A fan the firmware's code describes (a device of the identity
//! PNP0C0B), read through acpi.resource: its speed as `_FST` answers it,
//! a package of the form's revision, the control value the fan was last
//! set to, and its speed in turns a minute - all ones where it cannot
//! tell. A fan without `_FST`, one the firmware only turns on and off,
//! has no speed to read.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = acpi.AcpiBase;

/// The identity a fan is described by.
pub const FAN_ID = "PNP0C0B";

/// The firmware's fans the resource reads at the most; any beyond them
/// are left out.
pub const max_fans = 2;

/// A fan the firmware describes: its node, its name - its path -, and
/// its speed as last read, with whether it gave one and how often it was
/// read.
pub const FirmwareFan = extern struct {
    node: ?*acpi.AcpiNode = null,
    name: ?[*:0]const u8 = null,
    rpm: u32 = 0,
    measured: bool = false,
    serial: u32 = 0,
};

/// The fan's speed in turns a minute; null where it says none.
pub fn read(ab: *AcpiBase, fan: *acpi.AcpiNode) ?u32 {
    const value = ab.EvaluateAcpi(fan, "_FST", null, 0, null) orelse return null;
    defer ab.FreeAcpiValue(value);
    return speedOf(value);
}

/// The speed a `_FST` package holds, or null: no such package, or all
/// ones.
pub fn speedOf(value: *const acpi.AcpiValue) ?u32 {
    if (value.kind != acpi.ACPI_VALUE_PACKAGE or value.count < 3) return null;
    const speed = value.to.elements[2];
    if (speed.kind != acpi.ACPI_VALUE_INTEGER or speed.integer >= 0xFFFF_FFFF) return null;
    return @intCast(speed.integer);
}
