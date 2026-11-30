// SPDX-License-Identifier: MPL-2.0
//! GetAcpiTableRoot: where the firmware's description tables are - the
//! root the resource found at cold start, for a program to read them by.

const AcpiBase = @import("../acpi_base.zig").AcpiBase;

/// Where the firmware's tables are.
///
/// SYNOPSIS:
/// ```zig
/// fn GetAcpiTableRoot(ab: *AcpiBase) usize
/// ```
///
/// SINCE: 1.17. LVO -68.
///
/// INPUTS:
/// None.
///
/// RESULT:
/// The address of the tables' root - the structure that begins "RSD PTR
/// " and points at the list of them -, or 0 where the machine has none.
///
/// BEHAVIOR:
/// The resource finds the root at cold start, where the board's firmware
/// part (expansion.library: PARTKIND_FIRMWARE, CHIP_ACPI) names it, and
/// keeps it only where its checksums and its list's hold. It is there
/// before StartAcpi, and the call answers the same before and after: the
/// tables are what the firmware left, and the start reads them without
/// changing them.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes; it reads one address.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The tables are the firmware's, in memory the system keeps and maps
/// where it is: a program reads them in place and never writes them.
///
/// NOTES:
/// sdk.hardware.acpi reads them: `rootAt` the root and its list,
/// `headerOf` each table's header, `dsdtOf` and `facsOf` what the fixed
/// description points at. The root is the tables', not the namespace's -
/// that is `\`, which FindAcpiNode starts from where its scope is null.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StartAcpi`, `FindAcpiNode`
///
/// EXAMPLES:
/// ```zig
/// const root = hw.rootAt(ab.GetAcpiTableRoot()) orelse return;
/// var index: u32 = 0;
/// while (index < root.count) : (index += 1) {
///     const header = hw.headerOf(root.table(index));
///     // header.signature, header.length, header.sound
/// }
/// ```
pub fn GetAcpiTableRoot(ab: *AcpiBase) usize {
    return ab.firmware;
}
