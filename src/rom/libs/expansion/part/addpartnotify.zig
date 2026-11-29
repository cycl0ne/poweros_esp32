// SPDX-License-Identifier: MPL-2.0
//! AddPartNotify: a task told each time a part of a kind arrives or goes.

const sdk = @import("sdk");
const exec = sdk.exec;
const expansion = sdk.expansion;
const ExpansionBase = @import("../expansion_base.zig").ExpansionBase;
const _part = @import("_part.zig");

/// A task told each time a part of a kind arrives or goes.
///
/// SYNOPSIS:
/// ```zig
/// fn AddPartNotify(eb: *ExpansionBase, kind: u32, task: *exec.Task, signals: u32) ?*expansion.PartNotify
/// ```
///
/// SINCE: 1.7. LVO -80.
///
/// INPUTS:
/// - `kind` - PARTKIND_*, or PARTKIND_ANY for every kind.
/// - `task` - the task told.
/// - `signals` - the signals it is sent.
///
/// RESULT:
/// The request, for RemPartNotify; null without memory.
///
/// BEHAVIOR:
/// From now on, each part of `kind` AddBoardPart adds and each
/// RemBoardPart takes away sends `signals` to `task`. A signal says that
/// a part came or went, not which: the task looks with FindBoardPart, as
/// it looked at its start. The parts there already are not told of.
///
/// CONTEXT:
/// - Waits: for memory, and for the library's lock on the parts added,
///   which is held only while one is added or taken away.
/// - Interrupts: no.
/// - Locks: none held on return.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The request is the library's, freed by RemPartNotify, which `task`'s
/// owner calls before the task goes - a signal is never sent to a task
/// that is gone.
///
/// NOTES:
/// A driver that starts before its part arrives finds nothing with
/// FindBoardPart: it asks here first, then looks, so that a part that
/// arrives between the two is not missed.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RemPartNotify`, `AddBoardPart`, `RemBoardPart`, `FindBoardPart`
///
/// EXAMPLES:
/// ```zig
/// const notify = eb.AddPartNotify(st.PARTKIND_PCI, sys.FindTask(null).?, arrived) orelse return;
/// defer eb.RemPartNotify(notify);
/// lookForBridges(eb);
/// while (sys.Wait(arrived | exec.SIGBREAKF_CTRL_C) & arrived != 0) lookForBridges(eb);
/// ```
pub fn AddPartNotify(eb: *ExpansionBase, kind: u32, task: *exec.Task, signals: u32) ?*expansion.PartNotify {
    const sys = eb.sys_base;
    const memory = sys.AllocMem(@sizeOf(_part.Record), exec.MEMF_CLEAR) orelse return null;
    const record: *_part.Record = @ptrCast(@alignCast(memory));
    record.* = .{ .kind = kind, .task = task, .signals = signals };
    sys.ObtainSemaphore(&eb.added_lock);
    sys.AddTail(&eb.part_notify, &record.node);
    sys.ReleaseSemaphore(&eb.added_lock);
    return @ptrCast(record);
}
