// SPDX-License-Identifier: MPL-2.0
//! IsAcpiStarted: whether the firmware's code is started - what the last
//! StartAcpi left, read without waiting.

const AcpiBase = @import("../acpi_base.zig").AcpiBase;

/// Whether StartAcpi has started the machine.
///
/// SYNOPSIS:
/// ```zig
/// fn IsAcpiStarted(ab: *AcpiBase) bool
/// ```
///
/// SINCE: 1.16. LVO -64.
///
/// INPUTS:
/// None.
///
/// RESULT:
/// True once a StartAcpi has come back with ACPIERR_OK: the firmware's
/// tables loaded into the namespace, the machine started as the firmware
/// asks to be, its events served. False before that, while a start is
/// under way, and after starts that answered anything else.
///
/// BEHAVIOR:
/// The call reads what the last start left, and runs nothing: it answers
/// at once, also while another task's start is under way. A start is
/// never undone, so true holds for as long as the machine runs. False
/// can turn true at any moment, by another task's StartAcpi; the
/// resource's own notification, ACPI_NOTIFY_STARTED about the root, tells
/// a task that asked for it (AddAcpiNotify) when.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes; it reads one flag.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is handed over.
///
/// NOTES:
/// Until the machine is started, the namespace holds the names it starts
/// with alone - of the devices, the scopes `\_SB` and `\_TZ` -, there are
/// no events, and EnterAcpiState and SetAcpiWake answer
/// ACPIERR_NOT_STARTED. A start that stopped the machine never came back:
/// after the machine is restarted its code is not started, and
/// `C:Acpi START` does not try again by itself.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StartAcpi`, `AddAcpiNotify`
///
/// EXAMPLES:
/// ```zig
/// if (!ab.IsAcpiStarted()) {
///     // no events and no devices yet: StartAcpi starts the code
/// }
/// ```
pub fn IsAcpiStarted(ab: *AcpiBase) bool {
    return ab.started;
}
