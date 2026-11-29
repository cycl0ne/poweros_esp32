// SPDX-License-Identifier: MPL-2.0
//! What the machine itself can do about its power, which is one thing:
//! turn off. It is the firmware's to do. What a machine is written to in
//! order to be off is described in the firmware's own tables, in their
//! own language: where acpi.resource has started their code, the machine
//! is put into the off state they describe (`../source/acpi.zig`), which
//! tells the firmware first. Where it has not, or that does not turn the
//! machine off, this asks the chip's system file, where the kernel left
//! the firmware's own call as it started.
//!
//! A chip whose machines cannot do it compiles none of the second and
//! answers that they cannot.

const sdk = @import("sdk");
const PowerBase = @import("../power_base.zig").PowerBase;
const firmware = @import("../source/acpi.zig");

/// The chips whose machines have firmware that can turn them off.
const by_firmware = sdk.hardware.chip == .x64uefi;

/// Whether this machine can be turned off at all.
pub fn canOff() bool {
    if (comptime by_firmware) return sdk.hardware.system.canPowerOff();
    return false;
}

/// The machine off: into the off state the firmware's tables describe,
/// and where that returns, by the firmware's own call. It returns only
/// where neither could be done.
pub fn off(pb: *PowerBase) void {
    firmware.off(pb);
    if (comptime by_firmware) sdk.hardware.system.powerOffChip();
}
