// SPDX-License-Identifier: MPL-2.0
//! FreeAcpiValue: what EvaluateAcpi answered, given back.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const _evaluate = @import("_evaluate.zig");

/// What EvaluateAcpi answered, given back.
///
/// SYNOPSIS:
/// ```zig
/// fn FreeAcpiValue(ab: *AcpiBase, value: ?*acpi.AcpiValue) void
/// ```
///
/// SINCE: 1.3. LVO -28.
///
/// INPUTS:
/// - `value` - what EvaluateAcpi answered; null does nothing.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The block the value is in - with every value, text and byte it
/// points at - goes back to the resource's memory.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The block is the resource's again: nothing in it may be read after.
///
/// NOTES:
/// Only the value EvaluateAcpi answered is given back, never one of the
/// values inside it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `EvaluateAcpi`
///
/// EXAMPLES:
/// ```zig
/// const value = ab.EvaluateAcpi(null, "\\_SB.PCI0._HID", null, 0, null) orelse return;
/// defer ab.FreeAcpiValue(value);
/// ```
pub fn FreeAcpiValue(ab: *AcpiBase, value: ?*acpi.AcpiValue) void {
    _evaluate.freeAnswer(ab, value orelse return);
}
