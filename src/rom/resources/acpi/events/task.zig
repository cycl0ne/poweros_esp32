// SPDX-License-Identifier: MPL-2.0
//! The task behind the machine's events, and the server that wakes it:
//! the server takes what the hardware reports on its line and masks it
//! (`_events.serve`), the task runs each event's method and turns the
//! event on again (`_events.dispatch`).
//!
//! It is a task rather than the server itself because a method is the
//! firmware's code, run by the interpreter: it takes the namespace, which
//! an interrupt may not wait for, and as long as the firmware's code
//! takes - it may wait in a Sleep, or for the lock it shares with the
//! firmware.
//!
//! The line is shared - power.resource's server is on it too, for the
//! power button - so the server answers only for what it took: a line
//! raised for the button alone is not this server's interrupt. It is
//! level-triggered, as this line always is, so an event the servers after
//! it were not asked about this time raises it again at once.

const sdk = @import("sdk");
const exec = sdk.exec;
const vec = exec.vec;
const ExecBase = sdk.interface.exec.ExecBase;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const _events = @import("_events.zig");

/// The interpreter's state is in the pool, never on the stack; what a
/// method's run keeps on it is the evaluation's frames, a few KiB.
const STACK_SIZE = 32 * 1024;
/// Above the programs it runs the firmware's answers for, as
/// power.resource's task is: an event is acted on while the machine is
/// busy.
const TASK_PRI = 5;
const TASK_NAME = "acpi.resource";

/// The task started and waited for, then the server put on `line`. False
/// without memory for its stack or a signal for it, and then neither is
/// there.
pub fn start(ab: *AcpiBase, line: u32) bool {
    const sys = ab.sys_base;
    const events = &ab.event_task;
    const bit = sys.AllocSignal(-1);
    if (bit < 0) return false;
    defer sys.FreeSignal(bit);
    const stack = sys.AllocMem(STACK_SIZE, exec.MEMF_CLEAR) orelse return false;
    events.stack = stack;
    events.starter = sys.FindTask(null);
    events.start_signal = @as(u32, 1) << @intCast(bit);
    events.task = .{
        .node = .{ .type = .task, .pri = TASK_PRI, .name = TASK_NAME },
        .sp_lower = @intFromPtr(stack),
        .sp_upper = @intFromPtr(stack) + STACK_SIZE,
    };
    _ = sys.AddTask(&events.task, &eventTask, null);
    _ = sys.Wait(events.start_signal);
    if (events.signal == 0) return false;
    events.server = .{
        .node = .{ .type = .interrupt, .name = TASK_NAME },
        .data = ab,
        .code = vec(eventServer),
    };
    sys.AddIntServer(line, &events.server);
    return true;
}

fn eventTask(sys: *ExecBase) callconv(.c) void {
    const events: *@FieldType(AcpiBase, "event_task") = @alignCast(@fieldParentPtr("task", sys.FindTask(null).?));
    const ab: *AcpiBase = @alignCast(@fieldParentPtr("event_task", events));
    const bit = sys.AllocSignal(-1);
    events.signal = if (bit < 0) 0 else @as(u32, 1) << @intCast(bit);
    if (events.starter) |starter| {
        const answer = events.start_signal;
        events.starter = null;
        sys.Signal(starter, answer);
    }
    // A task with no signal to be woken with has nothing to wait for; its
    // stack stays with the resource, as a running task's would.
    if (events.signal == 0) return;
    while (true) {
        _ = sys.Wait(events.signal);
        _events.dispatch(ab);
    }
}

/// The server on the line the machine's events raise: 1 where it took
/// something, so that the servers after it are not asked.
fn eventServer(is_data: ?*anyopaque, int_number: u32) callconv(.c) i32 {
    _ = int_number;
    const ab: *AcpiBase = @ptrCast(@alignCast(is_data.?));
    return @intFromBool(_events.serve(ab));
}
