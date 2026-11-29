// SPDX-License-Identifier: MPL-2.0
//! AddAcpiNotify: a task signalled each time the firmware's code
//! notifies a node.

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const acpi_base = @import("../acpi_base.zig");
const AcpiBase = acpi_base.AcpiBase;
const Asked = acpi_base.Asked;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;

/// Asks to be told each time the firmware's code notifies `node`.
///
/// SYNOPSIS:
/// ```zig
/// fn AddAcpiNotify(ab: *AcpiBase, node: ?*acpi.AcpiNode, task: *exec.Task, signals: u32) ?*acpi.AcpiNotify
/// ```
///
/// SINCE: 1.6. LVO -36.
///
/// INPUTS:
/// - `node` - the device, processor or thermal zone (FindAcpiNode,
///   NextAcpiDevice); null for every one of them.
/// - `task` - who is told.
/// - `signals` - what it is told with, the task's own signals.
///
/// RESULT:
/// The request, or null without memory.
///
/// BEHAVIOR:
/// From now on, each time the bytecode's Notify names `node` - or any
/// node, where it is null - `signals` are sent to `task`, and the
/// notification is kept for the request to take with NextAcpiNotify:
/// what it is about and its value. Signals do not count, so a task woken
/// takes every notification that waits, until NextAcpiNotify answers
/// false. Only what is sent after the call reaches the request.
///
/// A notification is sent by the firmware's methods: those the machine's
/// events run (StartAcpi turns the events on), those the start runs, and
/// those EvaluateAcpi runs. The start sends one of its own as it ends,
/// about the root, to requests for any node (ACPI_NOTIFY_STARTED): a
/// request made before StartAcpi learns by it that the devices the
/// firmware describes are there to be found.
///
/// CONTEXT:
/// - Waits: for the namespace, while a method changes it.
/// - Interrupts: no.
/// - Locks: takes the namespace.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The request is the resource's until RemAcpiNotify gives it back,
/// which the caller does before `task` ends or frees `signals`.
///
/// NOTES:
/// The resource keeps the last 32 notifications: a request that falls
/// further behind than that is told how many it missed
/// (AcpiNotice.missed).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NextAcpiNotify`, `RemAcpiNotify`, `FindAcpiNode`
///
/// EXAMPLES:
/// ```zig
/// const button = ab.NextAcpiDevice(null, "PNP0C0C") orelse return;
/// const bit = sys.AllocSignal(-1);
/// const request = ab.AddAcpiNotify(button, sys.FindTask(null).?, @as(u32, 1) << @intCast(bit)) orelse return;
/// defer ab.RemAcpiNotify(request);
/// ```
pub fn AddAcpiNotify(ab: *AcpiBase, node: ?*acpi.AcpiNode, task: *exec.Task, signals: u32) ?*acpi.AcpiNotify {
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    const asked = machine.alloc(ab, Asked) orelse return null;
    const about: ?*Node = if (node) |given| namespace.hold(@ptrCast(@alignCast(given))) else null;
    asked.* = .{ .next = ab.asked, .node = about, .task = task, .signals = signals, .taken = ab.notices.sent };
    ab.asked = asked;
    return @ptrCast(asked);
}
