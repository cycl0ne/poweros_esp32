// SPDX-License-Identifier: MIT
//! AddPCIIntServer: a server on a function's INTx line.

const sdk = @import("sdk");
const exec = sdk.exec;
const pci = sdk.pci;
const PCIBase = @import("../pci_base.zig").PCIBase;
const _host = @import("../host/_host.zig");

/// A server run whenever a function raises its INTx line.
///
/// SYNOPSIS:
/// ```zig
/// fn AddPCIIntServer(base: *PCIBase, device: *pci.PCIDevice, server: *exec.Interrupt) bool
/// ```
///
/// SINCE: 1.0. LVO -44.
///
/// INPUTS:
/// - `device` - a function the caller has claimed.
/// - `server` - an `Interrupt` whose `code` is an `IntServerFn`, as
///   AddIntServer takes one.
///
/// RESULT:
/// True when the server is on the line; false for a function that has
/// no INTx line (`interrupt_pin` 0) or none routed (`interrupt` 0),
/// signals messages instead (AllocPCIVectors), which switched it off, or
/// has two servers on its line already.
///
/// BEHAVIOR:
/// Where the host bridge's lines are sources of the interrupt controller
/// of their own (QEMU's), the server goes on the source's chain with
/// AddIntServer. Where the bridge gathers them on one interrupt (the
/// JH7110's), it goes on the library's chain for the line, which the
/// library's own server on the bridge's interrupt runs whenever the
/// bridge has seen the line raised; the bridge's interrupt is hooked
/// with the first server and the line let through.
///
/// Either way the server is run as AddIntServer runs it, with the exec
/// interrupt number the line ends up on, and answers non-zero when the
/// interrupt was its function's: the line may be shared with other
/// functions, whose servers come after.
///
/// Where the host bridge's description arrives after the walk and routes
/// the function's line elsewhere (PART_PciRoutes) - a machine whose
/// firmware's tables are read once the system runs -, the library moves
/// the server to the new line, and `interrupt` says that one from then
/// on.
///
/// CONTEXT:
/// - Waits: no. The server itself must not wait.
/// - Interrupts: safe. It takes Disable.
/// - Locks: takes Disable, which guards the chains and the function's
///   servers.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The `Interrupt` stays the caller's and must outlive its place on the
/// chain: RemPCIIntServer before it goes.
///
/// NOTES:
/// INTx is a level: a server makes its function let go of the line
/// before it answers, or it is run again at once.
///
/// A function with message-signalled interrupts is hooked with
/// AddPCIVectorServer: its messages do not share a line, and a bridge
/// with many functions behind it has no more lines than four.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RemPCIIntServer`, `AllocPCIVectors`, `AddIntServer`
///
/// EXAMPLES:
/// ```zig
/// unit.server = .{ .node = .{ .type = .interrupt, .name = "xhci.device" }, .data = unit, .code = @ptrCast(&intServer) };
/// if (!pb.AddPCIIntServer(function, &unit.server)) return poll(unit);
/// ```
pub fn AddPCIIntServer(_: *PCIBase, device: *pci.PCIDevice, server: *exec.Interrupt) bool {
    const entry = _host.entryOf(device);
    if (entry.root_pin == 0 or device.vectors != 0) return false;
    const sys = entry.host.sys;
    sys.Disable();
    defer sys.Enable();
    if (device.interrupt == 0) return false;
    return _host.addLineServer(entry, server);
}
