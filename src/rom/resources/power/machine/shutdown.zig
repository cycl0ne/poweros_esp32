// SPDX-License-Identifier: MPL-2.0
//! ShutDown: the machine off as a press of its button turns it off where
//! nobody listens - its drives stopped first, on the resource's own task
//! where it has one.

const sdk = @import("sdk");
const exec = sdk.exec;
const PowerBase = @import("../power_base.zig").PowerBase;
const task = @import("../button/task.zig");

/// The machine shut down: its drives stopped, then turned off.
///
/// SYNOPSIS:
/// ```zig
/// fn ShutDown(pb: *PowerBase, why: ?[*:0]const u8) void
/// ```
///
/// SINCE: 1.3. LVO -24.
///
/// INPUTS:
/// - `why` - what makes the machine go off, said in the log as it goes;
///   null for nothing to say.
///
/// RESULT:
/// None. It returns at once where the resource's task does the work;
/// where it does not, only where the machine did not go off.
///
/// BEHAVIOR:
/// `why` is said in the log as a warning, and the machine is turned off
/// the way a press of its power button turns it off where no program has
/// asked to be told of one: every drive a device feeds is stopped, so
/// that a file system writes out what it is holding and closes its
/// medium, and the machine is then turned off as PowerOff turns it off,
/// a wake that SetPowerWake set kept. A drive that will not stop - a
/// program still has something open on it - does not hold the machine
/// up. Who asked to be told of a press is not asked: this is no press,
/// and the machine is not theirs to keep on.
///
/// Where the resource's task runs - on a machine with a power button, or
/// whose firmware's code may describe one -, the work is the task's, at a
/// priority above the programs whose drives it stops, and the call
/// returns at once. Where it does not, the work is the caller's. A
/// machine that does not go off goes on running, its drives given back.
///
/// CONTEXT:
/// - Waits: not where the task runs; where it does not, for every drive
///   to stop and for as long as PowerOff waits.
/// - Interrupts: no - from a task.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `why` is the caller's, read during the call.
///
/// NOTES:
/// It is a service's to call when the machine must stop -
/// thermal.resource's, at the critical temperature the firmware gives a
/// thermal zone - rather than a program's: a program that offers to turn
/// the machine off stops the drives with its user's say and calls
/// PowerOff, as C:Shutdown does.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `PowerOff`, `AddPowerNotify`, `SetPowerWake`
///
/// EXAMPLES:
/// ```zig
/// pb.ShutDown("the processor is at its critical temperature");
/// ```
pub fn ShutDown(pb: *PowerBase, why: ?[*:0]const u8) void {
    const sys = pb.sys_base;
    if (why) |said| exec.klog(sys, exec.LOG_WARNING, "power: %s: the machine goes off\n", .{said});
    if (pb.off_signal != 0) {
        sys.Signal(&pb.task, pb.off_signal);
        return;
    }
    task.turnOff(pb);
}
