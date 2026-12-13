// SPDX-License-Identifier: MPL-2.0
//! AbortPkt: asks the handler to answer a packet in flight at once.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const DosBase = @import("../dos_base.zig").DosBase;
const DosPacket = dos.DosPacket;
const MsgPort = exec.MsgPort;
const _packet = @import("_packet.zig");

/// Asks for a packet sent with SendPkt to be abandoned.
///
/// SYNOPSIS:
/// ```zig
/// fn AbortPkt(db: *DosBase, port: *MsgPort, packet: *DosPacket) void
/// ```
///
/// SINCE: 1.0. LVO -36.
///
/// INPUTS:
/// - `port` - the handler's port the packet went to.
/// - `packet` - the packet.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The handler is sent ACTION_ABORT with the packet in dp_Arg1 and its
/// answer waited for (since 1.32; before, the call did nothing). A
/// handler that still has the packet and can give it back answers it at
/// once - a console a READ waiting for a line with -1 and ERROR_BREAK, a
/// WAIT_CHAR with DOSFALSE -; one that cannot, or no longer has it,
/// leaves it as it is. Either way the packet comes back to its reply
/// port as every packet does, and is waited for there.
///
/// CONTEXT:
/// - Waits: yes, for the handler's answer to ACTION_ABORT.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The packet stays the handler's until it comes back.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SendPkt`, `WaitPkt`, `StartRead`
///
/// EXAMPLES:
/// ```zig
/// dos_lib.AbortPkt(handler_port, &pkt);
/// _ = dos_lib.WaitPkt(); // it comes back all the same
/// ```
pub fn AbortPkt(db: *DosBase, port: *MsgPort, packet: *DosPacket) void {
    _ = _packet.exchange(db.sys_base, port, @intFromEnum(dos.ActionCode.abort), .{ @bitCast(@intFromPtr(packet)), 0, 0, 0, 0 });
}
