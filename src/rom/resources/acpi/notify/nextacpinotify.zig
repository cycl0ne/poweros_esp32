// SPDX-License-Identifier: MPL-2.0
//! NextAcpiNotify: the next notification a request has not taken.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const acpi_base = @import("../acpi_base.zig");
const AcpiBase = acpi_base.AcpiBase;
const Asked = acpi_base.Asked;
const notices = @import("../interpreter/notice.zig");

/// The oldest notification for a request that it has not taken.
///
/// SYNOPSIS:
/// ```zig
/// fn NextAcpiNotify(ab: *AcpiBase, notify: *acpi.AcpiNotify, notice: *acpi.AcpiNotice) bool
/// ```
///
/// SINCE: 1.6. LVO -40.
///
/// INPUTS:
/// - `notify` - the request, from AddAcpiNotify.
/// - `notice` - where the notification goes.
///
/// RESULT:
/// True with `notice` filled in; false where none waits, and `notice` is
/// left as it was.
///
/// BEHAVIOR:
/// The notifications are taken in the order they were sent, each once:
/// `node` is what it is about, `value` what it says (ACPI_NOTIFY_*, or
/// the node's kind's own from ACPI_NOTIFY_DEVICE_SPECIFIC on), `missed`
/// how many were sent before it, since the request last took one, that
/// the resource no longer keeps - not all of them need have been for
/// the request.
///
/// CONTEXT:
/// - Waits: for the namespace, while a method changes it.
/// - Interrupts: no.
/// - Locks: takes the namespace, shared with other readers.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `notice` is the caller's; the node in it the resource's, good for as
/// long as the system runs.
///
/// NOTES:
/// A request is one task's: two tasks taking from the same request take
/// each notification once between them.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddAcpiNotify`, `RemAcpiNotify`, `GetAcpiPath`
///
/// EXAMPLES:
/// ```zig
/// _ = sys.Wait(signals);
/// var told: acpi.AcpiNotice = .{};
/// while (ab.NextAcpiNotify(request, &told)) {
///     if (told.value == 0x80) pressed();
/// }
/// ```
pub fn NextAcpiNotify(ab: *AcpiBase, notify: *acpi.AcpiNotify, notice: *acpi.AcpiNotice) bool {
    const asked: *Asked = @ptrCast(@alignCast(notify));
    ab.machine.lock(ab, true);
    defer ab.machine.unlock(ab);
    const taken = notices.next(ab, &asked.taken, asked.node) orelse return false;
    notice.* = .{ .node = @ptrCast(taken.node), .value = taken.value, .missed = taken.missed };
    return true;
}
