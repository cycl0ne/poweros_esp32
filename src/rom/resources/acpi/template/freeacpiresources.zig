// SPDX-License-Identifier: MPL-2.0
//! FreeAcpiResources: what GetAcpiResources answered, given back.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");

/// The block GetAcpiResources answered given back.
///
/// SYNOPSIS:
/// ```zig
/// fn FreeAcpiResources(ab: *AcpiBase, resources: ?*acpi.AcpiResources) void
/// ```
///
/// SINCE: 1.2. LVO -16.
///
/// INPUTS:
/// - `resources` - what GetAcpiResources answered; null does nothing.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The block goes back to the resource's memory whole: the entries and
/// every array and name they point at.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing of the block may be used after.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetAcpiResources`
///
/// EXAMPLES:
/// ```zig
/// const resources = ab.GetAcpiResources(device, null) orelse return;
/// defer ab.FreeAcpiResources(resources);
/// ```
pub fn FreeAcpiResources(ab: *AcpiBase, resources: ?*acpi.AcpiResources) void {
    const block = resources orelse return;
    machine.freeBytes(ab, @ptrCast(block), block.size);
}
