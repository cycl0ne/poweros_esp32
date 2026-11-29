// SPDX-License-Identifier: MPL-2.0
//! Who asked to be told of the firmware's notifications (AddAcpiNotify):
//! a request each, in a chain from the base, the latest first, each with
//! the node it is for - held, or null for every node -, the task and the
//! signals it is told with, and its place among the notifications kept
//! (`interpreter/notice.zig`). A notification signals every request it
//! is for as it is sent; the request's NextAcpiNotify takes it from
//! there. The chain and the places are under the namespace's lock, which
//! the bytecode's Notify runs under.

const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;

/// Every request for `node`, and every one for all nodes, signalled.
pub fn tell(ab: *AcpiBase, node: *Node) void {
    var at = ab.asked;
    while (at) |asked| : (at = asked.next) {
        if (asked.node) |wanted| {
            if (wanted != node) continue;
        }
        ab.machine.signal(ab, asked.task, asked.signals);
    }
}
