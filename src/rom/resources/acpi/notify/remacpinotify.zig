// SPDX-License-Identifier: MPL-2.0
//! RemAcpiNotify: a request to be told of notifications given back.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const acpi_base = @import("../acpi_base.zig");
const AcpiBase = acpi_base.AcpiBase;
const Asked = acpi_base.Asked;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");

/// No more notifications for a request.
///
/// SYNOPSIS:
/// ```zig
/// fn RemAcpiNotify(ab: *AcpiBase, notify: ?*acpi.AcpiNotify) void
/// ```
///
/// SINCE: 1.6. LVO -44.
///
/// INPUTS:
/// - `notify` - the request, from AddAcpiNotify; null does nothing.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The task is signalled no more for the request, and what it has not
/// taken is no longer its. A signal sent before the call may still be
/// set: the task clears it where it waits for those signals again.
///
/// CONTEXT:
/// - Waits: for the namespace, while a method changes it.
/// - Interrupts: no.
/// - Locks: takes the namespace.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The request is the resource's again: nothing may use it after.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddAcpiNotify`, `NextAcpiNotify`
///
/// EXAMPLES:
/// ```zig
/// ab.RemAcpiNotify(request);
/// sys.FreeSignal(bit);
/// ```
pub fn RemAcpiNotify(ab: *AcpiBase, notify: ?*acpi.AcpiNotify) void {
    const asked: *Asked = @ptrCast(@alignCast(notify orelse return));
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    var link = &ab.asked;
    while (link.*) |at| : (link = &at.next) {
        if (at != asked) continue;
        link.* = at.next;
        if (at.node) |node| namespace.unhold(ab, node);
        machine.free(ab, Asked, at);
        return;
    }
}
